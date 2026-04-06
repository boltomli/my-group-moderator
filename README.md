# 群主模拟器 · Group Owner Simulator

> 扮演网络论坛某半私密群组的版主，处理日常事件，维护群组秩序。

一款基于 Godot 4 的文字模拟休闲游戏，目标平台 Steam（Windows）。

---

## 游戏简介

你是一个公开论坛某半私密群组的 mod。

每天群里都会发生各种事情——有人发布可疑链接、群员互相争吵、网红突然推荐了你的群、核心成员无声退群……你需要做出决策，在混乱中维持群组的活力与秩序。

**四项核心指标**同时影响群组命运：

| 指标 | 说明 |
|------|------|
| 👥 成员数 | 群组规模，归零则游戏结束 |
| ❤ 士气 | 群员对群组的认同感，归零则群组解散 |
| ⭐ 声望 | 群组在外部论坛的口碑 |
| 🔥 活跃度 | 每日消息频率与参与度 |

---

## 功能特性

- 🎲 **52+ 随机事件**，涵盖 moderation / drama / growth 三大类型
- 🧬 **程序化生成成员**，6 种性格（助人型、潜水员、争议制造者……）
- 🏆 **15+ Steam 成就**，从"第一天"到"黄金时代"
- 🔓 **等级解锁系统**，随群组成长解锁新管理功能
- 💾 **3 槽存档 + Steam 云同步**
- 📊 **每周总结弹窗**，定期复盘群组状态
- ⚠️ **紧急警报系统**，士气/成员数危机时强提醒

---

## 技术栈

| 项 | 内容 |
|----|------|
| 引擎 | Godot 4.2（GDScript） |
| 平台 | Windows（Steam） |
| Steam 集成 | GodotSteam（GDExtension） |
| 存档格式 | JSON（`user://saves/`） |
| 事件数据 | `data/events/events.json`（数据驱动，易扩展） |

---

## 快速开始

### 环境要求

- [Godot Engine 4.x](https://godotengine.org/download/windows/)（标准版，非 .NET）
- Windows 10/11 64-bit

### 运行步骤

```
1. 用 Godot 打开 project.godot
2. 将中文字体放入 resources/fonts/（见下方说明）
3. 按 F5 运行
```

### 中文字体（必须手动放置）

字体文件因体积较大不随代码入库，请自行下载并放到 `resources/fonts/`：

| 推荐字体 | 下载地址 | 授权 |
|---------|---------|------|
| 霞鹜文楷 | https://github.com/lxgw/LxgwWenKai/releases | OFL |
| Noto Sans SC | https://fonts.google.com/noto/specimen/Noto+Sans+SC | OFL |

下载后文件路径示例：
```
resources/fonts/LXGWWenKaiScreen.ttf
```

### Steam 集成（可选）

Steam 相关功能（成就、云存档）在没有配置 GodotSteam 时会静默跳过，不影响本地游戏运行。配置方法见 [`STEAM_SETUP.md`](STEAM_SETUP.md)。

---

## 项目结构

```
my-group-mod/
├── scripts/          # GDScript 逻辑（Autoload + 场景脚本）
├── scenes/           # Godot 场景文件（.tscn）
├── data/events/      # 事件库 JSON（可直接编辑扩展内容）
├── resources/
│   ├── audio/        # 音效 WAV（占位已生成）
│   ├── fonts/        # 中文字体（需手动放置，已 gitignore）
│   ├── images/       # Steam 商店图片（SVG 设计稿）
│   └── trading_cards/# Steam 交易卡（SVG 设计稿）
├── addons/godotsteam/ # Steam 插件（需手动放置，已 gitignore）
├── export/           # 导出产物目录（已 gitignore）
├── STEAM_SETUP.md    # Steam 插件配置说明
├── STEAM_STORE.md    # Steam 商店页面文案
└── 新手开发指南.md    # 面向新手的完整操作说明
```

---

## 新手？

如果你是 Godot 开发新手，请先阅读 **[新手开发指南.md](新手开发指南.md)**，里面包含：

- 如何安装 Godot（5 分钟）
- 如何添加中文字体
- 如何生成 BGM（WAV 转 OGG）
- 如何配置 Steam 集成
- 如何导出 Windows 可执行文件
- 常见报错 FAQ

---

## License

本项目使用 **CC BY-NC-SA 4.0**（知识共享 署名-非商业性使用-相同方式共享 4.0 国际）。

- ✅ 可自由学习、修改、制作 mod、非商业分发
- ❌ 不可用于任何商业目的（包括换皮上架销售）
- 📋 修改后的衍生作品须使用相同协议发布，并注明原作者

详见 [LICENSE](LICENSE) 文件 · 协议全文：https://creativecommons.org/licenses/by-nc-sa/4.0/deed.zh

---

## 关于占位资源

| 资源类型 | 状态 | 说明 |
|---------|------|------|
| 音效 WAV | ✅ 可用占位 | PowerShell 生成的正弦波音效 |
| BGM OGG | ⚠️ 需转换 | 见 `新手开发指南.md` 第 5 节 |
| Steam 图片 | ⚠️ SVG 设计稿 | 需转 PNG 后上传 Steamworks |
| 交易卡 | ⚠️ SVG 设计稿 | 需转 PNG 后上传 Steamworks |
| 中文字体 | ⚠️ 需手动下载 | 见上方字体说明 |
