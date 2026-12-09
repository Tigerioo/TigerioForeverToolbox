-- Lightweight standalone changelog popup triggered from Shell top-right version badge or `/tft log`.
local _, toolbox = ...
local Theme = toolbox.Theme
local Widgets = toolbox.Widgets

local window

local function safeText(value)
    if type(value) ~= "string" then return "" end
    return value:gsub("|", "||"):gsub("[\r\n]", " ")
end

local function render()
    local entries, lines = toolbox.changelogEntries, {}
    if type(entries) == "table" then
        for _, group in ipairs(entries) do
            if type(group) == "table" and type(group.title) == "string" then
                if #lines > 0 then lines[#lines + 1] = "" end
                lines[#lines + 1] = "|cffffd27f" .. safeText(group.title) .. "|r"
                if type(group.lines) == "table" then
                    for _, line in ipairs(group.lines) do
                        if type(line) == "string" then lines[#lines + 1] = "• " .. safeText(line) end
                    end
                end
            end
        end
    end
    window.text:SetText(#lines > 0 and table.concat(lines, "\n") or "暂无更新日志")
    window.content:SetHeight(math.max(1, window.text:GetStringHeight() + 20))
end

local function createWindow()
    local f = CreateFrame("Frame", "TigerioForeverToolboxChangelog", UIParent, "PortraitFrameTemplate")
    f:Hide()
    f:SetSize(560, 420)
    f:SetPoint("CENTER")
    f:SetMovable(true)
    f:SetClampedToScreen(true)
    f:SetFrameStrata("DIALOG")
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    f:SetTitle("Tigerio 练级工具箱 · 更新日志")
    if f.Bg then f.Bg:SetColorTexture(unpack(Theme.BG_MAIN)) end
    if type(f.SetPortraitTextureRaw) == "function" then f:SetPortraitTextureRaw(Theme.ICON_PATH) end

    Widgets.Section(f, 14, 62, 532, 344)
    local scroll = CreateFrame("ScrollFrame", "TigerioForeverToolboxChangelogScroll", f, "UIPanelScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", 26, -74)
    scroll:SetSize(486, 320)
    local content = CreateFrame("Frame", nil, scroll)
    content:SetSize(478, 1)
    scroll:SetScrollChild(content)
    local text = content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("TOPLEFT")
    text:SetWidth(472)
    text:SetJustifyH("LEFT")
    text:SetJustifyV("TOP")
    f.text, f.content, f.scroll = text, content, scroll

    if type(UISpecialFrames) == "table" then
        UISpecialFrames[#UISpecialFrames + 1] = "TigerioForeverToolboxChangelog"
    end
    return f
end

function toolbox.toggleChangelog()
    if not window then window = createWindow() end
    if window:IsShown() then window:Hide(); return end
    window:Show()
    window:Raise()
    render()
end
