-- Unified entry points: Minimap shortcut, Character panel side-tab, and /tft command router.
-- Eliminates duplicate hardcoded page lists across CharacterEntry & MinimapEntry.
local _, toolbox = ...
local Safe = toolbox.Safe
local Events = toolbox.Events
local Shell = toolbox.Shell
local Theme = toolbox.Theme

local ICON = Theme.ICON_PATH

local function redirectToTigerUI(targetPage, featureLabel)
    local api = _G.TigerUI_API
    if type(api) == "table" and type(api.OpenConfig) == "function" then
        pcall(api.OpenConfig, targetPage)
        return true
    end
    if DEFAULT_CHAT_FRAME then
        DEFAULT_CHAT_FRAME:AddMessage("|cffffd100[Tigerio 工具箱]|r 「" .. (featureLabel or "界面与战斗 HUD")
            .. "」已迁入独立旗舰 UI 插件 |cff4dd0e1TigerUI|r，请安装启用后使用 |cff4dd0e1/tui|r（支持一键只读导入原工具箱配置）。")
    end
    return false
end

-- 1. Minimap permanent lightweight button (left-click toggles Shell, right-click jumps to TigerUI or Leveling).
do
    local button, attachedMap, pending
    local function setupMinimap()
        if Safe.inCombat() then pending = true; return end
        local map = _G.Minimap
        if not map then pending = true; return end
        if button and attachedMap == map then return end
        local ok = pcall(function()
            if not button then
                local f = CreateFrame("Button", "TigerioForeverToolboxMinimapButton", map)
                button = f
                f:SetSize(31, 31)
                f:RegisterForClicks("LeftButtonUp", "RightButtonUp")
                local icon = f:CreateTexture(nil, "ARTWORK")
                icon:SetSize(20, 20)
                icon:SetPoint("TOPLEFT", 7, -5)
                icon:SetTexture(ICON)
                icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                local border = f:CreateTexture(nil, "OVERLAY")
                border:SetSize(53, 53)
                border:SetPoint("TOPLEFT")
                border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
                f:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
                f:SetScript("OnClick", function(_, mouse)
                    if mouse == "RightButton" then
                        if type(_G.TigerUI_API) == "table" and type(_G.TigerUI_API.OpenConfig) == "function" then
                            pcall(_G.TigerUI_API.OpenConfig)
                        else
                            Shell.Open("leveling")
                        end
                    else
                        Shell.Toggle()
                    end
                end)
                f:SetScript("OnEnter", function(self)
                    if GameTooltip then
                        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
                        GameTooltip:SetText("Tigerio 无限工具箱")
                        GameTooltip:AddLine("左键：打开 / 关闭练级与编年史面板", 0.85, 0.82, 0.72)
                        GameTooltip:AddLine("右键：打开 TigerUI 界面配置 / 练级辅助", 0.85, 0.82, 0.72)
                        GameTooltip:Show()
                    end
                end)
                f:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
            else
                button:SetParent(map)
            end
            button:ClearAllPoints()
            button:SetPoint("BOTTOMLEFT", map, "BOTTOMLEFT", -5, -3)
            button:SetFrameLevel(map:GetFrameLevel() + 10)
            button:Show()
        end)
        if ok then attachedMap, pending = map, false else pending = true end
    end

    for _, ev in ipairs({"PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED", "ADDON_LOADED"}) do
        Events.RegisterEvent("MinimapEntry", ev, function(event)
            if event ~= "PLAYER_REGEN_ENABLED" or pending then setupMinimap() end
        end)
    end
end

