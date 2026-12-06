-- Shared visual tokens matching WoW: Forever's bronze-and-gold native aesthetic.
-- Automatically harmonizes with TigerUI_API.GetThemeTokens() when TigerUI is loaded.
local _, toolbox = ...

local Theme = {
    BG_MAIN      = {30 / 255, 23 / 255, 18 / 255, 0.96},
    BG_SIDEBAR   = {20 / 255, 15 / 255, 12 / 255, 0.96},
    BTN_BG       = {0.14, 0.105, 0.075, 0.95},
    BTN_ACTIVE   = {0.35, 0.25, 0.11, 1.0},
    BTN_HOVER    = {0.90, 0.67, 0.25, 0.18},
    BORDER_GOLD  = {0.62, 0.47, 0.22, 0.72},
    ACCENT_GOLD  = {1.00, 0.82, 0.00, 1.0},
    TEXT_NORMAL  = {0.92, 0.88, 0.80, 1.0},
    TEXT_MUTED   = {0.68, 0.63, 0.55, 1.0},
    TEXT_DIM     = {0.50, 0.47, 0.42, 1.0},
    ICON_PATH    = "Interface\\AddOns\\TigerioForeverToolbox\\Media\\ToolboxIcon.tga",
}

function Theme.SyncFromTigerUI()
    local api = _G.TigerUI_API
    if type(api) ~= "table" or type(api.GetThemeTokens) ~= "function" then return end
    local ok, tokens = pcall(api.GetThemeTokens)
    if not ok or type(tokens) ~= "table" then return end
    for _, key in ipairs({"BG_MAIN", "BG_SIDEBAR", "BTN_BG", "BTN_ACTIVE", "BTN_HOVER", "BORDER_GOLD", "ACCENT_GOLD", "TEXT_NORMAL", "TEXT_MUTED", "TEXT_DIM"}) do
        if type(tokens[key]) == "table" then Theme[key] = tokens[key] end
    end
end

toolbox.Theme = Theme
