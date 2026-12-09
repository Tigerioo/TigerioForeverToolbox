-- Automated static & mock-runtime verification suite for TigerioForeverToolbox v1.0.0 (LuaJIT / Lua 5.1).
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

-- 1. Parse TOC and verify 1:1 file coverage + Lua 5.1 syntax
local tocFiles = {}
local tocSet = {}
local f = assert(io.open(TOC_PATH, "r"), "Cannot open " .. TOC_PATH)
local tocText = f:read("*a")
f:close()

check("TOC Interface is 16001", tocText:find("## Interface: 16001", 1, true) ~= nil)
check("TOC Version is 1.0.0", tocText:find("## Version: 1.0.0", 1, true) ~= nil)
check("TOC OptionalDeps includes TigerUI & QuestieDB",
    tocText:find("TigerUI", 1, true) ~= nil and tocText:find("QuestieDB", 1, true) ~= nil)

for line in tocText:gmatch("[^\r\n]+") do
    local s = line:match("^%s*(.-)%s*$")
    if s ~= "" and not s:match("^#") then
        check("TOC uses backslash path separator: " .. s, not s:find("/", 1, true))
        local posix = ADDON_DIR .. "/" .. s:gsub("\\", "/")
        tocFiles[#tocFiles + 1] = posix
        tocSet[posix] = true
    end
end

check("Slimmed v1.0.0 TOC has exact 25 Lua files", #tocFiles == 25, "count=" .. #tocFiles)

for _, path in ipairs(tocFiles) do
    local fh = io.open(path, "r")
    check("TOC file exists: " .. path, fh ~= nil)
    if fh then
        fh:close()
        local chunk, err = loadfile(path)
        check("Syntax OK: " .. path, chunk ~= nil, err)
    end
end

-- Verify zero orphan files and zero removed legacy directories/files remain
local pipe = io.popen('find "' .. ADDON_DIR .. '" -name "*.lua" | sort')
local diskCount = 0
for line in pipe:lines() do
    diskCount = diskCount + 1
    check("Disk file registered in TOC: " .. line, tocSet[line] == true)
    check("No removed Chronicle/Combat/Interface/Profession/Profile files remain: " .. line,
        not line:find("Modules/Chronicle/", 1, true)
        and not line:find("Modules/Combat/", 1, true)
        and not line:find("Modules/Interface/", 1, true)
        and not line:find("Modules/Leveling/", 1, true)
        and not line:find("ProfessionProgress", 1, true)
        and not line:find("ProfilesPage", 1, true)
        and not line:find("SchemaForm", 1, true))
end
pipe:close()
check("Exact 1:1 disk to TOC file count", diskCount == #tocFiles, diskCount .. " vs " .. #tocFiles)

-- 2. Realistic WoW Interface 16001 mock environment
local function runScenario(scenarioName, opts)
    opts = opts or {}
    local env = {}
    setmetatable(env, {__index = _G})
    env._G = env

    local frames = {}
    local inCombat = false
    local currentTime = 1000
    local loadedAddons = opts.loadedAddons or {}
    local printLog = {}
    local soundLog = {}
    local chatLog = {}
    local state = {
        level = opts.level or 30,
        maxLevel = opts.maxLevel or 60,
        xpMax = opts.xpMax or 50000,
        restedXP = opts.restedXP,
        xpDisabled = opts.xpDisabled or false,
        aurasSecret = false,
        spellSecret = false,
        auras = opts.auras or {},
        hasSeniorToy = opts.hasSeniorToy or false,
        seniorCD = opts.seniorCD or 0,
        hasHearthstone = opts.hasHearthstone ~= false,
        hearthCD = opts.hearthCD or 0,
        isResting = opts.isResting or false,
        talents = opts.talents or 0,
        durability = opts.durability or {[1] = {100, 100}, [5] = {80, 100}},
        bags = opts.bags or {
            [0] = {slots = 16, free = 10, bagType = 0},
            [1] = {slots = 16, free = 12, bagType = 0},
        },
    }

    function env.print(...)
        local parts = {}
        for i = 1, select("#", ...) do parts[i] = tostring(select(i, ...)) end
        printLog[#printLog + 1] = table.concat(parts, " ")
    end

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
        function obj:SetScale(s) self._scale = s end
        function obj:GetScale() return self._scale end
        function obj:SetTexture() return true end
        function obj:SetAtlas() end
        function obj:SetTexCoord() end
        function obj:SetColorTexture(...) self._color = {...} end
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
        function obj:GetStatusBarTexture() return makeWidget("Texture", nil, self, true) end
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
        function obj:AddMessage(m) self._lastMessage = m; chatLog[#chatLog + 1] = m end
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
        function obj:Click(btn)
            if self._scripts.OnClick then
                for _, fn in ipairs(self._scripts.OnClick) do fn(self, btn or "LeftButton") end
            end
        end
        function obj:SetAttribute(k, v) self._attrs[k] = v end
        function obj:GetAttribute(k) return self._attrs[k] end
        function obj:SetScript(ev, fn) self._scripts[ev] = fn and {fn} or nil end
        function obj:HookScript(ev, fn)
            self._scripts[ev] = self._scripts[ev] or {}
            self._scripts[ev][#self._scripts[ev] + 1] = fn
        end
        function obj:RegisterEvent(ev) self._events[ev] = true end
        function obj:UnregisterEvent(ev) self._events[ev] = nil end
        function obj:CreateTexture() return makeWidget("Texture", nil, self, true) end
        function obj:CreateMaskTexture() return makeWidget("MaskTexture", nil, self, true) end
        function obj:CreateFontString() return makeWidget("FontString", nil, self, true) end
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
    env.Minimap = makeWidget("Frame", "Minimap", env.UIParent)
    env.DEFAULT_CHAT_FRAME = makeWidget("Frame", "DEFAULT_CHAT_FRAME", env.UIParent)
    env.GameTooltip = makeWidget("Frame", "GameTooltip", env.UIParent)
    function env.GameTooltip:SetOwner() end
    function env.GameTooltip:AddLine() end
    function env.GameTooltip:IsOwned() return false end
    env.time = os.time
    env.date = os.date
    env.UISpecialFrames = {}
    env.SlashCmdList = {}
    env.NUM_BAG_SLOTS = 4

    function env.CreateFrame(kind, name, parent) return makeWidget(kind, name, parent) end
    function env.issecretvalue() return false end
    function env.canaccesstable(t) return type(t) == "table" end
    function env.InCombatLockdown() return inCombat end
    function env.GetTime() return currentTime end
    function env.UnitGUID() return opts.guid end
    function env.UnitClass() return opts.className, opts.classToken end
    function env.UnitName() return opts.charName end
    function env.UnitFullName() return opts.charName, opts.realm end
    function env.GetRealmName() return opts.realm end
    function env.UnitLevel() return state.level end
    function env.GetMaxPlayerLevel() return state.maxLevel end
    function env.UnitXPMax() return state.xpMax end
    function env.GetXPExhaustion() return state.restedXP end
    function env.IsXPUserDisabled() return state.xpDisabled end
    function env.IsResting() return state.isResting end
    function env.UnitCharacterPoints() return state.talents end
    function env.GetInventoryItemDurability(slot)
        local d = state.durability[slot]
        if d then return d[1], d[2] end
        return nil, nil
    end
    function env.PlayerHasToy(id) return id == 288185 and state.hasSeniorToy end
    function env.PlaySound(id) soundLog[#soundLog + 1] = id end

    env.C_Timer = {
        After = function(_, fn) if type(fn) == "function" then fn() end end,
    }
    env.C_Container = {
        GetContainerNumSlots = function(bag)
            local b = state.bags[bag]
            return b and b.slots or 0
        end,
        GetContainerNumFreeSlots = function(bag)
            local b = state.bags[bag]
            if not b then return 0, 0 end
            return b.free, b.bagType or 0
        end,
        GetContainerItemLink = function() return nil end,
        GetContainerItemInfo = function() return nil end,
    }
    env.C_Secrets = {
        ShouldAurasBeSecret = function() return state.aurasSecret end,
        ShouldSpellAuraBeSecret = function() return state.spellSecret end,
    }
    env.C_UnitAuras = {
        GetAuraDataByIndex = function(unit, idx, filter)
            if unit ~= "player" then return nil end
            local list = state.auras[filter] or {}
            return list[idx]
        end,
        GetPlayerAuraBySpellID = function(id)
            for _, filter in ipairs({"HELPFUL", "HARMFUL"}) do
                for _, a in ipairs(state.auras[filter] or {}) do
                    if a.spellId == id then return a end
                end
            end
            return nil
        end,
    }
    env.C_Item = {
        GetItemIconByID = function(id) return id == 288185 and 134400 or nil end,
        GetItemCooldown = function(id)
            if id == 288185 and state.seniorCD > 0 then return currentTime, state.seniorCD end
            if id == 6948 and state.hearthCD > 0 then return currentTime, state.hearthCD end
            return 0, 0
        end,
        GetItemCount = function(id)
            if id == 6948 then return state.hasHearthstone and 1 or 0 end
            return 0
        end,
    }
    function env.UnitExists(u) return u == "player" end
    function env.UnitIsPlayer(u) return u == "player" end
    function env.hooksecurefunc() end

    env.C_AddOns = {
        GetAddOnMetadata = function(_, field) return field == "Version" and "1.0.0" or nil end,
        IsAddOnLoaded = function(name) return loadedAddons[name] == true end,
        LoadAddOn = function() return false end,
    }
    env.TigerioForeverToolboxDB = opts.seedDB
    env.TigerUI_API = opts.tigerUIAPI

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

    local function tick(delta)
        currentTime = currentTime + (delta or 0.3)
        for _, fr in ipairs(frames) do
            if fr._scripts.OnUpdate then
                for _, fn in ipairs(fr._scripts.OnUpdate) do
                    local ok, err = pcall(fn, fr, delta or 0.3)
                    check("[" .. scenarioName .. "] OnUpdate", ok, err)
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
    tick(0.3)

    return toolbox, env, {
        fire = fire, tick = tick, setCombat = setCombat,
        printLog = printLog, chatLog = chatLog, soundLog = soundLog,
        loadedAddons = loadedAddons, state = state,
        advance = function(sec) currentTime = currentTime + sec end,
    }
end

-- === SCENARIO A: v2 -> v3 Migration, Historical Data Preservation, Compact 680x480 Shell & 4 Tabs ===
local seedV2DB = {
    schemaVersion = 2,
    profileKeys = {["Player-1-WARRIOR"] = "Default"},
    profiles = {
        Default = {
            merchant = {sellJunk = true, autoRepair = true},
            leveling = {gearHints = false, mailRecipients = false},
            tentMonitor = {tentCapPct = 5, displayMode = "always", remindThreshold = 5},
        },
    },
    characters = {
        ["Player-1-SHAMAN"] = {name = "旧萨满", realm = "无限服", days = {["2026-12-01"] = {seconds = 3600, levels = {{level = 20, when = 1796000000}}}}},
    },
    telemetry = {version = 1, characters = {["Player-1-SHAMAN"] = {name = "旧萨满", class = "SHAMAN", events = {}}}},
    mapTime = {["Player-1-SHAMAN"] = {[1411] = 1800}},
    companions = {["Player-1-SHAMAN"] = {}},
    luck = {shards = 42},
    hud = {version = 1, characters = {["Player-1-SHAMAN"] = {enabled = true, slots = {[1] = 403}}}},
    buffWatch = {version = 2, characters = {["Player-1-SHAMAN"] = {324, 408510, displayMode = "always"}}},
    globalUI = {version = 1, characters = {}},
    professionProgress = {muted = true},
    merchant = {characters = {["Player-1-SHAMAN"] = {sellJunk = true}}},
}

local tbA, envA, ctlA = runScenario("MigrationAndShell", {
    guid = "Player-1-WARRIOR",
    classToken = "WARRIOR",
    className = "战士",
    charName = "猛虎战",
    realm = "无限服",
    level = 25,
    restedXP = 15000,
    seedDB = seedV2DB,
})

local dbA = envA.TigerioForeverToolboxDB
check("DB schema upgraded to v3", dbA.schemaVersion == 3)
check("Migrated merchant.sellJunk from v2 profile", tbA.DB.Get("merchant", "sellJunk") == true)
check("Migrated merchant.autoRepair from v2 profile", tbA.DB.Get("merchant", "autoRepair") == true)
check("Migrated leveling.gearHints from v2 profile", tbA.DB.Get("leveling", "gearHints") == false)
check("Migrated leveling.mailRecipients from v2 profile", tbA.DB.Get("leveling", "mailRecipients") == false)
check("Migrated tent.tentCapPct from v2 profile", tbA.DB.Get("tent", "tentCapPct") == 5)
check("Migrated tent.displayMode from v2 profile", tbA.DB.Get("tent", "displayMode") == "always")
check("New v3 defaults filled (watchSleepBag=false, lowDurabilityPct=30, lowBagSlots=4)",
    tbA.DB.Get("tent", "watchSleepBag") == false
    and tbA.DB.Get("tent", "watchFoodBuff") == false
    and tbA.DB.Get("leveling", "lowDurabilityPct") == 30
    and tbA.DB.Get("leveling", "lowBagSlots") == 4)

-- Historical keys MUST remain strictly preserved untouched
check("Historical characters preserved", dbA.characters["Player-1-SHAMAN"].name == "旧萨满")
check("Historical telemetry preserved", dbA.telemetry.version == 1)
check("Historical mapTime preserved", dbA.mapTime["Player-1-SHAMAN"][1411] == 1800)
check("Historical luck preserved", dbA.luck.shards == 42)
check("Historical hud preserved for TigerUI", dbA.hud.characters["Player-1-SHAMAN"].slots[1] == 403)
check("Historical buffWatch preserved for TigerUI", dbA.buffWatch.characters["Player-1-SHAMAN"][1] == 324)
check("Historical profiles preserved", dbA.profiles.Default.merchant.sellJunk == true)
check("Historical professionProgress preserved", dbA.professionProgress.muted == true)

-- DB.Reset resets v3 config to defaults while preserving all historical data
local resetOk = tbA.DB.Reset()
check("DB.Reset succeeds and restores defaults",
    resetOk == true
    and tbA.DB.Get("merchant", "sellJunk") == false
    and tbA.DB.Get("tent", "tentCapPct") == 20
    and tbA.DB.Get("leveling", "gearHints") == true)
check("DB.Reset keeps historical keys intact",
    dbA.hud.characters["Player-1-SHAMAN"].slots[1] == 403
    and dbA.characters["Player-1-SHAMAN"].name == "旧萨满")

-- Compact 680x480 Shell & exact 4 top tabs
local validTabs = {"overview", "tent", "dungeon", "weapon"}
for _, key in ipairs(validTabs) do
    local opened = tbA.Shell.Open(key)
    check("Shell opens v1.0.0 tab: " .. key, opened == true and tbA.Shell.IsOpen() and tbA.Shell.ActivePage() == key)
end
local mainFrame = envA.TigerioForeverToolboxMainFrame
check("Shell frame dimensions are 680x480", mainFrame and mainFrame:GetWidth() == 680 and mainFrame:GetHeight() == 480)

for _, removed in ipairs({"calendar", "maptime", "companions", "luck", "profession", "profiles", "changelog", "hud", "globalui"}) do
    check("Removed page rejected by Shell.Open: " .. removed, tbA.Shell.Open(removed) == false)
end
tbA.Shell.Close()
check("Shell closes cleanly", not tbA.Shell.IsOpen())

-- Standalone Changelog Popup
tbA.toggleChangelog()
check("Standalone changelog popup opens", envA.TigerioForeverToolboxChangelog and envA.TigerioForeverToolboxChangelog:IsShown())
tbA.toggleChangelog()
check("Standalone changelog popup closes", not envA.TigerioForeverToolboxChangelog:IsShown())

-- Slash commands & minimap button
check("Legacy /tfthud & /tftui slash commands removed",
    envA.SlashCmdList.TFTHUD == nil and envA.SlashCmdList.TFTUI == nil)

for _, cmd in ipairs({"", "overview", "tent", "camp", "dungeon", "weapon", "log", "debug", "help", "unknown"}) do
    local ok, err = pcall(envA.SlashCmdList.TIGERIOFOREVERTOOLBOX, cmd)
    check("Slash /tft " .. (cmd == "" and "<root>" or cmd), ok, err)
end

local foundDebugVer = false
for _, msg in ipairs(ctlA.chatLog) do
    if msg:find("Version=1.0.0", 1, true) and msg:find("Schema=3", 1, true) then
        foundDebugVer = true
        break
    end
end
check("/tft debug outputs Version=1.0.0 & Schema=3", foundDebugVer)

-- Minimap button clicks
local miniBtn = envA.TigerioForeverToolboxMinimapButton
check("Minimap button created", miniBtn ~= nil)
if miniBtn then
    tbA.Shell.Close()
    miniBtn:Click("RightButton")
    check("Minimap right-click opens tent tab", tbA.Shell.IsOpen() and tbA.Shell.ActivePage() == "tent")
    miniBtn:Click("LeftButton")
    check("Minimap left-click toggles Shell closed", not tbA.Shell.IsOpen())
end

-- === SCENARIO B: LevelingPrep Readiness, Soft Warnings & Single-Line Level-Up Summary ===
local tbP, envP, ctlP = runScenario("LevelingPrep", {
    guid = "Player-1-HUNTER",
    classToken = "HUNTER",
    className = "猎人",
    charName = "箭虎",
    realm = "无限服",
    level = 13,
    restedXP = 15000,
    isResting = true,
    talents = 2,
    hasHearthstone = true,
    hearthCD = 900,
    durability = {[1] = {25, 100}, [5] = {90, 100}},
    bags = {
        [0] = {slots = 16, free = 1, bagType = 0},
        [1] = {slots = 16, free = 2, bagType = 0},
        [2] = {slots = 16, free = 16, bagType = 1}, -- quiver: must be ignored for normal free slots
    },
    seedDB = {},
})

local prep = tbP.getLevelingPrepSnapshot()
check("LevelingPrep reads lowest durability accurately (25%)", prep.minDurability == 25 and prep.durabilityLow == true)
check("LevelingPrep ignores quiver/special bags (3/32)", prep.bagFree == 3 and prep.bagTotal == 32 and prep.bagsLow == true)
check("LevelingPrep reads unspent talents (2)", prep.talents == 2)
check("LevelingPrep reads hearthstone cooldown", prep.hearthstone.hasItem == true and prep.hearthstone.ready == false and prep.hearthstone.remaining > 0)
check("LevelingPrep reads resting state", prep.isResting == true)

local durWarnCount, bagWarnCount = 0, 0
for _, m in ipairs(ctlP.chatLog) do
    if m:find("最低耐久", 1, true) then durWarnCount = durWarnCount + 1 end
    if m:find("背包仅剩", 1, true) then bagWarnCount = bagWarnCount + 1 end
end
check("Soft low-durability warning emitted once", durWarnCount == 1, "count=" .. durWarnCount)
check("Soft low-bag warning emitted once", bagWarnCount == 1, "count=" .. bagWarnCount)

-- Repeating bag/durability events must NOT spam
ctlP.fire("BAG_UPDATE_DELAYED")
ctlP.fire("UPDATE_INVENTORY_DURABILITY")
local durWarnAfter, bagWarnAfter = 0, 0
for _, m in ipairs(ctlP.chatLog) do
    if m:find("最低耐久", 1, true) then durWarnAfter = durWarnAfter + 1 end
    if m:find("背包仅剩", 1, true) then bagWarnAfter = bagWarnAfter + 1 end
end
check("Soft warnings do not spam on repeat events", durWarnAfter == 1 and bagWarnAfter == 1)

-- Repair & free bags -> resets latch -> dropping low again warns once more
ctlP.state.durability = {[1] = {100, 100}, [5] = {100, 100}}
ctlP.state.bags[0].free = 12
ctlP.fire("UPDATE_INVENTORY_DURABILITY")
ctlP.state.durability = {[1] = {20, 100}}
ctlP.fire("UPDATE_INVENTORY_DURABILITY")
local durWarnReset = 0
for _, m in ipairs(ctlP.chatLog) do
    if m:find("最低耐久", 1, true) then durWarnReset = durWarnReset + 1 end
end
check("Low-durability latch resets after repair and warns again at 20%", durWarnReset == 2, "count=" .. durWarnReset)

-- Single-line PLAYER_LEVEL_UP summary with Lv 14 sleeping bag milestone
ctlP.state.level = 14
local chatBeforeLvl = #ctlP.chatLog
ctlP.fire("PLAYER_LEVEL_UP", 14)
local lvlMsg = ctlP.chatLog[#ctlP.chatLog] or ""
check("PLAYER_LEVEL_UP emits single-line summary", #ctlP.chatLog == chatBeforeLvl + 1)
check("Level-up summary includes level, talents, trainer, and Lv14 sleeping bag hint",
    lvlMsg:find("14 级", 1, true) ~= nil
    and lvlMsg:find("可用天赋点 2", 1, true) ~= nil
    and lvlMsg:find("职业训练师", 1, true) ~= nil
    and lvlMsg:find("舒适睡袋", 1, true) ~= nil,
    lvlMsg)

-- Disabling levelUpSummary silences level-up message
tbP.DB.Set("leveling", "levelUpSummary", false)
local chatBeforeMuted = #ctlP.chatLog
ctlP.fire("PLAYER_LEVEL_UP", 15)
check("Disabling levelUpSummary suppresses level-up chat", #ctlP.chatLog == chatBeforeMuted)

-- === SCENARIO C: TentMonitor State Machine + Optional Sleeping Bag & Cooking Food ===
local tbT, envT, ctlT = runScenario("TentMonitor", {
    guid = "Player-1-TENT",
    classToken = "WARRIOR",
    className = "战士",
    charName = "吃帐篷战",
    realm = "无限服",
    level = 25,
    maxLevel = 60,
    xpMax = 50000,
    restedXP = 0,
    hasSeniorToy = true,
    seedDB = {},
})

ctlT.advance(3)
ctlT.tick(1.0)
local snap1 = tbT.getTentMonitorSnapshot()
check("TentMonitor enters READY_TO_EAT when rested=0% and no rest CD", snap1.state == "READY_TO_EAT")
check("TentMonitor floating banner shown when READY_TO_EAT", envT.TigerioForeverToolboxTentHUD and envT.TigerioForeverToolboxTentHUD:IsShown())
check("TentMonitor plays alert sound once", #ctlT.soundLog == 1)
local chatAfterTentAlert = #ctlT.chatLog
check("TentMonitor emits chat alert once", chatAfterTentAlert >= 1 and envT.DEFAULT_CHAT_FRAME._lastMessage:find("该吃帐篷了", 1, true) ~= nil)

ctlT.tick(1.0)
ctlT.tick(1.0)
check("TentMonitor does NOT spam alerts in same cycle", #ctlT.soundLog == 1 and #ctlT.chatLog == chatAfterTentAlert)

ctlT.setCombat(true)
check("TentMonitor hides banner in combat", not envT.TigerioForeverToolboxTentHUD:IsShown())
ctlT.setCombat(false)
check("TentMonitor restores banner after combat", envT.TigerioForeverToolboxTentHUD:IsShown())

check("TentMonitor snooze hides banner", tbT.snoozeTentMonitor(600) == true and not envT.TigerioForeverToolboxTentHUD:IsShown())
check("TentMonitor clearMute restores banner", tbT.clearTentMonitorMute() == true and envT.TigerioForeverToolboxTentHUD:IsShown())

-- Sitting down at tent ("温馨营火" 1229739)
ctlT.state.auras = {HELPFUL = {{name = "温馨营火", spellId = 1229739, duration = 60, expirationTime = 1065}}, HARMFUL = {}}
ctlT.state.restedXP = 6000
ctlT.fire("UNIT_AURA", "player")
check("TentMonitor enters SITTING on 温馨营火 (1229739)",
    tbT.getTentMonitorSnapshot().state == "SITTING" and envT.TigerioForeverToolboxTentHUD:IsShown())

-- Completion: 强化休息 (1227491) -> COOLDOWN
ctlT.state.auras = {HELPFUL = {}, HARMFUL = {{name = "强化休息", spellId = 1227491, duration = 3600, expirationTime = 4600}}}
ctlT.state.restedXP = 10000
ctlT.fire("UNIT_AURA", "player")
check("TentMonitor enters COOLDOWN on 强化休息 (1227491)", tbT.getTentMonitorSnapshot().state == "COOLDOWN")
check("TentMonitor emits completion message", envT.DEFAULT_CHAT_FRAME._lastMessage:find("吃帐篷完成", 1, true) ~= nil)
check("TentMonitor hides banner during cooldown in remind mode", not envT.TigerioForeverToolboxTentHUD:IsShown())

check("TentMonitor displayMode=always shows banner in cooldown",
    tbT.setTentMonitorOption("displayMode", "always") == true and envT.TigerioForeverToolboxTentHUD:IsShown())
tbT.setTentMonitorOption("displayMode", "remind")

-- Rested >= 20% -> RESTED_ENOUGH
ctlT.state.auras = {HELPFUL = {}, HARMFUL = {}}
ctlT.state.restedXP = 12500
ctlT.fire("UNIT_AURA", "player")
check("TentMonitor stays RESTED_ENOUGH when rested >= 20% cap",
    tbT.getTentMonitorSnapshot().state == "RESTED_ENOUGH" and not envT.TigerioForeverToolboxTentHUD:IsShown())

-- Optional XP Boosts: watchSleepBag & watchFoodBuff
check("Enable watchSleepBag & watchFoodBuff",
    tbT.setTentMonitorOption("watchSleepBag", true) == true
    and tbT.setTentMonitorOption("watchFoodBuff", true) == true)
local snapExtra = tbT.getTentMonitorSnapshot()
check("Missing extras reports sleeping bag & food",
    #snapExtra.missingExtras == 2
    and snapExtra.subline:find("睡袋(+3%)", 1, true) ~= nil
    and snapExtra.subline:find("食物(+5%)", 1, true) ~= nil)
check("Banner shown for missing optional XP boosts with controls",
    envT.TigerioForeverToolboxTentHUD:IsShown()
    and envT.TigerioForeverToolboxTentHUD.closeBtn:IsShown())

-- Dismissing missing-extras banner keeps it hidden across ticks!
tbT.dismissTentMonitor()
ctlT.tick(1.0)
check("Dismissed missing-extras banner stays hidden across ticks",
    not envT.TigerioForeverToolboxTentHUD:IsShown())

-- Replenishing both buffs clears missingExtras and banner stays hidden after clearMute
ctlT.state.auras = {
    HELPFUL = {
        {name = "舒适睡袋", spellId = 429959, duration = 7200, expirationTime = 8200},
        {name = "进食充分", spellId = 99999, duration = 1800, expirationTime = 2800},
    },
    HARMFUL = {},
}
ctlT.fire("UNIT_AURA", "player")
tbT.clearTentMonitorMute()
check("Replenished sleeping bag & food clears missingExtras",
    #tbT.getTentMonitorSnapshot().missingExtras == 0
    and not envT.TigerioForeverToolboxTentHUD:IsShown())

tbT.setTentMonitorOption("watchSleepBag", false)
tbT.setTentMonitorOption("watchFoodBuff", false)

-- Secret aura -> UNKNOWN
ctlT.state.auras = {HELPFUL = {}, HARMFUL = {}}
ctlT.state.restedXP = 0
ctlT.state.aurasSecret = true
ctlT.state.spellSecret = true
ctlT.fire("UNIT_AURA", "player")
check("TentMonitor stays UNKNOWN when auras are secret", tbT.getTentMonitorSnapshot().state == "UNKNOWN")

-- Max level -> MAX_LEVEL
ctlT.state.aurasSecret = false
ctlT.state.spellSecret = false
ctlT.state.level = 60
ctlT.fire("PLAYER_LEVEL_UP", 60)
check("TentMonitor enters MAX_LEVEL at cap", tbT.getTentMonitorSnapshot().state == "MAX_LEVEL" and not envT.TigerioForeverToolboxTentHUD:IsShown())
check("TentMonitor preview works at max level", tbT.previewTentMonitor(12) == true and envT.TigerioForeverToolboxTentHUD:IsShown())
check("TentMonitor reset position works", tbT.resetTentMonitorPosition() == true)

-- === SCENARIO D: TigerUI Theme Harmonization ===
local tbD = runScenario("TigerUITheme", {
    guid = "Player-1-PALADIN",
    classToken = "PALADIN",
    className = "圣骑士",
    charName = "光虎",
    realm = "无限服",
    level = 30,
    loadedAddons = {TigerUI = true},
    tigerUIAPI = {
        GetThemeTokens = function() return {ACCENT_GOLD = {0.95, 0.78, 0.18, 1}} end,
    },
})
tbD.Shell.Open("overview")
check("Theme harmonizes ACCENT_GOLD from TigerUI_API", math.abs(tbD.Theme.ACCENT_GOLD[1] - 0.95) < 0.001)

print(string.format("\n=== TOOLBOX v1.0.0 VERIFICATION COMPLETE: %d passed, %d failed ===", passed, failed))
if failed > 0 then os.exit(1) end
