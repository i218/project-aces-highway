if isClient() then return end
require "VSC/WorldSpawns"
require "AcesW900CargoStorage"

local SITE = {
    id = "Highway/DixieConvoy/v1", x = 10588, y = 11105, halfWidth = 4, halfLength = 17,
    mapGuard = { directory = "Muldraugh, KY" },
}
local WORLD_DATA, SCENE_TAG = "AcesW900WorldSpawns", "AcesW900DixieConvoy"
local F16, TRAILER, HITCH = "Base.VSCF16Block40", "Base.AcesW900AircraftTrailerExtended", "trailerTruck"
local TRACTORS = {
    { script = "Base.SemiTruck", skin = "vehicles_rsemitruck_black", pristine = true, bullbar = true },
    { script = "Base.SemiTruck_mil", skin = "vehicles_rsemitruck_green_camo", bullbar = true },
    { script = "Base.SemiTruck", skin = "vehicles_rsemitruck_black", bullbar = true },
    { script = "Base.ATAPetyarbuiltSleeper", skin = "ata_petyarbuilt_base_black" },
}
local storage = AcesW900.storage
local attempts, nextAttempt = 0, 0
local queued, finished = false, false
local pendingScene

local function clear(square)
    return square and square:getChunk() and square:isOutside() and square:TreatAsSolidFloor()
        and not square:isWaterSquare() and square:isFree(false) and not square:isSolid()
        and not square:isSolidTrans() and not square:isVehicleIntersecting()
        and not square:hasNonHoppableWall(true) and not square:hasNonHoppableWall(false)
        and square:getMovingObjects():size() == 0
end

local function setCondition(vehicle, part, item, pristine)
    local condition = pristine and 100 or ZombRand(38, 74)
    part:setCondition(condition)
    item:setCondition(math.max(1, math.floor(item:getConditionMax() * condition / 100 + .5)))
    if isServer() then vehicle:transmitPartCondition(part) end
end

local function configure(vehicle, pristine)
    for index = 0, vehicle:getPartCount() - 1 do
        local part = vehicle:getPartByIndex(index)
        local item, door, id = part:getInventoryItem(), part:getDoor(), part:getId()
        if item then setCondition(vehicle, part, item, pristine) end
        if door and (id:sub(1, 4) == "Door" or id:sub(1, 14) == "AcesW900Toolbox") then
            door:setLocked(false)
            door:setOpen(true)
            if isServer() then vehicle:transmitPartDoor(part) end
        end
    end
    vehicle:setRust(pristine and 0 or ZombRand(22, 42) / 100)
    if isServer() then vehicle:transmitRust() end
    vehicle:updatePartStats()
    vehicle:updateDamageOverlayLater()
end

local function installBullbar(tractor, pristine)
    local part = assert(tractor:getPartById("ArmorBullbar"), "missing W900 bullbar part")
    local item = part:getInventoryItem()
    if not item then
        item = assert(instanceItem("Base.SemiTruckBullbar_Item2"), "missing W900 bullbar item")
        part:setInventoryItem(item)
    end
    part:setModelVisible("Default", true)
    if isServer() then tractor:transmitPartItem(part) end
    setCondition(tractor, part, item, pristine)
end

