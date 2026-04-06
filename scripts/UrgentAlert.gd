extends Control

@onready var alert_title: Label = $AlertPanel/AlertTitle
@onready var alert_message: RichTextLabel = $AlertPanel/AlertMessage

signal dismissed

func setup(title: String, message: String) -> void:
	alert_title.text = title
	alert_message.text = message

func _on_dismiss_pressed() -> void:
	dismissed.emit()
	queue_free()
