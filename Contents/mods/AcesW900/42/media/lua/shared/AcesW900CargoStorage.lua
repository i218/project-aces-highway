require "VSC/VehicleCargo"
AcesW900 = AcesW900 or {}

local recordsName = "AcesW900CargoLuaV1"
local cargo = VSC and VSC.VehicleCargo and VSC.VehicleCargo.new({
    records = recordsName,
    journal = "AcesW900CargoPlacements",
    marker = "AcesW900PortableCargoReceipt",
    log = "[Aces Highway]",
    missingAircraft = "missingAircraft",
    isAircraft = function() return true end,
    restored = function(vehicle) vehicle:getModData().VSCFlightState = nil end,
})
local S = {}
AcesW900.storage = S

function S.available()
    return cargo ~= nil
end

function S.legacy(car, slot)
    local suffix = slot ~= 0 and "-cart-"..slot or ""
    return checkSaveFileExists and checkSaveFileExists("AcesW900Cargo/"..car..suffix..".bin")
end

function S.status(car, slot)
    return cargo and cargo.status(car, slot) or "unavailable"
end

function S.script(car, slot)
    if cargo then return cargo.script(car, slot) end
end

function S.hasReserveCan(car, receipt)
    -- Read the item from the saved aircraft, including aircraft loaded by older Highway builds.
    local records = ModData.get(recordsName)
    local row = records and records[tostring(car)..":0"]
    if not row or row.receipt ~= receipt then return false end
    local part = row.state.portable.parts.GYFuelCan
    return part and part.item and part.item.kind == "Base.PetrolCan" or false
end

function S.load(car, vehicle, level)
    return cargo and cargo.load(car, 0, vehicle, level) or "unavailable"
end

function S.unload(car, receipt, x, y, level, heading, length, width)
    return cargo and cargo.unload(car, 0, receipt, x, y, level, heading, length, width) or "unavailable"
end

function S.tick(now)
    if cargo then cargo.tick(now) end
end

return S
