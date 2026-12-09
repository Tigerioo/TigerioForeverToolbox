-- Lightweight module registry and version metadata container.
local addonName, toolbox = ...
local Safe = toolbox.Safe

local Addon = {}
toolbox.Addon = Addon
toolbox.addonName = addonName

local modules = {}
local order = {}

function Addon.GetVersion()
    return Safe.getVersion(addonName) or "1.0.0"
end

function Addon.RegisterModule(id, spec)
    if type(id) ~= "string" or type(spec) ~= "table" then return nil end
    spec.id = id
    if not modules[id] then order[#order + 1] = id end
    modules[id] = spec
    return spec
end

function Addon.GetModule(id)
    return modules[id]
end

function Addon.ListModules(domain)
    local result = {}
    for _, id in ipairs(order) do
        local m = modules[id]
        if not domain or m.domain == domain then result[#result + 1] = m end
    end
    return result
end
