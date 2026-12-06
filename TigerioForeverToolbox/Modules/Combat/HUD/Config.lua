-- Combat HUD settings view (embedded inside the unified Shell).
-- Dynamically adapts class-specific options (Shaman totems only for Shaman; universal Buff Monitor for all classes).
local _, toolbox = ...
local Safe = toolbox.Safe
local ClassInfo = toolbox.ClassInfo
local ClassPlugins = toolbox.ClassPlugins
local Events = toolbox.Events

local window, selected, message, dragSource

local function label(parent, font, x, y, value)
    local result = parent:CreateFontString(nil, "OVERLAY", font)
    result:SetPoint("TOPLEFT", x, -y)
    result:SetJustifyH("LEFT")
    result:SetText(value or "")
    return result
end

local function quietButton(parent, width, height)
    local button = CreateFrame("Button", nil, parent)
    button:SetSize(width, height)
    local bg = button:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.14, 0.105, 0.075, 0.95)
    local hover = button:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(0.9, 0.67, 0.25, 0.18)
    return button
end

local function config()
    if type(toolbox.getHUDConfig) ~= "function" then return nil, "HUD 不可用" end
    local ok, value, reason = pcall(toolbox.getHUDConfig)
    if not ok or not Safe.tableOK(value) then return nil, Safe.text(reason, "HUD 不可用") end
    return value
end

local function perform(fn, ...)
    if Safe.inCombat() then message = "战斗中无法配置"; return false end
    if type(fn) ~= "function" then message = "HUD 不可用"; return false end
    local ok, success, reason = pcall(fn, ...)
    if not ok or success ~= true then message = Safe.text(reason, "操作失败"); return false end
    message = (Safe.readable(reason) and type(reason) == "string" and reason ~= "") and Safe.text(reason) or nil
    return true
end

local function textureFor(id)
    if type(id) ~= "number" or not C_Spell then return nil end
    local texture = Safe.call(C_Spell.GetSpellTexture, id)
    if type(texture) == "number" or type(texture) == "string" then return texture end
end

local render
local function cursorSpell()
    if type(GetCursorInfo) ~= "function" then return nil, nil, false end
    local ok, kind, _, _, id = pcall(GetCursorInfo)
    if not ok or not Safe.readable(kind) or not Safe.readable(id) then return nil, nil, false end
    return kind, id, true
end

local function pickupSpell(id)
    local kind, _, known = cursorSpell()
    if not known or kind ~= nil then return false end
    local pickup = (C_Spell and C_Spell.PickupSpell) or PickupSpell
    if type(pickup) ~= "function" or not pcall(pickup, id) then return false end
    local actualKind, actualID, checked = cursorSpell()
    return checked and actualKind == "spell" and actualID == id
end

local function choose(id)
    if not selected then return end
    local book, found = ClassInfo.scanSpellBook(true), false
    if book then for _, entry in ipairs(book) do if entry.id == id then found = true; break end end end
    if not found then message = "技能不可用"; render(); return end
    perform(toolbox.setHUDSlot, selected, id)
    render()
end

