-- Action bar hotkey reflection and press feedback hooks for HUD skill slots.
local _, toolbox = ...
local Safe = toolbox.Safe

local KeyBindings = {}
toolbox.HUDKeyBindings = KeyBindings

local HUD_ACTION_BARS = {
    {nil, "ACTIONBUTTON"},
    {"MultiBarBottomLeft", "MULTIACTIONBAR1BUTTON"},
    {"MultiBarBottomRight", "MULTIACTIONBAR2BUTTON"},
    {"MultiBarRight", "MULTIACTIONBAR3BUTTON"},
    {"MultiBarLeft", "MULTIACTIONBAR4BUTTON"},
    {"MultiBar5", "MULTIACTIONBAR5BUTTON"},
    {"MultiBar6", "MULTIACTIONBAR6BUTTON"},
    {"MultiBar7", "MULTIACTIONBAR7BUTTON"},
}

local hooksInstalled = {}
local heldKeys = {}
local dirty = true

local function nativeButton(row, index)
    if row == 1 then
        if type(GetActionButtonForID) == "function" then return Safe.call(GetActionButtonForID, index) end
        return _G["ActionButton" .. index]
    end
    local def = HUD_ACTION_BARS[row]
    if not def then return nil end
    local bar = _G[def[1]]
    if not Safe.readable(bar) or not bar then return nil end
    local list = Safe.field(bar, "actionButtons")
    if type(list) == "table" then
        local button = Safe.field(list, index)
        if button then return button end
    end
    return nil
end

local function actionSpell(row, index)
    local button = nativeButton(row, index)
    if not button then return nil end
    local calculate = Safe.field(button, "CalculateAction")
    if type(calculate) ~= "function" then return nil end
    local action = Safe.call(calculate, button, "LeftButton")
    if not Safe.finite(action) or action < 1 or action ~= math.floor(action) then return nil end
    local getInfo = type(GetActionInfo) == "function" and GetActionInfo or (C_ActionBar and C_ActionBar.GetActionInfo)
    local kind, spell = Safe.call2(getInfo, action)
    if Safe.readable(kind) and kind == "spell" and Safe.finite(spell) and spell > 0 then return spell end
end

local function bindingKey(command)
    if type(GetBindingKey) ~= "function" or type(GetBindingAction) ~= "function" then return nil end
    local ok, first, second = pcall(GetBindingKey, command)
    if not ok then return nil end
    local function matches(key)
        if Safe.readable(key) and type(key) == "string" and key ~= "" then
            local actual = Safe.call(GetBindingAction, key, true)
            if actual == command then return key end
        end
    end
    return matches(first) or matches(second)
end

local function keyLabel(key)
    if not Safe.readable(key) or type(key) ~= "string" or key == "" then return "" end
    local localized = Safe.call(GetBindingText, key, 1)
    if type(localized) ~= "string" or localized == "" then localized = key end
    local prefix, rest = "", key
    local names = {SHIFT = "s-", CTRL = "c-", ALT = "a-", META = "m-"}
    while true do
        local modifier, tail = rest:match("^([A-Z]+)%-(.+)$")
        local short = modifier and names[modifier]
        if not short then break end
        prefix, rest = prefix .. short, tail
    end
    local special = {MOUSEWHEELUP = "MWU", MOUSEWHEELDOWN = "MWD", SPACE = "空格", TAB = "Tab",
        ENTER = "回车", PAGEUP = "Pg↑", PAGEDOWN = "Pg↓", UP = "↑", DOWN = "↓", LEFT = "←", RIGHT = "→"}
    local base = special[rest]
    if not base then
        local mouse, pad = rest:match("^BUTTON(%d+)$"), rest:match("^NUMPAD(%d)$")
        if mouse then base = "M" .. mouse elseif pad then base = "N" .. pad
        elseif rest:match("^[A-Z0-9]$") or rest:match("^F%d%d?$") or rest == "-" or rest == "=" then base = rest end
    end
    return (base and (prefix .. base) or localized):gsub("|", "||"):gsub("[\r\n]", " ")
end

function KeyBindings.markDirty()
    dirty = true
end

function KeyBindings.isDirty()
    return dirty
end

function KeyBindings.repaint(hud)
    if not hud then return end
    local visible = {}
    for _, held in pairs(heldKeys) do
        for _, slot in ipairs(held.slots) do visible[slot] = true end
    end
    for _, slot in ipairs(hud.slots) do
        if visible[slot] then slot.keyPressed:Show() else slot.keyPressed:Hide() end
    end
end

function KeyBindings.clear(hud)
    heldKeys = {}
    KeyBindings.repaint(hud)
end

function KeyBindings.refresh(hud, slots, slotCount, validSlot)
    if not hud or not slots then return end
    local wanted, found = {}, {}
    for i = 1, slotCount do
        local id = slots[i]
        if validSlot(id) and id then wanted[id] = true end
    end
    for row, def in ipairs(HUD_ACTION_BARS) do
        for index = 1, 12 do
            local spell = actionSpell(row, index)
            if spell and wanted[spell] and not found[spell] then
                found[spell] = bindingKey(def[2] .. index)
            end
        end
    end
    for i, slot in ipairs(hud.slots) do
        local id = slots[i]
        slot.hotkey:SetText(keyLabel(validSlot(id) and id and found[id] or nil))
    end
    dirty = false
end

function KeyBindings.tick(hud, elapsed)
    if not next(heldKeys) then return end
    local changed = false
    for token, held in pairs(heldKeys) do
        held.age = held.age + elapsed
        if held.age >= 2 then heldKeys[token] = nil; changed = true end
    end
    if changed then KeyBindings.repaint(hud) end
end

function KeyBindings.installHooks(getState)
    if type(hooksecurefunc) ~= "function" then return end
    local function mark(row, index, down)
        if not Safe.finite(index) or index < 1 or index > 12 or index ~= math.floor(index) then return end
        local hud, slots, validSlot = getState()
        local token = row .. ":" .. index
        if not down then heldKeys[token] = nil; KeyBindings.repaint(hud); return end
        if not hud or not slots or not hud:IsShown() then return end
        local spell = actionSpell(row, index)
        if not spell then return end
        local matches = {}
        for i, slot in ipairs(hud.slots) do
            local id = slots[i]
            if validSlot(id) and id == spell then matches[#matches + 1] = slot end
        end
        if #matches > 0 then heldKeys[token] = {slots = matches, age = 0}; KeyBindings.repaint(hud) end
    end
    local function hook(name, fn)
        if hooksInstalled[name] or type(_G[name]) ~= "function" then return end
        if pcall(hooksecurefunc, name, fn) then hooksInstalled[name] = true end
    end
    hook("ActionButtonDown", function(index) mark(1, index, true) end)
    hook("ActionButtonUp", function(index) mark(1, index, false) end)
    local function multi(barName, index, down)
        if not Safe.readable(barName) or type(barName) ~= "string" then return end
        for row = 2, #HUD_ACTION_BARS do
            if HUD_ACTION_BARS[row][1] == barName then mark(row, index, down); return end
        end
    end
    hook("MultiActionButtonDown", function(barName, index) multi(barName, index, true) end)
    hook("MultiActionButtonUp", function(barName, index) multi(barName, index, false) end)
end
