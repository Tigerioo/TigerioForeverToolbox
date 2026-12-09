-- Tent & Rested XP Monitor for WoW: Forever (Interface 16001).
-- Tracks rested XP pool (GetXPExhaustion / UnitXPMax), verified 1.60.1 camp/tent auras
-- ("强化休息" 1227491/1229451, "温馨营火" 1229739, "露营增益" 1229741, "营火在附近" 1283391),
-- and self tent toy/item cooldowns (288185 / 1325145 / 279978) to remind when to eat tent.
local _, toolbox = ...
local Safe = toolbox.Safe
local Events = toolbox.Events
local DB = toolbox.DB
local Theme = toolbox.Theme

local TentMonitor = {}
toolbox.TentMonitor = TentMonitor

-- Verified WoW: Forever (1.60.1) IDs & keywords
local REST_CD_IDS       = {1227491, 1229451}
local REST_CD_WORDS     = {"强化休息", "boosted rest"}
local SITTING_IDS       = {1229739}
local SITTING_WORDS     = {"温馨营火", "正在休息"}
local CAMP_BUFF_IDS     = {1229741}
local CAMP_BUFF_WORDS   = {"露营增益"}
local CAMPFIRE_IDS      = {1283391, 7353}
local CAMPFIRE_WORDS    = {"营火在附近", "舒适的火焰", "cozy fire"}
local SLEEPBAG_BUFF_IDS = {429959}
local SLEEPBAG_WORDS    = {"睡袋", "舒适睡袋", "充分睡眠"}
local FOOD_BUFF_WORDS   = {"进食充分", "well fed"}

local SENIOR_TENT_ITEM_ID  = 288185
local SENIOR_TENT_SPELL_ID = 1325145
local LW_TENT_ITEMS = {
    {id = 279978, name = "营地帐篷"},
    {id = 279941, name = "制革架"},
    {id = 279945, name = "缝纫机"},
}
local SLEEPING_BAG_ITEM_ID = 211527
local FALLBACK_ICON = "Interface\\Icons\\Spell_Fire_Fire"

-- Runtime state
local banner
local loggedIn = false
local readyAfter = 0
local lastState = "INIT"
local alertedInCycle = false
local pendingCombatAlert = false
local snoozeUntil = 0
local dismissedInCycle = false
local previewUntil = 0
local lastSnapshot = nil
local lastMissingExtrasCount = 0
local dragging = false

local function nowSec()
    return Safe.call(GetTime) or 0
end

local function formatDuration(seconds)
    if not Safe.finite(seconds) or seconds <= 0 then return "0秒" end
    local s = math.floor(seconds + 0.5)
    local h = math.floor(s / 3600)
    local m = math.floor((s % 3600) / 60)
    local r = s % 60
    if h > 0 then return string.format("%d小时%02d分", h, m) end
    if m > 0 then return string.format("%d分%02d秒", m, r) end
    return string.format("%d秒", r)
end

local function formatShortDuration(seconds)
    if not Safe.finite(seconds) or seconds <= 0 then return "就绪" end
    local s = math.ceil(seconds)
    if s >= 3600 then return string.format("%dh%02dm", math.floor(s / 3600), math.floor((s % 3600) / 60)) end
    if s >= 60 then return string.format("%d分", math.ceil(s / 60)) end
    return string.format("%d秒", s)
end

local function getOpt(key, fallback)
    return DB.Get("tent", key, fallback)
end

local function setOpt(key, value)
    DB.Set("tent", key, value)
end

local function getTentIcon()
    if C_Item and type(C_Item.GetItemIconByID) == "function" then
        local icon = Safe.call(C_Item.GetItemIconByID, SENIOR_TENT_ITEM_ID)
        if (type(icon) == "number" and icon > 0) or (type(icon) == "string" and icon ~= "") then
            return icon
        end
    end
    return FALLBACK_ICON
end

-- Conservative level & XP cap check
local function isMaxOrLockedLevel()
    if type(IsXPUserDisabled) == "function" and Safe.call(IsXPUserDisabled) == true then
        return true, "已锁定经验"
    end
    local level = Safe.call(UnitLevel, "player")
    if not Safe.finite(level) or level <= 0 then return false, nil end
    local cap = Safe.call(GameRulesUtil and GameRulesUtil.GetEffectiveMaxLevelForPlayer)
    if not Safe.finite(cap) or cap <= 0 then
        cap = Safe.call(GetMaxPlayerLevel)
    end
    if Safe.finite(cap) and cap > 0 and level >= cap then
        return true, "已满级 (" .. tostring(level) .. ")"
    end
    return false, nil
