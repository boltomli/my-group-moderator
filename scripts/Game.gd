extends Control

# ═════════════════════════════════════════════════════════════════════════════
# 群主模拟器 · 游戏主界面（v2 重制版）
# 左侧：群聊流（环境闲聊 + 事件对话 + 可处理事件卡 + 结果反馈）
# 右侧：分页管理面板（事件 / 成员 / 申请 / 群规 / 记录 / 私聊）
# 顶部：群名、天数进度、四项指标、待处理数、节奏控制（默认暂停）、结束今天
# ═════════════════════════════════════════════════════════════════════════════

# ── Palette ───────────────────────────────────────────────────────────────────
const C_BG := Color("#0f1219")
const C_PANEL := Color("#161b26")
const C_PANEL_ALT := Color("#1d2433")
const C_PANEL_HI := Color("#24314a")
const C_CHIP := Color("#222c3f")
const C_BORDER := Color("#2b3549")
const C_TEXT := Color("#e9edf5")
const C_SUBTEXT := Color("#c3cddf")
const C_MUTED := Color("#8c98b0")
const C_ACCENT := Color("#4f8cff")
const C_ACCENT_HI := Color("#7aa9ff")
const C_GREEN := Color("#3ecf8e")
const C_RED := Color("#ff6b6b")
const C_AMBER := Color("#f2b544")
const C_PURPLE := Color("#b58cff")

const STAT_ORDER: Array[String] = ["member_count", "morale", "reputation", "activity"]
const STAT_NAMES: Dictionary = {
	"member_count": "成员",
	"morale": "士气",
	"reputation": "声望",
	"activity": "活跃"
}
const STAT_DESC: Dictionary = {
	"member_count": "群组人数，归零则群组解散",
	"morale": "群员认同感，归零则群组解散",
	"reputation": "群组在外部的口碑",
	"activity": "群内发言与参与热度"
}
const CAT_LABEL: Dictionary = {"moderation": "秩序", "drama": "纠纷", "growth": "发展"}
const CAT_COLOR: Dictionary = {
	"moderation": Color("#ff9a6c"),
	"drama": Color("#b58cff"),
	"growth": Color("#3ecf8e")
}
const CAT_PENALTY_STAT: Dictionary = {"moderation": "reputation", "drama": "morale", "growth": "activity"}
const PERSONALITY_LABEL: Dictionary = {
	"helpful": "热心助人",
	"lurker": "潜水员",
	"controversial": "争议体质",
	"supportive": "暖心支持",
	"disruptive": "捣蛋鬼",
	"influencer": "意见领袖"
}
const PUBLICITY_EVENT_IDS: Array[String] = ["viral_post", "influencer_shoutout", "group_collab", "qa_session", "expert_join", "offline_meetup"]

const TAB_ORDER: Array[String] = ["events", "members", "requests", "rules", "log"]
const TAB_TITLES: Dictionary = {"events": "事件", "members": "成员", "requests": "申请", "rules": "群规", "log": "记录"}

const AMBIENT_LINES: Array[String] = [
	"今天群里好安静啊，有人在吗？",
	"刚忙完，回来看看大家。",
	"有人一起打游戏吗？缺两个队友。",
	"分享一首最近单曲循环的歌，超好听。",
	"潜水好久了，冒个泡。",
	"周末有人约饭吗？",
	"这个点还没睡的都是真爱。",
	"新人求眼熟～",
	"刚看到个有意思的帖子，转给大家看看。",
	"群里今天的氛围不错啊。",
	"谁能推荐一部下饭剧？",
	"打卡，今天也在。",
	"天气转凉了，大家注意保暖。",
	"有没有人一起研究下新版本？",
	"摸鱼时间到。",
	"今天也是元气满满的一天！",
	"突然发现这个群已经陪我这么久了。",
	"谁有表情包，来几张。",
	"刚点了杯奶茶，快乐就是这么简单。",
	"群里有没有夜猫子？"
]
const DM_REPLIES: Dictionary = {
	"helpful": ["没问题，需要帮忙随时叫我！", "收到！我会多帮群主照看群里的。"],
	"lurker": ["好的，我尽量多冒泡。", "收到……（继续潜水）"],
	"controversial": ["行吧，我给群主个面子。", "知道了，不过我觉得我没错。"],
	"supportive": ["谢谢群主！我会一直支持群里的！", "收到～群主辛苦了！"],
	"disruptive": ["……知道了。", "好吧，我收敛一点。"],
	"influencer": ["收到，我会带带群里的节奏的。", "没问题，包在我身上。"]
}

const ADMIN_LOG_MAX_ENTRIES: int = 120
const FEED_MAX_ENTRIES: int = 260
const FEED_RENDER_LIMIT: int = 140
const IGNORE_PENALTY_PREVIEW: int = 4

# ── Feed state ────────────────────────────────────────────────────────────────
var feed_items: Array[Dictionary] = []
var _feed_id_counter: int = 0
var resolved_ids: Dictionary = {}
var selected_event_id: String = ""

# ── Day tracking ──────────────────────────────────────────────────────────────
var _day_resolved: Array[Dictionary] = []
var _day_ignored: Array[Dictionary] = []
var _day_start_stats: Dictionary = {}
var _encouraged_today: Dictionary = {}

# ── UI state ──────────────────────────────────────────────────────────────────
var _active_tab: String = "events"
var selected_roster_member_id: int = -1
var _member_search: String = ""
var _member_display_count: int = 16
var _member_detail_box: VBoxContainer = null
var _member_list_box: VBoxContainer = null
var _editing_rule_id: String = ""
var _dm_input: LineEdit = null

# ── DM state ──────────────────────────────────────────────────────────────────
var dm_active_member_id: int = -1
var dm_threads: Dictionary = {}

# ── Admin log ─────────────────────────────────────────────────────────────────
var _admin_log_entries: Array[Dictionary] = []
var _pending_admin_log_meta: Dictionary = {}

# ── Overlay / flow flags ──────────────────────────────────────────────────────
var _modal_layer: Control = null
var _modal_open: bool = false
var _ending_triggered: bool = false
var _advancing: bool = false
var _weekly_overlay_open: bool = false
var _pre_overlay_pacing: String = ""
var _toast_seq: int = 0
var _delta_seq: Dictionary = {}
var _last_pace_text: String = ""

# ── UI node refs ──────────────────────────────────────────────────────────────
var group_label: Label = null
var day_label: Label = null
var stat_cards: Dictionary = {}
var pending_btn: Button = null
var pace_buttons: Dictionary = {}
var pace_progress: ProgressBar = null
var pace_label: Label = null
var btn_next_day: Button = null
var btn_menu: Button = null
var chat_hint: Label = null
var feed_list: VBoxContainer = null
var feed_scroll: ScrollContainer = null
var tab_buttons: Dictionary = {}
var tab_content: VBoxContainer = null
var tab_scroll: ScrollContainer = null
var toast_panel: PanelContainer = null
var toast_label: Label = null
var _pace_group: ButtonGroup = null


# ═════════════════════════════════════════════════════════════════════════════
# Lifecycle
# ═════════════════════════════════════════════════════════════════════════════

func _ready() -> void:
	randomize()
	AudioManager.play_bgm("day")
	_build_ui()
	_connect_signals()
	_day_start_stats = _stats_snapshot()
	var shell: Dictionary = SaveManager.get_shell_state()
	var from_save: bool = not shell.is_empty() and int(shell.get("format", 0)) >= 2
	var restored: bool = false
	if from_save:
		restored = _load_shell_state(shell)
	if not restored:
		_start_fresh_feed()
	_update_top_bar()
	_sync_pacing_buttons()
	_sync_tab_buttons()
	_rebuild_tab_content(true)
	_render_feed()
	if not restored and not from_save:
		call_deferred("_show_intro_modal")

func _process(delta: float) -> void:
	if GameState.is_game_active and not _ending_triggered and not _modal_open and not _weekly_overlay_open:
		GameState.tick_pacing(delta)
	_update_pacing_widgets()

func _connect_signals() -> void:
	GameState.stats_changed.connect(_on_stats_changed)
	GameState.day_advanced.connect(_on_day_advanced)
	GameState.game_over.connect(_on_game_over)
	GameState.victory_reached.connect(_on_victory)
	GameState.golden_era_achieved.connect(_on_golden_era)
	GameState.pacing_changed.connect(_on_pacing_changed)
	EventManager.inbox_updated.connect(_on_inbox_updated)
	EventManager.delayed_consequence_fired.connect(_on_delayed_consequence)
	MemberGenerator.member_joined.connect(_on_member_joined)
	MemberGenerator.member_left.connect(_on_member_left)
	ModerationManager.member_banned.connect(_on_member_banned)
	ModerationManager.member_permanently_banned.connect(_on_member_permanently_banned)
	ModerationManager.member_ban_expired.connect(_on_member_ban_expired)
	ModerationManager.member_kicked.connect(_on_member_kicked)
	ModerationManager.registration_opened.connect(_on_registration_opened)
	ModerationManager.registration_closed.connect(_on_registration_closed)
	ModerationManager.join_request_received.connect(_on_join_request_received)
	ModerationManager.join_request_approved.connect(_on_join_request_approved)
	ModerationManager.applicant_auto_admitted.connect(_on_applicant_auto_admitted)
	ModerationManager.observer_admitted.connect(_on_observer_admitted)
	ModerationManager.observer_promoted.connect(_on_observer_promoted)
	ModerationManager.publicity_surge.connect(_on_publicity_surge)
	ModerationManager.global_mute_started.connect(_on_global_mute_started)
	ModerationManager.global_mute_ended.connect(_on_global_mute_ended)
	ModerationManager.moderation_action_logged.connect(_on_moderation_logged)
	ModerationManager.rules_changed.connect(_on_rules_changed)
	ModerationManager.admin_action_taken_with_meta.connect(_on_admin_action_taken_with_meta)
	VoteManager.vote_created.connect(_on_vote_created)
	VoteManager.vote_closed.connect(_on_vote_closed)


# ═════════════════════════════════════════════════════════════════════════════
# Small style helpers
# ═════════════════════════════════════════════════════════════════════════════

func _sb(bg: Color, radius: int = 8, border: Color = Color.TRANSPARENT, border_w: int = 0, pad: int = 0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	if border_w > 0:
		sb.set_border_width_all(border_w)
		sb.border_color = border
	if pad > 0:
		sb.set_content_margin_all(pad)
	return sb

func _sb_sides(bg: Color, radius: int, left: int, top: int, right: int, bottom: int) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = left
	sb.content_margin_top = top
	sb.content_margin_right = right
	sb.content_margin_bottom = bottom
	return sb

func _panel(bg: Color, radius: int = 10, border: Color = Color.TRANSPARENT, border_w: int = 0, pad: int = 0) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _sb(bg, radius, border, border_w, pad))
	return p

func _label(text: String, size: int = 13, color: Color = C_TEXT, wrap: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l

func _spacer() -> Control:
	var s := Control.new()
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return s

func _vspacer(h: int) -> Control:
	var s := Control.new()
	s.custom_minimum_size = Vector2(0, h)
	return s

func _hsep() -> ColorRect:
	var r := ColorRect.new()
	r.color = C_BORDER
	r.custom_minimum_size = Vector2(0, 1)
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return r

func _badge(text: String, color: Color) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _sb(Color(color.r, color.g, color.b, 0.16), 6, Color(color.r, color.g, color.b, 0.45), 1, 0))
	var sb: StyleBoxFlat = p.get_theme_stylebox("panel")
	sb.content_margin_left = 7
	sb.content_margin_right = 7
	sb.content_margin_top = 2
	sb.content_margin_bottom = 2
	var l := _label(text, 11, color)
	p.add_child(l)
	p.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	p.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return p

func _section_title(text: String) -> Control:
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_top", 8)
	m.add_theme_constant_override("margin_bottom", 2)
	m.add_child(_label(text, 14, C_TEXT))
	return m

func _style_button(btn: Button, kind: String = "secondary", font_size: int = 13) -> void:
	btn.add_theme_font_size_override("font_size", font_size)
	btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	btn.focus_mode = Control.FOCUS_NONE
	var normal_bg := C_PANEL_ALT
	var hover_bg := C_CHIP
	var pressed_bg := C_PANEL_HI
	var border := C_BORDER
	var text_color := C_TEXT
	var disabled_bg := Color("#1a202d")
	var disabled_color := Color("#5d6880")
	match kind:
		"primary":
			normal_bg = C_ACCENT
			hover_bg = C_ACCENT_HI
			pressed_bg = Color("#3d76dd")
			border = Color.TRANSPARENT
			text_color = Color.WHITE
			disabled_bg = Color("#2c3a55")
			disabled_color = Color("#7f8ca6")
		"ghost":
			normal_bg = Color(0, 0, 0, 0)
			hover_bg = C_CHIP
			pressed_bg = C_PANEL_HI
			border = Color.TRANSPARENT
			text_color = C_SUBTEXT
		"danger":
			normal_bg = Color("#3a2430")
			hover_bg = Color("#55303f")
			pressed_bg = Color("#4a2a38")
			border = Color("#6e3a4c")
			text_color = Color("#ffb3b3")
		"row":
			normal_bg = C_PANEL_ALT
			hover_bg = C_CHIP
			pressed_bg = C_PANEL_HI
			border = C_BORDER
			text_color = C_TEXT
		"selected":
			normal_bg = C_PANEL_HI
			hover_bg = C_PANEL_HI
			pressed_bg = C_PANEL_HI
			border = C_ACCENT
			text_color = C_TEXT
		"warn":
			normal_bg = Color("#3a2f1c")
			hover_bg = Color("#4d3f25")
			pressed_bg = Color("#44381f")
			border = Color("#8a6a2a")
			text_color = C_AMBER
	var bw: int = 1 if border.a > 0.0 else 0
	btn.add_theme_stylebox_override("normal", _sb_sides(normal_bg, 8, 12, 6, 12, 6))
	btn.add_theme_stylebox_override("hover", _sb_sides(hover_bg, 8, 12, 6, 12, 6))
	var pressed_sb: StyleBoxFlat = _sb_sides(pressed_bg, 8, 12, 6, 12, 6)
	if bw > 0:
		pressed_sb.set_border_width_all(bw)
		pressed_sb.border_color = border
	btn.add_theme_stylebox_override("pressed", pressed_sb)
	btn.add_theme_stylebox_override("disabled", _sb_sides(disabled_bg, 8, 12, 6, 12, 6))
	if kind == "danger" or kind == "ghost" or kind == "row" or kind == "selected":
		var normal_sb: StyleBoxFlat = _sb_sides(normal_bg, 8, 12, 6, 12, 6)
		if border.a > 0.0:
			normal_sb.set_border_width_all(1)
			normal_sb.border_color = border
		var hover_sb: StyleBoxFlat = _sb_sides(hover_bg, 8, 12, 6, 12, 6)
		if border.a > 0.0:
			hover_sb.set_border_width_all(1)
			hover_sb.border_color = border
		btn.add_theme_stylebox_override("normal", normal_sb)
		btn.add_theme_stylebox_override("hover", hover_sb)
		if kind == "row" or kind == "selected":
			var p_sb: StyleBoxFlat = _sb_sides(pressed_bg, 8, 12, 6, 12, 6)
			if border.a > 0.0:
				p_sb.set_border_width_all(1)
				p_sb.border_color = border
			btn.add_theme_stylebox_override("pressed", p_sb)
	btn.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	btn.add_theme_color_override("font_color", text_color)
	btn.add_theme_color_override("font_hover_color", C_TEXT if kind != "primary" else Color.WHITE)
	btn.add_theme_color_override("font_pressed_color", C_TEXT)
	btn.add_theme_color_override("font_hover_pressed_color", C_TEXT)
	btn.add_theme_color_override("font_focus_color", text_color)
	btn.add_theme_color_override("font_disabled_color", disabled_color)

