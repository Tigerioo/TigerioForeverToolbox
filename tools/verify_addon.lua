-- Automated static & mock-runtime verification suite for TigerioForeverToolbox (LuaJIT / Lua 5.1).
-- Run from repo root: luajit tools/verify_addon.lua

local ADDON_DIR = "TigerioForeverToolbox"
local TOC_PATH  = ADDON_DIR .. "/TigerioForeverToolbox.toc"

local passed, failed = 0, 0
local function check(name, cond, detail)
    if cond then
        passed = passed + 1
    else
        failed = failed + 1
        io.stderr:write("FAIL: " .. name .. (detail and (" — " .. tostring(detail)) or "") .. "\n")
    end
end

-- 1. Parse TOC and verify 1:1 file coverage + Lua syntax
local tocFiles = {}
local tocSet = {}
local f = assert(io.open(TOC_PATH, "r"), "Cannot open " .. TOC_PATH)
for line in f:lines() do
    local s = line:match("^%s*(.-)%s*$")
    if s ~= "" and not s:match("^#") then
        local posix = ADDON_DIR .. "/" .. s:gsub("\\", "/")
        tocFiles[#tocFiles + 1] = posix
        tocSet[posix] = true
    end
end
f:close()

check("TOC has files", #tocFiles > 40, "count=" .. #tocFiles)

for _, path in ipairs(tocFiles) do
    local fh = io.open(path, "r")
    check("TOC file exists: " .. path, fh ~= nil)
    if fh then
        fh:close()
        local chunk, err = loadfile(path)
        check("Syntax OK: " .. path, chunk ~= nil, err)
    end
end

-- Check no orphan .lua files exist under TigerioForeverToolbox/
local pipe = io.popen('find "' .. ADDON_DIR .. '" -name "*.lua" | sort')
local diskFiles = {}
for line in pipe:lines() do
    diskFiles[#diskFiles + 1] = line
    check("Disk file registered in TOC: " .. line, tocSet[line] == true)
end
pipe:close()

-- 2. Build a realistic WoW Interface 16001 mock environment
local function runScenario(scenarioName, opts)
    local env = {}
    setmetatable(env, {__index = _G})
    env._G = env

    local frames = {}
    local inCombat = false
    local currentTime = 1000
    local activeAuras = opts.auras or {}

    local function makeWidget(kind, name, parent, isSub)
        local obj = {
            _kind = kind, _name = name, _parent = parent,
            _shown = true, _alpha = 1, _scale = 1, _level = 1,
            _scripts = {}, _attrs = {}, _events = {}, _children = {},
            _text = "", _checked = false, _enabled = true,
            _x = 0, _y = 0, _w = 100, _h = 100,
        }
        if parent and parent._children then parent._children[#parent._children + 1] = obj end
        if name then env[name] = obj end

        function obj:GetName() return self._name end
        function obj:GetParent() return self._parent end
        function obj:SetParent(p) self._parent = p end
        function obj:GetChildren() return unpack(self._children) end
        function obj:IsForbidden() return false end
        function obj:Show()
            local was = self._shown
            self._shown = true
            if not was and self._scripts.OnShow then
                for _, fn in ipairs(self._scripts.OnShow) do fn(self) end
            end
        end
        function obj:Hide()
            local was = self._shown
            self._shown = false
            if was and self._scripts.OnHide then
                for _, fn in ipairs(self._scripts.OnHide) do fn(self) end
            end
        end
        function obj:IsShown() return self._shown end
        function obj:IsVisible() return self._shown end
        function obj:Raise() end
        function obj:SetSize(w, h) self._w, self._h = w, h end
        function obj:SetWidth(w) self._w = w end
        function obj:SetHeight(h) self._h = h end
        function obj:GetWidth() return self._w end
        function obj:GetHeight() return self._h end
        function obj:GetLeft() return 10 end
        function obj:GetBottom() return 10 end
        function obj:GetCenter() return 500 + self._x, 400 + self._y end
        function obj:SetPoint(...) self._point = {...} end
        function obj:GetPoint() return "CENTER", env.UIParent, "CENTER", self._x, self._y end
        function obj:GetNumPoints() return 1 end
        function obj:SetAllPoints() end
        function obj:ClearAllPoints() end
        function obj:SetMovable() end
        function obj:SetClampedToScreen() end
        function obj:SetClampRectInsets() end
        function obj:SetFrameStrata() end
        function obj:SetFrameLevel(l) self._level = l end
        function obj:GetFrameLevel() return self._level end
        function obj:EnableMouse() end
        function obj:EnableMouseMotion() end
        function obj:SetMouseClickEnabled() end
        function obj:EnableMouseWheel() end
        function obj:RegisterForDrag() end
        function obj:RegisterForClicks() end
        function obj:StartMoving() end
        function obj:StopMovingOrSizing() end
        function obj:SetTitle(t) self._title = t end
        function obj:SetPortraitTextureRaw() end
        function obj:SetAlpha(a) self._alpha = a end
        function obj:GetAlpha() return self._alpha end
        function obj:SetAlphaFromBoolean() end
        function obj:SetScale(s) self._scale = s end
        function obj:GetScale() return self._scale end
        function obj:SetTexture() return true end
        function obj:SetAtlas() end
        function obj:SetTexCoord() end
        function obj:SetColorTexture() end
        function obj:SetVertexColor() end
        function obj:SetDesaturated() end
        function obj:SetBlendMode() end
        function obj:SetPushedTexture() end
        function obj:SetHighlightTexture() end
        function obj:AddMaskTexture() end
        function obj:SetOrientation() end
        function obj:SetRotatesTexture() end
        function obj:SetStatusBarTexture() end
        function obj:SetStatusBarColor() end
        function obj:GetStatusBarTexture() return makeWidget("Texture", nil, self) end
        function obj:SetMinMaxValues() end
        function obj:SetValue() end
        function obj:SetText(t) self._text = tostring(t or "") end
        function obj:GetText() return self._text end
        function obj:GetStringHeight() return 20 end
        function obj:SetFormattedText(fmt, ...) self._text = string.format(fmt, ...) end
        function obj:SetID(id) self._id = id end
        function obj:GetID() return self._id or 0 end
        function obj:SetPopupDirection() end
        function obj:SetNonSpaceWrap() end
        function obj:SetSpacing() end
        function obj:SetTextColor() end
        function obj:GetTextColor() return 1, 1, 1 end
        function obj:SetShadowColor() end
        function obj:SetShadowOffset() end
        function obj:SetJustifyH() end
        function obj:SetJustifyV() end
        function obj:SetWordWrap() end
        function obj:SetMaxLines() end
        function obj:GetFont() return "Fonts\\FRIZQT__.TTF", 12, "" end
        function obj:SetFont() end
        function obj:SetFontObject() end
        function obj:SetFading() end
        function obj:SetHyperlinksEnabled() end
        function obj:AddMessage(m) self._lastMessage = m end
        function obj:Clear() end
        function obj:ScrollUp() end
        function obj:ScrollDown() end
        function obj:SetAutoFocus() end
        function obj:SetMaxLetters() end
        function obj:SetNumeric() end
        function obj:ClearFocus() end
        function obj:SetScrollChild() end
        function obj:SetVerticalScroll() end
        function obj:SetChecked(v) self._checked = not not v end
        function obj:GetChecked() return self._checked end
        function obj:Enable() self._enabled = true end
        function obj:Disable() self._enabled = false end
        function obj:IsEnabled() return self._enabled end
        function obj:Click()
            if self._scripts.OnClick then
                for _, fn in ipairs(self._scripts.OnClick) do fn(self, "LeftButton") end
            end
        end
        function obj:SetAttribute(k, v) self._attrs[k] = v end
        function obj:GetAttribute(k) return self._attrs[k] end
        function obj:SetFrameRef() end
        function obj:SetDrawSwipe() end
        function obj:SetDrawEdge() end
        function obj:SetHideCountdownNumbers() end
        function obj:SetCooldown() end
        function obj:SetCooldownFromDurationObject() end
        function obj:SetScript(ev, fn)
            self._scripts[ev] = fn and {fn} or nil
        end
        function obj:HookScript(ev, fn)
            self._scripts[ev] = self._scripts[ev] or {}
            self._scripts[ev][#self._scripts[ev] + 1] = fn
        end
        function obj:RegisterEvent(ev) self._events[ev] = true end
        function obj:UnregisterEvent(ev) self._events[ev] = nil end
        function obj:CreateTexture() return makeWidget("Texture", nil, self) end
        function obj:CreateMaskTexture() return makeWidget("MaskTexture", nil, self) end
        function obj:CreateFontString() return makeWidget("FontString", nil, self) end
        function obj:CreateAnimationGroup()
            local g = makeWidget("AnimationGroup", nil, self)
            function g:CreateAnimation()
                local a = makeWidget("Animation", nil, g)
                function a:SetScaleFrom() end
                function a:SetScaleTo() end
                function a:SetFromAlpha() end
                function a:SetToAlpha() end
                function a:SetDuration() end
                return a
            end
            function g:Play() end
            function g:Stop() end
            return g
        end
        if kind == "Frame" and not isSub then
            obj.Bg = makeWidget("Texture", nil, obj, true)
            obj.TitleContainer = makeWidget("Frame", nil, obj, true)
            obj.Icon = makeWidget("Texture", nil, obj, true)
            function obj:SetFillToInterior() end
            function obj:SetCustomOnMouseUpHandler() end
        end
        frames[#frames + 1] = obj
        return obj
    end

    env.UIParent = makeWidget("Frame", "UIParent", nil)
    env.BuffFrame = makeWidget("Frame", "BuffFrame", env.UIParent)
    env.PlayerFrame = makeWidget("Frame", "PlayerFrame", env.UIParent)
    env.TargetFrame = makeWidget("Frame", "TargetFrame", env.UIParent)
    env.Minimap = makeWidget("Frame", "Minimap", env.UIParent)
    env.DEFAULT_CHAT_FRAME = makeWidget("Frame", "DEFAULT_CHAT_FRAME", env.UIParent)
    env.GameTooltip = makeWidget("Frame", "GameTooltip", env.UIParent)
    function env.GameTooltip:SetOwner() end
    function env.GameTooltip:AddLine() end
    function env.GameTooltip:SetSpellByID() end
    function env.GameTooltip:IsOwned() return false end
    env.SpellFlyout = makeWidget("Frame", "SpellFlyout", env.UIParent)
    env.time = os.time
    env.date = os.date
    env.UISpecialFrames = {}
    env.SlashCmdList = {}

    -- Mock Blizzard action bars for ActionBarRows & ActionBarStyle testing
    for _, barName in ipairs({"MainActionBar", "MultiBarBottomLeft", "MultiBarBottomRight", "MultiBarRight", "MultiBarLeft", "MultiBar5"}) do
        local bar = makeWidget("Frame", barName, env.UIParent)
        bar.actionButtons = {}
        for i = 1, 12 do
            local btn = makeWidget("Button", barName .. "Button" .. i, bar)
            btn.action = i
            function btn:CalculateAction() return i end
            bar.actionButtons[i] = btn
        end
    end
    for i = 1, 12 do
        local btn = makeWidget("Button", "ActionButton" .. i, env.MainActionBar)
        btn.action = i
        function btn:CalculateAction() return i end
    end
    function env.GetActionBarPage() return 1 end
    function env.GetBonusBarOffset() return 0 end
    function env.GetActionInfo() return nil end
    function env.GetBindingKey() return nil end
    function env.GetBindingAction() return "" end
    function env.GetBindingText(k) return k end
    function env.SetOverrideBindingClick() end
    function env.ClearOverrideBindings() end
    function env.RegisterStateDriver() end
    function env.UnregisterStateDriver() end

    function env.CreateFrame(kind, name, parent, template)
        return makeWidget(kind, name, parent)
    end
    function env.issecretvalue() return false end
    function env.canaccesstable(t) return type(t) == "table" end
    function env.InCombatLockdown() return inCombat end
    function env.GetTime() return currentTime end
    function env.UnitGUID() return opts.guid end
    function env.UnitClass() return opts.className, opts.classToken end
    function env.UnitName() return opts.charName end
    function env.UnitFullName() return opts.charName, opts.realm end
    function env.GetRealmName() return opts.realm end
    function env.UnitLevel() return opts.level or 30 end
    function env.UnitExists(u) return u == "player" end
    function env.UnitIsPlayer(u) return u == "player" end
    function env.UnitIsFriend() return false end
    function env.UnitIsUnit(a, b) return a == b end
    function env.UnitIsVisible() return true end
    function env.UnitHealth() return 1000 end
    function env.UnitHealthMax() return 1000 end
    function env.UnitPower() return 50 end
    function env.UnitPowerMax() return 100 end
    function env.UnitPowerType() return 1, "RAGE", 1, 0, 0 end
    function env.RegisterUnitWatch() end
    function env.UnregisterUnitWatch() end
    function env.hooksecurefunc() end
    function env.GetNumShapeshiftForms() return opts.classToken == "WARRIOR" and 2 or 0 end
    function env.GetShapeshiftFormInfo(i)
        if opts.classToken == "WARRIOR" and i == 1 then return 132349, true, true, 2457 end
        return nil, false, false, nil
    end

    local spellDB = {
        [324]    = {name = "闪电之盾", iconID = 136051},
        [408510] = {name = "水之护盾", iconID = 132315},
        [131]    = {name = "水下呼吸", iconID = 136148},
        [546]    = {name = "水上行走", iconID = 135863},
        [6673]   = {name = "战斗怒吼", iconID = 132333},
        [18499]  = {name = "狂暴之怒", iconID = 136009},
        [2687]   = {name = "血性狂暴", iconID = 132277},
        [12328]  = {name = "横扫攻击", iconID = 132306},
    }
    local knownSpells = opts.knownSpells or {}

    env.Enum = {
        SpellBookSpellBank = {Player = 0},
        SpellBookItemType  = {Spell = 1},
    }
    env.C_AddOns = {
        GetAddOnMetadata = function(_, field) return field == "Version" and "0.2.0" or nil end,
        IsAddOnLoaded = function() return false end,
        LoadAddOn = function() return false end,
    }
    env.C_Spell = {
        GetSpellInfo = function(id) return spellDB[id] end,
        GetSpellTexture = function(id) return spellDB[id] and spellDB[id].iconID or nil end,
        GetSpellCooldown = function() return {startTime = 0, duration = 0, isOnGCD = false} end,
        IsSpellUsable = function() return true, false end,
        IsSpellInRange = function() return true end,
    }
    env.C_SpellBook = {
        IsSpellKnown = function(id) return knownSpells[id] == true end,
        GetNumSpellBookSkillLines = function() return 1 end,
        GetSpellBookSkillLineInfo = function() return {itemIndexOffset = 0, numSpellBookItems = #opts.bookSpells} end,
        GetSpellBookItemInfo = function(idx) return opts.bookSpells[idx] end,
    }
    env.C_Secrets = {
        ShouldAurasBeSecret = function() return false end,
        ShouldSpellAuraBeSecret = function() return false end,
    }
    env.C_UnitAuras = {
        GetPlayerAuraBySpellID = function(id) return activeAuras[id] end,
        GetAuraDataBySpellName = function(_, name)
            for _, a in pairs(activeAuras) do if a.name == name then return a end end
            return nil
        end,
    }
    env.C_Map = {
        GetBestMapForUnit = function() return 1411 end,
        GetMapInfo = function(id) return {name = "杜隆塔尔", mapID = id} end,
    }
    env.TigerioForeverToolboxDB = opts.seedDB

    local toolbox = {}
    for _, path in ipairs(tocFiles) do
        local chunk = assert(loadfile(path))
        setfenv(chunk, env)
        local ok, err = pcall(chunk, "TigerioForeverToolbox", toolbox)
        check("[" .. scenarioName .. "] Load " .. path, ok, err)
        if not ok then return nil, env end
    end

    local function fire(ev, ...)
        for _, fr in ipairs(frames) do
            if fr._events[ev] and fr._scripts.OnEvent then
                for _, fn in ipairs(fr._scripts.OnEvent) do
                    local ok, err = pcall(fn, fr, ev, ...)
                    check("[" .. scenarioName .. "] Event " .. ev, ok, err)
                end
            end
        end
    end

    local function setCombat(flag)
        inCombat = flag
        fire(flag and "PLAYER_REGEN_DISABLED" or "PLAYER_REGEN_ENABLED")
    end

    fire("ADDON_LOADED", "TigerioForeverToolbox")
    fire("PLAYER_LOGIN")
    fire("PLAYER_ENTERING_WORLD", true, false)

    return toolbox, env, fire, setCombat
end

-- === SCENARIO A: Warrior with legacy v0.1.2 DB containing Shaman data ===
local seedDB = {
    characters = {
        ["Player-1-SHAMAN"] = {name = "旧萨满", realm = "无限服", days = {["2026-12-01"] = {seconds = 3600, levels = {{level = 20, when = 1796000000}}}}},
    },
    telemetry = {version = 1, characters = {["Player-1-SHAMAN"] = {name = "旧萨满", class = "SHAMAN", events = {}}}},
    shamanBuffWatch = {
        version = 1,
        characters = {
            ["Player-1-SHAMAN"] = {324, 408510, displayMode = "always"},
        },
    },
    globalUI = {version = 1, characters = {}},
}

local tbW, envW, fireW, setCombatW = runScenario("Warrior", {
    guid = "Player-1-WARRIOR",
    classToken = "WARRIOR",
    className = "战士",
    charName = "猛虎战",
    realm = "无限服",
    level = 25,
    knownSpells = {[6673] = true, [18499] = true},
    bookSpells = {
        {spellID = 6673,  name = "战斗怒吼", subName = "等级 1", iconID = 132333, itemType = 1, isPassive = false, isOffSpec = false},
        {spellID = 18499, name = "狂暴之怒", subName = "",       iconID = 136009, itemType = 1, isPassive = false, isOffSpec = false},
    },
    seedDB = seedDB,
})

check("Warrior DB schema upgraded to v2", envW.TigerioForeverToolboxDB.schemaVersion == 2)
check("Legacy characters preserved", envW.TigerioForeverToolboxDB.characters["Player-1-SHAMAN"] ~= nil)
check("Legacy telemetry preserved", envW.TigerioForeverToolboxDB.telemetry.version == 1)
check("Legacy Shaman buffs migrated to buffWatch",
    envW.TigerioForeverToolboxDB.buffWatch.characters["Player-1-SHAMAN"][1] == 324
    and envW.TigerioForeverToolboxDB.buffWatch.characters["Player-1-SHAMAN"][2] == 408510)

-- Warrior BuffMonitor tests
local okAdd1, errAdd1 = tbW.addBuffWatch(6673)
local okAdd2, errAdd2 = tbW.addBuffWatch(18499)
check("Warrior can add Battle Shout (6673)", okAdd1 == true, errAdd1)
check("Warrior can add Berserker Rage (18499)", okAdd2 == true, errAdd2)
local wList = tbW.getBuffWatchList()
check("Warrior buff watch list has 2 items", type(wList) == "table" and #wList == 2)
check("Warrior can switch displayMode to missing", tbW.setBuffDisplayMode("missing") == true)
check("Warrior displayMode is missing", tbW.getBuffDisplayMode() == "missing")
check("Warrior can remove buff", tbW.removeBuffWatch(18499) == true and #tbW.getBuffWatchList() == 1)

-- Warrior ClassPlugins isolation
local wPlugins = tbW.ClassPlugins.ListForCurrentClass()
check("Warrior has exactly 1 ClassPlugin (warriorStance)", #wPlugins == 1 and wPlugins[1].id == "warriorStance")

-- Shell single-window navigation across ALL 13 pages
local allPages = {"hud", "buffs", "globalui", "leveling", "profession", "dungeon", "weapon", "calendar", "maptime", "companions", "luck", "profiles", "changelog"}
for _, pageKey in ipairs(allPages) do
    local opened = tbW.Shell.Open(pageKey)
    check("Shell opens page: " .. pageKey, opened == true and tbW.Shell.IsOpen() and tbW.Shell.ActivePage() == pageKey)
end
check("Warrior HUDConfig does NOT create totemStyleButtons", envW.TigerioForeverToolboxHUDSettings.totemStyleButtons == nil)
check("UISpecialFrames contains only master Shell (and standalone popups)", (function()
    local hasMain, hasEmbedded = false, false
    for _, name in ipairs(envW.UISpecialFrames) do
        if name == "TigerioForeverToolboxMainFrame" then hasMain = true end
        if name == "TigerioForeverToolboxFrame" or name == "TigerioForeverToolboxDungeonGuide" then hasEmbedded = true end
    end
    return hasMain and not hasEmbedded
end)())
tbW.Shell.Close()
check("Shell closes cleanly", not tbW.Shell.IsOpen())

-- 3-way exclusivity tests: ActionBars & Party
check("ActionBarMode -> customRows", tbW.DB.SetActionBarMode("customRows") == true and tbW.DB.GetActionBarMode() == "customRows")
check("ActionBarMode -> nativeStyle", tbW.DB.SetActionBarMode("nativeStyle") == true and tbW.DB.GetActionBarMode() == "nativeStyle")
check("ActionBarMode -> native", tbW.DB.SetActionBarMode("native") == true and tbW.DB.GetActionBarMode() == "native")

check("PartyMode -> style", tbW.DB.SetPartyMode("style") == true and tbW.DB.GetPartyMode() == "style")
check("PartyMode -> replace", tbW.DB.SetPartyMode("replace") == true and tbW.DB.GetPartyMode() == "replace" and tbW.getGroupStyleEnabled() == false)
check("PartyMode -> native", tbW.DB.SetPartyMode("native") == true and tbW.DB.GetPartyMode() == "native")

-- Newly added switches: TopBuffScale, GearHints, ServiceHints, MailRecipients
check("TopBuffScale defaults to 1.3", math.abs(tbW.getTopBuffScale() - 1.3) < 0.001)
check("TopBuffScale set to 1.5 updates BuffFrame scale", tbW.setTopBuffScale(1.5) == true and math.abs(envW.BuffFrame:GetScale() - 1.5) < 0.001)
check("TopBuffScale disable restores base scale 1.0", tbW.setTopBuffScaleEnabled(false) == true and math.abs(envW.BuffFrame:GetScale() - 1.0) < 0.001)
check("GearHints toggle works", tbW.setGearHintsEnabled(false) == true and tbW.getGearHintsEnabled() == false)
check("ServiceHints toggle works", tbW.setServiceHintsEnabled(false) == true and tbW.getServiceHintsEnabled() == false)
check("MailRecipients toggle works", tbW.setMailRecipientsEnabled(false) == true and tbW.getMailRecipientsEnabled() == false)

-- Profile management
check("CreateProfile works", tbW.DB.CreateProfile("WarriorAlt") == true and tbW.DB.GetActiveProfileName() == "WarriorAlt")
check("SetProfile back to Default", tbW.DB.SetProfile("Default") == true and tbW.DB.GetActiveProfileName() == "Default")
check("DeleteProfile removes WarriorAlt", tbW.DB.DeleteProfile("WarriorAlt") == true)

-- LayoutEdit + Combat auto-lock
check("LayoutEdit unlocks cleanly", tbW.LayoutEdit.SetEditing(true) == true and tbW.LayoutEdit.IsEditing() == true)
setCombatW(true)
check("LayoutEdit auto-locks on combat start", tbW.LayoutEdit.IsEditing() == false)
setCombatW(false)

-- Slash router commands
for _, cmd in ipairs({"", "hud", "buff", "ui", "leveling", "profile", "layout", "debug", "help"}) do
    local ok, err = pcall(envW.SlashCmdList.TIGERIOFOREVERTOOLBOX, cmd)
    check("Slash /tft " .. cmd, ok, err)
end

-- === SCENARIO B: Shaman login verifies migrated buffs + Shaman ClassPlugins ===
local tbS, envS = runScenario("Shaman", {
    guid = "Player-1-SHAMAN",
    classToken = "SHAMAN",
    className = "萨满祭司",
    charName = "旧萨满",
    realm = "无限服",
    level = 30,
    knownSpells = {[324] = true, [408510] = true},
    bookSpells = {
        {spellID = 324,    name = "闪电之盾", subName = "等级 1", iconID = 136051, itemType = 1, isPassive = false, isOffSpec = false},
        {spellID = 408510, name = "水之护盾", subName = "",       iconID = 132315, itemType = 1, isPassive = false, isOffSpec = false},
    },
    seedDB = envW.TigerioForeverToolboxDB,
})

local sList = tbS.getBuffWatchList()
check("Shaman preserves migrated buff list (324, 408510)", type(sList) == "table" and sList[1] == 324 and sList[2] == 408510)
local sPlugins = tbS.ClassPlugins.ListForCurrentClass()
check("Shaman has 2 ClassPlugins (shamanTotems + shamanImbue)", #sPlugins == 2)
check("Shaman HUD enable succeeds", tbS.setHUDEnabled(true) == true)
tbS.Shell.Open("hud")
check("Shaman HUDConfig DOES show totemStyleButtons", envS.TigerioForeverToolboxHUDSettings.totemStyleButtons ~= nil)

print(string.format("\n=== VERIFICATION COMPLETE: %d passed, %d failed ===", passed, failed))
if failed > 0 then os.exit(1) end
