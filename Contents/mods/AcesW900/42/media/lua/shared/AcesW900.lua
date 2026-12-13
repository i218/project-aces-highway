require "AcesW900CargoStorage"
local M = AcesW900
local storage = M.storage
local workshopAircraft = require "AcesW900WorkshopAircraft"
local workshopParked = require "AcesW900WorkshopAircraftParked"
local trailerKeys = require "AcesW900TrailerKeys"
local alignment = require "AcesW900TrailerAlignment"
local display = require "AcesW900RealUSADisplay"
M.workshopAircraft = workshopAircraft
M.realUSADisplay = display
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

function M.isTrailer(vehicle)
    local script = vehicle and vehicle:getScriptName()
    return script == M.trailer or script == M.extended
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

local function cargoView(trailer, carrier, status, displayReceipt)
    if #status ~= 36 then return status == "empty" and "empty" or "pending", nil, status end
    local script = displayReceipt and display.cargoId or storage.script(carrier)
    local profile = workshopAircraft[script]
    local reserveCan = profile and profile.reserveCanModel and storage.hasReserveCan(carrier,status)
    local packed = script == M.f16 and storage.isPacked(carrier,status,trailer:getScriptName()==M.extended)
    return "loaded:"..script, reserveCan, status, packed
end

local function publishCargo(trailer, carrier)
    if not M.publishCargoView then return end
    local receipt = display.status(carrier)
    M.publishCargoView(trailer, cargoView(trailer,carrier,receipt or storage.status(carrier),receipt))
end

