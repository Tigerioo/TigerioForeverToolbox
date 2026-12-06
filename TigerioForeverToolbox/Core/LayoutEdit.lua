-- Unified Layout Edit Mode: unlock/lock and reset all movable toolbox frames in one click.
local _, toolbox = ...
local Safe = toolbox.Safe
local Events = toolbox.Events

local LayoutEdit = {}
toolbox.LayoutEdit = LayoutEdit

local registry = {}
local order = {}
local editing = false
local banner

function LayoutEdit.Register(id, spec)
    if type(id) ~= "string" or type(spec) ~= "table" then return false end
    spec.id = id
    if not registry[id] then order[#order + 1] = id end
    registry[id] = spec
    return true
end

function LayoutEdit.List()
    local list = {}
    for _, id in ipairs(order) do list[#list + 1] = registry[id] end
    return list
end

function LayoutEdit.IsEditing()
    return editing
end

local function createBanner()
    local f = CreateFrame("Frame", "TigerioForeverToolboxLayoutBanner", UIParent)
    f:SetSize(460, 44)
    f:SetPoint("TOP", UIParent, "TOP", 0, -28)
    f:SetFrameStrata("DIALOG")
    f:EnableMouse(true)
    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetColorTexture(0.10, 0.075, 0.055, 0.94)
    local borderTop = f:CreateTexture(nil, "BORDER")
    borderTop:SetPoint("TOPLEFT"); borderTop:SetPoint("TOPRIGHT"); borderTop:SetHeight(1)
    borderTop:SetColorTexture(0.72, 0.54, 0.25, 0.9)
    local borderBottom = f:CreateTexture(nil, "BORDER")
    borderBottom:SetPoint("BOTTOMLEFT"); borderBottom:SetPoint("BOTTOMRIGHT"); borderBottom:SetHeight(1)
    borderBottom:SetColorTexture(0.72, 0.54, 0.25, 0.9)

    local text = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    text:SetPoint("LEFT", 14, 0)
    text:SetText("布局编辑模式 · 拖动高亮框体调整位置")
    f.text = text

    local function makeBtn(xOffset, width, caption, onClick)
        local b = CreateFrame("Button", nil, f)
        b:SetSize(width, 24)
        b:SetPoint("RIGHT", xOffset, 0)
        local bbg = b:CreateTexture(nil, "BACKGROUND")
        bbg:SetAllPoints(); bbg:SetColorTexture(0.22, 0.16, 0.10, 0.96)
        local hl = b:CreateTexture(nil, "HIGHLIGHT")
        hl:SetAllPoints(); hl:SetColorTexture(0.9, 0.67, 0.25, 0.22)
        local label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        label:SetPoint("CENTER"); label:SetText(caption)
        b:SetScript("OnClick", onClick)
        return b
    end

    makeBtn(-12, 86, "完成并锁定", function() LayoutEdit.SetEditing(false) end)
    makeBtn(-104, 72, "全部复位", function() LayoutEdit.ResetAll() end)
    f:Hide()
    return f
end

function LayoutEdit.SetEditing(enable)
    enable = enable == true
    if enable and Safe.inCombat() then return false, "战斗中无法进入布局编辑模式" end
    if not enable and Safe.inCombat() then
        Events.RunOutOfCombat("LayoutEdit.Lock", function() LayoutEdit.SetEditing(false) end)
    end
    editing = enable
    local activeCount = 0
    for _, id in ipairs(order) do
        local item = registry[id]
        if item and type(item.setUnlocked) == "function" then
            if enable then
                local enabled = type(item.isEnabled) ~= "function" or Safe.call(item.isEnabled) == true
                if enabled then
                    local ok, res = pcall(item.setUnlocked, true)
                    if ok and res ~= false then activeCount = activeCount + 1 end
                end
            else
                pcall(item.setUnlocked, false)
            end
        end
    end
    if enable then
        if not banner then banner = createBanner() end
        banner.text:SetText(activeCount > 0
            and ("布局编辑模式 · 已解锁 " .. activeCount .. " 个框体")
            or "布局编辑模式 · 暂无可移动的已启用框体")
        banner:Show()
    elseif banner then
        banner:Hide()
    end
    Events.Emit("LAYOUT_EDIT_CHANGED", editing)
    return true
end

function LayoutEdit.Toggle()
    return LayoutEdit.SetEditing(not editing)
end

function LayoutEdit.ResetAll()
    if Safe.inCombat() then return false, "战斗中无法复位布局" end
    for _, id in ipairs(order) do
        local item = registry[id]
        if item and type(item.reset) == "function" then
            pcall(item.reset)
        end
    end
    Events.Emit("LAYOUT_EDIT_CHANGED", editing)
    return true
end

Events.RegisterEvent("LayoutEdit", "PLAYER_REGEN_DISABLED", function()
    if editing then
        editing = false
        if banner then banner:Hide() end
        Events.RunOutOfCombat("LayoutEdit.LockAfterCombat", function()
            for _, id in ipairs(order) do
                local item = registry[id]
                if item and type(item.setUnlocked) == "function" then pcall(item.setUnlocked, false) end
            end
            Events.Emit("LAYOUT_EDIT_CHANGED", false)
        end)
        Events.Emit("LAYOUT_EDIT_CHANGED", false)
    end
end)