end

-- Reads current rested XP pool conservatively. Returns nil when client data is unreadable.
local function readRestedXP()
    if type(UnitXPMax) ~= "function" or type(GetXPExhaustion) ~= "function" then return nil end
    local maxXP = Safe.call(UnitXPMax, "player")
    if not Safe.finite(maxXP) or maxXP <= 0 then return nil end
    local ok, exhausted = pcall(GetXPExhaustion)
    if not ok or not Safe.readable(exhausted) then return nil end
    if exhausted == nil then exhausted = 0 end
    if not Safe.finite(exhausted) or exhausted < 0 then return nil end
    local pct = (exhausted / maxXP) * 100
    return {
        rested = exhausted,
        maxXP = maxXP,
        pct = pct,
    }
end

local function generalAurasRestricted()
    if C_Secrets and type(C_Secrets.ShouldAurasBeSecret) == "function" then
        local restricted = Safe.call(C_Secrets.ShouldAurasBeSecret)
        if type(restricted) == "boolean" then return restricted end
        return true
    end
    return Safe.inCombat()
end

local function canQuerySpellAura(id, generalRestricted)
    if C_Secrets and type(C_Secrets.ShouldSpellAuraBeSecret) == "function" then
        local restricted = Safe.call(C_Secrets.ShouldSpellAuraBeSecret, id)
        return type(restricted) == "boolean" and not restricted
    end
    return generalRestricted == false
end

local function matchesWords(name, words)
    if type(name) ~= "string" or name == "" then return false end
    local lower = name:lower()
    for i = 1, #words do
        if lower:find(words[i]:lower(), 1, true) then return true end
    end
    return false
end

local function matchesID(id, idList)
    if not Safe.validID(id) then return false end
    for i = 1, #idList do
        if idList[i] == id then return true end
    end
    return false
end

local function extractAuraInfo(raw)
    if not Safe.tableOK(raw) then return nil end
    local name = Safe.text(Safe.field(raw, "name"))
    local spellId = Safe.field(raw, "spellId")
    local duration = Safe.field(raw, "duration")
    local expires = Safe.field(raw, "expirationTime")
    local rem = 0
    local now = nowSec()
    if Safe.finite(expires) and expires > now then
        rem = expires - now
    end
    return {
        name = name,
        spellId = Safe.validID(spellId) and spellId or 0,
        duration = Safe.finite(duration) and duration or 0,
        expirationTime = Safe.finite(expires) and expires or 0,
        remaining = rem,
    }
end

