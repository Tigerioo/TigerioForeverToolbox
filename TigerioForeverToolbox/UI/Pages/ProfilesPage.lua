-- Configuration Profile management page: switch, create, copy, delete, and reset shared UI profiles.
local _, toolbox = ...
local Safe = toolbox.Safe
local DB = toolbox.DB
local Events = toolbox.Events
local Widgets = toolbox.Widgets

local window, message

local render
local function perform(fn, ...)
    if Safe.inCombat() then message = "战斗中无法调整方案"; render(); return end
    local ok, success, reason = pcall(fn, ...)
    if not ok or success == false then
        message = Safe.text(reason, "操作失败")
    else
        message = Safe.text(reason, "已更新配置方案")
    end
    render()
end

local function createWindow()
    local f = toolbox.createNativeWindow("TigerioForeverToolboxProfiles", "Tigerio 的无限升级工具箱", 800, 540, "profiles")
    Widgets.Label(f, 28, 40, "配置方案（Profile）", "GameFontNormalLarge")
    local sub = Widgets.Label(f, 225, 46, "多角色共享界面、动作条、商店与练级设置；HUD 技能与增益监控仍按角色独立保存", "GameFontHighlightSmall", 545)
    sub:SetTextColor(0.72, 0.67, 0.58)
    Widgets.Divider(f, 22, 74, 755)
    Widgets.Section(f, 18, 86, 372, 396)
    Widgets.Section(f, 402, 86, 380, 396)

    Widgets.Label(f, 34, 102, "已有方案（点击切换）", "GameFontNormal")
    f.currentLabel = Widgets.Label(f, 34, 126, "", "GameFontHighlightSmall", 340)
    f.rows = {}

    Widgets.Label(f, 418, 102, "新建方案（复制当前设置）", "GameFontNormal")
    f.nameBox = Widgets.EditBox(f, 200, 24)
    f.nameBox:SetPoint("TOPLEFT", 418, -128)
    f.nameBox:SetMaxLetters(32)
    local createBtn = Widgets.Button(f, 88, 24, "新建并启用", function()
        local name = f.nameBox:GetText()
        if not Safe.readable(name) then message = "请输入方案名称"; render(); return end
        perform(DB.CreateProfile, name)
        f.nameBox:SetText("")
    end)
    createBtn:SetPoint("TOPLEFT", 628, -128)
    f.nameBox:SetScript("OnEnterPressed", function() createBtn:Click() end)

    Widgets.Label(f, 418, 182, "方案维护", "GameFontNormal")
    local note = Widgets.Label(f, 418, 206, "新建小号首次登录时自动绑定 Default 方案并同步界面设置；你也可以为特定角色创建专属方案。", "GameFontHighlightSmall", 344)
    note:SetTextColor(0.72, 0.67, 0.58)

    local applyBtn = Widgets.Button(f, 160, 26, "重新应用当前方案", function()
        perform(DB.ApplyProfileToModules)
    end)
    applyBtn:SetPoint("TOPLEFT", 418, -262)

    local resetBtn = Widgets.Button(f, 160, 26, "恢复当前方案默认设置", function()
        perform(DB.ResetProfile)
    end)
    resetBtn:SetPoint("TOPLEFT", 418, -298)

    f.status = Widgets.Label(f, 24, 496, "", "GameFontHighlightSmall", 740)
    f:Hide()
    return f
end

render = function()
    if not window or not window:IsShown() then return end
    local active = DB.GetActiveProfileName()
    local names = DB.ListProfiles()
    local locked = Safe.inCombat()
    window.currentLabel:SetText("当前角色正在使用：" .. active)

    for index, name in ipairs(names) do
        local row = window.rows[index]
        if not row then
            row = CreateFrame("Frame", nil, window)
            row:SetSize(340, 28)
            row:SetPoint("TOPLEFT", 34, -154 - (index - 1) * 32)
            row.selectBtn = Widgets.Button(row, 198, 26, "", nil)
            row.selectBtn:SetPoint("LEFT", 0, 0)
            row.copyBtn = Widgets.Button(row, 62, 26, "复制", nil)
            row.copyBtn:SetPoint("LEFT", 204, 0)
            row.delBtn = Widgets.Button(row, 62, 26, "删除", nil)
            row.delBtn:SetPoint("LEFT", 272, 0)
            window.rows[index] = row
        end
        local profileName = name
        local isCurrent = (profileName == active)
        row.selectBtn.caption:SetText(profileName .. (isCurrent and "  [当前]" or ""))
        Widgets.SetButtonActive(row.selectBtn, isCurrent)
        row.selectBtn:SetScript("OnClick", function() perform(DB.SetProfile, profileName) end)
        row.copyBtn:SetScript("OnClick", function() perform(DB.CopyProfile, profileName) end)
        row.delBtn:SetScript("OnClick", function() perform(DB.DeleteProfile, profileName) end)
        if locked then
            row.selectBtn:Disable(); row.copyBtn:Disable(); row.delBtn:Disable()
        else
            row.selectBtn:Enable()
            if isCurrent then row.copyBtn:Disable() else row.copyBtn:Enable() end
            if isCurrent or profileName == "Default" then row.delBtn:Disable() else row.delBtn:Enable() end
        end
        row:Show()
    end
    for i = #names + 1, #window.rows do window.rows[i]:Hide() end
    window.status:SetText(message or (locked and "战斗中无法切换方案" or ""))
end

function toolbox.toggleProfilesPage()
    if not window then window = createWindow() end
    if window:IsShown() then window:Hide(); return end
    message = nil
    window:Show()
    render()
end

Events.On("ProfilesPage", "PROFILE_CHANGED", render)
Events.RegisterEvent("ProfilesPage", "PLAYER_REGEN_ENABLED", function() message = nil; render() end)
Events.RegisterEvent("ProfilesPage", "PLAYER_REGEN_DISABLED", render)