local function addSlot(f, index, x, y, size, displayNumber)
    local button = CreateFrame("Button", nil, f)
    size = size or 43
    button:SetSize(size, size)
    button:SetPoint("TOPLEFT", x, -y)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:RegisterForDrag("LeftButton")
    local bg = button:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.11, 0.085, 0.06, 1)
    local icon = button:CreateTexture(nil, "ARTWORK")
    icon:SetPoint("TOPLEFT", 3, -3)
    icon:SetPoint("BOTTOMRIGHT", -3, 3)
    if type(icon.SetTexCoord) == "function" then icon:SetTexCoord(0.08, 0.92, 0.08, 0.92) end
    button.icon = icon
    local border = button:CreateTexture(nil, "OVERLAY")
    border:SetAllPoints()
    border:SetTexture("Interface\\AddOns\\TigerioForeverToolbox\\Media\\HUD\\SlotFrame.tga")
    button.border = border
    local highlight = button:CreateTexture(nil, "HIGHLIGHT")
    highlight:SetAllPoints()
    highlight:SetColorTexture(0.84, 0.62, 0.20, 0.25)
    button.displayNumber = displayNumber or index
    button.empty = label(button, "GameFontNormalLarge", (size - 9) / 2, (size - 16) / 2, "+")
    button.unavailable = label(button, "GameFontHighlight", (size - 9) / 2, (size - 16) / 2, "?")
    button:SetScript("OnClick", function(_, mouse)
        if Safe.inCombat() then message = "战斗中无法配置"; render(); return end
        if mouse == "RightButton" then
            local kind, _, known = cursorSpell()
            if not known or kind ~= nil then return end
            if perform(toolbox.setHUDSlot, index, nil) then selected = index end
        else
            selected, message = index, nil
            if window.listScroll then window.listScroll:SetVerticalScroll(0) end
        end
        render()
    end)
    button:SetScript("OnDragStart", function()
        if Safe.inCombat() then message = "战斗中无法配置"; render(); return end
        local data = config()
        local slots = data and Safe.field(data, "slots")
        local id = Safe.tableOK(slots) and Safe.field(slots, index)
        if type(id) ~= "number" then return end
        if pickupSpell(id) then
            if perform(toolbox.setHUDSlot, index, nil) then
                dragSource = {index = index, id = id}
                selected = index
            end
        else
            message = "无法拾取技能"
        end
        render()
    end)
    button:SetScript("OnReceiveDrag", function()
        if Safe.inCombat() then message = "战斗中无法配置"; render(); return end
        if type(GetCursorInfo) ~= "function" then return end
        local kind, spellID, known = cursorSpell()
        if not known or kind ~= "spell" or type(spellID) ~= "number" then return end
        local book, found = ClassInfo.scanSpellBook(true), false
        if book then for _, entry in ipairs(book) do if entry.id == spellID then found = true; break end end end
        if not found then message = "技能不可用"; render(); return end
        local data = config()
        local slots = data and Safe.field(data, "slots")
        if not Safe.tableOK(slots) then message = "技能设置不可用"; render(); return end
        local old = Safe.field(slots, index)
        local source = dragSource and dragSource.id == spellID and dragSource or nil
        if source and source.index ~= index and Safe.field(slots, source.index) ~= nil then source = nil end
        if not perform(toolbox.setHUDSlot, index, spellID) then render(); return end
        if source and source.index ~= index and old ~= nil then
            if not perform(toolbox.setHUDSlot, source.index, old) then
                perform(toolbox.setHUDSlot, index, old)
                message = "技能交换失败"
                render(); return
            end
        end
        if type(ClearCursor) == "function" then
            local currentKind, currentID, checked = cursorSpell()
            if checked and currentKind == "spell" and currentID == spellID then
                ClearCursor()
                if not source and type(old) == "number" and old ~= spellID then
                    if not pickupSpell(old) then
                        perform(toolbox.setHUDSlot, index, old)
                        pickupSpell(spellID)
                        message = "技能交换失败"
                    end
                end
            end
            dragSource = nil
            selected = index
        end
        render()
    end)
    return button
end

local function updateSpells()
    if not window then return end
    local book = ClassInfo.scanSpellBook(true)
    local search = window.search:GetText() or ""
    if not Safe.readable(search) or type(search) ~= "string" then search = "" end
    search = search:lower():match("^%s*(.-)%s*$")
    local count = 0
    for _, entry in ipairs(book or {}) do
        local name = entry.name .. (entry.rank ~= "" and ("  " .. entry.rank) or "")
        if name:lower():find(search, 1, true) then
            count = count + 1
            local row = window.spellRows[count]
            if not row then
                row = quietButton(window.listContent, 296, 27)
                row:SetPoint("TOPLEFT", 0, -(count - 1) * 30)
                row.icon = row:CreateTexture(nil, "ARTWORK")
                row.icon:SetPoint("LEFT", 4, 0)
                row.icon:SetSize(21, 21)
                row.spellLabel = label(row, "GameFontHighlightSmall", 31, 6, "")
                row.spellLabel:SetWidth(255)
                row:SetScript("OnClick", function(self) choose(self.spellID) end)
                row:RegisterForDrag("LeftButton")
                row:SetScript("OnDragStart", function(self)
                    if Safe.inCombat() then message = "战斗中无法配置"; render(); return end
                    if not pickupSpell(self.spellID) then message = "无法拾取技能"; render() end
                end)
                window.spellRows[count] = row
            end
            row.spellID = entry.id
            row.spellLabel:SetText(name)
            if type(entry.icon) == "number" or type(entry.icon) == "string" then
                row.icon:SetTexture(entry.icon); row.icon:Show()
            else row.icon:Hide() end
            row:Show()
        end
    end
    for i = count + 1, #window.spellRows do window.spellRows[i]:Hide() end
    window.listContent:SetHeight(math.max(1, count * 30))
    if not book then window.listMessage:SetText("技能列表不可用")
    elseif count == 0 then window.listMessage:SetText("未找到技能")
    else window.listMessage:SetText("") end
    local selectedSlot = selected and window.slots[selected]
    window.listTitle:SetText(selectedSlot and ("技能 · 已选位置 " .. selectedSlot.displayNumber) or "技能")
end

