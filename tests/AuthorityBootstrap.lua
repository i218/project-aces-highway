local C

local trailer = { getScriptName=function() return "Base.AcesW900AircraftTrailer" end }
local extended = { getScriptName=function() return "Base.AcesW900AircraftTrailerExtended" end }
local stock = { getScriptName=function() return "Base.SemiTrailerCartrailer" end }
local aircraft = {}
local token = "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
local square = {getZ=function() return 0 end}
local player = {getCurrentSquare=function() return square end, isDead=function() return false end,
    getX=function() return 0 end, getY=function() return 0 end, getVehicle=function() end}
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
isServer = function() return false end
getTimestampMs = function() return 0 end

local stored = "empty"
local available, packed = false, false
AcesW900 = {f16="Base.VSCF16Block40",storage={
    available=function() return available end,
    status=function() return stored end, script=function() return "Base.VSCF16Block40" end,
    isPacked=function() return packed end,
    setPacked=function(_,_,value) packed=value;return true end,
    tick=function() end,
}}
function require(name)
    if name == "AcesW900WorkshopAircraft" then return {} end
    if name == "AcesW900WorkshopAircraftParked" then return function() return true end end
    if name == "AcesW900TrailerKeys" then return { track=function() end, style=function() end } end
    if name == "AcesW900TrailerAlignment" then return { apply=function() return "aligned" end } end
    if name == "AcesW900RealUSADisplay" then return { status=function() return nil end } end
    assert(name == "AcesW900CargoStorage" or name == "VSC/Registry")
end
getVehicleById = function(id) return ({[12]=trailer,[13]=stock,[14]=aircraft,[15]=extended})[id] end
function testW900()
    C = AcesW900
    assert(C.handle(player,"load",{trailer=13,aircraft=14})=="tooFar")
    assert(C.handle(player,"status",{trailer=12})=="empty")
    assert(C.handle(player,"status",{trailer=15,slot=2})=="unavailable")
    assert(C.handle(player,"unload",{trailer=15,slot=1,token=token,side=-1})=="unavailable")
    assert(C.handle(player,"unload",{trailer=12,token="bad",side=0})=="unavailable")
    assert(C.handle(player,"unload",{trailer=12,token=token,side=2})=="unavailable")
    assert(C.handle(player,"view",{trailer=15})=="empty")
    stored = token
    local visual, reserveCan, menuStatus = C.handle(player,"view",{trailer=12})
    assert(visual=="loaded:Base.VSCF16Block40" and not reserveCan and menuStatus==token)
    player.getX = function() return 20 end
    visual, reserveCan, menuStatus = C.handle(player,"view",{trailer=12})
    assert(visual=="loaded:Base.VSCF16Block40" and menuStatus==nil)
    player.getX = function() return 0 end
    assert(C.handle(player,"unload",{trailer=12,side=1,token=token})=="unavailable")
    assert(C.handle(player,"status",{trailer=12})==token)

    available=true
    trailer.getVehicleTowedBy=function() end
    trailer.isStopped=function() return true end
    trailer.getUpVectorDot=function() return 1 end
    trailer.getForwardVector=function() return {x=function() return 0 end,z=function() return 1 end} end
    Vector3f={new=function() return {} end}
    local visible, packView
    C.publishCargoView=function(_,view,_,_,isPacked) visible,packView=view,isPacked end
    assert(C.handle(player,"pack",{trailer=12,token=token})=="packed" and packView)
    assert(C.handle(player,"unpack",{trailer=12,token=token})=="unpacked" and not packView)
    C.storage.unload=function()
        assert(visible=="pending","the trailer must be hidden before spawning the aircraft")
        return "unsafeGround"
    end
    assert(C.handle(player,"unload",{trailer=12,side=1,token=token})=="unsafeGround")
    assert(visible=="loaded:Base.VSCF16Block40", "a rejected unload must restore the deck copy")
    C.storage.unload=function()
        assert(visible=="pending","the trailer must be hidden before spawning the aircraft")
        stored="busy"
        return "busy"
    end
    assert(C.handle(player,"unload",{trailer=12,side=1,token=token})=="busy" and visible=="pending")

    local modData, key = {}, {}
    local created, storedKey, entered, opened = 0, nil, false, false
    local door = {setLocked=function(_, locked) opened=not locked end}
    local box = {
        haveThisKeyId=function(_, id) assert(id==123) return storedKey end,
        AddItem=function(_, item) assert(item==key); storedKey=item; return item end,
    }
    local part = {getDoor=function() return door end, getItemContainer=function() return box end}
    trailer.getPartById=function(_, id) assert(id=="AcesW900ToolboxL") return part end
    trailer.getModData=function() return modData end
    trailer.getKeyId=function() return 123 end
    trailer.getCurrentKey=function() end
    trailer.getKeySpawned=function() return false end
    trailer.createVehicleKey=function() created=created+1; return key end
    trailer.setPreviouslyEntered=function(_, value) entered=value end
    trailer.transmitModData=function() end
    local cargo={setModelVisible=function(_, _, visible) assert(not visible) end}
    client = true
    C.initCargo(trailer,cargo)
    client = false
    tick()
    assert(created==0)
    C.initCargo(trailer,cargo)
    tick()
    assert(created==1 and storedKey==key and opened and entered and modData.AcesW900KeyProvisioned)
    storedKey = nil
    C.initCargo(trailer,cargo)
    tick()
    assert(created==1 and not storedKey)
    modData.AcesW900KeyProvisioned = nil
    trailer.getKeySpawned = function() return true end
    C.initCargo(trailer,cargo)
    tick()
    assert(created==1 and not storedKey and modData.AcesW900KeyProvisioned)

    local inArea, open, lid = false, false, {}
    local doorPart = {
        getArea=function() return "AcesW900ToolboxL" end,
        getInventoryItem=function() return lid end,
        getDoor=function() return {isOpen=function() return open end} end,
    }
    trailer.isInArea = function(_, area, p) assert(area=="AcesW900ToolboxL" and p==player) return inArea end
    assert(not C.toolboxAccess(trailer, doorPart, player))
    inArea = true
    assert(not C.toolboxAccess(trailer, doorPart, player))
    open = true
    assert(C.toolboxAccess(trailer, doorPart, player))
    open, lid = false, nil
    assert(C.toolboxAccess(trailer, doorPart, player))
    print("PASS Lua keys, toolbox access and current cargo routing")
end
