# 架构与开发说明

> 适用版本：v0.2.1（Godot 4.8 · GDScript · Windows / Steam 目标平台）

本文档由旧版内部流程文档（原 `.factory/library/` 与 `openspec/`）中仍然有效的内容迁移整理而来，描述**当前版本**的架构、玩法流程、数据格式、存档兼容规则与验证方法。

---

## 1. 技术栈与运行

| 项 | 内容 |
|----|------|
| 引擎 | Godot 4.8 stable（标准版，非 .NET） |
| 语言 | GDScript |
| 平台 | Windows 10/11 64-bit（目标：Steam） |
| 主场景 | `res://scenes/MainMenu.tscn` |
| 存档 | JSON，`user://saves/save_<1..3>.json` |
| Steam | GodotSteam（GDExtension，未配置时静默跳过） |

快速启动检查：

```powershell
godot --headless --path . --quit-after 10
```

---

## 2. 目录结构

```
project.godot          # 项目配置（4.8，autoload 列表、全局主题 gui/theme/custom）
default_bus_layout.tres # 音频总线布局（Master → Music / SFX）
scenes/                # MainMenu / NewGame / LoadGame / Settings / Game / GameOver / WeeklySummary
scripts/               # Autoload 单例 + 场景脚本
data/
  events/events.json   # 55 个事件、166 个选项（moderation 16 / drama 17 / growth 22）
  dialogues/dialogues.json # 54 条群聊对话（major + turns）
  balance_reference.md # 数值参考
resources/             # theme.tres、audio/（BGM+SFX+CREDITS.md）、字体（手动放置）、Steam 设计稿
docs/                  # 架构与开发说明（本文档）
CHANGELOG.md           # 版本更新记录
```

---

## 3. Autoload 单例

| 单例 | 职责 |
|------|------|
| `GameState` | 四指标（成员/士气/声望/活跃）、天数、群名与等级、节奏模式与累计器、自然回落、失败/通关/评级（S/A/B/C/D）、`stats_changed` / `day_advanced` / `game_over` / `victory_reached` / `pacing_changed` 等信号 |
| `EventManager` | 加载事件库、每天刷出 2~3 项待处理事件（优先不同分类）、`resolve_event` / `ignore_event`、延迟后果、`inbox_updated` 等信号 |
| `MemberGenerator` | 程序化成员名单、稳定身份、`member_joined` / `member_left` 信号 |
| `ModerationManager` | 临时/永久封禁、踢出、邀请、入群申请、开放注册与观察期、群规、置顶、管理员任命与自主行动、撤销、全员禁言、管理日志信号 |
| `VoteManager` | 群投票创建、NPC 投票、计票与结果执行、`on_day_advanced` |
| `ContentProvider` | 读取 `dialogues.json`，按事件 id 提供对话数据 |
| `SaveManager` | 3 槽存档读写、`shell_state` 传递、存档摘要、`auto_save` |
| `NotificationManager` | 瞬时通知/提示 |
| `SteamManager` | 成就与云存档适配（未初始化 Steam 时静默跳过） |
| `UnlockManager` | 等级解锁 |
| `AudioManager` | BGM（main/day/win/lose）交叉淡入淡出、8 声道 SFX 池与流缓存、Master/Music/SFX 三路音量并持久化到 `user://audio_settings.cfg` |

**成员数一致性**：`GameState.member_count` 必须始终等于 `MemberGenerator.get_member_count()`。`Game.gd` 在邀请、审批、封禁、踢出、成员事件结果（`_change_roster_size`）、过期恢复等路径都会同步；`ModerationManager` 的封禁/踢出/恢复也会写回该值。

---

## 4. 主流程

### 4.1 场景流

```
MainMenu ──新游戏──▶ NewGame（输入群名，选择存档位）──▶ Game
    │                                                   │
    └──继续游戏──▶ LoadGame ──选择存档──▶ Game           ├─ 30 天结束/失败 ─▶ GameOver ─▶ NewGame / MainMenu
                                          WeeklySummary（第 7/14/21/28 天叠加在 Game 之上）
```