-- Scans player's tent-related auras across both HELPFUL and HARMFUL with secret-value safety.
local function scanPlayerTentAuras()
    local restricted = generalAurasRestricted()
    local result = {
        restCD = nil,
        sitting = nil,
        campBuff = nil,
        campfire = nil,
        sleepBag = nil,
        foodBuff = nil,
        restricted = false,
    }

    local function classify(info)
        if not info then return end
        if not result.restCD and (matchesID(info.spellId, REST_CD_IDS) or matchesWords(info.name, REST_CD_WORDS)) then
            result.restCD = info
        end
        if not result.sitting and (matchesID(info.spellId, SITTING_IDS) or matchesWords(info.name, SITTING_WORDS)) then
            result.sitting = info
        end
        if not result.campBuff and (matchesID(info.spellId, CAMP_BUFF_IDS) or matchesWords(info.name, CAMP_BUFF_WORDS)) then
            result.campBuff = info
        end
        if not result.campfire and not matchesWords(info.name, SITTING_WORDS)
            and (matchesID(info.spellId, CAMPFIRE_IDS) or matchesWords(info.name, CAMPFIRE_WORDS)) then
            result.campfire = info
        end
        if not result.sleepBag and (matchesID(info.spellId, SLEEPBAG_BUFF_IDS) or matchesWords(info.name, SLEEPBAG_WORDS)) then
            result.sleepBag = info
        end
        if not result.foodBuff and matchesWords(info.name, FOOD_BUFF_WORDS) then
            result.foodBuff = info
        end
    end

    -- 1. Broad index scan when unrestricted
    if not restricted and C_UnitAuras and type(C_UnitAuras.GetAuraDataByIndex) == "function" then
        for _, filter in ipairs({"HELPFUL", "HARMFUL"}) do
            for i = 1, 60 do
                local ok, raw = pcall(C_UnitAuras.GetAuraDataByIndex, "player", i, filter)
                if not ok then break end
                if raw == nil then break end
                if Safe.readable(raw) then
                    classify(extractAuraInfo(raw))
                end
            end
        end
    end

    -- 2. Direct per-spell lookup (works even when general auras are secret if spell is whitelisted)
    if C_UnitAuras and type(C_UnitAuras.GetPlayerAuraBySpellID) == "function" then
        local function queryIDs(ids, key, critical)
            if result[key] then return end
            for _, id in ipairs(ids) do
                if canQuerySpellAura(id, restricted) then
                    local ok, raw = pcall(C_UnitAuras.GetPlayerAuraBySpellID, id)
                    if not ok or not Safe.readable(raw) then
                        if critical then result.restricted = true end
                    elseif raw ~= nil then
                        result[key] = extractAuraInfo(raw)
                        return
                    end
                elseif critical then
                    result.restricted = true
                end
            end
        end
        queryIDs(REST_CD_IDS, "restCD", true)
        queryIDs(SITTING_IDS, "sitting", false)
        queryIDs(CAMP_BUFF_IDS, "campBuff", false)
        queryIDs(CAMPFIRE_IDS, "campfire", false)
        queryIDs(SLEEPBAG_BUFF_IDS, "sleepBag", false)
    elseif restricted then
        result.restricted = true
    end

    return result
end

local function readCooldownRemaining(startTime, duration)
    if not Safe.finite(startTime) or not Safe.finite(duration) or startTime <= 0 or duration <= 1.5 then
        return 0
    end
    local now = nowSec()
    if not Safe.finite(now) then return 0 end
    return math.max(0, (startTime + duration) - now)
end

local function getItemCooldownRem(itemID)
    local fn = (C_Item and C_Item.GetItemCooldown) or GetItemCooldown
    if type(fn) ~= "function" then return 0 end
    local ok, st, dur = pcall(fn, itemID)
    if not ok then return 0 end
    return readCooldownRemaining(st, dur)
end

local function getSpellCooldownRem(spellID)
    if C_Spell and type(C_Spell.GetSpellCooldown) == "function" then
        local cd = Safe.call(C_Spell.GetSpellCooldown, spellID)
        if Safe.tableOK(cd) then
            return readCooldownRemaining(Safe.field(cd, "startTime"), Safe.field(cd, "duration"))
        end
    end
    if type(GetSpellCooldown) == "function" then
        local ok, st, dur = pcall(GetSpellCooldown, spellID)
        if ok then return readCooldownRemaining(st, dur) end
    end
    return 0
end

local function getItemCountSafe(itemID)
    local fn = (C_Item and C_Item.GetItemCount) or GetItemCount
    if type(fn) ~= "function" then return 0 end
    local n = Safe.call(fn, itemID)
    return Safe.finite(n) and n or 0
end

-- Reads owned tent toys / bags items cooldowns (informational helper)
local function scanSelfTentItems()
    local info = {
        hasSenior = false,
        seniorRem = 0,
        lwName = nil,
        lwCount = 0,
        lwRem = 0,
        hasBag = false,
        bagRem = 0,
    }

    if type(PlayerHasToy) == "function" and Safe.call(PlayerHasToy, SENIOR_TENT_ITEM_ID) == true then
        info.hasSenior = true
    end
    local r1 = getItemCooldownRem(SENIOR_TENT_ITEM_ID)
    local r2 = getSpellCooldownRem(SENIOR_TENT_SPELL_ID)
    info.seniorRem = math.max(r1, r2)
    if info.seniorRem > 0 then info.hasSenior = true end

    for _, item in ipairs(LW_TENT_ITEMS) do
        local cnt = getItemCountSafe(item.id)
        local rem = getItemCooldownRem(item.id)
        if cnt > 0 or rem > 0 then
            info.lwName = item.name
            info.lwCount = cnt
            info.lwRem = math.max(info.lwRem, rem)
            break
        end
    end

    local bagCnt = getItemCountSafe(SLEEPING_BAG_ITEM_ID)
    local bagRem = getItemCooldownRem(SLEEPING_BAG_ITEM_ID)
    if bagCnt > 0 or bagRem > 0 then
        info.hasBag = true
        info.bagRem = bagRem
    end

    return info
