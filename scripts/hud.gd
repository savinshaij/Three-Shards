class_name Hud
extends CanvasLayer
## In-game HUD: health, room name, room hint, controls, and short toast messages.

@onready var _health_hud: HealthHud = $Health
@onready var _room_label: Label = $RoomLabel
@onready var _hint_label: Label = $HintLabel
@onready var _toast_label: Label = $ToastLabel

var _toast_tween: Tween


func _ready() -> void:
	# The HUD keeps working while the scene tree is paused.
	process_mode = Node.PROCESS_MODE_ALWAYS
	_toast_label.modulate.a = 0.0


func bind_player(player: Player) -> void:
	_health_hud.bind_health(player.health)


func set_room_info(room_title: String, hint: String) -> void:
	_room_label.text = room_title
	_hint_label.text = hint


func show_toast(message: String) -> void:
	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
	_toast_label.text = message
	_toast_label.modulate.a = 1.0
	_toast_tween = create_tween()
	_toast_tween.tween_interval(1.4)
	_toast_tween.tween_property(_toast_label, "modulate:a", 0.0, 0.6)
