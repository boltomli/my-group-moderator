# 音频资源说明（CREDITS）

本目录下的背景音乐与部分音效由**本地运行的 ACE Music V1 Flash** 生成，再经 ffmpeg 裁剪、响度归一与转码。
其余 3 个需要毫秒级单发音的界面音效（`sfx_click` / `sfx_notification` / `sfx_error`）由 ffmpeg 直接合成，原因见下文「音效说明」。

- 生成工具：`acemusic 0.1.2 (ACE Music V1 Flash)`（本机 `D:\exp\ACE-Music-V1-Flash`，`target/release/acemusic.exe`）
- 本地模型：`lm-fp8`（vLLM FP8，8GB 显存自动配置）+ `dit` + `decoder`
- 输出规格：生成原始 48 kHz 立体声 WAV → 后处理为 OGG Vorbis（BGM，`-q:a 5`，48 kHz 立体声）或 16-bit PCM WAV（音效，48 kHz 立体声）
- 所有提示词均为英文（遵循官方 PROMPTING 指南：英文描述 + 仅含结构标签的歌词文件，模型判定为纯音乐无人声）

---

## 背景音乐（BGM）

共 4 首，均以固定种子可复现生成（`--duration` 为请求时长）。

### `bgm_main.ogg` — 主菜单 / 新游戏 / 读档 / 设置

| 项 | 值 |
|----|----|
| 用途 | 主菜单、新游戏、读档、设置界面 BGM（循环播放） |
| 时长 | 80.0 s（原始 79.96 s） |
| 生成种子 | `20261201` |
| 歌曲 ID | `15dd778a9faa4f5995fef372c6ca0633` |
| 模型计划 | 86 BPM · G major · 4/4 · 80 s |
| 响度 | -18.4 LUFS（后处理目标 `loudnorm=I=-18:TP=-2:LRA=11`），实际峰值 -2.6 dBFS |
| 听检描述 | 轻快治愈的 lo-fi / chillhop 纯音乐，Rhodes 电钢琴 + 松弛鼓机 + 饱满贝斯，能量平缓，适合主菜单 |

**描述（description）**
```text
Cozy lo-fi chillhop instrumental for a friendly online community hangout: warm Rhodes electric piano chords, mellow fingerpicked acoustic guitar, soft round bass, dusty boom-bap drums with brushed snare and subtle vinyl crackle, glockenspiel sparkles in the background. Relaxed, welcoming, hopeful mood, 84 BPM, gentle dynamics with a steady laid-back groove, clean warm mix, no vocals, instrumental.
```

**结构（lyrics-file）**
```text
[Intro - Warm Rhodes Chords and Vinyl Crackle]

[Groove A - Laid-back Boom-Bap Beat, Acoustic Guitar]

[Hook - Glockenspiel Melody, Full Warm Band]

[Groove B - Rhodes Solo, Soft Bass]

[Hook - Glockenspiel Melody, Guitar Answers]

[Outro - Rhodes Fades Out]
```

### `bgm_day.ogg` — 经营界面

| 项 | 值 |
|----|----|
| 用途 | 游戏经营主界面 BGM（循环播放，需要低干扰） |
| 时长 | 89.2 s（原始 89.16 s） |
| 生成种子 | `20261202` |
| 歌曲 ID | `6beca640bcf944cb9eeed19b4b5d74e9` |
| 模型计划 | 88 BPM · B major · 4/4 · 90 s |
| 响度 | -17.8 LUFS，实际峰值 -1.9 dBFS |
| 听检描述 | 温暖电钢琴 + 柔和 lo-fi hip-hop 鼓点 + 圆润贝斯，能量中低、动态平缓，不干扰阅读文字 |

**描述**
```text
Calm minimal lo-fi instrumental for focused browsing: soft muted electric piano chords, subtle lo-fi hip-hop drums with light swing, warm sub bass, distant soft vinyl texture, occasional sparse bell notes. Low-key, comforting, steady and not distracting, 88 BPM, medium-low energy, spacious mix, instrumental, no vocals.
```

**结构**
```text
[Intro - Muted Piano Chords, Soft Vinyl Hiss]

[Groove A - Light Lo-fi Drums, Warm Bass]

[Break - Sparse Bell Notes, Piano Only]

[Groove B - Full Steady Beat, Soft Keys]

[Outro - Piano Fades Out]
```

### `bgm_ending_win.ogg` — 通关结算

| 项 | 值 |
|----|----|
| 用途 | 经营满 30 天后通关评级画面 BGM（循环播放） |
| 时长 | 40.0 s |
| 生成种子 | `20261203` |
| 歌曲 ID | `4712db43e5c444b89a3e2025f71a1591` |
| 模型计划 | 111 BPM · G major · 4/4 · 40 s |
| 响度 | -17.2 LUFS，实际峰值 -1.5 dBFS |
| 听检描述 | 明亮合成器音色 + 原声吉他 + 轻快打击乐，温馨治愈、轻松愉悦，适合通关结算 |

