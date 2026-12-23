# 更新记录

## v0.2.1 — 2026-12-23

### 音频
- 使用本地 ACE Music V1 Flash 生成 4 首 BGM（主菜单 / 经营日常 / 通关 / 失败结局）与 6 个音效（点击 / 通知 / 成就 / 正面 / 负面 / 错误），移除占位 `bgm_main_PLACEHOLDER.wav` 与 `generate_placeholder_audio.py`。
- 重写 `AudioManager`：新增 Music / SFX 音频总线（`default_bus_layout.tres`）、BGM 双声道交叉淡入淡出、8 声道 SFX 池与流缓存、三路音量（主 / 音乐 / 音效）并持久化到 `user://audio_settings.cfg`；修正旧版 `set_loop` 对 OGG 无效导致 BGM 不循环的问题。
- 修复 AudioManager 与设置页未被任何场景调用的问题：各场景 BGM 与主要交互音效（事件结果、放任、日推进、周报、成就、入群申请、规则/置顶、私聊、菜单与分页按钮等）已全部接入。
- 设置界面新增音乐音量、音效音量滑杆并同步当前音量。

### 资源
- 重写 `resources/theme.tres` 为与游戏界面一致的深色主题（Label / Button / LineEdit / Panel / ScrollBar / HSlider / ProgressBar / PopupMenu / Tooltip / Separator），并在 `project.godot` 中正式启用。
- 重绘 `icon.svg`、`resources/images/steam_capsule.svg`、`steam_library_capsule.svg` 与 5 张交易卡（去除 emoji 文本依赖，统一新配色）。
- 主菜单、读档、周报场景配色统一到新主题；新增 `resources/audio/CREDITS.md` 记录生成提示词与种子。

### 文档
- 更新 `README.md`、`docs/ARCHITECTURE.md`、`新手开发指南.md` 的音频与资源章节。

## v0.2.0 — 2026-12-23

### 引擎与工程
- 升级到 Godot 4.8（`project.godot` 特性标记 4.8 / Forward Plus）。
- 删除约 100 个旧版验证器场景与脚本（`scripts/*Verifier.gd`、`scenes/*Verifier.tscn`、`GameShellTester`、`tools/verify_*`）。
- 删除不再被引用的旧场景 `GameMenu`、`UrgentAlert`。
- 新增 `docs/ARCHITECTURE.md` 与 `CHANGELOG.md`；移除旧内部流程目录 `.factory/` 与旧设计文档 `openspec/`。

### 玩法流程
- 目标改为经营 30 天并按综合评分结算 S/A/B/C/D 评级；士气或成员数归零即失败。
- 节奏默认「暂停」，保留正常（40 秒/天）与加速（15 秒/天）自动推进，新增「结束今天 ›」与确认弹窗。
- 每天刷出 2~3 件事件（优先不同分类）；选项显示效果预览。
- 新增「放任」机制：手动放任或日终未处理，每件按分类扣 4 点（秩序→声望、纠纷→士气、发展→活跃）。
- 新增每日自然回落：高于 50 的士气/声望/活跃每天回落超出部分的 25%（至少 -1）。
- 第 7/14/21/28 天弹出周报（打开时暂停自动节奏）。

### 界面
- 重写 `Game.gd` / `Game.tscn`：程序化构建顶栏、群聊流与右侧分页（事件 / 成员 / 申请 / 群规 / 记录 / 私聊）。
- 新游戏支持输入群名；结局页支持通关评级与失败结局；主菜单版本号更新为 v0.2.0。
- 统一弹窗、Toast、按钮与输入框样式；长文本自动换行。

### 修复
- 修复保存群规时重建顺序触发无效延迟聚焦报错。
- 修复读档界面天数/等级显示为小数（`第2.0天`）。
- 修复旧存档载入时误弹新手引导；旧存档重建当天群聊流。
- 修复第 30 天结算时「放任」结算覆盖存档（写入第 31 天）的问题，结局后保留最后一天存档便于重试。
- 修复成员数事件结果未真实增减成员、成员离群消息重复推送、环境闲聊发言人重复等问题。

### 存档
- 存档版本 2.0.0；`shell_state` format 2 保存群聊流、已处理事件、私聊、管理员日志、当前分页等界面状态。
- 兼容 v1.0 / v1.5 旧存档（安全默认值、旧节奏归一化、不重放引导）。

### 文档
- 更新 `README.md`、`STEAM_STORE.md`、`data/balance_reference.md`、`新手开发指南.md` 至新流程与数值。
