local Alignment = {}
local physicsLevelHeight = 2.44949
local restingHeight = 0.385
local directions = {{1,0},{-1,0},{0,1},{0,-1},{1,1},{1,-1},{-1,1},{-1,-1}}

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
    if not trailer:isStopped() then return "stop" end

    local cell = getCell()
    local x,y = trailer:getX(),trailer:getY()
    local origin = trailer:getWorldPos(0,0,0,Vector3f.new())
    local nose = trailer:getWorldPos(0,0,1,Vector3f.new())
    local dx,dy = nose:x()-origin:x(),nose:y()-origin:y()
    local length = math.sqrt(dx*dx+dy*dy)
    if length < 0.1 then dx,dy,length = 0,1,1 end
    dx,dy = dx/length,dy/length
    local yaw = math.deg(math.atan2(dx,dy))
    -- These dimensions follow the deck instead of the expanded vehicle bounds.
    local script = trailer:getScript()
    local deck = script:getShadowExtents()
    local halfLength,halfWidth = deck:y()/2,deck:x()/2
    local centerOffset = script:getShadowOffset():y()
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
    for distance = 1, 7 do
        if square then break end
        for _, direction in ipairs(directions) do
            local lx,ly = direction[1]*distance,direction[2]*distance
            if lx == 0 or ly == 0 or distance <= 5 then
                tx,ty = x + ly*dx + lx*dy,y + ly*dy - lx*dx
                square = placement(tx,ty)
                if square then break end
            end
        end
    end
    if not square then return "unsafeGround" end

    -- Move the original vehicle so its key, cargo receipt and persistent ID stay together.
    trailer:setAngles(0,yaw,0)
    local pose = trailer:getWorldTransform(Transform.new())
    local native = pose:getOrigin()
    native:set(native:x() + tx - origin:x(), (level + restingHeight)*physicsLevelHeight,
        native:z() + ty - origin:y())
    trailer:setWorldTransform(pose)
    trailer:setX(tx)
    trailer:setY(ty)
    trailer:setZ(level)
    trailer:setLastX(tx)
    trailer:setLastY(ty)
    trailer:setCurrentSquare(square)
    return "aligned"
end

return Alignment