func _styled_button(text: String, kind: String = "secondary", font_size: int = 13) -> Button:
	var b := Button.new()
	b.text = text
	_style_button(b, kind, font_size)
	return b

func _style_line_edit(le: LineEdit, font_size: int = 13) -> void:
	le.add_theme_font_size_override("font_size", font_size)
	le.add_theme_color_override("font_color", C_TEXT)
	le.add_theme_color_override("font_placeholder_color", C_MUTED)
	le.add_theme_color_override("caret_color", C_ACCENT_HI)
	le.add_theme_color_override("selection_color", Color(C_ACCENT.r, C_ACCENT.g, C_ACCENT.b, 0.4))
	var normal := _sb(Color("#111620"), 8, C_BORDER, 1)
	normal.content_margin_left = 10
	normal.content_margin_right = 10
	normal.content_margin_top = 7
	normal.content_margin_bottom = 7
	var focus := _sb(Color("#111620"), 8, C_ACCENT, 1)
	focus.content_margin_left = 10
	focus.content_margin_right = 10
	focus.content_margin_top = 7
	focus.content_margin_bottom = 7
	le.add_theme_stylebox_override("normal", normal)
	le.add_theme_stylebox_override("focus", focus)
	le.add_theme_stylebox_override("read_only", normal)

func _clear_children(container: Node) -> void:
	if container == null or not is_instance_valid(container):
		return
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()

func _strip_emoji(text: String) -> String:
	var out: String = ""
	for i in range(text.length()):
		var cp: int = text.unicode_at(i)
		if (cp >= 0x1F000 and cp <= 0x1FAFF) or (cp >= 0x2600 and cp <= 0x27BF) or (cp >= 0x2B00 and cp <= 0x2BFF) or cp == 0xFE0F or cp == 0xFE0E or cp == 0x200D or (cp >= 0x1F1E6 and cp <= 0x1F1FF):
			continue
		out += text.substr(i, 1)
	while out.contains("  "):
		out = out.replace("  ", " ")
	return out.strip_edges()

func _make_avatar(uname: String, seed_val: int, size: int = 30) -> PanelContainer:
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(size, size)
	p.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	p.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	var hue: float = float(abs(seed_val) % 360) / 360.0
	var bg: Color = Color.from_hsv(hue, 0.42, 0.58)
	p.add_theme_stylebox_override("panel", _sb(bg, int(size / 2), Color.TRANSPARENT, 0, 0))
	var ch: String = uname.substr(0, 1) if uname != "" else "?"
	var l := Label.new()
	l.text = ch
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.custom_minimum_size = Vector2(size, size)
	l.add_theme_font_size_override("font_size", int(size * 0.46))
	l.add_theme_color_override("font_color", Color.WHITE)
	p.add_child(l)
	return p

func _name_color(seed_val: int) -> Color:
	var hue: float = float(abs(seed_val) % 360) / 360.0
	return Color.from_hsv(hue, 0.38, 0.96)


# ═════════════════════════════════════════════════════════════════════════════
# UI construction
# ═════════════════════════════════════════════════════════════════════════════

func _build_ui() -> void:
	var bg := ColorRect.new()
	bg.color = C_BG
	bg.anchor_right = 1.0
	bg.anchor_bottom = 1.0
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	var root := VBoxContainer.new()
	root.anchor_right = 1.0
	root.anchor_bottom = 1.0
	root.add_theme_constant_override("separation", 0)
	add_child(root)

	_build_top_bar(root)

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 0)
	root.add_child(body)

	_build_chat_pane(body)
	_build_side_pane(body)
	_build_toast_overlay()

func _build_top_bar(parent: Control) -> void:
	var bar := PanelContainer.new()
	bar.custom_minimum_size = Vector2(0, 66)
	var bar_sb := _sb(C_PANEL, 0)
	bar_sb.border_width_bottom = 1
	bar_sb.border_color = C_BORDER
	bar.add_theme_stylebox_override("panel", bar_sb)
	parent.add_child(bar)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 8)
	margin.add_theme_constant_override("margin_bottom", 8)
	bar.add_child(margin)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	margin.add_child(row)

	# Group block
	var gv := VBoxContainer.new()
	gv.custom_minimum_size = Vector2(150, 0)
	gv.alignment = BoxContainer.ALIGNMENT_CENTER
	gv.add_theme_constant_override("separation", 0)
	row.add_child(gv)
	var top_line := HBoxContainer.new()
	top_line.add_theme_constant_override("separation", 6)
	gv.add_child(top_line)
	group_label = _label(GameState.group_name, 18, C_TEXT)
	group_label.clip_text = true
	group_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_line.add_child(group_label)
	day_label = _label("第 1 / 30 天 · Lv.1", 12, C_MUTED)
	gv.add_child(day_label)

	# Stat cards
	for stat in STAT_ORDER:
		var card := PanelContainer.new()
		card.custom_minimum_size = Vector2(118, 0)
		card.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		card.add_theme_stylebox_override("panel", _sb_sides(C_PANEL_ALT, 8, 9, 5, 9, 5))
		card.tooltip_text = str(STAT_DESC.get(stat, ""))
		row.add_child(card)
		var cv := VBoxContainer.new()
		cv.add_theme_constant_override("separation", 2)
		card.add_child(cv)
		var l1 := HBoxContainer.new()
		l1.add_theme_constant_override("separation", 4)
		cv.add_child(l1)
		l1.add_child(_label(str(STAT_NAMES[stat]), 11, C_MUTED))
		l1.add_child(_spacer())
		var delta_lbl := _label("", 11, C_GREEN)
		l1.add_child(delta_lbl)
		var l2 := HBoxContainer.new()
		l2.add_theme_constant_override("separation", 6)
		cv.add_child(l2)
		var val_lbl := _label("0", 18, C_TEXT)
		val_lbl.custom_minimum_size = Vector2(30, 0)
		l2.add_child(val_lbl)
		var pbar := ProgressBar.new()
		pbar.show_percentage = false
		pbar.max_value = 100
		pbar.value = 50
		pbar.custom_minimum_size = Vector2(0, 6)
		pbar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pbar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		pbar.add_theme_stylebox_override("background", _sb(Color("#0e131c"), 3, Color.TRANSPARENT, 0, 0))
		pbar.add_theme_stylebox_override("fill", _sb(_stat_color(stat), 3, Color.TRANSPARENT, 0, 0))
		l2.add_child(pbar)
		stat_cards[stat] = {"root": card, "value": val_lbl, "delta": delta_lbl, "bar": pbar}

	row.add_child(_spacer())

	# Pending events shortcut
	pending_btn = _styled_button("待处理 0", "secondary", 12)
	pending_btn.tooltip_text = "查看今天待处理的事件"
	pending_btn.pressed.connect(_on_pending_btn_pressed)
	pending_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pending_btn.custom_minimum_size = Vector2(84, 34)
	row.add_child(pending_btn)

	# Pacing controls
	var pace_box := HBoxContainer.new()
	pace_box.add_theme_constant_override("separation", 4)
	pace_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(pace_box)
	pace_box.add_child(_label("节奏", 11, C_MUTED))
	_pace_group = ButtonGroup.new()
	_pace_group.allow_unpress = false
	for item in [["pause", "暂停"], ["normal", "正常"], ["fast", "加速"]]:
		var mode: String = str(item[0])
		var pb := Button.new()
		pb.text = str(item[1])
		pb.toggle_mode = true
		pb.button_group = _pace_group
		pb.custom_minimum_size = Vector2(44, 30)
		pb.focus_mode = Control.FOCUS_NONE
		pb.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		pb.add_theme_font_size_override("font_size", 12)
		pb.add_theme_stylebox_override("normal", _sb(C_PANEL_ALT, 7, C_BORDER, 1))
		pb.add_theme_stylebox_override("hover", _sb(C_CHIP, 7, C_BORDER, 1))
		pb.add_theme_stylebox_override("pressed", _sb(C_ACCENT, 7, Color.TRANSPARENT, 0))
		pb.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		pb.add_theme_color_override("font_color", C_SUBTEXT)
		pb.add_theme_color_override("font_hover_color", C_TEXT)
		pb.add_theme_color_override("font_pressed_color", Color.WHITE)
		pb.add_theme_color_override("font_hover_pressed_color", Color.WHITE)
		pb.pressed.connect(_on_pace_pressed.bind(mode))
		pace_box.add_child(pb)
		pace_buttons[mode] = pb

	pace_progress = ProgressBar.new()
	pace_progress.show_percentage = false
	pace_progress.max_value = 1.0
	pace_progress.value = 0.0
	pace_progress.custom_minimum_size = Vector2(46, 5)
	pace_progress.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pace_progress.add_theme_stylebox_override("background", _sb(Color("#0e131c"), 3, Color.TRANSPARENT, 0, 0))
	pace_progress.add_theme_stylebox_override("fill", _sb(C_AMBER, 3, Color.TRANSPARENT, 0, 0))
	pace_box.add_child(pace_progress)
	pace_label = _label("", 11, C_MUTED)
	pace_label.custom_minimum_size = Vector2(64, 0)
	pace_box.add_child(pace_label)

	# End day (primary)
	btn_next_day = _styled_button("结束今天 ›", "primary", 14)
	btn_next_day.custom_minimum_size = Vector2(104, 38)
	btn_next_day.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	btn_next_day.tooltip_text = "结束今天并进入下一天（未处理的事件会按「放任」结算）"
	btn_next_day.pressed.connect(_on_next_day_pressed)
	row.add_child(btn_next_day)

	# Menu
	btn_menu = _styled_button("菜单", "secondary", 13)
	btn_menu.custom_minimum_size = Vector2(56, 38)
	btn_menu.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	btn_menu.pressed.connect(_show_menu_modal)
	row.add_child(btn_menu)

func _stat_color(stat: String) -> Color:
	match stat:
		"member_count": return Color("#4fb8ff")
		"morale": return Color("#ff7a90")
		"reputation": return Color("#f2b544")
		"activity": return Color("#b58cff")
	return C_ACCENT

func _build_chat_pane(parent: Control) -> void:
	var pane := PanelContainer.new()
	pane.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pane.size_flags_stretch_ratio = 1.42
	pane.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var sb := _sb(C_PANEL, 0)
	sb.border_width_right = 1
	sb.border_color = C_BORDER
	pane.add_theme_stylebox_override("panel", sb)
	parent.add_child(pane)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	pane.add_child(margin)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	margin.add_child(col)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	col.add_child(header)
	var title := _label("群聊", 16, C_TEXT)
	header.add_child(title)
	var sub := _label("· " + GameState.group_name, 13, C_MUTED)
	sub.clip_text = true
	sub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(sub)
	chat_hint = _label("", 12, C_AMBER)
	header.add_child(chat_hint)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	col.add_child(scroll)
	feed_scroll = scroll

	var feed_wrap := MarginContainer.new()
	feed_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	feed_wrap.add_theme_constant_override("margin_right", 6)
	scroll.add_child(feed_wrap)
	feed_list = VBoxContainer.new()
	feed_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	feed_list.add_theme_constant_override("separation", 9)
	feed_wrap.add_child(feed_list)

func _build_side_pane(parent: Control) -> void:
	var pane := PanelContainer.new()
	pane.custom_minimum_size = Vector2(442, 0)
	pane.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pane.size_flags_stretch_ratio = 1.0
	pane.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pane.add_theme_stylebox_override("panel", _sb(Color("#131925"), 0))
	parent.add_child(pane)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 10)
	margin.add_theme_constant_override("margin_bottom", 10)
	pane.add_child(margin)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	margin.add_child(col)

	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 4)
	col.add_child(tabs)
	var group := ButtonGroup.new()
	group.allow_unpress = true
	for t in TAB_ORDER:
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = group
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 34)
		b.focus_mode = Control.FOCUS_NONE
		b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		b.add_theme_font_size_override("font_size", 13)
		b.add_theme_stylebox_override("normal", _sb_sides(C_PANEL_ALT, 8, 8, 5, 8, 5))
		b.add_theme_stylebox_override("hover", _sb_sides(C_CHIP, 8, 8, 5, 8, 5))
		var pressed_sb := _sb_sides(C_PANEL_HI, 8, 8, 5, 8, 5)
		pressed_sb.border_width_bottom = 2
		pressed_sb.border_color = C_ACCENT
		b.add_theme_stylebox_override("pressed", pressed_sb)
		b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
		b.add_theme_color_override("font_color", C_MUTED)
		b.add_theme_color_override("font_hover_color", C_TEXT)
		b.add_theme_color_override("font_pressed_color", C_TEXT)
		b.add_theme_color_override("font_hover_pressed_color", C_TEXT)
		var tab_key: String = t
		b.pressed.connect(func(): _set_tab(tab_key))
		tab_buttons[t] = b
		tabs.add_child(b)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	col.add_child(scroll)
	tab_scroll = scroll

	var tab_wrap := MarginContainer.new()
	tab_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab_wrap.add_theme_constant_override("margin_right", 6)
	tab_wrap.add_theme_constant_override("margin_bottom", 8)
	scroll.add_child(tab_wrap)
	tab_content = VBoxContainer.new()
	tab_content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tab_content.add_theme_constant_override("separation", 8)
	tab_wrap.add_child(tab_content)

