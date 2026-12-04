local Alignment = {}
local physicsLevelHeight = 2.44949
local restingHeight = 0.415
local alternatives = {}
for dx = -10, 10 do
    for dy = -10, 10 do
        local distance = dx*dx + dy*dy
        if distance > 0 and distance <= 100 then
            alternatives[#alternatives+1] = {dx,dy,distance}
        end
    end
end
table.sort(alternatives,function(a,b) return a[3] < b[3] end)

local function clearance(cell, trailer, obstacles, x, y, level, forwardX, forwardY, length, width)
    local radius = math.ceil(length + width + 1)
    local tileMargin = 0.5 * (math.abs(forwardX) + math.abs(forwardY))
    local tiles = {}
    for sy = math.floor(y) - radius, math.floor(y) + radius do
        for sx = math.floor(x) - radius, math.floor(x) + radius do
            local dx,dy = sx + 0.5 - x,sy + 0.5 - y
            if math.abs(dx*forwardX + dy*forwardY) < length + tileMargin
                and math.abs(dx*forwardY - dy*forwardX) < width + tileMargin then
                local square = cell:getGridSquare(sx,sy,level)
                if not square or not square:TreatAsSolidFloor() or square:isWaterSquare()
                    or square:isSolid() or square:isSolidTrans() then return end
                local objects = square:getMovingObjects()
                for i = 0, objects:size() - 1 do
                    if objects:get(i) ~= trailer then return end
                end
                local occupant = square:getVehicleContainer()
                if occupant and occupant ~= trailer then return end
                for _, vehicle in ipairs(obstacles) do
                    if vehicle:isIntersectingSquare(square) then return end
                end
                local north,west = tiles[sx..":"..(sy-1)],tiles[(sx-1)..":"..sy]
                if (north and square:isSomethingTo(north)) or (west and square:isSomethingTo(west)) then return end
                tiles[sx..":"..sy] = square
            end
        end
    end
    return cell:getGridSquare(math.floor(x),math.floor(y),level)
end

function Alignment.apply(trailer, level)
    if trailer:getVehicleTowedBy() or trailer:getVehicleTowing() then return "alignDetach" end
    if trailer:getCurrentAbsoluteSpeedKmHour() >= .8 then return "stop" end

    local cell = getCell()
    local x,y = trailer:getX(),trailer:getY()
    local origin = trailer:getWorldPos(0,0,0,Vector3f.new())
    local nose = trailer:getWorldPos(0,0,1,Vector3f.new())
    local dx,dy = nose:x()-origin:x(),nose:y()-origin:y()
    local length = math.sqrt(dx*dx+dy*dy)
    if length < 0.1 then dx,dy,length = 0,1,1 end
    dx,dy = dx/length,dy/length
    local yaw = math.deg(math.atan2(dx,dy))
    -- Cover the visible deck, including the coupling tongue at the front.
    local script = trailer:getScript()
    local deck = script:getShadowExtents()
    local extents = script:getExtents()
    local originalCenter = script:getShadowOffset():y()
    local back = math.min(-6.93,originalCenter-deck:y()/2)
    local front = trailer:getScriptName() == "Base.AcesW900AircraftTrailerExtended" and 8.63 or 7.31
    local halfLength,halfWidth = (front-back)/2,extents:x()/2
    local centerOffset = (front+back)/2
    local obstacles = {}
    local iter = cell:getVehicles():iterator()
    while iter:hasNext() do
        local vehicle = iter:next()
        if vehicle ~= trailer and not vehicle:isRemovedFromWorld()
            and (vehicle:getX()-x)^2 + (vehicle:getY()-y)^2 < 36^2 then
            obstacles[#obstacles + 1] = vehicle
        end
    end

    local function placement(tx, ty)
        local floor = clearance(cell,trailer,obstacles,tx + dx*centerOffset,ty + dy*centerOffset,
            level,dx,dy,halfLength,halfWidth)
        return floor and cell:getGridSquare(math.floor(tx),math.floor(ty),level)
    end

    local tx,ty = x,y
    local square = placement(tx,ty)
    for _, offset in ipairs(alternatives) do
        if square then break end
        local lx,ly = offset[1],offset[2]
        tx,ty = x + ly*dx + lx*dy,y + ly*dy - lx*dx
        square = placement(tx,ty)
    end
    if not square then return "alignNoGround" end

    -- Move the original vehicle so its key, cargo receipt and persistent ID stay together.
    local pose = trailer:getWorldTransform(Transform.new())
    local native = pose:getOrigin()
    local nx, nz = native:x(), native:z()
    -- Reset the native basis directly. The Euler getters can report zero on a flipped hull.
    pose:setIdentity()
    native:set(nx + tx - origin:x(), (level + restingHeight)*physicsLevelHeight,
        nz + ty - origin:y())
    trailer:setWorldTransform(pose)
    trailer:setAngles(0,yaw,0)
    trailer:setX(tx)
    trailer:setY(ty)
    trailer:setZ(level)
    trailer:setLastX(tx)
    trailer:setLastY(ty)
    trailer:setCurrentSquare(square)
    return "aligned"
end

return Alignment
