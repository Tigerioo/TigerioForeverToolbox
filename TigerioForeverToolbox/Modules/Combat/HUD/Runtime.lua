-- Independent, per-character combat HUD core.
-- Native frame bridging, action key reflection, and class-specific attachments
-- are delegated to HUDNativeBridge, HUDKeyBindings, and ClassPlugins.
local _, toolbox = ...
local Safe = toolbox.Safe
local ClassInfo = toolbox.ClassInfo
local LayoutEdit = toolbox.LayoutEdit
local NativeBridge = toolbox.HUDNativeBridge
local KeyBindings = toolbox.HUDKeyBindings
local ClassPlugins = toolbox.ClassPlugins

local driver = CreateFrame("Frame")
local hud, character, dataError, unlocked, pendingInit, dragging, pendingDragStop
local SLOT_COUNT = 16
local TOP_SKILL_GAP = 3
local TOP_SKILL_SIZE = (286 - 4 * TOP_SKILL_GAP) / 5
local TOP_SKILL_STEP = TOP_SKILL_SIZE + TOP_SKILL_GAP
local MEDIA = "Interface\\AddOns\\TigerioForeverToolbox\\Media\\HUD\\"

local function notify()
    if type(toolbox.hudChanged) == "function" then pcall(toolbox.hudChanged) end
end

local function validSlot(value)
    if not Safe.readable(value) then return false end
    return value == nil or Safe.validID(value)
end

local function initData()
    character, dataError = nil, nil
    local db, guid = TigerioForeverToolboxDB, Safe.playerGUID()
    if type(db) ~= "table" or not guid then dataError = "角色数据暂不可用"; return end
    if db.hud == nil then db.hud = {version = 1, characters = {}} end
    if type(db.hud) ~= "table" or db.hud.version ~= 1 or type(db.hud.characters) ~= "table" then
        dataError = "HUD 数据版本不兼容"; return
    end
    local entry = db.hud.characters[guid]
    if entry == nil then
        entry = {enabled = false, slots = {}}
        db.hud.characters[guid] = entry
    end
    if type(entry) ~= "table" or type(entry.enabled) ~= "boolean" or type(entry.slots) ~= "table" then
        dataError = "HUD 数据不可用"; return
    end
    for i = 1, SLOT_COUNT do
        if not validSlot(entry.slots[i]) then dataError = "HUD 技能数据不可用"; return end
    end
    if (entry.x ~= nil and not Safe.finite(entry.x)) or (entry.y ~= nil and not Safe.finite(entry.y)) then
        dataError = "HUD 位置数据不可用"; return
    end
    character = entry
end

local function currentData()
    if not character then return nil, dataError or "角色数据暂不可用" end
    local db, guid = TigerioForeverToolboxDB, Safe.playerGUID()
    if type(db) ~= "table" or type(db.hud) ~= "table" or type(db.hud.characters) ~= "table"
        or not guid or db.hud.characters[guid] ~= character then return nil, "角色数据暂不可用" end
    return character
end

local function getBridgeState()
    return hud, character and character.enabled == true
end

local function getKeyState()
    return hud, character and character.slots, validSlot
end

local function updateNativeFrames(replace, keepCast)
    return NativeBridge.update(hud, getBridgeState, replace, keepCast)
end

function toolbox.getHUDConfig()
    local config, err = currentData()
    if not config then return nil, err end
    local copy = {
        enabled = config.enabled,
        unlocked = not not unlocked,
        nativeFrameNotice = NativeBridge.getNotice(),
        slots = {},
    }
    for i = 1, SLOT_COUNT do copy.slots[i] = config.slots[i] end
    return copy
end

local function font(parent, template)
    local value = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlightSmall")
    value:SetJustifyH("CENTER")
    return value
end

local function background(parent, r, g, b, a)
    local texture = parent:CreateTexture(nil, "BACKGROUND")
    texture:SetAllPoints()
    texture:SetColorTexture(r, g, b, a)
    return texture
end