func _build_toast_overlay() -> void:
	var layer := Control.new()
	layer.anchor_right = 1.0
	layer.anchor_bottom = 1.0
	layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.z_index = 180
	add_child(layer)
	var bottom := CenterContainer.new()
	bottom.anchor_left = 0.0
	bottom.anchor_right = 0.585
	bottom.anchor_top = 0.0
	bottom.anchor_bottom = 0.0
	bottom.offset_top = 72.0
	bottom.offset_bottom = 108.0
	bottom.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(bottom)
	toast_panel = _panel(Color("#1c2536"), 10, C_ACCENT, 1, 0)
	var sb: StyleBoxFlat = toast_panel.get_theme_stylebox("panel")
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 9
	sb.content_margin_bottom = 9
	toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_panel.visible = false
	bottom.add_child(toast_panel)
	toast_label = _label("", 13, C_TEXT)
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_panel.add_child(toast_label)


# ═════════════════════════════════════════════════════════════════════════════
# Top bar / pacing / toasts
# ═════════════════════════════════════════════════════════════════════════════

func _stat_value(stat: String) -> int:
	match stat:
		"member_count": return GameState.member_count
		"morale": return GameState.morale
		"reputation": return GameState.reputation
		"activity": return GameState.activity
	return 0

func _stats_snapshot() -> Dictionary:
	return {
		"member_count": GameState.member_count,
		"morale": GameState.morale,
		"reputation": GameState.reputation,
		"activity": GameState.activity
	}

func _diff_stats(before: Dictionary, after: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	for stat in STAT_ORDER:
		var d: int = int(after.get(stat, 0)) - int(before.get(stat, 0))
		if d != 0:
			out[stat] = d
	return out

func _deltas_text(deltas: Dictionary) -> String:
	var parts: Array[String] = []
	for stat in STAT_ORDER:
		if deltas.has(stat) and int(deltas[stat]) != 0:
			var v: int = int(deltas[stat])
			parts.append(str(STAT_NAMES[stat]) + (" +" if v > 0 else " ") + str(v))
	if parts.is_empty():
		return "属性无变化"
	return "，".join(parts)

func _play_outcome_sfx(deltas: Dictionary) -> void:
	var score: int = 0
	for stat in deltas:
		score += int(deltas[stat])
	if score > 0:
		AudioManager.play_sfx("positive")
	elif score < 0:
		AudioManager.play_sfx("negative")
	else:
		AudioManager.play_sfx("notification", -6.0)

func _update_top_bar() -> void:
	if group_label == null:
		return
	group_label.text = GameState.group_name
	var shown_day: int = min(GameState.current_day, GameState.DAYS_TO_WIN)
	day_label.text = "第 " + str(shown_day) + " / " + str(GameState.DAYS_TO_WIN) + " 天 · Lv." + str(GameState.group_level)
	for stat in STAT_ORDER:
		var card: Dictionary = stat_cards[stat]
		var v: int = _stat_value(stat)
		var val_lbl: Label = card["value"]
		var pbar: ProgressBar = card["bar"]
		val_lbl.text = str(v)
		var col: Color = C_TEXT
		if stat != "reputation":
			if v <= 15:
				col = C_RED
			elif v <= 30:
				col = C_AMBER
		val_lbl.add_theme_color_override("font_color", col)
		pbar.value = clampf(float(v), 0.0, 100.0)
		(pbar.get_theme_stylebox("fill") as StyleBoxFlat).bg_color = _stat_color(stat).darkened(0.25) if (stat != "reputation" and v <= 15) else _stat_color(stat)
	var pending_count: int = EventManager.get_pending_events().size()
	pending_btn.text = "待处理 " + str(pending_count)
	_style_button(pending_btn, "warn" if pending_count > 0 else "secondary", 12)
	if chat_hint != null:
		if pending_count > 0:
			chat_hint.text = "今日还有 " + str(pending_count) + " 件事待处理"
			chat_hint.add_theme_color_override("font_color", C_AMBER)
		else:
			chat_hint.text = "今日事件已处理完"
			chat_hint.add_theme_color_override("font_color", C_GREEN)
	btn_next_day.disabled = not GameState.is_game_active or _ending_triggered

func _flash_delta(stat: String, delta: int) -> void:
	if delta == 0:
		return
	var card: Dictionary = stat_cards.get(stat, {})
	if card.is_empty():
		return
	var lbl: Label = card["delta"]
	lbl.text = ("+" if delta > 0 else "") + str(delta)
	lbl.add_theme_color_override("font_color", C_GREEN if delta > 0 else C_RED)
	_delta_seq[stat] = int(_delta_seq.get(stat, 0)) + 1
	var seq: int = _delta_seq[stat]
	await get_tree().create_timer(4.5).timeout
	if is_instance_valid(lbl) and int(_delta_seq.get(stat, 0)) == seq:
		lbl.text = ""

func _flash_deltas(deltas: Dictionary) -> void:
	for stat in deltas:
		_flash_delta(str(stat), int(deltas[stat]))

func _on_stats_changed() -> void:
	_update_top_bar()

func _sync_pacing_buttons() -> void:
	var mode: String = GameState.pacing_mode
	for m in pace_buttons:
		var b: Button = pace_buttons[m]
		b.button_pressed = (str(m) == mode)

func _on_pacing_changed(mode: String) -> void:
	_sync_pacing_buttons()
	if mode != "pause":
		var interval: float = GameState.get_pacing_interval()
		_show_toast("自动推进已开启：每 " + str(int(interval)) + " 秒过一天，未处理事件会按「放任」结算", C_AMBER)

func _on_pace_pressed(mode: String) -> void:
	AudioManager.play_sfx("click")
	GameState.set_pacing_mode(mode)

func _update_pacing_widgets() -> void:
	if pace_progress == null:
		return
	var mode: String = GameState.pacing_mode
	var prog: float = GameState.get_pacing_progress()
	pace_progress.value = prog
	var txt: String = "已暂停"
	if mode != "pause" and GameState.is_game_active:
		txt = "下一天 " + str(int(ceil(GameState.get_pacing_remaining()))) + "s"
	if txt != _last_pace_text:
		_last_pace_text = txt
		pace_label.text = txt
		pace_label.add_theme_color_override("font_color", C_AMBER if mode != "pause" else C_MUTED)

func _on_pending_btn_pressed() -> void:
	_set_tab("events")

func _show_toast(text: String, accent: Color = C_ACCENT) -> void:
	if toast_panel == null:
		return
	_toast_seq += 1
	var seq: int = _toast_seq
	toast_label.text = text
	toast_panel.add_theme_stylebox_override("panel", _sb(Color("#1c2536"), 10, accent, 1, 0))
	var sb: StyleBoxFlat = toast_panel.get_theme_stylebox("panel")
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 9
	sb.content_margin_bottom = 9
	toast_panel.visible = true
	await get_tree().create_timer(2.8).timeout
	if seq == _toast_seq and is_instance_valid(toast_panel):
		toast_panel.visible = false


# ═════════════════════════════════════════════════════════════════════════════
# Modals & overlays
# ═════════════════════════════════════════════════════════════════════════════

func _open_modal(title: String, body: String, buttons: Array, width: float = 580.0) -> void:
	_close_modal()
	_modal_open = true
	var layer := Control.new()
	layer.anchor_right = 1.0
	layer.anchor_bottom = 1.0
	layer.z_index = 300
	layer.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(layer)
	_modal_layer = layer
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.06, 0.74)
	dim.anchor_right = 1.0
	dim.anchor_bottom = 1.0
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	layer.add_child(dim)
	var center := CenterContainer.new()
	center.anchor_right = 1.0
	center.anchor_bottom = 1.0
	layer.add_child(center)
	var panel := _panel(C_PANEL, 14, C_BORDER, 1, 0)
	panel.custom_minimum_size = Vector2(width, 0)
	var psb: StyleBoxFlat = panel.get_theme_stylebox("panel")
	psb.content_margin_left = 26
	psb.content_margin_right = 26
	psb.content_margin_top = 22
	psb.content_margin_bottom = 20
	center.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	panel.add_child(v)
	var t := _label(title, 22, C_TEXT)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	if body != "":
		var b := _label(body, 14, C_SUBTEXT, true)
		b.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_constant_override("line_spacing", 6)
		v.add_child(b)
	var brow := HBoxContainer.new()
	brow.alignment = BoxContainer.ALIGNMENT_END
	brow.add_theme_constant_override("separation", 10)
	v.add_child(brow)
	for bdef in buttons:
		var kind: String = str(bdef.get("kind", "secondary"))
		var btn := _styled_button(str(bdef.get("text", "确定")), kind, 14)
		btn.custom_minimum_size = Vector2(108, 40)
		var cb: Callable = bdef.get("callback", Callable())
		btn.pressed.connect(func(): _handle_modal_button(cb))
		brow.add_child(btn)

func _handle_modal_button(cb: Callable) -> void:
	AudioManager.play_sfx("click")
	_close_modal()
	if cb.is_valid():
		cb.call()

func _close_modal() -> void:
	if _modal_layer != null and is_instance_valid(_modal_layer):
		_modal_layer.queue_free()
	_modal_layer = null
	_modal_open = false

func _show_confirm(title: String, body: String, ok_text: String, on_ok: Callable) -> void:
	_open_modal(title, body, [
		{"text": "再想想", "kind": "ghost", "callback": Callable()},
		{"text": ok_text, "kind": "primary", "callback": on_ok}
	], 520.0)

func _show_intro_modal() -> void:
	var nl: String = String.chr(10)
	var lines: Array[String] = [
		"「" + GameState.group_name + "」现在交到你手上了。",
		"",
		"【目标】经营 " + str(GameState.DAYS_TO_WIN) + " 天，结束时按四项指标结算评级（S / A / B / C / D）。士气或成员数归零，群组会立刻解散。",
		"",
		"【每天怎么玩】",
		"· 每天群里会刷出 2~3 件需要你处理的事：点击消息旁的「处理」，在右侧「事件」里做选择。",
		"· 选择会即时改变 成员 / 士气 / 声望 / 活跃，并可能真的封禁、踢出成员或修改群规。",
		"· 不想管的事可以「放任」，或在结束时自动按放任结算（每件 -4 对应指标）。",
		"· 右侧还能管理成员、审批入群申请、改群规、看记录。",
		"",
		"【时间】节奏默认「暂停」，你可以慢慢思考；点右上角「结束今天」进入下一天，也可以切换到 正常 / 加速 让它自动流逝。"
	]
	var body: String = nl.join(lines)
	_open_modal("欢迎，群主！", body, [
		{"text": "开始管理", "kind": "primary", "callback": Callable()}
	], 640.0)

func _show_menu_modal() -> void:
	var slot: int = SaveManager.current_slot
	var body: String = "当前存档：" + ("存档 " + str(slot) if slot > 0 else "未选择存档位")
	body += String.chr(10) + "第 " + str(min(GameState.current_day, GameState.DAYS_TO_WIN)) + " / " + str(GameState.DAYS_TO_WIN) + " 天 · " + GameState.group_name
	_open_modal("游戏菜单", body, [
		{"text": "继续游戏", "kind": "ghost", "callback": Callable()},
		{"text": "立即保存", "kind": "secondary", "callback": func(): _on_menu_save_pressed()},
		{"text": "返回主菜单", "kind": "secondary", "callback": func(): _on_menu_main_menu_pressed()},
		{"text": "退出游戏", "kind": "danger", "callback": func(): _on_menu_quit_pressed()}
	], 560.0)

func _on_menu_save_pressed() -> void:
	AudioManager.play_sfx("click")
	_close_modal()
	_save_game()
	_show_toast("已保存当前进度", C_GREEN)

func _on_menu_main_menu_pressed() -> void:
	AudioManager.play_sfx("click")
	_close_modal()
	_save_game()
	get_tree().change_scene_to_file("res://scenes/MainMenu.tscn")

func _on_menu_quit_pressed() -> void:
	AudioManager.play_sfx("click")
	_save_game()
	get_tree().quit()


# ═════════════════════════════════════════════════════════════════════════════
# Feed helpers
# ═════════════════════════════════════════════════════════════════════════════

func _next_feed_id() -> String:
	_feed_id_counter += 1
	return "f_" + str(_feed_id_counter)

func _push_feed(entry: Dictionary) -> Dictionary:
	var e: Dictionary = entry.duplicate(true)
	if not e.has("id") or str(e.get("id", "")) == "":
		e["id"] = _next_feed_id()
	if not e.has("day"):
		e["day"] = GameState.current_day
	if not e.has("kind"):
		e["kind"] = "system"
	feed_items.append(e)
	while feed_items.size() > FEED_MAX_ENTRIES:
		feed_items.pop_front()
	return e

func _push_system(text: String) -> void:
	_push_feed({"kind": "system", "text": text})

func _push_feed_live(entry: Dictionary) -> void:
	_push_feed(entry)
	_render_feed()

func _member_role_tag(member_id: int) -> String:
	if member_id < 0:
		return ""
	if ModerationManager.is_admin(member_id):
		return "管理员"
	if ModerationManager.is_observer(member_id):
		return "观察期"
	return ""

func _event_member_name(ev: Dictionary, role: String) -> String:
	var name_key: String = role + "_name"
	if ev.has(name_key) and str(ev[name_key]) != "":
		return str(ev[name_key])
	var id: int = int(ev.get(role + "_id", -1))
	if id != -1:
		var m: Dictionary = MemberGenerator.get_member(id)
		if not m.is_empty():
			return str(m.get("username", "群友"))
	return "群友"

func _replace_member_placeholders(text: String, ev: Dictionary) -> String:
	var out: String = text
	out = out.replace("{member1}", _event_member_name(ev, "member1"))
	out = out.replace("{member2}", _event_member_name(ev, "member2"))
	return out

func _resolve_speaker(role: String, ev: Dictionary, bystander_cache: Dictionary) -> Dictionary:
	if role == "system":
		return {"username": "系统", "id": -1, "avatar_seed": 0}
	if role == "member1" or role == "member2":
		var mid: int = int(ev.get(role + "_id", -1))
		if mid != -1:
			var m: Dictionary = MemberGenerator.get_member(mid)
			if not m.is_empty():
				return m
		var rnd: Array[Dictionary] = MemberGenerator.get_random_members(1)
		if not rnd.is_empty():
			return rnd[0]
		return {"username": "群友", "id": -1, "avatar_seed": 7}
	if bystander_cache.has(role):
		return bystander_cache[role]
	var excluded: Array = [int(ev.get("member1_id", -1)), int(ev.get("member2_id", -1))]
	var candidates: Array = []
	for m in MemberGenerator.get_members_data():
		if int(m.get("id", -1)) not in excluded:
			candidates.append(m)
	var pick: Dictionary = {}
	if not candidates.is_empty():
		pick = candidates[randi() % candidates.size()]
	else:
		var rnd2: Array[Dictionary] = MemberGenerator.get_random_members(1)
		pick = rnd2[0] if not rnd2.is_empty() else {"username": "群友", "id": -1, "avatar_seed": 3}
	bystander_cache[role] = pick
	return pick

