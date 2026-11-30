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
AcesW900 = {storage={available=function() return true end}}
local tagged = {getModData=function() return {AcesW900DixieConvoy=true} end}
local list = {
    iterator = function()
        local seen = false
        return {
            hasNext = function() return not seen and result == "placed" end,
            next = function() seen = true; return tagged end,
        }
    end,
}
function getCell()
    return {getVehicles=function() return list end, getGridSquare=function() end}
end
function getScriptManager()
    return {getVehicle=function() return true end}
end
spawnData = {}
ModData = { getOrCreate = function(key)
    assert(key == "AcesW900WorldSpawns")
    return spawnData
end }
now, spawnCalls, result = 0, 0, "placed"
function getTimestampMs() return now end
function getVehicleZoneAt(x,y,z)
    assert(x==10588 and y==11121 and z==0)
    spawnCalls = spawnCalls + 1
    return {
        getName=function() return "trafficjams" end,
        getX=function() return 10585 end, getY=function() return 11120 end,
        getWidth=function() return 6 end, getHeight=function() return 83 end,
    }
end