- **NewGame**：选择空存档位直接开始；已有存档需确认覆盖。开始新游戏时依次重置 `SaveManager.clear_pending_shell_state()`、`GameState.initialize_new_game(group_name)`、`MemberGenerator.initialize_group(50)`、`ModerationManager.reset()`、`VoteManager.reset()`、`EventManager.reset()`。
- **LoadGame**：`SaveManager.load_game(slot)` 恢复各状态域并把 `shell_state` 交给下一场景的 `Game._ready`。
- **GameOver**：读取 `GameState.last_ending` / `last_grade`，展示通关评级或失败结局（`Group Disbanded` / `Group Empty`）。

### 4.2 Game.gd（程序化 UI）

`scenes/Game.tscn` 仅保留根 Control + 脚本；全部界面由 `scripts/Game.gd` 构建：

- **顶栏**：群名、第 X/30 天 · Lv.、四项指标卡（数值、进度条、变化闪烁）、待处理按钮、节奏按钮（暂停/正常/加速）与进度条、结束今天 ›、菜单。
- **左侧群聊流**：日头、环境闲聊（不重复发言人）、事件对话气泡（`major` 多轮）、可处理事件气泡（「处理 ›」）、处理结果卡、日结算摘要卡；自动滚到底部。
- **右侧分页**：`events`（待处理卡、效果预览、放任、今日记录）、`members`（搜索、邀请、详情卡操作、成员列表）、`requests`（开放注册、申请审批、观察期名单）、`rules`（群规增删改、置顶管理）、`log`（管理日志与撤销）；私聊 `dm` 由成员详情卡「私聊」进入（不在顶部分页按钮中）。

`Game._ready()` 启动顺序：

1. 构建 UI、连接信号；记录 `_day_start_stats`。
2. 取 `SaveManager.get_shell_state()`：
   - `format >= 2` → 尝试 `_load_shell_state(shell)` 恢复群聊流、已处理事件、私聊、管理员日志、当前分页等；
   - 恢复失败或旧格式标记（`{"format":2,"feed_items":[]}`）→ `_start_fresh_feed()` 用当天待处理事件重建群聊流；
   - 仅全新游戏（无任何存档状态）才弹出新手引导弹窗。

### 4.3 一天的生命周期

`Game._on_next_day_pressed()` → 有未处理事件时弹确认（「再想想 / 结束并进入明天」）→ `_do_advance_day()` → `GameState.advance_day()`：

1. `current_day += 1`，对高于 50 的士气/声望/活跃执行一次自然回落（见 §5）。
2. `EventManager.check_delayed_consequences()`，发出 `day_advanced`。
3. `Game._on_day_advanced(new_day)`：
   - 当天遗留的待处理事件逐条 `_ignore_event(iid, true)`（按放任扣分，不弹 toast）；
   - `ModerationManager.on_day_advanced()`（封禁/注册到期、观察期晋升、管理员自主行动、禁言到期等）与 `VoteManager.on_day_advanced()`；
   - 若全局禁言生效，额外 `activity -5`；
   - `new_day > 30` → `GameState.complete_game()`（计算评级并触发 `victory_reached`）并返回；
   - 追加前一天的日结算摘要卡；
   - 重置每日记录（`_day_resolved` / `_day_ignored` / `_encouraged_today`）、记录新一天 `_day_start_stats`、重置节奏累计器、推入日头与新一天闲聊、刷出 2~3 件事件；
   - 自动存档；`new_day % 7 == 0` 时弹出周报（打开期间暂停自动节奏，关闭后恢复原节奏）。

### 4.4 节奏控制