local function healthBar(parent, unit, x)
    local panel = CreateFrame("Frame", nil, parent)
    panel:SetSize(286, 48)
    panel:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -64)
    panel:EnableMouse(false)
    local back = panel:CreateTexture(nil, "BACKGROUND")
    back:SetAllPoints()
    back:SetTexture(MEDIA .. "BarPanel.tga")
    local bar = CreateFrame("StatusBar", nil, panel)
    bar:SetSize(276, 40)
    bar:SetPoint(unit == "player" and "RIGHT" or "LEFT", panel, unit == "player" and "RIGHT" or "LEFT", unit == "player" and -5 or 5, 0)
    bar:EnableMouse(false)
    bar:SetStatusBarTexture(MEDIA .. "BarFill.tga")
    bar:SetStatusBarColor(1, 1, 1, 1)
    bar:SetMinMaxValues(0, 1)
    bar:SetValue(0)

    local textLayer = bar
    if type(CreateUnitHealPredictionCalculator) == "function"
        and type(UnitGetDetailedHealPrediction) == "function"
        and Enum and Enum.UnitIncomingHealClampMode
        and type(Enum.UnitIncomingHealClampMode.MissingHealth) == "number" then
        local prediction, layer
        local ok = pcall(function()
            local calculator = CreateUnitHealPredictionCalculator()
            calculator:SetIncomingHealClampMode(Enum.UnitIncomingHealClampMode.MissingHealth)
            calculator:SetIncomingHealOverflowPercent(1)
            local filled = bar:GetStatusBarTexture()
            if not filled then error("health texture unavailable") end
            prediction = CreateFrame("StatusBar", nil, bar)
            prediction:EnableMouse(false)
            prediction:SetPoint("TOPLEFT", filled, "TOPRIGHT")
            prediction:SetPoint("BOTTOMLEFT", filled, "BOTTOMRIGHT")
            prediction:SetWidth(276)
            prediction:SetStatusBarTexture(MEDIA .. "BarFill.tga")
            prediction:SetStatusBarColor(0.35, 1, 0.55, 0.65)
            prediction:SetMinMaxValues(0, 1)
            prediction:SetValue(0)
            layer = CreateFrame("Frame", nil, bar)
            layer:EnableMouse(false)
            layer:SetAllPoints(bar)
            layer:SetFrameLevel(prediction:GetFrameLevel() + 1)
            bar.healPrediction, bar.healCalculator = prediction, calculator
        end)
        if ok then textLayer = layer
        elseif prediction then pcall(prediction.Hide, prediction) end
    end

    local caption = font(textLayer, "GameFontHighlightSmall")
    caption:SetPoint(unit == "player" and "LEFT" or "RIGHT", bar, unit == "player" and "LEFT" or "RIGHT", unit == "player" and 8 or -8, 0)
    caption:SetWidth(96)
    caption:SetJustifyH(unit == "player" and "LEFT" or "RIGHT")
    if type(caption.SetWordWrap) == "function" then caption:SetWordWrap(false) end
    if type(caption.SetMaxLines) == "function" then caption:SetMaxLines(1) end
    caption:SetText(unit == "target" and "" or "—")
    caption:SetShadowColor(0, 0, 0, 1)
    caption:SetShadowOffset(1, -1)
    bar.nameLabel = caption

    bar.text = font(textLayer)
    bar.text:SetPoint(unit == "player" and "RIGHT" or "LEFT", bar,
        unit == "player" and "RIGHT" or "LEFT", unit == "player" and -10 or 10, 0)
    bar.text:SetText(unit == "target" and "" or "—")

    local level = font(textLayer, "GameFontNormalSmall")
    level:SetPoint(unit == "player" and "TOPLEFT" or "TOPRIGHT", bar,
        unit == "player" and "TOPLEFT" or "TOPRIGHT", unit == "player" and 5 or -5, -1)
    level:SetText("")
    level:SetShadowColor(0, 0, 0, 1)
    level:SetShadowOffset(1, -1)
    bar.levelLabel = level

    if bar.healPrediction then
        local amount = font(textLayer, "GameFontHighlightSmall")
        amount:SetPoint("CENTER", bar, "CENTER", 0, 0)
        amount:SetWidth(80)
        amount:SetTextColor(0.72, 1, 0.75, 1)
        amount:SetShadowColor(0, 0, 0, 1)
        amount:SetShadowOffset(1, -1)
        amount:SetText("")
        bar.healAmount = amount
    end

    local button = CreateFrame("Button", nil, panel, "SecureUnitButtonTemplate")
    button:SetAllPoints(panel)
    button:EnableMouse(true)
    button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    button:SetAttribute("*type1", "target")
    button:SetAttribute("*type2", "togglemenu")
    button:SetAttribute("unit", unit)
    if unit == "target" then RegisterUnitWatch(button) end
    bar.clickButton = button
    return bar
end

local function resource(parent, x)
    local holder = CreateFrame("Frame", nil, parent)
    holder:SetSize(110, 110)
    holder:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -33)
    holder:EnableMouse(false)
    local empty = holder:CreateTexture(nil, "BACKGROUND")
    empty:SetAllPoints()
    empty:SetTexture(MEDIA .. "OrbFill.tga")
    empty:SetVertexColor(0.18, 0.18, 0.18, 0.85)
    local fill = CreateFrame("StatusBar", nil, holder)
    fill:SetAllPoints(holder)
    fill:EnableMouse(false)
    fill:SetOrientation("VERTICAL")
    if type(fill.SetRotatesTexture) == "function" then fill:SetRotatesTexture(false) end
    fill:SetStatusBarTexture(MEDIA .. "OrbFill.tga")
    fill:SetStatusBarColor(1, 1, 1, 1)
    fill:SetMinMaxValues(0, 1)
    fill:SetValue(0)
    holder.fill = fill
    local texture = fill:GetStatusBarTexture()
    if texture and type(holder.CreateMaskTexture) == "function" and type(texture.AddMaskTexture) == "function" then
        local mask = holder:CreateMaskTexture()
        mask:SetAllPoints(holder)
        mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        texture:AddMaskTexture(mask)
        holder.mask = mask
    end
    local overlay = CreateFrame("Frame", nil, holder)
    overlay:SetAllPoints(holder)
    overlay:EnableMouse(false)
    if type(overlay.SetFrameLevel) == "function" and type(fill.GetFrameLevel) == "function" then
        overlay:SetFrameLevel(fill:GetFrameLevel() + 1)
    end
    local rim = overlay:CreateTexture(nil, "OVERLAY")
    rim:SetAllPoints()
    rim:SetTexture(MEDIA .. "OrbRing.tga")
    holder.value = font(overlay, "GameFontHighlight")
    if type(holder.value.GetFont) == "function" and type(holder.value.SetFont) == "function" then
        local path, size, flags = holder.value:GetFont()
        if Safe.readable(path) and type(path) == "string" and Safe.finite(size) then
            pcall(holder.value.SetFont, holder.value, path, (size + 4) * 1.5, flags)
        end
    end
    holder.value:SetPoint("CENTER")
    holder.value:SetText("—")
    return holder
end

local function percent(current, maximum)
    if not Safe.finite(current) or not Safe.finite(maximum) or maximum <= 0 then return "—" end
    return string.format("%d%%", math.max(0, math.min(100, math.floor(current / maximum * 100 + 0.5))))
end

local function healthPercentText(label, unit, current, maximum)
    local visible = percent(current, maximum)
    local curve = CurveConstants and CurveConstants.ScaleTo100
    if visible == "—" and curve and type(UnitHealthPercent) == "function" and type(label.SetFormattedText) == "function" then
        local ok = pcall(function() label:SetFormattedText("%.0f%%", UnitHealthPercent(unit, true, curve)) end)
        if ok then return end
    end
    label:SetText(visible)
