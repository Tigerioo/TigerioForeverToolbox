-- Unified Interface & Action Bars settings page (replaces legacy GlobalUIConfig.lua).
-- Consolidates ActionBarStyle + ActionBarRows into a mutually exclusive 3-way selector,
-- consolidates GroupStyle + PartyFrames into a mutually exclusive 3-way selector,
-- and exposes TopBuffScale, FocusFrame, BagCooldown, and unified Layout Edit Mode.
local _, toolbox = ...
local Safe = toolbox.Safe
local DB = toolbox.DB
local LayoutEdit = toolbox.LayoutEdit
local SchemaForm = toolbox.SchemaForm

local page = SchemaForm.CreatePage({
    pageKey   = "globalui",
    frameName = "TigerioForeverToolboxGlobalUI",
    title     = "界面与动作条",
    subtitle  = "系统换肤、动作条模式、小队与焦点框体",
    left = {
        {type = "header", title = "系统界面美化"},
        {
            type = "toggle", label = "小地图铜金边框与按钮收纳",
            get = function() return toolbox.getMapStyleEnabled and toolbox.getMapStyleEnabled() end,
            set = function(v)
                local ok, r = toolbox.setMapStyleEnabled(v)
                if ok then DB.RecordOption("globalUI", "map", v) end
                return ok, r
            end,
        },
        {
            type = "toggle", label = "聊天框深色底与细边",
            get = function() return toolbox.getChatStyleEnabled and toolbox.getChatStyleEnabled() end,
            set = function(v)
                local ok, r = toolbox.setChatStyleEnabled(v)
                if ok then DB.RecordOption("globalUI", "chat", v) end
                return ok, r
            end,
        },
        {
            type = "toggle", label = "顶部经验条与底部装饰",
            get = function() return toolbox.getProgressStyleEnabled and toolbox.getProgressStyleEnabled() end,
            set = function(v)
                local ok, r = toolbox.setProgressStyleEnabled(v)
                if ok then DB.RecordOption("globalUI", "progress", v) end
                return ok, r
            end,
        },
        {
            type = "toggle", label = "系统菜单自定义样式",
            get = function() return toolbox.getMicroStyleEnabled and toolbox.getMicroStyleEnabled() end,
            set = function(v)
                local ok, r = toolbox.setMicroStyleEnabled(v)
                if ok then DB.RecordOption("globalUI", "micro", v) end
                return ok, r
            end,
        },
        {
            type = "toggle", label = "放大右上角系统增益图标",
            get = function() return toolbox.getTopBuffScaleEnabled and toolbox.getTopBuffScaleEnabled() end,
            set = function(v) return toolbox.setTopBuffScaleEnabled and toolbox.setTopBuffScaleEnabled(v) end,
        },
        {
            type = "stepper", label = "右上角增益倍率", min = 1.0, max = 1.6, step = 0.1,
            format = function(v) return string.format("%.1fx", v) end,
            get = function() return toolbox.getTopBuffScale and toolbox.getTopBuffScale() end,
            set = function(v) return toolbox.setTopBuffScale and toolbox.setTopBuffScale(v) end,
            disabled = function() return not (toolbox.getTopBuffScaleEnabled and toolbox.getTopBuffScaleEnabled()) end,
        },
        {type = "header", title = "战斗辅助框体"},
        {
            type = "toggle", label = "焦点框体替换（含施法与光环）",
            get = function()
                local o = toolbox.getFocusFrameOptions and toolbox.getFocusFrameOptions()
                return Safe.tableOK(o) and Safe.field(o, "enabled") == true
            end,
            set = function(v)
                local ok, r = toolbox.setFocusFrameEnabled(v)
                if ok then DB.RecordOption("focusFrame", "enabled", v) end
                return ok, r
            end,
        },
        {
            type = "toggle", label = "背包物品冷却栏",
            get = function() return toolbox.getBagCooldownEnabled and toolbox.getBagCooldownEnabled() end,
            set = function(v)
                local ok, r = toolbox.setBagCooldownEnabled(v)
                if ok then DB.RecordOption("bagCooldown", "enabled", v) end
                return ok, r
            end,
        },
    },
    right = {
        {type = "header", title = "动作条模式（三选一互斥）"},
        {
            type = "segmented",
            choices = {{"native", "暴雪原生"}, {"nativeStyle", "原生美化"}, {"customRows", "独立多行"}},
            btnWidth = 108, gap = 8,
            get = DB.GetActionBarMode,
            set = DB.SetActionBarMode,
        },
        {
            type = "toggle", label = "原生美化：默认淡隐隐藏",
            get = function()
                local o = toolbox.getActionBarOptions and toolbox.getActionBarOptions()
                return Safe.tableOK(o) and Safe.field(o, "hide") == true
            end,
            set = function(v)
                local ok, r = toolbox.setActionBarOption("hide", v)
                if ok then DB.RecordOption("actionBars", "styleHide", v) end
                return ok, r
            end,
            disabled = function() return DB.GetActionBarMode() ~= "nativeStyle" end,
        },
        {
            type = "toggle", label = "原生美化：鼠标悬停显示",
            get = function()
                local o = toolbox.getActionBarOptions and toolbox.getActionBarOptions()
                return Safe.tableOK(o) and Safe.field(o, "hover") == true
            end,
            set = function(v)
                local ok, r = toolbox.setActionBarOption("hover", v)
                if ok then DB.RecordOption("actionBars", "styleHover", v) end
                return ok, r
            end,
            disabled = function()
                if DB.GetActionBarMode() ~= "nativeStyle" then return true end
                local o = toolbox.getActionBarOptions and toolbox.getActionBarOptions()
                return not (Safe.tableOK(o) and Safe.field(o, "hide") == true)
            end,
        },
        {
            type = "segmented", label = "独立多行：显示行数",
            choices = {{1, "1 行"}, {2, "2 行"}, {3, "3 行"}, {4, "4 行"}, {5, "5 行"}},
            btnWidth = 62, gap = 6,
            get = function() return toolbox.getActionBarLayoutRows and toolbox.getActionBarLayoutRows() end,
            set = function(v)
                local ok, r = toolbox.setActionBarLayoutRows(v)
                if ok then DB.RecordOption("actionBars", "rows", v) end
                return ok, r
            end,
            disabled = function() return DB.GetActionBarMode() ~= "customRows" end,
        },
        {
            type = "toggle", label = "独立多行：鼠标悬停时显示",
            get = function() return toolbox.getActionBarHoverAll and toolbox.getActionBarHoverAll() end,
            set = function(v)
                local ok, r = toolbox.setActionBarHoverAll(v)
                if ok then DB.RecordOption("actionBars", "hoverAll", v) end
                return ok, r
            end,
            disabled = function() return DB.GetActionBarMode() ~= "customRows" end,
        },
        {type = "header", title = "小队框体模式（三选一互斥）"},
        {
            type = "segmented",
            choices = {{"native", "暴雪原生"}, {"style", "铜金边框"}, {"replace", "独立小队框体"}},
            btnWidth = 108, gap = 8,
            get = DB.GetPartyMode,
            set = DB.SetPartyMode,
        },
        {type = "note", text = "提示：所有框体（HUD / 增益监控 / 小队 / 焦点 / 冷却栏）均可在下方一键解锁拖动。", height = 28},
        {
            type = "button", width = 166,
            text = "进入布局编辑模式",
            dynamicText = function() return LayoutEdit.IsEditing() and "完成并锁定布局" or "进入布局编辑模式" end,
            onClick = LayoutEdit.Toggle,
        },
    },
})

toolbox.toggleGlobalUI = page.toggle
toolbox.onGlobalUIChanged = page.render
toolbox.onActionBarLayoutChanged = page.render
toolbox.onActionBarOptionsChanged = page.render

SLASH_TIGERIOGLOBALUI1 = "/tftui"
SlashCmdList.TIGERIOGLOBALUI = toolbox.toggleGlobalUI
