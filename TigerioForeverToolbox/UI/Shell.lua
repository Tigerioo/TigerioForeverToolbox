-- Compact 680x480 single-window Shell with 4 top tabs for TigerioForeverToolbox v1.0.0.
-- Focused strictly on the leveling workflow: Overview & Prep, Tent & XP, Dungeons, Weapon Masters.
local _, toolbox = ...
local Safe = toolbox.Safe
local Events = toolbox.Events
local Addon = toolbox.Addon
local Theme = toolbox.Theme
local Widgets = toolbox.Widgets

local Shell = {}
toolbox.Shell = Shell

local SHELL_WIDTH, SHELL_HEIGHT = 680, 480
local VIEW_WIDTH, VIEW_HEIGHT = 656, 376

local TABS = {
    {key = "overview", name = "总览与备战", icon = "Interface\\Icons\\INV_Misc_Bag_08",  method = "toggleOverviewPage",  frame = "TigerioForeverToolboxOverviewPage"},
    {key = "tent",     name = "帐篷与经验", icon = "Interface\\Icons\\Spell_Fire_Fire",  method = "toggleTentMonitor",   frame = "TigerioForeverToolboxTentMonitorPage"},
    {key = "dungeon",  name = "副本任务",   icon = "Interface\\Icons\\INV_Misc_Map02",   method = "toggleDungeonGuide",  frame = "TigerioForeverToolboxDungeonGuide"},
    {key = "weapon",   name = "武器大师",   icon = "Interface\\Icons\\INV_Sword_04",     method = "toggleWeaponMasters", frame = "TigerioForeverToolboxWeaponMasters"},
}

local tabIndex = {}
for _, t in ipairs(TABS) do tabIndex[t.key] = t end

local shellFrame
local tabButtons = {}
local mountedPages = {}
local activePage = nil
local lastPage = "overview"
local switching = false

local function updateTabVisuals()
    if not shellFrame then return end
    Theme.SyncFromTigerUI()
    if shellFrame.Bg then shellFrame.Bg:SetColorTexture(unpack(Theme.BG_MAIN)) end
    for key, btn in pairs(tabButtons) do
        local selected = (key == activePage)
        if selected then
            btn.background:SetColorTexture(unpack(Theme.BTN_ACTIVE))
            btn.underline:Show()
            btn.caption:SetTextColor(1, 0.82, 0)
            btn.icon:SetAlpha(1)
        else
            btn.background:SetColorTexture(unpack(Theme.BTN_BG))
            btn.underline:Hide()
            btn.caption:SetTextColor(0.84, 0.80, 0.72)
            btn.icon:SetAlpha(0.82)
        end
    end
end

