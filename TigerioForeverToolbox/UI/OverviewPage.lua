-- Compact Overview & Leveling Readiness Dashboard (656x376 embedded viewport).
-- Displays 4 live readiness cards (Tent & XP, Bags & Durability, Growth & Gear, Hearthstone)
-- plus one-screen leveling & town-QoL switches.
local _, toolbox = ...
local Safe = toolbox.Safe
local Events = toolbox.Events
local DB = toolbox.DB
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

local function createCard(parent, x, y, width, height, heading, onClick)
    local card = CreateFrame(onClick and "Button" or "Frame", nil, parent)
    card:SetSize(width, height)
    card:SetPoint("TOPLEFT", x, -y)
    local bg = card:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.11, 0.085, 0.062, 0.92)
    if onClick then
        local hl = card:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints()
        hl:SetColorTexture(0.90, 0.67, 0.25, 0.14)
        card:SetScript("OnClick", onClick)
    end
    local bar = card:CreateTexture(nil, "OVERLAY")
    bar:SetPoint("TOPLEFT"); bar:SetPoint("BOTTOMLEFT"); bar:SetWidth(3)
    bar:SetColorTexture(0.75, 0.60, 0.28, 0.9)
    card.bar = bar
    local hdr = Widgets.Label(card, 12, 6, heading, "GameFontNormalSmall", width - 20)
    hdr:SetTextColor(0.75, 0.68, 0.56)
    card.main = Widgets.Label(card, 12, 22, "—", "GameFontNormal", width - 20)
    card.sub  = Widgets.Label(card, 12, 41, "", "GameFontHighlightSmall", width - 20)
    card.sub:SetTextColor(0.78, 0.75, 0.68)
    return card
end

