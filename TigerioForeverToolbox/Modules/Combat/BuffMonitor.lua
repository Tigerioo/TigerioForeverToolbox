-- Universal personal buff monitor for all classes.
-- Preserves conservative Forever (Interface 16001) secret-value checks and native AuraContainer combat rendering.
local _, toolbox = ...
local Safe = toolbox.Safe
local Events = toolbox.Events
local ClassInfo = toolbox.ClassInfo
local DB = toolbox.DB
local LayoutEdit = toolbox.LayoutEdit

local MEDIA = "Interface\\AddOns\\TigerioForeverToolbox\\Media\\HUD\\"
local MAX_WATCH = 6

local monitor
local attachedHUD
local unlocked = false
local dragging = false
local observedAuraIDs = {}
local durationFormatter

local function getDurationFormatter()
    if durationFormatter ~= nil then return durationFormatter or nil end
    durationFormatter = false
    if not C_StringUtil or type(C_StringUtil.CreateNumericRuleFormatter) ~= "function" then return nil end
    local rounding = Enum and Enum.NumericRuleFormatRounding or {}
    local ok, formatter = pcall(C_StringUtil.CreateNumericRuleFormatter)
    if not ok or not formatter then return nil end
    ok = pcall(formatter.SetBreakpoints, formatter, {
        {threshold = 0, format = ""},
        {threshold = 0.000001, step = 1, rounding = rounding.Up or 1, format = "%d"},
        {threshold = 60, step = 1, rounding = rounding.Up or 1, format = "%d:%02d",
            components = {{div = 60, step = 1, rounding = rounding.Down or 2},
                {mod = 60, step = 1, rounding = rounding.Down or 2}}},
        {threshold = 180.000001, format = ""},
    })
    if not ok then return nil end
    local checked, visible = pcall(formatter.FormatNumber, formatter, 180)
    local hiddenOK, hidden = pcall(formatter.FormatNumber, formatter, 181)
    if checked and visible == "3:00" and hiddenOK and hidden == "" then durationFormatter = formatter end
    return durationFormatter or nil
end

local function characterKey()
    local guid = Safe.playerGUID()
    if not guid then return nil, "角色数据暂不可用" end
    return guid
end

local function watchData(create)
    local guid, err = characterKey()
    if not guid then return nil, err end
    local db = DB.Ensure()
    if type(db) ~= "table" then return nil, "角色数据暂不可用" end
    local root = db.buffWatch
    if root == nil and not create then return {} end
    if type(root) ~= "table" or root.version ~= 2 or type(root.characters) ~= "table" then
        return nil, "增益监控数据不可用"
    end
    local list = root.characters[guid]
    if list == nil and not create then return {} end
    if list == nil then
        list = {enabled = true, displayMode = "always"}
        root.characters[guid] = list
    end
    if type(list) ~= "table" or #list > MAX_WATCH then return nil, "增益监控数据不可用" end
    for i = 1, #list do
        if not Safe.validID(list[i]) then return nil, "增益监控数据不可用" end
    end
    return list
end

local function generalAurasRestricted()
    if C_Secrets and type(C_Secrets.ShouldAurasBeSecret) == "function" then
        local restricted = Safe.call(C_Secrets.ShouldAurasBeSecret)
        if type(restricted) == "boolean" then return restricted end
        return nil
    end
    if type(InCombatLockdown) ~= "function" then return true end
    local ok, inCombat = pcall(InCombatLockdown)
    if not ok or not Safe.readable(inCombat) then return true end
    return inCombat ~= false and inCombat ~= nil
end

local function canQueryAura(identifier, generalRestricted)
    if C_Secrets and type(C_Secrets.ShouldSpellAuraBeSecret) == "function" then
        local restricted = Safe.call(C_Secrets.ShouldSpellAuraBeSecret, identifier)
        return type(restricted) == "boolean" and not restricted
    end
    return generalRestricted == false
end

