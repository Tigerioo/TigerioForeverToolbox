-- Automated static & mock-runtime verification suite for TigerioForeverToolbox v0.3.0 (LuaJIT / Lua 5.1).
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
local tocText = f:read("*a")
f:close()

check("TOC Version is 0.3.0", tocText:find("## Version: 0.3.0", 1, true) ~= nil)
check("TOC OptionalDeps includes TigerUI", tocText:find("TigerUI", 1, true) ~= nil)

for line in tocText:gmatch("[^\r\n]+") do
    local s = line:match("^%s*(.-)%s*$")
    if s ~= "" and not s:match("^#") then
        local posix = ADDON_DIR .. "/" .. s:gsub("\\", "/")
        tocFiles[#tocFiles + 1] = posix
        tocSet[posix] = true
    end
end

check("Slimmed TOC has ~36 core/chronicle/leveling files", #tocFiles >= 30 and #tocFiles <= 42, "count=" .. #tocFiles)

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
for line in pipe:lines() do
    check("Disk file registered in TOC: " .. line, tocSet[line] == true)
    check("No Combat/Interface files left behind: " .. line,
        not line:find("Modules/Combat/", 1, true) and not line:find("Modules/Interface/", 1, true))
end
pipe:close()

-- 2. Build a realistic WoW Interface 16001 mock environment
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
    function env.UnitLevel() return opts.level or 30 end
    function env.UnitExists(u) return u == "player" end
    function env.UnitIsPlayer(u) return u == "player" end
    function env.hooksecurefunc() end

    -- Mock Professions for ProfStar yield verification (Mining capped at 150/150)
    function env.GetProfessions() return 1, nil, nil, nil, nil, nil end
    function env.GetProfessionInfo(idx)
        if idx == 1 then return "采矿", 136248, 150, 150, 0, 0, 186, 0 end
    end

    env.C_AddOns = {
        GetAddOnMetadata = function(_, field) return field == "Version" and "0.3.0" or nil end,
        IsAddOnLoaded = function(name) return loadedAddons[name] == true end,
        LoadAddOn = function() return false end,
    }
    env.C_Map = {
        GetBestMapForUnit = function() return 1411 end,
        GetMapInfo = function(id) return {name = "杜隆塔尔", mapID = id} end,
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

    fire("ADDON_LOADED", "TigerioForeverToolbox")
    fire("PLAYER_LOGIN")
    fire("PLAYER_ENTERING_WORLD", true, false)
    tick(0.3)

    return toolbox, env, {fire = fire, tick = tick, printLog = printLog, loadedAddons = loadedAddons}
end

-- === SCENARIO A: Standalone Toolbox v0.3.0 (without TigerUI / ProfStar) ===
local seedDB = {
    characters = {
        ["Player-1-SHAMAN"] = {name = "旧萨满", realm = "无限服", days = {["2026-12-01"] = {seconds = 3600, levels = {{level = 20, when = 1796000000}}}}},
    },
    telemetry = {version = 1, characters = {["Player-1-SHAMAN"] = {name = "旧萨满", class = "SHAMAN", events = {}}}},
    hud = {version = 1, characters = {["Player-1-SHAMAN"] = {enabled = true, slots = {[1] = 403}}}},
    buffWatch = {version = 2, characters = {["Player-1-SHAMAN"] = {324, 408510, displayMode = "always"}}},
    globalUI = {version = 1, characters = {}},
}

local tbA, envA, ctlA = runScenario("Standalone", {
    guid = "Player-1-WARRIOR",
    classToken = "WARRIOR",
    className = "战士",
    charName = "猛虎战",
    realm = "无限服",
    level = 25,
    seedDB = seedDB,
})

-- Historical Chronicle + UI data strictly preserved for tigerio_stats & TigerUI import
check("Chronicle characters preserved", envA.TigerioForeverToolboxDB.characters["Player-1-SHAMAN"] ~= nil)
check("Chronicle telemetry preserved", envA.TigerioForeverToolboxDB.telemetry.version == 1)
check("Historical HUD data untouched for TigerUI import", envA.TigerioForeverToolboxDB.hud.characters["Player-1-SHAMAN"].slots[1] == 403)
check("Historical buffWatch untouched for TigerUI import", envA.TigerioForeverToolboxDB.buffWatch.characters["Player-1-SHAMAN"][1] == 324)

-- All 10 retained Shell pages open cleanly
local allPages = {"leveling", "profession", "dungeon", "weapon", "calendar", "maptime", "companions", "luck", "profiles", "changelog"}
for _, pageKey in ipairs(allPages) do
    local opened = tbA.Shell.Open(pageKey)
    check("Shell opens retained page: " .. pageKey, opened == true and tbA.Shell.IsOpen() and tbA.Shell.ActivePage() == pageKey)
end
check("Migrated UI pages removed from Toolbox Shell", tbA.Shell.Open("hud") == false and tbA.Shell.Open("globalui") == false)
tbA.Shell.Close()
check("Shell closes cleanly", not tbA.Shell.IsOpen())

-- Retained switches & Profile CRUD
check("GearHints toggle works", tbA.setGearHintsEnabled(false) == true and tbA.getGearHintsEnabled() == false)
check("MailRecipients toggle works", tbA.setMailRecipientsEnabled(false) == true and tbA.getMailRecipientsEnabled() == false)
check("CreateProfile works", tbA.DB.CreateProfile("AltPrep") == true and tbA.DB.GetActiveProfileName() == "AltPrep")
check("ResetProfile keeps historical UI keys intact",
    tbA.DB.ResetProfile() == true and envA.TigerioForeverToolboxDB.hud.characters["Player-1-SHAMAN"].slots[1] == 403)
check("SetProfile back to Default", tbA.DB.SetProfile("Default") == true)
check("DeleteProfile removes AltPrep", tbA.DB.DeleteProfile("AltPrep") == true)

-- Profession reminder fired when ProfStar is NOT loaded
check("Profession reminder fires when ProfStar absent", #ctlA.printLog >= 1)

-- Legacy UI slash commands print friendly migration notice when TigerUI absent
envA.DEFAULT_CHAT_FRAME._lastMessage = nil
envA.SlashCmdList.TFTHUD("")
check("/tfthud prints friendly TigerUI redirect notice", envA.DEFAULT_CHAT_FRAME._lastMessage ~= nil and envA.DEFAULT_CHAT_FRAME._lastMessage:find("TigerUI", 1, true) ~= nil)
envA.DEFAULT_CHAT_FRAME._lastMessage = nil
envA.SlashCmdList.TIGERIOFOREVERTOOLBOX("layout")
check("/tft layout prints friendly TigerUI redirect notice", envA.DEFAULT_CHAT_FRAME._lastMessage ~= nil and envA.DEFAULT_CHAT_FRAME._lastMessage:find("TigerUI", 1, true) ~= nil)

for _, cmd in ipairs({"", "leveling", "prof", "dungeon", "weapon", "cal", "map", "party", "luck", "profile", "log", "debug", "help"}) do
    local ok, err = pcall(envA.SlashCmdList.TIGERIOFOREVERTOOLBOX, cmd)
    check("Slash /tft " .. (cmd == "" and "<root>" or cmd), ok, err)
end

-- === SCENARIO B: Coexistence with TigerUI + ProfStar ===
local forwardedPage = nil
local tbB, envB, ctlB = runScenario("Coexistence", {
    guid = "Player-1-PALADIN",
    classToken = "PALADIN",
    className = "圣骑士",
    charName = "光虎",
    realm = "无限服",
    level = 30,
    loadedAddons = {TigerUI = true, ProfStar = true},
    tigerUIAPI = {
        GetThemeTokens = function() return {ACCENT_GOLD = {0.95, 0.78, 0.18, 1}} end,
        OpenConfig = function(page) forwardedPage = page end,
    },
})

check("Profession reminder yields silently when ProfStar is loaded", #ctlB.printLog == 0)
envB.SlashCmdList.TFTHUD("")
check("/tfthud forwards directly to TigerUI_API.OpenConfig('hud')", forwardedPage == "hud")
envB.SlashCmdList.TIGERIOFOREVERTOOLBOX("bars")
check("/tft bars forwards directly to TigerUI_API.OpenConfig('actionbars')", forwardedPage == "actionbars")
tbB.Shell.Open("leveling")
check("Theme harmonizes ACCENT_GOLD from TigerUI_API", math.abs(tbB.Theme.ACCENT_GOLD[1] - 0.95) < 0.001)

print(string.format("\n=== TOOLBOX v0.3.0 VERIFICATION COMPLETE: %d passed, %d failed ===", passed, failed))
if failed > 0 then os.exit(1) end
