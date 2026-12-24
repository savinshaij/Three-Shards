class_name CheckpointMenu
extends CanvasLayer
## Square monochrome checkpoint monolith panel matching the dialogue box style.
## Positioned cleanly to the right of the character and checkpoint.
## Shows SAVE, TELEPORT, and CLOSE. TELEPORT lists discovered checkpoint IDs.

signal save_requested(checkpoint_id: String)
signal teleport_requested(checkpoint_id: String)
signal closed

const PANEL_SIZE := Vector2(310.0, 320.0)
const FONT_REGULAR := preload("res://assets/fonts/Lekton/Lekton-Regular.ttf")

@onready var _panel: PanelContainer = $Root/Panel
@onready var _title_label: Label = $Root/Panel/Margin/VBox/Header/Title
@onready var _id_label: Label = $Root/Panel/Margin/VBox/Header/CheckpointId
@onready var _main_view: VBoxContainer = $Root/Panel/Margin/VBox/MainView
@onready var _save_button: Button = $Root/Panel/Margin/VBox/MainView/SaveButton
@onready var _teleport_button: Button = $Root/Panel/Margin/VBox/MainView/TeleportButton
@onready var _close_button: Button = $Root/Panel/Margin/VBox/MainView/CloseButton
@onready var _teleport_view: VBoxContainer = $Root/Panel/Margin/VBox/TeleportView
@onready var _empty_hint: Label = $Root/Panel/Margin/VBox/TeleportView/EmptyHint
@onready var _dest_list: VBoxContainer = $Root/Panel/Margin/VBox/TeleportView/Scroll/DestList
@onready var _back_button: Button = $Root/Panel/Margin/VBox/TeleportView/BackButton
@onready var _footnote: Label = $Root/Panel/Margin/VBox/Footnote

var _current_id: String = ""
var _discovered_ids: Array[String] = []
var _main_buttons: Array[Button] = []
var _main_labels := ["SAVE", "TELEPORT", "CLOSE"]
var _dest_buttons: Array[Button] = []
var _dest_labels: Array[String] = []
var _in_teleport_view: bool = false
var _opened_frame: int = -1
var _anchor_world_pos: Vector2 = Vector2.ZERO
var _use_world_anchor: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_main_buttons = [_save_button, _teleport_button, _close_button]
	_save_button.pressed.connect(func() -> void: save_requested.emit(_current_id))
	_teleport_button.pressed.connect(_open_teleport_view)
	_close_button.pressed.connect(func() -> void: closed.emit())
	_back_button.pressed.connect(_show_main_view)
	_back_button.mouse_entered.connect(func() -> void: _back_button.grab_focus())
	_back_button.focus_entered.connect(func() -> void: _highlight_dest(-1))
	for i in range(_main_buttons.size()):
		var btn := _main_buttons[i]
		var idx := i
		btn.mouse_entered.connect(func() -> void: btn.grab_focus())
		btn.focus_entered.connect(func() -> void: _highlight_main(idx))
	_highlight_main(0)
	visible = false


func open(
	checkpoint_id: String,
	discovered_ids: Array[String],
	anchor_world_pos: Vector2 = Vector2.ZERO,
	use_world_anchor: bool = false
) -> void:
	_current_id = checkpoint_id
	_discovered_ids = discovered_ids.duplicate()
	_anchor_world_pos = anchor_world_pos
	_use_world_anchor = use_world_anchor
	_opened_frame = Engine.get_process_frames()
	_id_label.text = checkpoint_id
	visible = true
	_position_panel()
	_show_main_view()


func close() -> void:
	visible = false
	_in_teleport_view = false
	get_viewport().gui_release_focus()


func _process(_delta: float) -> void:
	if visible and _use_world_anchor:
		_position_panel()


func _position_panel() -> void:
	var vp := get_viewport().get_visible_rect().size
	_panel.size = PANEL_SIZE
	if _use_world_anchor:
		var screen_pos := get_viewport().get_canvas_transform() * _anchor_world_pos
		var target_x := screen_pos.x + 84.0
		var target_y := screen_pos.y - PANEL_SIZE.y * 0.55
		# Keep safely inside viewport and clear of the right-side Inventory dock
		target_x = clampf(target_x, 28.0, maxf(28.0, vp.x - PANEL_SIZE.x - 118.0))
		target_y = clampf(target_y, 58.0, maxf(58.0, vp.y - PANEL_SIZE.y - 32.0))
		_panel.position = Vector2(target_x, target_y)
	else:
		_panel.position = Vector2(vp.x * 0.55, (vp.y - PANEL_SIZE.y) * 0.5)


