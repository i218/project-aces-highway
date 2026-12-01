local callbacks, updates, sent = {}, {}, {}
require=function() end
isClient=function() return true end
getText=function(key) return key end
Events=setmetatable({}, {})
for _,name in ipairs({"OnServerCommand","OnFillWorldObjectContextMenu","OnTick","OnGameStart"}) do
    Events[name]={Add=function(callback) callbacks[name]=callback end}
end
local square={getZ=function() return 0 end}
local player={getCurrentSquare=function() return square end,getVehicle=function() end,
    getX=function() return 0 end,getY=function() return 0 end,setHaloNote=function() end}
getPlayer=function() return player end
getSpecificPlayer=getPlayer
local function vehicle(id,script,x)
    return {getId=function() return id end,getScriptName=function() return script end,getX=function() return x end,getY=function() return 0 end,
        getCurrentSquare=function() return square end,getPartById=function()
            return {setModelVisible=function(_,id,visible) updates[#updates+1]={id,visible} end}
        end}
end
local trailer,plane=vehicle(12,"Base.AcesW900AircraftTrailer",1),vehicle(13,"Base.VSCF16Block40",3)
local vehicles={trailer,plane}
AcesW900={workshopAircraft={},channel="AcesW900",lastSlot=function(v) return v==trailer and 0 or -1 end,
    isTransportAircraft=function(v) return v==plane end,petyarbuiltTractor=function() end}
getVehicleById=function(id) if id==12 then return trailer end end
getScriptManager=function() return {getVehicle=function(_,s) return s=="Base.VSCF16Block40" or s=="Base.VSCRafaleB" end} end
getCell=function() return {getVehicles=function() return {iterator=function()
    local i=0
    return {hasNext=function() return i<#vehicles end,next=function() i=i+1;return vehicles[i] end}
end} end} end
sendClientCommand=function(_,mod,verb,args) sent[#sent+1]={mod=mod,verb=verb,args=args} end
ISVehicleMenu={getVehicleDisplayName=function(v) return v:getScriptName() end}
local function menu()
    local self={rows={}}
    function self:addOption(text,target,callback)
        local row={text=text,target=target,callback=callback}
        self.rows[#self.rows+1]=row
        return row
    end
    function self:addSubMenu(row,child) row.child=child end
    return self
end
ISContextMenu={getNew=function() return menu() end}
local function response(action,result,cargoStatus)
    callbacks.OnServerCommand("AcesW900","result",{action=action,trailer=12,slot=0,result=result,cargoStatus=cargoStatus})
end
function testHighwayClient()
    response("view","loaded:Base.VSCF16Block40")
    assert(#updates==2 and updates[1][1]=="covered" and updates[2][1]=="wrap")
    response("view","loaded:Base.VSCF16Block40")
    assert(#updates==2)
    response("view","loaded:Base.VSCRafaleB")
    assert(#updates==5 and not updates[3][2] and not updates[4][2] and updates[5][1]=="rafale" and updates[5][2])
    response("view","empty")
    assert(#updates==6 and updates[6][1]=="rafale" and not updates[6][2])
    response("view","empty","empty")
    local context=menu()
    callbacks.OnFillWorldObjectContextMenu(0,context,nil,false)
    local row=context.rows[1].child.rows[1]
    assert(row.text=="IGUI_AcesW900_loadAircraft", "first context menu failed to use the synchronized empty slot");row.callback()
    assert(sent[#sent].verb=="load" and sent[#sent].args.aircraft==13)
    local token=string.rep("a",36)
    response("view","loaded:Base.VSCF16Block40",token)
    context=menu()
    callbacks.OnFillWorldObjectContextMenu(0,context,nil,false)
    local unload=context.rows[1].child.rows
    assert(#unload==3, "menu did not refresh after remote loading")
    for idx,side in ipairs({-1,1,0}) do
        unload[idx].callback()
        assert(sent[#sent].verb=="unload" and sent[#sent].args.side==side and sent[#sent].args.token==token)
    end
    response("view","empty","empty")
    context=menu()
    callbacks.OnFillWorldObjectContextMenu(0,context,nil,false)
    assert(context.rows[1].child.rows[1].text=="IGUI_AcesW900_loadAircraft",
        "remote unloading left a stale receipt in the menu")
    print("PASS Highway portable client cargo visuals and load/three unload menu commands")
end
