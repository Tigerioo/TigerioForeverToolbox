-- Single-window master Shell with grouped left navigation tree.
-- Replaces the legacy 10-window / 100-sidetab NativeUI architecture while remaining
-- 100% compatible with existing pages via toolbox.createNativeWindow().
local _, toolbox = ...
local Safe = toolbox.Safe
local Events = toolbox.Events
local Addon = toolbox.Addon
local DB = toolbox.DB
local LayoutEdit = toolbox.LayoutEdit
local Theme = toolbox.Theme
local Widgets = toolbox.Widgets

local Shell = {}
toolbox.Shell = Shell

local SHELL_WIDTH, SHELL_HEIGHT = 988, 592
local SIDEBAR_WIDTH = 178

local NAV_GROUPS = {
    {
        title = "战斗与职业",
        items = {
            {key = "hud",        name = "战斗 HUD",   icon = "Interface\\Icons\\Ability_Warrior_BattleShout", method = "toggleHUDSettings",        frame = "TigerioForeverToolboxHUDSettings"},
            {key = "buffs",      name = "增益监控",   icon = "Interface\\Icons\\Spell_Nature_LightningShield", method = "toggleBuffConfig",         frame = "TigerioForeverToolboxBuffConfig"},
        },
    },
    {
        title = "界面与布局",
        items = {
            {key = "globalui",   name = "界面与动作条", icon = "Interface\\Icons\\INV_Misc_Spyglass_03",       method = "toggleGlobalUI",           frame = "TigerioForeverToolboxGlobalUI"},
        },
    },
    {
        title = "练级与日常",
        items = {
            {key = "leveling",   name = "练级与辅助", icon = "Interface\\Icons\\INV_Misc_Bag_08",              method = "toggleLevelingConfig",     frame = "TigerioForeverToolboxLevelingConfig"},
            {key = "profession", name = "专业进度",   icon = "Interface\\Icons\\Trade_Mining",                 method = "toggleProfessionProgress", frame = "TigerioForeverToolboxProfessionProgress"},
            {key = "dungeon",    name = "副本任务",   icon = "Interface\\Icons\\INV_Misc_Map02",               method = "toggleDungeonGuide",       frame = "TigerioForeverToolboxDungeonGuide"},
            {key = "weapon",     name = "武器大师",   icon = "Interface\\Icons\\INV_Sword_04",                 method = "toggleWeaponMasters",      frame = "TigerioForeverToolboxWeaponMasters"},
        },
    },
    {
        title = "冒险编年史",
        items = {
            {key = "calendar",   name = "升级日历",   icon = "Interface\\Icons\\INV_Misc_PocketWatch_01",      method = "toggleCalendar",           frame = "TigerioForeverToolboxFrame"},
            {key = "maptime",    name = "地图时长",   icon = "Interface\\Icons\\INV_Misc_Map_01",              method = "toggleMapTime",            frame = "TigerioForeverToolboxMapTime"},
            {key = "companions", name = "同行记录",   icon = "Interface\\Icons\\INV_Misc_Book_09",             method = "toggleCompanions",         frame = "TigerioForeverToolboxCompanionsFrame"},
            {key = "luck",       name = "奇珍图鉴",   icon = "Interface\\Icons\\INV_Misc_Gem_Pearl_05",        method = "toggleLuckCollection",     frame = "TigerioForeverToolboxLuckFrame"},
        },
    },
    {
        title = "系统",
        items = {
            {key = "profiles",   name = "配置方案",   icon = "Interface\\Icons\\INV_Scroll_03",                method = "toggleProfilesPage",       frame = "TigerioForeverToolboxProfiles"},
            {key = "changelog",  name = "更新日志",   icon = "Interface\\Icons\\INV_Misc_Note_01",             method = "toggleChangelog",          frame = "TigerioForeverToolboxChangelog"},
        },
    },
}

local pageIndex = {}
for _, group in ipairs(NAV_GROUPS) do
    for _, item in ipairs(group.items) do
        pageIndex[item.key] = item
    end
