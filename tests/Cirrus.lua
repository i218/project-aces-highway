local base = "Contents/mods/AcesW900/42/media/lua/shared/"
local profiles = dofile(base.."AcesW900WorkshopAircraft.lua")
local parked = dofile(base.."AcesW900WorkshopAircraftParked.lua")
local jet = profiles["Base.AirBuzzSparrow"]
local data, height = {}, .32
Vector3f = {new = function() return {} end}
local vehicle = {
    getModData = function() return data end,
    getCurrentSquare = function() return {getZ = function() return 1 end} end,
    getWorldPos = function() return {z = function() return 1 + height end} end,
}
assert(parked(vehicle, jet))
data.XHangarGear = "up"
assert(not parked(vehicle, jet))
data.XHangarGear, data.WingsmithGear = nil, "up"
assert(not parked(vehicle, jet))
XHangar = {gearDown = function(v) return v:getModData().XHangarGear ~= "up" end}
assert(parked(vehicle, jet))
assert(not parked(vehicle, profiles["Base.LV93BusinessJet"]))
data.XHangarGear = "up"
assert(not parked(vehicle, jet))
data.XHangarGear, height = nil, .8
assert(not parked(vehicle, jet))
height = .32
XHangar.gearDown = function() error("optional API failed") end
assert(not parked(vehicle, jet))
print("PASS Cirrus gear, altitude, legacy gear and API failure")
