require "AcesW900CargoStorage"
local M = AcesW900
local storage = M.storage
local workshopAircraft = require "AcesW900WorkshopAircraft"
local workshopParked = require "AcesW900WorkshopAircraftParked"
local trailerKeys = require "AcesW900TrailerKeys"
M.workshopAircraft = workshopAircraft
M.channel = "AcesW900"
M.trailer = "Base.AcesW900AircraftTrailer"
M.extended = "Base.AcesW900AircraftTrailerExtended"

-- Half lengths and widths used by the road clearance check.
local light = {5, 6.4}
local rotorcraft = {10, 8.5}
local aircraft = {
    ["Base.VSCF16Block40"] = {9, 5.6},
    ["Base.VSCRafaleB"] = {8.5, 6},
    ["Base.Cessna172"] = light,
    ["Base.PA18SuperCub"] = light,
    ["Base.MidwestHornet"] = light,
    ["Base.MiG29"] = {10.2, 7.4},
    ["Base.UH1BHuey"] = rotorcraft,
    ["Base.MH92Nightfang"] = rotorcraft,
    ["Base.AH1SuperCobra"] = rotorcraft,
}

function M.isTransportAircraft(vehicle, trailer)
    if not vehicle then return false end
    local script = vehicle:getScriptName()
    if aircraft[script] then return true end
    local profile = workshopAircraft[script]
    return profile ~= nil and (not profile.extended or trailer:getScriptName() == M.extended)
end

function M.lastSlot(vehicle)
    local script = vehicle:getScriptName()
    if script == M.extended then return 2 end
    if script == M.trailer then return 0 end
    return -1
end

local function integer(value, min, max)
    return type(value) == "number" and value >= min and value <= max and value == math.floor(value)
end

local function within(x, y, vehicle, radius)
    return (x-vehicle:getX())^2 + (y-vehicle:getY())^2 <= radius^2
end

local function near(player, x, y, level, radius)
    local square = player:getCurrentSquare()
    return not player:isDead() and square and square:getZ()==level and within(x,y,player,radius)
end

local function nativeTransfer(player, action, args, trailer, slot)
    if action == "view" then return AcesW900CargoView and AcesW900CargoView(player,trailer) or "pending" end
    if action == "status" then return AcesW900CargoStatus and AcesW900CargoStatus(player,trailer,slot) or "busy" end
    if action == "load" then
        return AcesW900CargoLoad and AcesW900CargoLoad(player,trailer,getVehicleById(args.aircraft),slot) or "unavailable"
    end
    return AcesW900CargoUnload and AcesW900CargoUnload(player,trailer,args.token,args.side,slot) or "busy"
end

