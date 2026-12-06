-- Universal Buff Monitor configuration view (embedded inside the unified Shell).
local _, toolbox = ...
local Safe = toolbox.Safe
local Events = toolbox.Events
local ClassInfo = toolbox.ClassInfo

local window, message

local function label(parent, x, y, text, font)
    local result = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
    result:SetPoint("TOPLEFT", x, -y)
    result:SetJustifyH("LEFT")
    result:SetText(text or "")
    return result
end

local function button(parent, width, height, text)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width, height)
    local background = b:CreateTexture(nil, "BACKGROUND")
    background:SetAllPoints()
    background:SetColorTexture(0.14, 0.105, 0.075, 0.95)
    local highlight = b:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    highlight:SetColorTexture(0.9, 0.67, 0.25, 0.18)
    local caption = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    caption:SetPoint("CENTER")
    caption:SetText(text or "")
    b.caption, b.background = caption, background
    return b
end

local function editBox(parent, width)
    local box = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    box:SetSize(width, 24)
    box:SetAutoFocus(false)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    return box
end

local render
local function perform(method, ...)
    if Safe.inCombat() then message = "战斗中无法配置"; render(); return end
    if type(method) ~= "function" then message = "增益监控不可用"; render(); return end
    local ok, success, reason = pcall(method, ...)
    if not ok or success ~= true then
        message = Safe.text(reason, "操作失败")
    else
        message = nil
    end
    render()
end

local function createWindow()
    local f = toolbox.createNativeWindow("TigerioForeverToolboxBuffConfig", "Tigerio 的无限升级工具箱", 800, 540, "buffs")
    label(f, 28, 40, "增益监控（全职业）", "GameFontNormalLarge")
    f.classBadge = label(f, 220, 45, "", "GameFontHighlightSmall")

    local enableCheck = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
    enableCheck:SetSize(24, 24)
    enableCheck:SetPoint("TOPLEFT", 580, -39)
    label(f, 608, 44, "启用增益监控", "GameFontHighlightSmall")
    enableCheck:SetScript("OnClick", function(self)
        local val = self:GetChecked()
        if not Safe.readable(val) then render(); return end
        perform(toolbox.setBuffMonitorEnabled, val == true or val == 1)
    end)
    f.enableCheck = enableCheck

    local resetPos = button(f, 76, 22, "复位位置")
    resetPos:SetPoint("TOPLEFT", 700, -40)
    resetPos:SetScript("OnClick", function() perform(toolbox.resetBuffMonitorPosition) end)

    toolbox.nativeDivider(f, 22, 74, 755)
    toolbox.nativeSection(f, 18, 86, 366, 422)
    toolbox.nativeSection(f, 394, 86, 388, 422)

    label(f, 32, 98, "已学技能（点击添加到右侧监控）", "GameFontNormal")
    label(f, 408, 98, "当前监控列表（最多 6 项，点击移除）", "GameFontNormal")

    label(f, 32, 126, "搜索")
    f.search = editBox(f, 260)
    f.search:SetPoint("TOPLEFT", 78, -119)
    f.search:SetScript("OnTextChanged", function() if f:IsShown() then render() end end)

    local scroll = CreateFrame("ScrollFrame", "TigerioForeverToolboxBuffScroll", f, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 32, -152); scroll:SetSize(316, 340)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(308, 1); scroll:SetScrollChild(content)
    f.scroll, f.content, f.spells, f.watches = scroll, content, {}, {}

    label(f, 408, 336, "法术 ID")
    f.idBox = editBox(f, 130)
    f.idBox:SetPoint("TOPLEFT", 472, -329)
    f.idBox:SetNumeric(true)
    local add = button(f, 72, 24, "添加")
    add:SetPoint("TOPLEFT", 614, -329)
    add:SetScript("OnClick", function()
        local value = f.idBox:GetText()
        if not Safe.readable(value) or type(value) ~= "string" then message = "请输入法术 ID"; render(); return end
        local id = tonumber(value)
        if not Safe.validID(id) then message = "请输入有效法术 ID"; render(); return end
        perform(toolbox.addBuffWatch, id)
    end)
    f.idBox:SetScript("OnEnterPressed", function() add:Click() end)

    f.status = label(f, 408, 364, "")
    f.status:SetWidth(350)

    label(f, 408, 392, "本职业常用增益（快捷添加）", "GameFontNormal")
    f.suggestions = {}
    for i = 1, 5 do
        local suggestion = button(f, 69, 24, "")
        suggestion:SetPoint("TOPLEFT", 408 + (i - 1) * 72, -414)
        suggestion.caption:SetWidth(67)
        suggestion:SetScript("OnClick", function(self)
            if self.spellID then perform(toolbox.addBuffWatch, self.spellID) end
        end)
        suggestion:Hide()
        f.suggestions[i] = suggestion
    end

    label(f, 408, 462, "显示模式", "GameFontNormal")
    f.modeButtons = {}
    for index, choice in ipairs({{"always", "总是显示"}, {"missing", "仅缺失提醒"}}) do
        local selectedMode = choice[1]
        local modeButton = button(f, 96, 24, choice[2])
        modeButton:SetPoint("TOPLEFT", 482 + (index - 1) * 104, -455)
        modeButton:SetScript("OnClick", function()
            perform(toolbox.setBuffDisplayMode, selectedMode)
        end)
        f.modeButtons[selectedMode] = modeButton
    end
    f:Hide()
    return f
end