end

local function powerPercentText(label, powerType, current, maximum)
    local visible = percent(current, maximum)
    if visible ~= "—" then visible = visible:sub(1, -2) end
    local curve = CurveConstants and CurveConstants.ScaleTo100
    if visible == "—" and curve and type(UnitPowerPercent) == "function" and type(label.SetFormattedText) == "function" then
        local ok = pcall(function() label:SetFormattedText("%.0f", UnitPowerPercent("player", powerType, false, curve)) end)
        if ok then return end
    end
    label:SetText(visible)
end

local function validColor(r, g, b)
    return Safe.finite(r) and Safe.finite(g) and Safe.finite(b)
        and r >= 0 and r <= 1 and g >= 0 and g <= 1 and b >= 0 and b <= 1
end

local function unitClassColor(unit)
    if Safe.call(UnitIsPlayer, unit) ~= true then return 0.55, 0.55, 0.55 end
    local _, token = Safe.call2(UnitClass, unit)
    if not Safe.readable(token) or type(token) ~= "string" then return 0.55, 0.55, 0.55 end
    return ClassInfo.colorForClass(token)
end

local function applySelectionColor(bar, unit)
    if type(UnitSelectionColor) == "function" then
        local ok, r, g, b = pcall(UnitSelectionColor, unit)
        if ok and (not Safe.readable(r) or not Safe.readable(g) or not Safe.readable(b) or validColor(r, g, b)) then
            if pcall(bar.SetStatusBarColor, bar, r, g, b, 1) then return true end
        end
    end
    local reaction = Safe.call(UnitReaction, unit, "player")
    local colors = FACTION_BAR_COLORS
    if not Safe.finite(reaction) or reaction ~= math.floor(reaction) or not Safe.tableOK(colors) then return false end
    local ok, r, g, b = pcall(function()
        local color = colors[reaction]
        if color then return color.r, color.g, color.b end
    end)
    if ok and validColor(r, g, b) then
        bar:SetStatusBarColor(r, g, b, 1)
        return true
    end
    return false
end

local function showOwnSurname()
    local getter = type(GetCVarBool) == "function" and GetCVarBool or (C_CVar and C_CVar.GetCVarBool)
    return Safe.call(getter, "UnitSurnameOwn") == true
end

local function updateUnitName(label, unit)
    local name, second = Safe.call2(UnitFullName, unit)
    if Safe.readable(name) and (type(name) ~= "string" or name == "") then
        name, second = Safe.call2(UnitName, unit)
    end
    if unit == "player" and not showOwnSurname() then
        local getter = NameUtil and NameUtil.GetUnitFirstName
        if type(getter) == "function" then
            local ok, first = pcall(getter, unit)
            if ok and not Safe.readable(first) then label:SetText("未知"); return
            elseif ok and type(first) == "string" and first ~= "" then label:SetText(first); return end
        end
        if not Safe.readable(name) or type(name) ~= "string" or name == "" then label:SetText("未知"); return end
        local ok, separator = pcall(function()
            return Constants.CharacterNameSeparatorConsts.CHARACTERNAME_SURNAME_SEPARATOR
        end)
        if not ok or not Safe.readable(separator) or type(separator) ~= "string" or separator == "" then
            label:SetText("未知"); return
        end
        local index = name:find(separator, 1, true)
        if index == 1 then label:SetText("未知"); return end
        if index then name = name:sub(1, index - 1) end
        label:SetText(name)
        return
    end
    if not Safe.readable(name) then
        if not pcall(label.SetText, label, name) then label:SetText("未知") end
        return
    end
    if type(name) ~= "string" or name == "" then label:SetText("未知"); return end
    if (unit ~= "player" or showOwnSurname())
        and Safe.readable(second) and type(second) == "string" and second ~= "" then
        name = name .. " " .. second
    end
    label:SetText(name)
end

local function clearHealthPrediction(bar)
    if bar.healPrediction then pcall(bar.healPrediction.SetValue, bar.healPrediction, 0) end
    if bar.healAmount then bar.healAmount:SetText("") end
end

local function updateHealthPrediction(bar, unit)
    local prediction, calculator = bar.healPrediction, bar.healCalculator
    if not prediction or not calculator then return end
    local ok, own, maximum, raw = pcall(function()
        UnitGetDetailedHealPrediction(unit, "player", calculator)
        local _, fromPlayer = calculator:GetIncomingHeals()
        local rawVal
        if type(calculator.GetTotalIncomingHealsFromHealer) == "function" then
            rawVal = calculator:GetTotalIncomingHealsFromHealer()
        end
        return fromPlayer, calculator:GetMaximumHealth(), rawVal
    end)
    if not ok then clearHealthPrediction(bar); return end
    if not pcall(function() prediction:SetMinMaxValues(0, maximum); prediction:SetValue(own) end) then
        clearHealthPrediction(bar)
        return
    end
    if bar.healAmount then
        if Safe.finite(raw) and raw > 0 then bar.healAmount:SetText("+" .. tostring(math.floor(raw + 0.5)))
        else bar.healAmount:SetText("") end
    end
end

