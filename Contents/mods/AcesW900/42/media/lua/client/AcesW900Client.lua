require "AcesW900"
require "AcesW900Petyarbuilt"
require "Vehicles/ISUI/ISVehicleMenu"
local deck = require "AcesW900Deck"
local M = AcesW900
local display = M.realUSADisplay
local last = setmetatable({}, {__mode="k"})
local nextView = 0
local directions = {{-1,"left"},{1,"right"},{0,"rear"}}
local shown = setmetatable({}, {__mode="k"})
local portableModels = {
    ["Base.Cessna172"] = {"cessna1","cessna2","cessnaTies"},
    ["Base.PA18SuperCub"] = {"cub1","cub2","cubTies"},
    ["Base.MidwestHornet"] = {"hornet1","hornet2","hornet3","hornetTies"},
    ["Base.MiG29"] = {"mig1","mig2","migTies"},
    ["Base.UH1BHuey"] = {"huey1","huey2","huey3","huey4","huey5","huey6","hueyTies"},
    ["Base.MH92Nightfang"] = {"nightfang1","nightfang2","nightfang3","nightfang4","nightfangTies"},
    ["Base.AH1SuperCobra"] = {"cobra1","cobra2","cobraTies"},
    ["Base.VSCRafaleB"] = {"rafale"},
    [display.cargoId] = {"assembled"},
}

local function modelsFor(script, packed)
    if script == M.f16 then return {packed and "packed" or "assembled"} end
    local aircraft = M.workshopAircraft[script]
    return aircraft and aircraft.models or portableModels[script] or {}
end

local function showCargo(vehicle, script, reserveCan, packed)
    if script and script ~= display.cargoId and not getScriptManager():getVehicle(script) then script = nil end
    local profile = M.workshopAircraft[script]
    local canModel = reserveCan and profile and profile.reserveCanModel or nil
    local previous = shown[vehicle]
    local previousScript = previous and previous.script
    local previousCan = previous and previous.reserveCan
    local previousPacked = previous and previous.packed
    local part = vehicle:getPartById("AcesW900Cargo")
    if not part then return end
    local rebuild = previous and (previous.dirty or previous.part ~= part)
    if not rebuild and previousScript == script and previousCan == canModel and previousPacked == packed then return end
    if rebuild or previousScript ~= script or previousPacked ~= packed then
        for _, model in ipairs(modelsFor(previousScript, previousPacked)) do part:setModelVisible(model, false) end
        if AcesW900ShowAircraftCargo and not profile and script ~= display.cargoId and script ~= M.f16 then
            AcesW900ShowAircraftCargo(vehicle, script)
        else
            if AcesW900ShowAircraftCargo then AcesW900ShowAircraftCargo(vehicle, nil) end
            for _, model in ipairs(modelsFor(script, packed)) do part:setModelVisible(model, true) end
        end
    end
    if previousCan then part:setModelVisible(previousCan, false) end
    if canModel then part:setModelVisible(canModel, true) end
    shown[vehicle] = {script=script, reserveCan=canModel, packed=packed, part=part}
end

function M.invalidateCargoModels(vehicle)
    local previous=shown[vehicle]
    if previous then previous.dirty=true end
end

local function label(key, ...)
    return getText("IGUI_AcesW900_" .. key, ...)
end

local function receive(player, action, trailer, slot, result, reserveCan, cargoStatus, packed)
    if type(result) ~= "string" or type(trailer) ~= "number" then return end
    local vehicle = getVehicleById(trailer)
    if not M.isTrailer(vehicle) then return end
    if action == "view" then
        local script = result:match("^loaded:(.+)$")
        if script or result == "empty" or result == "pending" then
            showCargo(vehicle, script, reserveCan == true, packed == true)
        end
        if type(cargoStatus) == "string" then
            last[vehicle] = cargoStatus
        end
        return
    end
    if slot ~= nil and slot ~= 0 then return end
    if action == "status" then last[vehicle] = result
    else player:setHaloNote(label(result)) end
end

function M.publishCargoView(trailer, result, reserveCan, status, packed)
    receive(getPlayer(), "view", trailer:getId(), nil, result, reserveCan, status, packed)
end

local function send(player, action, trailer, slot, args)
    args.trailer = trailer
    args.slot = slot
    if isClient() then
        sendClientCommand(player, M.channel, action, args)
    else
        receive(player, action, trailer, slot, M.handle(player, action, args))
    end
