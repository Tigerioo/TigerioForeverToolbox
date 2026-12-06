-- Shaman Totem Monitor & secure hover flyout plugin for the standalone HUD.
-- Preserves Forever (Interface 16001) secret totem rendering (SetAlphaFromBoolean) and secure hover flyouts.
local _, toolbox = ...
local Safe = toolbox.Safe
local ClassPlugins = toolbox.ClassPlugins

local MEDIA = "Interface\\AddOns\\TigerioForeverToolbox\\Media\\HUD\\"
local TOTEM_POSITIONS = {
    {slot = 1, x = -58, y = 58, text = "火", color = {1, 0.45, 0.20}},
    {slot = 2, x = 58, y = 58, text = "土", color = {0.75, 0.66, 0.48}},
    {slot = 4, x = -58, y = -58, text = "风", color = {0.65, 0.75, 0.80}},
    {slot = 3, x = 58, y = -58, text = "水", color = {0.32, 0.65, 1}},
}

local totemRetry
local totemRetryTimes = {0.05, 0.15, 0.35, 0.75, 1.5, 2.5}
local hudContext

local function font(parent, template)
    local value = parent:CreateFontString(nil, "OVERLAY", template or "GameFontHighlightSmall")
    value:SetJustifyH("CENTER")
    return value
end

local function packValues(...) return {n = select("#", ...), ...} end

local function createTotemMonitor(ball)
    local slots = {}
    for index, position in ipairs(TOTEM_POSITIONS) do
        local tile = CreateFrame("Frame", nil, ball)
        tile:SetSize(56, 56)
        tile:SetPoint("CENTER", ball, "CENTER", position.x, position.y)
        tile:EnableMouse(false)
        if type(tile.SetFrameLevel) == "function" and type(ball.fill.GetFrameLevel) == "function" then
            tile:SetFrameLevel(ball.fill:GetFrameLevel() + 3)
        end
        local empty = tile:CreateTexture(nil, "BACKGROUND")
        empty:SetAllPoints()
        empty:SetTexture(MEDIA .. "OrbFill.tga")
        empty:SetVertexColor(0.16, 0.16, 0.16, 1)
        local glyph = tile:CreateTexture(nil, "BACKGROUND", nil, 1)
        glyph:SetAllPoints()
        glyph:SetTexture(MEDIA .. "TotemGlyphs.tga")
        glyph:SetTexCoord((index - 1) / 4 + 0.5 / 256, index / 4 - 0.5 / 256, 0, 1)
        glyph:Hide()
        local icon = tile:CreateTexture(nil, "ARTWORK")
        icon:SetPoint("TOPLEFT", 3, -3); icon:SetPoint("BOTTOMRIGHT", -3, 3)
        icon:SetTexCoord(0.06, 0.94, 0.06, 0.94)
        local masked = false
        if type(tile.CreateMaskTexture) == "function" and type(icon.AddMaskTexture) == "function" then
            masked = pcall(function()
                local mask = tile:CreateMaskTexture()
                mask:SetAllPoints(icon)
                mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
                icon:AddMaskTexture(mask)
                tile.mask = mask
            end)
        end
        icon:Hide()
        local rim = tile:CreateTexture(nil, "OVERLAY")
        rim:SetAllPoints(); rim:SetTexture(MEDIA .. "OrbRing.tga")
        local placeholder = font(tile, "GameFontNormalLarge")
        placeholder:SetPoint("CENTER")
        placeholder:SetText(position.text)
        placeholder:SetTextColor(0.72, 0.72, 0.72, 1)
        placeholder:SetShadowColor(0, 0, 0, 1)
        placeholder:SetShadowOffset(1, -1)
        local timer = font(tile, "GameFontHighlightSmall")
        timer:SetSize(40, 10)
        timer:SetPoint(position.y > 0 and "BOTTOM" or "TOP", tile,
            position.y > 0 and "TOP" or "BOTTOM", 0, position.y > 0 and -1 or 1)
        timer:SetTextColor(1, 0.85, 0.62, 1)
        timer:SetShadowColor(0, 0, 0, 1)
        timer:SetShadowOffset(1, -1)
        timer:SetText("")
        tile:Hide()
        slots[#slots + 1] = {index = position.slot, frame = tile, glyph = glyph, icon = icon, placeholder = placeholder,
            rim = rim, timer = timer, masked = masked, color = position.color}
    end
    return slots
end

