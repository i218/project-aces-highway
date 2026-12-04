require "AcesW900"
local Lights = require "AcesW900TrailerLights"
local nextUpdate = 0

Events.OnTick.Add(function()
    local now = getTimestampMs()
    local cell = getCell()
    if not cell or now < nextUpdate then return end
    nextUpdate = now + 75
    local vehicles = cell:getVehicles():iterator()
    while vehicles:hasNext() do
        local trailer = vehicles:next()
        if AcesW900.isTrailer(trailer) then
            Lights.update(trailer,trailer:getScriptName() == AcesW900.extended)
        end
    end
end)

Events.OnGameStart.Add(function() nextUpdate = 0 end)
