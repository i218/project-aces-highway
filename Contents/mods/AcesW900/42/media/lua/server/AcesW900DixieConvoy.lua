if isClient() then return end
require "VSC/WorldSpawns"

local site = {
    id = "Highway/DixieConvoy/v1", x = 10588, y = 11105, halfWidth = 4, halfLength = 17,
    mapGuard = { directory = "Muldraugh, KY" },
}
local attempts, nextAttempt = 0, 0
local queued, finished = false, false

local function tick()
    if isGamePaused and isGamePaused() then return end
    local now = getTimestampMs()
    if now < nextAttempt and nextAttempt - now < 1000 then return end
    nextAttempt = now + 500
    attempts = attempts + 1
    local result = AcesW900SpawnDixieConvoy()
    if result == "placed" then
        ModData.getOrCreate("AcesW900WorldSpawns")[site.id] = true
        finished = true
        print("[Aces Highway] Dixie convoy placed")
    elseif result == "disabled" or result == "error" then
        finished = true
    end
    if finished or attempts >= 90 then
        Events.OnTick.Remove(tick)
        queued = false
    end
end

local function consider(square)
    if queued or finished or not AcesW900SpawnDixieConvoy or not SandboxVars.TrafficJam then return end
    if not square or square:getZ() ~= 0 or math.abs(square:getX() - site.x) > site.halfWidth
        or math.abs(square:getY() - site.y) > site.halfLength then return end
    if ModData.getOrCreate("AcesW900WorldSpawns")[site.id] or not VSC.WorldSpawnZones.preferred(site) then
        finished = true
        return
    end
    queued, attempts, nextAttempt = true, 0, 0
    Events.OnTick.Add(tick)
end

local function start()
    local cell = getCell()
    if cell then consider(cell:getGridSquare(site.x, site.y, 0)) end
end

Events.LoadGridsquare.Add(consider)
Events.OnGameStart.Add(start)
Events.OnServerStarted.Add(start)

Events.OnInitGlobalModData.Add(function()
    if queued then Events.OnTick.Remove(tick) end
    queued, finished = false, false
end)
