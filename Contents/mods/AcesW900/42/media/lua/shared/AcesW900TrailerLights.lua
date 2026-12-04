local Lights = {}
local shown = setmetatable({}, {__mode="k"})

function Lights.update(trailer, extended)
    local part = trailer:getPartById("AcesW900Lamps")
    if not part then return end
    local tractor = trailer:getVehicleTowedBy()
    local markers = tractor ~= nil and tractor:getHeadlightsOn()
    local stops = tractor ~= nil and tractor:getStoplightsOn()
    local previous = shown[part]
    local suffix = extended and "Extended" or "Standard"
    if not previous or previous.markers ~= markers then part:setModelVisible("markers"..suffix,markers) end
    if not previous or previous.stops ~= stops then part:setModelVisible("stops"..suffix,stops) end
    if not previous or previous.markers ~= markers or previous.stops ~= stops then
        shown[part] = {markers=markers,stops=stops}
    end
    return markers, stops
end

return Lights
