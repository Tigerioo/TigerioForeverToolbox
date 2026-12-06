-- Unified ClassPlugins registry for HUD class-specific attachments (totems, imbue, stances, combo points, etc.).
local _, toolbox = ...
local Safe = toolbox.Safe

local ClassPlugins = {}
toolbox.ClassPlugins = ClassPlugins

local plugins = {}
local order = {}

function ClassPlugins.Register(spec)
    if type(spec) ~= "table" or type(spec.id) ~= "string" then return false end
    if not plugins[spec.id] then order[#order + 1] = spec.id end
    plugins[spec.id] = spec
    return true
end

function ClassPlugins.MatchesClass(spec, classToken)
    if not spec then return false end
    if spec.class == nil then return true end
    if type(spec.class) == "string" then return classToken == spec.class end
    if type(spec.class) == "table" then
        for _, c in ipairs(spec.class) do
            if c == classToken then return true end
        end
    end
    return false
end

function ClassPlugins.ListForCurrentClass()
    local classToken = Safe.playerClass()
    local result = {}
    for _, id in ipairs(order) do
        local spec = plugins[id]
        if ClassPlugins.MatchesClass(spec, classToken) then
            result[#result + 1] = spec
        end
    end
    return result
end

function ClassPlugins.AttachAll(hud, ctx)
    local classToken = Safe.playerClass()
    for _, id in ipairs(order) do
        local spec = plugins[id]
        if ClassPlugins.MatchesClass(spec, classToken) and type(spec.attach) == "function" then
            pcall(spec.attach, hud, ctx)
        end
    end
end

function ClassPlugins.DispatchEvent(hud, event, ...)
    if not hud then return end
    local classToken = Safe.playerClass()
    for _, id in ipairs(order) do
        local spec = plugins[id]
        if ClassPlugins.MatchesClass(spec, classToken) and type(spec.onEvent) == "function" then
            pcall(spec.onEvent, hud, event, ...)
        end
    end
end

function ClassPlugins.DispatchUpdate(hud, elapsed)
    if not hud then return end
    local classToken = Safe.playerClass()
    for _, id in ipairs(order) do
        local spec = plugins[id]
        if ClassPlugins.MatchesClass(spec, classToken) and type(spec.onUpdate) == "function" then
            pcall(spec.onUpdate, hud, elapsed)
        end
    end
end

function ClassPlugins.DispatchTimerTick(hud)
    if not hud then return end
    local classToken = Safe.playerClass()
    for _, id in ipairs(order) do
        local spec = plugins[id]
        if ClassPlugins.MatchesClass(spec, classToken) and type(spec.onTimerTick) == "function" then
            pcall(spec.onTimerTick, hud)
        end
    end
end

function ClassPlugins.DispatchHUDStateChanged(hud)
    if not hud then return end
    local classToken = Safe.playerClass()
    for _, id in ipairs(order) do
        local spec = plugins[id]
        if ClassPlugins.MatchesClass(spec, classToken) and type(spec.onHUDStateChanged) == "function" then
            pcall(spec.onHUDStateChanged, hud)
        end
    end
end