local function updateHealth(bar, unit)
    local present = Safe.call2(UnitExists, unit)
    if not Safe.readable(present) or present ~= true then
        clearHealthPrediction(bar)
        bar:SetStatusBarColor(0.55, 0.55, 0.55, 1)
        bar:SetMinMaxValues(0, 1); bar:SetValue(0)
        if unit == "target" and Safe.readable(present) then
            bar.nameLabel:SetText(""); bar.text:SetText("")
        else
            bar.nameLabel:SetText(not Safe.readable(present) and "未知" or "—")
            bar.text:SetText("—")
        end
        bar.levelLabel:SetText("")
        return
    end
    local cap = Safe.call(GameRulesUtil and GameRulesUtil.GetEffectiveMaxLevelForPlayer)
    local level = Safe.call(UnitLevel, unit)
    if Safe.validID(cap) and Safe.validID(level) and level < cap then
        bar.levelLabel:SetText(tostring(level))
    else
        bar.levelLabel:SetText("")
    end
    updateUnitName(bar.nameLabel, unit)
    local player = Safe.call(UnitIsPlayer, unit)
    if unit ~= "target" or player == true or not applySelectionColor(bar, unit) then
        local r, g, b = unitClassColor(unit)
        bar:SetStatusBarColor(r, g, b, 1)
    end
    local current, maximum = Safe.call2(UnitHealth, unit), Safe.call2(UnitHealthMax, unit)
    local ok = pcall(function() bar:SetMinMaxValues(0, maximum); bar:SetValue(current) end)
    if not ok then bar:SetMinMaxValues(0, 1); bar:SetValue(0) end
    healthPercentText(bar.text, unit, current, maximum)
    updateHealthPrediction(bar, unit)
end

local function paletteColor(key)
    local colors = PowerBarColor
    if not Safe.readable(key) or (type(key) ~= "string" and type(key) ~= "number")
        or not Safe.tableOK(colors) then return end
    local ok, r, g, b = pcall(function()
        local color = colors[key]
        if not Safe.tableOK(color) then return end
        return color.r, color.g, color.b
    end)
    if ok and validColor(r, g, b) then return r, g, b end
end

local function defaultPowerColor(powerType, token, altR, altG, altB)
    local r, g, b = paletteColor(token)
    if r then return r, g, b end
    if validColor(altR, altG, altB) then return altR, altG, altB end
    r, g, b = paletteColor(powerType)
    if r then return r, g, b end
    return 1, 1, 1
end

local function updateResource(ball, powerType, token, altR, altG, altB)
    local r, g, b = defaultPowerColor(powerType, token, altR, altG, altB)
    ball.fill:SetStatusBarColor(r, g, b, 1)
    if not Safe.finite(powerType) then
        ball.fill:SetMinMaxValues(0, 1); ball.fill:SetValue(0)
        ball.value:SetText("—"); return
    end
    local current, maximum = Safe.call2(UnitPower, "player", powerType), Safe.call2(UnitPowerMax, "player", powerType)
    if (Safe.readable(current) and not Safe.finite(current))
        or (Safe.readable(maximum) and (not Safe.finite(maximum) or maximum <= 0)) then
        ball.fill:SetMinMaxValues(0, 1); ball.fill:SetValue(0)
        ball.value:SetText("—"); return
    end
    local ok = pcall(function() ball.fill:SetMinMaxValues(0, maximum); ball.fill:SetValue(current) end)
    if not ok then ball.fill:SetMinMaxValues(0, 1); ball.fill:SetValue(0) end
    powerPercentText(ball.value, powerType, current, maximum)
end

local function refreshVitals()
    if not hud or not hud:IsShown() then return end
    updateHealth(hud.player, "player")
    updateHealth(hud.target, "target")
    local ok, powerType, token, altR, altG, altB = pcall(function() return UnitPowerType("player") end)
    if not ok or not Safe.finite(powerType) then
        updateResource(hud.primary, nil); return
    end
    updateResource(hud.primary, powerType, token, altR, altG, altB)
end

local function stanceForSpell(id)
    if not id or type(GetNumShapeshiftForms) ~= "function" or type(GetShapeshiftFormInfo) ~= "function" then return end
    local count = Safe.call(GetNumShapeshiftForms)
    if not Safe.finite(count) or count < 1 or count > 100 then return end
    for i = 1, count do
        local ok, _, _, _, spellID = pcall(GetShapeshiftFormInfo, i)
        if ok and Safe.readable(spellID) and spellID == id then return i end
    end
end

local function refreshSlotIcon(slot, id)
    if not slot or not slot.icon or not id then return end
    local index = stanceForSpell(id)
    local ok, texture, _, _, spellID
    if index then ok, texture, _, _, spellID = pcall(GetShapeshiftFormInfo, index) end
    if not ok or not Safe.readable(spellID) or spellID ~= id then
        texture = Safe.call(C_Spell and C_Spell.GetSpellTexture, id)
    end
    if Safe.readable(texture) and (type(texture) == "number" or type(texture) == "string") then
        pcall(slot.icon.SetTexture, slot.icon, texture)
        pcall(slot.icon.Show, slot.icon)
    else
        pcall(slot.icon.Hide, slot.icon)
    end
end

local function trackReadyFlash(slot, id)
    if not slot or not slot.readyFlash then return end
    if slot.readySpell ~= id then
        slot.readySpell, slot.readyAt = id, nil
        slot.readyFlash:Stop()
    end
    if not id or type(GetTime) ~= "function" then return end
    local now = Safe.call(GetTime)
    if not Safe.finite(now) then return end
    local cd = Safe.call(C_Spell and C_Spell.GetSpellCooldown, id)
    if not Safe.tableOK(cd) then return end
    local start, duration, gcd = Safe.field(cd, "startTime"), Safe.field(cd, "duration"), Safe.field(cd, "isOnGCD")
    if not Safe.finite(start) or not Safe.finite(duration) or gcd == nil then return end
    if start > 0 and duration > 1.6 and gcd ~= true and start + duration > now then
        slot.readyAt = start + duration
    elseif slot.readyAt then
        local finished = now >= slot.readyAt and now <= slot.readyAt + 1
        slot.readyAt = nil
        if finished and slot.button:IsShown() then slot.readyFlash:Play() end
    end
end

