-- Shared secret-value, combat, and client API safety primitives.
-- Single source of truth for Interface 16001 (WoW: Forever) defensive checks.
local _, toolbox = ...

local Safe = {}
toolbox.Safe = Safe

function Safe.readable(value)
    if type(issecretvalue) ~= "function" then return true end
    local ok, secret = pcall(issecretvalue, value)
    return ok and not secret
end

function Safe.call(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, value = pcall(fn, ...)
    if ok and Safe.readable(value) then return value end
end

function Safe.call2(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b = pcall(fn, ...)
    if not ok then return nil end
    return a, b
end

function Safe.tableOK(value)
    if not Safe.readable(value) or type(value) ~= "table" then return false end
    if type(canaccesstable) ~= "function" then return true end
    local ok, allowed = pcall(canaccesstable, value)
    return ok and Safe.readable(allowed) and allowed == true
end

function Safe.field(value, key)
    if not Safe.readable(value) or (type(value) ~= "table" and type(value) ~= "userdata") then return nil end
    local ok, result = pcall(function() return value[key] end)
    if ok and Safe.readable(result) then return result end
end

function Safe.finite(value)
    return Safe.readable(value) and type(value) == "number" and value == value
        and value > -math.huge and value < math.huge
end

function Safe.validID(id)
    return Safe.finite(id) and id > 0 and id == math.floor(id)
end

function Safe.inCombat()
    if type(InCombatLockdown) ~= "function" then return true end
    local ok, locked = pcall(InCombatLockdown)
    if not ok or not Safe.readable(locked) then return true end
    return locked ~= nil and locked ~= false
end

function Safe.text(value, fallback)
    if not Safe.readable(value) or type(value) ~= "string" then return fallback or "" end
    local cleaned = value:gsub("|", "||"):gsub("[\r\n]", " ")
    if cleaned == "" and fallback ~= nil then return fallback end
    return cleaned
end

function Safe.safeObject(object)
    if not Safe.readable(object) or not object then return false end
    local ok, forbidden = pcall(function()
        if type(object.IsForbidden) == "function" then return object:IsForbidden() end
        return false
    end)
    return ok and Safe.readable(forbidden) and not forbidden
end

function Safe.playerGUID()
    local guid = Safe.call(UnitGUID, "player")
    if type(guid) == "string" and guid:match("^Player%-") then return guid end
end

function Safe.playerClass()
    if type(UnitClass) ~= "function" then return nil, nil end
    local ok, localized, token = pcall(UnitClass, "player")
    if ok and Safe.readable(token) and type(token) == "string" and token ~= "" then
        return token, Safe.readable(localized) and localized or token
    end
end

function Safe.playerKey()
    local name = Safe.call(UnitName, "player")
    local realm = Safe.call(GetRealmName)
    if type(name) == "string" and name ~= "" then
        if type(realm) == "string" and realm ~= "" then return name .. "-" .. realm end
        return name
    end
end

function Safe.isAddonLoaded(name)
    local fn = (C_AddOns and C_AddOns.IsAddOnLoaded) or IsAddOnLoaded
    if type(fn) ~= "function" then return false end
    local ok, loaded = pcall(fn, name)
    return ok and Safe.readable(loaded) and (loaded == true or loaded == 1)
end

function Safe.getVersion(addonName)
    local function read(fn)
        if type(fn) ~= "function" then return nil end
        local ok, value = pcall(fn, addonName, "Version")
        if ok and Safe.readable(value) and type(value) == "string" and value ~= "" then
            return Safe.text(value)
        end
    end
    return read(C_AddOns and C_AddOns.GetAddOnMetadata) or read(GetAddOnMetadata)
end
