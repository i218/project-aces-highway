require "Vehicles/ISUI/ISCarMechanicsOverlay"

local overlay = ISCarMechanicsOverlay
local imageX = 10

local function register(script, prefix, wheelInset, toolboxInset, frontAxle, rearAxle, toolboxY, rightTop, rightBottom)
    overlay.CarList["Base." .. script] = { imgPrefix = prefix, x = imageX, y = 0 }

    local function add(id, image, x, y, width, height)
        local part = overlay.PartList[id]
        if not part then
            part = { img = image, vehicles = {} }
            overlay.PartList[id] = part
        end
        part.vehicles = part.vehicles or {}
        part.vehicles[prefix] = { x = x + imageX, y = y, x2 = x + imageX + width, y2 = y + height }
    end

    for i = 1, 2 do
        local left = i == 1
        local side = left and "Left" or "Right"
        local suffix = left and "left" or "right"
        local wheelX = left and wheelInset or 263 - wheelInset - 16
        local suspensionX = left and wheelX - 27 or wheelX + 22
        local toolboxX = left and toolboxInset or 263 - toolboxInset - 18
        add("TireFront" .. side, "wheel_front_" .. suffix, wheelX, frontAxle - 12, 16, 24)
        add("TireRear" .. side, "wheel_rear_" .. suffix, wheelX, rearAxle - 12, 16, 24)
        add("SuspensionFront" .. side, "suspension_front_" .. suffix, suspensionX, frontAxle - 7, 21, 14)
        add("SuspensionRear" .. side, "suspension_rear_" .. suffix, suspensionX, rearAxle - 7, 21, 14)
        local top = left and toolboxY - 17 or rightTop
        local height = left and 34 or rightBottom - rightTop
        add(left and "AcesW900ToolboxL" or "AcesW900ToolboxR", "toolbox_" .. suffix, toolboxX, top, 18, height)
    end
end

register("AcesW900AircraftTrailer", "acesw900_short_", 79, 64, 402, 439, 201, 179, 378)
register("AcesW900AircraftTrailerExtended", "acesw900_extended_", 73, 58, 418, 450, 227, 204, 396)