function M.handle(player, action, args)
    if not player or type(args) ~= "table" or not integer(args.trailer, -32768, 32767) then return "unavailable" end
    local trailer = getVehicleById(args.trailer)
    if not M.isTrailer(trailer) then return "tooFar" end
    if args.slot ~= nil and args.slot ~= 0 then return "unavailable" end
    if action == "load" then
        if not integer(args.aircraft,-32768,32767) then return "unavailable" end
    elseif action == "loadDisplay" then
        if not integer(args.x,-1000000,1000000) or not integer(args.y,-1000000,1000000) then
            return "unavailable"
        end
    elseif action == "unload" or action == "pack" or action == "unpack" then
        if type(args.token) ~= "string" or #args.token ~= 36 then return "unavailable" end
        if action == "unload" and not integer(args.side,-1,1) then return "unavailable" end
    elseif action ~= "status" and action ~= "view" and action ~= "align" then return "unavailable" end

    local carrier = trailer:getSqlId()
    local square = trailer:getCurrentSquare()
    if carrier <= 0 or trailer:isRemovedFromWorld() then return "tooFar" end
    if not square and action ~= "align" then return "tooFar" end
    local x,y,level = trailer:getX(),trailer:getY(),square and square:getZ()
    if action == "align" then
        local floor = player:getCurrentSquare()
        if floor and (not square or not square:TreatAsSolidFloor())
            and math.abs((level or trailer:getZ())-floor:getZ()) <= 1 then
            level = floor:getZ()
        end
        if not level then return "tooFar" end
    end
    if action == "view" then
        if player:isDead() or not within(x,y,player,58) then return "tooFar" end
    elseif not near(player,x,y,level,11) then return "tooFar" end
    local displayReceipt = display.status(carrier)
    local status = displayReceipt or storage.status(carrier)
    if action == "align" then
        if player:getVehicle() or status == "busy" then return "busy" end
        local before = trailer:getDebugZ()
        local up = trailer:getUpVectorDot()
        local result = alignment.apply(trailer,level)
        print(string.format("[Aces Highway] align %s id=%s result=%s z=%.3f->%.3f up=%.3f->%.3f",
            trailer:getScriptName(), tostring(carrier), result, before, trailer:getDebugZ(), up, trailer:getUpVectorDot()))
        return result
    end
    if action == "view" then
        local result, reserveCan, _, packed = cargoView(trailer,carrier,status,displayReceipt)
        return result, reserveCan, near(player,x,y,level,11) and status or nil, packed
    end
    if action == "status" then return status end
    if not displayReceipt and action ~= "loadDisplay" and not storage.available() then return "unavailable" end
    local tractor = trailer:getVehicleTowedBy()
    if not trailer:isStopped() or (tractor and not tractor:isStopped()) then return "stop" end
    if action == "loadDisplay" then
        if status ~= "empty" then return "busy" end
        if trailer:getScriptName() ~= M.extended or player:getVehicle()
            or not near(player,args.x,args.y,level,12)
            or not within(args.x,args.y,trailer,15) then return "tooFar" end
        if trailer:getUpVectorDot() < .7 then return "unsafeGround" end
        return display.load(carrier,args.x,args.y,level)
    end
    if action == "load" then
        if displayReceipt then return "busy" end
        local plane = getVehicleById(args.aircraft)
        if not M.isTransportAircraft(plane,trailer) or not near(player,plane:getX(),plane:getY(),level,12)
            or not within(x,y,plane,15) then return "unsafeAircraft" end
        local profile = workshopAircraft[plane:getScriptName()]
        if profile and not workshopParked(plane, profile) then return "unsafeAircraft" end
        return storage.load(carrier,plane,level)
    end
    if status ~= args.token then return status == "empty" and "empty" or "busy" end
    local script = not displayReceipt and storage.script(carrier)
    if action == "pack" or action == "unpack" then
        if player:getVehicle() or script ~= M.f16 or trailer:getUpVectorDot() < .7 then return "unavailable" end
        if not storage.setPacked(carrier,status,action=="pack") then return "busy" end
        publishCargo(trailer,carrier)
        return action == "pack" and "packed" or "unpacked"
    end
    local dimensions = aircraft[script]
    local profile = workshopAircraft[script]
    local length = displayReceipt and display.halfLength or dimensions and dimensions[1] or profile and profile.length
    local width = displayReceipt and display.halfWidth or dimensions and dimensions[2] or profile and profile.width
    if not length or not width then return "missingAircraft" end
    local axis = trailer:getForwardVector(Vector3f.new())
    local dx,dy = axis:x(),axis:z()
    local norm = math.sqrt(dx*dx+dy*dy)
    if not (norm>=.9 and norm<math.huge) then return "unsafeGround" end
    dx,dy = dx/norm,dy/norm
    local long = trailer:getScriptName() == M.extended
    local aft = args.side == 0 and math.max(17,(long and 9 or 7.5)+length) or 0
    local lateral = args.side*math.max(long and 12 or 10,3.5+width)
    local tx,ty = math.floor(x-aft*dx-lateral*dy),math.floor(y-aft*dy+lateral*dx)
    if not near(player,tx+.5,ty+.5,level,math.max(18, length + 9)) then return "unsafeGround" end
    if displayReceipt and player:getVehicle() then return "tooFar" end
    if displayReceipt and trailer:getUpVectorDot() < .7 then return "unsafeGround" end
    -- The renderer stops showing the deck copy before the placement path can
    -- create a world object. The transport journal owns the transfer separately.
    if M.publishCargoView then M.publishCargoView(trailer,"pending",nil,"busy") end
    local result
    if displayReceipt then
        result = display.unload(carrier,args.token,tx,ty,level)
    else
        result = storage.unload(carrier,args.token,tx,ty,level,math.deg(math.atan2(dx,dy)),length,width)
    end
    if result ~= "busy" then publishCargo(trailer,carrier) end
    return result
end

local pendingKeys = setmetatable({}, { __mode = "k" })
local cargoCarriers = setmetatable({}, { __mode = "k" })
local nextMassUpdate = 0