end

local function effectiveThresholdPct(tentCapPct, remindThreshold)
    if remindThreshold == "cap" then return tentCapPct end
    local num = tonumber(remindThreshold)
    if not num or num <= 0 then return 0.5 end
    return math.min(num, tentCapPct)
end

local function computeSnapshot()
    local enabled = getOpt("enabled", true) ~= false
    local tentCapPct = getOpt("tentCapPct", 20)
    if tentCapPct ~= 5 and tentCapPct ~= 20 then tentCapPct = 20 end
    local remindThreshold = getOpt("remindThreshold", 0)
    local displayMode = getOpt("displayMode", "remind")
    local thresholdPct = effectiveThresholdPct(tentCapPct, remindThreshold)

    local xp = readRestedXP()
    local auras = scanPlayerTentAuras()
    local items = scanSelfTentItems()
    local maxLvl, maxReason = isMaxOrLockedLevel()
    local now = nowSec()
    local snoozed = snoozeUntil > now
    local previewing = previewUntil > now

    local state, headline, subline, accent

    if not enabled then
        state = "DISABLED"
        headline = "帐篷监控已关闭"
        subline = "可在设置中重新启用"
        accent = {0.65, 0.62, 0.56}
    elseif maxLvl then
        state = "MAX_LEVEL"
        headline = maxReason or "已满级"
        subline = "当前角色无需吃帐篷"
        accent = {0.65, 0.62, 0.56}
    elseif auras.sitting then
        state = "SITTING"
        local pctText = xp and string.format("%.1f%%", xp.pct) or "—"
        headline = string.format("正在吃帐篷 · 双倍 %s / %d%%", pctText, tentCapPct)
        subline = auras.sitting.remaining > 0
            and ("温馨营火剩 " .. formatDuration(auras.sitting.remaining) .. " · 保持坐下")
            or "保持坐下等待补满双倍经验"
        accent = {0.28, 0.85, 0.48}
    elseif auras.restCD then
        state = "COOLDOWN"
        local remStr = auras.restCD.remaining > 0 and formatShortDuration(auras.restCD.remaining) or "冷却中"
        headline = "强化休息冷却 · " .. remStr
        local pctText = xp and string.format("双倍 %.1f%%", xp.pct) or "双倍未知"
        subline = pctText .. (auras.campBuff and " · 已享露营增益" or " · 冷却结束自动提醒")
        accent = {0.72, 0.68, 0.58}
    elseif auras.restricted or not xp then
        state = "UNKNOWN"
        headline = "帐篷状态暂不可读"
        subline = Safe.inCombat() and "战斗中光环受限，脱战后自动刷新" or "等待客户端返回经验数据"
        accent = {0.68, 0.66, 0.60}
    elseif xp.pct >= tentCapPct then
        state = "RESTED_ENOUGH"
        headline = string.format("双倍充足 · %.1f%%", xp.pct)
        subline = string.format("已达 %d%% 帐篷上限，暂无需吃帐篷", tentCapPct)
        accent = {0.38, 0.78, 1.0}
    elseif xp.pct < thresholdPct then
        state = "READY_TO_EAT"
        if auras.campfire then
            headline = "营火已就绪 · 坐下吃帐篷！"
        else
            headline = "该吃帐篷了！"
        end
        local selfHint
        if items.hasSenior then
            selfHint = items.seniorRem <= 0 and "自有资深帐篷就绪" or ("自有玩具冷 " .. formatShortDuration(items.seniorRem))
        elseif items.lwName then
            selfHint = items.lwRem <= 0 and ("自有" .. items.lwName .. "就绪") or ("自有帐篷冷 " .. formatShortDuration(items.lwRem))
        else
            selfHint = "可寻营地蹭帐篷"
        end
        subline = string.format("双倍仅剩 %.1f%% · %s", xp.pct, selfHint)
        accent = {1.0, 0.78, 0.20}
    else
        state = "RESTED_ENOUGH"
        headline = string.format("双倍剩余 %.1f%%", xp.pct)
        subline = string.format("低于 %s%% 时提醒吃帐篷", tostring(remindThreshold == 0 and 0 or thresholdPct))
        accent = {0.48, 0.80, 0.96}
    end

    local watchSleepBag = getOpt("watchSleepBag", false) == true
    local watchFoodBuff = getOpt("watchFoodBuff", false) == true
    local missingExtras = {}
    if enabled and not maxLvl and not auras.restricted then
        if watchSleepBag and not auras.sleepBag then missingExtras[#missingExtras + 1] = "睡袋(+3%)" end
        if watchFoodBuff and not auras.foodBuff then missingExtras[#missingExtras + 1] = "食物(+5%)" end
    end

    if #missingExtras > 0 and state ~= "DISABLED" and state ~= "MAX_LEVEL" and state ~= "SITTING" then
        subline = subline .. " · 缺:" .. table.concat(missingExtras, "/")
    end

    return {
        enabled = enabled,
        state = state,
        headline = headline,
        subline = subline,
        accent = accent,
        tentCapPct = tentCapPct,
        remindThreshold = remindThreshold,
        thresholdPct = thresholdPct,
        displayMode = displayMode,
        watchSleepBag = watchSleepBag,
        watchFoodBuff = watchFoodBuff,
        missingExtras = missingExtras,
        xp = xp,
        auras = auras,
        items = items,
        snoozed = snoozed,
        snoozeRemaining = snoozed and math.max(0, snoozeUntil - now) or 0,
        dismissed = dismissedInCycle,
        previewing = previewing,
    }
end

local function playAlertSound()
    if getOpt("soundAlert", true) == false then return end
    if type(PlaySound) ~= "function" then return end
    local soundID = (SOUNDKIT and (SOUNDKIT.RAID_WARNING or SOUNDKIT.IG_QUEST_LIST_COMPLETE or SOUNDKIT.READY_CHECK)) or 8959
    pcall(PlaySound, soundID, "Master")
end

local function emitChatAlert(msg)
    if getOpt("chatAlert", true) == false then return end
    if DEFAULT_CHAT_FRAME and type(DEFAULT_CHAT_FRAME.AddMessage) == "function" then
        DEFAULT_CHAT_FRAME:AddMessage("|cffffd100[帐篷监控]|r " .. msg)
    elseif type(print) == "function" then
        print("|cffffd100[帐篷监控]|r " .. msg)
    end
end

local function applyBannerPosition()
    if not banner or Safe.inCombat() then return end
    local x, y = getOpt("x", nil), getOpt("y", nil)
    banner:ClearAllPoints()
    if Safe.finite(x) and Safe.finite(y) then
        banner:SetPoint("CENTER", UIParent, "CENTER", x, y)
    else
        banner:SetPoint("TOP", UIParent, "TOP", 0, -138)
    end
end

local function finishDrag()
    if not banner then return end
    banner:StopMovingOrSizing()
    dragging = false
    local x, y = banner:GetCenter()
    local px, py = UIParent:GetCenter()
    if Safe.finite(x) and Safe.finite(y) and Safe.finite(px) and Safe.finite(py) then
        setOpt("x", math.floor(x - px + 0.5))
        setOpt("y", math.floor(y - py + 0.5))
    end
end

local function ensureBanner()
    if banner then return banner end
    Theme.SyncFromTigerUI()

    local f = CreateFrame("Frame", "TigerioForeverToolboxTentHUD", UIParent)
    f:SetSize(272, 48)
    f:SetFrameStrata("MEDIUM")
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(self)
        if not Safe.inCombat() then self:StartMoving(); dragging = true end
    end)
    f:SetScript("OnDragStop", function()
        if dragging then finishDrag() end
    end)

    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.11, 0.085, 0.062, 0.94)
    f.bg = bg

    local topLine = f:CreateTexture(nil, "BORDER")
    topLine:SetPoint("TOPLEFT"); topLine:SetPoint("TOPRIGHT"); topLine:SetHeight(2)
    topLine:SetColorTexture(1.0, 0.78, 0.20, 0.95)
    f.topLine = topLine

    local bottomLine = f:CreateTexture(nil, "BORDER")
    bottomLine:SetPoint("BOTTOMLEFT"); bottomLine:SetPoint("BOTTOMRIGHT"); bottomLine:SetHeight(1)
    bottomLine:SetColorTexture(0.62, 0.47, 0.22, 0.72)

    local leftLine = f:CreateTexture(nil, "BORDER")
    leftLine:SetPoint("TOPLEFT"); leftLine:SetPoint("BOTTOMLEFT"); leftLine:SetWidth(1)
    leftLine:SetColorTexture(0.62, 0.47, 0.22, 0.72)

    local rightLine = f:CreateTexture(nil, "BORDER")
    rightLine:SetPoint("TOPRIGHT"); rightLine:SetPoint("BOTTOMRIGHT"); rightLine:SetWidth(1)
    rightLine:SetColorTexture(0.62, 0.47, 0.22, 0.72)

    local icon = f:CreateTexture(nil, "ARTWORK")
    icon:SetSize(32, 32)
    icon:SetPoint("LEFT", 9, 0)
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    icon:SetTexture(getTentIcon())
    f.icon = icon

    local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    title:SetPoint("TOPLEFT", 48, -8)
    title:SetWidth(174)
    title:SetJustifyH("LEFT")
    title:SetShadowColor(0, 0, 0, 1); title:SetShadowOffset(1, -1)
    f.title = title

    local sub = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    sub:SetPoint("TOPLEFT", 48, -26)
    sub:SetWidth(214)
    sub:SetJustifyH("LEFT")
    sub:SetTextColor(0.84, 0.80, 0.72)
    f.sub = sub

    -- Quick snooze (10m) & dismiss buttons shown only in alert state
    local function smallBtn(rightOffset, width, text, onClick)
        local b = CreateFrame("Button", nil, f)
        b:SetSize(width, 16)
        b:SetPoint("TOPRIGHT", rightOffset, -5)
        local bbg = b:CreateTexture(nil, "BACKGROUND")
        bbg:SetAllPoints(); bbg:SetColorTexture(0.20, 0.15, 0.10, 0.92)
        local hl = b:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints(); hl:SetColorTexture(0.95, 0.75, 0.25, 0.28)
        local cap = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        cap:SetPoint("CENTER"); cap:SetText(text)
        b:SetScript("OnClick", onClick)
        return b
    end

    f.closeBtn = smallBtn(-6, 18, "×", function()
        toolbox.dismissTentMonitor()
    end)
    f.snoozeBtn = smallBtn(-27, 30, "10m", function()
        toolbox.snoozeTentMonitor(600)
    end)

    f:SetScript("OnMouseUp", function(_, button)
        if button == "RightButton" then
            if toolbox.Shell and type(toolbox.Shell.Open) == "function" then
                toolbox.Shell.Open("tent")
            end
        end
    end)

    f:SetScript("OnEnter", function(self)
        if not GameTooltip or not lastSnapshot then return end
        local snap = lastSnapshot
        GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText("帐篷与休息经验监控", 1, 0.82, 0)
        if snap.xp then
            GameTooltip:AddLine(string.format("双倍休息经验：%.1f%%（%d / %d）",
                snap.xp.pct, math.floor(snap.xp.rested), math.floor(snap.xp.maxXP)), 0.45, 0.85, 1)
        else
            GameTooltip:AddLine("双倍休息经验：未知", 0.7, 0.7, 0.7)
        end
        if snap.auras.restCD then
            local rem = snap.auras.restCD.remaining > 0 and formatDuration(snap.auras.restCD.remaining) or "冷却中"
            GameTooltip:AddLine("强化休息冷却：" .. rem, 1, 0.78, 0.3)
        else
            GameTooltip:AddLine("强化休息冷却：已就绪（可吃帐篷）", 0.3, 0.9, 0.5)
        end
        if snap.auras.campBuff then
            local rem = snap.auras.campBuff.remaining > 0 and formatDuration(snap.auras.campBuff.remaining) or "生效中"
            GameTooltip:AddLine("露营增益：" .. rem, 0.45, 0.9, 0.55)
        end
        if snap.items.hasSenior then
            GameTooltip:AddLine("资深探险帐篷：" .. (snap.items.seniorRem <= 0 and "已就绪" or ("冷却 " .. formatDuration(snap.items.seniorRem))), 0.9, 0.86, 0.75)
        elseif snap.items.lwName then
            GameTooltip:AddLine(snap.items.lwName .. "：" .. (snap.items.lwRem <= 0 and "已就绪" or ("冷却 " .. formatDuration(snap.items.lwRem))), 0.9, 0.86, 0.75)
        end
        GameTooltip:AddLine("左键拖动位置 · 右键打开帐篷设置", 0.68, 0.64, 0.56)
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)

    banner = f
    applyBannerPosition()
    f:Hide()
    return f