**描述**
```text
Bright uplifting celebratory instrumental: warm grand piano melody, strummed acoustic guitar, lush soft strings, gentle handclaps and light live drums, sparkling glockenspiel. Joyful, proud and heartwarming feeling of a community that thrived for a month, 112 BPM, builds to a warm full final chord, clean bright mix, no vocals, instrumental.
```

**结构**
```text
[Intro - Solo Piano Warm Melody]

[Verse - Acoustic Guitar, Soft Strings]

[Chorus - Full Band, Handclaps, Glockenspiel, Strings Swell]

[Outro - Piano Final Chord Rings Out]
```

### `bgm_ending_lose.ogg` — 失败结局

| 项 | 值 |
|----|----|
| 用途 | 群组解散 / 人去楼空失败结局画面 BGM（循环播放） |
| 时长 | 40.0 s |
| 生成种子 | `20261204` |
| 歌曲 ID | `37d5364b8ee04f1db37a436df30c0f7d` |
| 模型计划 | 136 BPM · A♭ major · 4/4 · 40 s（实际听感为慢速钢琴独奏） |
| 响度 | -17.4 LUFS，实际峰值 -1.5 dBFS |
| 听检描述 | 慢速钢琴独奏，低沉空灵、伤感落寞，无欢快违和感，契合解散结局 |

**描述**
```text
Melancholic gentle instrumental: slow solo piano with soft felt tone, sparse cello lines, quiet ambient pads, subtle vinyl crackle, distant soft music box. Bittersweet, lonely but tender mood of a quiet empty room, 70 BPM, slow, sparse, soft mix, no vocals, instrumental.
```

**结构**
```text
[Intro - Felt Piano Sparse Chords]

[Verse - Cello Enters, Ambient Pad]

[Outro - Music Box Motif, Piano Fades Out]
```

**BGM 后处理（统一命令）**
```bash
ffmpeg -i <name>.wav -af "loudnorm=I=-18:TP=-2:LRA=11" -ar 48000 -ac 2 -c:a libvorbis -q:a 5 resources/audio/<name>.ogg
```
四首 BGM 在 `.import` 中设置了 `loop=true`，由 `AudioManager.play_bgm()` 交叉淡入淡出循环播放。

---

## 音效（SFX）

### 由 ACE Music 生成的 3 个

| 文件 | 用途 | 原始/成品时长 | 生成种子 | 歌曲 ID | 模型计划 | 后处理 | 听检描述 |
|------|------|--------------|---------|--------|---------|--------|---------|
| `sfx_achievement.wav` | 成就解锁、黄金时代、通关 | 5.0 s / 5.0 s | `20261303` | `b64d0cf8a0354f97849687d1d0564eaa` | 158 BPM · F major · 5 s（大乐队摇摆号角） | 首尾 15/120 ms 淡入淡出，`loudnorm=I=-15:TP=-1.5:LRA=7`，峰值 -1.5 dBFS | 约 4 秒欢快复古过关短乐（鼓、贝斯、合成器旋律），结尾干净 |
| `sfx_positive.wav` | 正面事件结果、鼓励成员、同意申请等 | 3.0 s / 2.86 s | `20261304` | `d62c69c8aa2c4446991cec4ab6c623d4` | 176 BPM · E major · 3 s | 裁去开头 0.14 s 静音，首尾 15/120 ms 淡入淡出，`loudnorm=I=-15:TP=-1.5`，峰值 -1.5 dBFS | 明亮上扬的合成钟琴级进，短促悦耳，典型 UI 成功提示音 |
| `sfx_negative.wav` | 负面事件结果、放任不管等 | 3.0 s / 2.70 s | `20261305` | `335d6903243b48c5827cdedfee2da796` | 86 BPM · F minor · 3 s | 裁尾至 2.70 s，首尾 15/120 ms 淡入淡出，`loudnorm=I=-15:TP=-1.5`，峰值 -2.6 dBFS | 低沉下行的拨弦短旋律，带滑稽沮丧感，适合负面结果提示 |

**描述（description）**
```text
sfx_achievement:
Short triumphant five-note brass and bell fanfare sting, game achievement unlocked jingle, bright and celebratory, one second tail, no vocals.

sfx_positive:
Short warm ascending piano and marimba three-note chime, pleasant positive confirmation cue, light sparkle, dry studio, no vocals.

sfx_negative:
Short descending muted low synth two-note buzz, gentle negative warning cue for a game, soft dull thud, dry, no vocals.
```
三者的 lyrics-file 均为 `[Instrumental]`。

### 由 ffmpeg 合成的 3 个

ACE Music V1 Flash 是全曲生成模型：即使把描述写成“单发 foley / 单次蜂鸣 / 两音玻璃铃”，并调低 `--duration`，模型的 plan 仍会把它规划成带节奏与伴奏的小乐段。实测记录：