local function createTotemFlyouts(ball)
    if type(GetMultiCastTotemSpells) ~= "function" then return nil end
    local flyouts = {}
    for _, position in ipairs(TOTEM_POSITIONS) do
        local handle = CreateFrame("Frame", nil, ball, "SecureHandlerEnterLeaveTemplate")
        handle:SetSize(56, 56)
        handle:SetPoint("CENTER", ball, "CENTER", position.x, position.y)
        handle:EnableMouse(false)
        handle:SetFrameLevel(ball.fill:GetFrameLevel() + 5)
        local popup = CreateFrame("Frame", nil, ball, "SecureHandlerBaseTemplate")
        popup:SetFrameLevel(handle:GetFrameLevel() + 1)
        popup:EnableMouse(true)
        popup:Hide()
        handle:SetFrameRef("totemFlyout", popup)
        handle:SetAttribute("_onenter", [[
            if self:GetAttribute("hasSpells") then
                local popup = self:GetFrameRef("totemFlyout")
                if popup then
                    popup:Show()
                    popup:RegisterAutoHide(0.35)
                    popup:AddToAutoHide(self)
                end
            end
        ]])
        flyouts[#flyouts + 1] = {slot = position.slot, upward = position.y > 0,
            handle = handle, popup = popup, buttons = {}}
    end
    return flyouts
end

