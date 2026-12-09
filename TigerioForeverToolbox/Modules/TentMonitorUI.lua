-- Compact Tent & XP Boost Monitor UI (656x376 embedded viewport).
local _, toolbox = ...
local Safe = toolbox.Safe
local Events = toolbox.Events
local Widgets = toolbox.Widgets
local TentMonitor = toolbox.TentMonitor

local window, message

local render
local function perform(fn, ...)
    local ok, success, reason = pcall(fn, ...)
    if not ok or success == false then
        message = Safe.text(reason, "操作失败")
    else
        message = (Safe.readable(reason) and type(reason) == "string" and reason ~= "") and Safe.text(reason) or nil
    end
    render()
end

local function createSegmentedRow(parent, x, y, title, choices, btnWidth, gap, onSelect)
    Widgets.Label(parent, x, y, title, "GameFontHighlightSmall", 312)
    local buttons = {}
    for idx, choice in ipairs(choices) do
        local val, cap = choice[1], choice[2]
        local b = Widgets.Button(parent, btnWidth, 22, cap, function() onSelect(val) end)
        b:SetPoint("TOPLEFT", x + (idx - 1) * (btnWidth + gap), -(y + 17))
        buttons[#buttons + 1] = {value = val, button = b}
    end
    return buttons
end

local function createWindow()
    local f = toolbox.createNativeWindow("TigerioForeverToolboxTentMonitorPage", "Tigerio 练级工具箱", 656, 376, "tent")
    Widgets.Section(f, 0,   4, 312, 348)
    Widgets.Section(f, 322, 4, 334, 348)

    -- Left column: live status dashboard
    local card = CreateFrame("Frame", nil, f)
    card:SetSize(288, 50)
    card:SetPoint("TOPLEFT", 12, -14)
    local cbg = card:CreateTexture(nil, "BACKGROUND")
    cbg:SetAllPoints(); cbg:SetColorTexture(0.11, 0.085, 0.062, 0.92)
    local accentBar = card:CreateTexture(nil, "OVERLAY")
    accentBar:SetPoint("TOPLEFT"); accentBar:SetPoint("BOTTOMLEFT"); accentBar:SetWidth(4)
    accentBar:SetColorTexture(1.0, 0.78, 0.20, 1)
    f.accentBar = accentBar
    f.stateTitle = Widgets.Label(card, 12, 8, "检测中…", "GameFontNormal", 268)
    f.stateSub   = Widgets.Label(card, 12, 28, "", "GameFontHighlightSmall", 268)
    f.stateSub:SetTextColor(0.82, 0.78, 0.70)

    Widgets.Label(f, 12, 72, "双倍休息经验池", "GameFontHighlightSmall", 104)
    f.xpText = Widgets.Label(f, 112, 72, "—", "GameFontHighlightSmall", 188)
    f.xpText:SetJustifyH("RIGHT")

    local barBg = CreateFrame("Frame", nil, f)
    barBg:SetSize(288, 12)
    barBg:SetPoint("TOPLEFT", 12, -90)
    local bbgTex = barBg:CreateTexture(nil, "BACKGROUND")
    bbgTex:SetAllPoints(); bbgTex:SetColorTexture(0.09, 0.07, 0.05, 0.95)
    local barFill = barBg:CreateTexture(nil, "ARTWORK")
    barFill:SetPoint("TOPLEFT", 1, -1); barFill:SetPoint("BOTTOMLEFT", 1, 1)
    barFill:SetWidth(1)
    barFill:SetColorTexture(0.32, 0.72, 0.98, 0.92)
    f.xpBarFill = barFill

    local function infoRow(y, labelText)
        local l = Widgets.Label(f, 12, y, labelText, "GameFontHighlightSmall", 98)
        l:SetTextColor(0.74, 0.69, 0.60)
        return Widgets.Label(f, 110, y, "—", "GameFontHighlightSmall", 192)
    end
    f.restCDText    = infoRow(112, "强化休息冷却：")
    f.campStateText = infoRow(134, "营火 / 坐火：")
    f.bonusBuffText = infoRow(156, "露营 / 经验：")
    f.selfTentText  = infoRow(178, "自有帐篷：")
    f.muteText      = infoRow(200, "静默状态：")

    local previewBtn = Widgets.Button(f, 138, 24, "预览悬浮条 (12秒)", function()
        perform(toolbox.previewTentMonitor, 12)
    end)
    previewBtn:SetPoint("TOPLEFT", 12, -238)

    local refreshBtn = Widgets.Button(f, 138, 24, "立即刷新状态", function()
        toolbox.refreshTentMonitor()
        message = "已刷新帐篷状态"
        render()
    end)
    refreshBtn:SetPoint("TOPLEFT", 162, -238)

    local clearMuteBtn = Widgets.Button(f, 138, 24, "清除稍后/隐藏", function()
        perform(toolbox.clearTentMonitorMute)
    end)
    clearMuteBtn:SetPoint("TOPLEFT", 12, -270)

    local resetPosBtn = Widgets.Button(f, 138, 24, "复位悬浮条位置", function()
        perform(toolbox.resetTentMonitorPosition)
    end)
    resetPosBtn:SetPoint("TOPLEFT", 162, -270)

    local leftHint = Widgets.Label(f, 12, 308, "悬浮条可左键拖动保存位置，右键快捷打开本页。", "GameFontDisableSmall", 288)
    leftHint:SetTextColor(0.68, 0.63, 0.55)

    -- Right column: settings
    f.enableCheck = Widgets.CheckBox(f, 336, 14, "启用帐篷监控（满级角色自动静默）", function(self)
        local v = self:GetChecked()
        if not Safe.readable(v) then render(); return end
        perform(toolbox.setTentMonitorOption, "enabled", v == true or v == 1)
    end)

    f.capButtons = createSegmentedRow(f, 336, 44, "目标帐篷类型（双倍补满上限）", {
        {20, "资深探险帐篷 (20%)"},
        {5,  "制皮营地帐篷 (5%)"},
    }, 150, 8, function(val) perform(toolbox.setTentMonitorOption, "tentCapPct", val) end)

    f.thresholdButtons = createSegmentedRow(f, 336, 90, "双倍经验低于以下阈值时提醒", {
        {0, "耗尽0%"}, {5, "<5%"}, {10, "<10%"}, {"cap", "未满即提"},
    }, 73, 5, function(val) perform(toolbox.setTentMonitorOption, "remindThreshold", val) end)

    f.modeButtons = createSegmentedRow(f, 336, 136, "悬浮条显示方式", {
        {"remind", "仅需吃 / 坐火显示"},
        {"always", "常驻迷你状态条"},
    }, 150, 8, function(val) perform(toolbox.setTentMonitorOption, "displayMode", val) end)

    f.sleepBagCheck = Widgets.CheckBox(f, 336, 184, "附带监控「舒适睡袋」(+3% 经验 Buff)", function(self)
        local v = self:GetChecked()
        if not Safe.readable(v) then render(); return end
        perform(toolbox.setTentMonitorOption, "watchSleepBag", v == true or v == 1)
    end)

    f.foodBuffCheck = Widgets.CheckBox(f, 336, 212, "附带监控「进食充分」(+5% 杀怪 Buff)", function(self)
        local v = self:GetChecked()
        if not Safe.readable(v) then render(); return end
        perform(toolbox.setTentMonitorOption, "watchFoodBuff", v == true or v == 1)
    end)

    f.chatCheck = Widgets.CheckBox(f, 336, 242, "聊天框文字提醒", function(self)
        local v = self:GetChecked()
        if not Safe.readable(v) then render(); return end
        perform(toolbox.setTentMonitorOption, "chatAlert", v == true or v == 1)
    end)

    f.soundCheck = Widgets.CheckBox(f, 496, 242, "播放提示音", function(self)
        local v = self:GetChecked()
        if not Safe.readable(v) then render(); return end
        perform(toolbox.setTentMonitorOption, "soundAlert", v == true or v == 1)
    end)

    f.combatCheck = Widgets.CheckBox(f, 336, 272, "战斗中隐藏悬浮条，脱战后再弹出", function(self)
        local v = self:GetChecked()
        if not Safe.readable(v) then render(); return end
        perform(toolbox.setTentMonitorOption, "hideInCombat", v == true or v == 1)
    end)

    local rightNote = Widgets.Label(f, 336, 306, "机制：仅在未满级、无「强化休息」冷却且双倍不足时提醒，绝不误报。", "GameFontDisableSmall", 308)
    rightNote:SetTextColor(0.68, 0.63, 0.55)

    f.status = Widgets.Label(f, 4, 356, "", "GameFontHighlightSmall", 648)
    f:Hide()
    return f
end

render = function()
    if not window or not window:IsShown() then return end
    local snap = toolbox.getTentMonitorSnapshot and toolbox.getTentMonitorSnapshot()
    if not snap then return end

    local accent = snap.accent or {1, 0.82, 0}
    window.accentBar:SetColorTexture(accent[1], accent[2], accent[3], 1)
    window.stateTitle:SetTextColor(accent[1], accent[2], accent[3])
    window.stateTitle:SetText(snap.headline or "")
    window.stateSub:SetText(snap.subline or "")

    if snap.xp then
        window.xpText:SetText(string.format("%.1f%% (%d/%d)", snap.xp.pct, math.floor(snap.xp.rested), math.floor(snap.xp.maxXP)))
        local ratio = math.max(0, math.min(1, snap.xp.pct / math.max(1, snap.tentCapPct)))
        window.xpBarFill:SetWidth(math.max(1, math.floor(286 * ratio)))
        if snap.xp.pct >= snap.tentCapPct then
            window.xpBarFill:SetColorTexture(0.32, 0.76, 1.0, 0.95)
        elseif snap.state == "READY_TO_EAT" then
            window.xpBarFill:SetColorTexture(1.0, 0.65, 0.18, 0.95)
        else
            window.xpBarFill:SetColorTexture(0.35, 0.82, 0.52, 0.95)
        end
    else
        window.xpText:SetText("未知")
        window.xpBarFill:SetWidth(1)
    end

    if snap.auras.restCD then
        local rem = snap.auras.restCD.remaining > 0 and TentMonitor.formatDuration(snap.auras.restCD.remaining) or "冷却中"
        window.restCDText:SetText("剩 " .. rem)
        window.restCDText:SetTextColor(1, 0.78, 0.30)
    elseif snap.auras.restricted then
        window.restCDText:SetText("战斗中受限")
        window.restCDText:SetTextColor(0.72, 0.70, 0.65)
    else
        window.restCDText:SetText("已就绪（可吃）")
        window.restCDText:SetTextColor(0.35, 0.88, 0.52)
    end

    if snap.auras.sitting then
        window.campStateText:SetText("坐火吃帐篷中")
        window.campStateText:SetTextColor(0.35, 0.88, 0.52)
    elseif snap.auras.campfire then
        window.campStateText:SetText("营火在附近")
        window.campStateText:SetTextColor(1.0, 0.82, 0.25)
    else
        window.campStateText:SetText("未在营火旁")
        window.campStateText:SetTextColor(0.72, 0.70, 0.65)
    end

    local bonusParts = {}
    if snap.auras.campBuff then bonusParts[#bonusParts + 1] = "露营增益" end
    if snap.auras.sleepBag then bonusParts[#bonusParts + 1] = "睡袋(+3%)" end
    if snap.auras.foodBuff then bonusParts[#bonusParts + 1] = "进食(+5%)" end
    window.bonusBuffText:SetText(#bonusParts > 0 and table.concat(bonusParts, " · ") or "无")

    local itemParts = {}
    if snap.items.hasSenior then
        itemParts[#itemParts + 1] = "资深(" .. (snap.items.seniorRem <= 0 and "就绪" or ("冷" .. TentMonitor.formatShortDuration(snap.items.seniorRem))) .. ")"
    end
    if snap.items.lwName then
        itemParts[#itemParts + 1] = snap.items.lwName .. "(" .. (snap.items.lwRem <= 0 and "就绪" or ("冷" .. TentMonitor.formatShortDuration(snap.items.lwRem))) .. ")"
    end
    window.selfTentText:SetText(#itemParts > 0 and table.concat(itemParts, " · ") or "未持有（可蹭队）")

    if snap.snoozed then
        window.muteText:SetText("稍后中（剩 " .. TentMonitor.formatDuration(snap.snoozeRemaining) .. "）")
    elseif snap.dismissed then
        window.muteText:SetText("本轮已隐藏")
    else
        window.muteText:SetText("正常监控")
    end

    window.enableCheck:SetChecked(snap.enabled == true)
    window.sleepBagCheck:SetChecked(snap.watchSleepBag == true)
    window.foodBuffCheck:SetChecked(snap.watchFoodBuff == true)
    window.chatCheck:SetChecked(toolbox.getTentMonitorOption("chatAlert", true) ~= false)
    window.soundCheck:SetChecked(toolbox.getTentMonitorOption("soundAlert", true) ~= false)
    window.combatCheck:SetChecked(toolbox.getTentMonitorOption("hideInCombat", true) ~= false)

    for _, entry in ipairs(window.capButtons) do Widgets.SetButtonActive(entry.button, snap.tentCapPct == entry.value) end
    for _, entry in ipairs(window.thresholdButtons) do Widgets.SetButtonActive(entry.button, snap.remindThreshold == entry.value) end
    for _, entry in ipairs(window.modeButtons) do Widgets.SetButtonActive(entry.button, snap.displayMode == entry.value) end

    window.status:SetText(message or "")
end

function toolbox.toggleTentMonitor()
    if not window then window = createWindow() end
    if window:IsShown() then window:Hide(); return end
    message = nil
    window:Show()
    toolbox.refreshTentMonitor()
    render()
end

Events.On("TentMonitorUI", "TENT_MONITOR_CHANGED", render)
Events.On("TentMonitorUI", "CONFIG_CHANGED", render)