- `pause`（默认）：`interval = 0`，只能手动「结束今天」。
- `normal`：40 秒/天；`fast`：15 秒/天。
- `Game._process(delta)` 在游戏活跃、未触发结局、无弹窗/周报时调用 `GameState.tick_pacing(delta)`；累计到间隔即调用 `advance_day()`（未处理事件同样按放任结算）。
- 结束或失败后不再推进时间；`_save_game()` 在 `_ending_triggered` 或 `current_day > 30` 时直接跳过，避免结算过程覆盖最后一天的存档，便于重试。

### 4.5 事件处理

- **刷出**：`EventManager.surface_day_events(members)` 每天刷出 `MIN_ITEMS_PER_DAY=2`~`MAX_ITEMS_PER_DAY=3` 件，优先选择与已刷出事件不同的分类（moderation / drama / growth）。
- **实例身份**：每个实例有唯一 `instance_id`（`<id>_d<day>_<usec>_<rand>`）及 `member1_id/member1_name/member2_id/member2_name`、`dialogue` 数据。
- **选项效果**：`outcomes` 中 `stat`/`amount` 立即生效；`stat == "member_count"` 走 `Game._change_roster_size` 真实增减成员；带 `delayed` 的 outcome 进入延迟后果队列。
- **动作派发** `Game._dispatch_action`：`add_rule`、`edit_rule`、`remove_rule`、`temp_ban`、`kick`、`global_mute`、`trigger_vote`。
- **放任**：每件按分类扣 4 点：`moderation → reputation`、`drama → morale`、`growth → activity`。
- 宣传类事件（`PUBLICITY_EVENT_IDS`）触发 `ModerationManager.trigger_publicity_surge()`（3~7 条入群申请）。

---

## 5. 数值规则

- **初始值**：成员 50、士气 60、声望 50、活跃 40。
- **自然回落**（每次日推进一次）：士气/声望/活跃高于基线 50 时，`stat -= max(1, round((stat - 50) * 0.25))`；不高于 50 不回落；成员数不回落。
- **等级**：按累计 `member_days` 阈值 100 / 300 / 600 / 1000 / 1500 / 2100 / 2800 / 3600 / 4500 / 5500 / 6600 升到 Lv.2~12。
- **通关**：经营满 30 天，`score = morale + reputation + activity + min(member_count, 100)`（上限 400）；评级 S ≥ 350、A ≥ 300、B ≥ 250、C ≥ 190、其余 D。
- **失败**：士气 0 → `Group Disbanded`；成员数 0 → `Group Empty`。
- **黄金时代成就**：`member_count >= 50` 且士气/声望/活跃均 ≥ 90（每次运行仅触发一次）。

---

## 6. 数据文件

### `data/events/events.json`

```json
{
  "events": [
    {
      "id": "event_id",
      "title": "标题",
      "text": "叙述，可含 {member1} / {member2} 占位符",
      "category": "moderation | drama | growth",
      "choices": [
        {
          "text": "选项文本",
          "outcomes": [{"stat": "morale", "amount": 5}],
          "action": {"type": "add_rule", "text": "新群规"}
        }
      ]
    }
  ]
}
```

- 当前内容：55 个事件 / 166 个选项；分类 moderation 16、drama 17、growth 22。
- `action` 可选，支持类型见 §4.5。

### `data/dialogues/dialogues.json`

由 `ContentProvider` 读取，键为事件 id，含 `major`（是否重大事件）与 `turns`（多轮对话：说话人角色、文本等）。缺少对话时事件仍可正常以单条消息展示。

---

## 7. 管理域