local function refreshCooldown(slot, id)
    if not slot or not slot.cooldown then return end
    trackReadyFlash(slot, id)
    if not id then pcall(slot.cooldown.Clear, slot.cooldown); return end
    local stanceIndex = stanceForSpell(id)
    if stanceIndex and type(GetShapeshiftFormCooldown) == "function" then
        local ok, start, duration = pcall(GetShapeshiftFormCooldown, stanceIndex)
        if ok and Safe.finite(start) and Safe.finite(duration) then
            pcall(slot.cooldown.SetCooldown, slot.cooldown, start, duration)
            return
        end
    end
    local getDuration = C_Spell and C_Spell.GetSpellCooldownDuration
    if type(getDuration) == "function" and type(slot.cooldown.SetCooldownFromDurationObject) == "function" then
        local duration = Safe.call2(getDuration, id, true)
        if not Safe.readable(duration) or duration then
            pcall(slot.cooldown.SetCooldownFromDurationObject, slot.cooldown, duration)
        else
            pcall(slot.cooldown.Clear, slot.cooldown)
        end
        return
    end
    local cd = Safe.call(C_Spell and C_Spell.GetSpellCooldown, id)
    if not Safe.tableOK(cd) then pcall(slot.cooldown.Clear, slot.cooldown); return end
    local start, duration = Safe.field(cd, "startTime"), Safe.field(cd, "duration")
    if Safe.finite(start) and Safe.finite(duration) then
        pcall(slot.cooldown.SetCooldown, slot.cooldown, start, duration)
    else
        pcall(slot.cooldown.Clear, slot.cooldown)
    end
end

local function refreshCooldowns()
    if not hud or not character then return end
    for i, slot in ipairs(hud.slots) do refreshCooldown(slot, character.slots[i]) end
    for _, flyout in ipairs(hud.totemFlyouts or {}) do
        for _, button in ipairs(flyout.buttons) do refreshCooldown(button, button.spellID) end
    end
end

local function refreshUsability(slot, id)
    if not slot or not slot.icon or not id then return end
    local stanceIndex = stanceForSpell(id)
    if stanceIndex then
        local ok, _, _, castable, spellID = pcall(GetShapeshiftFormInfo, stanceIndex)
        if ok and Safe.readable(spellID) and spellID == id and Safe.readable(castable) and type(castable) == "boolean" then
            local shade = castable and 1 or 0.4
            pcall(slot.icon.SetVertexColor, slot.icon, shade, shade, shade)
            return
        end
    end
    local r, g, b = 1, 1, 1
    local api = C_Spell
    local knownUnusable = false
    if api and type(api.IsSpellUsable) == "function" then
        local ok, usable, insufficient = pcall(api.IsSpellUsable, id)
        if ok and Safe.readable(usable) and type(usable) == "boolean" and not usable then
            knownUnusable = true
            if Safe.readable(insufficient) and insufficient == true then r, g, b = 0.5, 0.5, 1
            else r, g, b = 0.4, 0.4, 0.4 end
        end
    end
    if not knownUnusable and api and type(api.IsSpellInRange) == "function" then
        local ok, inRange = pcall(api.IsSpellInRange, id, "target")
        if ok and Safe.readable(inRange) and inRange == false then r, g, b = 1, 0.25, 0.25 end
    end
    pcall(slot.icon.SetVertexColor, slot.icon, r, g, b)
end

local function refreshUsabilityAll()
    if not hud or not character or not hud:IsShown() then return end
    for i, slot in ipairs(hud.slots) do
        refreshSlotIcon(slot, character.slots[i])
        refreshUsability(slot, character.slots[i])
    end
    for _, flyout in ipairs(hud.totemFlyouts or {}) do
        for _, button in ipairs(flyout.buttons) do refreshUsability(button, button.spellID) end
    end
end

local function buttonPosition(i)
    local topY = 59 - TOP_SKILL_SIZE
    if i <= 4 then return 15 + (i - 1) * TOP_SKILL_STEP, topY, TOP_SKILL_SIZE end
    if i <= 8 then return 419 + (i - 5) * TOP_SKILL_STEP, topY, TOP_SKILL_SIZE end
    if i == 15 then return 15 + 4 * TOP_SKILL_STEP, topY, TOP_SKILL_SIZE end
    if i == 16 then return 419 + 4 * TOP_SKILL_STEP, topY, TOP_SKILL_SIZE end
    return 197 + (i - 9) * 55, 149
end

local function setSlot(slot, id)
    slot.button:SetAttribute("type1", id and "spell" or nil)
    slot.button:SetAttribute("spell1", id)
    local icon = id and Safe.call(C_Spell and C_Spell.GetSpellTexture, id)
    if Safe.readable(icon) and (type(icon) == "number" or type(icon) == "string") then
        slot.icon:SetTexture(icon); slot.icon:Show()
    else
        slot.icon:Hide()
    end
    refreshSlotIcon(slot, id)
    refreshCooldown(slot, id)
    refreshUsability(slot, id)
    if id then slot.button:Show() else slot.button:Hide() end
end

local function finishDrag(frame)
    frame:StopMovingOrSizing()
    dragging, pendingDragStop = false, nil
    local x, y = frame:GetCenter()
    local px, py = UIParent:GetCenter()
    if character and Safe.finite(x) and Safe.finite(y) and Safe.finite(px) and Safe.finite(py) then
        character.x, character.y = x - px, y - py
    end
end