| 目标 | ACE 尝试（种子） | 实际结果 | 结论 |
|------|-----------------|---------|------|
| `sfx_click` | `20261301`（2 s）、`20261401`（1 s，“Sound design: one isolated short dry wooden click…no melody, no rhythm”） | 2 s 复古 8-bit 小曲 / 1 s 木质打击乐 + 卡林巴小乐段 | 不适合作 ≈0.1 s 点击音 |
| `sfx_notification` | `20261302`（3 s）、`20261403`（2 s，“one isolated bright two-note glass chime…no accompaniment”） | 3 s 热带马林巴小旋律 / 2 s 合成器琶音小曲 | 太像小段音乐，不适合频繁触发的提示音 |
| `sfx_error` | `20261306`（2 s）、`20261402`（2 s，“one isolated low error buzzer…no drums”） | 2 s 8-bit 冲刺段 / 1 s 多电子鼓点切片 | 没有“错误”语义 |

因此这 3 个改用 ffmpeg `aevalsrc` 直接合成，波形公式如下（48 kHz 单声道合成后转立体声并峰值归一化）：

| 文件 | 成品时长 / 峰值 | 设计 | 公式与后处理 |
|------|----------------|------|-------------|
| `sfx_click.wav` | 0.085 s / -6.0 dBFS | 1650 Hz + 3100 Hz + 520 Hz 三个指数衰减正弦分音叠加的短促单击 | 见下方命令 |
| `sfx_notification.wav` | 0.72 s / -3.0 dBFS | D6 (1174.66 Hz) → A6 (1760 Hz) 两音上行钟铃，各带二次谐波与指数衰减 | 见下方命令 |
| `sfx_error.wav` | 0.40 s / -4.0 dBFS | G3 (196 Hz) → F3 (175 Hz) 两次低鸣蜂鸣（基频 + 3/5 次谐波，低通 1400 Hz） | 见下方命令 |

```bash
# sfx_click
ffmpeg -f lavfi -i "aevalsrc=exprs='0.55*exp(-t*95)*sin(2*PI*1650*t)+0.25*exp(-t*120)*sin(2*PI*3100*t)+0.20*exp(-t*240)*sin(2*PI*520*t)':s=48000:d=0.085"   -af "afade=t=in:st=0:d=0.002,afade=t=out:st=0.035:d=0.05" -ar 48000 -ac 2 -c:a pcm_s16le sfx_click.wav

# sfx_notification
ffmpeg -f lavfi -i "aevalsrc=exprs='0.5*min(t*400\,1)*exp(-t*10)*(sin(2*PI*1174.66*t)+0.35*sin(2*PI*2349.32*t))+gte(t\,0.13)*0.5*min((t-0.13)*400\,1)*exp(-(t-0.13)*9)*(sin(2*PI*1760*(t-0.13))+0.3*sin(2*PI*3520*(t-0.13)))':s=48000:d=0.72"   -af "afade=t=in:st=0:d=0.003,afade=t=out:st=0.56:d=0.16" -ar 48000 -ac 2 -c:a pcm_s16le sfx_notification.wav

# sfx_error
ffmpeg -f lavfi -i "aevalsrc=exprs='lt(t\,0.09)*min(t*300\,1)*min((0.09-t)*300\,1)*0.45*(sin(2*PI*196*t)+0.33*sin(2*PI*588*t)+0.15*sin(2*PI*980*t))+gt(t\,0.145)*lt(t\,0.235)*min((t-0.145)*300\,1)*min((0.235-t)*300\,1)*0.45*(sin(2*PI*175*(t-0.145))+0.33*sin(2*PI*525*(t-0.145))+0.15*sin(2*PI*875*(t-0.145)))':s=48000:d=0.40"   -af "lowpass=f=1400,afade=t=out:st=0.36:d=0.04" -ar 48000 -ac 2 -c:a pcm_s16le sfx_error.wav
```
（合成后按测得峰值用 `volume` 增益到上表目标峰值；单声道转立体声会有约 -3 dB 上混衰减，已补偿。）

---

## 校验方式

1. **波形客观检查**：`ffmpeg -af ebur128=peak=true`（综合响度与真峰值）、`volumedetect`（平均/最大电平）、`silencedetect=noise=-40dB:d=0.12`（首尾静音裁剪点）。
2. **听检**：将成品与 ACE 原始音效上传后，用音频理解模型（mcode-tools `connector__matrix__audios_understand`）逐一描述乐器、情绪、是否含人声、是否符合预期用途。听检结论已记录在上表。
3. **游戏内检查**：`godot --headless --path . --import` 重新导入全部音频；运行时校验 `AudioManager` 能加载全部 4 首 BGM 与 6 个音效、总线布局生效、`loop` 为真、音量持久化可读写。

## 许可说明

- 生成工具 **ACE Music V1 Flash**：源代码 Apache-2.0；模型权重遵循 [ACE Music v1 Flash Community License Agreement](https://huggingface.co/ACE-Music/ACE-Music-V1-Flash/blob/main/LICENSE)。
- 本目录音频由本项目生成并作为游戏资源使用；如计划商业发行或单独再分发音频，请自行核对上述权重许可与输出物使用条款。
