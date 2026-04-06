extends Node

signal notification_added(notification: Dictionary)
signal urgent_alert(alert_type: String, message: String)

var notification_queue: Array[Dictionary] = []
var notification_history: Array[Dictionary] = []
var is_displaying_event: bool = false
var max_history: int = 100

const NOTIFICATION_TYPES: Array[String] = ["member_join", "member_leave", "activity_spike", "drama_alert", "achievement", "system"]

func _ready() -> void:
	GameState.stats_changed.connect(_on_stats_changed)

func _on_stats_changed() -> void:
	if GameState.member_count < 10:
		add_notification("urgent", "成员数量过低！", "group_danger")
		urgent_alert.emit("member_count", "成员数量过低！群组濒临解散。")
	
	if GameState.morale < 10:
		add_notification("urgent", "士气过低！", "morale_danger")
		urgent_alert.emit("morale", "士气崩溃！群组即将解散。")

func add_notification(notif_type: String, message: String, icon: String = "") -> void:
	var notification: Dictionary = {
		"type": notif_type if notif_type in NOTIFICATION_TYPES else "system",
		"message": message,
		"icon": icon,
		"day": GameState.current_day,
		"timestamp": Time.get_unix_time_from_system()
	}
	
	if is_displaying_event:
		notification_queue.append(notification)
	else:
		_display_notification(notification)
	
	notification_history.append(notification)
	if notification_history.size() > max_history:
		notification_history.pop_front()
	
	notification_added.emit(notification)

func _display_notification(notification: Dictionary) -> void:
	pass

func flush_queue() -> void:
	is_displaying_event = false
	for notification in notification_queue:
		_display_notification(notification)
	notification_queue.clear()

func get_notification_history() -> Array[Dictionary]:
	return notification_history

func clear_history() -> void:
	notification_history.clear()

func set_event_mode(enabled: bool) -> void:
	is_displaying_event = enabled
	if not enabled:
		flush_queue()

func get_pending_count() -> int:
	return notification_queue.size()

func notify_member_join(username: String) -> void:
	add_notification("member_join", username + " 加入了群组", "user_add")

func notify_member_leave(username: String) -> void:
	add_notification("member_leave", username + " 离开了群组", "user_remove")

func notify_activity_spike(delta: int) -> void:
	var direction: String = "上升" if delta > 0 else "下降"
	add_notification("activity_spike", "活跃度" + direction + str(abs(delta)), "activity")

func notify_drama(member1: String, member2: String) -> void:
	add_notification("drama_alert", member1 + " 和 " + member2 + " 发生冲突", "warning")

func notify_achievement(name: String) -> void:
	add_notification("achievement", "成就解锁: " + name, "trophy")
