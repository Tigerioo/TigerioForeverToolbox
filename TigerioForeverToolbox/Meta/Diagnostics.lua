-- Lightweight runtime diagnostics invoked explicitly via `/tft debug`.
local _, toolbox = ...
local Safe = toolbox.Safe
local Addon = toolbox.Addon
local DB = toolbox.DB

local function emit(msg)
    if DEFAULT_CHAT_FRAME and type(DEFAULT_CHAT_FRAME.AddMessage) == "function" then
        DEFAULT_CHAT_FRAME:AddMessage("|cffffd100[TFT Debug]|r " .. tostring(msg))
    elseif type(print) == "function" then
        print("[TFT Debug] " .. tostring(msg))
    end
end

function toolbox.runDiagnostics()
    local classToken, className = Safe.playerClass()
    local guid = Safe.playerGUID()
    local db = DB.Ensure()
    local hasTigerUI = Safe.isAddonLoaded("TigerUI") or type(_G.TigerUI_API) == "table"
    local tentSnap = toolbox.getTentMonitorSnapshot and toolbox.getTentMonitorSnapshot() or {}
    local prepSnap = toolbox.getLevelingPrepSnapshot and toolbox.getLevelingPrepSnapshot() or {}
    local merchant = toolbox.getMerchantOptions and toolbox.getMerchantOptions() or {}

    emit("Version=" .. Addon.GetVersion()
        .. " Schema=" .. tostring(db and db.schemaVersion or "nil")
        .. " Class=" .. tostring(classToken) .. "(" .. tostring(className) .. ")"
        .. " GUID=" .. tostring(guid or "nil"))

    local restedPct = tentSnap.xp and tentSnap.xp.pct
    local restedStr = restedPct ~= nil and string.format("%.1f%%", restedPct) or "?"
    local durStr = prepSnap.minDurability ~= nil and (tostring(prepSnap.minDurability) .. "%") or "?"
    local bagStr = (prepSnap.bagFree ~= nil and prepSnap.bagTotal ~= nil)
        and (tostring(prepSnap.bagFree) .. "/" .. tostring(prepSnap.bagTotal)) or "?"
    emit("Tent=" .. tostring(tentSnap.state or "nil")
        .. " Rested=" .. restedStr
        .. " Prep(Dur=" .. durStr
        .. " Bags=" .. bagStr
        .. " Talents=" .. tostring(prepSnap.talents ~= nil and prepSnap.talents or "?")
        .. " Gear=" .. tostring(prepSnap.gearCandidates or 0) .. ")")

    emit("Options: GearHints=" .. tostring(toolbox.getGearHintsEnabled and toolbox.getGearHintsEnabled())
        .. " LevelUp=" .. tostring(DB.Get("leveling", "levelUpSummary", true) ~= false)
        .. " SellJunk=" .. tostring(merchant.sellJunk == true)
        .. " AutoRepair=" .. tostring(merchant.autoRepair == true)
        .. " Mail=" .. tostring(toolbox.getMailRecipientsEnabled and toolbox.getMailRecipientsEnabled())
        .. " TigerUITheme=" .. tostring(hasTigerUI))
end