func _push_event_feed_entries(ev: Dictionary) -> void:
	var iid: String = str(ev.get("instance_id", ""))
	if iid == "":
		return
	for entry in feed_items:
		if str(entry.get("event_instance_id", "")) == iid:
			return
	var dialogue: Dictionary = ev.get("dialogue", {})
	if dialogue.is_empty():
		dialogue = ContentProvider.get_dialogue(str(ev.get("id", "")))
	var turns: Array = dialogue.get("turns", [])
	var cat: String = str(ev.get("category", "drama"))
	var title: String = str(ev.get("title", "群内事件"))
	var bystander_cache: Dictionary = {}
	if turns.size() >= 2:
		for i in range(turns.size()):
			var turn: Dictionary = turns[i]
			var text: String = _replace_member_placeholders(str(turn.get("text", "")), ev)
			var speaker_member: Dictionary = _resolve_speaker(str(turn.get("speaker_role", "member1")), ev, bystander_cache)
			var sp_name: String = str(speaker_member.get("username", "群友"))
			var sp_id: int = int(speaker_member.get("id", -1))
			var is_last: bool = (i == turns.size() - 1)
			var entry: Dictionary = {
				"kind": "event" if is_last else "chat",
				"text": text,
				"speaker": sp_name,
				"speaker_id": sp_id,
				"avatar_seed": int(speaker_member.get("avatar_seed", hash(sp_name))),
				"role_tag": _member_role_tag(sp_id),
				"event_instance_id": iid,
				"event_id": str(ev.get("id", "")),
				"category": cat,
				"title": title
			}
			if is_last:
				entry["actionable"] = true
				entry["resolved"] = false
				entry["ignored"] = false
				entry["event_data"] = ev.duplicate(true)
			_push_feed(entry)
	else:
		var text2: String = str(ev.get("text", ""))
		var role: String = "member1"
		if turns.size() > 0:
			var t0: Dictionary = turns[0]
			text2 = _replace_member_placeholders(str(t0.get("text", "")), ev)
			role = str(t0.get("speaker_role", "member1"))
		var sm: Dictionary = _resolve_speaker(role, ev, bystander_cache)
		if sm.is_empty():
			sm = _resolve_speaker("member1", ev, bystander_cache)
		var sp_name2: String = str(sm.get("username", "群友"))
		var sp_id2: int = int(sm.get("id", -1))
		if text2.strip_edges() == "":
			text2 = str(ev.get("text", ""))
		_push_feed({
			"kind": "event",
			"actionable": true,
			"resolved": false,
			"ignored": false,
			"text": text2,
			"speaker": sp_name2,
			"speaker_id": sp_id2,
			"avatar_seed": int(sm.get("avatar_seed", hash(sp_name2))),
			"role_tag": _member_role_tag(sp_id2),
			"event_instance_id": iid,
			"event_id": str(ev.get("id", "")),
			"category": cat,
			"title": title,
			"event_data": ev.duplicate(true)
		})

func _sync_pending_to_feed() -> int:
	var added: int = 0
	for ev in EventManager.get_pending_events():
		var iid: String = str(ev.get("instance_id", ""))
		if iid == "":
			continue
		var exists: bool = false
		for entry in feed_items:
			if str(entry.get("event_instance_id", "")) == iid:
				exists = true
				break
		if not exists:
			_push_event_feed_entries(ev)
			added += 1
	return added

func _push_ambient_chatter(count: int) -> void:
	if ModerationManager.is_global_mute_active():
		_push_system("全员禁言中，群聊里静悄悄的…")
		return
	var members: Array = MemberGenerator.get_members_data()
	if members.is_empty():
		return
	var pool: Array = AMBIENT_LINES.duplicate()
	pool.shuffle()
	var pool_members: Array = members.duplicate()
	pool_members.shuffle()
	var limit: int = min(count, pool.size())
	var speaker_idx: int = 0
	for i in range(limit):
		var m: Dictionary = {}
		var guard: int = 0
		while speaker_idx < pool_members.size() and guard < pool_members.size():
			guard += 1
			var cand: Dictionary = pool_members[speaker_idx]
			speaker_idx += 1
			if not ModerationManager.is_observer(int(cand.get("id", -1))):
				m = cand
				break
		if m.is_empty():
			break
		var mid: int = int(m.get("id", -1))
		var uname: String = str(m.get("username", "群友"))
		_push_feed({
			"kind": "ambient",
			"text": str(pool[i]),
			"speaker": uname,
			"speaker_id": mid,
			"avatar_seed": int(m.get("avatar_seed", 1)),
			"role_tag": _member_role_tag(mid)
		})

func _find_feed_event_entry(iid: String) -> Dictionary:
	for entry in feed_items:
		if str(entry.get("event_instance_id", "")) == iid and entry.get("actionable", false):
			return entry
	return {}

func _find_event_data_by_instance(iid: String) -> Dictionary:
	var entry: Dictionary = _find_feed_event_entry(iid)
	if not entry.is_empty() and entry.has("event_data"):
		return entry["event_data"]
	for ev in EventManager.get_pending_events():
		if str(ev.get("instance_id", "")) == iid or str(ev.get("id", "")) == iid:
			return ev
	return {}

func _mark_feed_event_resolved(iid: String, ignored: bool, label: String) -> void:
	for entry in feed_items:
		if str(entry.get("event_instance_id", "")) == iid and entry.get("actionable", false) and not entry.get("resolved", false):
			entry["resolved"] = true
			entry["ignored"] = ignored
			entry["resolved_label"] = label


# ═════════════════════════════════════════════════════════════════════════════
# Feed rendering
# ═════════════════════════════════════════════════════════════════════════════

func _render_feed() -> void:
	if feed_list == null:
		return
	_clear_children(feed_list)
	var start_idx: int = max(0, feed_items.size() - FEED_RENDER_LIMIT)
	for i in range(start_idx, feed_items.size()):
		var row: Control = _build_feed_row(feed_items[i])
		if row != null:
			feed_list.add_child(row)
	_scroll_feed_to_bottom()

func _scroll_feed_to_bottom() -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if is_instance_valid(feed_scroll):
		var bar: VScrollBar = feed_scroll.get_v_scroll_bar()
		feed_scroll.scroll_vertical = int(bar.max_value)

func _build_feed_row(entry: Dictionary) -> Control:
	var kind: String = str(entry.get("kind", "system"))
	match kind:
		"day_header":
			return _build_day_header_row(entry)
		"summary":
			return _build_summary_row(entry)
		"result":
			return _build_result_row(entry)
		"system":
			return _build_system_row(entry)
		"chat", "ambient", "event":
			return _build_message_row(entry)
	return _build_system_row(entry)

func _build_day_header_row(entry: Dictionary) -> Control:
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_top", 6)
	m.add_theme_constant_override("margin_bottom", 2)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	m.add_child(row)
	row.add_child(_hsep())
	var lbl := _label("第 " + str(int(entry.get("day", GameState.current_day))) + " 天", 12, C_MUTED)
	row.add_child(lbl)
	row.add_child(_hsep())
	return m

func _build_system_row(entry: Dictionary) -> Control:
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_top", 1)
	m.add_theme_constant_override("margin_bottom", 1)
	var lbl := _label("· " + _strip_emoji(str(entry.get("text", ""))) + " ·", 11, C_MUTED, true)
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	m.add_child(lbl)
	return m

func _build_summary_row(entry: Dictionary) -> Control:
	var card := _panel(Color("#182235"), 10, C_BORDER, 1, 0)
	var sb: StyleBoxFlat = card.get_theme_stylebox("panel")
	sb.border_width_left = 3
	sb.border_color = C_ACCENT
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 9
	sb.content_margin_bottom = 9
	var lbl := _label(str(entry.get("text", "")), 12, C_SUBTEXT, true)
	lbl.add_theme_constant_override("line_spacing", 3)
	card.add_child(lbl)
	return card

func _build_result_row(entry: Dictionary) -> Control:
	var negative: bool = bool(entry.get("negative", false))
	var accent: Color = C_RED if negative else C_GREEN
	var card := _panel(Color("#1b2030"), 10, Color(accent.r, accent.g, accent.b, 0.35), 1, 0)
	var sb: StyleBoxFlat = card.get_theme_stylebox("panel")
	sb.border_width_left = 3
	sb.border_color = accent
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	var lbl := _label(str(entry.get("text", "")), 12, C_TEXT, true)
	lbl.add_theme_constant_override("line_spacing", 2)
	card.add_child(lbl)
	return card

func _build_message_row(entry: Dictionary) -> Control:
	var kind: String = str(entry.get("kind", "chat"))
	var is_event: bool = kind == "event"
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var speaker: String = str(entry.get("speaker", "群友"))
	var seed_val: int = int(entry.get("avatar_seed", hash(speaker)))
	row.add_child(_make_avatar(speaker, seed_val, 30))
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 3)
	row.add_child(col)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	col.add_child(head)
	head.add_child(_label(speaker, 12, _name_color(seed_val)))
	var role_tag: String = str(entry.get("role_tag", ""))
	if role_tag != "":
		var role_color: Color = C_AMBER if role_tag == "管理员" else C_ACCENT_HI
		head.add_child(_badge(role_tag, role_color))
	var is_selected: bool = str(entry.get("id", "")) == selected_event_id and selected_event_id != ""
	var bubble_bg: Color = C_PANEL_HI if is_selected else C_PANEL_ALT
	var border: Color = C_BORDER
	var bw: int = 1
	var resolved: bool = bool(entry.get("resolved", false))
	var actionable: bool = bool(entry.get("actionable", false))
	if is_event:
		var cat: String = str(entry.get("category", "drama"))
		if actionable and not resolved:
			border = CAT_COLOR.get(cat, C_AMBER)
			bw = 1
		if is_selected:
			border = C_ACCENT
			bw = 2
	var bubble := _panel(bubble_bg, 10, border, bw, 0)
	var bsb: StyleBoxFlat = bubble.get_theme_stylebox("panel")
	bsb.content_margin_left = 11
	bsb.content_margin_right = 11
	bsb.content_margin_top = 8
	bsb.content_margin_bottom = 8
	bubble.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_child(bubble)
	var bv := VBoxContainer.new()
	bv.add_theme_constant_override("separation", 6)
	bubble.add_child(bv)
	var text_color: Color = C_TEXT if not resolved else C_MUTED
	bv.add_child(_label(str(entry.get("text", "")), 13, text_color, true))
	if is_event:
		var foot := HBoxContainer.new()
		foot.add_theme_constant_override("separation", 6)
		bv.add_child(foot)
		if resolved:
			var tag: String = "已放任不管" if bool(entry.get("ignored", false)) else ("已处理：" + str(entry.get("resolved_label", "")))
			var fl := _label(tag, 11, C_MUTED, true)
			foot.add_child(fl)
		else:
			var cat2: String = str(entry.get("category", "drama"))
			var cat_col: Color = CAT_COLOR.get(cat2, C_AMBER)
			foot.add_child(_badge(str(CAT_LABEL.get(cat2, "事件")) + " · " + str(entry.get("title", "群内事件")), cat_col))
			foot.add_child(_spacer())
			var btn := _styled_button("处理 ›", "primary", 12)
			btn.custom_minimum_size = Vector2(62, 28)
			var iid: String = str(entry.get("event_instance_id", ""))
			btn.pressed.connect(func(): _select_event(iid))
			foot.add_child(btn)
	return row


# ═════════════════════════════════════════════════════════════════════════════
# Event selection & resolution
# ═════════════════════════════════════════════════════════════════════════════

func _select_event(iid: String) -> void:
	if iid == "" or resolved_ids.has(iid):
		return
	selected_event_id = iid
	_active_tab = "events"
	_sync_tab_buttons()
	_rebuild_tab_content(true)
	_render_feed()

func _action_preview(action: Dictionary) -> String:
	if action.is_empty():
		return ""
	match str(action.get("type", "")):
		"temp_ban": return "封禁 " + str(int(action.get("duration", 3))) + " 天"
		"kick": return "踢出成员"
		"global_mute": return "全员禁言 " + str(int(action.get("duration", 1))) + " 天"
		"add_rule": return "新增群规"
		"edit_rule": return "修改群规"
		"remove_rule": return "删除群规"
		"trigger_vote": return "发起群投票"
	return ""

func _choice_effect_preview(choice: Dictionary) -> String:
	var parts: Array[String] = []
	for o in choice.get("outcomes", []):
		if o is Dictionary and o.has("stat") and o.has("amount"):
			var stat: String = str(o["stat"])
			var amt: int = int(o["amount"])
			parts.append(str(STAT_NAMES.get(stat, stat)) + (" +" if amt >= 0 else " ") + str(amt))
		if o is Dictionary and bool(o.get("delayed", false)):
			parts.append("有后续影响")
	var atag: String = _action_preview(choice.get("action", {}))
	if atag != "":
		parts.append(atag)
	return " · ".join(parts)

func _resolve_event(iid: String, choice_index: int) -> void:
	if _ending_triggered or resolved_ids.has(iid):
		return
	var ev: Dictionary = _find_event_data_by_instance(iid)
	if ev.is_empty():
		return
	var before: Dictionary = _stats_snapshot()
	var result: Dictionary = EventManager.resolve_event(iid, choice_index)
	if result.is_empty():
		return
	resolved_ids[iid] = true
	var choice: Dictionary = result.get("choice", {})
	var outcomes: Array = result.get("outcomes", [])
	for outcome in outcomes:
		if outcome is Dictionary and outcome.has("stat") and outcome.has("amount"):
			_apply_stat_outcome(str(outcome["stat"]), int(outcome["amount"]))
	if choice.has("action"):
		_dispatch_action(choice["action"], ev)
	if str(ev.get("id", "")) in PUBLICITY_EVENT_IDS:
		ModerationManager.trigger_publicity_surge()
	var after: Dictionary = _stats_snapshot()
	var deltas: Dictionary = _diff_stats(before, after)
	var title: String = str(ev.get("title", "群内事件"))
	var choice_text: String = str(choice.get("text", "已处理"))
	_mark_feed_event_resolved(iid, false, choice_text)
	_day_resolved.append({"instance_id": iid, "title": title, "choice_text": choice_text, "deltas": deltas})
	_push_admin_log("处理「" + title + "」：" + choice_text + "（" + _deltas_text(deltas) + "）")
	if selected_event_id == iid:
		selected_event_id = ""
	_push_feed({
		"kind": "result",
		"day": GameState.current_day,
		"text": "已处理「" + title + "」 → " + choice_text + "
" + _deltas_text(deltas)
	})
	_flash_deltas(deltas)
	_play_outcome_sfx(deltas)
	_show_toast("已处理「" + title + "」  " + _deltas_text(deltas), C_ACCENT)
	_update_top_bar()
	_render_feed()
	_refresh_tabs()
	_save_game()

