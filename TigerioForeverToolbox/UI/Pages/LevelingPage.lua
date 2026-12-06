-- Leveling & daily QoL controls (exposes previously always-on modules with explicit user switches).
local _, toolbox = ...
local DB = toolbox.DB
local Safe = toolbox.Safe
local SchemaForm = toolbox.SchemaForm

local page = SchemaForm.CreatePage({
    pageKey   = "leveling",
    frameName = "TigerioForeverToolboxLevelingConfig",
    title     = "练级与日常辅助",
    subtitle  = "装备提示、姓名板标识、商店自动化与邮箱助手",
    left = {
        {type = "header", title = "练级感知与姓名板"},
        {
            type = "toggle", label = "背包装备升级弹窗提醒",
            get = function() return toolbox.getGearHintsEnabled and toolbox.getGearHintsEnabled() end,
            set = function(v) return toolbox.setGearHintsEnabled and toolbox.setGearHintsEnabled(v) end,
        },
        {
            type = "toggle", label = "任务怪姓名条着色高亮",
            get = function() return toolbox.getQuestPlateColorEnabled and toolbox.getQuestPlateColorEnabled() end,
            set = function(v)
                local ok, r = toolbox.setQuestPlateColorEnabled(v)
                if ok then DB.RecordOption("globalUI", "questPlateColor", v) end
                return ok, r
            end,
        },
        {
            type = "toggle", label = "服务 NPC 标签（旅店 / 银行 / 飞行 / 训练师）",
            get = function() return toolbox.getServiceHintsEnabled and toolbox.getServiceHintsEnabled() end,
            set = function(v) return toolbox.setServiceHintsEnabled and toolbox.setServiceHintsEnabled(v) end,
        },
        {type = "note", text = "注：与 TigerUI 同开时，若 TigerUI 已开启同类姓名板提示会自动退让避免重复。", height = 34},
        {type = "header", title = "窗口自由拖动"},
        {
            type = "button", width = 180, text = "切换通用窗口移动 (/tft move)",
            onClick = function()
                if type(toolbox.toggleFrameMove) == "function" then toolbox.toggleFrameMove() end
                return true
            end,
        },
        {
            type = "button", width = 180, text = "清除自定义窗口位置",
            onClick = function()
                if type(toolbox.resetFrameMoves) == "function" then toolbox.resetFrameMoves() end
                return true, "已清除本角色自定义窗口位置（重载界面生效）"
            end,
        },
    },
    right = {
        {type = "header", title = "商店自动化"},
        {
            type = "toggle", label = "访问商人时自动出售灰色物品",
            get = function()
                local o = toolbox.getMerchantOptions and toolbox.getMerchantOptions()
                return Safe.tableOK(o) and Safe.field(o, "sellJunk") == true
            end,
            set = function(v)
                local ok, r = toolbox.setMerchantOption("sellJunk", v)
                if ok then DB.RecordOption("merchant", "sellJunk", v) end
                return ok, r
            end,
        },
        {
            type = "toggle", label = "访问商人时自动修理装备",
            get = function()
                local o = toolbox.getMerchantOptions and toolbox.getMerchantOptions()
                return Safe.tableOK(o) and Safe.field(o, "autoRepair") == true
            end,
            set = function(v)
                local ok, r = toolbox.setMerchantOption("autoRepair", v)
                if ok then DB.RecordOption("merchant", "autoRepair", v) end
                return ok, r
            end,
        },
        {type = "header", title = "邮箱与聊天效率"},
        {
            type = "toggle", label = "发件栏显示同账号角色与好友快捷选择",
            get = function() return toolbox.getMailRecipientsEnabled and toolbox.getMailRecipientsEnabled() end,
            set = function(v) return toolbox.setMailRecipientsEnabled and toolbox.setMailRecipientsEnabled(v) end,
        },
        {
            type = "button", width = 160, text = "打开聊天关键词过滤",
            onClick = function()
                if type(toolbox.toggleChatFilter) == "function" then toolbox.toggleChatFilter() end
                return true
            end,
        },
    },
})

toolbox.toggleLevelingConfig = page.toggle