local function createHUD()
    local frame = CreateFrame("Frame", "TigerioForeverToolboxHUD", UIParent)
    frame:SetSize(720, 205)
    frame:SetPoint("CENTER", UIParent, "CENTER", character.x or 0, character.y or -200)
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(false)

    local isShaman = Safe.playerClass() == "SHAMAN"
    if isShaman and type(frame.SetClampRectInsets) == "function" then
        pcall(frame.SetClampRectInsets, frame, -15, 15, 50, -32)
    end

    frame.player = healthBar(frame, "player", isShaman and -15 or 15)
    frame.target = healthBar(frame, "target", isShaman and 449 or 419)
    frame.primary = resource(frame, 305)

    frame.slots = {}
    for i = 1, SLOT_COUNT do
        local tile = CreateFrame("Button", nil, frame, "SecureActionButtonTemplate")
        local x, y, size = buttonPosition(i)
        if isShaman then
            if i <= 4 or i == 15 then x = x - 30
            elseif i <= 8 or i == 16 then x = x + 30
            else y = y + 36 end
        end
        tile:SetSize(size or 52, size or 52)
        tile:SetPoint("TOPLEFT", frame, "TOPLEFT", x, -y)
        tile:RegisterForClicks("AnyUp", "AnyDown")
        local empty = tile:CreateTexture(nil, "BACKGROUND")
        empty:SetAllPoints(); empty:SetTexture(MEDIA .. "SlotEmpty.tga")
        local icon = tile:CreateTexture(nil, "ARTWORK")
        icon:SetPoint("TOPLEFT", 3, -3); icon:SetPoint("BOTTOMRIGHT", -3, 3)
        icon:SetTexCoord(0.06, 0.94, 0.06, 0.94); icon:Hide()
        local mousePressed = tile:CreateTexture(nil, "ARTWORK", nil, 6)
        mousePressed:SetAllPoints(icon); mousePressed:SetColorTexture(0, 0, 0, 0.42)
        tile:SetPushedTexture(mousePressed)
        local keyPressed = tile:CreateTexture(nil, "ARTWORK", nil, 7)
        keyPressed:SetAllPoints(icon); keyPressed:SetColorTexture(0, 0, 0, 0.42); keyPressed:Hide()
        local rim = tile:CreateTexture(nil, "OVERLAY")
        rim:SetAllPoints(); rim:SetTexture(MEDIA .. "SlotFrame.tga")
        local hotkey = tile:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
        hotkey:SetPoint("TOPRIGHT", -4, -4); hotkey:SetSize((size or 52) - 8, 10)
        hotkey:SetJustifyH("RIGHT")
        if type(hotkey.SetWordWrap) == "function" then hotkey:SetWordWrap(false) end
        if type(hotkey.SetMaxLines) == "function" then hotkey:SetMaxLines(1) end
        local cooldown = CreateFrame("Cooldown", nil, tile, "CooldownFrameTemplate")
        cooldown:SetAllPoints(icon); cooldown:SetDrawEdge(false)
        cooldown:SetHideCountdownNumbers(false); cooldown:EnableMouse(false)

        local readyFlash
        pcall(function()
            local flash = tile:CreateTexture(nil, "OVERLAY", nil, 7)
            flash:Hide()
            flash:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
            flash:SetBlendMode("ADD")
            flash:SetVertexColor(1, 0.82, 0.34, 0.9)
            flash:SetSize((size or 52) * 1.3, (size or 52) * 1.3)
            flash:SetPoint("CENTER", tile, "CENTER")
            local group = flash:CreateAnimationGroup()
            local scale = group:CreateAnimation("Scale")
            scale:SetScaleFrom(0.7, 0.7); scale:SetScaleTo(1.4, 1.4); scale:SetDuration(0.36)
            local alpha = group:CreateAnimation("Alpha")
            alpha:SetFromAlpha(0.95); alpha:SetToAlpha(0); alpha:SetDuration(0.36)
            group:SetScript("OnPlay", function() flash:Show() end)
            group:SetScript("OnFinished", function() flash:Hide() end)
            group:SetScript("OnStop", function() flash:Hide() end)
            readyFlash = group
        end)

        local index = i
        tile:SetScript("OnEnter", function(self)
            if not character or not character.slots[index] or not GameTooltip then return end
            GameTooltip:SetOwner(self, "ANCHOR_TOP")
            if type(GameTooltip.SetSpellByID) == "function" then GameTooltip:SetSpellByID(character.slots[index]) end
            GameTooltip:Show()
        end)
        tile:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        frame.slots[i] = {button = tile, icon = icon, cooldown = cooldown, hotkey = hotkey, keyPressed = keyPressed, readyFlash = readyFlash}
    end

    frame.handle = CreateFrame("Frame", nil, frame)
    frame.handle:SetSize(170, 22)
    frame.handle:SetPoint("BOTTOM", frame, "TOP", 0, 3)
    frame.handle:EnableMouse(true)
    frame.handle:RegisterForDrag("LeftButton")
    background(frame.handle, 0.12, 0.09, 0.06, 0.9)
    local title = font(frame.handle, "GameFontNormalSmall")
    title:SetAllPoints(); title:SetText("拖动 HUD")
    frame.handle:SetScript("OnDragStart", function()
        if not Safe.inCombat() and unlocked then frame:StartMoving(); dragging = true end
    end)
    frame.handle:SetScript("OnDragStop", function()
        if Safe.inCombat() then pendingDragStop = true; return end
        finishDrag(frame)
    end)
    frame.handle:Hide()

    for i, slot in ipairs(frame.slots) do setSlot(slot, character.slots[i]) end

    local castOK, targetOK = false, false
    if type(toolbox.attachHUDCast) == "function" then
        local ok, ready = pcall(toolbox.attachHUDCast, frame)
        castOK = ok and ready == true
    end
    if isShaman and castOK then
        if frame.tftCast then
            frame.tftCast:ClearAllPoints()
            frame.tftCast:SetPoint("TOPLEFT", frame, "TOPLEFT", -15, -116)
        end
        if frame.tftTargetCast then
            frame.tftTargetCast:ClearAllPoints()
            frame.tftTargetCast:SetPoint("TOPLEFT", frame, "TOPLEFT", 449, -136)
        end
    end
    if type(toolbox.attachHUDTargetState) == "function" then
        local ok, ready = pcall(toolbox.attachHUDTargetState, frame)
        targetOK = ok and ready == true
    end
    if type(toolbox.attachTargetOfTarget) == "function" then
        pcall(toolbox.attachTargetOfTarget, frame)
    end

    -- Attach all matching class plugins (ShamanTotems, ShamanImbue, WarriorStance, ComboPoints, ...)
    ClassPlugins.AttachAll(frame, {getConfig = currentData})

    -- Universal BuffMonitor attaches for all classes.
    if type(toolbox.attachBuffMonitor) == "function" then
        pcall(toolbox.attachBuffMonitor, frame)
    end

    frame.tftReplacementReady = castOK and targetOK and not frame.tftTargetCastUnavailable
    return frame
