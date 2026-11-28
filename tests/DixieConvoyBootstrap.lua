function isClient() return false end
function require() end
assert = assert or function(condition, message)
    if not condition then error(message or "assertion failed") end
end

local function event()
    local event = {}
    function event.Add(fn) event.callback = fn end
    function event.Remove(fn)
        assert(event.callback == fn)
        event.callback = nil
    end
    return event
end

Events = {
    OnTick = event(), LoadGridsquare = event(), OnInitGlobalModData = event(),
    OnGameStart = event(), OnServerStarted = event(),
}
SandboxVars = { TrafficJam = false }
mapMatches = true
VSC = { WorldSpawnZones = { preferred = function(site)
    assert(site.mapGuard.directory == "Muldraugh, KY")
    return mapMatches
end } }
function getCell() end
spawnData = {}
ModData = { getOrCreate = function(key)
    assert(key == "AcesW900WorldSpawns")
    return spawnData
end }
now, spawnCalls, result = 0, 0, "placed"
function getTimestampMs() return now end
function AcesW900SpawnDixieConvoy()
    spawnCalls = spawnCalls + 1
    return result
end
