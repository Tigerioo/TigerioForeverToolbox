-- Lightweight runtime diagnostics invoked only explicitly via `/tft debug`.
-- Replaces the ~290 lines of temporary probe slash commands previously embedded in ActionBarRows.lua.
local _, toolbox = ...
local Safe = toolbox.Safe
local Addon = toolbox.Addon
local DB = toolbox.DB
local ClassPlugins = toolbox.ClassPlugins
local LayoutEdit = toolbox.LayoutEdit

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
    local plugins = ClassPlugins and ClassPlugins.ListForCurrentClass() or {}
    local pluginNames = {}
    for _, p in ipairs(plugins) do pluginNames[#pluginNames + 1] = p.id end

    local watches = toolbox.getBuffWatchList and Safe.call(toolbox.getBuffWatchList) or {}
    local layoutItems = LayoutEdit and LayoutEdit.List() or {}

    emit("Version=" .. Addon.GetVersion()
        .. " Class=" .. tostring(classToken) .. "(" .. tostring(className) .. ")"
        .. " GUID=" .. tostring(guid or "nil"))
    emit("Profile=" .. tostring(DB.GetActiveProfileName())
        .. " ActionBarMode=" .. tostring(DB.GetActionBarMode())
        .. " PartyMode=" .. tostring(DB.GetPartyMode()))
    emit("BuffWatchCount=" .. tostring(type(watches) == "table" and #watches or 0)
        .. " ClassPlugins=[" .. table.concat(pluginNames, ",") .. "]"
        .. " LayoutTargets=" .. tostring(#layoutItems))
end
