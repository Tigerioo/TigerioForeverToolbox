-- Unified SavedVariables manager, Profile system, and idempotent v1 -> v2 migration.
-- Preserves legacy root tables (characters, telemetry, mapTime, companions, luck, mailRecipients)
-- so existing data and external tools (tools/tigerio_stats) stay 100% compatible.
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
        globalUI = {
            map = true,
            chat = true,
            group = true,
            partyFrames = false,
            progress = true,
            micro = true,
            questPlateColor = true,
        },
        actionBars = {
            mode = "nativeStyle", -- "native" | "nativeStyle" | "customRows"
            styleHide = true,
            styleHover = true,
            rows = 1,
            hoverAll = false,
        },
        focusFrame = {
            enabled = true,
        },
        bagCooldown = {
            enabled = true,
        },
        topBuffScale = {
            enabled = true,
            scale = 1.3,
        },
        merchant = {
            sellJunk = false,
            autoRepair = false,
        },
        leveling = {
            gearHints = true,
            serviceHints = true,
            mailRecipients = true,
        },
        chatFilter = {
            keyword = "",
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

    local g = type(db.globalUI) == "table" and type(db.globalUI.characters) == "table" and db.globalUI.characters[guid]
    if type(g) == "table" then
        for _, key in ipairs({"map", "chat", "group", "partyFrames", "progress", "micro", "questPlateColor"}) do
            if type(g[key]) == "boolean" then profile.globalUI[key] = g[key] end
        end
    end

    local abRows = type(db.actionBarRows) == "table" and type(db.actionBarRows.characters) == "table"
        and db.actionBarRows.characters[guid]
    local abStyle = type(db.actionBarStyle) == "table" and type(db.actionBarStyle.characters) == "table"
        and db.actionBarStyle.characters[guid]
    if type(abRows) == "table" then
        if Safe.finite(abRows.rows) and abRows.rows >= 1 and abRows.rows <= 5 then
            profile.actionBars.rows = math.floor(abRows.rows)
        end
        if type(abRows.hoverAll) == "boolean" then profile.actionBars.hoverAll = abRows.hoverAll end
    end
    if type(abStyle) == "table" then
        if type(abStyle.hide) == "boolean" then profile.actionBars.styleHide = abStyle.hide end
        if type(abStyle.hover) == "boolean" then profile.actionBars.styleHover = abStyle.hover end
    end
    if type(abRows) == "table" and abRows.enabled == true then
        profile.actionBars.mode = "customRows"
    elseif type(abStyle) == "table" and abStyle.enabled == false then
        profile.actionBars.mode = "native"
    else
        profile.actionBars.mode = "nativeStyle"
    end

    local ff = type(db.focusFrame) == "table" and type(db.focusFrame.characters) == "table"
        and db.focusFrame.characters[guid]
    if type(ff) == "table" and type(ff.enabled) == "boolean" then
        profile.focusFrame.enabled = ff.enabled
    end

    local bc = type(db.bagCooldown) == "table" and type(db.bagCooldown.characters) == "table"
        and db.bagCooldown.characters[guid]
    if type(bc) == "table" and type(bc.enabled) == "boolean" then
        profile.bagCooldown.enabled = bc.enabled
    end

    local m = type(db.merchant) == "table" and type(db.merchant.characters) == "table"
        and db.merchant.characters[guid]
    if type(m) == "table" then
        if type(m.sellJunk) == "boolean" then profile.merchant.sellJunk = m.sellJunk end
        if type(m.autoRepair) == "boolean" then profile.merchant.autoRepair = m.autoRepair end
    end
    return profile
end

local function migrateBuffWatch(db)
    if type(db.buffWatch) ~= "table" or db.buffWatch.version ~= 2 or type(db.buffWatch.characters) ~= "table" then
        db.buffWatch = {version = 2, characters = {}}
    end
    -- Non-destructively copy any legacy shamanBuffWatch entries not yet present in buffWatch.
    local legacy = db.shamanBuffWatch
    if type(legacy) == "table" and type(legacy.characters) == "table" then
        for guid, list in pairs(legacy.characters) do
            if type(guid) == "string" and type(list) == "table" and db.buffWatch.characters[guid] == nil then
                local copied = {
                    displayMode = list.displayMode == "missing" and "missing" or "always",
                }
                for i = 1, #list do
                    if Safe.validID(list[i]) then copied[#copied + 1] = list[i] end
                end
                db.buffWatch.characters[guid] = copied
            end
        end
    end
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

    migrateBuffWatch(db)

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

-- Pushes the active profile values to all live modules (must be called out of combat).
function DB.ApplyProfileToModules()
    if Safe.inCombat() then
        Events.RunOutOfCombat("DB.ApplyProfileToModules", DB.ApplyProfileToModules)
        return false, "战斗中已加入脱战队列"
    end
    local profile = DB.GetProfile()
    local g = profile.globalUI
    local function trySet(fnName, ...)
        local fn = toolbox[fnName]
        if type(fn) == "function" then pcall(fn, ...) end
    end

    trySet("setMapStyleEnabled", g.map == true)
    trySet("setChatStyleEnabled", g.chat == true)
    if g.partyFrames == true then
        trySet("setGroupStyleEnabled", false)
        trySet("setPartyFramesEnabled", true)
    else
        trySet("setPartyFramesEnabled", false)
        trySet("setGroupStyleEnabled", g.group == true)
    end
    trySet("setProgressStyleEnabled", g.progress == true)
    trySet("setMicroStyleEnabled", g.micro == true)
    trySet("setQuestPlateColorEnabled", g.questPlateColor == true)

    local ab = profile.actionBars
    if ab.mode == "customRows" then
        trySet("setActionBarLayoutEnabled", true)
        trySet("setActionBarLayoutRows", ab.rows or 1)
        trySet("setActionBarHoverAll", ab.hoverAll == true)
    elseif ab.mode == "nativeStyle" then
        trySet("setActionBarLayoutEnabled", false)
        trySet("setActionBarOption", "enabled", true)
        trySet("setActionBarOption", "hide", ab.styleHide ~= false)
        trySet("setActionBarOption", "hover", ab.styleHover ~= false)
    else
        trySet("setActionBarLayoutEnabled", false)
        trySet("setActionBarOption", "enabled", false)
    end

    trySet("setFocusFrameEnabled", profile.focusFrame.enabled ~= false)
    trySet("setBagCooldownEnabled", profile.bagCooldown.enabled ~= false)
    trySet("setMerchantOption", "sellJunk", profile.merchant.sellJunk == true)
    trySet("setMerchantOption", "autoRepair", profile.merchant.autoRepair == true)
    trySet("setTopBuffScaleEnabled", profile.topBuffScale.enabled ~= false)
    trySet("setTopBuffScale", profile.topBuffScale.scale or 1.3)
    trySet("setGearHintsEnabled", profile.leveling.gearHints ~= false)
    trySet("setServiceHintsEnabled", profile.leveling.serviceHints ~= false)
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
    db.profiles[name] = defaultProfile()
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

-- Unified 3-way controllers so UI never exposes conflicting toggles.
function DB.GetActionBarMode()
    if type(toolbox.getActionBarLayoutEnabled) == "function" and Safe.call(toolbox.getActionBarLayoutEnabled) == true then
        return "customRows"
    end
    if type(toolbox.getActionBarOptions) == "function" then
        local opts = Safe.call(toolbox.getActionBarOptions)
        if Safe.tableOK(opts) and Safe.field(opts, "enabled") == true then
            return "nativeStyle"
        end
    end
    return "native"
end

function DB.SetActionBarMode(mode)
    if Safe.inCombat() then return false, "战斗中无法调整动作条" end
    if mode ~= "native" and mode ~= "nativeStyle" and mode ~= "customRows" then return false, "模式无效" end
    local profile = DB.GetProfile()
    local ok, reason = true, nil
    if mode == "customRows" then
        if type(toolbox.setActionBarLayoutEnabled) == "function" then
            ok, reason = toolbox.setActionBarLayoutEnabled(true)
        end
    elseif mode == "nativeStyle" then
        if type(toolbox.setActionBarLayoutEnabled) == "function" then
            pcall(toolbox.setActionBarLayoutEnabled, false)
        end
        if type(toolbox.setActionBarOption) == "function" then
            ok, reason = toolbox.setActionBarOption("enabled", true)
        end
    else
        if type(toolbox.setActionBarLayoutEnabled) == "function" then
            pcall(toolbox.setActionBarLayoutEnabled, false)
        end
        if type(toolbox.setActionBarOption) == "function" then
            ok, reason = toolbox.setActionBarOption("enabled", false)
        end
    end
    if ok then
        profile.actionBars.mode = mode
        Events.Emit("SETTINGS_CHANGED", "actionBars")
    end
    return ok, reason
end

function DB.GetPartyMode()
    if type(toolbox.getPartyFramesEnabled) == "function" and Safe.call(toolbox.getPartyFramesEnabled) == true then
        return "replace"
    end
    if type(toolbox.getGroupStyleEnabled) == "function" and Safe.call(toolbox.getGroupStyleEnabled) == true then
        return "style"
    end
    return "native"
end

function DB.SetPartyMode(mode)
    if Safe.inCombat() then return false, "战斗中无法调整小队设置" end
    if mode ~= "native" and mode ~= "style" and mode ~= "replace" then return false, "模式无效" end
    local profile = DB.GetProfile()
    local ok, reason = true, nil
    if mode == "replace" then
        if type(toolbox.setGroupStyleEnabled) == "function" then pcall(toolbox.setGroupStyleEnabled, false) end
        if type(toolbox.setPartyFramesEnabled) == "function" then ok, reason = toolbox.setPartyFramesEnabled(true) end
    elseif mode == "style" then
        if type(toolbox.setPartyFramesEnabled) == "function" then pcall(toolbox.setPartyFramesEnabled, false) end
        if type(toolbox.setGroupStyleEnabled) == "function" then ok, reason = toolbox.setGroupStyleEnabled(true) end
    else
        if type(toolbox.setPartyFramesEnabled) == "function" then pcall(toolbox.setPartyFramesEnabled, false) end
        if type(toolbox.setGroupStyleEnabled) == "function" then ok, reason = toolbox.setGroupStyleEnabled(false) end
    end
    if ok then
        profile.globalUI.partyFrames = (mode == "replace")
        profile.globalUI.group = (mode == "style")
        Events.Emit("SETTINGS_CHANGED", "party")
    end
    return ok, reason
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