local function createMiniChoices(parent, x, y, title, choices, onSelect)
    local lbl = Widgets.Label(parent, x, y + 4, title, "GameFontHighlightSmall", 98)
    lbl:SetTextColor(0.84, 0.80, 0.72)
    local buttons = {}
    for i, pair in ipairs(choices) do
        local val, text = pair[1], pair[2]
        local b = Widgets.Button(parent, 48, 22, text, function() onSelect(val) end)
        b:SetPoint("TOPLEFT", x + 100 + (i - 1) * 52, -y)
        buttons[#buttons + 1] = {value = val, button = b}
    end
    return buttons
end

local function createWindow()
    local f = toolbox.createNativeWindow("TigerioForeverToolboxOverviewPage", "Tigerio 练级工具箱", 656, 376, "overview")

    f.charInfo = Widgets.Label(f, 4, 4, "练级备战总览", "GameFontNormal", 520)
    local refreshBtn = Widgets.Button(f, 84, 20, "立即刷新", function()
        if toolbox.refreshTentMonitor then toolbox.refreshTentMonitor() end
        if toolbox.refreshLevelingPrep then toolbox.refreshLevelingPrep() end
        message = "状态已刷新"
        render()
    end)
    refreshBtn:SetPoint("TOPRIGHT", -2, -2)

    -- 2x2 real-time readiness cards (322 x 60 each)
    f.cardTent   = createCard(f, 0,   28, 322, 60, "帐篷与双倍经验（点击配置）", function()
        if toolbox.Shell then toolbox.Shell.Open("tent") end
    end)
    f.cardBags   = createCard(f, 334, 28, 322, 60, "背包空位与装备耐久")
    f.cardGrowth = createCard(f, 0,   96, 322, 60, "角色成长与待换装备", function()
        if toolbox.refreshGearCandidates then toolbox.refreshGearCandidates() end
    end)
    f.cardTown   = createCard(f, 334, 96, 322, 60, "回城准备与休息区")

    Widgets.Divider(f, 0, 164, 656)
    Widgets.Section(f, 0, 174, 656, 178)

    -- Left column switches
    f.tentCheck = Widgets.CheckBox(f, 16, 186, "帐篷与休息经验监控（到点提醒）", function(self)
        local v = self:GetChecked()
        if not Safe.readable(v) then render(); return end
        perform(toolbox.setTentMonitorOption, "enabled", v == true or v == 1)
    end)
    f.gearCheck = Widgets.CheckBox(f, 16, 216, "背包装备升级弹窗与一键换装", function(self)
        local v = self:GetChecked()
        if not Safe.readable(v) then render(); return end
        perform(toolbox.setGearHintsEnabled, v == true or v == 1)
    end)
    f.levelUpCheck = Widgets.CheckBox(f, 16, 246, "升级时在聊天框汇总单条待办", function(self)
        local v = self:GetChecked()
        if not Safe.readable(v) then render(); return end
        perform(DB.Set, "leveling", "levelUpSummary", v == true or v == 1)
    end)

    f.durButtons = createMiniChoices(f, 16, 280, "低耐久预警：", {
        {0, "关闭"}, {25, "25%"}, {30, "30%"}, {40, "40%"},
    }, function(val)
        perform(DB.Set, "leveling", "lowDurabilityPct", val)
        if toolbox.refreshLevelingPrep then toolbox.refreshLevelingPrep() end
    end)

    f.bagButtons = createMiniChoices(f, 16, 312, "空位预警：", {
        {0, "关闭"}, {2, "2格"}, {4, "4格"}, {6, "6格"},
    }, function(val)
        perform(DB.Set, "leveling", "lowBagSlots", val)
        if toolbox.refreshLevelingPrep then toolbox.refreshLevelingPrep() end
    end)

    -- Right column switches
    f.sellCheck = Widgets.CheckBox(f, 348, 186, "访问商人时自动出售灰色物品", function(self)
        local v = self:GetChecked()
        if not Safe.readable(v) then render(); return end
        perform(toolbox.setMerchantOption, "sellJunk", v == true or v == 1)
    end)
    f.repairCheck = Widgets.CheckBox(f, 348, 216, "访问商人时自动修理装备", function(self)
        local v = self:GetChecked()
        if not Safe.readable(v) then render(); return end
        perform(toolbox.setMerchantOption, "autoRepair", v == true or v == 1)
    end)
    f.mailCheck = Widgets.CheckBox(f, 348, 246, "邮箱发件栏快捷收件人选择", function(self)
        local v = self:GetChecked()
        if not Safe.readable(v) then render(); return end
        perform(toolbox.setMailRecipientsEnabled, v == true or v == 1)
    end)

    local goTentBtn = Widgets.Button(f, 146, 24, "详细配置帐篷监控 →", function()
        if toolbox.Shell then toolbox.Shell.Open("tent") end
    end)
    goTentBtn:SetPoint("TOPLEFT", 348, -288)

    local resetBtn = Widgets.Button(f, 122, 24, "恢复默认设置", function()
        perform(DB.Reset)
    end)
    resetBtn:SetPoint("TOPLEFT", 506, -288)

    local note = Widgets.Label(f, 348, 322, "说明：所有设置全账号共享；满级号自动静默练级监控。", "GameFontDisableSmall", 296)
    note:SetTextColor(0.68, 0.63, 0.55)

    f.status = Widgets.Label(f, 4, 356, "", "GameFontHighlightSmall", 648)
    f:Hide()
    return f
end

render = function()
    if not window or not window:IsShown() then return end

    local name = Safe.call(UnitName, "player") or "当前角色"
    local _, className = Safe.playerClass()
    local prep = toolbox.getLevelingPrepSnapshot and toolbox.getLevelingPrepSnapshot() or {}
    local tent = toolbox.getTentMonitorSnapshot and toolbox.getTentMonitorSnapshot() or {}

    window.charInfo:SetText(string.format("%s · %s · %s 级",
        Safe.text(name, "角色"), Safe.text(className, ""), tostring(prep.level or "?")))

    -- Card 1: Tent & XP
    local tAccent = tent.accent or {1, 0.82, 0}
    window.cardTent.bar:SetColorTexture(tAccent[1], tAccent[2], tAccent[3], 1)
    window.cardTent.main:SetTextColor(tAccent[1], tAccent[2], tAccent[3])
    window.cardTent.main:SetText(tent.headline or "帐篷监控未就绪")
    window.cardTent.sub:SetText(tent.subline or "")

    -- Card 2: Bags & Durability
    local bagStr = (prep.bagFree ~= nil and prep.bagTotal ~= nil)
        and string.format("空位 %d / %d", prep.bagFree, prep.bagTotal) or "背包未知"
    local durStr = prep.minDurability ~= nil
        and string.format("最低耐久 %d%%", prep.minDurability) or "耐久未知"
    window.cardBags.main:SetText(bagStr .. "  ·  " .. durStr)
    if prep.durabilityLow or prep.bagsLow then
        window.cardBags.bar:SetColorTexture(1.0, 0.42, 0.22, 1)
        window.cardBags.main:SetTextColor(1.0, 0.58, 0.25)
        window.cardBags.sub:SetText(prep.durabilityLow and "装备耐久偏低，回城记得修理" or "背包空位偏紧，注意清理")
    else
        window.cardBags.bar:SetColorTexture(0.32, 0.82, 0.52, 1)
        window.cardBags.main:SetTextColor(0.92, 0.88, 0.80)
        window.cardBags.sub:SetText("背包与装备耐久良好")
    end

    -- Card 3: Growth & Gear
    local talStr = prep.talents ~= nil and ("未用天赋 " .. tostring(prep.talents)) or "天赋状态未知"
    local gearStr = string.format("待换高装等 %d 件", prep.gearCandidates or 0)
    window.cardGrowth.main:SetText(talStr .. "  ·  " .. gearStr)
    if (prep.talents or 0) > 0 or (prep.gearCandidates or 0) > 0 then
        window.cardGrowth.bar:SetColorTexture(1.0, 0.82, 0.20, 1)
        window.cardGrowth.main:SetTextColor(1.0, 0.85, 0.25)
        window.cardGrowth.sub:SetText((prep.gearCandidates or 0) > 0 and "点击重扫背包装备候选" or "记得及时分配天赋点")
    else
        window.cardGrowth.bar:SetColorTexture(0.45, 0.72, 0.95, 1)
        window.cardGrowth.main:SetTextColor(0.92, 0.88, 0.80)
        window.cardGrowth.sub:SetText("当前无待处理天赋或背包装备")
    end

    -- Card 4: Hearthstone & Resting
    local hs = prep.hearthstone or {}
    if not hs.hasItem then
        window.cardTown.main:SetText("炉石：未在背包找到")
        window.cardTown.bar:SetColorTexture(0.65, 0.60, 0.52, 1)
        window.cardTown.main:SetTextColor(0.75, 0.72, 0.66)
    elseif hs.ready then
        window.cardTown.main:SetText("炉石：已就绪")
        window.cardTown.bar:SetColorTexture(0.32, 0.82, 0.52, 1)
        window.cardTown.main:SetTextColor(0.35, 0.88, 0.55)
    else
        local remStr = TentMonitor and TentMonitor.formatDuration(hs.remaining) or (tostring(math.ceil(hs.remaining / 60)) .. "分")
        window.cardTown.main:SetText("炉石冷却：" .. remStr)
        window.cardTown.bar:SetColorTexture(0.95, 0.72, 0.25, 1)
        window.cardTown.main:SetTextColor(1.0, 0.82, 0.35)
    end
    window.cardTown.sub:SetText(prep.isResting and "当前处于主城 / 旅馆休息区" or "当前位于野外区域")

    -- Switches
    window.tentCheck:SetChecked(DB.Get("tent", "enabled", true) ~= false)
    window.gearCheck:SetChecked(DB.Get("leveling", "gearHints", true) ~= false)
    window.levelUpCheck:SetChecked(DB.Get("leveling", "levelUpSummary", true) ~= false)
    window.sellCheck:SetChecked(DB.Get("merchant", "sellJunk", false) == true)
    window.repairCheck:SetChecked(DB.Get("merchant", "autoRepair", false) == true)
    window.mailCheck:SetChecked(DB.Get("leveling", "mailRecipients", true) ~= false)

    local durVal = DB.Get("leveling", "lowDurabilityPct", 30)
    for _, item in ipairs(window.durButtons) do Widgets.SetButtonActive(item.button, durVal == item.value) end
    local bagVal = DB.Get("leveling", "lowBagSlots", 4)
    for _, item in ipairs(window.bagButtons) do Widgets.SetButtonActive(item.button, bagVal == item.value) end

    window.status:SetText(message or "")
end

function toolbox.toggleOverviewPage()
    if not window then window = createWindow() end
    if window:IsShown() then window:Hide(); return end
    message = nil
    window:Show()
    if toolbox.refreshTentMonitor then toolbox.refreshTentMonitor() end
    if toolbox.refreshLevelingPrep then toolbox.refreshLevelingPrep() end
    render()
end

Events.On("OverviewPage", "TENT_MONITOR_CHANGED", render)
Events.On("OverviewPage", "LEVELING_PREP_CHANGED", render)
Events.On("OverviewPage", "CONFIG_CHANGED", render)
Events.On("OverviewPage", "SETTINGS_CHANGED", render)