local function refreshTotemFlyouts(frame)
    if not frame or not frame.totemFlyouts or Safe.inCombat() then return end
    local topFlyoutHeight = 0
    for _, flyout in ipairs(frame.totemFlyouts) do
        local result = packValues(pcall(GetMultiCastTotemSpells, flyout.slot))
        local known, spells = result[1], {}
        if known then
            for i = 2, result.n do
                local id = result[i]
                if Safe.validID(id) then spells[#spells + 1] = id
                else known = false; break end
            end
        end
        if known then
            flyout.popup:Hide()
            local size, gap, columns = 36, 2, math.min(2, math.max(1, #spells))
            local rows = math.max(1, math.ceil(#spells / columns))
            flyout.height = #spells > 0 and (rows * size + (rows - 1) * gap) or 0
            flyout.popup:SetSize(columns * size + (columns - 1) * gap, rows * size + (rows - 1) * gap)
            flyout.popup:ClearAllPoints()
            flyout.popup:SetPoint(flyout.upward and "BOTTOM" or "TOP", flyout.handle,
                flyout.upward and "TOP" or "BOTTOM", 0, 0)
            for i, id in ipairs(spells) do
                local button = flyout.buttons[i]
                if not button then
                    button = CreateFrame("Button", nil, flyout.popup, "SecureActionButtonTemplate")
                    button:SetSize(size, size)
                    button:RegisterForClicks("AnyUp", "AnyDown")
                    local background = button:CreateTexture(nil, "BACKGROUND")
                    background:SetAllPoints(); background:SetTexture(MEDIA .. "SlotEmpty.tga")
                    local icon = button:CreateTexture(nil, "ARTWORK")
                    icon:SetPoint("TOPLEFT", 3, -3); icon:SetPoint("BOTTOMRIGHT", -3, 3)
                    icon:SetTexCoord(0.06, 0.94, 0.06, 0.94)
                    local rim = button:CreateTexture(nil, "OVERLAY")
                    rim:SetAllPoints(); rim:SetTexture(MEDIA .. "SlotFrame.tga")
                    local pushed = button:CreateTexture(nil, "ARTWORK", nil, 6)
                    pushed:SetAllPoints(icon); pushed:SetColorTexture(0, 0, 0, 0.42)
                    button:SetPushedTexture(pushed)
                    button.icon = icon
                    local cooldown = CreateFrame("Cooldown", nil, button, "CooldownFrameTemplate")
                    cooldown:SetAllPoints(icon)
                    cooldown:SetDrawEdge(false)
                    cooldown:SetHideCountdownNumbers(false)
                    cooldown:EnableMouse(false)
                    button.cooldown = cooldown
                    button:SetScript("OnEnter", function(self)
                        if GameTooltip and self.spellID then
                            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                            GameTooltip:SetSpellByID(self.spellID)
                            GameTooltip:Show()
                        end
                    end)
                    button:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
                    flyout.buttons[i] = button
                end
                local col, row = (i - 1) % columns, math.floor((i - 1) / columns)
                button:ClearAllPoints()
                button:SetPoint(flyout.upward and "BOTTOMLEFT" or "TOPLEFT", flyout.popup,
                    flyout.upward and "BOTTOMLEFT" or "TOPLEFT", col * (size + gap),
                    (flyout.upward and 1 or -1) * row * (size + gap))
                local texture = C_Spell and Safe.call(C_Spell.GetSpellTexture, id) or Safe.call(GetSpellTexture, id)
                if Safe.readable(texture) and texture then button.icon:SetTexture(texture) end
                button.spellID = id
                button:SetAttribute("type1", "spell")
                button:SetAttribute("spell1", id)
                button:Show()
            end
            for i = #spells + 1, #flyout.buttons do
                local button = flyout.buttons[i]
                button:SetAttribute("type1", nil); button:SetAttribute("spell1", nil)
                button.spellID = nil; button:Hide()
            end
            flyout.handle:SetAttribute("hasSpells", #spells > 0)
        end
        if flyout.upward then topFlyoutHeight = math.max(topFlyoutHeight, flyout.height or 0) end
    end
    frame.topFlyoutHeight = topFlyoutHeight
    if frame.imbueWarning then
        frame.imbueWarning:ClearAllPoints()
        frame.imbueWarning:SetPoint("BOTTOM", frame, "TOP", 0, math.max(30, topFlyoutHeight + 4))
        if type(frame.SetClampRectInsets) == "function" then
            pcall(frame.SetClampRectInsets, frame, -15, 15, math.max(50, topFlyoutHeight + 26), -32)
        end
    end
end

local function safeRefreshTotemFlyouts(frame)
    if not frame or not frame.totemFlyouts or Safe.inCombat() then return end
    local ok = pcall(refreshTotemFlyouts, frame)
    for _, flyout in ipairs(frame.totemFlyouts) do
        pcall(flyout.handle.EnableMouse, flyout.handle, ok)
        if not ok then pcall(flyout.popup.Hide, flyout.popup) end
    end
end

local function updateTotemTimers(frame)
    if not frame or not frame.totems then return end
    local now = Safe.call(GetTime)
    for _, slot in ipairs(frame.totems) do
        if slot.finish and Safe.finite(now) then
            local remaining = math.max(0, slot.finish - now)
            local value
            if remaining >= 3600 then value = math.ceil(remaining / 3600) .. "h"
            elseif remaining >= 60 then value = math.ceil(remaining / 60) .. "m"
            else value = math.ceil(remaining) .. "s" end
            slot.timer:SetText(value)
        else
            slot.timer:SetText("")
        end
    end
end

local function renderRestrictedTotem(slot, exists, icon, iconPlaceholder)
    local empty = iconPlaceholder and slot.glyph or slot.placeholder
    local other = iconPlaceholder and slot.placeholder or slot.glyph
    if not slot.masked or type(slot.icon.SetAlphaFromBoolean) ~= "function"
        or type(empty.SetAlphaFromBoolean) ~= "function" then return false end
    if Safe.readable(exists) and type(exists) ~= "boolean" then return false end
    if Safe.readable(icon) and type(icon) ~= "number" and type(icon) ~= "string" then return false end
    local ok, applied = pcall(slot.icon.SetTexture, slot.icon, icon)
    if not ok or (Safe.readable(applied) and applied == false) then return false end
    local iconOK = pcall(slot.icon.SetAlphaFromBoolean, slot.icon, exists, 1, 0)
    local labelOK = pcall(empty.SetAlphaFromBoolean, empty, exists, 0, 1)
    if not iconOK or not labelOK then return false end
    slot.finish = nil
    other:Hide()
    if iconPlaceholder then slot.glyph:SetVertexColor(1, 1, 1, 1) end
    slot.icon:Show()
    empty:Show()
    slot.rim:SetVertexColor(1, 1, 1, 1)
    slot.frame:Show()
    return true
end

local function updateTotems(frame)
    if not frame or not frame.totems then return end
    local class = Safe.playerClass()
    local isShaman = class == "SHAMAN"
    local available = isShaman and type(GetTotemInfo) == "function"
    local cfg = hudContext and hudContext.getConfig and hudContext.getConfig()
    local iconPlaceholder = cfg and cfg.totemPlaceholderStyle == "icon"
    for _, slot in ipairs(frame.totems) do
        local ok, exists, _, start, duration, icon
        if available then ok, exists, _, start, duration, icon = pcall(GetTotemInfo, slot.index) end
        local restricted = ok and (not Safe.readable(exists) or not Safe.readable(icon))
        if restricted and renderRestrictedTotem(slot, exists, icon, iconPlaceholder) then
            -- Client controls visibility via SetAlphaFromBoolean.
        elseif ok and Safe.readable(exists) and exists == true and Safe.readable(icon)
            and (type(icon) == "number" or type(icon) == "string") then
            slot.icon:SetAlpha(1); slot.placeholder:SetAlpha(1); slot.glyph:SetAlpha(1)
            if slot.masked then
                slot.icon:SetTexture(icon)
                slot.icon:Show()
                slot.glyph:Hide()
            else
                slot.icon:Hide()
                slot.glyph:SetVertexColor(slot.color[1], slot.color[2], slot.color[3], 1)
                slot.glyph:Show()
            end
            slot.placeholder:Hide()
            slot.rim:SetVertexColor(1, 1, 1, 1)
            if Safe.finite(start) and Safe.finite(duration) and duration > 0 then
                local finish = start + duration
                slot.finish = Safe.finite(finish) and finish or nil
            else
                slot.finish = nil
            end
            slot.frame:Show()
        else
            slot.icon:SetAlpha(1); slot.placeholder:SetAlpha(1); slot.glyph:SetAlpha(1)
            slot.finish = nil
            slot.icon:Hide()
            if isShaman then
                if iconPlaceholder then
                    slot.glyph:SetVertexColor(1, 1, 1, 1)
                    slot.glyph:Show(); slot.placeholder:Hide()
                else
                    slot.glyph:Hide(); slot.placeholder:Show()
                end
                slot.rim:SetVertexColor(0.8, 0.8, 0.8, 1)
                slot.frame:Show()
            else
                slot.glyph:Hide(); slot.placeholder:Hide()
                slot.frame:Hide()
            end
        end
    end
    updateTotemTimers(frame)
end

local function scheduleTotemRefresh(frame)
    if not frame or not frame.totems or not frame:IsShown() then return end
    if Safe.playerClass() ~= "SHAMAN" then return end
    updateTotems(frame)
    totemRetry = {frame = frame, elapsed = 0, next = 1}
end

local function isKnownTotemSpell(frame, spellID)
    if not frame or not frame.totemFlyouts or not Safe.finite(spellID) then return false end
    for _, flyout in ipairs(frame.totemFlyouts) do
        for _, button in ipairs(flyout.buttons) do
            if Safe.finite(button.spellID) and button.spellID == spellID then return true end
        end
    end
    return false
end

ClassPlugins.Register({
    id = "shamanTotems",
    class = "SHAMAN",
    title = "萨满图腾环与悬停施法",
    attach = function(hud, ctx)
        hudContext = ctx
        hud.totems = createTotemMonitor(hud.primary)
        local ready, flyouts = pcall(createTotemFlyouts, hud.primary)
        if ready then hud.totemFlyouts = flyouts end
        safeRefreshTotemFlyouts(hud)
        updateTotems(hud)
    end,
    onHUDStateChanged = function(hud)
        updateTotems(hud)
    end,
    onEvent = function(hud, event, unit, _, spellID)
        if event == "PLAYER_REGEN_ENABLED" then
            safeRefreshTotemFlyouts(hud)
            updateTotems(hud)
        elseif event == "UPDATE_SHAPESHIFT_FORM" then
            updateTotems(hud)
        elseif event == "SPELLS_CHANGED" or event == "UPDATE_MULTI_CAST_ACTIONBAR" then
            safeRefreshTotemFlyouts(hud)
        elseif event == "PLAYER_TOTEM_UPDATE" then
            scheduleTotemRefresh(hud)
        elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
            if Safe.readable(unit) and unit == "player" and isKnownTotemSpell(hud, spellID) then
                scheduleTotemRefresh(hud)
            end
        elseif event == "PLAYER_ENTERING_WORLD" or event == "ADDON_LOADED" then
            safeRefreshTotemFlyouts(hud)
            updateTotems(hud)
        elseif event == "PLAYER_TARGET_CHANGED" then
            updateTotems(hud)
        end
    end,
    onUpdate = function(hud, elapsed)
        if not hud:IsShown() then totemRetry = nil; return end
        local retry = totemRetry
        if not retry then return end
        if retry.frame ~= hud then totemRetry = nil; return end
        retry.elapsed = retry.elapsed + elapsed
        if retry.elapsed < totemRetryTimes[retry.next] then return end
        updateTotems(hud)
        repeat retry.next = retry.next + 1
        until not totemRetryTimes[retry.next] or retry.elapsed < totemRetryTimes[retry.next]
        if not totemRetryTimes[retry.next] then totemRetry = nil end
    end,
    onTimerTick = function(hud)
        updateTotemTimers(hud)
    end,
})

toolbox.refreshShamanTotems = updateTotems
