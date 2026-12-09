-- Simplified account-wide SavedVariables configuration manager (v1.0.0 / schemaVersion 3).
-- Strictly preserves all historical root tables (characters, telemetry, mapTime, companions,
-- luck, hud, buffWatch, globalUI, profiles, professionProgress, merchant) strictly read-only
-- so TigerUI import and external tools (tools/tigerio_stats) stay 100% intact.
local _, toolbox = ...
local Safe = toolbox.Safe
local Events = toolbox.Events

local DB = {}
toolbox.DB = DB

local SCHEMA_VERSION = 3
local initialized = false

local SECTION_ALIASES = {
    tentMonitor = "tent",
}

local function normalizeSection(section)
    return SECTION_ALIASES[section] or section
end

local function copyTable(src)
    if type(src) ~= "table" then return src end
    local out = {}
    for k, v in pairs(src) do out[k] = copyTable(v) end
    return out
end

local function defaultConfig()
    return {
        tent = {
            enabled = true,
            tentCapPct = 20,         -- 20 (资深探险帐篷) | 5 (制皮营地帐篷)
            remindThreshold = 0,     -- 0 (耗尽 <0.5%) | 5 | 10 | "cap"
            displayMode = "remind",  -- "remind" | "always"
            watchSleepBag = false,   -- 可选：舒适睡袋 (+3% 经验)
            watchFoodBuff = false,   -- 可选：进食充分 (+5% 杀怪经验)
            chatAlert = true,
            soundAlert = true,
            hideInCombat = true,
            x = nil,
            y = nil,
        },
        leveling = {
            gearHints = true,
            levelUpSummary = true,
            lowDurabilityPct = 30,   -- 0 表示关闭
            lowBagSlots = 4,         -- 0 表示关闭
            mailRecipients = true,
        },
        merchant = {
            sellJunk = false,
            autoRepair = false,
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

-- One-time read-only migration from v2 profiles or v1 per-char merchant records into v3 db.config.
local function seedFromPrevious(db, guid)
    local cfg = defaultConfig()
    if type(db) ~= "table" then return cfg end

    -- 1. Try v2 active profile first (read-only copy)
    local profileName = (type(db.profileKeys) == "table" and guid and db.profileKeys[guid]) or "Default"
    local prof = type(db.profiles) == "table" and (db.profiles[profileName] or db.profiles.Default)
    if type(prof) == "table" then
        if type(prof.merchant) == "table" then
            if type(prof.merchant.sellJunk) == "boolean" then cfg.merchant.sellJunk = prof.merchant.sellJunk end
            if type(prof.merchant.autoRepair) == "boolean" then cfg.merchant.autoRepair = prof.merchant.autoRepair end
        end
        if type(prof.leveling) == "table" then
            if type(prof.leveling.gearHints) == "boolean" then cfg.leveling.gearHints = prof.leveling.gearHints end
            if type(prof.leveling.mailRecipients) == "boolean" then cfg.leveling.mailRecipients = prof.leveling.mailRecipients end
        end
        if type(prof.tentMonitor) == "table" then
            for k, v in pairs(prof.tentMonitor) do
                if cfg.tent[k] ~= nil or k == "x" or k == "y" then cfg.tent[k] = v end
            end
        end
        return cfg
    end

    -- 2. Fallback to v1 per-character merchant table (read-only copy)
    local legacyM = guid and type(db.merchant) == "table" and type(db.merchant.characters) == "table"
        and db.merchant.characters[guid]
    if type(legacyM) == "table" then
        if type(legacyM.sellJunk) == "boolean" then cfg.merchant.sellJunk = legacyM.sellJunk end
        if type(legacyM.autoRepair) == "boolean" then cfg.merchant.autoRepair = legacyM.autoRepair end
    end
    return cfg
end

function DB.Ensure()
    if type(TigerioForeverToolboxDB) ~= "table" then TigerioForeverToolboxDB = {} end
    local db = TigerioForeverToolboxDB
    local guid = Safe.playerGUID()

    if type(db.config) ~= "table" then
        db.config = seedFromPrevious(db, guid)
    else
        db.config = mergeDefaults(db.config, defaultConfig())
    end
    db.schemaVersion = SCHEMA_VERSION
    initialized = true
    return db
end

function DB.GetConfig()
    local db = DB.Ensure()
    return db.config
end

function DB.Get(section, key, fallback)
    local cfg = DB.GetConfig()
    local sec = normalizeSection(section)
    if type(cfg[sec]) == "table" and cfg[sec][key] ~= nil then
        return cfg[sec][key]
    end
    return fallback
end

function DB.Set(section, key, value)
    local cfg = DB.GetConfig()
    local sec = normalizeSection(section)
    if type(cfg[sec]) ~= "table" then cfg[sec] = {} end
    cfg[sec][key] = value
    Events.Emit("CONFIG_CHANGED", sec, key, value)
    return true
end

function DB.Reset()
    if Safe.inCombat() then return false, "战斗中无法重置设置" end
    local db = DB.Ensure()
    db.config = defaultConfig()
    if type(toolbox.refreshTentMonitor) == "function" then pcall(toolbox.refreshTentMonitor) end
    if type(toolbox.refreshLevelingPrep) == "function" then pcall(toolbox.refreshLevelingPrep) end
    if type(toolbox.setGearHintsEnabled) == "function" then pcall(toolbox.setGearHintsEnabled, true) end
    if type(toolbox.setMailRecipientsEnabled) == "function" then pcall(toolbox.setMailRecipientsEnabled, true) end
    Events.Emit("CONFIG_CHANGED", "reset")
    return true, "已恢复全部练级工具默认设置"
end

-- Backwards-compatible aliases
DB.GetOption = DB.Get
DB.RecordOption = DB.Set

Events.RegisterEvent("CoreDB", "PLAYER_LOGIN", function()
    DB.Ensure()
end)