render = function()
    if not window or not window:IsShown() then return end
    local data, reason = config()
    local slots = data and Safe.field(data, "slots")
    if not Safe.tableOK(slots) then slots = {} end
    for index, button in ipairs(window.slots) do
        local id = Safe.field(slots, index)
        local texture = textureFor(id)
        if texture then button.icon:SetTexture(texture); button.icon:Show() else button.icon:Hide() end
        if type(id) ~= "number" then button.empty:Show() else button.empty:Hide() end
        if type(id) == "number" and not texture then button.unavailable:Show() else button.unavailable:Hide() end
        if selected == index then button.border:SetVertexColor(1, 0.82, 0.25, 1)
        else button.border:SetVertexColor(0.63, 0.55, 0.42, 1) end
    end
    local enabled = data and Safe.field(data, "enabled") == true
    local unlocked = data and Safe.field(data, "unlocked") == true
    local notice = data and Safe.field(data, "nativeFrameNotice")
    window.enable.caption:SetText(enabled and "关闭 HUD" or "启用 HUD")
    window.lock.caption:SetText(unlocked and "锁定位置" or "移动位置")

    if window.totemStyleButtons then
        local totemStyle = Safe.call(toolbox.getTotemPlaceholderStyle) or "text"
        for style, button in pairs(window.totemStyleButtons) do
            if style == totemStyle then
                button.caption:SetTextColor(1, 0.82, 0)
                button.background:SetColorTexture(0.35, 0.25, 0.11, 1)
            else
                button.caption:SetTextColor(0.8, 0.8, 0.8)
                button.background:SetColorTexture(0.14, 0.105, 0.075, 0.95)
            end
            if Safe.inCombat() or type(toolbox.setTotemPlaceholderStyle) ~= "function" then
                button:Disable()
            else
                button:Enable()
            end
        end
    end

    local plugins = ClassPlugins.ListForCurrentClass()
    local names = {}
    for _, spec in ipairs(plugins) do names[#names + 1] = spec.title or spec.id end
    window.pluginSummary:SetText(#names > 0
        and ("已挂载职业组件：" .. table.concat(names, "、"))
        or "当前职业使用通用 HUD 布局，可点击上方按钮配置增益监控。")

    window.status:SetText(message or (not data and reason or (Safe.inCombat() and "战斗中无法配置" or (notice and Safe.text(notice) or ""))))
    updateSpells()
end

local function createWindow()
    local f = toolbox.createNativeWindow("TigerioForeverToolboxHUDSettings", "Tigerio 的无限升级工具箱", 800, 540, "hud")
    label(f, "GameFontNormalLarge", 28, 42, "战斗 HUD 设置")
    toolbox.nativeDivider(f, 22, 76, 755)
    toolbox.nativeSection(f, 18, 87, 374, 417)
    toolbox.nativeSection(f, 402, 87, 380, 417)
    label(f, "GameFontNormal", 30, 102, "技能布局")
    f.status = label(f, "GameFontHighlightSmall", 30, 476, "")
    f.status:SetWidth(350)

    f.enable = quietButton(f, 92, 24)
    f.enable:SetPoint("TOPLEFT", 30, -123)
    f.enable.caption = f.enable:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.enable.caption:SetPoint("CENTER")
    f.enable:SetScript("OnClick", function()
        local data = config()
        if data then perform(toolbox.setHUDEnabled, Safe.field(data, "enabled") ~= true); render() end
    end)

    f.lock = quietButton(f, 92, 24)
    f.lock:SetPoint("TOPLEFT", 130, -123)
    f.lock.caption = f.lock:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.lock.caption:SetPoint("CENTER")
    f.lock:SetScript("OnClick", function()
        local data = config()
        if data then perform(toolbox.setHUDUnlocked, Safe.field(data, "unlocked") ~= true); render() end
    end)

    -- Universal Buff Monitor shortcut button: visible to ALL classes.
    local buffButton = quietButton(f, 118, 24)
    buffButton:SetPoint("TOPLEFT", 230, -123)
    buffButton.caption = buffButton:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    buffButton.caption:SetPoint("CENTER")
    buffButton.caption:SetText("配置增益监控 →")
    buffButton:SetScript("OnClick", function()
        if toolbox.Shell and type(toolbox.Shell.Open) == "function" then
            toolbox.Shell.Open("buffs")
        elseif type(toolbox.openBuffConfig) == "function" then
            toolbox.openBuffConfig()
        end
    end)

    label(f, "GameFontNormal", 30, 157, "左侧")
    label(f, "GameFontNormal", 216, 157, "右侧")
    label(f, "GameFontNormal", 30, 259, "下方")
    f.slots = {}
    for i = 1, 5 do
        local index = i == 5 and 15 or i
        f.slots[index] = addSlot(f, index, 30 + (i - 1) * 34, 178, 32, i)
    end
    for i = 1, 5 do
        local index = i == 5 and 16 or i + 4
        f.slots[index] = addSlot(f, index, 216 + (i - 1) * 34, 178, 32, i + 5)
    end
    for _, x in ipairs({30, 216}) do
        local bar = f:CreateTexture(nil, "BACKGROUND")
        bar:SetPoint("TOPLEFT", f, "TOPLEFT", x, -217)
        bar:SetSize(166, 13)
        bar:SetTexture("Interface\\AddOns\\TigerioForeverToolbox\\Media\\HUD\\BarPanel.tga")
    end
    local orb = f:CreateTexture(nil, "ARTWORK")
    orb:SetSize(18, 18); orb:SetPoint("TOPLEFT", f, "TOPLEFT", 195, -215)
    orb:SetTexture("Interface\\AddOns\\TigerioForeverToolbox\\Media\\HUD\\OrbFill.tga")
    for i = 1, 6 do f.slots[i + 8] = addSlot(f, i + 8, 30 + (i - 1) * 43, 278, 39, i + 10) end

    toolbox.nativeDivider(f, 30, 336, 344)
    label(f, "GameFontNormal", 30, 348, "本职业专属扩展")

    local playerClass = Safe.playerClass()
    if playerClass == "SHAMAN" then
        label(f, "GameFontHighlightSmall", 30, 376, "图腾占位样式")
        f.totemStyleButtons = {}
        local function totemStyleButton(style, title, x)
            local btn = quietButton(f, 64, 24)
            btn:SetPoint("TOPLEFT", x, -370)
            local bg = btn:CreateTexture(nil, "BACKGROUND")
            bg:SetAllPoints(); bg:SetColorTexture(0.14, 0.105, 0.075, 0.95)
            btn.background = bg
            btn.caption = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            btn.caption:SetPoint("CENTER"); btn.caption:SetText(title)
            btn:SetScript("OnClick", function()
                perform(toolbox.setTotemPlaceholderStyle, style)
                render()
            end)
            f.totemStyleButtons[style] = btn
        end
        totemStyleButton("text", "文字", 136)
        totemStyleButton("icon", "图标", 208)
    end

    f.pluginSummary = label(f, "GameFontHighlightSmall", 30, playerClass == "SHAMAN" and 406 or 376, "")
    f.pluginSummary:SetWidth(344)

    local goBars = quietButton(f, 168, 24)
    goBars:SetPoint("TOPLEFT", 30, -442)
    goBars.caption = goBars:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    goBars.caption:SetPoint("CENTER")
    goBars.caption:SetText("动作条已整合至：全局界面 →")
    goBars:SetScript("OnClick", function()
        if toolbox.Shell and type(toolbox.Shell.Open) == "function" then toolbox.Shell.Open("globalui")
        elseif type(toolbox.toggleGlobalUI) == "function" then toolbox.toggleGlobalUI() end
    end)

    f.listTitle = label(f, "GameFontNormal", 414, 100, "技能")
    label(f, "GameFontHighlightSmall", 534, 103, "点击选择  ·  拖入 / 拖出  ·  右键清空")
    local search = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
    search:SetSize(315, 24)
    search:SetPoint("TOPLEFT", 416, -128)
    search:SetAutoFocus(false)
    search:SetMaxLetters(80)
    search:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    f.search = search
    local scroll = CreateFrame("ScrollFrame", "TigerioForeverToolboxHUDSpellScroll", f, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 416, -162)
    scroll:SetSize(320, 326)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(300, 1)
    scroll:SetScrollChild(content)
    f.listScroll, f.listContent, f.spellRows = scroll, content, {}
    f.listMessage = label(f, "GameFontHighlightSmall", 422, 172, "")
    f.listMessage:SetWidth(280)
    search:SetScript("OnTextChanged", function() scroll:SetVerticalScroll(0); updateSpells() end)
    f:Hide()
    return f
end

function toolbox.toggleHUDSettings()
    if not window then window = createWindow() end
    if window:IsShown() then window:Hide(); return end
    selected = selected or 1
    window:Show()
    render()
end

toolbox.hudChanged = render

Events.RegisterEvent("HUDConfig", "SPELLS_CHANGED", render)
Events.RegisterEvent("HUDConfig", "PLAYER_REGEN_ENABLED", function() message = nil; render() end)
Events.RegisterEvent("HUDConfig", "PLAYER_REGEN_DISABLED", render)

SLASH_TIGERIOHUD1 = "/tfthud"
SlashCmdList.TIGERIOHUD = toolbox.toggleHUDSettings
