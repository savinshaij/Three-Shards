class_name SettingsMenu
extends CanvasLayer
## Monochrome Three Shreds settings overlay with Player character selection (New / Old).

signal closed

const OLD_FRAMES := preload("res://scenes/player_old_frames.tres")
const TOMMY_IDLE_TEX := preload("res://assets/art/char/tommy/Seeker_Void_Idle_30x30_24f.png")

@onready var _new_button: Button = $Root/Modal/SafeArea/Menu/NewPlayerButton
@onready var _old_button: Button = $Root/Modal/SafeArea/Menu/OldPlayerButton
@onready var _back_button: Button = $Root/Modal/SafeArea/Menu/BackButton
@onready var _preview_sprite: AnimatedSprite2D = $Root/Modal/SafeArea/PreviewPanel/PreviewCenter/PreviewSprite
@onready var _preview_name: Label = $Root/Modal/SafeArea/PreviewPanel/PreviewName
@onready var _menu_buttons: Array[Button] = [
	$Root/Modal/SafeArea/Menu/NewPlayerButton,
	$Root/Modal/SafeArea/Menu/OldPlayerButton,
	$Root/Modal/SafeArea/Menu/BackButton,
]

var _tommy_preview_frames: SpriteFrames = null
var _focused_idx: int = 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_tommy_preview_frames = _build_tommy_preview_frames()

	_new_button.pressed.connect(func() -> void: _select_skin(Settings.SKIN_NEW))
	_old_button.pressed.connect(func() -> void: _select_skin(Settings.SKIN_OLD))
	_back_button.pressed.connect(func() -> void: closed.emit())

	for i in range(_menu_buttons.size()):
		var btn := _menu_buttons[i]
		var idx := i
		btn.mouse_entered.connect(func() -> void: btn.grab_focus())
		btn.focus_entered.connect(func() -> void: _highlight(idx))

	Settings.player_skin_changed.connect(func(_skin: String) -> void: _refresh_selection())
	_refresh_selection()
	_highlight(0)
	visible = false


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("pause") or event.is_action_pressed("ui_cancel"):
		closed.emit()
		get_viewport().set_input_as_handled()


func open() -> void:
	visible = true
	_refresh_selection()
	var start_idx := 0 if Settings.get_player_skin() == Settings.SKIN_NEW else 1
	_highlight(start_idx)
	_menu_buttons[start_idx].grab_focus.call_deferred()


func close() -> void:
	visible = false
	get_viewport().gui_release_focus()


func _select_skin(skin_id: String) -> void:
	Settings.set_player_skin(skin_id)
	_refresh_selection()


func _refresh_selection() -> void:
	_update_labels()
	_update_preview()


func _highlight(active_idx: int) -> void:
	_focused_idx = active_idx
	_update_labels()


func _update_labels() -> void:
	var skin := Settings.get_player_skin()
	var new_tag := "  [SELECTED]" if skin == Settings.SKIN_NEW else ""
	var old_tag := "  [SELECTED]" if skin == Settings.SKIN_OLD else ""
	var base_labels := [
		"NEW · TOMMY" + new_tag,
		"OLD · SHADOW" + old_tag,
		"BACK",
	]
	for i in range(_menu_buttons.size()):
		_menu_buttons[i].text = ("> " if i == _focused_idx else "  ") + base_labels[i]


func _update_preview() -> void:
	if _preview_sprite == null:
		return
	if Settings.get_player_skin() == Settings.SKIN_OLD:
		_preview_sprite.sprite_frames = OLD_FRAMES
		_preview_sprite.scale = Vector2(3.2, 3.2)
		_preview_sprite.offset = Vector2(0.0, 5.0)
		_preview_sprite.play("idle")
		if _preview_name != null:
			_preview_name.text = "OLD · SHADOW"
	else:
		_preview_sprite.sprite_frames = _tommy_preview_frames
		_preview_sprite.scale = Vector2(5.2, 5.2)
		_preview_sprite.offset = Vector2(0.5, -1.0)
		_preview_sprite.play("idle")
		if _preview_name != null:
			_preview_name.text = "NEW · TOMMY"


func _build_tommy_preview_frames() -> SpriteFrames:
	var sf := SpriteFrames.new()
	sf.add_animation("idle")
	sf.set_animation_loop("idle", true)
	sf.set_animation_speed("idle", 12.0)
	for i in range(24):
		var atlas := AtlasTexture.new()
		atlas.atlas = TOMMY_IDLE_TEX
		atlas.region = Rect2(i * 30, 0, 30, 30)
		sf.add_frame("idle", atlas)
	return sf
