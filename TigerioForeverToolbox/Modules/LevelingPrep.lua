-- Leveling Readiness Aggregator & Single-Line Level-Up Checklist (Interface 16001 safe).
-- Provides real-time durability, bag free slots, unspent talents, hearthstone CD,
-- and non-spammy level-up / low-durability / low-bag summaries.
local _, toolbox = ...
local Safe = toolbox.Safe
local Events = toolbox.Events
local DB = toolbox.DB

local LevelingPrep = {}
toolbox.LevelingPrep = LevelingPrep

local HEARTHSTONE_ITEM_ID = 6948
local DURABILITY_SLOTS = {1, 3, 5, 6, 7, 8, 9, 10, 16, 17, 18}
local MILESTONE_HINTS = {
    [10] = "已解锁天赋与职业任务",
    [14] = "可留意无限服「舒适睡袋」任务（+3%经验）",
    [20] = "达到 20 级节点，可关注骑术/坐骑",
    [40] = "达到 40 级节点，可关注进阶骑术/护甲专精",
}

local warnedLowDurability = false
local warnedLowBags = false
local lastSnapshot = nil

local function emitChat(msg)
    if DEFAULT_CHAT_FRAME and type(DEFAULT_CHAT_FRAME.AddMessage) == "function" then
        DEFAULT_CHAT_FRAME:AddMessage("|cffffd100[练级工具箱]|r " .. msg)
    elseif type(print) == "function" then
        print("|cffffd100[练级工具箱]|r " .. msg)
    end
end

local function readBagSpace()
    if not C_Container or type(C_Container.GetContainerNumFreeSlots) ~= "function"
        or type(C_Container.GetContainerNumSlots) ~= "function" then
        return nil, nil
    end
    local maxBag = Safe.finite(NUM_BAG_SLOTS) and NUM_BAG_SLOTS or 4
    local freeTotal, slotTotal = 0, 0
    local anyRead = false
    for bag = 0, maxBag do
        local slots = Safe.call(C_Container.GetContainerNumSlots, bag)
        local free, bagType = Safe.call2(C_Container.GetContainerNumFreeSlots, bag)
        if Safe.finite(slots) and slots > 0 and Safe.finite(free) and free >= 0 then
            -- Count normal bags (bagType == 0 or nil) so quiver/ammo/soul bags don't skew free slots
            if not Safe.readable(bagType) or bagType == nil or bagType == 0 then
                freeTotal = freeTotal + free
                slotTotal = slotTotal + slots
                anyRead = true
            end
        end
    end
    if not anyRead then return nil, nil end
    return freeTotal, slotTotal
end

local function readDurability()
    if type(GetInventoryItemDurability) ~= "function" then return nil, 0 end
    local minPct, damaged = nil, 0
    for _, slot in ipairs(DURABILITY_SLOTS) do
        local ok, cur, max = pcall(GetInventoryItemDurability, slot)
        if ok and Safe.finite(cur) and Safe.finite(max) and max > 0 then
            local pct = math.floor((cur / max) * 100 + 0.5)
            if minPct == nil or pct < minPct then minPct = pct end
            if pct < 100 then damaged = damaged + 1 end
        end
    end
    return minPct, damaged
end

local function readUnspentTalents()
    if type(UnitCharacterPoints) == "function" then
        local pts = Safe.call(UnitCharacterPoints, "player")
        if Safe.finite(pts) and pts >= 0 then return math.floor(pts) end
    end
    if C_ClassTalents and type(C_ClassTalents.HasUnspentTalentPoints) == "function" then
        local has = Safe.call(C_ClassTalents.HasUnspentTalentPoints)
        if has == true then return 1 elseif has == false then return 0 end
    end
    return nil
end

local function readHearthstone()
    local countFn = (C_Item and C_Item.GetItemCount) or GetItemCount
    local cdFn = (C_Item and C_Item.GetItemCooldown) or GetItemCooldown
    local count = type(countFn) == "function" and Safe.call(countFn, HEARTHSTONE_ITEM_ID) or nil
    if not Safe.finite(count) or count <= 0 then
        return {hasItem = false, ready = false, remaining = 0}
    end
    local rem = 0
    if type(cdFn) == "function" then
        local ok, st, dur = pcall(cdFn, HEARTHSTONE_ITEM_ID)
        local now = Safe.call(GetTime)
        if ok and Safe.finite(st) and Safe.finite(dur) and st > 0 and dur > 1.5 and Safe.finite(now) then
            rem = math.max(0, (st + dur) - now)
        end
    end
    return {hasItem = true, ready = (rem <= 0), remaining = rem}
end

