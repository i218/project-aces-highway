require "AcesW900"
local Lights = require "AcesW900TrailerLights"
local nextUpdate = 0
local sources = {}
local position = Vector3f.new()

local function remove(entry)
    entry.cell:removeLamppost(entry.light)
end

local function clear()
    for _, lamps in pairs(sources) do
        for _, entry in pairs(lamps) do remove(entry) end
    end
    sources = {}
    nextUpdate = 0
end

local function updatePoint(lamps, id, trailer, cell, x, height, z, level, colour)
    trailer:getWorldPos(x,height,z,position)
    local wx, wy = position:x(), position:y()
    local old = lamps[id]
    if wx == wx and wy == wy and math.abs(wx) < math.huge and math.abs(wy) < math.huge then
        wx, wy = math.floor(wx), math.floor(wy)
        if cell:getGridSquare(wx,wy,level) then
            if old and old.cell == cell and old.x == wx and old.y == wy and old.level == level and old.colour == colour then return end
            local light = IsoLightSource.new(wx,wy,level,colour[1],colour[2],colour[3],colour[4])
            cell:addLamppost(light)
            lamps[id] = {cell=cell,light=light,x=wx,y=wy,level=level,colour=colour}
            if old then remove(old) end
            return
        end
    end
    if old then remove(old); lamps[id] = nil end
end

local marker, brake, amber = {.43,.045,.025,2}, {.87,.055,.03,3}, {.46,.20,.035,2}

Events.OnTick.Add(function()
    local now = getTimestampMs()
    local cell = getCell()
    if not cell then
        if next(sources) then clear() end
        return
    end
    if now < nextUpdate then return end
    nextUpdate = now + 75
    local vehicles = cell:getVehicles():iterator()
    local seen = {}
    while vehicles:hasNext() do
        local trailer = vehicles:next()
        if AcesW900.isTrailer(trailer) then
            local extended = trailer:getScriptName() == AcesW900.extended
            local markers, stops = Lights.update(trailer,extended)
            local square = trailer:getCurrentSquare()
            if square and (markers or stops) then
                seen[trailer] = true
                local lamps = sources[trailer] or {}
                sources[trailer] = lamps
                local width, level = extended and 1.2 or 1, square:getZ()
                for side = -1, 1, 2 do
                    updatePoint(lamps,side,trailer,cell,side*(stops and 1.33 or 1.54)*width,.217,-6.9,level,stops and brake or marker)
                    if markers then
                        updatePoint(lamps,2*side,trailer,cell,side*1.82*width,.274,-3.15,level,amber)
                    elseif lamps[2*side] then
                        remove(lamps[2*side]); lamps[2*side] = nil
                    end
                end
            end
        end
    end
    for trailer, lamps in pairs(sources) do
        if not seen[trailer] then
            for _, entry in pairs(lamps) do remove(entry) end
            sources[trailer] = nil
        end
    end
end)

Events.OnGameStart.Add(clear)
if Events.OnMainMenuEnter then Events.OnMainMenuEnter.Add(clear) end