func _ignore_event(iid: String, silent: bool = false) -> void:
	if _ending_triggered or resolved_ids.has(iid):
		return
	var ev: Dictionary = _find_event_data_by_instance(iid)
	if ev.is_empty():
		return
	var before: Dictionary = _stats_snapshot()
	var res: Dictionary = EventManager.ignore_event(iid)
	if res.is_empty():
		return
	resolved_ids[iid] = true
	var outcomes: Array = res.get("outcomes", [])
	for o in outcomes:
		if o is Dictionary and o.has("stat") and o.has("amount"):
			_apply_stat_outcome(str(o["stat"]), int(o["amount"]))
	var after: Dictionary = _stats_snapshot()
	var deltas: Dictionary = _diff_stats(before, after)
	var title: String = str(ev.get("title", "群内事件"))
	var cat: String = str(ev.get("category", "drama"))
	var penalty_stat: String = str(CAT_PENALTY_STAT.get(cat, "morale"))
	_day_ignored.append({"instance_id": iid, "title": title, "category": cat, "penalty_stat": penalty_stat, "amount": -EventManager.IGNORE_PENALTY_AMOUNT})
	_mark_feed_event_resolved(iid, true, "放任不管")
	_push_admin_log("放任「" + title + "」：" + _deltas_text(deltas))
	if selected_event_id == iid:
		selected_event_id = ""
	_push_feed({
		"kind": "result",
		"negative": true,
		"day": GameState.current_day,
		"text": "放任不管「" + title + "」 " + _deltas_text(deltas)
	})
	_flash_deltas(deltas)
	if not silent:
		AudioManager.play_sfx("negative")
		_show_toast("放任「" + title + "」  " + _deltas_text(deltas), C_AMBER)
	_update_top_bar()
	_render_feed()
	_refresh_tabs()
	_save_game()

func _apply_stat_outcome(stat: String, amount: int) -> void:
	if amount == 0:
		return
	if stat == "member_count":
		_change_roster_size(amount)
	else:
		GameState.modify_stat(stat, amount)

func _change_roster_size(delta: int) -> void:
	var changed: int = 0
	if delta > 0:
		for _i in range(delta):
			MemberGenerator.add_member()
			changed += 1
	elif delta < 0:
		for _i in range(-delta):
			var target: Dictionary = _pick_removable_member()
			if target.is_empty():
				break
			var leaving_name: String = str(target.get("username", "成员"))
			if MemberGenerator.remove_member(int(target["id"])):
				changed += 1
				_push_system(leaving_name + " 离开了群组")
		if changed == 0 and MemberGenerator.get_member_count() == 0:
			GameState.member_count = 0
			GameState._check_game_conditions()
			GameState.stats_changed.emit()
			return
	GameState.member_count = MemberGenerator.get_member_count()
	GameState._check_game_conditions()
	GameState.stats_changed.emit()

func _pick_removable_member() -> Dictionary:
	var members: Array = MemberGenerator.get_members_data()
	for i in range(members.size() - 1, -1, -1):
		var m: Dictionary = members[i]
		var mid: int = int(m.get("id", -1))
		if ModerationManager.is_admin(mid) or ModerationManager.is_observer(mid):
			continue
		return m
	return {}

func _dispatch_action(action: Dictionary, ev: Dictionary) -> void:
	var action_type: String = str(action.get("type", ""))
	match action_type:
		"add_rule":
			var rule_text: String = str(action.get("text", ""))
			if rule_text != "":
				ModerationManager.add_rule(rule_text)
		"edit_rule":
			var rule_id: String = str(action.get("rule_id", ""))
			var new_text: String = str(action.get("text", ""))
			if rule_id != "" and new_text != "":
				ModerationManager.edit_rule(rule_id, new_text)
		"remove_rule":
			var rid: String = str(action.get("rule_id", ""))
			if rid != "":
				ModerationManager.remove_rule(rid)
		"temp_ban":
			var target_id: int = _resolve_action_target(action, ev)
			if target_id != -1:
				ModerationManager.apply_temp_ban(target_id, int(action.get("duration", 3)))
		"kick":
			var target_id2: int = _resolve_action_target(action, ev)
			if target_id2 != -1:
				ModerationManager.kick_member(target_id2)
		"global_mute":
			ModerationManager.apply_global_mute(int(action.get("duration", 1)))
		"trigger_vote":
			var topic: String = str(action.get("topic", "群内投票"))
			var options: Array = action.get("options", ["赞成", "反对", "弃权"])
			var result_action: Dictionary = action.get("result_action", {})
			VoteManager.create_vote(topic, options, result_action)
			_push_admin_log("发起投票：" + topic)

func _resolve_action_target(action: Dictionary, ev: Dictionary) -> int:
	var role: String = str(action.get("target", "member1"))
	var mid: int = int(ev.get(role + "_id", -1))
	if mid != -1 and not MemberGenerator.get_member(mid).is_empty():
		return mid
	# Fallback: first non-admin member in the roster.
	for m in MemberGenerator.get_members_data():
		var cand: int = int(m.get("id", -1))
		if not ModerationManager.is_admin(cand):
			return cand
	return -1


# ═════════════════════════════════════════════════════════════════════════════
# Day flow
# ═════════════════════════════════════════════════════════════════════════════

func _start_fresh_feed() -> void:
	if not feed_items.is_empty():
		return
	_push_feed({"kind": "day_header", "text": "第 " + str(GameState.current_day) + " 天"})
	if EventManager.get_pending_events().is_empty():
		_push_ambient_chatter(randi_range(2, 4))
		_surface_new_day_events()
	else:
		_push_system("已恢复第 " + str(GameState.current_day) + " 天的群聊")
		_sync_pending_to_feed()

func _surface_new_day_events() -> void:
	var members: Array = MemberGenerator.get_members_data()
	EventManager.surface_day_events(members)
	_sync_pending_to_feed()

func _on_inbox_updated() -> void:
	var added: int = _sync_pending_to_feed()
	if added > 0:
		_update_top_bar()
		_render_feed()
		_refresh_tabs()

func _on_next_day_pressed() -> void:
	if _ending_triggered or _advancing or not GameState.is_game_active:
		return
	AudioManager.play_sfx("click")
	var pending_count: int = EventManager.get_pending_events().size()
	if pending_count > 0:
		_show_confirm("结束今天？", "还有 " + str(pending_count) + " 件事没有处理。\n现在结束今天，它们将按「放任」结算（每件 -4 对应指标）。", "结束并进入明天", _do_advance_day)
	else:
		_do_advance_day()

func _do_advance_day() -> void:
	if _advancing or _ending_triggered or not GameState.is_game_active:
		return
	_advancing = true
	GameState.advance_day()
	_advancing = false

func _on_day_advanced(new_day: int) -> void:
	if _ending_triggered:
		return
	# 1) Lingering events from the day that just ended become "放任".
	if not EventManager.get_pending_events().is_empty():
		var lingering: Array = EventManager.get_pending_events().duplicate()
		for ev in lingering:
			var iid: String = str(ev.get("instance_id", ev.get("id", "")))
			_ignore_event(iid, true)
	if _ending_triggered or not GameState.is_game_active:
		return
	# 2) Timed moderation state & votes.
	ModerationManager.on_day_advanced()
	if VoteManager.has_method("on_day_advanced"):
		VoteManager.on_day_advanced()
	if ModerationManager.is_global_mute_active():
		GameState.modify_stat("activity", -ModerationManager.GLOBAL_MUTE_ACTIVITY_DECAY)
	if _ending_triggered or not GameState.is_game_active:
		return
	# 3) Reaching the day after the final day completes the run.
	if new_day > GameState.DAYS_TO_WIN:
		GameState.complete_game()
		return
	# 4) Summary of the day that just ended.
	_append_day_summary(new_day - 1)
	# 5) Start the new day.
	_day_resolved.clear()
	_day_ignored.clear()
	_encouraged_today.clear()
	selected_event_id = ""
	_editing_rule_id = ""
	_day_start_stats = _stats_snapshot()
	GameState.reset_pacing_accumulator()
	_push_feed({"kind": "day_header", "text": "第 " + str(new_day) + " 天"})
	_push_ambient_chatter(randi_range(2, 4))
	_surface_new_day_events()
	_update_top_bar()
	_render_feed()
	_refresh_tabs()
	_save_game()
	if new_day % 7 == 0:
		_show_weekly_summary()
	else:
		AudioManager.play_sfx("notification")

func _append_day_summary(ended_day: int) -> void:
	var lines: Array[String] = []
	lines.append("处理了 " + str(_day_resolved.size()) + " 件事，放任 " + str(_day_ignored.size()) + " 件")
	for r in _day_resolved:
		var line: String = "· " + str(r.get("title", "")) + " → " + str(r.get("choice_text", ""))
		var d: Dictionary = r.get("deltas", {})
		if not d.is_empty():
			line += "（" + _deltas_text(d) + "）"
		lines.append(line)
	for ig in _day_ignored:
		lines.append("· 放任「" + str(ig.get("title", "")) + "」 → " + str(STAT_NAMES.get(str(ig.get("penalty_stat", "morale")), "")) + " " + str(int(ig.get("amount", -4))))
	var now: Dictionary = _stats_snapshot()
	if not _day_start_stats.is_empty():
		var net: Dictionary = _diff_stats(_day_start_stats, now)
		if not net.is_empty():
			lines.append("当天净变化（含每日自然回落）：" + _deltas_text(net))
	_push_feed({"kind": "summary", "day": ended_day, "text": "第 " + str(ended_day) + " 天结束\n" + "\n".join(lines)})

func _show_weekly_summary() -> void:
	if _weekly_overlay_open:
		return
	var summary_scene: PackedScene = load("res://scenes/WeeklySummary.tscn")
	if summary_scene == null:
		return
	_weekly_overlay_open = true
	_pre_overlay_pacing = GameState.pacing_mode
	if GameState.pacing_mode != "pause":
		GameState.set_pacing_mode("pause")
	var summary: Control = summary_scene.instantiate()
	add_child(summary)
	if summary.has_signal("dismissed"):
		summary.dismissed.connect(_on_weekly_dismissed)

func _on_weekly_dismissed() -> void:
	_weekly_overlay_open = false
	if _pre_overlay_pacing != "" and _pre_overlay_pacing != "pause" and GameState.is_game_active:
		GameState.set_pacing_mode(_pre_overlay_pacing)
	_pre_overlay_pacing = ""
	_sync_pacing_buttons()

func _on_delayed_consequence(outcome: Dictionary) -> void:
	var stat: String = str(outcome.get("stat", ""))
	var amount: int = int(outcome.get("amount", 0))
	if stat == "":
		return
	var sign_str: String = "+" if amount >= 0 else ""
	_push_system("后续影响显现：" + str(STAT_NAMES.get(stat, stat)) + " " + sign_str + str(amount))
	AudioManager.play_sfx("positive" if amount >= 0 else "negative", -4.0)
	_show_toast("后续影响：" + str(STAT_NAMES.get(stat, stat)) + " " + sign_str + str(amount), C_AMBER if amount < 0 else C_GREEN)
	_update_top_bar()
	_render_feed()

func _on_game_over(reason: String) -> void:
	if _ending_triggered:
		return
	_ending_triggered = true
	_close_modal()
	_update_top_bar()
	AudioManager.play_sfx("negative")
	_show_toast("群组解散了……", C_RED)
	await get_tree().create_timer(1.3).timeout
	if is_inside_tree():
		get_tree().change_scene_to_file("res://scenes/GameOver.tscn")

func _on_victory(_grade: String) -> void:
	if _ending_triggered:
		return
	_ending_triggered = true
	_close_modal()
	_update_top_bar()
	AudioManager.play_sfx("achievement")
	_show_toast("经营满 " + str(GameState.DAYS_TO_WIN) + " 天！正在结算评级…", C_AMBER)
	await get_tree().create_timer(1.3).timeout
	if is_inside_tree():
		get_tree().change_scene_to_file("res://scenes/GameOver.tscn")

func _on_golden_era() -> void:
	SteamManager.unlock_achievement("GOLDEN_ERA")
	AudioManager.play_sfx("achievement")
	_show_toast("黄金时代！群组达到了巅峰！", C_AMBER)
	_push_system("群组进入黄金时代！")
	_render_feed()


# ═════════════════════════════════════════════════════════════════════════════
# Side panel: tabs
# ═════════════════════════════════════════════════════════════════════════════

func _set_tab(tab: String) -> void:
	AudioManager.play_sfx("click")
	_active_tab = tab
	_sync_tab_buttons()
	_rebuild_tab_content(true)

func _refresh_tabs() -> void:
	_sync_tab_buttons()
	_rebuild_tab_content(false)

func _sync_tab_buttons() -> void:
	if tab_buttons.is_empty():
		return
	var pending_count: int = EventManager.get_pending_events().size()
	var req_count: int = ModerationManager.join_requests.size()
	for t in TAB_ORDER:
		var b: Button = tab_buttons[t]
		var text: String = str(TAB_TITLES[t])
		var hot: bool = false
		if t == "events" and pending_count > 0:
			text += " " + str(pending_count)
			hot = true
		elif t == "requests" and req_count > 0:
			text += " " + str(req_count)
			hot = true
		b.text = text
		b.button_pressed = (t == _active_tab)
		var col: Color = C_MUTED
		if t == _active_tab:
			col = C_TEXT
		elif hot:
			col = C_AMBER
		b.add_theme_color_override("font_color", col)

func _rebuild_tab_content(reset_scroll: bool = false) -> void:
	if tab_content == null:
		return
	var prev_scroll: int = 0
	if tab_scroll != null and not reset_scroll:
		prev_scroll = tab_scroll.scroll_vertical
	_clear_children(tab_content)
	_member_detail_box = null
	_member_list_box = null
	_dm_input = null
	match _active_tab:
		"events": _build_events_tab()
		"members": _build_members_tab()
		"requests": _build_requests_tab()
		"rules": _build_rules_tab()
		"log": _build_log_tab()
		"dm": _build_dm_tab()
	if tab_scroll != null:
		call_deferred("_restore_tab_scroll", reset_scroll, prev_scroll)

func _restore_tab_scroll(reset_scroll: bool, prev_scroll: int) -> void:
	if tab_scroll == null or not is_instance_valid(tab_scroll):
		return
	if reset_scroll:
		tab_scroll.scroll_vertical = 0
	else:
		tab_scroll.scroll_vertical = prev_scroll

func _focus_line_edit(le) -> void:
	if le is LineEdit and is_instance_valid(le):
		le.grab_focus()
		le.caret_column = le.text.length()

