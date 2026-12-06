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
    local hasTigerUI = Safe.isAddonLoaded("TigerUI") or type(_G.TigerUI_API) == "table"
    local hasProfStar = Safe.isAddonLoaded("ProfStar")
    local hasForeverTale = Safe.isAddonLoaded("ForeverTale")

    emit("Version=" .. Addon.GetVersion()
        .. " Class=" .. tostring(classToken) .. "(" .. tostring(className) .. ")"
        .. " GUID=" .. tostring(guid or "nil"))
    emit("Profile=" .. tostring(DB.GetActiveProfileName())
        .. " GearHints=" .. tostring(toolbox.getGearHintsEnabled and toolbox.getGearHintsEnabled())
        .. " MailRecipients=" .. tostring(toolbox.getMailRecipientsEnabled and toolbox.getMailRecipientsEnabled()))
    emit("Coexistence: TigerUI=" .. tostring(hasTigerUI)
        .. " ProfStar=" .. tostring(hasProfStar)
        .. " ForeverTale=" .. tostring(hasForeverTale))
end