end

local function updateBannerVisuals(snap)
    local hideInCombat = getOpt("hideInCombat", true) ~= false
    local inCombat = Safe.inCombat()
    local shouldShow = false

    if snap.previewing then
        shouldShow = true
    elseif snap.enabled and snap.state ~= "MAX_LEVEL" and snap.state ~= "DISABLED" then
        if hideInCombat and inCombat then
            shouldShow = false
        elseif snap.state == "SITTING" then
            shouldShow = true
        elseif snap.state == "READY_TO_EAT" or (snap.missingExtras and #snap.missingExtras > 0) then
            shouldShow = (not snap.snoozed) and (not snap.dismissed)
        elseif snap.displayMode == "always" then
            shouldShow = true
        end
    end

    if not shouldShow then
        if banner then banner:Hide() end
        return
    end

    local f = ensureBanner()
    local showHeadline = snap.headline
    local showSubline = snap.subline
    local accent = snap.accent
    local isAlerting = (snap.state == "READY_TO_EAT" or (snap.missingExtras and #snap.missingExtras > 0))
    local showControls = (isAlerting and not snap.snoozed and not snap.dismissed)

    if snap.previewing and snap.state ~= "READY_TO_EAT" then
        showHeadline = "该吃帐篷了！（预览）"
        showSubline = string.format("双倍仅剩 0.0%% · 目标上限 %d%% · 左键可拖动", snap.tentCapPct)
        accent = {1.0, 0.78, 0.20}
        showControls = true
    end

    f.icon:SetTexture(getTentIcon())
    f.topLine:SetColorTexture(accent[1], accent[2], accent[3], 0.95)
    f.title:SetTextColor(accent[1], accent[2], accent[3])
    f.title:SetText(showHeadline)
    f.sub:SetText(showSubline)
    if showControls then
        f.snoozeBtn:Show()
        f.closeBtn:Show()
    else
        f.snoozeBtn:Hide()
        f.closeBtn:Hide()
    end
    f:Show()
end

local function triggerReadyAlert(snap)
    if snap.snoozed or snap.dismissed then return end
    if getOpt("hideInCombat", true) ~= false and Safe.inCombat() then
        pendingCombatAlert = true
        return
    end
    alertedInCycle = true
    pendingCombatAlert = false
    playAlertSound()
    local pctText = snap.xp and string.format("%.1f%%", snap.xp.pct) or "较低"
    emitChatAlert(string.format("双倍休息经验仅剩 |cff5ed0ff%s|r 且「强化休息」已就绪，|cffffd100该吃帐篷了！|r（输入 /tft tent 查看详情）", pctText))
end

local function evaluate()
    local snap = computeSnapshot()
    local prev = lastState
    lastSnapshot = snap

    -- Reset cycle mutes on sitting or on state transition into COOLDOWN / RESTED_ENOUGH,
    -- or when all watched extra buffs have been replenished.
    local missingCount = snap.missingExtras and #snap.missingExtras or 0
    if snap.state == "SITTING" then
        snoozeUntil = 0
        dismissedInCycle = false
        alertedInCycle = false
        pendingCombatAlert = false
    elseif snap.state == "COOLDOWN" or snap.state == "RESTED_ENOUGH" then
        if prev == "SITTING" then
            local pctText = snap.xp and string.format("%.1f%%", snap.xp.pct) or ""
            emitChatAlert("|cff45d07e吃帐篷完成！|r" .. (pctText ~= "" and ("当前双倍休息经验 " .. pctText) or ""))
        end
        if prev ~= snap.state then
            alertedInCycle = false
            dismissedInCycle = false
            pendingCombatAlert = false
        elseif lastMissingExtrasCount > 0 and missingCount == 0 then
            dismissedInCycle = false
        end
    elseif snap.state == "READY_TO_EAT" then
        local settled = loggedIn and nowSec() >= readyAfter
        if settled and not alertedInCycle and not snap.snoozed and not snap.dismissed then
            triggerReadyAlert(snap)
        elseif settled and pendingCombatAlert and not Safe.inCombat() then
            triggerReadyAlert(snap)
        end
    end

    if snap.state ~= "UNKNOWN" then
        lastState = snap.state
        lastMissingExtrasCount = missingCount
    end

    updateBannerVisuals(snap)
    Events.Emit("TENT_MONITOR_CHANGED", snap)
    return snap
end

-- Public API
function toolbox.getTentMonitorSnapshot()
    return lastSnapshot or computeSnapshot()
end

function toolbox.refreshTentMonitor()
    applyBannerPosition()
    return evaluate()
end

function toolbox.getTentMonitorOption(key, fallback)
    return getOpt(key, fallback)
end

function toolbox.setTentMonitorOption(key, value)
    if key == "enabled" or key == "chatAlert" or key == "soundAlert" or key == "hideInCombat"
        or key == "watchSleepBag" or key == "watchFoodBuff" then
        if type(value) ~= "boolean" then return false, "设置无效" end
    elseif key == "tentCapPct" then
        if value ~= 5 and value ~= 20 then return false, "帐篷上限需为 5% 或 20%" end
    elseif key == "remindThreshold" then
        if value ~= 0 and value ~= 5 and value ~= 10 and value ~= "cap" then return false, "提醒阈值无效" end
    elseif key == "displayMode" then
        if value ~= "remind" and value ~= "always" then return false, "显示模式无效" end
    else
        return false, "未知设置项"
    end
    setOpt(key, value)
    if key == "enabled" and value == true then
        alertedInCycle = false
        dismissedInCycle = false
    end
    evaluate()
    Events.Emit("SETTINGS_CHANGED", "tentMonitor")
    return true
end

function toolbox.snoozeTentMonitor(seconds)
    local sec = Safe.finite(seconds) and seconds > 0 and seconds or 600
    snoozeUntil = nowSec() + sec
    alertedInCycle = false
    previewUntil = 0
    evaluate()
    return true, string.format("已稍后提醒（%d 分钟后再次提示）", math.floor(sec / 60 + 0.5))
end

function toolbox.dismissTentMonitor()
    dismissedInCycle = true
    previewUntil = 0
    evaluate()
    return true, "本轮已隐藏提醒（下次吃帐篷或冷却刷新后恢复）"
end

function toolbox.clearTentMonitorMute()
    snoozeUntil = 0
    dismissedInCycle = false
    alertedInCycle = false
    evaluate()
    return true, "已清除静默状态并重新检测"
end

function toolbox.previewTentMonitor(seconds)
    previewUntil = nowSec() + (Safe.finite(seconds) and seconds or 12)
    evaluate()
    return true, "已显示 12 秒悬浮提醒预览（可直接左键拖动位置）"
end

function toolbox.resetTentMonitorPosition()
    if Safe.inCombat() then return false, "战斗中无法复位位置" end
    setOpt("x", nil)
    setOpt("y", nil)
    applyBannerPosition()
    return true, "悬浮提醒条位置已复位"
end

-- Event & periodic tick wiring
local function onEvent(event, unit)
    if event == "PLAYER_LOGIN" then
        loggedIn = true
        readyAfter = nowSec() + 2
        evaluate()
        return
    end
    if event == "UNIT_AURA" and (not Safe.readable(unit) or unit ~= "player") then return end
    if event == "PLAYER_REGEN_DISABLED" and dragging and banner then
        banner:StopMovingOrSizing()
        dragging = false
    end
    evaluate()
end

for _, ev in ipairs({
    "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "PLAYER_XP_UPDATE", "UPDATE_EXHAUSTION",
    "PLAYER_LEVEL_UP", "UNIT_AURA", "PLAYER_UPDATE_RESTING",
    "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED",
    "SPELL_UPDATE_COOLDOWN", "BAG_UPDATE_COOLDOWN",
}) do
    Events.RegisterEvent("TentMonitor", ev, onEvent)
end

Events.ScheduleInterval("TentMonitor", 1.0, function()
    if not loggedIn then return end
    if getOpt("enabled", true) == false and previewUntil <= nowSec() then return end
    evaluate()
end)

TentMonitor.formatDuration = formatDuration
TentMonitor.formatShortDuration = formatShortDuration