- **成员**：`MemberGenerator` 生成 6 种性格（助人型、潜水员、争议制造者、意见领袖、暖心支持、捣蛋鬼等），包含用户名、头像种子、活跃度、入群天数、心情。
- **禁言/封禁**：`apply_temp_ban(member_id, days)`（立即移出名单，到期日 `current_day + days` 自动恢复原身份）、`apply_permanent_ban`（永不过期，`get_ban_remaining_days` 返回 9999）、`kick_member`（永久移出并记入 `kick_log`）。
- **邀请/申请**：`invite_newcomer()`（成员 +1，活跃 +3、士气 +2）；`add_join_request()` 在关闭注册时进入待审队列，在开放注册时自动加入并进入观察期；`approve_join_request`（活跃 +3、士气 +2，防重复）、`reject_join_request`。
- **开放注册**：`open_registration()` 持续 3 天；新成员进入 2 天只读观察期，`check_observer_promotions()` 在日推进时晋升为正式成员。
- **群规与置顶**：默认 3 条群规，支持 `add_rule` / `edit_rule` / `remove_rule`（保留 `rule_id`）；`pin_message` / `unpin_message`。
- **NPC 管理员**：`appoint_admin` / `revoke_admin`；管理员每天结束时按性格概率执行审批、短时封禁、置顶等行动，并通过带元数据的日志记录；玩家可在「记录」分页 `override_admin_action` 撤销（`_admin_pin_registry` 跟踪对应关系）。
- **全员禁言**：`apply_global_mute(days)`，期间屏蔽环境闲聊并在日推进时额外扣活跃；到期自动解除。
- **投票**：`VoteManager.create_vote(topic, options, result_action)`；NPC 按性格投票，到期计票并执行 `result_action`。

---

## 8. 持久化

- **存档版本**：`SaveManager` 写入 `version = "2.0.0"`，顶层字段：`timestamp`、`slot`、`game_state`、`members`、`achievements`、`event_state`、`moderation_state`、`vote_state`、`shell_state`。
- **shell_state（format 2）**：`feed_items`（最近 120 条）、`selected_event_id`、`resolved_ids`、`dm_active_member_id`、`dm_threads`、`selected_roster_member_id`、`day_resolved`、`day_ignored`、`day_start_stats`、`encouraged_today`、`admin_log`、`feed_id_counter`、`active_tab`。
- **自动存档**：处理事件、放任、日推进、菜单「立即保存」/返回主菜单/退出时触发（结局或第 31 天不写档）。
- **旧存档兼容**：
  - `SaveManager.load_game` 对缺少 `shell_state` 或 `format < 2` 的存档写入空格式 2 标记，`Game._ready` 据此重建群聊流且不重放新手引导；
  - `GameState.load_save_data`：缺少 `group_name` 回退默认群名；`pacing_mode` 中旧的 `normal` 归一为 `pause`（`fast` 保留）；忽略旧存档中的 `last_ending` / `last_grade` 并重置游戏活跃状态；
  - `achievements` 为 `{}`（旧格式）时按空数组处理；
  - 缺少 `moderation_state` / `vote_state` 时回退到默认规则与空状态；
  - 缺少 `event_state` 时兼容旧 `event_history`。

---

## 9. 验证方法

> 旧版说明：`python3` 在开发机上可能是 Windows Store 占位程序，不依赖 Python 验证脚本；本项目用 Godot 自身的 headless/场景入口做验证。

- **启动检查**：`godot --headless --path . --quit-after 10`，输出应仅含引擎横幅。
- **依赖 autoload 的验证脚本**：不要用裸 `godot --script`（可能不初始化 autoload），应把验证脚本做成场景，通过 `godot --headless --path . res://<harness>.tscn -- <mode>` 启动。
- **真实 UI 路径验证**：在场景树中递归查找目标 `Button` 并 `pressed.emit()` 驱动真实回调；`change_scene_to_file` 不能直接在 `_ready` 内调用（Parent node busy），需要 `call_deferred` 或等一帧。
- **跨场景切换的端到端测试**：`change_scene_to_file` 会释放当前场景节点，测试监视器需要挂到 `get_tree().root` 下（例如内嵌类 Node）才能存活到后续场景。
- **通关模拟策略**（30 天 headless 模拟，最近一次结果）：
  - `best`（按当前需求加权选最优）：Victory / S / 356
  - `choice0`（总选第一项）：Victory / A / 348
  - `random`：Victory / A / 338
  - `last`（总选最后一项）：Victory / B / 263
  - `idle`（全放任）：第 18 天士气归零，Group Disbanded
