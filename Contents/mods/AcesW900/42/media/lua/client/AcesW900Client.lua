require "AcesW900"
require "AcesW900Petyarbuilt"
local M = AcesW900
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
    ["Base.VSCF16Block40"] = {"covered","wrap"},
    ["Base.VSCRafaleB"] = {"rafale"},
}

local function modelsFor(script)
    local aircraft = M.workshopAircraft[script]
    return aircraft and aircraft.models or portableModels[script] or {}
end

local function showCargo(vehicle, script, reserveCan)
    if script and not getScriptManager():getVehicle(script) then script = nil end
    local profile = M.workshopAircraft[script]
    local canModel = reserveCan and profile and profile.reserveCanModel or nil
    local previous = shown[vehicle]
    local previousScript = previous and previous.script
    local previousCan = previous and previous.reserveCan
    if previousScript == script and previousCan == canModel then return end
    local part = vehicle:getPartById("AcesW900Cargo")
    if not part then return end
    if previousScript ~= script then
        for _, model in ipairs(modelsFor(previousScript)) do part:setModelVisible(model, false) end
        if AcesW900ShowAircraftCargo and not profile then
            AcesW900ShowAircraftCargo(vehicle, script)
        else
            if AcesW900ShowAircraftCargo then AcesW900ShowAircraftCargo(vehicle, nil) end
            for _, model in ipairs(modelsFor(script)) do part:setModelVisible(model, true) end
        end
    end
    if previousCan then part:setModelVisible(previousCan, false) end
    if canModel then part:setModelVisible(canModel, true) end
    shown[vehicle] = {script=script, reserveCan=canModel}
end

local function label(key, ...)
    return getText("IGUI_AcesW900_" .. key, ...)
end

local function receive(player, action, trailer, slot, result, reserveCan, cargoStatus)
    if type(result) ~= "string" or type(trailer) ~= "number" then return end
    local vehicle = getVehicleById(trailer)
    if not vehicle or M.lastSlot(vehicle) < 0 then return end
    if action == "view" then
        local script = result:match("^loaded:(.+)$")
        if script or result == "empty" or result == "pending" then
            showCargo(vehicle, script, reserveCan == true)
        end
        if type(cargoStatus) == "string" then
            last[vehicle] = last[vehicle] or {}
            last[vehicle][0] = cargoStatus
        end
        return
    end
    if slot ~= 0 and slot ~= 1 and slot ~= 2 then return end
    last[vehicle] = last[vehicle] or {}
    last[vehicle][slot] = result
    if action ~= "status" then player:setHaloNote(label(result)) end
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
    if player then receive(player, args.action, args.trailer, args.slot, args.result, args.reserveCan, args.cargoStatus) end
end)

local function nearestTrailer(x, y, z)
    local iter = getCell():getVehicles():iterator()
    local vehicle, distance = nil, 11^2
    while iter:hasNext() do
        local item = iter:next()
        local square = item:getCurrentSquare()
        if M.lastSlot(item) >= 0 and square and square:getZ() == z then
            local d = (item:getX()-x)^2 + (item:getY()-y)^2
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

Events.OnFillWorldObjectContextMenu.Add(function(index, context, objects, test)
    if test then return end
    local player = getSpecificPlayer(index)
    if not player or player:getVehicle() then return end
    local square = player:getCurrentSquare()
    if not square then return end
    local target = objects and objects[1]
    local picked = target and target.getSquare and target:getSquare()
    if picked and picked:getZ() ~= square:getZ() then return end
    local x, y = player:getX(), player:getY()
    local trailer = nearestTrailer(picked and picked:getX()+.5 or x, picked and picked:getY()+.5 or y, square:getZ())
    if not trailer or (trailer:getX()-x)^2+(trailer:getY()-y)^2 > 11^2 then return end
    local id = trailer:getId()
    local row = context:addOption(label("menu"))
    local menu = ISContextMenu:getNew(context)
    context:addSubMenu(row, menu)
    local tractor = M.petyarbuiltTractor(trailer)
    if tractor then
        local name = ISVehicleMenu.getVehicleDisplayName(tractor)
        menu:addOption(label("couplePetyarbuilt", name), player, M.couplePetyarbuilt, trailer)
    end
    for slot = 0, M.lastSlot(trailer) do
        local cargoSlot = slot
        send(player, "status", id, cargoSlot, {})
        local status = last[trailer] and last[trailer][cargoSlot]
        if cargoSlot == 0 and status == "empty" then
            local aircraft = aircraftNear(trailer, x, y, square:getZ())
            for _, vehicle in ipairs(aircraft) do
                local vehicleId = vehicle:getId()
                local name = ISVehicleMenu.getVehicleDisplayName(vehicle)
                menu:addOption(label("loadAircraft", name), target, function()
                    send(player, "load", id, cargoSlot, {aircraft = vehicleId})
                end)
            end
            if #aircraft == 0 then menu:addOption(label("load"), target).notAvailable = true end
        elseif status and #status == 36 then
            local destination = menu
            if cargoSlot > 0 then
                local option = menu:addOption(label(cargoSlot == 1 and "cartLeft" or "cartRight"))
                destination = ISContextMenu:getNew(context)
                menu:addSubMenu(option, destination)
            end
            for _, direction in ipairs(directions) do
                local side = direction[1]
                destination:addOption(label(direction[2]), target, function()
                    send(player, "unload", id, cargoSlot, {token=status, side=side})
                end)
            end
        elseif cargoSlot == 0 then
            menu:addOption(label(status or "busy"), target).notAvailable = true
        end
    end
end)

Events.OnTick.Add(function()
    local now = getTimestampMs()
    if now < nextView then return end
    nextView = now + 1250
    local player, cell = getPlayer(), getCell()
    if not player or not cell then return end
    local x, y = player:getX(), player:getY()
    local iter = cell:getVehicles():iterator()
    while iter:hasNext() do
        local trailer = iter:next()
        if M.lastSlot(trailer) >= 0 and (trailer:getX()-x)^2+(trailer:getY()-y)^2 < 55^2 then
            send(player, "view", trailer:getId(), nil, {})
        end
    end
end)

Events.OnGameStart.Add(function()
    last, shown = setmetatable({}, {__mode="k"}), setmetatable({}, {__mode="k"})
    nextView = 0
end)
