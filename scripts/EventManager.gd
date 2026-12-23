extends Node

signal event_triggered(event_data: Dictionary)
signal event_resolved
signal inbox_updated
signal delayed_consequence_fired(outcome: Dictionary)

var events_pool: Array[Dictionary] = []
var recent_events: Array[String] = []
var pending_events: Array[Dictionary] = []
var delayed_consequences: Array[Dictionary] = []
var cooldown_days: int = 30

# ── Cadence configuration ─────────────────────────────────────────────────────
# Target 1-2 new actionable items surfaced per logical day at baseline.
const MIN_ITEMS_PER_DAY: int = 2
const MAX_ITEMS_PER_DAY: int = 3

# Neglect penalty: an event left unhandled at day's end costs this many points
# of the category's key stat.
const IGNORE_PENALTY_AMOUNT: int = 4
const IGNORE_PENALTY_BY_CATEGORY: Dictionary = {
	"moderation": "reputation",
	"drama": "morale",
	"growth": "activity"
}

# How many items we have already surfaced in the current logical day.
# Owned by GameState._items_surfaced_today; accessed via GameState.

var _event_file_loaded: bool = false

func _ready() -> void:
	_load_events()

func _load_events() -> void:
	var file_path: String = "res://data/events/events.json"
	if FileAccess.file_exists(file_path):
		var file: FileAccess = FileAccess.open(file_path, FileAccess.READ)
		if file:
			var json_string: String = file.get_as_text()
			file.close()
			var json: JSON = JSON.new()
			if json.parse(json_string) == OK:
				events_pool.clear()
				for entry in json.data.get("events", []):
					events_pool.append(entry)
				_event_file_loaded = true
			else:
				_create_default_events()
	else:
		_create_default_events()

func _create_default_events() -> void:
	events_pool = [
		{
			"id": "troll_post",
			"title": "可疑发言",
			"text": "用户 {member1} 发布了一条疑似钓鱼的链接。",
			"category": "moderation",
			"choices": [
				{"text": "立即删除并警告", "outcomes": [{"stat": "morale", "amount": 5}, {"stat": "reputation", "amount": 10}]},
				{"text": "标记并观察", "outcomes": [{"stat": "activity", "amount": -5}, {"stat": "reputation", "amount": -5}]},
				{"text": "忽略", "outcomes": [{"stat": "reputation", "amount": -10}]}
			]
		},
		{
			"id": "drama_fight",
			"title": "群员争吵",
			"text": "{member1} 和 {member2} 在群里激烈争吵，互不相让。",
			"category": "drama",
			"choices": [
				{"text": "私聊调解", "outcomes": [{"stat": "morale", "amount": 10}, {"stat": "activity", "amount": 5}]},
				{"text": "全员禁言冷静", "outcomes": [{"stat": "activity", "amount": -10}, {"stat": "morale", "amount": -5}]},
				{"text": "让他们吵完", "outcomes": [{"stat": "activity", "amount": 10}, {"stat": "morale", "amount": -10}]}
			]
		},
		{
			"id": "promotion_request",
			"title": "晋升申请",
			"text": "资深成员 {member1} 申请成为管理员。",
			"category": "growth",
			"choices": [
				{"text": "批准", "outcomes": [{"stat": "morale", "amount": 15}, {"stat": "reputation", "amount": 5}]},
				{"text": "拒绝", "outcomes": [{"stat": "morale", "amount": -10}]},
				{"text": "试用期一周", "outcomes": [{"stat": "morale", "amount": 5}, {"stat": "reputation", "amount": 5}]}
			]
		}
	]
	_event_file_loaded = true

func trigger_random_event(members: Array) -> Dictionary:
	var available_events: Array = events_pool.filter(
		func(e): return e["id"] not in recent_events
	)
	if available_events.is_empty():
		recent_events.clear()
		available_events = events_pool
	if available_events.is_empty():
		return {}
	var event: Dictionary = available_events[randi() % available_events.size()]
	return _emit_event_instance(event, members)

func _emit_event_instance(event: Dictionary, members: Array) -> Dictionary:
	var event_data: Dictionary = _prepare_event(event, members)
	recent_events.append(event["id"])
	if recent_events.size() > 12:
		recent_events.pop_front()
	pending_events.append(event_data)
	inbox_updated.emit()
	event_triggered.emit(event_data)
	GameState.on_item_surfaced()
	return event_data

# Surface 2-3 actionable items at the start of a new logical day, preferring
# category variety (秩序 / 纠纷 / 发展) so each day feels different.
func surface_day_events(members: Array) -> int:
	var target_count: int = randi_range(MIN_ITEMS_PER_DAY, MAX_ITEMS_PER_DAY)
	var used_categories: Array[String] = []
	var surfaced: int = 0
	for _i in range(target_count):
		var available: Array = events_pool.filter(func(e): return e["id"] not in recent_events and str(e.get("category", "")) not in used_categories)
		if available.is_empty():
			available = events_pool.filter(func(e): return e["id"] not in recent_events)
		if available.is_empty():
			recent_events.clear()
			available = events_pool.filter(func(e): return str(e.get("category", "")) not in used_categories)
		if available.is_empty():
			available = events_pool
		if available.is_empty():
			break
		var ev: Dictionary = available[randi() % available.size()]
		var emitted: Dictionary = _emit_event_instance(ev, members)
		if not emitted.is_empty():
			used_categories.append(str(ev.get("category", "")))
			surfaced += 1
	return surfaced