-- true = present, false = definitely absent, nil = unavailable/unknown.
local function auraPresent(id, name)
    local generalRestricted = generalAurasRestricted()
    if not canQueryAura(id, generalRestricted) then return nil end
    if not C_UnitAuras or type(C_UnitAuras.GetPlayerAuraBySpellID) ~= "function" then return nil end
    local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, id)
    if not ok or not Safe.readable(aura) then return nil end
    if aura ~= nil then return true, aura end
    if not name or not canQueryAura(name, generalRestricted)
        or type(C_UnitAuras.GetAuraDataBySpellName) ~= "function" then return nil end
    local namedOK, named = pcall(C_UnitAuras.GetAuraDataBySpellName, "player", name, "HELPFUL")
    if not namedOK or not Safe.readable(named) then return nil end
    if named ~= nil then return true, named end
    if generalRestricted ~= false then
        if generalRestricted ~= true or type(UnitIsVisible) ~= "function" then return nil end
        local visible = Safe.call(UnitIsVisible, "player")
        if visible ~= true then return nil end
    end
    return false
end

-- Retain observed aura IDs outside combat and include all learned ranks sharing the localized name.
local function candidateIDs(id, name, aura)
    local ids = {[id] = true}
    local observed = observedAuraIDs[id] or {}
    local auraID = Safe.field(aura, "spellId")
    if Safe.validID(auraID) then observed[auraID] = true end
    observedAuraIDs[id] = observed
    for value in pairs(observed) do ids[value] = true end
    local book = C_SpellBook
    local bank = Enum and Enum.SpellBookSpellBank and Enum.SpellBookSpellBank.Player
    local spellType = Enum and Enum.SpellBookItemType and Enum.SpellBookItemType.Spell
    if name and type(book) == "table" and bank ~= nil and spellType ~= nil then
        local count = Safe.call(book.GetNumSpellBookSkillLines)
        if Safe.finite(count) and count >= 0 and count <= 200 then
            for lineIndex = 1, count do
                local line = Safe.call(book.GetSpellBookSkillLineInfo, lineIndex)
                local offset, amount = Safe.field(line, "itemIndexOffset"), Safe.field(line, "numSpellBookItems")
                if Safe.finite(offset) and offset >= 0 and Safe.finite(amount) and amount >= 0 and amount <= 1000 then
                    for index = offset + 1, offset + amount do
                        local item = Safe.call(book.GetSpellBookItemInfo, index, bank)
                        local itemID = Safe.field(item, "spellID")
                        if Safe.field(item, "name") == name and Safe.field(item, "itemType") == spellType
                            and Safe.field(item, "isOffSpec") == false and Safe.validID(itemID) then
                            ids[itemID] = true
                        end
                    end
                end
            end
        end
    end
    return ids
end