-- 2. CharacterFrame side-tab shortcut (anchored dynamically below native/sibling tabs).
do
    local entry, character, tabs, anchored, pending = nil, nil, nil, nil, false

    local function shown(frame)
        if not frame or type(frame.IsShown) ~= "function" then return false end
        local ok, value = pcall(frame.IsShown, frame)
        return ok and Safe.readable(value) and value == true
    end

    local function dependsOnEntry(frame, seen, depth)
        if frame == entry then return true end
        if not frame or seen[frame] then return false end
        if depth > 16 then return true end
        seen[frame] = true
        if type(frame.GetNumPoints) ~= "function" or type(frame.GetPoint) ~= "function" then return true end
        local count = Safe.call(frame.GetNumPoints, frame)
        if not Safe.finite(count) or count < 0 or count > 32 then return true end
        for index = 1, count do
            local got, _, relative = pcall(frame.GetPoint, frame, index)
            if not got or not Safe.readable(relative) then return true end
            if relative and dependsOnEntry(relative, seen, depth + 1) then return true end
        end
        return false
    end

    local function position(frame)
        if not frame then return end
        local ok, left, bottom, width, height = pcall(function()
            return frame:GetLeft(), frame:GetBottom(), frame:GetWidth(), frame:GetHeight()
        end)
        if ok and Safe.finite(left) and Safe.finite(bottom) and Safe.finite(width) and Safe.finite(height)
            and width >= 20 and width <= 100 and height >= 20 and height <= 100 then
            return left, bottom
        end
    end

    local function lastVisibleTab()
        local native = Safe.field(tabs, "Tabs")
        if not Safe.tableOK(native) then return nil end
        local last
        for _, tab in ipairs(native) do
            if tab ~= entry and shown(tab) then last = tab end
        end
        if not last then return nil end
        local refLeft, bottom = position(last)
        if not refLeft or not bottom or type(tabs.GetChildren) ~= "function" then return last end
        local ok, children = pcall(function() return {tabs:GetChildren()} end)
        if not ok or type(children) ~= "table" then return last end
        for _, candidate in ipairs(children) do
            if candidate ~= entry and shown(candidate) then
                local left, candidateBottom = position(candidate)
                if left and candidateBottom and math.abs(left - refLeft) <= 12 and candidateBottom < bottom
                    and not dependsOnEntry(candidate, {}, 0) then
                    last, bottom = candidate, candidateBottom
                end
            end
        end
        return last
    end

    local function arrange()
        if not entry or not character or not tabs then return end
        if Safe.inCombat() then pending = true; return end
        local last = lastVisibleTab()
        if not last then pcall(entry.Hide, entry); anchored = nil; return end
        if last ~= anchored then
            local ok = pcall(function()
                entry:ClearAllPoints()
                entry:SetPoint("TOPLEFT", last, "BOTTOMLEFT", 0, -2)
            end)
            if not ok then pending = true; return end
            anchored = last
        end
        pcall(entry.Show, entry)
        pending = false
    end

    local function initCharTab()
        local parent = _G.CharacterFrame
        local modeTabs = Safe.field(parent, "ModeTabs")
        if not parent or not modeTabs or not Safe.tableOK(Safe.field(modeTabs, "Tabs")) then return end
        if entry and (parent ~= character or modeTabs ~= tabs) then
            if Safe.inCombat() then pending = true; return end
            pcall(entry.Hide, entry)
            entry, anchored = nil, nil
        end
        character, tabs = parent, modeTabs
        if entry then arrange(); return end
        if Safe.inCombat() then pending = true; return end
        local candidate
        local ok, created = pcall(function()
            local tab = CreateFrame("Frame", nil, tabs, "LargeSideTabButtonTemplate")
            candidate = tab
            tab:Hide()
            tab:EnableMouse(true)
            tab.tooltipText = "Tigerio 无限工具箱"
            tab.Icon:SetTexture(ICON)
            tab:SetFillToInterior(true, 50)
            tab:SetChecked(false)
            tab:SetCustomOnMouseUpHandler(function(_, btn, upInside)
                if btn == "LeftButton" and upInside then Shell.Toggle() end
            end)
            return tab
        end)
        if not ok or not created then
            if candidate then pcall(candidate.Hide, candidate) end
            pending = true
            return
        end
        entry = created
        if type(hooksecurefunc) == "function" and type(character.UpdateTabLayout) == "function" then
            pcall(hooksecurefunc, character, "UpdateTabLayout", arrange)
        end
        if type(character.HookScript) == "function" then
            pcall(character.HookScript, character, "OnShow", arrange)
        end
        arrange()
    end

    for _, ev in ipairs({"PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED", "ADDON_LOADED"}) do
        Events.RegisterEvent("CharacterEntry", ev, function(event)
            if event == "PLAYER_REGEN_ENABLED" then
                if pending then initCharTab() end
            else
                initCharTab()
            end
        end)
    end
    Events.ScheduleInterval("CharacterEntry", 1.0, function()
        if character and shown(character) then initCharTab() end
    end)