func _ensure_tab_control_visible(control: Control) -> void:
	await get_tree().process_frame
	await get_tree().process_frame
	if control != null and is_instance_valid(control) and tab_scroll != null and is_instance_valid(tab_scroll):
		tab_scroll.ensure_control_visible(control)


# ── Events tab ────────────────────────────────────────────────────────────────

func _build_events_tab() -> void:
	var pending: Array = EventManager.get_pending_events()
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	tab_content.add_child(head)
	head.add_child(_label("今日待处理事件", 15, C_TEXT))
	head.add_child(_label(str(pending.size()) + " 件", 13, C_AMBER if pending.size() > 0 else C_GREEN))
	tab_content.add_child(_label("做出选择会立刻生效；没处理的事件在结束当天时按「放任」结算，每件 -4 对应指标。", 11, C_MUTED, true))
	if pending.is_empty():
		var empty_panel := _panel(C_PANEL_ALT, 10, C_BORDER, 1, 14)
		var ev_box := VBoxContainer.new()
		ev_box.add_theme_constant_override("separation", 5)
		empty_panel.add_child(ev_box)
		ev_box.add_child(_label("今天的事件都处理完了", 14, C_GREEN))
		ev_box.add_child(_label("可以继续管理成员、审批入群申请或调整群规；准备好后点右上角「结束今天」。", 12, C_MUTED, true))
		tab_content.add_child(empty_panel)
	for ev in pending:
		var iid: String = str(ev.get("instance_id", ev.get("id", "")))
		var card: PanelContainer = _build_event_card(ev, iid)
		tab_content.add_child(card)
		if iid == selected_event_id:
			_ensure_tab_control_visible.call_deferred(card)
	if not _day_resolved.is_empty() or not _day_ignored.is_empty():
		tab_content.add_child(_section_title("今日处理记录"))
		for r in _day_resolved:
			var line: String = "已处理「" + str(r.get("title", "")) + "」→ " + str(r.get("choice_text", ""))
			var d: Dictionary = r.get("deltas", {})
			if not d.is_empty():
				line += "（" + _deltas_text(d) + "）"
			tab_content.add_child(_label(line, 12, C_MUTED, true))
		for ig in _day_ignored:
			tab_content.add_child(_label("已放任「" + str(ig.get("title", "")) + "」→ " + str(STAT_NAMES.get(str(ig.get("penalty_stat", "morale")), "")) + " " + str(int(ig.get("amount", -4))), 12, C_MUTED, true))

func _build_event_card(ev: Dictionary, iid: String) -> PanelContainer:
	var selected: bool = (iid == selected_event_id)
	var cat: String = str(ev.get("category", "drama"))
	var cat_color: Color = CAT_COLOR.get(cat, C_MUTED)
	var card := _panel(C_PANEL_HI if selected else C_PANEL_ALT, 10, cat_color if selected else C_BORDER, 1, 0)
	var sb: StyleBoxFlat = card.get_theme_stylebox("panel")
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 11
	sb.content_margin_bottom = 11
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	card.add_child(v)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	v.add_child(row)
	row.add_child(_badge(str(CAT_LABEL.get(cat, "事件")), cat_color))
	var title := _label(str(ev.get("title", "群内事件")), 15, C_TEXT)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	row.add_child(title)
	var penalty_stat: String = str(CAT_PENALTY_STAT.get(cat, "morale"))
	var ignore_btn := _styled_button("放任 -4" + str(STAT_NAMES.get(penalty_stat, "")), "ghost", 11)
	ignore_btn.tooltip_text = "不处理这件事：结束时" + str(STAT_NAMES.get(penalty_stat, "")) + " -4"
	ignore_btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	ignore_btn.pressed.connect(func(): _ignore_event(iid))
	row.add_child(ignore_btn)
	v.add_child(_label(_replace_member_placeholders(str(ev.get("text", "")), ev), 13, C_SUBTEXT, true))
	var choices: Array = ev.get("choices", [])
	for i in range(choices.size()):
		v.add_child(_build_choice_row(ev, iid, i))
	return card

func _build_choice_row(_ev: Dictionary, iid: String, idx: int) -> PanelContainer:
	var ev2: Dictionary = _find_event_data_by_instance(iid)
	var choice: Dictionary = {}
	if not ev2.is_empty() and idx < ev2.get("choices", []).size():
		choice = ev2["choices"][idx]
	if choice.is_empty():
		return _panel(C_CHIP, 8, Color.TRANSPARENT, 0, 8)
	var panel := _panel(C_CHIP, 8, Color.TRANSPARENT, 0, 0)
	var psb: StyleBoxFlat = panel.get_theme_stylebox("panel")
	psb.content_margin_left = 10
	psb.content_margin_right = 8
	psb.content_margin_top = 8
	psb.content_margin_bottom = 8
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	panel.add_child(row)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 3)
	row.add_child(v)
	v.add_child(_label(str(choice.get("text", "选项")), 14, C_TEXT, true))
	var preview: String = _choice_effect_preview(choice)
	if preview != "":
		v.add_child(_label(preview, 12, C_MUTED, true))
	var pick := _styled_button("选择", "primary", 13)
	pick.custom_minimum_size = Vector2(58, 34)
	pick.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var captured_idx: int = idx
	pick.pressed.connect(func(): _resolve_event(iid, captured_idx))
	row.add_child(pick)
	return panel


# ── Members tab ───────────────────────────────────────────────────────────────

func _build_members_tab() -> void:
	var members: Array = MemberGenerator.get_members_data()
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	tab_content.add_child(head)
	head.add_child(_label("群成员 " + str(members.size()) + " 人", 15, C_TEXT))
	head.add_child(_spacer())
	var invite_btn := _styled_button("邀请新人", "secondary", 12)
	invite_btn.tooltip_text = "邀请一位新成员：活跃 +3，士气 +2"
	invite_btn.pressed.connect(_on_invite_pressed)
	head.add_child(invite_btn)
	var search := LineEdit.new()
	search.placeholder_text = "搜索成员昵称…"
	search.text = _member_search
	_style_line_edit(search, 13)
	search.text_changed.connect(_on_member_search_changed)
	tab_content.add_child(search)
	_member_detail_box = VBoxContainer.new()
	_member_detail_box.add_theme_constant_override("separation", 8)
	tab_content.add_child(_member_detail_box)
	tab_content.add_child(_hsep())
	_member_list_box = VBoxContainer.new()
	_member_list_box.add_theme_constant_override("separation", 4)
	tab_content.add_child(_member_list_box)
	_refresh_member_sections()

func _on_member_search_changed(new_text: String) -> void:
	_member_search = new_text
	_member_display_count = 16
	_refresh_member_sections()

func _on_member_show_more() -> void:
	_member_display_count += 24
	_refresh_member_sections()

func _on_invite_pressed() -> void:
	AudioManager.play_sfx("click")
	ModerationManager.invite_newcomer()
	_refresh_member_sections()

func _refresh_member_sections() -> void:
	if _member_detail_box == null or not is_instance_valid(_member_detail_box):
		return
	if _member_list_box == null or not is_instance_valid(_member_list_box):
		return
	_clear_children(_member_detail_box)
	_clear_children(_member_list_box)
	if selected_roster_member_id != -1:
		var m: Dictionary = MemberGenerator.get_member(selected_roster_member_id)
		if m.is_empty():
			selected_roster_member_id = -1
		else:
			_member_detail_box.add_child(_build_member_detail_card(m))
	if selected_roster_member_id == -1:
		_member_detail_box.add_child(_label("点击下方成员查看详情，可私聊、鼓励或执行管理操作。", 11, C_MUTED, true))
	var members: Array = MemberGenerator.get_members_data()
	var q: String = _member_search.strip_edges().to_lower()
	var filtered: Array = []
	for m in members:
		if q == "" or q in str(m.get("username", "")).to_lower():
			filtered.append(m)
	if filtered.is_empty():
		_member_list_box.add_child(_label("没有找到匹配的成员。", 12, C_MUTED))
		return
	var shown: int = 0
	for m in filtered:
		if shown >= _member_display_count:
			break
		_member_list_box.add_child(_build_member_row(m))
		shown += 1
	if filtered.size() > shown:
		var more := _styled_button("显示更多（还有 " + str(filtered.size() - shown) + " 人）", "ghost", 12)
		more.pressed.connect(_on_member_show_more)
		_member_list_box.add_child(more)

func _build_member_row(m: Dictionary) -> Button:
	var mid: int = int(m.get("id", -1))
	var selected: bool = (mid == selected_roster_member_id)
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(0, 36)
	btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_style_button(btn, "selected" if selected else "row", 13)
	var tags: Array[String] = []
	if ModerationManager.is_admin(mid):
		tags.append("管理员")
	if ModerationManager.is_observer(mid):
		tags.append("观察期")
	var suffix: String = ("  [" + " / ".join(tags) + "]") if not tags.is_empty() else ""
	btn.text = "  " + str(m.get("username", "成员")) + suffix + "      " + str(PERSONALITY_LABEL.get(str(m.get("personality", "")), "群员"))
	btn.pressed.connect(func(): _on_member_selected(mid))
	return btn

func _on_member_selected(member_id: int) -> void:
	AudioManager.play_sfx("click")
	selected_roster_member_id = member_id
	_refresh_member_sections()

func _build_member_detail_card(m: Dictionary) -> PanelContainer:
	var mid: int = int(m.get("id", -1))
	var uname: String = str(m.get("username", "成员"))
	var card := _panel(C_PANEL_HI, 10, C_ACCENT, 1, 0)
	var csb: StyleBoxFlat = card.get_theme_stylebox("panel")
	csb.content_margin_left = 12
	csb.content_margin_right = 12
	csb.content_margin_top = 10
	csb.content_margin_bottom = 10
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	card.add_child(v)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	v.add_child(row)
	row.add_child(_make_avatar(uname, int(m.get("avatar_seed", 0)), 34))
	var nv := VBoxContainer.new()
	nv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nv.add_theme_constant_override("separation", 1)
	row.add_child(nv)
	nv.add_child(_label(uname, 16, C_TEXT))
	var tags: Array[String] = []
	tags.append(str(PERSONALITY_LABEL.get(str(m.get("personality", "helpful")), "群员")))
	if ModerationManager.is_admin(mid):
		tags.append("管理员")
	if ModerationManager.is_observer(mid):
		tags.append("观察期 · 剩 " + str(ModerationManager.get_observer_remaining_days(mid)) + " 天")
	nv.add_child(_label(" · ".join(tags), 12, C_MUTED))
	v.add_child(_label("活跃度 " + str(int(m.get("activity_level", 0))) + " / 100    入群 " + str(int(m.get("tenure", 0))) + " 天    心情 " + str(int(m.get("morale", 60))), 12, C_MUTED))
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 6)
	flow.add_theme_constant_override("v_separation", 6)
	v.add_child(flow)
	var dm_btn := _styled_button("私聊", "primary", 12)
	dm_btn.pressed.connect(func(): _open_dm(mid))
	flow.add_child(dm_btn)
	var enc_btn := _styled_button("鼓励", "secondary", 12)
	enc_btn.disabled = _encouraged_today.has(str(mid))
	enc_btn.tooltip_text = "私信鼓励这位成员：士气 +1，活跃 +1（每人每天一次）"
	enc_btn.pressed.connect(func(): _encourage_member(mid))
	flow.add_child(enc_btn)
	var ban1 := _styled_button("禁言 1 天", "secondary", 12)
	ban1.tooltip_text = "临时禁言 1 天，期间移出群聊，到期自动恢复"
	ban1.pressed.connect(func(): _ask_moderation("禁言成员", "确定将「" + uname + "」禁言 1 天吗？\n禁言期间对方不在群里，1 天后自动恢复。", "确认禁言", func(): ModerationManager.apply_temp_ban(mid, 1)))
	flow.add_child(ban1)
	var ban3 := _styled_button("封禁 3 天", "secondary", 12)
	ban3.tooltip_text = "临时封禁 3 天，期间移出群聊，到期自动恢复"
	ban3.pressed.connect(func(): _ask_moderation("封禁成员", "确定将「" + uname + "」封禁 3 天吗？\n封禁期间对方不在群里，3 天后自动恢复。", "确认封禁", func(): ModerationManager.apply_temp_ban(mid, 3)))
	flow.add_child(ban3)
	var kick_btn := _styled_button("踢出", "danger", 12)
	kick_btn.tooltip_text = "永久移出群组，不会自动回来"
	kick_btn.pressed.connect(func(): _ask_moderation("踢出成员", "确定把「" + uname + "」踢出群组吗？\n对方不会自动回来。", "确认踢出", func(): ModerationManager.kick_member(mid)))
	flow.add_child(kick_btn)
	var pban_btn := _styled_button("永久封禁", "danger", 12)
	pban_btn.tooltip_text = "永久封禁，不会自动恢复"
	pban_btn.pressed.connect(func(): _ask_moderation("永久封禁", "确定永久封禁「" + uname + "」吗？\n此操作不会自动恢复。", "确认封禁", func(): ModerationManager.apply_permanent_ban(mid)))
	flow.add_child(pban_btn)
	if ModerationManager.is_admin(mid):
		var revoke := _styled_button("撤销管理员", "ghost", 12)
		revoke.pressed.connect(func(): _on_admin_toggle_pressed(mid))
		flow.add_child(revoke)
	else:
		var appoint := _styled_button("任命管理员", "secondary", 12)
		appoint.tooltip_text = "管理员会在每天结束时自动处理群务（可能封禁成员、审批申请、置顶消息），误操作可在「记录」里撤销"
		appoint.pressed.connect(func(): _on_admin_toggle_pressed(mid))
		flow.add_child(appoint)
	return card

func _ask_moderation(title: String, body: String, ok_text: String, on_ok: Callable) -> void:
	_show_confirm(title, body, ok_text, on_ok)

func _on_admin_toggle_pressed(member_id: int) -> void:
	AudioManager.play_sfx("click")
	if ModerationManager.is_admin(member_id):
		ModerationManager.revoke_admin(member_id)
	else:
		ModerationManager.appoint_admin(member_id)
	_refresh_member_sections()
	_refresh_tabs()