local function updateCargoMass(trailer)
    local carrier=trailer:getSqlId()
    if carrier<=0 or not trailer:getCurrentSquare() then return end
    local part=trailer:getPartById("AcesW900CargoWeight")
    if not part then return end
    -- Ground vehicles and aircraft use different mass scales. Keep the
    -- maximum within the range the stock fifth-wheel suspension can tow.
    local mass=display.status(carrier) and 60 or math.min(100,math.floor(storage.mass(carrier)*.02+.5))
    local item=part:getInventoryItem()
    if mass==0 then
        if not item then return end
        part:setInventoryItem(nil)
    else
        if item and item:getWeight()==mass then return end
        item=instanceItem("Base.AcesHighwayCargoWeight")
        if not item then return end
        item:setActualWeight(mass)
        item:setWeight(mass)
        item:setCustomWeight(true)
        part:setInventoryItem(item)
    end
    trailer:updateTotalMass()
    if isServer() then trailer:transmitPartItem(part) end
end

local function ensureKey(trailer)
    if trailer:isRemovedFromWorld() then return true end
    -- Wait until the vanilla key roll and registration of the trailer have finished.
    if not trailer:getCurrentSquare() or trailer:getSqlId() <= 0 then return false end
    local data = trailer:getModData()
    if data.AcesW900KeyProvisioned then return true end
    if not trailer:getKeySpawned() and not trailer:getCurrentKey() then
        local toolbox = trailer:getPartById("AcesW900ToolboxL")
        local container = toolbox and toolbox:getItemContainer()
        local door = toolbox and toolbox:getDoor()
        if not container or not door then return false end
        if not container:haveThisKeyId(trailer:getKeyId()) then
            local key = trailer:createVehicleKey()
            trailerKeys.style(key)
            if not key or not container:AddItem(key) then return false end
            door:setLocked(false)
            if isServer() then
                trailer:transmitPartDoor(toolbox)
                sendAddItemToContainer(container,key)
            end
        end
        -- Unlocking the toolbox takes the place of opening a vehicle door.
        -- The stock spawn path uses this flag to skip another key roll on reload.
        trailer:setPreviouslyEntered(true)
    end
    data.AcesW900KeyProvisioned=true
    trailer:transmitModData()
    return true
end

function M.initCargo(vehicle, part)
    trailerKeys.track(vehicle)
    part:setModelVisible("covered", false)
    part:setModelVisible("wrap", false)
    part:setModelVisible("assembled", false)
    part:setModelVisible("packed", false)
    part:setModelVisible("rafale", false)
    if M.invalidateCargoModels then M.invalidateCargoModels(vehicle) end
    if not isClient() then
        pendingKeys[vehicle],cargoCarriers[vehicle]=true,true
    end
end

local lids = setmetatable({}, { __mode = "k" })
local nextLidUpdate = 0

local function updateLid(part)
    local installed = part:getInventoryItem() ~= nil
    local door = part:getDoor()
    local open = installed and door and door:isOpen()
    local pose = open and "lidOpen" or installed and "lidClosed" or false
    if lids[part] == pose then return end
    lids[part] = pose
    part:setModelVisible("lidClosed", pose == "lidClosed")
    part:setModelVisible("lidOpen", pose == "lidOpen")
end

function M.initToolbox(_, part)
    if part:getId() == "AcesW900ToolboxR" then
        local container = part:getItemContainer()
        if container and container:getCapacity() < 75 then container:setCapacity(75) end
    end
    if not isServer() then
        lids[part] = nil
        updateLid(part)
    end
end

function M.toolboxAccess(vehicle, part, player)
    if not vehicle:isInArea(part:getArea(), player) then return false end
    return not part:getInventoryItem() or part:getDoor():isOpen()
end

Events.OnTick.Add(function()
    local now = getTimestampMs()
    if not isServer() and now >= nextLidUpdate then
        nextLidUpdate = now + 100
        for part in pairs(lids) do updateLid(part) end
    end
    if isClient() then return end
    for trailer in pairs(pendingKeys) do
        if ensureKey(trailer) then pendingKeys[trailer] = nil end
    end
    storage.tick(now)
    if now>=nextMassUpdate then
        nextMassUpdate=now+250
        for trailer in pairs(cargoCarriers) do
            if trailer:isRemovedFromWorld() then cargoCarriers[trailer]=nil
            else updateCargoMass(trailer) end
        end
    end
end)

if Events.OnInitGlobalModData then
    Events.OnInitGlobalModData.Add(function() nextMassUpdate=0 end)
end
