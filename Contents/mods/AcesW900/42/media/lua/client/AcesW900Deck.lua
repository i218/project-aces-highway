require "AcesW900"

-- Local coordinates of the flat decking, shared by mouse picking and walking.
local decks = {
    [AcesW900.trailer] = {width=1.74, back=-6.79, front=6.79},
    [AcesW900.extended] = {width=2.088, back=-6.79, front=8.0122},
}
local height = .402
local decksRegistered = false
local D = {}
AcesW900.deck = D

function D.registerWalkSurfaces()
    if decksRegistered or not VSCRegisterAircraftWalkSurface then return end
    for script, deck in pairs(decks) do
        local w, b, f = deck.width, deck.back, deck.front
        local surface = {-w,height,b, w,height,b, w,height,f, -w,height,b, w,height,f, -w,height,f}
        -- The bridge requires a second triangle array. A zero-area triangle excludes no decking.
        VSCRegisterAircraftWalkSurface(script, surface, {0,0,0, 0,0,0, 0,0,0})
    end
    decksRegistered = true
end

local function projectedCorner(vehicle, playerIndex, x, z, position)
    vehicle:getWorldPos(x,height,z,position)
    local wx, wy, wz = position:x(), position:y(), position:z()
    return {isoToScreenX(playerIndex,wx,wy,wz),isoToScreenY(playerIndex,wx,wy,wz)}
end

function D.containsScreenPoint(vehicle, playerIndex, sx, sy)
    local deck = decks[vehicle:getScriptName()]
    if not deck then return false end
    local w, b, f = deck.width, deck.back, deck.front
    local p = Vector3f.new()
    local corners = {
        projectedCorner(vehicle,playerIndex,-w,b,p), projectedCorner(vehicle,playerIndex,w,b,p),
        projectedCorner(vehicle,playerIndex,w,f,p), projectedCorner(vehicle,playerIndex,-w,f,p),
    }
    local positive, negative = false, false
    for i, a in ipairs(corners) do
        local c = corners[i % 4 + 1]
        local cross = (c[1]-a[1])*(sy-a[2])-(c[2]-a[2])*(sx-a[1])
        positive = positive or cross > .01
        negative = negative or cross < -.01
        if positive and negative then return false end
    end
    return positive or negative
end

function D.distanceSquared(vehicle, x, y)
    local deck = decks[vehicle:getScriptName()]
    local p = vehicle:getLocalPos(x, y, vehicle:getZ(), Vector3f.new())
    local dx = math.max(0, math.abs(p:x())-deck.width)
    local dz = math.max(0, deck.back-p:z(), p:z()-deck.front)
    return dx*dx+dz*dz
end

return D
