-- Shaman weapon imbue missing warning plugin for the standalone HUD.
local _, toolbox = ...
local Safe = toolbox.Safe
local ClassPlugins = toolbox.ClassPlugins

local IMBUE_SPELLS = {
    8017, 8018, 8019, 10399, 16314, 16315, 16316, -- Rockbiter
    8024, 8027, 8030, 16339, 16341, 16342,        -- Flametongue
    8033, 8038, 10456, 16355, 16356,              -- Frostbrand
    8232, 8235, 10486, 16362,                     -- Windfury
}

local imbueElapsed = 0

local function imbueKnown()
    local lookup = (C_SpellBook and C_SpellBook.IsSpellKnown) or IsPlayerSpell or IsSpellKnown
    if type(lookup) ~= "function" then return false end
    for _, spellID in ipairs(IMBUE_SPELLS) do
        if Safe.call(lookup, spellID) == true then return true end
    end
    return false
end

local function equippedImbueWeapon(slot)
    if type(GetInventoryItemID) ~= "function" then return nil end
    local ok, id = pcall(GetInventoryItemID, "player", slot)
    if not ok or not Safe.readable(id) then return nil end
    if id == nil then return false end
    if type(id) ~= "number" or id <= 0 then return nil end
    local lookup = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if type(lookup) ~= "function" then return nil end
    local got, _, _, _, equipLoc, _, classID, subClassID = pcall(lookup, id)
    if not got or not Safe.readable(equipLoc) or not Safe.readable(classID) or not Safe.readable(subClassID)
        or type(equipLoc) ~= "string" or type(classID) ~= "number" or type(subClassID) ~= "number" then return nil end
    if classID ~= 2 or subClassID == 20 then return false end
    if slot == 16 then
        return equipLoc == "INVTYPE_WEAPON" or equipLoc == "INVTYPE_WEAPONMAINHAND" or equipLoc == "INVTYPE_2HWEAPON"
    end
    return equipLoc == "INVTYPE_WEAPON" or equipLoc == "INVTYPE_WEAPONOFFHAND"
end

local function hasShamanImbue(slot)
    local weaponSlots = Enum and Enum.WeaponSlot
    local enchantTypes = Enum and Enum.ItemEnchantType
    local slotKey = type(weaponSlots) == "table" and (slot == 16 and weaponSlots.MainHand or weaponSlots.OffHand)
    local imbueType = type(enchantTypes) == "table" and enchantTypes.Imbue
    local lookup = C_Item and C_Item.GetWeaponEnchantInfo
    if type(lookup) == "function" and type(slotKey) == "number" and type(imbueType) == "number" then
        local ok, list = pcall(lookup, slotKey)
        if not ok or not Safe.tableOK(list) then return nil end
        local scanned, result = pcall(function()
            local unknown = false
            for _, enchant in ipairs(list) do
                if not Safe.tableOK(enchant) then
                    unknown = true
                else
                    local kind, active = Safe.field(enchant, "enchantType"), Safe.field(enchant, "hasEnchant")
                    if type(kind) ~= "number" or type(active) ~= "boolean" then
                        unknown = true
                    elseif kind == imbueType and active then
                        return true
                    end
                end
            end
            if unknown then return nil end
            return false
        end)
        if scanned then return result end
        return nil
    end
    if type(GetWeaponEnchantInfo) ~= "function" then return nil end
    local ok, main, _, _, _, off = pcall(GetWeaponEnchantInfo)
    local active = (slot == 16) and main or off
    if not ok or not Safe.readable(active) then return nil end
    if active == nil or active == false then return false end
    if active == true or active == 1 then return true end
    return nil
end

local function updateImbueWarning(hud)
    if not hud or not hud.imbueWarning then return end
    if not imbueKnown() then hud.imbueWarning:SetText(""); return end
    local main = equippedImbueWeapon(16) == true and hasShamanImbue(16) == false
    local off = equippedImbueWeapon(17) == true and hasShamanImbue(17) == false
    local text = main and off and "主手、副手武器未强化" or main and "主手武器未强化" or off and "副手武器未强化" or ""
    hud.imbueWarning:SetText(text)
end

ClassPlugins.Register({
    id = "shamanImbue",
    class = "SHAMAN",
    title = "萨满武器强化缺失提醒",
    attach = function(hud)
        local warning = hud:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        warning:SetJustifyH("CENTER")
        warning:SetSize(220, 18)
        warning:SetPoint("BOTTOM", hud, "TOP", 0, math.max(30, (hud.topFlyoutHeight or 0) + 4))
        warning:SetTextColor(1, 0.72, 0.26, 1)
        warning:SetShadowColor(0, 0, 0, 1)
        warning:SetShadowOffset(1, -1)
        warning:SetText("")
        hud.imbueWarning = warning
        updateImbueWarning(hud)
    end,
    onHUDStateChanged = function(hud)
        updateImbueWarning(hud)
    end,
    onEvent = function(hud, event, unit)
        if event == "PLAYER_REGEN_ENABLED" or event == "SPELLS_CHANGED"
            or event == "PLAYER_EQUIPMENT_CHANGED" or event == "WEAPON_ENCHANT_CHANGED"
            or event == "WEAPON_SLOT_CHANGED" or event == "GET_ITEM_INFO_RECEIVED"
            or event == "PLAYER_ENTERING_WORLD" or event == "PLAYER_TARGET_CHANGED" or event == "ADDON_LOADED" then
            updateImbueWarning(hud)
        elseif event == "UNIT_INVENTORY_CHANGED" and Safe.readable(unit) and unit == "player" then
            updateImbueWarning(hud)
        end
    end,
    onUpdate = function(hud, elapsed)
        if not hud.imbueWarning or not hud:IsShown() then return end
        imbueElapsed = imbueElapsed + elapsed
        if imbueElapsed >= 1 then
            imbueElapsed = 0
            updateImbueWarning(hud)
        end
    end,
})