local function nativeSlot(tile, id, name, aura)
    if Safe.inCombat() then return tile.nativeID == id and tile.nativeReady == true end
    local ids = candidateIDs(id, name, aura)
    local sorted = {}
    for value in pairs(ids) do sorted[#sorted + 1] = value end
    table.sort(sorted)
    local signature = table.concat(sorted, ",")
    if tile.nativeReady then
        if tile.nativeID == id and tile.nativeSignature == signature then return true end
        local ok = pcall(tile.nativeContainer.SetAuraSlotCandidateFilters, tile.nativeContainer, "watch",
            {includeSpellIDs = ids})
        if ok then tile.nativeID, tile.nativeSignature = id, signature; return true end
        pcall(tile.nativeContainer.Hide, tile.nativeContainer)
        tile.nativeReady, tile.nativeID = false, nil
        return false
    end
    if tile.nativeAttempted then return false end
    tile.nativeAttempted = true
    if C_AddOns and type(C_AddOns.IsAddOnLoaded) == "function"
        and type(C_AddOns.LoadAddOn) == "function"
        and Safe.call(C_AddOns.IsAddOnLoaded, "Blizzard_AuraContainer") ~= true then
        pcall(C_AddOns.LoadAddOn, "Blizzard_AuraContainer")
    end
    local container
    local ok = pcall(function()
        local host = CreateFrame("Frame", nil, tile, "DisableUntrustedLayoutScriptsTemplate")
        host:SetAllPoints(tile)
        host:EnableMouse(false)
        container = CreateFrame("AuraContainer", nil, host, "CustomAuraContainerTemplate")
        container:SetPoint("TOPLEFT", host, "TOPLEFT")
        assert(type(container.AddAuraSlot) == "function" and type(container.SetAuraSlotCandidateFilters) == "function")
        local button = container:AddAuraSlot("watch", "HELPFUL", {
            candidateFilters = {includeSpellIDs = ids},
            initializeFrame = function(frame)
                frame:SetAllPoints(host)
                if type(frame.SetMouseClickEnabled) == "function" then frame:SetMouseClickEnabled(false) end
                if type(frame.EnableMouseMotion) == "function" then frame:EnableMouseMotion(false) end
                local image = frame:CreateTexture(nil, "ARTWORK")
                image:SetPoint("TOPLEFT", 3, -3); image:SetPoint("BOTTOMRIGHT", -3, 3)
                image:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                frame:SetIcon(image)
                local cooldown = CreateFrame("Cooldown", nil, frame, "CooldownFrameTemplate")
                cooldown:SetAllPoints(image); cooldown:EnableMouse(false)
                if type(cooldown.SetDrawSwipe) == "function" then cooldown:SetDrawSwipe(false) end
                if type(cooldown.SetDrawEdge) == "function" then cooldown:SetDrawEdge(false) end
                if type(cooldown.SetHideCountdownNumbers) == "function" then cooldown:SetHideCountdownNumbers(true) end
                frame:SetDurationCooldown(cooldown)
                local formatter = getDurationFormatter()
                if formatter and type(frame.SetDurationText) == "function" then
                    local duration = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
                    duration:SetPoint("BOTTOM", frame, "TOP", 0, 2)
                    duration:SetShadowColor(0, 0, 0, 1); duration:SetShadowOffset(1, -1)
                    if not pcall(frame.SetDurationText, frame, duration, {textFormatter = formatter}) then
                        duration:Hide()
                    end
                end
                local count = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
                count:SetPoint("CENTER")
                count:SetTextColor(1, 1, 1)
                count:SetShadowColor(0, 0, 0, 1); count:SetShadowOffset(1, -1)
                frame:SetApplicationCount(count, nil)
            end,
        })
        assert(button)
        container:SetUnit("player")
        container:SetEnabled(true)
        tile.nativeHost, tile.nativeContainer = host, container
    end)
    if not ok then
        if container then pcall(container.Hide, container) end
        return false
    end
    tile.nativeReady, tile.nativeID, tile.nativeSignature = true, id, signature
    return true
end

local function clearTime(tile)
    tile:SetScript("OnUpdate", nil)
    tile.expirationTime = nil
    tile.time:SetText("")
    local cooldown = tile.cooldown
    if not cooldown then return end
    if type(cooldown.Clear) == "function" then pcall(cooldown.Clear, cooldown)
    elseif type(cooldown.SetCooldown) == "function" then pcall(cooldown.SetCooldown, cooldown, 0, 0) end
    cooldown:Hide()
end

local function showTime(tile, aura)
    clearTime(tile)
    local duration, expires = Safe.field(aura, "duration"), Safe.field(aura, "expirationTime")
    if not Safe.finite(duration) or duration <= 0 or not Safe.finite(expires) or expires <= 0
        or type(GetTime) ~= "function" then return end
    tile.expirationTime = expires
    local elapsed = 1
    local function update(self, delta)
        elapsed = elapsed + delta
        if elapsed < 0.2 then return end
        elapsed = 0
        local now = Safe.call(GetTime)
        if not Safe.finite(now) then self.time:SetText(""); return end
        local remaining = self.expirationTime - now
        if remaining > 180 or remaining <= 0 then
            self.time:SetText("")
        else
            local seconds = math.ceil(remaining)
            if seconds >= 60 then self.time:SetText(string.format("%d:%02d", math.floor(seconds / 60), seconds % 60))
            else self.time:SetText(tostring(seconds)) end
        end
    end
    tile:SetScript("OnUpdate", update)
    update(tile, 0)
end

local function applyAnchor()
    if not monitor or Safe.inCombat() then return end
    local list = watchData(false)
    monitor:ClearAllPoints()
    if type(list) == "table" and Safe.finite(list.x) and Safe.finite(list.y) then
        monitor:SetPoint("CENTER", UIParent, "CENTER", list.x, list.y)
    elseif attachedHUD and attachedHUD.player and attachedHUD:IsShown() then
        monitor:SetPoint("BOTTOMLEFT", attachedHUD.player, "TOPLEFT", 0, 95)
    else
        monitor:SetPoint("CENTER", UIParent, "CENTER", 0, -145)
    end
end

local function refresh()
    if not monitor then return end
    local list = watchData(false)
    local isEnabled = not list or list.enabled ~= false
    local always = list and list.displayMode ~= "missing"
    local visible = 0

    if isEnabled then
        for _, id in ipairs(list or {}) do
            local name, icon = ClassInfo.spellInfo(id)
            local state, aura
            if name and generalAurasRestricted() == false then ClassInfo.isSpellLearned(id, name) end
            if name then state, aura = auraPresent(id, name) end
            if state == false and ClassInfo.isSpellLearned(id, name) ~= true then state = nil end
            if always or state == false then
                visible = visible + 1
                local tile = monitor.tiles[visible]
                local native = always and nativeSlot(tile, id, name, aura)
                if native then
                    if not Safe.inCombat() then
                        tile.nativeHost:Show()
                        clearTime(tile)
                        tile.icon:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark")
                        tile.icon:SetDesaturated(true)
                        tile.border:SetVertexColor(1, 1, 1, 1)
                        tile.status:SetText("")
                        tile:Show()
                    end
                else
                    if tile.nativeHost and not Safe.inCombat() then tile.nativeHost:Hide() end
                    clearTime(tile)
                    tile.icon:SetTexture(icon or "Interface\\Icons\\INV_Misc_QuestionMark")
                    if state == false then
                        tile.icon:SetDesaturated(true)
                        tile.border:SetVertexColor(1, 0.25, 0.16, 1)
                        tile.status:SetText("补")
                        tile.status:SetTextColor(1, 0.36, 0.25)
                    elseif state == true then
                        tile.icon:SetDesaturated(false)
                        tile.border:SetVertexColor(1, 1, 1, 1)
                        local stacks = Safe.field(aura, "applications")
                        tile.status:SetText(Safe.finite(stacks) and stacks >= 1 and tostring(stacks) or "")
                        tile.status:SetTextColor(1, 1, 1)
                        if always then showTime(tile, aura) end
                    else
                        tile.icon:SetDesaturated(false)
                        tile.border:SetVertexColor(0.55, 0.55, 0.55, 1)
                        tile.status:SetText("?")
                        tile.status:SetTextColor(0.85, 0.85, 0.85)
                    end
                    tile:Show()
                end
            end
        end
    end

    for index = visible + 1, #monitor.tiles do
        local tile = monitor.tiles[index]
        clearTime(tile)
        if tile.nativeHost and not Safe.inCombat() then tile.nativeHost:Hide() end
        tile:Hide()
    end

    if monitor.handle then
        if unlocked and isEnabled then monitor.handle:Show() else monitor.handle:Hide() end
    end
end

local function finishDrag()
    if not monitor then return end
    monitor:StopMovingOrSizing()
    dragging = false
    local x, y = monitor:GetCenter()
    local px, py = UIParent:GetCenter()
    if Safe.finite(x) and Safe.finite(y) and Safe.finite(px) and Safe.finite(py) then
        local list = watchData(true)
        if list then list.x, list.y = x - px, y - py end
    end
end

local function ensureMonitor()
    if monitor then return true end
    if not characterKey() then return false end
    local frame = CreateFrame("Frame", "TigerioForeverToolboxBuffMonitor", UIParent)
    frame:SetSize(286, 40)
    frame:SetMovable(true)
    frame:SetClampedToScreen(true)
    frame:EnableMouse(false)

    local handle = CreateFrame("Frame", nil, frame)
    handle:SetAllPoints()
    handle:EnableMouse(true)
    handle:RegisterForDrag("LeftButton")
    local hbg = handle:CreateTexture(nil, "BACKGROUND")
    hbg:SetAllPoints()
    hbg:SetColorTexture(0.14, 0.10, 0.06, 0.82)
    local hlabel = handle:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    hlabel:SetPoint("CENTER")
    hlabel:SetText("增益监控（拖动调整位置）")
    handle:SetScript("OnDragStart", function()
        if not Safe.inCombat() and unlocked then frame:StartMoving(); dragging = true end
    end)
    handle:SetScript("OnDragStop", function()
        if dragging then finishDrag() end
    end)
    handle:Hide()
    frame.handle = handle

    frame.tiles = {}
    for index = 1, MAX_WATCH do
        local tile = CreateFrame("Frame", nil, frame)
        tile:SetSize(40, 40)
        tile:SetPoint("LEFT", frame, "LEFT", (index - 1) * 46, 0)
        local icon = tile:CreateTexture(nil, "ARTWORK")
        icon:SetPoint("TOPLEFT", 3, -3); icon:SetPoint("BOTTOMRIGHT", -3, 3)
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        local border = tile:CreateTexture(nil, "OVERLAY")
        border:SetAllPoints(); border:SetTexture(MEDIA .. "SlotFrame.tga")
        local status = tile:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        status:SetPoint("CENTER")
        status:SetShadowColor(0, 0, 0, 1); status:SetShadowOffset(1, -1)
        local time = tile:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        time:SetPoint("BOTTOM", tile, "TOP", 0, 2)
        time:SetShadowColor(0, 0, 0, 1); time:SetShadowOffset(1, -1)
        tile.icon, tile.border, tile.status, tile.time = icon, border, status, time
        local ok, cd = pcall(CreateFrame, "Cooldown", nil, tile, "CooldownFrameTemplate")
        if ok and cd then
            cd:SetAllPoints(icon); cd:EnableMouse(false)
            if type(cd.SetDrawSwipe) == "function" then cd:SetDrawSwipe(false) end
            if type(cd.SetDrawEdge) == "function" then cd:SetDrawEdge(false) end
            if type(cd.SetHideCountdownNumbers) == "function" then cd:SetHideCountdownNumbers(false) end
            cd:Hide(); tile.cooldown = cd
        end
        tile:Hide()
        frame.tiles[index] = tile
    end
    monitor = frame
    applyAnchor()
    refresh()
    return true
end

-- Public API (universal names + legacy shaman aliases for backwards compatibility)
function toolbox.getBuffMonitorEnabled()
    local list, err = watchData(false)
    if not list then return nil, err end
    return list.enabled ~= false
end

function toolbox.setBuffMonitorEnabled(value)
    if Safe.inCombat() then return false, "战斗中无法调整" end
    if type(value) ~= "boolean" then return false, "设置无效" end
    local list, err = watchData(true)
    if not list then return false, err end
    list.enabled = value
    ensureMonitor()
    refresh()
    Events.Emit("BUFF_MONITOR_CHANGED")
    return true
end

function toolbox.getBuffDisplayMode()
    local list, err = watchData(false)
    if not list then return nil, err end
    return list.displayMode == "missing" and "missing" or "always"
end

function toolbox.setBuffDisplayMode(mode)
    if mode ~= "missing" and mode ~= "always" then return false, "设置无效" end
    local list, err = watchData(true)
    if not list then return false, err end
    list.displayMode = mode
    ensureMonitor()
    refresh()
    Events.Emit("BUFF_MONITOR_CHANGED")
    return true
end

function toolbox.getBuffWatchList()
    local list, err = watchData(false)
    if not list then return nil, err end
    local result = {}
    for i, id in ipairs(list) do result[i] = id end
    return result
end

function toolbox.addBuffWatch(id)
    if not Safe.validID(id) then return false, "法术 ID 无效" end
    if not ClassInfo.spellInfo(id) then return false, "未找到法术，请确认 ID" end
    local list, err = watchData(true)
    if not list then return false, err end
    for _, existing in ipairs(list) do if existing == id then return false, "已添加" end end
    if #list >= MAX_WATCH then return false, "最多监控 6 个增益" end
    list[#list + 1] = id
    ensureMonitor()
    refresh()
    Events.Emit("BUFF_MONITOR_CHANGED")
    return true
end

function toolbox.removeBuffWatch(id)
    if not Safe.validID(id) then return false, "法术 ID 无效" end
    local list, err = watchData(false)
    if not list then return false, err end
    for index, existing in ipairs(list) do
        if existing == id then
            table.remove(list, index)
            refresh()
            Events.Emit("BUFF_MONITOR_CHANGED")
            return true
        end
    end
    return false, "未找到监控项"
end

function toolbox.setBuffMonitorUnlocked(value)
    if Safe.inCombat() then return false, "战斗中无法移动增益监控" end
    if type(value) ~= "boolean" then return false, "设置无效" end
    ensureMonitor()
    if not value and dragging then finishDrag() end
    unlocked = value
    refresh()
    return true
end

function toolbox.resetBuffMonitorPosition()
    if Safe.inCombat() then return false, "战斗中无法复位" end
    local list = watchData(false)
    if type(list) == "table" then list.x, list.y = nil, nil end
    applyAnchor()
    return true
end

function toolbox.attachBuffMonitor(hud)
    attachedHUD = hud
    if not ensureMonitor() then return false end
    applyAnchor()
    if hud and type(hud.HookScript) == "function" and not hud.tftBuffMonitorHooked then
        hud.tftBuffMonitorHooked = true
        pcall(hud.HookScript, hud, "OnShow", function() Events.RunOutOfCombat("BuffMonitor.Anchor", applyAnchor) end)
        pcall(hud.HookScript, hud, "OnHide", function() Events.RunOutOfCombat("BuffMonitor.Anchor", applyAnchor) end)
    end
    refresh()
    return true
end

-- Legacy aliases so any external caller keeps working seamlessly.
toolbox.getShamanBuffDisplayMode = toolbox.getBuffDisplayMode
toolbox.setShamanBuffDisplayMode = toolbox.setBuffDisplayMode
toolbox.getShamanBuffWatchList   = toolbox.getBuffWatchList
toolbox.addShamanBuffWatch       = toolbox.addBuffWatch
toolbox.removeShamanBuffWatch    = toolbox.removeBuffWatch
toolbox.attachShamanBuffMonitor  = toolbox.attachBuffMonitor

LayoutEdit.Register("buffMonitor", {
    title = "增益监控",
    isEnabled = function() return toolbox.getBuffMonitorEnabled() == true end,
    isUnlocked = function() return unlocked end,
    setUnlocked = toolbox.setBuffMonitorUnlocked,
    reset = toolbox.resetBuffMonitorPosition,
})

local function onAuraEvent(event, unit)
    if event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD" then
        ensureMonitor()
        applyAnchor()
        refresh()
        return
    end
    if event == "UNIT_AURA" and (not Safe.readable(unit) or unit ~= "player") then return end
    refresh()
end

for _, ev in ipairs({"PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "UNIT_AURA", "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED", "SPELLS_CHANGED"}) do
    Events.RegisterEvent("BuffMonitor", ev, onAuraEvent)
end
