class_name CompleteScreen
extends CanvasLayer
## End screen using the monochrome Three Shreds temple archway backdrop.

signal play_again_requested
signal title_requested

@onready var _play_again_button: Button = $Root/SafeArea/Menu/PlayAgainButton
@onready var _title_button: Button = $Root/SafeArea/Menu/TitleButton


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_play_again_button.pressed.connect(func() -> void: play_again_requested.emit())
	_title_button.pressed.connect(func() -> void: title_requested.emit())
	_play_again_button.mouse_entered.connect(func() -> void: _play_again_button.grab_focus())
	_play_again_button.focus_entered.connect(func() -> void: _highlight(0))
	_title_button.mouse_entered.connect(func() -> void: _title_button.grab_focus())
	_title_button.focus_entered.connect(func() -> void: _highlight(1))
	_highlight(0)
	visible = false


func open() -> void:
	visible = true
	_highlight(0)
	_play_again_button.grab_focus.call_deferred()


func close() -> void:
	visible = false
	get_viewport().gui_release_focus()


func _highlight(idx: int) -> void:
	_play_again_button.text = ("> " if idx == 0 else "  ") + "PLAY AGAIN"
	_title_button.text = ("> " if idx == 1 else "  ") + "QUIT TO TITLE"