end

local shellFrame
local navButtons = {}
local mountedPages = {}   -- pageKey -> frame
local activePage = nil
local lastPage = "globalui"
local switching = false

local function updateSidebarVisuals()
    if not shellFrame then return end
    for key, btn in pairs(navButtons) do
        local isSelected = (key == activePage)
        if isSelected then
            btn.background:SetColorTexture(unpack(Theme.BTN_ACTIVE))
            btn.indicator:Show()
            btn.caption:SetTextColor(1, 0.82, 0)
            btn.icon:SetAlpha(1)
        else
            btn.background:SetColorTexture(0, 0, 0, 0)
            btn.indicator:Hide()
            btn.caption:SetTextColor(0.84, 0.80, 0.72)
            btn.icon:SetAlpha(0.8)
        end
    end
    if shellFrame.layoutBtn then
        local editing = LayoutEdit.IsEditing()
        shellFrame.layoutBtn.caption:SetText(editing and "锁定布局" or "编辑布局")
        Widgets.SetButtonActive(shellFrame.layoutBtn, editing)
    end
    if shellFrame.profileBadge then
        local name = DB.GetActiveProfileName()
        shellFrame.profileBadge.caption:SetText("方案：" .. name)
    end
end

local function ensureShell()
    if shellFrame then return shellFrame end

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
    f:SetTitle("Tigerio 的无限升级工具箱")

    if f.Bg then f.Bg:SetColorTexture(unpack(Theme.BG_MAIN)) end
    if type(f.SetPortraitTextureRaw) == "function" then
        f:SetPortraitTextureRaw(Theme.ICON_PATH)
    end

    -- Credits and quick profile pill on title layer.
    local titleParent = f.TitleContainer or f
    local creditsLayer = CreateFrame("Frame", nil, titleParent)
    creditsLayer:SetAllPoints(titleParent)
    creditsLayer:SetFrameLevel(titleParent:GetFrameLevel() + 1)
    creditsLayer:EnableMouse(false)
    local credits = creditsLayer:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    credits:SetPoint("TOPRIGHT", f, "TOPRIGHT", -36, -6)
    credits:SetJustifyH("RIGHT")
    credits:SetText("v" .. Addon.GetVersion() .. " · 陌上猛虎")

    -- Left sidebar container
    local sidebar = CreateFrame("Frame", nil, f)
    sidebar:SetPoint("TOPLEFT", 8, -60)
    sidebar:SetPoint("BOTTOMLEFT", 8, 10)
    sidebar:SetWidth(SIDEBAR_WIDTH)
    local sbg = sidebar:CreateTexture(nil, "BACKGROUND")
    sbg:SetAllPoints()
    sbg:SetColorTexture(unpack(Theme.BG_SIDEBAR))
    local sep = sidebar:CreateTexture(nil, "BORDER")
    sep:SetPoint("TOPRIGHT", 0, 0)
    sep:SetPoint("BOTTOMRIGHT", 0, 0)
    sep:SetWidth(1)
    sep:SetColorTexture(unpack(Theme.BORDER_GOLD))

    local y = 6
    for _, group in ipairs(NAV_GROUPS) do
        local header = sidebar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        header:SetPoint("TOPLEFT", 12, -y)
        header:SetTextColor(0.75, 0.62, 0.36)
        header:SetText(group.title)
        y = y + 14
        for _, item in ipairs(group.items) do
            local key = item.key
            local btn = CreateFrame("Button", nil, sidebar)
            btn:SetSize(SIDEBAR_WIDTH - 10, 22)
            btn:SetPoint("TOPLEFT", 5, -y)
            local bg = btn:CreateTexture(nil, "BACKGROUND")
            bg:SetAllPoints(); bg:SetColorTexture(0, 0, 0, 0)
            local hl = btn:CreateTexture(nil, "HIGHLIGHT")
            hl:SetAllPoints(); hl:SetColorTexture(unpack(Theme.BTN_HOVER))
            local ind = btn:CreateTexture(nil, "OVERLAY")
            ind:SetPoint("TOPLEFT", 0, -2); ind:SetPoint("BOTTOMLEFT", 0, 2); ind:SetWidth(3)
            ind:SetColorTexture(unpack(Theme.ACCENT_GOLD)); ind:Hide()
            local icon = btn:CreateTexture(nil, "ARTWORK")
            icon:SetSize(15, 15); icon:SetPoint("LEFT", 8, 0)
            icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            icon:SetTexture(item.icon)
            local caption = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            caption:SetPoint("LEFT", 28, 0)
            caption:SetText(item.name)
            btn.background, btn.indicator, btn.icon, btn.caption = bg, ind, icon, caption
            btn:SetScript("OnClick", function() Shell.Open(key) end)
            navButtons[key] = btn
            y = y + 23
        end
        y = y + 5
    end

    -- Sidebar bottom quick tools: Profile pill, Layout Edit Mode, Chat Filter floating window.
    local profileBadge = Widgets.Button(sidebar, SIDEBAR_WIDTH - 16, 22, "方案：Default", function()
        Shell.Open("profiles")
    end)
    profileBadge:SetPoint("BOTTOMLEFT", 8, 60)
    f.profileBadge = profileBadge

    local layoutBtn = Widgets.Button(sidebar, SIDEBAR_WIDTH - 16, 22, "编辑布局", function()
        LayoutEdit.Toggle()
        updateSidebarVisuals()
    end)
    layoutBtn:SetPoint("BOTTOMLEFT", 8, 34)
    f.layoutBtn = layoutBtn

    local chatBtn = Widgets.Button(sidebar, SIDEBAR_WIDTH - 16, 22, "悬浮聊天过滤", function()
        if type(toolbox.toggleChatFilter) == "function" then toolbox.toggleChatFilter() end
    end)
    chatBtn:SetPoint("BOTTOMLEFT", 8, 8)
    f.chatBtn = chatBtn

    -- Right viewport host sized to accommodate existing 800x540 pages cleanly.
    local viewport = CreateFrame("Frame", nil, f)
    viewport:SetPoint("TOPLEFT", 186, -24)
    viewport:SetSize(800, 540)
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
    updateSidebarVisuals()
    return f
