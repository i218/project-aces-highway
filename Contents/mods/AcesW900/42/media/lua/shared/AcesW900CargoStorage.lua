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
AcesW900.f16 = "Base.VSCF16Block40"

local function record(car)
    local records = ModData.get(recordsName)
    return records and records[tostring(car)..":0"]
end

function S.available()
    return cargo ~= nil
end

function S.status(car)
    return cargo and cargo.status(car, 0) or "unavailable"
end

function S.script(car)
    if cargo then return cargo.script(car, 0) end
end

function S.hasReserveCan(car, receipt)
    -- Read the item from the saved aircraft, including aircraft loaded by older Highway builds.
    local row = record(car)
    if not row or row.receipt ~= receipt then return false end
    local part = row.state.portable.parts.GYFuelCan
    return part and part.item and part.item.kind == "Base.PetrolCan" or false
end

function S.isPacked(car, receipt, default)
    local row = record(car)
    if not row or row.receipt ~= receipt or not row.metadata or row.metadata.highwayPacked == nil then return default end
    return row.metadata.highwayPacked
end

function S.setPacked(car, receipt, packed)
    local row = record(car)
    if not row or row.receipt ~= receipt or S.status(car) ~= receipt
        or S.script(car) ~= AcesW900.f16 then return false end
    row.metadata = row.metadata or {}
    row.metadata.highwayPacked = packed
    return true
end

function S.mass(car)
    local row=record(car)
    if not row then return 0 end
    local mass=row.metadata and row.metadata.highwayMass
    if mass then return mass end
    local script=getScriptManager():getVehicle(row.state.portable.script)
    return script and script:getMass() or 0
end

function S.load(car, vehicle, level)
    return cargo and cargo.load(car, 0, vehicle, level, {highwayMass=vehicle:getMass()}) or "unavailable"
end

function S.unload(car, receipt, x, y, level, heading, length, width)
    return cargo and cargo.unload(car, 0, receipt, x, y, level, heading, length, width) or "unavailable"
end

function S.tick(now)
    if cargo then cargo.tick(now) end
end

return S
