-- Unified entry points: Minimap shortcut, Character panel side-tab, and /tft command router.
-- Eliminates duplicate hardcoded page lists across CharacterEntry & MinimapEntry.
local _, toolbox = ...
local Safe = toolbox.Safe
local Events = toolbox.Events
local Shell = toolbox.Shell
local LayoutEdit = toolbox.LayoutEdit
local Theme = toolbox.Theme

local ICON = Theme.ICON_PATH

-- 1. Minimap permanent lightweight button (left-click toggles Shell, right-click toggles Layout Edit Mode).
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
                    if mouse == "RightButton" then LayoutEdit.Toggle()
                    else Shell.Toggle() end
                end)
                f:SetScript("OnEnter", function(self)
                    if GameTooltip then
                        GameTooltip:SetOwner(self, "ANCHOR_LEFT")
                        GameTooltip:SetText("Tigerio 无限工具箱")
                        GameTooltip:AddLine("左键：打开 / 关闭主面板", 0.85, 0.82, 0.72)
                        GameTooltip:AddLine("右键：进入 / 退出布局编辑模式", 0.85, 0.82, 0.72)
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

-- 3. Unified /tft command router (replaces fragmented command dispatch while preserving all subcommands).
local function printHelp()
    if not DEFAULT_CHAT_FRAME then return end
    DEFAULT_CHAT_FRAME:AddMessage("|cffffd100[Tigerio 无限工具箱]|r 常用命令：")
    DEFAULT_CHAT_FRAME:AddMessage("  /tft — 打开或关闭主面板")
    DEFAULT_CHAT_FRAME:AddMessage("  /tft hud | buff | ui | leveling | profile — 直达对应设置页")
    DEFAULT_CHAT_FRAME:AddMessage("  /tft layout — 一键解锁 / 锁定全部框体布局")
    DEFAULT_CHAT_FRAME:AddMessage("  /tft chat | cal | map | party | dungeon | weapon | luck | log — 打开对应工具页")
    DEFAULT_CHAT_FRAME:AddMessage("  /tft move | resetmove — 通用窗口拖拽 / 重置窗口位置")
end

local PAGE_ALIASES = {
    hud = "hud",
    buff = "buffs", buffs = "buffs",
    ui = "globalui", global = "globalui", bars = "globalui",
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

function toolbox.handleSlashCommand(msg)
    local cmd = (type(msg) == "string" and msg or ""):lower():match("^%s*(%S*)")
    if cmd == "" then Shell.Toggle(); return end
    if cmd == "help" or cmd == "?" then printHelp(); return end
    if cmd == "layout" then LayoutEdit.Toggle(); return end
    if cmd == "move" then
        if type(toolbox.toggleFrameMove) == "function" then toolbox.toggleFrameMove() end
        return
    end
    if cmd == "resetmove" then
        if type(toolbox.resetFrameMoves) == "function" then toolbox.resetFrameMoves() end
        return
    end
    if cmd == "chat" then
        if type(toolbox.toggleChatFilter) == "function" then toolbox.toggleChatFilter() end
        return
    end
    if cmd == "debug" then
        if type(toolbox.runDiagnostics) == "function" then toolbox.runDiagnostics(msg)
        elseif DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("[Tigerio 工具箱] 诊断模块未加载。") end
        return
    end
    local pageKey = PAGE_ALIASES[cmd]
    if pageKey then Shell.Open(pageKey); return end
    printHelp()
end

SLASH_TIGERIOFOREVERTOOLBOX1 = "/tft"
SlashCmdList.TIGERIOFOREVERTOOLBOX = toolbox.handleSlashCommand