end

-- Backwards-compatible embedded page factory used by all Toolbox views.
function toolbox.createNativeWindow(name, title, width, height, pageKey)
    local shell = ensureShell()
    local page = CreateFrame("Frame", name, shell.viewport)
    page:Hide()
    page:SetPoint("TOPLEFT", shell.viewport, "TOPLEFT", 0, 0)
    page:SetSize(800, 540)

    if pageKey then mountedPages[pageKey] = page end

    page:HookScript("OnShow", function(self)
        if switching then
            activePage = pageKey
            if pageKey then lastPage = pageKey end
            updateSidebarVisuals()
            return
        end
        switching = true
        for k, other in pairs(mountedPages) do
            if other ~= self and other:IsShown() then other:Hide() end
        end
        if not shell:IsShown() then shell:Show() end
        shell:Raise()
        activePage = pageKey
        if pageKey then lastPage = pageKey end
        switching = false
        updateSidebarVisuals()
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
    local key = pageKey or lastPage or "globalui"
    local entry = pageIndex[key]
    if not entry then return false end
    if key == "luck" and Safe.inCombat() then
        local existing = mountedPages[key] or _G[entry.frame]
        if not (existing and existing:IsShown()) then return false end
    end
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
        updateSidebarVisuals()
        return true
    end
    switching = false
    pcall(openFn)
    updateSidebarVisuals()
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
    Shell.Open(pageKey or lastPage or "globalui")
end

Events.On("Shell", "LAYOUT_EDIT_CHANGED", updateSidebarVisuals)
Events.On("Shell", "PROFILE_CHANGED", updateSidebarVisuals)
