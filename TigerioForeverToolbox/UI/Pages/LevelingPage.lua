-- Leveling & daily QoL controls for TigerioForeverToolbox v0.3.0.
-- Interface, Combat HUD, Minimap, ActionBars, Nameplates, and ChatFilter now live in TigerUI.
local _, toolbox = ...
local DB = toolbox.DB
local Safe = toolbox.Safe
local SchemaForm = toolbox.SchemaForm

local page = SchemaForm.CreatePage({
    pageKey   = "leveling",
    frameName = "TigerioForeverToolboxLevelingConfig",
    title     = "练级与日常辅助",
    subtitle  = "背包装备升级弹窗、商人自动化、邮箱快捷收件人与插件协作入口",
    left = {
        {type = "header", title = "装备与练级辅助"},
        {
            type = "toggle", label = "背包装备升级弹窗提醒（支持一键换装）",
            get = function() return toolbox.getGearHintsEnabled and toolbox.getGearHintsEnabled() end,
            set = function(v) return toolbox.setGearHintsEnabled and toolbox.setGearHintsEnabled(v) end,
        },
        {
            type = "toggle", label = "发件栏显示同账号角色与好友快捷选择",
            get = function() return toolbox.getMailRecipientsEnabled and toolbox.getMailRecipientsEnabled() end,
            set = function(v) return toolbox.setMailRecipientsEnabled and toolbox.setMailRecipientsEnabled(v) end,
        },
        {type = "note", text = "专业进度、副本任务与武器大师请直接点击左侧导航栏查看；若同时安装 ProfStar，专业上限聊天提醒会自动退让避免重复。", height = 46},
        {type = "header", title = "界面与战斗 HUD 模块说明"},
        {type = "note", text = "v0.3.0 起，战斗 HUD、全职业增益监控、单位与小队框体、动作条、方形小地图与按钮合并、聊天过滤及姓名板增强已完整迁入独立旗舰 UI 插件 TigerUI。", height = 56},
        {
            type = "button", width = 200, text = "打开 TigerUI 界面配置 (/tui)",
            onClick = function()
                if type(_G.TigerUI_API) == "table" and type(_G.TigerUI_API.OpenConfig) == "function" then
                    if toolbox.Shell then toolbox.Shell.Close() end
                    pcall(_G.TigerUI_API.OpenConfig)
                    return true
                end
                return false, "未检测到 TigerUI 插件，请安装并启用 TigerUI 后输入 /tui"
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
        {type = "header", title = "冒险编年史与外部统计"},
        {type = "note", text = "升级日历、地图时长、同行记录、奇珍图鉴与本地成长遥测均保持原样记录在 TigerioForeverToolboxDB 中，100% 兼容离线统计工具 tools/tigerio_stats。", height = 54},
    },
})

toolbox.toggleLevelingConfig = page.toggle
