local callbacks, updates, sent = {}, {}, {}
require=function(name) if name=="AcesW900Deck" then return AcesW900.deck end end
isClient=function() return true end
getText=function(key) return key end
Events=setmetatable({}, {})
for _,name in ipairs({"OnServerCommand","OnFillWorldObjectContextMenu","OnTick","OnGameStart"}) do
    Events[name]={Add=function(callback) callbacks[name]=callback end}
end
local square={getZ=function() return 0 end}
local playerX,playerY=0,0
local player={getCurrentSquare=function() return square end,getVehicle=function() end,
    getX=function() return playerX end,getY=function() return playerY end,setHaloNote=function() end,
    getPlayerNum=function() return 0 end}
getPlayer=function() return player end
getSpecificPlayer=getPlayer
local function vehicle(id,script,x)
    local cargo={setModelVisible=function(_,model,visible) updates[#updates+1]={model,visible} end}
    return {getId=function() return id end,getScriptName=function() return script end,getX=function() return x end,getY=function() return 0 end,
        getCurrentSquare=function() return square end,getPartById=function(_,part)
            if part=="AcesW900Cargo" then return cargo end
        end}
end
local trailer,plane=vehicle(12,"Base.AcesW900AircraftTrailer",1),vehicle(13,"Base.VSCF16Block40",3)
local extended=vehicle(14,"Base.AcesW900AircraftTrailerExtended",1)
for _,item in ipairs({trailer,extended}) do
    item.getZ=function() return 0 end
    item.getWorldPos=function(self,x,y,z,out)
        out.wx,out.wy,out.wz=self:getX()+z,-x,y
        return out
    end
    item.getLocalPos=function(self,x,y,_,out)
        out.wx,out.wy,out.wz=-y,0,x-self:getX()
        return out
    end
end
Vector3f={new=function()
    return {x=function(p) return p.wx end,y=function(p) return p.wy end,z=function(p) return p.wz end}
end}
isoToScreenX=function(_,x,y) return (x-y)*10 end
isoToScreenY=function(_,x,y,z) return (x+y)*5-z*20 end
getCore=function() return {getZoom=function() return 1 end} end
local picked
IsoObjectPicker={Instance={PickVehicle=function() return picked end}}
local vehicles={trailer,plane}
AcesW900={f16="Base.VSCF16Block40",workshopAircraft={},channel="AcesW900",trailer=trailer:getScriptName(),extended=extended:getScriptName(),
    realUSADisplay={cargoId="Highway.RealUSAF16",findNearby=function() return {{x=5,y=6}} end},
    isTrailer=function(v) return v==trailer or v==extended end,
    isTransportAircraft=function(v) return v==plane end,petyarbuiltTractor=function() end}
getVehicleById=function(id) if id==12 then return trailer elseif id==14 then return extended end end
getScriptManager=function() return {getVehicle=function(_,s) return s=="Base.VSCF16Block40" or s=="Base.VSCRafaleB" end} end
getCell=function() return {getVehicles=function() return {iterator=function()
    local i=0
    return {hasNext=function() return i<#vehicles end,next=function() i=i+1;return vehicles[i] end}
end} end} end
sendClientCommand=function(_,mod,verb,args) sent[#sent+1]={mod=mod,verb=verb,args=args} end
getTexture=function(path) return path end
ISVehicleMenu={getVehicleDisplayName=function(v) return v:getScriptName() end,
    getVehicleToInteractWith=function() return picked end,FillPartMenu=function() end}
local function menu()
    local self={rows={},requestX=10,requestY=5-.402*20}
    function self:addOption(text,target,callback)
        local row={text=text,target=target,callback=callback}
        self.rows[#self.rows+1]=row
        return row
    end
    function self:addSubMenu(row,child) row.child=child end
    function self:addSlice(text,icon,callback) self:addOption(text,nil,callback) end
    return self
end
ISContextMenu={getNew=function() return menu() end}
local function response(action,result,cargoStatus,packed)
    callbacks.OnServerCommand("AcesW900","result",{action=action,trailer=12,slot=0,result=result,cargoStatus=cargoStatus,packed=packed})
end
function testHighwayClient()
    response("view","loaded:Base.VSCF16Block40")
    assert(#updates==1 and updates[1][1]=="assembled" and updates[1][2])
    response("view","loaded:Base.VSCF16Block40")
    assert(#updates==1)
    response("view","loaded:Base.VSCRafaleB")
    assert(#updates==3 and not updates[2][2] and updates[3][1]=="rafale" and updates[3][2])
    response("view","empty")
    assert(#updates==4 and updates[4][1]=="rafale" and not updates[4][2])
    response("view","empty","empty")
    local context=menu()
    callbacks.OnFillWorldObjectContextMenu(0,context,nil,false)
    local row=context.rows[1].child.rows[1]
    assert(row.text=="IGUI_AcesW900_loadAircraft", "first context menu failed to use the synchronized empty slot");row.callback()
    assert(sent[#sent].verb=="load" and sent[#sent].args.aircraft==13)
    local align=context.rows[1].child.rows[2]
    assert(align.text=="IGUI_AcesW900_align")
    align.callback()
    assert(sent[#sent].verb=="align" and sent[#sent].args.trailer==12)
    local token=string.rep("a",36)
    response("view","loaded:Base.VSCF16Block40",token)
    context=menu()
    callbacks.OnFillWorldObjectContextMenu(0,context,nil,false)
    local unload=context.rows[1].child.rows
    assert(#unload==5, "menu did not refresh after remote loading")
    for idx,side in ipairs({-1,1,0}) do
        unload[idx].callback()
        assert(sent[#sent].verb=="unload" and sent[#sent].args.side==side and sent[#sent].args.token==token)
    end
    response("view","empty","empty")
    context=menu()
    callbacks.OnFillWorldObjectContextMenu(0,context,nil,false)
    assert(context.rows[1].child.rows[1].text=="IGUI_AcesW900_loadAircraft",
        "remote unloading left a stale receipt in the menu")
    local radial=menu()
    ISVehicleMenu.FillPartMenu(0,nil,radial,trailer)
    assert(#radial.rows==1 and radial.rows[1].text=="IGUI_AcesW900_loadAircraft")
    radial.rows[1].callback()
    assert(sent[#sent].verb=="load" and sent[#sent].args.aircraft==13)
    response("view","loaded:Base.VSCF16Block40",token)
    radial=menu()
    ISVehicleMenu.FillPartMenu(0,nil,radial,trailer)
    assert(#radial.rows==4)
    for i,side in ipairs({-1,1,0}) do
        radial.rows[i].callback()
        assert(sent[#sent].verb=="unload" and sent[#sent].args.side==side and sent[#sent].args.token==token)
    end
    assert(radial.rows[4].text=="IGUI_AcesW900_pack")
    radial.rows[4].callback()
    assert(sent[#sent].verb=="pack" and sent[#sent].args.token==token)
    local transition=#updates
    response("view","loaded:Base.VSCF16Block40",token,true)
    assert(#updates==transition+2 and updates[transition+1][1]=="assembled" and not updates[transition+1][2])
    assert(updates[transition+2][1]=="packed" and updates[transition+2][2])
    local cargo=trailer:getPartById("AcesW900Cargo")
    cargo:setModelVisible("packed",false)
    AcesW900.invalidateCargoModels(trailer)
    response("view","loaded:Base.VSCF16Block40",token,true)
    assert(updates[#updates][1]=="packed" and updates[#updates][2],
        "An unchanged manifest must restore models after part initialization")
    radial=menu()
    ISVehicleMenu.FillPartMenu(0,nil,radial,trailer)
    assert(radial.rows[4].text=="IGUI_AcesW900_unpack")
    response("view","pending","busy")
    assert(updates[#updates][1]=="packed" and not updates[#updates][2])
    radial=menu()
    ISVehicleMenu.FillPartMenu(0,nil,radial,plane)
    assert(#radial.rows==0)
    playerX,playerY=8,-2
    assert(ISVehicleMenu.getVehicleToInteractWith(player)==trailer)
    picked=plane
    assert(ISVehicleMenu.getVehicleToInteractWith(player)==plane)
    picked=nil

    for _,v in ipairs({trailer,extended}) do
        local front=v==trailer and 6.78 or 8
        local edge=v==trailer and 1.73 or 2.08
        local function click(x,z)
            local wx,wy=v:getX()+z,-x
            return AcesW900.deck.containsScreenPoint(v,0,isoToScreenX(0,wx,wy),isoToScreenY(0,wx,wy,.402))
        end
        assert(click(edge,front) and click(-edge,-6.78))
        assert(not click(edge+.35,0) and not click(0,front+.35))
    end
    local oldContext=menu()
    callbacks.OnFillWorldObjectContextMenu(0,oldContext,nil,false)
    assert(#oldContext.rows==1)
    local corner=menu()
    corner.requestX=isoToScreenX(0,7.78,-1.73,.402)
    corner.requestY=isoToScreenY(0,7.78,-1.73,.402)
    callbacks.OnFillWorldObjectContextMenu(0,corner,nil,false)
    assert(#corner.rows==1)
    corner=menu()
    corner.requestX=999
    callbacks.OnFillWorldObjectContextMenu(0,corner,nil,false)
    assert(#corner.rows==0)
    local registered={}
    VSCRegisterAircraftWalkSurface=function(script,triangles,excluded)
        assert(#triangles==54 and #excluded==0 and not registered[script])
        registered[script]=triangles
    end
    AcesW900.deck.registerWalkSurfaces()
    AcesW900.deck.registerWalkSurfaces()
    assert(registered[AcesW900.trailer][2]==.400 and registered[AcesW900.extended][9]==8.0122)
    assert(registered[AcesW900.trailer][45]==7.305 and registered[AcesW900.extended][45]==7.305*1.18)
    callbacks.OnServerCommand("AcesW900","result",{action="view",trailer=14,result="empty",cargoStatus="empty"})
    radial=menu()
    ISVehicleMenu.FillPartMenu(0,nil,radial,extended)
    local option=radial.rows[#radial.rows]
    assert(option.text=="IGUI_AcesW900_loadRealUSADisplay")
    option.callback()
    assert(sent[#sent].verb=="loadDisplay" and sent[#sent].args.x==5 and sent[#sent].args.y==6)
    local before=#updates
    callbacks.OnServerCommand("AcesW900","result",{action="view",trailer=14,result="loaded:Highway.RealUSAF16",cargoStatus=token})
    assert(#updates==before+1 and updates[before+1][1]=="assembled")
    print("PASS Highway client sync, stock V and Viewpoint radial proxy, entire deck picking and walk registration")
end
