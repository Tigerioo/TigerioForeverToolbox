-- Unified SavedVariables manager and Profile system for TigerioForeverToolbox v0.3.0.
-- Preserves ALL legacy root tables (characters, telemetry, mapTime, companions, luck,
-- mailRecipients, AND historical UI keys such as hud/globalUI/buffWatch/actionBarRows)
-- strictly intact so TigerUI can read-only import them and tools/tigerio_stats stays 100% compatible.
local _, toolbox = ...
local Safe = toolbox.Safe
local Events = toolbox.Events

local DB = {}
toolbox.DB = DB

local SCHEMA_VERSION = 2
local DEFAULT_PROFILE = "Default"
local initialized = false

local function copyTable(src)
    if type(src) ~= "table" then return src end
    local out = {}
    for k, v in pairs(src) do out[k] = copyTable(v) end
    return out
end

local function defaultProfile()
    return {
        merchant = {
            sellJunk = false,
            autoRepair = false,
        },
        leveling = {
            gearHints = true,
            mailRecipients = true,
        },
    }
end

local function mergeDefaults(target, defaults)
    if type(target) ~= "table" then return copyTable(defaults) end
    for k, v in pairs(defaults) do
        if type(v) == "table" then
            if type(target[k]) ~= "table" then target[k] = copyTable(v)
            else mergeDefaults(target[k], v) end
        elseif target[k] == nil then
            target[k] = v
        end
    end
    return target
end

local function seedProfileFromLegacy(db, guid)
    local profile = defaultProfile()
    if type(db) ~= "table" or not guid then return profile end
    local m = type(db.merchant) == "table" and type(db.merchant.characters) == "table"
        and db.merchant.characters[guid]
    if type(m) == "table" then
        if type(m.sellJunk) == "boolean" then profile.merchant.sellJunk = m.sellJunk end
        if type(m.autoRepair) == "boolean" then profile.merchant.autoRepair = m.autoRepair end
    end
    return profile
end

function DB.Ensure()
    if type(TigerioForeverToolboxDB) ~= "table" then TigerioForeverToolboxDB = {} end
    local db = TigerioForeverToolboxDB
    local guid = Safe.playerGUID()

    if type(db.profiles) ~= "table" then db.profiles = {} end
    if type(db.profileKeys) ~= "table" then db.profileKeys = {} end

    if not db.profiles[DEFAULT_PROFILE] then
        db.profiles[DEFAULT_PROFILE] = seedProfileFromLegacy(db, guid)
    end
    for name, profile in pairs(db.profiles) do
        db.profiles[name] = mergeDefaults(profile, defaultProfile())
    end

    local isNewBinding = false
    if guid then
        local chosen = db.profileKeys[guid]
        if type(chosen) ~= "string" or not db.profiles[chosen] then
            db.profileKeys[guid] = DEFAULT_PROFILE
            isNewBinding = (db.schemaVersion == SCHEMA_VERSION)
        end
    end
    db.schemaVersion = SCHEMA_VERSION
    initialized = true
    return db, isNewBinding
end

function DB.GetActiveProfileName()
    local db = DB.Ensure()
    local guid = Safe.playerGUID()
    local name = guid and db.profileKeys[guid]
    if type(name) == "string" and db.profiles[name] then return name end
    return DEFAULT_PROFILE
end

function DB.GetProfile(name)
    local db = DB.Ensure()
    local target = name or DB.GetActiveProfileName()
    if type(db.profiles[target]) ~= "table" then target = DEFAULT_PROFILE end
    return db.profiles[target], target
end

