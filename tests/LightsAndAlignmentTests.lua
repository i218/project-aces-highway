local align = require "AcesW900TrailerAlignment"
local lights = require "AcesW900TrailerLights"

local function position(x,y,z)
    local v = {}
    function v:x() return x end
    function v:y() return y end
    function v:z() return z end
    function v:set(a,b,c) x,y,z = a,b,c end
    return v
end

Vector3f = {new=function() return position(0,0,0) end}
Transform = {new=function()
    local origin = position(0,0,0)
    return {getOrigin=function() return origin end,setIdentity=function(p) p.upright=true; origin:set(0,0,0) end}
end}

local function runCase(extended, name, options)
    local level = options.level or 0
    local scriptName = "Base.AcesW900AircraftTrailer"..(extended and "Extended" or "")
    local deck = {}
    function deck:getShadowExtents() return position(extended and 4.28 or 3.54,extended and 14.81 or 14.65,0) end
    function deck:getShadowOffset() return position(0,extended and .61 or 0,0) end
    function deck:getExtents() return position(extended and 4.35 or 3.62,0,0) end
    local trailer = {x=20.5,y=20.5,z=level,up=options.up or 1,identity="persisted",height=options.height or 0}
    function trailer:getX() return self.x end
    function trailer:getY() return self.y end
    function trailer:getVehicleTowedBy() return options.attached end
    function trailer:getVehicleTowing() return nil end
    function trailer:getCurrentAbsoluteSpeedKmHour() return options.moving and 5 or 0 end
    function trailer:getScript() return deck end
    function trailer:getScriptName() return scriptName end
    function trailer:getWorldPos(_,_,forward) return position(self.x,self.y+forward,self.z) end
    function trailer:getWorldTransform(p)
        p:getOrigin():set(self.x,self.height,self.y)
        return p
    end
    function trailer:setWorldTransform(p) self.height=p:getOrigin():y(); self.up=p.upright and 1 or self.up end
    function trailer:setAngles(_,yaw,_) self.yaw=yaw end
    function trailer:setX(v) self.x=v end
    function trailer:setY(v) self.y=v end
    function trailer:setZ(v) self.z=v end
    function trailer:setLastX(v) self.lastX=v end
    function trailer:setLastY(v) self.lastY=v end
    function trailer:setCurrentSquare(s) self.square=s end
    local obstacle = {getX=function() return 20 end,getY=function() return 20 end,isRemovedFromWorld=function() return false end}
    function obstacle:isIntersectingSquare(s) return math.abs(s.x-20)<=1 and math.abs(s.y-20)<=1 end
    local vehicles = options.vehicle and {trailer,obstacle} or {trailer}
    local squares = {}
    local cell = {}
    function cell:getVehicles()
        return {iterator=function() local i=0;return {
            hasNext=function() return i<#vehicles end,next=function() i=i+1;return vehicles[i] end}
        end}
    end
    function cell:getGridSquare(x,y,z)
        if options.void or z~=level then return end
        local key=x..":"..y
        if squares[key] then return squares[key] end
        local sq={x=x,y=y,z=z}
        function sq:TreatAsSolidFloor() return true end
        function sq:isWaterSquare() return false end
        function sq:isSolid() return false end
        function sq:isSolidTrans() return false end
        function sq:getMovingObjects() return {size=function() return 0 end} end
        function sq:getVehicleContainer() return nil end
        function sq:isSomethingTo(other) return options.wall and self.x==20 and other.x==19 end
        squares[key]=sq
        return sq
    end
    getCell=function() return cell end
    local expected=options.result or "aligned"
    assert(align.apply(trailer, level)==expected,name)
    assert(trailer.identity=="persisted",name)
    if expected=="aligned" then
        assert(trailer.up==1 and trailer.z==level and trailer.square.z==level,name)
        assert(math.abs(trailer.height-(level+.415)*2.44949)<.0001,name)
        assert(trailer.lastX==trailer.x and trailer.lastY==trailer.y,name)
        if options.wall or options.vehicle then
            assert(trailer.x~=20.5 or trailer.y~=20.5,name)
        else
            assert(trailer.x==20.5 and trailer.y==20.5,name)
        end
    else
        assert(trailer.x==20.5 and trailer.y==20.5 and not trailer.square,name)
    end
end

function RunHighwayLightsAndAlignment()
    for _,extended in ipairs({false,true}) do
        runCase(extended,"normal",{})
        runCase(extended,"on its side",{up=0})
        runCase(extended,"upside down with zero apparent yaw",{up=-1})
        runCase(extended,"sunk below a valid floor",{height=-.4})
        runCase(extended,"inside a wall",{wall=true})
        runCase(extended,"jammed in another vehicle",{vehicle=true})
        runCase(extended,"jammed at a wall against another vehicle",{wall=true,vehicle=true})
        runCase(extended,"basement and inverted",{level=-1,up=-1})
        runCase(extended,"elevated floor",{level=1})
        runCase(extended,"nowhere safe",{void=true,result="alignNoGround"})
        runCase(extended,"still attached",{attached=true,result="alignDetach"})
        runCase(extended,"still moving",{moving=true,result="stop"})
        local models, writes={},0
        local part={setModelVisible=function(_,name,on) models[name]=on; writes=writes+1 end}
        local tractor={head=false,brake=false}
        function tractor:getHeadlightsOn() return self.head end
        function tractor:getStoplightsOn() return self.brake end
        local attached = tractor
        local trailer={getPartById=function() return part end,getVehicleTowedBy=function() return attached end}
        local suffix=extended and "Extended" or "Standard"
        lights.update(trailer,extended)
        tractor.head=true
        lights.update(trailer,extended)
        assert(models["markers"..suffix] and not models["stops"..suffix])
        tractor.brake=true
        tractor.head=false
        lights.update(trailer,extended)
        assert(models["stops"..suffix] and not models["markers"..suffix])
        tractor.head=true
        lights.update(trailer,extended)
        assert(models["stops"..suffix] and models["markers"..suffix])
        local count=writes
        lights.update(trailer,extended)
        assert(writes==count)
        attached=nil
        lights.update(trailer,extended)
        assert(not models["markers"..suffix] and not models["stops"..suffix])
    end
    print("PASS both Highway trailers: 12 alignment cases and linked marker/stop lights")
end
