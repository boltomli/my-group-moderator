extends Control

@onready var day_label: Label = $SummaryPanel/DayLabel
@onready var member_value: Label = $SummaryPanel/StatsGrid/MemberValue
@onready var morale_value: Label = $SummaryPanel/StatsGrid/MoraleValue
@onready var reputation_value: Label = $SummaryPanel/StatsGrid/ReputationValue
@onready var activity_value: Label = $SummaryPanel/StatsGrid/ActivityValue
@onready var verdict: Label = $SummaryPanel/Verdict

signal continued
signal dismissed

func _ready() -> void:
	AudioManager.play_sfx("notification")
	_populate_summary()

func _populate_summary() -> void:
	var week: int = int(max(1, GameState.current_day) / 7)
	day_label.text = "第 " + str(GameState.current_day) + " 天 · 第 " + str(week) + " 周小结（目标 " + str(GameState.DAYS_TO_WIN) + " 天）"
	member_value.text = str(GameState.member_count)
	morale_value.text = str(GameState.morale)
	reputation_value.text = str(GameState.reputation)
	activity_value.text = str(GameState.activity)
	verdict.text = "本周评语：" + _get_verdict()

func _get_verdict() -> String:
	var score: int = GameState.morale + GameState.reputation + GameState.activity
	if score >= 240:
		return "卓越！群组欣欣向荣"
	elif score >= 180:
		return "优秀，继续保持"
	elif score >= 120:
		return "表现稳健"
	elif score >= 60:
		return "需要改善，注意士气"
	else:
		return "危机！群组处于崩溃边缘"

func _on_continue_pressed() -> void:
	AudioManager.play_sfx("click")
	continued.emit()
	dismissed.emit()
	queue_free()
