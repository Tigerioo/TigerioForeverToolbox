-- Target-bound combo points plugin for Rogue / Druid on the standalone HUD.
local _, toolbox = ...
local Safe = toolbox.Safe
local ClassPlugins = toolbox.ClassPlugins

local MEDIA = "Interface\\AddOns\\TigerioForeverToolbox\\Media\\HUD\\"
local MAX_SLOTS, DEFAULT_SLOTS = 8, 5

local function slotCount()
    local maximum = Safe.call(GetMaxComboPoints, "player")
    if not Safe.finite(maximum) or maximum < 1 or maximum > MAX_SLOTS or maximum ~= math.floor(maximum) then
        local token = Enum and Enum.PowerType and Enum.PowerType.ComboPoints
        maximum = token and Safe.call(UnitPowerMax, "player", token) or nil
    end
    if Safe.finite(maximum) and maximum >= 1 and maximum <= MAX_SLOTS and maximum == math.floor(maximum) then
        return maximum
    end
    return DEFAULT_SLOTS
end

local function createSlot(parent, index, count)
    local size, gap = 16, 4
    local total = count * size + (count - 1) * gap
    local slot = CreateFrame("Frame", nil, parent)
    slot:SetSize(size, size)
    slot:SetPoint("LEFT", parent, "CENTER", -total / 2 + (index - 1) * (size + gap), 0)
    local back = slot:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints()
    back:SetTexture(MEDIA .. "OrbFill.tga")
    back:SetVertexColor(0.14, 0.11, 0.08, 0.92)
    local fill = slot:CreateTexture(nil, "ARTWORK")
    fill:SetPoint("TOPLEFT", 2, -2)
    fill:SetPoint("BOTTOMRIGHT", -2, 2)
    fill:SetTexture(MEDIA .. "OrbFill.tga")
    fill:SetVertexColor(0.95, 0.72, 0.18, 1)
    fill:Hide()
    local rim = slot:CreateTexture(nil, "OVERLAY")
    rim:SetAllPoints()
    rim:SetTexture(MEDIA .. "OrbRing.tga")
    rim:SetVertexColor(0.84, 0.68, 0.42, 0.95)
    slot.fill = fill
    return slot
end

local function attachHUDCombo(hud)
    if not hud or not hud.target then return false end
    local class = Safe.playerClass()
    if class ~= "ROGUE" and class ~= "DRUID" then return false end
    local holder = CreateFrame("Frame", nil, hud)
    holder:SetSize(160, 18)
    holder:SetPoint("TOP", hud.target, "TOP", 0, 2)
    holder:EnableMouse(false)
    local slots, count = {}, 0
    local function ensureSlots(targetCount)
        if count == targetCount then return end
        for _, slot in ipairs(slots) do slot:Hide() end
        slots, count = {}, targetCount
        for i = 1, count do slots[i] = createSlot(holder, i, count) end
    end
    local function activeClass()
        local c = Safe.playerClass()
        if c == "ROGUE" then return true end
        if c ~= "DRUID" then return false end
        local power = Safe.call(UnitPowerType, "player")
        return Safe.finite(power) and power == 3
    end
    local function points()
        local value = Safe.call(GetComboPoints, "player", "target")
        if Safe.finite(value) and value >= 0 and value <= MAX_SLOTS then return math.floor(value) end
        local token = Enum and Enum.PowerType and Enum.PowerType.ComboPoints
        local power = token and Safe.call(UnitPower, "player", token) or nil
        if Safe.finite(power) and power >= 0 and power <= MAX_SLOTS then return math.floor(power) end
    end
    local function update()
        if not hud:IsShown() or not activeClass() or Safe.call(UnitExists, "target") ~= true then
            holder:Hide(); return
        end
        local current = points()
        if not current then holder:Hide(); return end
        ensureSlots(math.max(slotCount(), current))
        holder:Show()
        for i, slot in ipairs(slots) do
            if i <= current then slot.fill:Show() else slot.fill:Hide() end
        end
    end
    local events = CreateFrame("Frame")
    for _, event in ipairs({"PLAYER_ENTERING_WORLD", "PLAYER_TARGET_CHANGED", "UNIT_POWER_UPDATE",
        "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER", "UPDATE_SHAPESHIFT_FORM"}) do
        pcall(events.RegisterEvent, events, event)
    end
    events:SetScript("OnEvent", function(_, event, unit)
        if event:match("^UNIT_") and (not Safe.readable(unit) or unit ~= "player") then return end
        update()
    end)
    hud:HookScript("OnShow", update)
    hud.tftCombo = holder
    update()
    return true
end

toolbox.attachHUDCombo = attachHUDCombo

ClassPlugins.Register({
    id = "comboPoints",
    class = {"ROGUE", "DRUID"},
    title = "目标连击点显示",
    attach = attachHUDCombo,
})