local function computeSnapshot()
    local level = Safe.call(UnitLevel, "player")
    local freeBags, totalBags = readBagSpace()
    local minDur, damagedCount = readDurability()
    local talents = readUnspentTalents()
    local hearth = readHearthstone()
    local resting = type(IsResting) == "function" and Safe.call(IsResting) or nil
    local gearCount = type(toolbox.getGearCandidateCount) == "function" and (Safe.call(toolbox.getGearCandidateCount) or 0) or 0
    local lowDurThreshold = DB.Get("leveling", "lowDurabilityPct", 30) or 0
    local lowBagThreshold = DB.Get("leveling", "lowBagSlots", 4) or 0

    return {
        level = Safe.finite(level) and level or nil,
        talents = talents,
        bagFree = freeBags,
        bagTotal = totalBags,
        minDurability = minDur,
        damagedSlots = damagedCount,
        hearthstone = hearth,
        isResting = resting == true,
        gearCandidates = gearCount,
        lowDurabilityPct = lowDurThreshold,
        lowBagSlots = lowBagThreshold,
        durabilityLow = (minDur ~= nil and lowDurThreshold > 0 and minDur <= lowDurThreshold),
        bagsLow = (freeBags ~= nil and lowBagThreshold > 0 and freeBags <= lowBagThreshold),
    }
end

local function checkSoftWarnings(snap)
    if Safe.inCombat() then return end
    if snap.durabilityLow then
        if not warnedLowDurability then
            warnedLowDurability = true
            emitChat(string.format("装备最低耐久已降至 |cffff6644%d%%|r，回城或进本前记得修理。", snap.minDurability))
        end
    elseif snap.minDurability ~= nil and snap.minDurability > (snap.lowDurabilityPct + 5) then
        warnedLowDurability = false
    end

    if snap.bagsLow then
        if not warnedLowBags then
            warnedLowBags = true
            emitChat(string.format("背包仅剩 |cffffaa33%d|r 个空位，注意清理灰色物品或邮寄。", snap.bagFree))
        end
    elseif snap.bagFree ~= nil and snap.bagFree > (snap.lowBagSlots + 2) then
        warnedLowBags = false
    end
end

local function emitLevelUpSummary(newLevel)
    if DB.Get("leveling", "levelUpSummary", true) == false then return end
    local snap = computeSnapshot()
    local lvl = Safe.finite(newLevel) and newLevel or snap.level
    local todos = {}

    if Safe.finite(snap.talents) and snap.talents > 0 then
        todos[#todos + 1] = "可用天赋点 " .. tostring(snap.talents)
    end
    todos[#todos + 1] = "回城记得检查职业训练师"
    if lvl and MILESTONE_HINTS[lvl] then
        todos[#todos + 1] = MILESTONE_HINTS[lvl]
    end
    if snap.durabilityLow then
        todos[#todos + 1] = "最低耐久 " .. tostring(snap.minDurability) .. "%"
    end
    if snap.bagsLow then
        todos[#todos + 1] = "背包空位仅 " .. tostring(snap.bagFree) .. " 格"
    end
    if snap.gearCandidates > 0 then
        todos[#todos + 1] = "背包有 " .. tostring(snap.gearCandidates) .. " 件高装等装备"
    end

    emitChat(string.format("恭喜升至 |cffffd100%s 级|r！待办：%s。",
        tostring(lvl or "?"), table.concat(todos, " · ")))
end

function toolbox.getLevelingPrepSnapshot()
    lastSnapshot = computeSnapshot()
    return lastSnapshot
end

function toolbox.refreshLevelingPrep()
    local snap = computeSnapshot()
    lastSnapshot = snap
    checkSoftWarnings(snap)
    Events.Emit("LEVELING_PREP_CHANGED", snap)
    return snap
end

for _, ev in ipairs({
    "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED",
    "UPDATE_INVENTORY_DURABILITY", "BAG_UPDATE_DELAYED", "CHARACTER_POINTS_CHANGED",
    "PLAYER_TALENT_UPDATE", "PLAYER_UPDATE_RESTING", "BAG_UPDATE_COOLDOWN",
}) do
    Events.RegisterEvent("LevelingPrep", ev, function()
        toolbox.refreshLevelingPrep()
    end)
end

Events.RegisterEvent("LevelingPrep", "PLAYER_LEVEL_UP", function(_, newLevel)
    local lvl = Safe.finite(newLevel) and newLevel or nil
    local function run()
        Events.RunOutOfCombat("LevelingPrep.LevelUp", function()
            emitLevelUpSummary(lvl)
            toolbox.refreshLevelingPrep()
        end)
    end
    if C_Timer and type(C_Timer.After) == "function" then
        C_Timer.After(1.5, run)
    else
        run()
    end
end)
