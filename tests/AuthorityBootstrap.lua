local C
local statusHit, loadHit, unloadHit, viewHit
local trailer = { getScriptName=function() return "Base.AcesW900AircraftTrailer" end }
local extended = { getScriptName=function() return "Base.AcesW900AircraftTrailerExtended" end }
local stock = { getScriptName=function() return "Base.SemiTrailerCartrailer" end }
local aircraft = {}
local token = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
local square = {getZ=function() return 0 end}
local player = {getCurrentSquare=function() return square end, isDead=function() return false end,
    getX=function() return 0 end, getY=function() return 0 end}
for id, vehicle in ipairs({trailer,extended}) do
    vehicle.getSqlId = function() return id end
    vehicle.getCurrentSquare = function() return square end
    vehicle.getX = function() return 0 end
    vehicle.getY = function() return 0 end
    vehicle.isRemovedFromWorld = function() return false end
end
local tick, client
Events = {OnTick={Add=function(fn) tick=fn end}, OnSpawnVehicleEnd={Add=function() end}}
isClient = function() return client == true end
getTimestampMs = function() return 0 end
local legacy = true
local stored = "empty"
AcesW900 = {storage={
    available=function() return false end, legacy=function() return legacy end,
    status=function() return stored end, script=function() return "Base.VSCF16Block40" end,
    tick=function() end,
}}
function require(name)
    if name == "AcesW900WorkshopAircraft" then return {} end
    if name == "AcesW900WorkshopAircraftParked" then return function() return true end end
    if name == "AcesW900TrailerKeys" then return { track=function() end, style=function() end } end
    assert(name == "AcesW900CargoStorage")
end
getVehicleById = function(id) return ({[12]=trailer,[13]=stock,[14]=aircraft,[15]=extended})[id] end
AcesW900CargoStatus = function(p,v,slot)
    assert(p==player and (v==trailer and slot==0 or v==extended and slot==2))
    statusHit=true
    return "empty"
end
AcesW900CargoLoad = function(p,v,a,slot)
    assert(p==player and v==trailer and a==aircraft and slot==0)
    loadHit=slot
    return "busy"
end
AcesW900CargoUnload = function(p,v,t,side,slot)
    assert(p==player and t==token and (v==trailer and slot==0 or v==extended and slot==1))
    unloadHit=side
    return side==0 and "unsafeGround" or "busy"
end
AcesW900CargoView = function(p,v)
    assert(p==player)
    if v==extended then return "empty" end
    assert(v==trailer)
    viewHit=true
    return "loaded"
end
function testW900()
    C=AcesW900
    assert(C.handle(player,"load",{trailer=13,aircraft=14})=="tooFar" and not loadHit)
    assert(C.handle(player,"status",{trailer=12})=="empty" and statusHit)
    assert(C.handle(player,"view",{trailer=12})=="loaded" and viewHit)
    assert(C.handle(player,"load",{trailer=12,aircraft=14})=="busy" and loadHit)
    assert(C.handle(player,"unload",{trailer=12,token="bad",side=0})=="unavailable" and not unloadHit)
    for _,side in ipairs({-1,1,0}) do
        assert(C.handle(player,"unload",{trailer=12,token=token,side=side})==(side==0 and "unsafeGround" or "busy"))
        assert(unloadHit==side)
    end
    local queued, ready = 0, false
    local hidden = {}
    local cargo = {setModelVisible=function(_, model, show)
        assert((model=="covered" or model=="wrap" or model=="rafale") and not show)
        hidden[model]=true
    end}
    AcesW900EnsureTrailerKey = function(v)
        assert(v == trailer)
        queued = queued + 1
        return ready
    end
    client = true
    C.initCargo(trailer, cargo)
    assert(hidden.covered and hidden.wrap and hidden.rafale)
    client = false
    tick()
    assert(queued == 0)
    C.initCargo(trailer, cargo)
    tick()
    assert(queued == 1)
    ready = true
    tick()
    tick()
    assert(queued == 2)

    local inArea, open, lid = false, false, {}
    local part = {
        getArea=function() return "AcesW900ToolboxL" end,
        getInventoryItem=function() return lid end,
        getDoor=function() return {isOpen=function() return open end} end,
    }
    trailer.isInArea = function(_, area, p) assert(area=="AcesW900ToolboxL" and p==player) return inArea end
    assert(not C.toolboxAccess(trailer, part, player))
    inArea = true
    assert(not C.toolboxAccess(trailer, part, player))
    open = true
    assert(C.toolboxAccess(trailer, part, player))
    open, lid = false, nil
    assert(C.toolboxAccess(trailer, part, player))
    print("PASS authoritative one-time key queue and side toolbox access")
    assert(C.handle(player,"unload",{trailer=12,token=token,side=2})=="unavailable" and unloadHit==0)
    assert(C.handle(player,"load",{trailer=12,aircraft=16,slot=1})=="unavailable")
    assert(C.handle(player,"load",{trailer=15,aircraft=16,slot=3})=="unavailable")
    assert(C.handle(player,"load",{trailer=15,aircraft=16,slot=1})=="unavailable" and loadHit==0)
    assert(C.handle(player,"load",{trailer=15,aircraft=16,slot=2})=="unavailable" and loadHit==0)
    assert(C.handle(player,"unload",{trailer=15,slot=1,token=token,side=-1})=="busy" and unloadHit==-1)
    assert(C.handle(player,"status",{trailer=15,slot=2})=="empty")
    assert(C.handle(player,"view",{trailer=15})=="empty")
    print("PASS W900 server command bounds, isolation from stock W900 trailer, cargo visuals and unload refusal")
    legacy = false
    assert(C.handle(player,"view",{trailer=12})=="empty")
    stored = token
    local visual, reserveCan, menuStatus = C.handle(player,"view",{trailer=12})
    assert(visual=="loaded:Base.VSCF16Block40" and not reserveCan and menuStatus==token)
    player.getX = function() return 20 end
    visual, reserveCan, menuStatus = C.handle(player,"view",{trailer=12})
    assert(visual=="loaded:Base.VSCF16Block40" and menuStatus==nil)
    player.getX = function() return 0 end
    assert(C.handle(player,"unload",{trailer=12,side=1,token=token})=="unavailable")
    assert(C.handle(player,"status",{trailer=12})==token)
    legacy = true
    AcesW900CargoStatus = nil
    assert(C.handle(player,"status",{trailer=12})=="busy")
    print("PASS Lua cargo remains visible with an older Core and legacy cargo stays reserved without Zombie Buddy")
end