func _input(event: InputEvent) -> void:
	if not visible or event.is_echo():
		return
	if Engine.get_process_frames() <= _opened_frame:
		return
	if event.is_action_pressed("pause"):
		if _in_teleport_view:
			_show_main_view()
		else:
			closed.emit()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("interact"):
		closed.emit()
		get_viewport().set_input_as_handled()


func _show_main_view() -> void:
	_in_teleport_view = false
	_title_label.text = "MONOLITH"
	_main_view.visible = true
	_teleport_view.visible = false
	_footnote.text = "Esc / E Close"
	_highlight_main(0)
	_save_button.grab_focus.call_deferred()


func _open_teleport_view() -> void:
	_in_teleport_view = true
	_title_label.text = "TELEPORT"
	_main_view.visible = false
	_teleport_view.visible = true
	_footnote.text = "Esc Back"
	_rebuild_destination_list()
	if not _dest_buttons.is_empty():
		var focus_idx := 0
		for i in range(_discovered_ids.size()):
			if _discovered_ids[i] != _current_id:
				focus_idx = i
				break
		_highlight_dest(focus_idx)
		_dest_buttons[focus_idx].grab_focus.call_deferred()
	else:
		_highlight_dest(-1)
		_back_button.grab_focus.call_deferred()


func _rebuild_destination_list() -> void:
	for child in _dest_list.get_children():
		_dest_list.remove_child(child)
		child.queue_free()
	_dest_buttons.clear()
	_dest_labels.clear()

	var other_count := 0
	for i in range(_discovered_ids.size()):
		var id := _discovered_ids[i]
		var is_current := (id == _current_id)
		if not is_current:
			other_count += 1
		var btn := Button.new()
		btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.custom_minimum_size = Vector2(0, 36)
		btn.clip_text = true
		btn.add_theme_font_override("font", FONT_REGULAR)
		btn.add_theme_font_size_override("font_size", 15)
		btn.add_theme_stylebox_override("normal", _make_dest_style(false))
		btn.add_theme_stylebox_override("hover", _make_dest_style(false))
		btn.add_theme_stylebox_override("pressed", _make_dest_style(true))
		btn.add_theme_stylebox_override("focus", _make_dest_style(true))
		var label := id + ("  (HERE)" if is_current else "")
		btn.text = "  " + label
		if is_current:
			btn.add_theme_color_override("font_color", Color(0.55, 0.55, 0.55, 1))
			btn.pressed.connect(func() -> void: closed.emit())
		else:
			btn.pressed.connect(func() -> void: teleport_requested.emit(id))
		var idx := i
		btn.mouse_entered.connect(func() -> void: btn.grab_focus())
		btn.focus_entered.connect(func() -> void: _highlight_dest(idx))
		_dest_list.add_child(btn)
		_dest_buttons.append(btn)
		_dest_labels.append(label)

	_empty_hint.visible = (other_count == 0)


func _make_dest_style(active: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.18, 0.18, 0.18, 0.9) if active else Color(0.11, 0.11, 0.11, 0.6)
	sb.border_width_left = 1
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 1
	sb.border_color = Color(1, 1, 1, 0.95) if active else Color(0.42, 0.42, 0.42, 0.65)
	sb.content_margin_left = 12.0
	sb.content_margin_top = 6.0
	sb.content_margin_right = 12.0
	sb.content_margin_bottom = 6.0
	return sb


func _highlight_main(active_idx: int) -> void:
	for i in range(_main_buttons.size()):
		_main_buttons[i].text = ("> " if i == active_idx else "  ") + _main_labels[i]


func _highlight_dest(active_idx: int) -> void:
	for i in range(_dest_buttons.size()):
		_dest_buttons[i].text = ("> " if i == active_idx else "  ") + _dest_labels[i]
	_back_button.text = ("> " if active_idx == -1 else "  ") + "BACK"