- **截图复查**：1280×720 全页面（游戏内 12 张 + 菜单/结局 8 张）与 1600×900 主界面/成员页。
- 临时验证脚本与截图不入库，验证完成后删除；回归时可按上述模式重建。

---

## 10. 已知限制与后续可做

- Steam 成就/云存档需手动安装 GodotSteam 并取消 `SteamManager.gd` 中相关注释后才能验证。
- 未导出 Windows 可执行文件；未在 1920×1080 下截图验证。
- 事件/对话内容为文字占位；Steam 商店图片与交易卡仍为 SVG 设计稿，上架前需转 PNG 上传（见 README「关于资源」）。
- 音频为本地 ACE Music V1 Flash 生成的纯音乐/音效，未做人工试听校音，仅通过响度、峰值与静音检测客观校验。

---

## 11. 音频与资源

### 音频总线与播放

- `default_bus_layout.tres` 定义 `Master → Music / SFX` 三条总线；`AudioManager` 启动时若发现总线缺失会自动补建。
- BGM 曲目表 `BGM_TRACKS`：`main`（`bgm_main.ogg`）、`day`（`bgm_day.ogg`）、`win`（`bgm_ending_win.ogg`）、`lose`（`bgm_ending_lose.ogg`）。`play_bgm(track, fade)` 用两个 `AudioStreamPlayer` 做交叉淡入淡出，加载时设置 `stream.loop = true`；`stop_bgm(fade)` 淡出停止。
- SFX 表 `SFX_PATHS`：`click` / `notification` / `achievement` / `error` / `positive` / `negative`，对应 `resources/audio/sfx_*.wav`；8 个播放声道轮转，首次使用才加载并缓存。
- 缺失的音频文件只 `push_warning` 一次并静默跳过；非默认 BGM 缺失时回退到 `main`。
- 音量接口：`set_bus_volume(bus, linear)` / `get_bus_volume(bus)`（`bus` 为 `Master` / `Music` / `SFX`），`set_master_volume` / `get_master_volume` 保留为 Master 别名。改动后 0.25 秒防抖写入 `user://audio_settings.cfg`，退出时补写。
- 场景接线：`MainMenu`/`NewGame`/`LoadGame`/`Settings` 播放 `main`；`Game._ready` 播放 `day`；`GameOver` 按结局播放 `win` 或 `lose`；`WeeklySummary` 弹出时播放 `notification`。交互音效分布在事件处理结果（按指标净变化选 positive/negative/notification）、放任、日推进、成就/黄金时代、入群申请、规则与置顶、私聊、管理员操作、菜单/分页/模态按钮等位置。

### 全局主题与图形资源

- `resources/theme.tres` 由 `project.godot` 的 `gui/theme/custom` 启用，配色与 `Game.gd` 的 `C_*` 常量一致（背景 `#0f1219`、面板 `#161b26`、强调 `#4f8cff` 等），覆盖 Label / Button / LineEdit / Panel / ScrollBar / HSlider / ProgressBar / PopupMenu / Tooltip / Separator。
- `project.godot` 的 `gui/theme/custom_font` 指向 `resources/fonts/LXGWWenKaiScreen.ttf` 的导入 uid（字体文件被 `.gitignore` 排除，需手动放置）。
- `icon.svg`、`resources/images/*.svg`、`resources/trading_cards/*.svg` 均为纯矢量（不依赖 emoji 字体），上架 Steam 前需转 PNG。
- SVG 内文案已转为矢量路径（字形来自 LXGW WenKai Screen，OFL 1.1）：Godot 使用的 ThorVG 不渲染 SVG `<text>` 元素，直接保留文字会在游戏/预览中丢失。
- 音频来源、提示词与种子见 `resources/audio/CREDITS.md`。