# Mark a pending event as left unhandled ("放任"). Removes it from the pending
# queue and returns { event, outcomes, penalty_stat }. Returns {} when not found.
func ignore_event(event_id: String) -> Dictionary:
	var event: Dictionary = {}
	var event_idx: int = -1
	for i in range(pending_events.size()):
		if pending_events[i].get("instance_id", "") == event_id:
			event = pending_events[i]
			event_idx = i
			break
	if event.is_empty():
		for i in range(pending_events.size()):
			if pending_events[i].get("id") == event_id:
				event = pending_events[i]
				event_idx = i
				break
	if event.is_empty():
		return {}
	if event_idx >= 0:
		pending_events.remove_at(event_idx)
	var category: String = str(event.get("category", "drama"))
	var penalty_stat: String = str(IGNORE_PENALTY_BY_CATEGORY.get(category, "morale"))
	var outcomes: Array[Dictionary] = [{"stat": penalty_stat, "amount": -IGNORE_PENALTY_AMOUNT}]
	inbox_updated.emit()
	return {"event": event, "outcomes": outcomes, "penalty_stat": penalty_stat}

# Clear per-run runtime state (used when starting a brand-new game).
func reset() -> void:
	pending_events.clear()
	delayed_consequences.clear()
	recent_events.clear()

func _prepare_event(event: Dictionary, members: Array) -> Dictionary:
	var prepared: Dictionary = event.duplicate(true)
	var m1: Dictionary = {}
	var m2: Dictionary = {}
	if members.size() >= 1:
		m1 = members[randi() % members.size()]
	if members.size() >= 2:
		m2 = members[randi() % members.size()]
		while m2.get("id") == m1.get("id") and members.size() > 1:
			m2 = members[randi() % members.size()]
	if not m1.is_empty():
		prepared["member1_id"] = m1.get("id", -1)
		prepared["member1_name"] = m1.get("username", "群友")
		prepared["text"] = str(prepared.get("text", "")).replace("{member1}", m1.get("username", "群友"))
	if not m2.is_empty():
		prepared["member2_id"] = m2.get("id", -1)
		prepared["member2_name"] = m2.get("username", "群友")
		prepared["text"] = str(prepared.get("text", "")).replace("{member2}", m2.get("username", "群友"))
	# Stable per-instance identity so repeated occurrences of the same template
	# remain separately addressable.
	if not prepared.has("instance_id") or str(prepared["instance_id"]) == "":
		prepared["instance_id"] = str(prepared.get("id", "evt")) + "_d" + str(GameState.current_day) + "_" + str(Time.get_ticks_usec()) + "_" + str(randi() % 100000)
	# Attach dialogue data from ContentProvider so consumers can render chat
	# sequences without reading JSON directly.
	var dialogue: Dictionary = ContentProvider.get_dialogue(str(prepared.get("id", "")))
	prepared["dialogue"] = dialogue
	return prepared

## Returns dialogue data for an event via ContentProvider.
## This is the canonical path — callers must NOT read dialogue JSON directly.
func get_event_dialogue(event_id: String) -> Dictionary:
	return ContentProvider.get_dialogue(event_id)

func resolve_event(event_id: String, choice_index: int) -> Dictionary:
	# event_id here may be either an instance_id (new) or a template id (legacy).
	# We first try to match by instance_id, then fall back to template id to
	# avoid breaking saves created before per-instance identities were introduced.
	var event: Dictionary = {}
	var event_idx: int = -1
	
	for i in range(pending_events.size()):
		if pending_events[i].get("instance_id", "") == event_id:
			event = pending_events[i]
			event_idx = i
			break
	
	if event.is_empty():
		# Fallback: match by template id (only used for legacy pending_events that
		# were loaded from saves written before this fix).
		for i in range(pending_events.size()):
			if pending_events[i].get("id") == event_id:
				event = pending_events[i]
				event_idx = i
				break
	
	if event.is_empty():
		return {}
	
	if event_idx >= 0:
		pending_events.remove_at(event_idx)
	
	var choice: Dictionary = event.get("choices", [])[choice_index]
	var outcomes: Array[Dictionary] = []
	for o in choice.get("outcomes", []):
		outcomes.append(o)
	
	for outcome in outcomes:
		if outcome.has("delayed") and outcome["delayed"]:
			var delay: int = randi() % 5 + 3
			delayed_consequences.append({
				"trigger_day": GameState.current_day + delay,
				"outcome": outcome
			})
	
	inbox_updated.emit()
	event_resolved.emit()
	return {"outcomes": outcomes, "choice": choice}

func check_delayed_consequences() -> void:
	var triggered: Array = []
	
	for consequence in delayed_consequences:
		if consequence["trigger_day"] <= GameState.current_day:
			var outcome: Dictionary = consequence["outcome"]
			if outcome.has("stat") and outcome.has("amount"):
				GameState.modify_stat(outcome["stat"], outcome["amount"])
			triggered.append(consequence)
			delayed_consequence_fired.emit(outcome)
	
	for t in triggered:
		delayed_consequences.erase(t)
	
	if triggered.size() > 0:
		inbox_updated.emit()

func get_pending_events() -> Array[Dictionary]:
	return pending_events

func add_custom_event(event_data: Dictionary) -> void:
	events_pool.append(event_data)

func get_save_data() -> Dictionary:
	return {
		"pending_events": pending_events.duplicate(true),
		"delayed_consequences": delayed_consequences.duplicate(true),
		"recent_events": recent_events.duplicate()
	}

func load_save_data(data: Dictionary) -> void:
	pending_events.clear()
	for pe in data.get("pending_events", []):
		pending_events.append(pe)
	delayed_consequences.clear()
	for dc in data.get("delayed_consequences", []):
		delayed_consequences.append(dc)
	recent_events.clear()
	for re in data.get("recent_events", []):
		recent_events.append(re)
