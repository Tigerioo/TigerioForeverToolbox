# Tigerio’s Forever Toolbox v0.3.0

**Tigerio 的无限升级工具箱**：面向国服《魔兽世界：无限》（`Interface: 16001`）的**练级辅助、冒险准备与冒险编年史工具箱**。

> **v0.3.0 架构分工说明**：自 `v0.3.0` 起，原内置的全部界面与战斗 HUD 模块（铜金实战 HUD、全职业增益监控、独立安全小队、焦点框体、动作条、方形小地图、聊天过滤、背包冷却栏、通用窗口拖动与姓名板增强）已完整迁入独立旗舰 UI 插件 **[`TigerUI`](../TigerUI/README.md)（`/tui`）**。  
> 本插件瘦身聚焦核心强项，且**完整保留 `TigerioForeverToolboxDB` 中所有历史数据与编年史结构**——既 100% 兼容离线统计分析工具 [`tools/tigerio_stats`](tools/tigerio_stats)，又支持在 `TigerUI` 中随时一键只读无损导入旧 UI 配置。

## 核心功能模块

### 1. 练级与冒险准备（`/tft leveling` / `prof` / `dungeon` / `weapon`）
- **背包装备升级弹窗（GearHints + GearPopup）**：检测背包中可比较的更高装等候选装备，支持悬停对比、翻页切换与脱战安全一键换装。
- **专业进度追踪（ProfessionProgress）**：读取当前角色专业等级与升级参考进度，支持关闭提醒；同时加载 `ProfStar` 时自动退让聊天上限提醒，避免重复刷屏。
- **五人副本任务手册（DungeonGuide）**：内置副本任务线索与参考链接，支持只读接入 `QuestieDB` 查询候选任务与前置链。
- **武器大师查询（WeaponMasters）**：按武器类别与阵营快速查询主城武器大师位置。
- **商人自动化与邮箱助手**：访问商人时可开关自动出售灰色物品 / 自动修理装备；邮箱发件栏提供同账号角色与好友快捷选择。

### 2. 冒险编年史（`/tft cal` / `map` / `party` / `luck`）
- **升级日历（PlayedTime + Calendar）**：按日记录在线时长与每级升级时间，支持导入 `AdventureJournal` 历史升级记录。
- **地图时长统计（MapTime）**：统计当前角色在各地图的累计停留时间。
- **同行记录（Companions）**：记录五人小队同行队友与当前好友状态。
- **奇珍图鉴小游戏（LuckCatalog / LuckCore）**：本地虚拟收藏与碎片抽卡保底小游戏。
- **本地成长遥测（Telemetry）**：记录升级与装备变化快照，供 [`tools/tigerio_stats`](tools/tigerio_stats) 离线导出与统计分析。

### 3. 生态协作与旧命令引导
- 自动同步 `TigerUI_API.GetThemeTokens()` 配色，与 `TigerUI` 保持一致视觉风格。
- 输入旧 UI 命令（`/tfthud`、`/tftui`、`/tft hud`、`/tft buff`、`/tft ui`、`/tft bars`、`/tft chat`、`/tft layout`、`/tft move`）时：若已安装 `TigerUI` 将自动跳转至对应 `/tui` 设置页；未安装时打印清晰迁移引导。

## 安装与常用命令

将 `TigerioForeverToolbox` 目录放入客户端 `Interface/AddOns/TigerioForeverToolbox/`，启用后使用：

- `/tft` — 打开 / 关闭工具箱主窗口
- `/tft leveling | prof | dungeon | weapon` — 练级辅助 / 专业进度 / 副本任务 / 武器大师
- `/tft cal | map | party | luck` — 升级日历 / 地图时长 / 同行记录 / 奇珍图鉴
- `/tft profile | log | debug` — 配置方案 / 更新日志 / 共存诊断

## 验证状态

- **本地自动化验证**：`luajit tools/verify_addon.lua`（TOC 校验、10 个保留页面、历史数据保真、`ProfStar` 退让与 `TigerUI` 跳转协作）与 `python3 -m unittest discover -s tools/tigerio_stats` 全部通过。
- **游戏客户端实机验收**：当前环境未挂载无限服客户端目录，仍待实机客户端最终验收。