func _encourage_member(member_id: int) -> void:
	if _encouraged_today.has(str(member_id)):
		return
	var m: Dictionary = MemberGenerator.get_member(member_id)
	if m.is_empty():
		return
	_encouraged_today[str(member_id)] = true
	AudioManager.play_sfx("positive", -4.0)
	var uname: String = str(m.get("username", "群友"))
	var before: Dictionary = _stats_snapshot()
	GameState.modify_stat("morale", 1)
	GameState.modify_stat("activity", 1)
	var deltas: Dictionary = _diff_stats(before, _stats_snapshot())
	var reply: String = _pick_dm_reply(str(m.get("personality", "helpful")))
	_append_dm_message(member_id, "群主", "最近辛苦了，群里能有你真好，继续加油！")
	_append_dm_message(member_id, uname, reply)
	_push_feed({"kind": "chat", "speaker": uname, "speaker_id": member_id, "avatar_seed": int(m.get("avatar_seed", 0)), "role_tag": _member_role_tag(member_id), "text": reply})
	_push_admin_log("鼓励了 " + uname + "（" + _deltas_text(deltas) + "）")
	_flash_deltas(deltas)
	_show_toast("已鼓励 " + uname + "  " + _deltas_text(deltas), C_GREEN)
	_update_top_bar()
	_render_feed()
	if _active_tab == "dm":
		_rebuild_tab_content(false)
	elif _active_tab == "members":
		_refresh_member_sections()

func _pick_dm_reply(personality: String) -> String:
	var arr: Array = DM_REPLIES.get(personality, ["收到，谢谢群主！"])
	return str(arr[randi() % arr.size()])


# ── Requests tab ──────────────────────────────────────────────────────────────

func _build_requests_tab() -> void:
	var reg_card := _panel(C_PANEL_ALT, 10, C_BORDER, 1, 0)
	var rsb: StyleBoxFlat = reg_card.get_theme_stylebox("panel")
	rsb.content_margin_left = 12
	rsb.content_margin_right = 12
	rsb.content_margin_top = 11
	rsb.content_margin_bottom = 11
	var rv := VBoxContainer.new()
	rv.add_theme_constant_override("separation", 6)
	reg_card.add_child(rv)
	var rrow := HBoxContainer.new()
	rrow.add_theme_constant_override("separation", 8)
	rv.add_child(rrow)
	rrow.add_child(_label("开放注册", 15, C_TEXT))
	rrow.add_child(_spacer())
	var is_open: bool = ModerationManager.registration_open
	if is_open:
		rrow.add_child(_badge("进行中 · 剩 " + str(ModerationManager.get_registration_remaining_days()) + " 天", C_GREEN))
	else:
		rrow.add_child(_badge("已关闭", C_MUTED))
	rv.add_child(_label("开放注册持续 3 天：期间新的申请者会自动加入，并进入 2 天只读观察期（观察期内不参与闲聊）。", 11, C_MUTED, true))
	var open_btn := _styled_button("开放注册（3 天）" if not is_open else "注册开放中…", "secondary", 12)
	open_btn.disabled = is_open
	open_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	open_btn.pressed.connect(_on_open_registration_pressed)
	rv.add_child(open_btn)
	tab_content.add_child(reg_card)

	var reqs: Array = ModerationManager.join_requests
	tab_content.add_child(_section_title("入群申请（" + str(reqs.size()) + "）"))
	if reqs.is_empty():
		tab_content.add_child(_label("暂时没有新的入群申请。开放注册或处理好宣传类事件后，会有更多人申请加入。", 12, C_MUTED, true))
	for req in reqs:
		tab_content.add_child(_build_request_card(req))

	var obs: Array = ModerationManager.observer_members
	if not obs.is_empty():
		tab_content.add_child(_section_title("观察期成员（" + str(obs.size()) + "）"))
		for o in obs:
			var remaining: int = int(o.get("promote_day", 0)) - GameState.current_day
			tab_content.add_child(_label("· " + str(o.get("username", "新人")) + "    还有 " + str(max(0, remaining)) + " 天转为正式成员", 12, C_MUTED))

func _on_open_registration_pressed() -> void:
	AudioManager.play_sfx("click")
	if not ModerationManager.registration_open:
		ModerationManager.open_registration()
	_refresh_tabs()

func _build_request_card(req: Dictionary) -> PanelContainer:
	var req_id: String = str(req.get("request_id", ""))
	var applicant: Dictionary = req.get("applicant", {})
	var uname: String = str(applicant.get("username", "申请人"))
	var card := _panel(C_PANEL_ALT, 10, C_BORDER, 1, 0)
	var csb: StyleBoxFlat = card.get_theme_stylebox("panel")
	csb.content_margin_left = 10
	csb.content_margin_right = 10
	csb.content_margin_top = 9
	csb.content_margin_bottom = 9
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	card.add_child(row)
	row.add_child(_make_avatar(uname, int(applicant.get("avatar_seed", 0)), 32))
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 1)
	row.add_child(v)
	v.add_child(_label(uname, 14, C_TEXT))
	v.add_child(_label(str(PERSONALITY_LABEL.get(str(applicant.get("personality", "")), "群员")) + " · 第 " + str(int(req.get("request_day", GameState.current_day))) + " 天申请", 11, C_MUTED))
	var ok_btn := _styled_button("同意", "primary", 12)
	ok_btn.pressed.connect(func(): _on_request_approve_pressed(req_id))
	row.add_child(ok_btn)
	var no_btn := _styled_button("拒绝", "ghost", 12)
	no_btn.pressed.connect(func(): _on_request_reject_pressed(req_id))
	row.add_child(no_btn)
	return card

func _on_request_approve_pressed(req_id: String) -> void:
	AudioManager.play_sfx("positive", -4.0)
	ModerationManager.approve_join_request(req_id)
	_refresh_tabs()

func _on_request_reject_pressed(req_id: String) -> void:
	AudioManager.play_sfx("click")
	ModerationManager.reject_join_request(req_id)
	_refresh_tabs()


# ── Rules tab ─────────────────────────────────────────────────────────────────

func _build_rules_tab() -> void:
	var rules: Array = ModerationManager.get_rules()
	tab_content.add_child(_section_title("群规（" + str(rules.size()) + "）"))
	tab_content.add_child(_label("群规会展示在这里并记入群档案；部分事件选项会直接新增或修改群规。", 11, C_MUTED, true))
	for i in range(rules.size()):
		var rule: Dictionary = rules[i]
		var rid: String = str(rule.get("rule_id", ""))
		var rtext: String = str(rule.get("text", ""))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		tab_content.add_child(row)
		var lbl := _label(str(i + 1) + ". " + rtext, 13, C_TEXT, true)
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(lbl)
		var editing: bool = _editing_rule_id == rid
		var edit_btn := _styled_button("取消" if editing else "修改", "ghost", 11)
		edit_btn.pressed.connect(func(): _on_rule_edit_toggled(rid))
		row.add_child(edit_btn)
		var del_btn := _styled_button("删除", "ghost", 11)
		del_btn.pressed.connect(func(): _on_rule_delete_pressed(rid))
		row.add_child(del_btn)
		if editing:
			var erow := HBoxContainer.new()
			erow.add_theme_constant_override("separation", 6)
			tab_content.add_child(erow)
			var einput := LineEdit.new()
			einput.text = rtext
			einput.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			_style_line_edit(einput, 13)
			erow.add_child(einput)
			var save_btn := _styled_button("保存", "primary", 12)
			save_btn.pressed.connect(func(): _on_rule_save_pressed(rid, einput))
			erow.add_child(save_btn)
			_focus_line_edit.call_deferred(einput)
	var add_row := HBoxContainer.new()
	add_row.add_theme_constant_override("separation", 6)
	tab_content.add_child(add_row)
	var input := LineEdit.new()
	input.placeholder_text = "输入新群规…"
	input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_line_edit(input, 13)
	add_row.add_child(input)
	var add_btn := _styled_button("添加", "primary", 12)
	add_btn.pressed.connect(func(): _on_rule_add_pressed(input))
	input.text_submitted.connect(func(_t): _on_rule_add_pressed(input))
	add_row.add_child(add_btn)

	tab_content.add_child(_hsep())
	var pins: Array = ModerationManager.get_pinned_messages()
	tab_content.add_child(_section_title("群置顶（" + str(pins.size()) + "）"))
	if pins.is_empty():
		tab_content.add_child(_label("还没有置顶消息。", 12, C_MUTED))
	for p in pins:
		var prow := HBoxContainer.new()
		prow.add_theme_constant_override("separation", 6)
		tab_content.add_child(prow)
		var plbl := _label(str(p.get("text", "（空）")) + "  —— " + str(p.get("pinned_by", "群主")), 12, C_TEXT, true)
		plbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		prow.add_child(plbl)
		var pid: String = str(p.get("pin_id", ""))
		var unpin_btn := _styled_button("取消置顶", "ghost", 11)
		unpin_btn.pressed.connect(func(): _on_pin_remove_pressed(pid))
		prow.add_child(unpin_btn)
	var pin_row := HBoxContainer.new()
	pin_row.add_theme_constant_override("separation", 6)
	tab_content.add_child(pin_row)
	var pin_input := LineEdit.new()
	pin_input.placeholder_text = "输入要置顶的群公告…"
	pin_input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_line_edit(pin_input, 13)
	pin_row.add_child(pin_input)
	var pin_btn := _styled_button("置顶", "secondary", 12)
	pin_btn.pressed.connect(func(): _on_pin_add_pressed(pin_input))
	pin_input.text_submitted.connect(func(_t): _on_pin_add_pressed(pin_input))
	pin_row.add_child(pin_btn)

func _on_rule_edit_toggled(rid: String) -> void:
	_editing_rule_id = "" if _editing_rule_id == rid else rid
	_rebuild_tab_content(false)

func _on_rule_save_pressed(rid: String, input: LineEdit) -> void:
	var t: String = input.text.strip_edges()
	_editing_rule_id = ""
	AudioManager.play_sfx("positive" if t != "" else "error", -4.0)
	if t != "":
		ModerationManager.edit_rule(rid, t)
	_refresh_tabs()

func _on_rule_delete_pressed(rid: String) -> void:
	AudioManager.play_sfx("click")
	ModerationManager.remove_rule(rid)
	_editing_rule_id = ""
	_refresh_tabs()

func _on_rule_add_pressed(input: LineEdit) -> void:
	var t: String = input.text.strip_edges()
	if t == "":
		AudioManager.play_sfx("error", -6.0)
		return
	AudioManager.play_sfx("positive", -4.0)
	ModerationManager.add_rule(t)
	input.text = ""
	_refresh_tabs()

func _on_pin_add_pressed(input: LineEdit) -> void:
	var t: String = input.text.strip_edges()
	if t == "":
		AudioManager.play_sfx("error", -6.0)
		return
	AudioManager.play_sfx("positive", -4.0)
	ModerationManager.pin_message("custom_pin_" + str(Time.get_ticks_usec()), "群主", t)
	input.text = ""
	_push_feed({"kind": "system", "text": "群主置顶了公告：" + t})
	_render_feed()
	_refresh_tabs()

func _on_pin_remove_pressed(pid: String) -> void:
	AudioManager.play_sfx("click")
	ModerationManager.unpin_message(pid)
	_refresh_tabs()


# ── Log tab ───────────────────────────────────────────────────────────────────

func _build_log_tab() -> void:
	tab_content.add_child(_section_title("管理记录（" + str(_admin_log_entries.size()) + "）"))
	if _admin_log_entries.is_empty():
		tab_content.add_child(_label("还没有管理记录。你处理的事件、成员操作和管理员的自动操作都会记在这里。", 12, C_MUTED, true))
	for i in range(_admin_log_entries.size() - 1, -1, -1):
		var entry: Dictionary = _admin_log_entries[i]
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		tab_content.add_child(row)
		var is_admin_origin: bool = bool(entry.get("admin_origin", false))
		var col: Color = Color("#bcd4ff") if is_admin_origin else C_SUBTEXT
		var lbl := _label("第" + str(int(entry.get("day", 0))) + "天  " + _strip_emoji(str(entry.get("text", ""))), 12, col, true)
		lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(lbl)
		if is_admin_origin and not bool(entry.get("overridden", false)):
			var undo_btn := _styled_button("撤销", "ghost", 11)
			undo_btn.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
			var captured: Dictionary = entry.duplicate()
			undo_btn.pressed.connect(func(): _on_override_pressed(captured))
			row.add_child(undo_btn)

func _on_override_pressed(entry: Dictionary) -> void:
	var action_type: String = str(entry.get("ovr_action_type", ""))
	var target_id: int = int(entry.get("ovr_target_member_id", -1))
	var admin_name: String = str(entry.get("ovr_admin_name", ""))
	var entry_id: String = str(entry.get("ovr_entry_id", ""))
	if action_type == "":
		return
	var ok: bool = ModerationManager.override_admin_action(action_type, target_id, admin_name, entry_id)
	AudioManager.play_sfx("positive" if ok else "error", -4.0)
	if ok:
		for e in _admin_log_entries:
			if str(e.get("ovr_entry_id", "")) == entry_id and bool(e.get("admin_origin", false)):
				e["overridden"] = true
		_show_toast("已撤销管理员的操作", C_GREEN)
		_refresh_tabs()
		_render_feed()
	else:
		_show_toast("无法撤销：该操作已不适用", C_AMBER)


# ── DM tab ────────────────────────────────────────────────────────────────────

func _open_dm(member_id: int) -> void:
	var m: Dictionary = MemberGenerator.get_member(member_id)
	if m.is_empty():
		return
	AudioManager.play_sfx("click")
	dm_active_member_id = member_id
	if not dm_threads.has(str(member_id)):
		dm_threads[str(member_id)] = []
	_active_tab = "dm"
	_sync_tab_buttons()
	_rebuild_tab_content(true)

func _close_dm() -> void:
	AudioManager.play_sfx("click")
	dm_active_member_id = -1
	_active_tab = "members"
	_sync_tab_buttons()
	_rebuild_tab_content(true)

func _append_dm_message(member_id: int, sender: String, text: String) -> void:
	var key: String = str(member_id)
	if not dm_threads.has(key):
		dm_threads[key] = []
	dm_threads[key].append({"sender": sender, "text": text, "day": GameState.current_day})