end

local function ensureHUD()
    if hud then return true end
    if Safe.inCombat() then pendingInit = true; return false, "战斗中无法调整 HUD" end
    if not currentData() then return false, dataError or "角色数据暂不可用" end
    local ok, result = pcall(createHUD)
    if not ok or not result then dataError = "HUD 初始化失败"; return false, dataError end
    hud, pendingInit = result, nil
    if not character.enabled then hud:Hide() end
    KeyBindings.markDirty()
    KeyBindings.installHooks(getKeyState)
    refreshVitals(); refreshCooldowns(); refreshUsabilityAll()
    return true
end

function toolbox.getTotemPlaceholderStyle()
    local config, err = currentData()
    if not config then return nil, err end
    return config.totemPlaceholderStyle == "icon" and "icon" or "text"
end

function toolbox.setTotemPlaceholderStyle(value)
    if value ~= "text" and value ~= "icon" then return false, "设置无效" end
    local config, err = currentData()
    if not config then return false, err end
    config.totemPlaceholderStyle = value
    if type(toolbox.refreshShamanTotems) == "function" then pcall(toolbox.refreshShamanTotems, hud) end
    notify()
    return true
end

function toolbox.setHUDSlot(index, spellID)
    if Safe.inCombat() then return false, "战斗中无法修改技能" end
    if not Safe.finite(index) or index ~= math.floor(index) or index < 1 or index > SLOT_COUNT or not validSlot(spellID) then
        return false, "技能无效"
    end
    local config, err = currentData()
    if not config then return false, err end
    local ok, why = ensureHUD()
    if not ok then return false, why end
    local applied = pcall(setSlot, hud.slots[index], spellID)
    if not applied then
        pcall(setSlot, hud.slots[index], config.slots[index])
        return false, "技能设置失败"
    end
    config.slots[index] = spellID
    KeyBindings.markDirty()
    notify()
    return true
end

function toolbox.setHUDEnabled(value)
    if Safe.inCombat() then return false, "战斗中无法切换 HUD" end
    if type(value) ~= "boolean" then return false, "设置无效" end
    local config, err = currentData()
    if not config then return false, err end
    local ok, why = ensureHUD()
    if not ok then return false, why end
    if value then
        hud:Show()
    else
        if dragging then finishDrag(hud) end
        KeyBindings.clear(hud)
        unlocked = false; hud.handle:Hide(); hud:Hide()
    end
    if value then KeyBindings.markDirty(); KeyBindings.installHooks(getKeyState) end
    config.enabled = value
    if value then updateNativeFrames(hud:IsShown()) else updateNativeFrames(false) end
    if type(toolbox.syncPartyFrames) == "function" then pcall(toolbox.syncPartyFrames) end
    if type(toolbox.syncFocusFrame) == "function" then pcall(toolbox.syncFocusFrame) end
    ClassPlugins.DispatchHUDStateChanged(hud)
    refreshVitals(); refreshCooldowns(); refreshUsabilityAll(); notify()
    return true
end

function toolbox.setHUDUnlocked(value)
    if Safe.inCombat() then return false, "战斗中无法移动 HUD" end
    if type(value) ~= "boolean" then return false, "设置无效" end
    local config, err = currentData()
    if not config then return false, err end
    if value and not config.enabled then return false, "请先启用 HUD" end
    local ok, why = ensureHUD()
    if not ok then return false, why end
    if not value and dragging then finishDrag(hud) end
    unlocked = value
    if unlocked then hud.handle:Show() else hud.handle:Hide() end
    notify()
    return true
end

function toolbox.resetHUDPosition()
    if Safe.inCombat() then return false, "战斗中无法复位 HUD" end
    local config = currentData()
    if config then config.x, config.y = nil, nil end
    if hud then
        hud:ClearAllPoints()
        hud:SetPoint("CENTER", UIParent, "CENTER", 0, -200)
    end
    return true
end

LayoutEdit.Register("hud", {
    title = "战斗 HUD",
    isEnabled = function()
        local cfg = currentData()
        return cfg ~= nil and cfg.enabled == true
    end,
    isUnlocked = function() return unlocked == true end,
    setUnlocked = toolbox.setHUDUnlocked,
    reset = toolbox.resetHUDPosition,
})

for _, event in ipairs({"PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED",
    "PLAYER_TARGET_CHANGED", "ADDON_LOADED", "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_POWER_UPDATE", "UNIT_MAXPOWER",
    "UNIT_DISPLAYPOWER", "UNIT_NAME_UPDATE", "UNIT_FACTION", "UNIT_FLAGS", "UNIT_LEVEL", "PLAYER_LEVEL_UP",
    "PLAYER_MAX_LEVEL_UPDATE", "UPDATE_EXPANSION_LEVEL", "SPELL_UPDATE_COOLDOWN", "SPELLS_CHANGED",
    "UPDATE_SHAPESHIFT_FORMS", "UPDATE_SHAPESHIFT_FORM", "CVAR_UPDATE", "UPDATE_BINDINGS", "ACTIONBAR_SLOT_CHANGED",
    "ACTIONBAR_PAGE_CHANGED", "UPDATE_BONUS_ACTIONBAR"}) do
    driver:RegisterEvent(event)