render = function()
    if not window or not window:IsShown() then return end
    local token, localized = Safe.playerClass()
    local r, g, b = ClassInfo.colorForClass(token)
    window.classBadge:SetText("当前职业：" .. (ClassInfo.NAMES[token] or localized or "未知"))
    window.classBadge:SetTextColor(r, g, b)

    local enabled = Safe.call(toolbox.getBuffMonitorEnabled)
    window.enableCheck:SetChecked(enabled ~= false)
    if Safe.inCombat() then window.enableCheck:Disable() else window.enableCheck:Enable() end

    local watches = Safe.call(toolbox.getBuffWatchList)
    if not Safe.tableOK(watches) then watches = {} end
    local selected = {}
    for _, id in ipairs(watches) do if type(id) == "number" then selected[id] = true end end

    local query = window.search:GetText()
    if not Safe.readable(query) or type(query) ~= "string" then query = "" end
    query = query:lower():match("^%s*(.-)%s*$")

    local spells, count = ClassInfo.scanSpellBook(false), 0
    for _, entry in ipairs(spells or {}) do
        if entry.name:lower():find(query, 1, true) or tostring(entry.id):find(query, 1, true) then
            count = count + 1
            local row = window.spells[count]
            if not row then
                row = button(window.content, 304, 26, "")
                row:SetPoint("TOPLEFT", 0, -(count - 1) * 29)
                row.icon = row:CreateTexture(nil, "ARTWORK"); row.icon:SetSize(22, 22); row.icon:SetPoint("LEFT", 3, 0)
                row.text = label(row, 30, 5, ""); row.text:SetWidth(270)
                row:SetScript("OnClick", function(self) perform(toolbox.addBuffWatch, self.spellID) end)
                window.spells[count] = row
            end
            row.spellID = entry.id
            row.text:SetText(entry.name .. "  " .. entry.id .. (selected[entry.id] and "  ✓" or ""))
            if type(entry.icon) == "string" or type(entry.icon) == "number" then
                row.icon:SetTexture(entry.icon); row.icon:Show()
            else
                row.icon:Hide()
            end
            row:Show()
        end
    end
    for i = count + 1, #window.spells do window.spells[i]:Hide() end
    window.content:SetHeight(math.max(1, count * 29))

    for i = 1, 6 do
        local row = window.watches[i]
        if not row then
            row = button(window, 356, 28, "")
            row:SetPoint("TOPLEFT", 408, -124 - (i - 1) * 33)
            row.icon = row:CreateTexture(nil, "ARTWORK"); row.icon:SetSize(22, 22); row.icon:SetPoint("LEFT", 4, 0)
            row.text = label(row, 32, 6, ""); row.text:SetWidth(315)
            row:SetScript("OnClick", function(self) if self.spellID then perform(toolbox.removeBuffWatch, self.spellID) end end)
            window.watches[i] = row
        end
        local id = watches[i]
        if type(id) == "number" then
            local name, icon = ClassInfo.spellInfo(id)
            row.spellID = id
            row.text:SetText((name and name ~= "" and name or "未知") .. "  (" .. id .. ")   ×")
            if type(icon) == "string" or type(icon) == "number" then
                row.icon:SetTexture(icon); row.icon:Show()
            else
                row.icon:Hide()
            end
            row:Show()
        else
            row.spellID = nil
            row:Hide()
        end
    end

    local presets = ClassInfo.presetsForCurrentClass()
    local shownPreset = 0
    for _, spellID in ipairs(presets) do
        if shownPreset >= #window.suggestions then break end
        local name = ClassInfo.spellInfo(spellID)
        if name and name ~= "" then
            shownPreset = shownPreset + 1
            local s = window.suggestions[shownPreset]
            s.spellID = spellID
            s.caption:SetText(name)
            s:Show()
        end
    end
    for i = shownPreset + 1, #window.suggestions do
        window.suggestions[i].spellID = nil
        window.suggestions[i]:Hide()
    end

    local mode = Safe.call(toolbox.getBuffDisplayMode)
    for name, modeButton in pairs(window.modeButtons) do
        if mode == name then
            modeButton.caption:SetTextColor(1, 0.82, 0)
            modeButton.background:SetColorTexture(0.35, 0.25, 0.11, 1)
        else
            modeButton.caption:SetTextColor(0.8, 0.8, 0.8)
            modeButton.background:SetColorTexture(0.14, 0.105, 0.075, 0.95)
        end
        if (mode == "missing" or mode == "always") and not Safe.inCombat() then
            modeButton:Enable()
        else
            modeButton:Disable()
        end
    end

    window.status:SetText(message or (Safe.inCombat() and "战斗中无法修改监控项" or (not spells and "技能列表暂不可用，可手动输入法术 ID" or "")))
end

function toolbox.toggleBuffConfig()
    if not window then window = createWindow() end
    if window:IsShown() then window:Hide(); return end
    message = nil
    window:Show()
    render()
end

function toolbox.openBuffConfig()
    if Safe.inCombat() then return false, "战斗中无法配置" end
    if not window then window = createWindow() end
    message = nil
    window:Show()
    render()
    return true
end

toolbox.openShamanBuffConfig = toolbox.openBuffConfig

Events.On("BuffMonitorConfig", "BUFF_MONITOR_CHANGED", render)
Events.RegisterEvent("BuffMonitorConfig", "PLAYER_REGEN_ENABLED", function() message = nil; render() end)
Events.RegisterEvent("BuffMonitorConfig", "PLAYER_REGEN_DISABLED", render)
Events.RegisterEvent("BuffMonitorConfig", "SPELLS_CHANGED", render)
