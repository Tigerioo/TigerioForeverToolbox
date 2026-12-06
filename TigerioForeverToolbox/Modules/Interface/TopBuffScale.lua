-- BuffFrame owns only the player's helpful auras and their native controls.
-- Supports toggling and configurable scale (1.0x - 1.6x) via Profile DB.
local _, toolbox = ...
local Safe = toolbox.Safe
local Events = toolbox.Events
local DB = toolbox.DB

local baseScale
local scaledFrame

local function applyBuffScale()
    local frame = _G.BuffFrame
    if not frame or Safe.inCombat() then return end
    if type(frame.GetScale) ~= "function" or type(frame.SetScale) ~= "function" then return end

    if scaledFrame ~= frame then
        local current = Safe.call(frame.GetScale, frame)
        if not Safe.finite(current) or current <= 0 then return end
        baseScale = current
        scaledFrame = frame
    end
    if not Safe.finite(baseScale) or baseScale <= 0 then return end

    local enabled = DB.GetOption("topBuffScale", "enabled", true) ~= false
    local mult = DB.GetOption("topBuffScale", "scale", 1.3)
    if not Safe.finite(mult) or mult < 1.0 or mult > 1.6 then mult = 1.3 end
    local target = enabled and (baseScale * mult) or baseScale
    pcall(frame.SetScale, frame, target)
end

function toolbox.getTopBuffScaleEnabled()
    return DB.GetOption("topBuffScale", "enabled", true) ~= false
end

function toolbox.setTopBuffScaleEnabled(value)
    if Safe.inCombat() then return false, "战斗中无法调整" end
    if type(value) ~= "boolean" then return false, "设置无效" end
    DB.RecordOption("topBuffScale", "enabled", value)
    applyBuffScale()
    Events.Emit("SETTINGS_CHANGED", "topBuffScale")
    return true
end

function toolbox.getTopBuffScale()
    local mult = DB.GetOption("topBuffScale", "scale", 1.3)
    if not Safe.finite(mult) or mult < 1.0 or mult > 1.6 then return 1.3 end
    return mult
end

function toolbox.setTopBuffScale(value)
    if Safe.inCombat() then return false, "战斗中无法调整" end
    if not Safe.finite(value) or value < 1.0 or value > 1.6 then return false, "倍率范围需为 1.0 - 1.6" end
    local rounded = math.floor(value * 10 + 0.5) / 10
    DB.RecordOption("topBuffScale", "scale", rounded)
    applyBuffScale()
    Events.Emit("SETTINGS_CHANGED", "topBuffScale")
    return true
end

for _, ev in ipairs({"PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "PLAYER_REGEN_ENABLED", "ADDON_LOADED"}) do
    Events.RegisterEvent("TopBuffScale", ev, function(event, addonName)
        if event ~= "ADDON_LOADED" or addonName == "Blizzard_BuffFrame" then
            applyBuffScale()
        end
    end)
end
