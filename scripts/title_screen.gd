class_name TitleScreen
extends CanvasLayer
## Three Shreds title screen. NEW GAME starts play; SETTINGS opens player selection; Continue/Load/Quit stay static for now.

signal start_requested
signal settings_requested

@onready var _new_game_button: Button = $Root/SafeArea/TopBlock/Menu/NewGameButton
@onready var _settings_button: Button = $Root/SafeArea/TopBlock/Menu/SettingsButton
@onready var _menu_buttons: Array[Button] = [
	$Root/SafeArea/TopBlock/Menu/ContinueButton,
	$Root/SafeArea/TopBlock/Menu/NewGameButton,
	$Root/SafeArea/TopBlock/Menu/LoadButton,
	$Root/SafeArea/TopBlock/Menu/SettingsButton,
	$Root/SafeArea/TopBlock/Menu/QuitButton,
]

var _labels := ["CONTINUE", "NEW GAME", "LOAD", "SETTINGS", "QUIT"]


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_new_game_button.pressed.connect(func() -> void: start_requested.emit())
	_settings_button.pressed.connect(func() -> void: settings_requested.emit())
	for i in range(_menu_buttons.size()):
		var btn := _menu_buttons[i]
		var idx := i
		btn.mouse_entered.connect(func() -> void: btn.grab_focus())
		btn.focus_entered.connect(func() -> void: _highlight(idx))
	_highlight(1)
	visible = false


func open() -> void:
	visible = true
	_highlight(1)
	_new_game_button.grab_focus.call_deferred()


func close() -> void:
	visible = false
	get_viewport().gui_release_focus()


func _highlight(active_idx: int) -> void:
	for i in range(_menu_buttons.size()):
		var btn := _menu_buttons[i]
		btn.text = ("> " if i == active_idx else "  ") + _labels[i]