end

Events.OnServerCommand.Add(function(module, action, args)
    if module ~= M.channel or action ~= "result" or type(args) ~= "table" then return end
    local player = getPlayer()
    if player then receive(player, args.action, args.trailer, args.slot, args.result, args.reserveCan, args.cargoStatus, args.packed) end
end)

local function reachable(player, vehicle)
    if not M.isTrailer(vehicle) then return false end
    local from, square = player:getCurrentSquare(), vehicle:getCurrentSquare()
    return from and square and from:getZ() == square:getZ()
        and (vehicle:getX()-player:getX())^2 + (vehicle:getY()-player:getY())^2 <= 11^2
end

local function nearestTrailer(player, distanceToDeck, limit)
    local iter = getCell():getVehicles():iterator()
    local vehicle, distance = nil, limit
    while iter:hasNext() do
        local item = iter:next()
        if reachable(player,item) then
            local d = distanceToDeck(item)
            if d < distance then vehicle, distance = item, d end
        end
    end
    return vehicle
end

local function aircraftNear(trailer, x, y, z)
    local aircraft = {}
    local iter = getCell():getVehicles():iterator()
    while iter:hasNext() do
        local item = iter:next()
        local square = item:getCurrentSquare()
        if M.isTransportAircraft(item, trailer) and square and square:getZ() == z
            and (item:getX()-x)^2 + (item:getY()-y)^2 < 12^2
            and (item:getX()-trailer:getX())^2 + (item:getY()-trailer:getY())^2 <= 15^2 then
            aircraft[#aircraft+1] = item
        end
    end
    return aircraft
end

local function pointedTrailer(player, context, objects)
    local sx, sy = context.requestX, context.requestY
    if sx and sy then
        local index = player:getPlayerNum()
        local zoom = getCore():getZoom(index)
        local picked = IsoObjectPicker.Instance:PickVehicle(sx*zoom,sy*zoom)
        if reachable(player,picked) then return picked end
        return nearestTrailer(player,function(trailer)
            if not deck.containsScreenPoint(trailer,index,sx,sy) then return math.huge end
            return (trailer:getX()-player:getX())^2+(trailer:getY()-player:getY())^2
        end,math.huge)
    end
    local target = objects and objects[1]
    local square = target and target.getSquare and target:getSquare()
    if not square then return nil end
    local trailer = square:getVehicleContainer()
    if reachable(player,trailer) then return trailer end
end

local function cargoActions(player, trailer, emit)
    local id = trailer:getId()
    send(player,"view",id,nil,{})
    local status = last[trailer]
    if status == "empty" then
        local aircraft = aircraftNear(trailer,player:getX(),player:getY(),player:getCurrentSquare():getZ())
        for _, vehicle in ipairs(aircraft) do
            emit(label("loadAircraft",ISVehicleMenu.getVehicleDisplayName(vehicle)),"load",{aircraft=vehicle:getId()})
        end
        local displays = trailer:getScriptName() == M.extended and display.findNearby(player,trailer) or {}
        for _, anchor in ipairs(displays) do
            emit(label("loadRealUSADisplay"),"loadDisplay",anchor)
        end
        if #aircraft == 0 and #displays == 0 then emit(label("load")) end
    elseif status and #status == 36 then
        for _, direction in ipairs(directions) do
            emit(label(direction[2]),"unload",{token=status,side=direction[1]})
        end
        local cargo = shown[trailer]
        if cargo and cargo.script == M.f16 then
            local action = cargo.packed and "unpack" or "pack"
            emit(label(action),action,{token=status})
        end
    else
        emit(label(status or "busy"))
    end
end

local lidIds = {"AcesW900ToolboxL","AcesW900ToolboxR"}
if ISRadialMenu and ISRadialMenu.addSlice then
    local addSlice=ISRadialMenu.addSlice
    local stockDoorLabels={ContextMenu_Open_door=true, ContextMenu_Close_door=true,
        ContextMenu_UnlockDoor=true, ContextMenu_LockDoor=true}
    function ISRadialMenu:addSlice(title, icon, callback, player, part, ...)
        if part and instanceof(part,"VehiclePart") and M.isTrailer(part:getVehicle()) then
            local id=part:getId()
            if id==lidIds[1] or id==lidIds[2] then
                for key in pairs(stockDoorLabels) do
                    if title==getText(key) then return end -- Filled below with the toolbox-specific label.
                end
            end
        end
        return addSlice(self,title,icon,callback,player,part,...)
    end
end

local function toolboxActions(player, trailer, emit)
    for _, id in ipairs(lidIds) do
        local part = trailer:getPartById(id)
        local door = part and part:getDoor()
        if door and part:getInventoryItem() and trailer:isInArea(part:getArea(),player) then
            if door:isOpen() then
                emit(label("closeLid"),ISVehicleMenu.onCloseDoor,part,"vehicle_exit")
            else
                emit(label("openLid"),ISVehicleMenu.onOpenDoor,part,"vehicle_exit")
                if trailer:canUnlockDoor(part,player) then
                    emit(label("unlockLid"),ISVehicleMenu.onUnlockDoor,part,"vehicle_lockdoors")
                elseif trailer:canLockDoor(part,player) then
                    emit(label("lockLid"),ISVehicleMenu.onLockDoor,part,"vehicle_lockdoors")
                end
            end
        end
    end
end

Events.OnFillWorldObjectContextMenu.Add(function(index, context, objects, test)
    if test then return end
    local player = getSpecificPlayer(index)
    if not player or player:getVehicle() then return end
    local trailer = pointedTrailer(player,context,objects)
    if not trailer then return end
    local id = trailer:getId()
    local row = context:addOption(label("menu"))
    local menu = ISContextMenu:getNew(context)
    context:addSubMenu(row, menu)
    local tractor = M.petyarbuiltTractor(trailer)
    if tractor then
        local name = ISVehicleMenu.getVehicleDisplayName(tractor)
        menu:addOption(label("couplePetyarbuilt", name), player, M.couplePetyarbuilt, trailer)
    end
    cargoActions(player,trailer,function(title,action,args)
        if action then
            menu:addOption(title,trailer,function() send(player,action,id,0,args) end)
        else
            menu:addOption(title,trailer).notAvailable = true
        end
    end)
    menu:addOption(label("align"),trailer,function() send(player,"align",id,0,{}) end)
    toolboxActions(player,trailer,function(title, callback, part)
        menu:addOption(title,player,callback,part)
    end)
end)

-- Viewpoint 1.7 harvests this same stock external vehicle radial via a proxy.
local fillPartMenu = ISVehicleMenu.FillPartMenu
function ISVehicleMenu.FillPartMenu(index, context, radial, vehicle)
    fillPartMenu(index,context,radial,vehicle)
    if not radial then return end
    local player = getSpecificPlayer(index)
    if not player or player:getVehicle() or not reachable(player,vehicle) then return end
    cargoActions(player,vehicle,function(title,action,args)
        local icon = getTexture(action == "unload" and "media/ui/ZoomOut.png" or "media/ui/ZoomIn.png")
        if action then
            radial:addSlice(title,icon,function() send(player,action,vehicle:getId(),0,args) end)
        else
            radial:addSlice(title,icon)
        end
    end)
    toolboxActions(player,vehicle,function(title, callback, part, icon)
        radial:addSlice(title,getTexture("media/ui/vehicles/"..icon..".png"),callback,player,part)
    end)
end

local pickVehicle = ISVehicleMenu.getVehicleToInteractWith
function ISVehicleMenu.getVehicleToInteractWith(player)
    local picked = pickVehicle(player)
    if picked or player:getVehicle() or not getCell() then return picked end
    local x,y = player:getX(),player:getY()
    return nearestTrailer(player,function(vehicle) return deck.distanceSquared(vehicle,x,y) end,2^2)
end

Events.OnTick.Add(function()
    local now = getTimestampMs()
    if now < nextView then return end
    nextView = now + 1250
    deck.registerWalkSurfaces()
    local player, cell = getPlayer(), getCell()
    if not player or not cell then return end
    local x, y = player:getX(), player:getY()
    local iter = cell:getVehicles():iterator()
    while iter:hasNext() do
        local trailer = iter:next()
        if M.isTrailer(trailer) and (trailer:getX()-x)^2+(trailer:getY()-y)^2 < 55^2 then
            send(player, "view", trailer:getId(), nil, {})
        end
    end
end)

Events.OnGameStart.Add(function()
    deck.registerWalkSurfaces()
    last, shown = setmetatable({}, {__mode="k"}), setmetatable({}, {__mode="k"})
    nextView = 0
end)