local function ensureShell()
    if shellFrame then return shellFrame end
    Theme.SyncFromTigerUI()

    local f = CreateFrame("Frame", "TigerioForeverToolboxMainFrame", UIParent, "PortraitFrameTemplate")
    f:Hide()
    f:SetSize(SHELL_WIDTH, SHELL_HEIGHT)
    f:SetPoint("CENTER")
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:SetFrameStrata("DIALOG")
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetTitle("Tigerio 练级工具箱")

    if f.Bg then f.Bg:SetColorTexture(unpack(Theme.BG_MAIN)) end
    if type(f.SetPortraitTextureRaw) == "function" then
        f:SetPortraitTextureRaw(Theme.ICON_PATH)
    end

    -- Top-right clickable version / changelog shortcut button (no wasted nav tab)
    local logBtn = Widgets.Button(f, 108, 20, "v" .. Addon.GetVersion() .. " · 日志", function()
        if type(toolbox.toggleChangelog) == "function" then toolbox.toggleChangelog() end
    end)
    logBtn:SetPoint("TOPRIGHT", -14, -32)
    f.logBtn = logBtn

    -- Top horizontal 4-tab bar spanning full width cleanly below the portrait circle
    local tabWidth = 158
    local tabGap = 8
    for i, entry in ipairs(TABS) do
        local key = entry.key
        local btn = CreateFrame("Button", nil, f)
        btn:SetSize(tabWidth, 26)
        btn:SetPoint("TOPLEFT", 12 + (i - 1) * (tabWidth + tabGap), -60)
        local bg = btn:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints(); bg:SetColorTexture(unpack(Theme.BTN_BG))
        local hl = btn:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints(); hl:SetColorTexture(unpack(Theme.BTN_HOVER))
        local line = btn:CreateTexture(nil, "OVERLAY")
        line:SetPoint("BOTTOMLEFT", 0, 0); line:SetPoint("BOTTOMRIGHT", 0, 0); line:SetHeight(2)
        line:SetColorTexture(unpack(Theme.ACCENT_GOLD)); line:Hide()
        local icon = btn:CreateTexture(nil, "ARTWORK")
        icon:SetSize(16, 16); icon:SetPoint("LEFT", 18, 0)
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        icon:SetTexture(entry.icon)
        local caption = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        caption:SetPoint("LEFT", 40, 0)
        caption:SetText(entry.name)
        btn.background, btn.underline, btn.icon, btn.caption = bg, line, icon, caption
        btn:SetScript("OnClick", function() Shell.Open(key) end)
        tabButtons[key] = btn
    end

    Widgets.Divider(f, 12, 88, VIEW_WIDTH)

    local viewport = CreateFrame("Frame", nil, f)
    viewport:SetPoint("TOPLEFT", 12, -94)
    viewport:SetSize(VIEW_WIDTH, VIEW_HEIGHT)
    f.viewport = viewport

    f:HookScript("OnHide", function()
        if switching then return end
        switching = true
        for _, pageFrame in pairs(mountedPages) do
            if pageFrame:IsShown() then pageFrame:Hide() end
        end
        activePage = nil
        switching = false
    end)

    if type(UISpecialFrames) == "table" then
        UISpecialFrames[#UISpecialFrames + 1] = "TigerioForeverToolboxMainFrame"
    end

    shellFrame = f
    updateTabVisuals()
    return f
end

function toolbox.createNativeWindow(name, title, width, height, pageKey)
    local shell = ensureShell()
    local page = CreateFrame("Frame", name, shell.viewport)
    page:Hide()
    page:SetPoint("TOPLEFT", shell.viewport, "TOPLEFT", 0, 0)
    page:SetSize(VIEW_WIDTH, VIEW_HEIGHT)

    if pageKey then mountedPages[pageKey] = page end

    page:HookScript("OnShow", function(self)
        if switching then
            activePage = pageKey
            if pageKey then lastPage = pageKey end
            updateTabVisuals()
            return
        end
        switching = true
        for _, other in pairs(mountedPages) do
            if other ~= self and other:IsShown() then other:Hide() end
        end
        if not shell:IsShown() then shell:Show() end
        shell:Raise()
        activePage = pageKey
        if pageKey then lastPage = pageKey end
        switching = false
        updateTabVisuals()
    end)

    page:HookScript("OnHide", function()
        if switching then return end
        if activePage == pageKey then
            activePage = nil
            if shell:IsShown() then
                switching = true
                shell:Hide()
                switching = false
            end
        end
    end)

    return page
end

function Shell.IsOpen()
    return shellFrame ~= nil and shellFrame:IsShown() == true
end

function Shell.ActivePage()
    return activePage
end

function Shell.Open(pageKey)
    local key = pageKey or lastPage or "overview"
    local entry = tabIndex[key]
    if not entry then return false end
    local shell = ensureShell()
    if shell:IsShown() and activePage == key then
        shell:Raise()
        return true
    end
    local openFn = toolbox[entry.method]
    if type(openFn) ~= "function" then return false end

    switching = true
    for k, other in pairs(mountedPages) do
        if k ~= key and other:IsShown() then other:Hide() end
    end
    if not shell:IsShown() then shell:Show() end
    shell:Raise()
    local target = mountedPages[key] or _G[entry.frame]
    if target and target:IsShown() then
        activePage = key
        lastPage = key
        switching = false
        updateTabVisuals()
        return true
    end
    switching = false
    pcall(openFn)
    updateTabVisuals()
    return true
end

function Shell.Close()
    if shellFrame and shellFrame:IsShown() then shellFrame:Hide() end
end

function Shell.Toggle(pageKey)
    if Shell.IsOpen() and (not pageKey or pageKey == activePage) then
        Shell.Close()
        return
    end
    Shell.Open(pageKey or lastPage or "overview")
end

Events.On("Shell", "CONFIG_CHANGED", updateTabVisuals)
