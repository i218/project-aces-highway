AcesW900TrailerKeys = {}
local Keys = AcesW900TrailerKeys
local scripts = { "AcesW900AircraftTrailer", "AcesW900AircraftTrailerExtended" }
local labelIds = { "IGUI_AcesW900_keyShort", "IGUI_AcesW900_keyExtended" }
local english = { "Highway Semitrailer Key", "Highway Extended Semitrailer Key" }
local fallback = {}
local palette = { 0.20, 1.00, 0.64 }
local pending = setmetatable({}, { __mode = "k" })
local trailers = setmetatable({}, { __mode = "v" })
local callback = "AcesW900TrailerKeys.created"
local originalCreate

function Keys.track(trailer)
    local id = trailer:getKeyId()
    if id >= 0 then trailers[id] = trailer end
end

local function keyLabel(index)
    local label = getTextOrNull(labelIds[index])
    if label then return label end
    -- A dedicated server may start without the mod translations in Translator.
    local language = getCore():getOptionLanguageName() or "EN"
    if not fallback[language] then
        local labels = {}
        fallback[language] = labels
        local reader = getModFileReader("AceProjectHighway", "media/lua/shared/Translate/" .. language .. "/IG_UI.json", false)
        if reader then
            local line = reader:readLine()
            while line do
                local id, value = string.match(line, '^%s*"(IGUI_AcesW900_key%w+)"%s*:%s*"([^"]+)"')
                if id then labels[id] = value end
                line = reader:readLine()
            end
            reader:close()
        end
    end
    return fallback[language][labelIds[index]] or english[index]
end

local function variant(item)
    local saved = item:getModData().AcesW900TrailerKey
    if scripts[saved] then return saved end
    local trailer = trailers[item:getKeyId()]
    local name = item:getDisplayName()
    for index, script in ipairs(scripts) do
        if trailer and trailer:getKeyId() == item:getKeyId() and trailer:getScriptName() == "Base." .. script then
            return index
        end
        local translation = "IGUI_VehicleName" .. script
        local legacySuffix = " - " .. translation
        local localizedSuffix = " - " .. getText(translation)
        if string.sub(name, -#legacySuffix) == legacySuffix
            or string.sub(name, -#localizedSuffix) == localizedSuffix then
            return index
        end
    end
end

function Keys.style(item)
    if not item or item:getFullType() ~= "Base.CarKey" then return end
    local index = variant(item)
    if not index then return end
    item:getModData().AcesW900TrailerKey = index
    local label = keyLabel(index)
    local shade = palette[(math.abs(item:getKeyId()) % #palette) + 1]
    local color = item:getColor()
    local changed = false
    if not item:isCustomName() and item:getDisplayName() ~= label then
        item:setName(label)
        changed = true
    end
    if not item:isCustomColor()
        or math.abs(color:getRedFloat() - shade) > 0.005
        or math.abs(color:getGreenFloat() - shade) > 0.005
        or math.abs(color:getBlueFloat() - shade) > 0.005 then
        item:setColor(Color.new(shade, shade, shade))
        item:setColorRed(shade)
        item:setColorGreen(shade)
        item:setColorBlue(shade)
        item:setCustomColor(true)
        changed = true
    end
    local container = changed and item:getContainer()
    if container then
        container:setDrawDirty(true)
        container:setDirty(true)
    end
end

function Keys.created(item)
    local create = _G
    if originalCreate then
        for key in string.gmatch(originalCreate, "[^.]+") do
            create = type(create) == "table" and create[key] or nil
        end
        if type(create) == "function" and create ~= Keys.created then create(item) end
    end
    if item then pending[item] = true end
end

local function install()
    local item = ScriptManager.instance:getItem("Base.CarKey")
    if not item or item:getLuaCreate() == callback then return end
    -- Core may already have wrapped an earlier installation of this callback.
    local accessCards = VSC and VSC.AccessCards
    if item:getLuaCreate() == "VSC.AccessCards.created" and accessCards and accessCards.originalCreate == callback then return end
    originalCreate = item:getLuaCreate()
    item:setLuaCreate(callback)
end

Events.OnGameBoot.Add(install)
Events.OnGameStart.Add(install)
Events.OnServerStarted.Add(install)
Events.OnTick.Add(function()
    -- Native key creation assigns the vehicle ID, label and tint after LuaCreate returns.
    for key in pairs(pending) do
        Keys.style(key)
        pending[key] = nil
    end
end)

if not isServer() then
    Events.OnRefreshInventoryWindowContainers.Add(function(page, stage)
        if stage ~= "end" or not page.inventoryPane then return end
        local container = page.inventoryPane.inventory
        if not container then return end
        local keys = container:getAllType("CarKey")
        for i = 0, keys:size() - 1 do Keys.style(keys:get(i)) end
    end)
end

return Keys
