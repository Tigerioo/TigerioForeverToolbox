-- Reusable native-styled UI widgets for TigerioForeverToolbox.
local _, toolbox = ...
local Theme = toolbox.Theme

local Widgets = {}
toolbox.Widgets = Widgets

function Widgets.Label(parent, x, y, text, font, width)
    local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
    fs:SetPoint("TOPLEFT", x, -y)
    fs:SetJustifyH("LEFT")
    if width then fs:SetWidth(width) end
    fs:SetText(text or "")
    return fs
end

function Widgets.Button(parent, width, height, text, onClick)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(width, height)
    local bg = b:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(unpack(Theme.BTN_BG))
    local hover = b:CreateTexture(nil, "HIGHLIGHT")
    hover:SetAllPoints()
    hover:SetColorTexture(unpack(Theme.BTN_HOVER))
    local caption = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    caption:SetPoint("CENTER")
    caption:SetText(text or "")
    b.background, b.caption = bg, caption
    if type(onClick) == "function" then b:SetScript("OnClick", onClick) end
    return b
end

function Widgets.SetButtonActive(button, active)
    if not button then return end
    if active then
        button.background:SetColorTexture(unpack(Theme.BTN_ACTIVE))
        button.caption:SetTextColor(1, 0.82, 0)
    else
        button.background:SetColorTexture(unpack(Theme.BTN_BG))
        button.caption:SetTextColor(0.84, 0.82, 0.78)
    end
end

function Widgets.CheckBox(parent, x, y, text, onClick)
    local check = CreateFrame("CheckButton", nil, parent, "UICheckButtonTemplate")
    check:SetSize(24, 24)
    check:SetPoint("TOPLEFT", x, -y)
    local lbl = Widgets.Label(parent, x + 28, y + 4, text, "GameFontHighlight")
    check.label = lbl
    if type(onClick) == "function" then check:SetScript("OnClick", onClick) end
    return check
end

function Widgets.EditBox(parent, width, height)
    local box = CreateFrame("EditBox", nil, parent, "InputBoxTemplate")
    box:SetSize(width or 180, height or 24)
    box:SetAutoFocus(false)
    box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    return box
end

function Widgets.Section(parent, x, y, width, height)
    local section = CreateFrame("Frame", nil, parent, "NineSlicePanelTemplate")
    section:SetPoint("TOPLEFT", x, -y)
    section:SetSize(width, height)
    section:SetFrameLevel(parent:GetFrameLevel())
    if NineSliceUtil and type(NineSliceUtil.ApplyLayoutByName) == "function" then
        NineSliceUtil.ApplyLayoutByName(section, "TooltipGluesLayout")
    end
    section:SetAlpha(0.72)
    return section
end

function Widgets.Divider(parent, x, y, width)
    local line = parent:CreateTexture(nil, "ARTWORK")
    line:SetAtlas("Options_HorizontalDivider", false)
    line:SetPoint("TOPLEFT", x, -y)
    line:SetSize(width, 8)
    return line
end

toolbox.nativeSection = Widgets.Section
toolbox.nativeDivider = Widgets.Divider