local function setSkin(tractor, texture)
    for index = 0, tractor:getSkinCount() - 1 do
        tractor:setSkinIndex(index)
        local current = (tractor:getSkin() or ""):lower()
        if current:sub(-#texture) == texture then
            tractor:updateSkin()
            return
        end
    end
    error("missing tractor skin " .. texture)
end

local function soldier(square, bodies)
    local candidates = addZombiesInOutfit(square:getX(), square:getY(), 0, 1, "ArmyCamoGreen", 0)
    assert(candidates and candidates:size() > 0, "could not create roadside casualty")
    local zombie = candidates:get(0)
    zombie:DoZombieInventory()
    local body = IsoDeadBody.new(zombie, true)
    body:setFakeDead(false)
    bodies[#bodies + 1] = {square = square, body = body}
    return body
end

local function spawnScene()
    local scripts, cell = getScriptManager(), getCell()
    if not storage.available() or not scripts:getVehicle(F16) then return "disabled" end
    local zone = getVehicleZoneAt(10588, 11121, 0)
    if not zone or zone:getName():lower() ~= "trafficjams" or zone:getX() ~= 10585 or zone:getY() ~= 11120
        or zone:getWidth() ~= 6 or zone:getHeight() ~= 83 then return "disabled" end

    local existing = cell:getVehicles():iterator()
    while existing:hasNext() do
        if existing:next():getModData()[SCENE_TAG] then return "placed" end
    end
    for x = 10586, 10590 do
        for y = 11092, 11119 do
            if not clear(cell:getGridSquare(x, y, 0)) then return "wait" end
        end
    end
    local first, second = cell:getGridSquare(10585, 11110, 0), cell:getGridSquare(10585, 11112, 0)
    if not clear(first) or not clear(second) then return "wait" end

    local staging = cell:getGridSquare(10578, 11099, 0)
    if not clear(staging) then return "wait" end

    local choices = {}
    for _, choice in ipairs(TRACTORS) do
        if scripts:getVehicle(choice.script) then choices[#choices + 1] = choice end
    end
    if #choices == 0 then return "disabled" end

    local vehicles = {}
    local function create(script, square)
        local vehicle = addVehicleDebug(script, IsoDirections.S, nil, square)
        assert(vehicle, "could not create " .. script)
        vehicles[#vehicles + 1] = vehicle
        assert(vehicle:getSquare() and vehicle:getSqlId() > 0, "could not register " .. script
            .. " at " .. square:getX() .. "," .. square:getY() .. " (SQL ID " .. vehicle:getSqlId() .. ")")
        vehicle:setPreviouslyEntered(true)
        vehicle:setAngles(0, (IsoDirections.S:toAngleDegrees() + 180) % 360, 0)
        return vehicle
    end

    local ok, prepared = pcall(function()
        local choice = choices[ZombRand(#choices) + 1]
        -- Use the regular F-16 spawn callbacks to populate parts, containers and loadout.
        local aircraft = create(F16, staging)
        aircraft:setGeneralPartCondition(1.3, 10)
        aircraft:setRust(0)
        local card = assert(instanceItem("Base.VSCAircraftAccessCard"), "missing F-16 access card")
        card:setKeyId(aircraft:getKeyId())
        aircraft:setCurrentKey(card)
        assert(aircraft:getCurrentKey() == card, "could not insert F-16 access card")

        -- The stock spawn overlap check does not allow the fifth wheel to overlap
        -- the tractor. Use adjacent hitch positions and let the constraint settle.
        local trailer = create(TRAILER, cell:getGridSquare(10588, 11102, 0))
        configure(trailer, choice.pristine)
        local tractor = create(choice.script, cell:getGridSquare(10588, 11113, 0))
        setSkin(tractor, choice.skin)
        configure(tractor, choice.pristine)
        if choice.bullbar then installBullbar(tractor, choice.pristine) end
        return {tractor = tractor, trailer = trailer, aircraft = aircraft, first = first, second = second,
            vehicles = vehicles, bodies = {}}
    end)
    if ok then
        pendingScene = prepared
        return "wait"
    end
    for i = #vehicles, 1, -1 do
        local vehicle = vehicles[i]
        if vehicle:getSquare() and not vehicle:isRemovedFromWorld() then vehicle:permanentlyRemove() end
    end
    print("[Aces Highway] Dixie convoy preparation failed: " .. tostring(prepared))
    return "error"
end

local function finishScene(scene)
    local tractor, trailer, aircraft = scene.tractor, scene.trailer, scene.aircraft
    local ok, err = pcall(function()
        local truckKey = assert(tractor:createVehicleKey(), "missing tractor key")
        local a, b = soldier(scene.first, scene.bodies), soldier(scene.second, scene.bodies)
        local keyHolder = ZombRand(2) == 0 and a or b
        assert(keyHolder:getContainer():AddItem(truckKey), "could not stow tractor key")

        tractor:addPointConstraint(nil, trailer, HITCH, HITCH)
        assert(tractor:getVehicleTowing() == trailer and trailer:getVehicleTowedBy() == tractor,
            "could not couple semitrailer")

        local status = storage.load(trailer:getSqlId(), aircraft, 0)
        assert(status == "busy" and aircraft:isRemovedFromWorld(), "could not store roadside F-16: " .. status)
    end)
    if ok then
        for _, vehicle in ipairs({tractor, trailer}) do
            vehicle:getModData()[SCENE_TAG] = true
            vehicle:transmitModData()
        end
        if isServer() then
            for _, casualty in ipairs(scene.bodies) do sendCorpse(casualty.body) end
        end
        return "placed"
    end
    for i = #scene.vehicles, 1, -1 do
        local vehicle = scene.vehicles[i]
        if vehicle:getSquare() and not vehicle:isRemovedFromWorld() then vehicle:permanentlyRemove() end
    end
    for _, casualty in ipairs(scene.bodies) do
        casualty.square:removeCorpse(casualty.body, false)
    end
    print("[Aces Highway] Dixie convoy placement failed: " .. tostring(err))
    return "error"
end

local function tick()
    if isGamePaused and isGamePaused() then return end
    local now = getTimestampMs()
    if now < nextAttempt and nextAttempt - now < 1000 then return end
    nextAttempt = now + 500
    attempts = attempts + 1
    local result
    if pendingScene then
        local scene = pendingScene
        pendingScene = nil
        result = finishScene(scene)
    else
        result = spawnScene()
    end
    if result == "placed" then
        ModData.getOrCreate(WORLD_DATA)[SITE.id] = true
        finished = true
        print("[Aces Highway] Dixie convoy placed")
    elseif result == "disabled" or result == "error" then
        finished = true
    end
    if finished or (attempts >= 90 and not pendingScene) then
        Events.OnTick.Remove(tick)
        queued = false
    end
end

local function consider(square)
    if queued or finished or not SandboxVars.TrafficJam or SandboxVars.EnableVehicles == false then return end
    if not square or square:getZ() ~= 0 or math.abs(square:getX() - SITE.x) > SITE.halfWidth
        or math.abs(square:getY() - SITE.y) > SITE.halfLength then return end
    if ModData.getOrCreate(WORLD_DATA)[SITE.id] or not VSC.WorldSpawnZones.preferred(SITE) then
        finished = true
        return
    end
    queued, attempts, nextAttempt = true, 0, 0
    Events.OnTick.Add(tick)
end

local function start()
    local cell = getCell()
    if cell then consider(cell:getGridSquare(SITE.x, SITE.y, 0)) end
end

Events.LoadGridsquare.Add(consider)
Events.OnGameStart.Add(start)
Events.OnServerStarted.Add(start)

Events.OnInitGlobalModData.Add(function()
    if queued then Events.OnTick.Remove(tick) end
    queued, finished, pendingScene = false, false, nil
end)
