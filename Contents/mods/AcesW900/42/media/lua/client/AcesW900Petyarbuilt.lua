require "AcesW900"
require "Vehicles/ISVehicleTrailerUtils"
require "Vehicles/TimedActions/ISAttachTrailerToVehicle"

local M = AcesW900
local pin = "trailerTruck"
local tractors = {
    ["Base.ATAPetyarbuilt"] = true,
    ["Base.ATAPetyarbuiltSleeper"] = true,
    ["Base.ATAPetyarbuiltSleeperLong"] = true,
}

local function compatible(tractor, trailer, level)
    local tractorSquare, trailerSquare = tractor:getCurrentSquare(), trailer:getCurrentSquare()
    return tractorSquare and trailerSquare
        and tractorSquare:getZ() == level and trailerSquare:getZ() == level
        and not tractor:getVehicleTowing() and not tractor:getVehicleTowedBy()
        and not trailer:getVehicleTowing() and not trailer:getVehicleTowedBy()
        and tractor:canAttachTrailer(trailer, pin, pin)
end

local stockNear = ISVehicleTrailerUtils.getTowableVehicleNear
function ISVehicleTrailerUtils.getTowableVehicleNear(square, tractor, attachmentA, attachmentB)
    local result = stockNear(square, tractor, attachmentA, attachmentB)
    if result or attachmentA ~= pin or attachmentB ~= pin or not tractors[tractor:getScriptName()] then
        return result
    end

    -- A semitrailer's kingpin can line up while the vehicle centres are
    -- farther apart than the stock six-tile search. The native hitch
    -- distance, alignment and physics checks still decide whether it can attach.
    local vehicles = getCell():getVehicles():iterator()
    local nearest, distance = nil, 17^2
    local x, y, level = tractor:getX(), tractor:getY(), square:getZ()
    while vehicles:hasNext() do
        local trailer = vehicles:next()
        if M.lastSlot(trailer) >= 0 then
            local d = (trailer:getX()-x)^2 + (trailer:getY()-y)^2
            if d < distance and compatible(tractor, trailer, level) then
                nearest, distance = trailer, d
            end
        end
    end
    return nearest
end

function M.petyarbuiltTractor(trailer)
    if isClient() and getServerOptions():getBoolean("DisableTrailerTowing") then return end
    if M.lastSlot(trailer) < 0 or trailer:getVehicleTowedBy() or trailer:getVehicleTowing() then return end
    local square = trailer:getCurrentSquare()
    if not square then return end
    local vehicles = getCell():getVehicles():iterator()
    while vehicles:hasNext() do
        local tractor = vehicles:next()
        if tractors[tractor:getScriptName()] and compatible(tractor, trailer, square:getZ())
            and ISVehicleTrailerUtils.getTowableVehicleNear(tractor:getCurrentSquare(), tractor, pin, pin) == trailer then
            return tractor
        end
    end
end

function M.couplePetyarbuilt(player, trailer)
    if player:getVehicle() then return end
    local tractor = M.petyarbuiltTractor(trailer)
    if not tractor then return end
    local action = ISAttachTrailerToVehicle:new(player, tractor, trailer, pin, pin)
    ISVehicleTrailerUtils.walkToTrailer(player, tractor, pin, action)
end
