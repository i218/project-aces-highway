local function vehicle(script, x, z)
    return {
        getScriptName = function() return script end,
        getCurrentSquare = function() return {getZ = function() return z end} end,
        getX = function() return x end,
        getY = function() return 0 end,
        getVehicleTowing = function(self) return self.towing end,
        getVehicleTowedBy = function(self) return self.towedBy end,
        canAttachTrailer = function(self, trailer, a, b)
            return self.target == trailer and a == "trailerTruck" and b == a
        end,
    }
end

local player = {getVehicle = function() return nil end}
local settings, stock, walked
local vehicles = {}
local function iterator()
    local i = 0
    return {
        hasNext = function() return i < #vehicles end,
        next = function() i = i + 1 return vehicles[i] end,
    }
end

function require(_) end
function isClient() return settings ~= nil end
function getServerOptions()
    return {getBoolean = function(_, name)
        assert(name == "DisableTrailerTowing")
        return settings
    end}
end
function getCell() return {getVehicles = function() return {iterator = iterator} end} end
ISVehicleTrailerUtils = {
    getTowableVehicleNear = function() return stock end,
    walkToTrailer = function(_, tractor, attachment, action)
        assert(action.tractor == tractor and action.attachment == attachment)
        walked = action
    end,
}
ISAttachTrailerToVehicle = {new = function(_, p, tractor, trailer, a, b)
    assert(p == player and a == "trailerTruck" and b == a)
    return {tractor=tractor, trailer=trailer, attachment=a}
end}

function testPetyarbuilt()
    local standard = vehicle(AcesW900.trailer, 0, 0)
    local extended = vehicle(AcesW900.extended, 0, 0)
    local wrongFloor = vehicle(AcesW900.extended, 0, 1)
    local other = vehicle("Base.SemiTrailerLowBed", 0, 0)
    local w900 = vehicle("Base.SemiTruck", 10, 0)
    for _, id in ipairs({"ATAPetyarbuilt", "ATAPetyarbuiltSleeper", "ATAPetyarbuiltSleeperLong"}) do
        local tractor = vehicle("Base." .. id, 12, 0)
        local square = tractor:getCurrentSquare()
        vehicles = {tractor, standard, extended, wrongFloor, other, w900}
        for _, trailer in ipairs({standard, extended}) do
            tractor.target = trailer
            assert(AcesW900.petyarbuiltTractor(trailer) == tractor)
            walked = nil
            AcesW900.couplePetyarbuilt(player, trailer)
            assert(walked and walked.trailer == trailer and walked.tractor == tractor)
        end
        stock = other
        assert(ISVehicleTrailerUtils.getTowableVehicleNear(square, tractor, "trailerTruck", "trailerTruck") == other)
        stock = nil
        assert(not ISVehicleTrailerUtils.getTowableVehicleNear(square, tractor, "trailer", "trailerTruck"))
        settings = true
        assert(not AcesW900.petyarbuiltTractor(extended))
        settings = nil
        extended.towedBy = w900
        assert(not AcesW900.petyarbuiltTractor(extended))
        extended.towedBy = nil
        tractor.target = wrongFloor
        assert(not ISVehicleTrailerUtils.getTowableVehicleNear(square, tractor, "trailerTruck", "trailerTruck"))
        tractor.target = other
        assert(not ISVehicleTrailerUtils.getTowableVehicleNear(square, tractor, "trailerTruck", "trailerTruck"))
        tractor.target = nil
        w900.target = extended
        assert(not ISVehicleTrailerUtils.getTowableVehicleNear(square, w900, "trailerTruck", "trailerTruck"))
    end
    print("PASS scoped Petyarbuilt fifth-wheel lookup, native validation and attach action")
end
