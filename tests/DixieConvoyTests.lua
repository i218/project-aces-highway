local nearby = {
    getX = function() return 10588 end,
    getY = function() return 11105 end,
    getZ = function() return 0 end,
}
local square = Events.LoadGridsquare.callback
local site = "Highway/DixieConvoy/v1"
square(nearby)
assert(not Events.OnTick.callback and spawnCalls == 0, "disabled traffic jams queued the convoy")

SandboxVars.TrafficJam = true
mapMatches = false
square(nearby)
assert(not Events.OnTick.callback and spawnCalls == 0, "replacement map queued the convoy")
Events.OnInitGlobalModData.callback()

mapMatches = true
result = "wait"
square(nearby)
square(nearby)
Events.OnTick.callback()
assert(spawnCalls == 1 and not spawnData[site], "unloaded footprint wrote the placement marker")
Events.OnTick.callback()
assert(spawnCalls == 1, "spawn retries were not throttled")
now, result = 600, "placed"
Events.OnTick.callback()
assert(spawnCalls == 2 and spawnData[site] and not Events.OnTick.callback)
Events.OnInitGlobalModData.callback()
square(nearby)
assert(not Events.OnTick.callback and spawnCalls == 2, "returning to the scene duplicated the convoy")
