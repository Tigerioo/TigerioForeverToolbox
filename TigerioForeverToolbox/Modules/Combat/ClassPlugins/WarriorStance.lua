-- Passive warrior stance crest indicator plugin for the standalone HUD.
local _, toolbox = ...
local Safe = toolbox.Safe
local ClassPlugins = toolbox.ClassPlugins

local MEDIA = "Interface\\AddOns\\TigerioForeverToolbox\\Media\\HUD\\"
local WARRIOR_STANCES = {[2457] = true, [71] = true, [2458] = true}

local function activeStanceTexture()
    if type(GetNumShapeshiftForms) ~= "function" or type(GetShapeshiftFormInfo) ~= "function" then return nil end
    local count = Safe.call(GetNumShapeshiftForms)
    if not Safe.finite(count) or count ~= math.floor(count) or count < 1 or count > 100 then return nil end
    local result, found = nil, false
    for index = 1, count do
        local valid, texture, active, _, spellID = pcall(GetShapeshiftFormInfo, index)
        if not valid or not Safe.readable(active) then return nil end
        if active == true or active == 1 then
            if found or not Safe.readable(spellID) or type(spellID) ~= "number" then return nil end
            found = true
            if WARRIOR_STANCES[spellID] and Safe.readable(texture)
                and ((type(texture) == "number" and texture > 0)
                    or (type(texture) == "string" and texture ~= "")) then
                result = texture
            end
        end
    end
    return result
end

local function attachWarriorStance(hud)
    if not hud or not hud.primary or Safe.playerClass() ~= "WARRIOR" then return false end
    if hud.warriorStance then return true end

    local badge = CreateFrame("Frame", nil, hud.primary)
    badge:SetSize(80, 48)
    badge:SetPoint("CENTER", hud.primary, "TOP", 0, -4)
    badge:EnableMouse(false)
    if hud.primary.fill and type(hud.primary.fill.GetFrameLevel) == "function"
        and type(badge.SetFrameLevel) == "function" then
        badge:SetFrameLevel(hud.primary.fill:GetFrameLevel() + 2)
    end
    local crest = badge:CreateTexture(nil, "BACKGROUND")
    crest:SetAllPoints()
    crest:SetTexture(MEDIA .. "StanceCrest.tga")
    local icon = badge:CreateTexture(nil, "ARTWORK")
    icon:SetSize(31, 31)
    icon:SetPoint("CENTER", badge, "CENTER", 0, 2)
    icon:SetTexCoord(0.06, 0.94, 0.06, 0.94)
    local masked = false
    if type(badge.CreateMaskTexture) == "function" and type(icon.AddMaskTexture) == "function" then
        masked = pcall(function()
            local mask = badge:CreateMaskTexture()
            mask:SetAllPoints(icon)
            mask:SetTexture("Interface\\CharacterFrame\\TempPortraitAlphaMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
            icon:AddMaskTexture(mask)
            badge.mask = mask
        end)
    end
    badge.icon = icon
    badge:SetAlpha(0)
    hud.warriorStance = badge

    local function update()
        local texture = masked and activeStanceTexture()
        if texture and pcall(icon.SetTexture, icon, texture) then
            badge:SetAlpha(1)
        else
            badge:SetAlpha(0)
        end
    end

    local events = CreateFrame("Frame")
    for _, event in ipairs({"PLAYER_ENTERING_WORLD", "UPDATE_SHAPESHIFT_FORM", "UPDATE_SHAPESHIFT_FORMS",
        "SPELLS_CHANGED", "PLAYER_REGEN_ENABLED"}) do
        pcall(events.RegisterEvent, events, event)
    end
    events:SetScript("OnEvent", update)
    if type(hud.HookScript) == "function" then hud:HookScript("OnShow", update) end
    badge.events = events
    update()
    return true
end

toolbox.attachWarriorStance = attachWarriorStance

ClassPlugins.Register({
    id = "warriorStance",
    class = "WARRIOR",
    title = "战士当前姿态徽记",
    attach = attachWarriorStance,
})