end
for _, optional in ipairs({"PLAYER_TOTEM_UPDATE", "UPDATE_MULTI_CAST_ACTIONBAR", "UNIT_SPELLCAST_SUCCEEDED",
    "UNIT_HEAL_PREDICTION", "UNIT_HEAL_ABSORB_AMOUNT_CHANGED", "PLAYER_EQUIPMENT_CHANGED", "UNIT_INVENTORY_CHANGED",
    "WEAPON_ENCHANT_CHANGED", "WEAPON_SLOT_CHANGED", "GET_ITEM_INFO_RECEIVED"}) do
    pcall(driver.RegisterEvent, driver, optional)
end

driver:SetScript("OnEvent", function(_, event, unit, castGUID, spellID)
    if event == "PLAYER_LOGIN" then
        initData()
        if character and character.enabled then
            local ready = ensureHUD()
            if ready and hud and hud:IsShown() then updateNativeFrames(true) end
        end
        notify()
    elseif event == "PLAYER_REGEN_ENABLED" then
        if pendingDragStop and hud then pcall(finishDrag, hud) end
        if pendingInit and character and character.enabled then ensureHUD() end
        if NativeBridge.isSyncPending() or (character and character.enabled and hud and hud:IsShown()) then
            updateNativeFrames(character and character.enabled and hud and hud:IsShown())
        end
        ClassPlugins.DispatchEvent(hud, event, unit, castGUID, spellID)
        refreshVitals(); refreshCooldowns(); refreshUsabilityAll(); notify()
    elseif event == "PLAYER_REGEN_DISABLED" then
        if dragging then
            if not Safe.inCombat() then pcall(finishDrag, hud) else pendingDragStop = true end
        end
    elseif event == "CVAR_UPDATE" then
        if not Safe.readable(unit) or type(unit) ~= "string" or unit:lower() == "unitsurnameown" then refreshVitals() end
    elseif event == "UPDATE_BINDINGS" or event == "ACTIONBAR_SLOT_CHANGED"
        or event == "ACTIONBAR_PAGE_CHANGED" or event == "UPDATE_BONUS_ACTIONBAR" then
        KeyBindings.clear(hud); KeyBindings.markDirty()
    elseif event == "SPELL_UPDATE_COOLDOWN" or event == "SPELLS_CHANGED"
        or event == "UPDATE_SHAPESHIFT_FORMS" or event == "UPDATE_SHAPESHIFT_FORM" then
        if event ~= "SPELL_UPDATE_COOLDOWN" then KeyBindings.clear(hud); KeyBindings.markDirty() end
        ClassPlugins.DispatchEvent(hud, event, unit, castGUID, spellID)
        refreshCooldowns(); refreshUsabilityAll()
    elseif event == "UPDATE_MULTI_CAST_ACTIONBAR" then
        ClassPlugins.DispatchEvent(hud, event, unit, castGUID, spellID)
        refreshCooldowns(); refreshUsabilityAll()
    elseif event == "PLAYER_TOTEM_UPDATE" then
        ClassPlugins.DispatchEvent(hud, event, unit, castGUID, spellID)
        if NativeBridge.needsTotemRecheck() and character and character.enabled and hud and hud:IsShown() then
            updateNativeFrames(true)
        end
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" or event == "PLAYER_EQUIPMENT_CHANGED"
        or event == "WEAPON_ENCHANT_CHANGED" or event == "WEAPON_SLOT_CHANGED"
        or event == "GET_ITEM_INFO_RECEIVED" or event == "UNIT_INVENTORY_CHANGED" then
        ClassPlugins.DispatchEvent(hud, event, unit, castGUID, spellID)
    elseif event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_TARGET_CHANGED" or event == "ADDON_LOADED" then
        if event ~= "PLAYER_TARGET_CHANGED" then
            KeyBindings.clear(hud); KeyBindings.markDirty(); KeyBindings.installHooks(getKeyState)
        end
        local previousNotice = NativeBridge.getNotice()
        if character and character.enabled and hud and hud:IsShown() then updateNativeFrames(true) end
        if previousNotice ~= NativeBridge.getNotice() then notify() end
        ClassPlugins.DispatchEvent(hud, event, unit, castGUID, spellID)
        refreshVitals(); refreshUsabilityAll()
    elseif event == "UNIT_HEAL_PREDICTION" or event == "UNIT_HEAL_ABSORB_AMOUNT_CHANGED" then
        if Safe.readable(unit) and type(unit) == "string" then
            local samePlayer = Safe.call(UnitIsUnit, unit, "player")
            local sameTarget = Safe.call(UnitIsUnit, unit, "target")
            if unit == "player" or unit == "target" or samePlayer == true or sameTarget == true then
                refreshVitals()
            end
        end
    elseif event:match("^UNIT_") then
        if Safe.readable(unit) and (unit == "player" or unit == "target") then refreshVitals() end
    else
        refreshVitals()
    end
end)

local usabilityElapsed = 0
driver:SetScript("OnUpdate", function(_, elapsed)
    if not hud then return end
    if not hud:IsShown() then
        ClassPlugins.DispatchUpdate(hud, elapsed)
        KeyBindings.clear(hud)
        return
    end
    ClassPlugins.DispatchUpdate(hud, elapsed)
    KeyBindings.tick(hud, elapsed)
    usabilityElapsed = usabilityElapsed + elapsed
    if usabilityElapsed < 0.25 then return end
    usabilityElapsed = 0
    if KeyBindings.isDirty() and character then KeyBindings.refresh(hud, character.slots, SLOT_COUNT, validSlot) end
    ClassPlugins.DispatchTimerTick(hud)
    if character then
        for i, slot in ipairs(hud.slots) do trackReadyFlash(slot, character.slots[i]) end
    end
    refreshUsabilityAll()
end)