function DB.ListProfiles()
    local db = DB.Ensure()
    local names = {}
    for name in pairs(db.profiles) do names[#names + 1] = name end
    table.sort(names, function(a, b)
        if a == DEFAULT_PROFILE then return true end
        if b == DEFAULT_PROFILE then return false end
        return a < b
    end)
    return names
end

-- Pushes active Toolbox profile values to retained leveling/merchant modules.
function DB.ApplyProfileToModules()
    if Safe.inCombat() then
        Events.RunOutOfCombat("DB.ApplyProfileToModules", DB.ApplyProfileToModules)
        return false, "战斗中已加入脱战队列"
    end
    local profile = DB.GetProfile()
    local function trySet(fnName, ...)
        local fn = toolbox[fnName]
        if type(fn) == "function" then pcall(fn, ...) end
    end

    trySet("setMerchantOption", "sellJunk", profile.merchant.sellJunk == true)
    trySet("setMerchantOption", "autoRepair", profile.merchant.autoRepair == true)
    trySet("setGearHintsEnabled", profile.leveling.gearHints ~= false)
    trySet("setMailRecipientsEnabled", profile.leveling.mailRecipients ~= false)

    Events.Emit("PROFILE_CHANGED", DB.GetActiveProfileName())
    return true
end

function DB.SetProfile(name)
    if Safe.inCombat() then return false, "战斗中无法切换方案" end
    if type(name) ~= "string" or name == "" then return false, "方案名称无效" end
    local db = DB.Ensure()
    if type(db.profiles[name]) ~= "table" then return false, "未找到该配置方案" end
    local guid = Safe.playerGUID()
    if not guid then return false, "角色数据暂不可用" end
    db.profileKeys[guid] = name
    return DB.ApplyProfileToModules()
end

function DB.CreateProfile(name, sourceName)
    if Safe.inCombat() then return false, "战斗中无法新建方案" end
    if type(name) ~= "string" then return false, "请输入方案名称" end
    name = name:match("^%s*(.-)%s*$")
    if name == "" or #name > 32 then return false, "方案名称长度需为 1-32 个字符" end
    local db = DB.Ensure()
    if db.profiles[name] then return false, "方案已存在" end
    local source = sourceName and db.profiles[sourceName] or DB.GetProfile()
    db.profiles[name] = mergeDefaults(copyTable(source), defaultProfile())
    local guid = Safe.playerGUID()
    if guid then db.profileKeys[guid] = name end
    return DB.ApplyProfileToModules()
end

function DB.CopyProfile(sourceName)
    if Safe.inCombat() then return false, "战斗中无法复制方案" end
    local db = DB.Ensure()
    if type(sourceName) ~= "string" or not db.profiles[sourceName] then return false, "源方案不存在" end
    local currentName = DB.GetActiveProfileName()
    if sourceName == currentName then return false, "不能复制当前方案到自身" end
    db.profiles[currentName] = mergeDefaults(copyTable(db.profiles[sourceName]), defaultProfile())
    return DB.ApplyProfileToModules()
end

function DB.DeleteProfile(name)
    if Safe.inCombat() then return false, "战斗中无法删除方案" end
    if name == DEFAULT_PROFILE then return false, "默认方案不可删除" end
    local db = DB.Ensure()
    if not db.profiles[name] then return false, "方案不存在" end
    if name == DB.GetActiveProfileName() then return false, "请先切换到其他方案再删除" end
    db.profiles[name] = nil
    for guid, bound in pairs(db.profileKeys) do
        if bound == name then db.profileKeys[guid] = DEFAULT_PROFILE end
    end
    Events.Emit("PROFILE_CHANGED", DB.GetActiveProfileName())
    return true
end

function DB.ResetProfile()
    if Safe.inCombat() then return false, "战斗中无法重置方案" end
    local db = DB.Ensure()
    local name = DB.GetActiveProfileName()
    -- Reset only Toolbox's retained keys so historical UI keys remain untouched for TigerUI import.
    local profile = db.profiles[name]
    if type(profile) ~= "table" then profile = {} end
    local fresh = defaultProfile()
    profile.merchant = fresh.merchant
    profile.leveling = fresh.leveling
    db.profiles[name] = profile
    return DB.ApplyProfileToModules()
end

function DB.RecordOption(section, key, value)
    if not initialized then return end
    local profile = DB.GetProfile()
    if type(profile[section]) ~= "table" then profile[section] = {} end
    profile[section][key] = value
end

function DB.GetOption(section, key, fallback)
    local profile = DB.GetProfile()
    if type(profile[section]) == "table" and profile[section][key] ~= nil then
        return profile[section][key]
    end
    return fallback
end

local pendingNewAltSync = false

Events.RegisterEvent("CoreDB", "PLAYER_LOGIN", function()
    local _, isNewBinding = DB.Ensure()
    if isNewBinding then pendingNewAltSync = true end
end)

Events.RegisterEvent("CoreDB", "PLAYER_ENTERING_WORLD", function()
    if pendingNewAltSync then
        pendingNewAltSync = false
        DB.ApplyProfileToModules()
    end
end)