func _build_dm_tab() -> void:
	var member: Dictionary = MemberGenerator.get_member(dm_active_member_id)
	if member.is_empty():
		dm_active_member_id = -1
		_active_tab = "members"
		_sync_tab_buttons()
		_build_members_tab()
		return
	var mid: int = dm_active_member_id
	var uname: String = str(member.get("username", "成员"))
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	tab_content.add_child(head)
	var back_btn := _styled_button("‹ 返回", "ghost", 12)
	back_btn.pressed.connect(_close_dm)
	head.add_child(back_btn)
	var t := _label("与 " + uname + " 的私聊", 15, C_TEXT)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	t.clip_text = true
	head.add_child(t)
	var enc_btn := _styled_button("鼓励一下", "secondary", 12)
	enc_btn.disabled = _encouraged_today.has(str(mid))
	enc_btn.tooltip_text = "士气 +1，活跃 +1（每位成员每天一次）"
	enc_btn.pressed.connect(func(): _encourage_member(mid))
	head.add_child(enc_btn)
	var msgs: Array = dm_threads.get(str(mid), [])
	if msgs.is_empty():
		tab_content.add_child(_label("还没有聊天记录。发条消息打个招呼，或者点右上角「鼓励一下」。", 12, C_MUTED, true))
	for msg in msgs:
		var mine: bool = str(msg.get("sender", "")) == "群主"
		var row := HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		if mine:
			var lsp := Control.new()
			lsp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			lsp.size_flags_stretch_ratio = 0.22
			row.add_child(lsp)
		var bubble := _panel(Color("#2f4f8f") if mine else C_PANEL_ALT, 10, Color.TRANSPARENT, 0, 0)
		var bsb: StyleBoxFlat = bubble.get_theme_stylebox("panel")
		bsb.content_margin_left = 10
		bsb.content_margin_right = 10
		bsb.content_margin_top = 7
		bsb.content_margin_bottom = 7
		bubble.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bubble.size_flags_stretch_ratio = 0.78
		bubble.add_child(_label(str(msg.get("text", "")), 13, C_TEXT, true))
		row.add_child(bubble)
		if not mine:
			var rsp := Control.new()
			rsp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			rsp.size_flags_stretch_ratio = 0.22
			row.add_child(rsp)
		tab_content.add_child(row)
	tab_content.add_child(_vspacer(4))
	var input_row := HBoxContainer.new()
	input_row.add_theme_constant_override("separation", 6)
	tab_content.add_child(input_row)
	var input := LineEdit.new()
	input.placeholder_text = "输入私信内容，回车发送…"
	input.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_line_edit(input, 13)
	_dm_input = input
	input.text_submitted.connect(func(_t): _on_dm_send())
	input_row.add_child(input)
	var send_btn := _styled_button("发送", "primary", 13)
	send_btn.pressed.connect(_on_dm_send)
	input_row.add_child(send_btn)

func _on_dm_send() -> void:
	if dm_active_member_id == -1:
		return
	if _dm_input == null or not is_instance_valid(_dm_input):
		return
	var msg: String = _dm_input.text.strip_edges()
	if msg == "":
		return
	var member: Dictionary = MemberGenerator.get_member(dm_active_member_id)
	if member.is_empty():
		return
	var uname: String = str(member.get("username", "群友"))
	AudioManager.play_sfx("click", -6.0)
	_append_dm_message(dm_active_member_id, "群主", msg)
	_append_dm_message(dm_active_member_id, uname, _pick_dm_reply(str(member.get("personality", "helpful"))))
	_push_admin_log("私聊 " + uname + "：" + msg)
	_rebuild_tab_content(false)
	if _dm_input != null and is_instance_valid(_dm_input):
		_focus_line_edit.call_deferred(_dm_input)


# ═════════════════════════════════════════════════════════════════════════════
# Moderation / world signal handlers
# ═════════════════════════════════════════════════════════════════════════════

func _on_moderation_logged(text: String) -> void:
	_push_admin_log(text)

func _push_admin_log(text: String, admin_meta: Dictionary = {}) -> void:
	var entry: Dictionary = {"text": text, "day": GameState.current_day}
	var meta: Dictionary = admin_meta
	if meta.is_empty() and not _pending_admin_log_meta.is_empty():
		if str(_pending_admin_log_meta.get("action_text", "")) == text:
			meta = _pending_admin_log_meta.duplicate()
			_pending_admin_log_meta.clear()
	if not meta.is_empty():
		entry["admin_origin"] = true
		entry["ovr_action_type"] = str(meta.get("action_type", ""))
		entry["ovr_target_member_id"] = int(meta.get("target_member_id", -1))
		entry["ovr_admin_name"] = str(meta.get("admin_name", ""))
		entry["ovr_entry_id"] = str(meta.get("entry_id", ""))
	_admin_log_entries.append(entry)
	while _admin_log_entries.size() > ADMIN_LOG_MAX_ENTRIES:
		_admin_log_entries.pop_front()
	if _active_tab == "log":
		_refresh_tabs()

func _on_admin_action_taken_with_meta(admin_member: Dictionary, action_text: String, action_type: String, target_member_id: int, entry_id: String) -> void:
	_pending_admin_log_meta = {
		"action_type": action_type,
		"target_member_id": target_member_id,
		"admin_name": str(admin_member.get("username", "管理员")),
		"entry_id": entry_id,
		"action_text": action_text
	}

func _sync_member_count() -> void:
	var n: int = MemberGenerator.get_member_count()
	if GameState.member_count != n:
		GameState.member_count = n

func _on_member_joined(member: Dictionary) -> void:
	_sync_member_count()
	GameState.stats_changed.emit()
	var uname: String = str(member.get("username", "新成员"))
	_push_system(uname + " 加入了群组")
	_update_top_bar()
	_render_feed()
	if _active_tab == "members":
		_refresh_member_sections()
	elif _active_tab == "requests":
		_refresh_tabs()
	_sync_tab_buttons()

func _on_member_left(member: Dictionary) -> void:
	var leaving_id: int = int(member.get("id", -1))
	if leaving_id != -1 and leaving_id == selected_roster_member_id:
		selected_roster_member_id = -1
	if leaving_id != -1 and leaving_id == dm_active_member_id:
		dm_active_member_id = -1
		if _active_tab == "dm":
			_active_tab = "members"
	if leaving_id != -1 and ModerationManager.is_observer(leaving_id):
		ModerationManager._remove_observer_record(leaving_id)
	_sync_member_count()
	GameState._check_game_conditions()
	GameState.stats_changed.emit()
	_update_top_bar()
	_render_feed()
	if _active_tab == "members":
		_refresh_member_sections()
	elif _active_tab == "requests" or _active_tab == "dm":
		_refresh_tabs()
	_sync_tab_buttons()

func _on_member_banned(member: Dictionary, duration_days: int) -> void:
	AudioManager.play_sfx("negative", -4.0)
	var mid: int = int(member.get("id", -1))
	if mid == selected_roster_member_id:
		selected_roster_member_id = -1
	if mid == dm_active_member_id:
		dm_active_member_id = -1
		if _active_tab == "dm":
			_active_tab = "members"
	_push_system(str(member.get("username", "成员")) + " 被禁言 " + str(duration_days) + " 天")
	_show_toast(str(member.get("username", "成员")) + " 被禁言 " + str(duration_days) + " 天", C_AMBER)
	_refresh_after_moderation()

func _on_member_permanently_banned(member: Dictionary) -> void:
	AudioManager.play_sfx("negative", -4.0)
	var mid: int = int(member.get("id", -1))
	if mid == selected_roster_member_id:
		selected_roster_member_id = -1
	if mid == dm_active_member_id:
		dm_active_member_id = -1
		if _active_tab == "dm":
			_active_tab = "members"
	_push_system(str(member.get("username", "成员")) + " 被永久封禁")
	_show_toast(str(member.get("username", "成员")) + " 被永久封禁", C_RED)
	_refresh_after_moderation()

func _on_member_ban_expired(member: Dictionary) -> void:
	_push_system(str(member.get("username", "成员")) + " 的禁言已解除，回到了群里")
	_refresh_after_moderation()

func _on_member_kicked(member: Dictionary) -> void:
	var mid: int = int(member.get("id", -1))
	if mid == selected_roster_member_id:
		selected_roster_member_id = -1
	if mid == dm_active_member_id:
		dm_active_member_id = -1
		if _active_tab == "dm":
			_active_tab = "members"
	_push_system(str(member.get("username", "成员")) + " 被移出了群组")
	AudioManager.play_sfx("negative", -4.0)
	_show_toast(str(member.get("username", "成员")) + " 被移出了群组", C_AMBER)
	_refresh_after_moderation()

func _refresh_after_moderation() -> void:
	_update_top_bar()
	_render_feed()
	_refresh_tabs()

func _on_registration_opened(duration_days: int) -> void:
	AudioManager.play_sfx("positive", -4.0)
	_push_system("开放注册开启，将持续 " + str(duration_days) + " 天")
	_show_toast("开放注册已开启（" + str(duration_days) + " 天）", C_GREEN)
	_refresh_after_moderation()

func _on_registration_closed() -> void:
	AudioManager.play_sfx("click")
	_push_system("开放注册已结束")
	_show_toast("开放注册已结束", C_MUTED)
	_refresh_after_moderation()

func _on_join_request_received(applicant: Dictionary) -> void:
	AudioManager.play_sfx("notification", -3.0)
	_show_toast("新的入群申请：" + str(applicant.get("username", "申请人")), C_ACCENT_HI)
	_sync_tab_buttons()
	if _active_tab == "requests":
		_refresh_tabs()

func _on_join_request_approved(applicant: Dictionary) -> void:
	AudioManager.play_sfx("positive", -4.0)
	_show_toast("已同意 " + str(applicant.get("username", "申请人")) + " 加入", C_GREEN)
	_sync_tab_buttons()

func _on_applicant_auto_admitted(applicant: Dictionary) -> void:
	AudioManager.play_sfx("notification", -8.0)
	_show_toast("开放注册：" + str(applicant.get("username", "申请人")) + " 自动加入（观察期 2 天）", C_ACCENT_HI)

func _on_observer_admitted(member: Dictionary) -> void:
	_push_system(str(member.get("username", "新人")) + " 以观察期成员身份加入，2 天后转为正式成员")
	_render_feed()

func _on_observer_promoted(member: Dictionary) -> void:
	AudioManager.play_sfx("positive", -4.0)
	_push_system(str(member.get("username", "成员")) + " 观察期结束，成为了正式成员")
	_show_toast(str(member.get("username", "成员")) + " 观察期结束，转为正式成员", C_GREEN)
	_render_feed()

func _on_publicity_surge(new_request_count: int) -> void:
	AudioManager.play_sfx("notification", -3.0)
	_push_system("宣传见效！新增 " + str(new_request_count) + " 条入群申请")
	_show_toast("宣传见效：新增 " + str(new_request_count) + " 条入群申请", C_AMBER)
	_render_feed()
	_sync_tab_buttons()
	if _active_tab == "requests":
		_refresh_tabs()

func _on_global_mute_started(duration_days: int) -> void:
	AudioManager.play_sfx("negative", -4.0)
	_push_system("全员禁言开始，持续 " + str(duration_days) + " 天")
	_show_toast("全员禁言中：群聊暂时安静下来", C_AMBER)
	_render_feed()

func _on_global_mute_ended() -> void:
	AudioManager.play_sfx("positive", -4.0)
	_push_system("全员禁言已解除，群聊恢复了热闹")
	_show_toast("全员禁言已解除", C_GREEN)
	_render_feed()

func _on_rules_changed() -> void:
	if _active_tab == "rules":
		_refresh_tabs()

func _on_vote_created(vote: Dictionary) -> void:
	AudioManager.play_sfx("notification", -4.0)
	_push_system("发起群投票：" + str(vote.get("topic", "群内投票")))
	_render_feed()

func _on_vote_closed(vote: Dictionary) -> void:
	var passed: bool = str(vote.get("status", "")) == "passed"
	_push_system("群投票结束：" + str(vote.get("topic", "")) + " → " + ("通过" if passed else "未通过"))
	_show_toast("投票「" + str(vote.get("topic", "")) + "」" + ("通过" if passed else "未通过"), C_GREEN if passed else C_AMBER)
	_render_feed()


# ═════════════════════════════════════════════════════════════════════════════
# Persistence
# ═════════════════════════════════════════════════════════════════════════════

func _save_game() -> void:
	# Never overwrite the last in-game save once the run has ended or the final
	# day is being settled, so the player can retry the last day after the ending.
	if _ending_triggered or GameState.current_day > GameState.DAYS_TO_WIN:
		return
	if SaveManager.current_slot > 0:
		SaveManager.auto_save(self)

func get_shell_save_data() -> Dictionary:
	var start_idx: int = max(0, feed_items.size() - 120)
	return {
		"format": 2,
		"feed_items": feed_items.slice(start_idx).duplicate(true),
		"selected_event_id": selected_event_id,
		"resolved_ids": resolved_ids.keys(),
		"dm_active_member_id": dm_active_member_id,
		"dm_threads": dm_threads.duplicate(true),
		"selected_roster_member_id": selected_roster_member_id,
		"day_resolved": _day_resolved.duplicate(true),
		"day_ignored": _day_ignored.duplicate(true),
		"day_start_stats": _day_start_stats.duplicate(true),
		"encouraged_today": _encouraged_today.keys(),
		"admin_log": _admin_log_entries.duplicate(true),
		"feed_id_counter": _feed_id_counter,
		"active_tab": _active_tab
	}

func _load_shell_state(data: Dictionary) -> bool:
	feed_items.clear()
	for raw in data.get("feed_items", []):
		if raw is Dictionary:
			feed_items.append(raw)
	if feed_items.is_empty():
		return false
	_feed_id_counter = int(data.get("feed_id_counter", 0))
	if _feed_id_counter <= 0:
		for e in feed_items:
			var fid: String = str(e.get("id", ""))
			var num: int = fid.replace("f_", "").to_int()
			_feed_id_counter = max(_feed_id_counter, num)
	resolved_ids.clear()
	for rid in data.get("resolved_ids", []):
		resolved_ids[str(rid)] = true
	selected_event_id = str(data.get("selected_event_id", ""))
	dm_active_member_id = int(data.get("dm_active_member_id", -1))
	if dm_active_member_id != -1 and MemberGenerator.get_member(dm_active_member_id).is_empty():
		dm_active_member_id = -1
	dm_threads.clear()
	var raw_threads: Dictionary = data.get("dm_threads", {})
	for key in raw_threads:
		dm_threads[str(key)] = raw_threads[key]
	selected_roster_member_id = int(data.get("selected_roster_member_id", -1))
	if selected_roster_member_id != -1 and MemberGenerator.get_member(selected_roster_member_id).is_empty():
		selected_roster_member_id = -1
	_day_resolved.clear()
	for r in data.get("day_resolved", []):
		if r is Dictionary:
			_day_resolved.append(r)
	_day_ignored.clear()
	for ig in data.get("day_ignored", []):
		if ig is Dictionary:
			_day_ignored.append(ig)
	var raw_start = data.get("day_start_stats", {})
	if raw_start is Dictionary and not raw_start.is_empty():
		_day_start_stats = raw_start
	_encouraged_today.clear()
	for mid in data.get("encouraged_today", []):
		_encouraged_today[str(mid)] = true
	_admin_log_entries.clear()
	for e in data.get("admin_log", []):
		if e is Dictionary:
			_admin_log_entries.append(e)
	_active_tab = str(data.get("active_tab", "events"))
	if _active_tab not in ["events", "members", "requests", "rules", "log"]:
		_active_tab = "events"
	# Re-sync feed entries with still-pending events (safety for older saves).
	_sync_pending_to_feed()
	return true
