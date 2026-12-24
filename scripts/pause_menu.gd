class_name PauseMenu
extends CanvasLayer
## Monochrome Three Shreds pause overlay. Quit stays static for now.

signal resume_requested
signal restart_requested
signal settings_requested
signal title_requested

@onready var _resume_button: Button = $Root/Modal/SafeArea/Menu/ResumeButton
@onready var _restart_button: Button = $Root/Modal/SafeArea/Menu/RestartButton
@onready var _settings_button: Button = $Root/Modal/SafeArea/Menu/SettingsButton
@onready var _title_button: Button = $Root/Modal/SafeArea/Menu/TitleButton
@onready var _menu_buttons: Array[Button] = [
	$Root/Modal/SafeArea/Menu/ResumeButton,
	$Root/Modal/SafeArea/Menu/RestartButton,
	$Root/Modal/SafeArea/Menu/SettingsButton,
	$Root/Modal/SafeArea/Menu/TitleButton,
	$Root/Modal/SafeArea/Menu/QuitButton,
]

var _labels := ["RESUME", "RESTART", "SETTINGS", "TITLE", "QUIT"]


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_resume_button.pressed.connect(func() -> void: resume_requested.emit())
	_restart_button.pressed.connect(func() -> void: restart_requested.emit())
	_settings_button.pressed.connect(func() -> void: settings_requested.emit())
	_title_button.pressed.connect(func() -> void: title_requested.emit())
	for i in range(_menu_buttons.size()):
		var btn := _menu_buttons[i]
		var idx := i
		btn.mouse_entered.connect(func() -> void: btn.grab_focus())
		btn.focus_entered.connect(func() -> void: _highlight(idx))
	_highlight(0)
	visible = false


func open() -> void:
	visible = true
	_highlight(0)
	_resume_button.grab_focus.call_deferred()


func close() -> void:
	visible = false
	get_viewport().gui_release_focus()


func _highlight(active_idx: int) -> void:
	for i in range(_menu_buttons.size()):
		_menu_buttons[i].text = ("> " if i == active_idx else "  ") + _labels[i]