function M.handle(player, action, args)
    if not player or type(args) ~= "table" or not integer(args.trailer, -32768, 32767) then return "unavailable" end
    local trailer = getVehicleById(args.trailer)
    local last = trailer and M.lastSlot(trailer) or -1
    if last < 0 then return "tooFar" end
    local slot = (action == "view" or args.slot == nil) and 0 or args.slot
    if not integer(slot, 0, last) then return "unavailable" end
    if action == "load" then
        if slot ~= 0 or not integer(args.aircraft,-32768,32767) then return "unavailable" end
    elseif action == "unload" then
        if not integer(args.side,-1,1) or type(args.token) ~= "string" or #args.token ~= 36 then return "unavailable" end
    elseif action ~= "status" and action ~= "view" then return "unavailable" end

    local carrier = trailer:getSqlId()
    local square = trailer:getCurrentSquare()
    if carrier <= 0 or not square or trailer:isRemovedFromWorld() then return "tooFar" end
    local x,y,level = trailer:getX(),trailer:getY(),square:getZ()
    if action == "view" then
        if player:isDead() or not within(x,y,player,58) then return "tooFar" end
    elseif not near(player,x,y,level,11) then return "tooFar" end
    if slot ~= 0 or storage.legacy(carrier,slot) then
        return nativeTransfer(player,action,args,trailer,slot)
    end
    local status = storage.status(carrier,slot)
    if action == "view" then
        local cargoStatus = near(player,x,y,level,11) and status or nil
        if #status == 36 then
            local script = storage.script(carrier,slot)
            local profile = workshopAircraft[script]
            local reserveCan = profile and profile.reserveCanModel and storage.hasReserveCan(carrier,status)
            return "loaded:"..script, reserveCan, cargoStatus
        end
        return status == "empty" and "empty" or "pending", nil, cargoStatus
    end
    if action == "status" then return status end
    if not storage.available() then return "unavailable" end
    local tractor = trailer:getVehicleTowedBy()
    if not trailer:isStopped() or (tractor and not tractor:isStopped()) then return "stop" end
    if action == "load" then
        local plane = getVehicleById(args.aircraft)
        if not M.isTransportAircraft(plane,trailer) or not near(player,plane:getX(),plane:getY(),level,12)
            or not within(x,y,plane,15) then return "unsafeAircraft" end
        local profile = workshopAircraft[plane:getScriptName()]
        if profile and not workshopParked(plane, profile) then return "unsafeAircraft" end
        return storage.load(carrier,plane,level)
    end
    if status ~= args.token then return status == "empty" and "empty" or "busy" end
    local script = storage.script(carrier,slot)
    local dimensions = aircraft[script]
    local profile = workshopAircraft[script]
    local length = dimensions and dimensions[1] or profile and profile.length
    local width = dimensions and dimensions[2] or profile and profile.width
    if not length or not width then return "missingAircraft" end
    local axis = trailer:getForwardVector(Vector3f.new())
    local dx,dy = axis:x(),axis:z()
    local norm = math.sqrt(dx*dx+dy*dy)
    if not (norm>=.9 and norm<math.huge) then return "unsafeGround" end
    dx,dy = dx/norm,dy/norm
    local long = last == 2
    local aft = args.side == 0 and math.max(17,(long and 9 or 7.5)+length) or 0
    local lateral = args.side*math.max(long and 12 or 10,3.5+width)
    local tx,ty = math.floor(x-aft*dx-lateral*dy),math.floor(y-aft*dy+lateral*dx)
    if not near(player,tx+.5,ty+.5,level,math.max(18, length + 9)) then return "unsafeGround" end
    return storage.unload(carrier,args.token,tx,ty,level,math.deg(math.atan2(dx,dy)),length,width)
end

local pendingKeys = setmetatable({}, { __mode = "k" })

local function setTrailerSpawnHeight(trailer)
    if isClient() or M.lastSlot(trailer) < 0 then return end
    local height = trailer:getDebugZ()
    local level = math.floor(trailer:getZ())
    if math.floor(height) ~= level or height >= level + 0.32 then return end
    local square = getCell():getGridSquare(math.floor(trailer:getX()), math.floor(trailer:getY()), level)
    if not square or not square:TreatAsSolidFloor() or square:isWaterSquare() then return end
    -- Adjust the newly built physics transform before the first update sends it to clients.
    trailer:setDebugZ(0.32)
end

Events.OnSpawnVehicleEnd.Add(setTrailerSpawnHeight)

local function ensureKey(trailer)
    if AcesW900EnsureTrailerKey then return AcesW900EnsureTrailerKey(trailer) end
    if trailer:isRemovedFromWorld() then return true end
    if not trailer:getCurrentSquare() then return false end
    local data = trailer:getModData()
    if data.AcesW900KeyProvisioned then return true end
    if not trailer:getKeySpawned() and not trailer:getCurrentKey() then
        local toolbox = trailer:getPartById("AcesW900ToolboxL")
        local container,door = toolbox:getItemContainer(),toolbox:getDoor()
        local key = trailer:createVehicleKey()
        trailerKeys.style(key)
        if not key or not container or not door or not container:AddItem(key) then return false end
        door:setLocked(false)
        if isServer() then
            trailer:transmitPartDoor(toolbox)
            sendAddItemToContainer(container,key)
        end
    end
    data.AcesW900KeyProvisioned=true
    trailer:transmitModData()
    return true
end

function M.initCargo(vehicle, part)
    trailerKeys.track(vehicle)
    part:setModelVisible("covered", false)
    part:setModelVisible("wrap", false)
    part:setModelVisible("rafale", false)
    if not isClient() then pendingKeys[vehicle] = true end
end

function M.toolboxAccess(vehicle, part, player)
    if not vehicle:isInArea(part:getArea(), player) then return false end
    return not part:getInventoryItem() or part:getDoor():isOpen()
end

Events.OnTick.Add(function()
    if isClient() then return end
    for trailer in pairs(pendingKeys) do
        if ensureKey(trailer) then pendingKeys[trailer] = nil end
    end
    storage.tick(getTimestampMs())
    if AcesW900CargoTick then AcesW900CargoTick() end
end)