end

-- 3. Unified /tft command router with friendly migration redirects to TigerUI (/tui).
local function printHelp()
    if not DEFAULT_CHAT_FRAME then return end
    DEFAULT_CHAT_FRAME:AddMessage("|cffffd100[Tigerio 无限工具箱 v0.3.0]|r 常用命令：")
    DEFAULT_CHAT_FRAME:AddMessage("  /tft — 打开或关闭练级与冒险编年史面板")
    DEFAULT_CHAT_FRAME:AddMessage("  /tft leveling | prof | dungeon | weapon — 练级与准备工具")
    DEFAULT_CHAT_FRAME:AddMessage("  /tft cal | map | party | luck — 升级日历 / 地图时长 / 同行记录 / 奇珍图鉴")
    DEFAULT_CHAT_FRAME:AddMessage("  /tft profile | log | debug — 配置方案 / 更新日志 / 诊断")
    DEFAULT_CHAT_FRAME:AddMessage("  提示：战斗 HUD、小地图、动作条与姓名板已迁入 |cff4dd0e1TigerUI (/tui)|r")
end

local PAGE_ALIASES = {
    leveling = "leveling", qol = "leveling",
    prof = "profession", profession = "profession",
    dungeon = "dungeon",
    weapon = "weapon", weapons = "weapon",
    cal = "calendar", calendar = "calendar",
    map = "maptime", maptime = "maptime",
    party = "companions", companions = "companions",
    luck = "luck",
    profile = "profiles", profiles = "profiles",
    log = "changelog", changelog = "changelog",
}

local MIGRATED_COMMANDS = {
    hud       = {"hud", "战斗 HUD"},
    buff      = {"buffs", "全职业增益监控"},
    buffs     = {"buffs", "全职业增益监控"},
    ui        = {"mapchat", "全局界面美化"},
    global    = {"mapchat", "全局界面美化"},
    bars      = {"actionbars", "动作条与微菜单"},
    chat      = {"mapchat", "悬浮聊天过滤"},
    layout    = {"theme", "统一布局编辑 (/tui layout)"},
    move      = {"theme", "通用窗口拖拽 (/tui move)"},
    resetmove = {"theme", "重置窗口位置 (/tui resetmove)"},
}

function toolbox.handleSlashCommand(msg)
    local cmd = (type(msg) == "string" and msg or ""):lower():match("^%s*(%S*)")
    if cmd == "" then Shell.Toggle(); return end
    if cmd == "help" or cmd == "?" then printHelp(); return end
    if cmd == "debug" then
        if type(toolbox.runDiagnostics) == "function" then toolbox.runDiagnostics(msg)
        elseif DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("[Tigerio 工具箱] 诊断模块未加载。") end
        return
    end
    local migrated = MIGRATED_COMMANDS[cmd]
    if migrated then
        redirectToTigerUI(migrated[1], migrated[2])
        return
    end
    local pageKey = PAGE_ALIASES[cmd]
    if pageKey then Shell.Open(pageKey); return end
    printHelp()
end

SLASH_TIGERIOFOREVERTOOLBOX1 = "/tft"
SlashCmdList.TIGERIOFOREVERTOOLBOX = toolbox.handleSlashCommand

SLASH_TFTHUD1 = "/tfthud"
SlashCmdList.TFTHUD = function() redirectToTigerUI("hud", "战斗 HUD") end

SLASH_TFTUI1 = "/tftui"
SlashCmdList.TFTUI = function() redirectToTigerUI("mapchat", "界面与动作条设置") end
