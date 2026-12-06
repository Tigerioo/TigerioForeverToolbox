-- Declarative schema-driven settings page builder for Interface, Leveling, and System views.
local _, toolbox = ...
local Safe = toolbox.Safe
local Events = toolbox.Events
local Widgets = toolbox.Widgets

local SchemaForm = {}
toolbox.SchemaForm = SchemaForm

-- Builds an embedded Shell settings page from a declarative schema definition.
-- Supported item types:
--   {type="header", title=...}
--   {type="toggle", label=..., get=fn, set=fn, disabled=fn?}
--   {type="segmented", label=..., choices={{value,label},...}, get=fn, set=fn, btnWidth=number?, disabled=fn?}
--   {type="stepper", label=..., min=number, max=number, step=number, format=fn, get=fn, set=fn, disabled=fn?}
--   {type="button", label=..., text=..., width=number?, onClick=fn, disabled=fn?}
--   {type="note", text=...}
function SchemaForm.CreatePage(spec)
    local window, message
    local controls = {}

    local function render()
        if not window or not window:IsShown() then return end
        local locked = Safe.inCombat()
        for _, ctrl in ipairs(controls) do
            local item = ctrl.item
            local isDisabled = locked or (type(item.disabled) == "function" and item.disabled() == true)
            if item.type == "toggle" then
                local val = Safe.call(item.get)
                ctrl.check:SetChecked(val == true)
                if val ~= nil and not isDisabled then ctrl.check:Enable() else ctrl.check:Disable() end
            elseif item.type == "segmented" then
                local cur = Safe.call(item.get)
                for _, entry in ipairs(ctrl.buttons) do
                    Widgets.SetButtonActive(entry.button, cur == entry.value)
                    if cur ~= nil and not isDisabled then entry.button:Enable() else entry.button:Disable() end
                end
            elseif item.type == "stepper" then
                local cur = Safe.call(item.get)
                if Safe.finite(cur) then
                    ctrl.valueText:SetText(item.format and item.format(cur) or tostring(cur))
                else
                    ctrl.valueText:SetText("—")
                end
                if Safe.finite(cur) and not isDisabled then
                    ctrl.minus:Enable(); ctrl.plus:Enable()
                else
                    ctrl.minus:Disable(); ctrl.plus:Disable()
                end
            elseif item.type == "button" then
                if type(item.dynamicText) == "function" then
                    ctrl.button.caption:SetText(item.dynamicText() or item.text or "")
                end
                if not isDisabled then ctrl.button:Enable() else ctrl.button:Disable() end
            end
        end
        window.status:SetText(message or (locked and "战斗中无法调整设置" or ""))
    end

    local function applyAction(fn, ...)
        if Safe.inCombat() then message = "战斗中无法调整设置"; render(); return end
        local ok, success, reason = pcall(fn, ...)
        if not ok or success == false then
            message = Safe.text(reason, "设置暂不可用")
        else
            message = (Safe.readable(reason) and type(reason) == "string" and reason ~= "") and Safe.text(reason) or nil
        end
        render()
    end

    local function buildColumn(parent, items, startX, startY, colWidth)
        local y = startY
        for _, item in ipairs(items) do
            if item.type == "header" then
                Widgets.Label(parent, startX, y, item.title, "GameFontNormal", colWidth)
                y = y + 24
            elseif item.type == "note" then
                local note = Widgets.Label(parent, startX, y, item.text, "GameFontDisableSmall", colWidth)
                note:SetTextColor(0.68, 0.63, 0.55)
                y = y + (item.height or 20)
            elseif item.type == "toggle" then
                local check = Widgets.CheckBox(parent, startX, y, item.label, function(self)
                    local val = self:GetChecked()
                    if not Safe.readable(val) then render(); return end
                    applyAction(item.set, val == true or val == 1)
                end)
                controls[#controls + 1] = {item = item, check = check}
                y = y + 32
            elseif item.type == "segmented" then
                if item.label then
                    Widgets.Label(parent, startX, y, item.label, "GameFontHighlightSmall", colWidth)
                    y = y + 18
                end
                local buttons = {}
                local bw = item.btnWidth or 88
                local gap = item.gap or 6
                for idx, choice in ipairs(item.choices) do
                    local val, cap = choice[1], choice[2]
                    local b = Widgets.Button(parent, bw, 24, cap, function()
                        applyAction(item.set, val)
                    end)
                    b:SetPoint("TOPLEFT", startX + (idx - 1) * (bw + gap), -y)
                    buttons[#buttons + 1] = {value = val, button = b}
                end
                controls[#controls + 1] = {item = item, buttons = buttons}
                y = y + 34
            elseif item.type == "stepper" then
                Widgets.Label(parent, startX, y + 4, item.label, "GameFontHighlightSmall", 150)
                local minus = Widgets.Button(parent, 26, 22, "-", function()
                    local cur = Safe.call(item.get)
                    if Safe.finite(cur) then
                        local nextVal = math.max(item.min, math.floor((cur - item.step) * 100 + 0.5) / 100)
                        applyAction(item.set, nextVal)
                    end
                end)
                minus:SetPoint("TOPLEFT", startX + 158, -y)
                local valueText = Widgets.Label(parent, startX + 190, y + 4, "—", "GameFontHighlight", 52)
                valueText:SetJustifyH("CENTER")
                local plus = Widgets.Button(parent, 26, 22, "+", function()
                    local cur = Safe.call(item.get)
                    if Safe.finite(cur) then
                        local nextVal = math.min(item.max, math.floor((cur + item.step) * 100 + 0.5) / 100)
                        applyAction(item.set, nextVal)
                    end
                end)
                plus:SetPoint("TOPLEFT", startX + 246, -y)
                controls[#controls + 1] = {item = item, minus = minus, plus = plus, valueText = valueText}
                y = y + 32
            elseif item.type == "button" then
                local b = Widgets.Button(parent, item.width or 150, 25, item.text, function()
                    applyAction(item.onClick)
                end)
                b:SetPoint("TOPLEFT", startX, -y)
                controls[#controls + 1] = {item = item, button = b}
                y = y + 34
            end
        end
    end

    local function createWindow()
        local f = toolbox.createNativeWindow(spec.frameName, "Tigerio 的无限升级工具箱", 800, 540, spec.pageKey)
        Widgets.Label(f, 28, 40, spec.title, "GameFontNormalLarge")
        if spec.subtitle then
            local sub = Widgets.Label(f, 220, 46, spec.subtitle, "GameFontHighlightSmall", 540)
            sub:SetTextColor(0.72, 0.67, 0.58)
        end
        Widgets.Divider(f, 22, 74, 755)
        Widgets.Section(f, 18, 86, 372, 396)
        Widgets.Section(f, 402, 86, 380, 396)

        buildColumn(f, spec.left or {}, 34, 102, 340)
        buildColumn(f, spec.right or {}, 418, 102, 348)

        f.status = Widgets.Label(f, 24, 496, "", "GameFontHighlightSmall", 740)
        f:Hide()
        return f
    end

    local function toggle()
        if not window then window = createWindow() end
        if window:IsShown() then window:Hide(); return end
        message = nil
        window:Show()
        render()
    end

    Events.RegisterEvent("SchemaForm_" .. spec.pageKey, "PLAYER_REGEN_ENABLED", function() message = nil; render() end)
    Events.RegisterEvent("SchemaForm_" .. spec.pageKey, "PLAYER_REGEN_DISABLED", render)
    Events.On("SchemaForm_" .. spec.pageKey, "SETTINGS_CHANGED", render)
    Events.On("SchemaForm_" .. spec.pageKey, "PROFILE_CHANGED", render)
    Events.On("SchemaForm_" .. spec.pageKey, "LAYOUT_EDIT_CHANGED", render)

    return {toggle = toggle, render = render}
end
