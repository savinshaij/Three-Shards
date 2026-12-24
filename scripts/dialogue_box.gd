class_name DialogueBox
extends CanvasLayer
## Universal speech-bubble dialogue box inspired by a monochrome Limbo style:
## dark translucent panel, crisp 1px white border, sharp V pointer below,
## and player response choices positioned OUTSIDE on the right side with
## a hover arrow (`> `) indicator.
##
## Works with EVERY NPC — no per-NPC UI needed!
## Usage A (simple lines, no choices):
##   dialogue_box.say("Vaelen", ["First line.", "Second line."])
## Usage B (branching choices + actions):
##   dialogue_box.start_conversation("Tarkin", nodes_dict, "start")

signal action_triggered(action_name: String, speaker_id: String)
signal conversation_finished(speaker_id: String)

const FONT_REGULAR := preload("res://assets/fonts/Lekton/Lekton-Regular.ttf")

@onready var _panel: Control = $Root/BoxAnchor
@onready var _speaker_label: Label = $Root/BoxAnchor/Frame/Margin/VBox/SpeakerLabel
@onready var _text_label: Label = $Root/BoxAnchor/Frame/Margin/VBox/TextLabel
@onready var _continue_hint: Label = $Root/BoxAnchor/Frame/Margin/VBox/ContinueHint
@onready var _pointer: Polygon2D = $Root/BoxAnchor/Pointer
@onready var _pointer_outline: Line2D = $Root/BoxAnchor/PointerOutline
@onready var _choices_panel: PanelContainer = $Root/ChoicesPanel
@onready var _choices_box: VBoxContainer = $Root/ChoicesPanel/Margin/Choices

var _speaker_id: String = ""
var _nodes: Dictionary = {}
var _current_node_id: String = ""
var _current_choices: Array[Dictionary] = []
var _choice_buttons: Array[Button] = []
var _choice_labels: Array[String] = []
var _is_open: bool = false
var _opened_frame: int = -1
var _anchor_world_pos: Vector2 = Vector2.ZERO
var _use_world_anchor: bool = false
var _on_finish_unlock: String = ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	visible = false
	_is_open = false


func is_open() -> bool:
	return _is_open


## Simple helper for plain multi-line conversations with no player choices.
func say(
	speaker_name: String,
	lines: Array[String],
	speaker_id: String = "",
	anchor_world_pos: Vector2 = Vector2.ZERO,
	use_world_anchor: bool = false,
	unlock_on_finish: String = ""
) -> void:
	if lines.is_empty():
		return
	var nodes: Dictionary = {}
	for i in range(lines.size()):
		var id := "line_%d" % i
		nodes[id] = {
			"text": lines[i],
			"next": ("line_%d" % (i + 1)) if i < lines.size() - 1 else "",
		}
	start_conversation(speaker_name, nodes, "line_0", speaker_id, anchor_world_pos, use_world_anchor, unlock_on_finish)


## Universal branching conversation starter. Works with any NPC.
func start_conversation(
	speaker_name: String,
	nodes: Dictionary,
	start_id: String = "start",
	speaker_id: String = "",
	anchor_world_pos: Vector2 = Vector2.ZERO,
	use_world_anchor: bool = false,
	unlock_on_finish: String = ""
) -> void:
	if nodes.is_empty() or not nodes.has(start_id):
		return
	_speaker_id = speaker_id if not speaker_id.is_empty() else speaker_name.to_lower()
	_nodes = nodes
	_anchor_world_pos = anchor_world_pos
	_use_world_anchor = use_world_anchor
	_on_finish_unlock = unlock_on_finish
	_speaker_label.text = speaker_name.to_upper()
	_is_open = true
	_opened_frame = Engine.get_process_frames()
	visible = true
	_position_box()
	_show_node(start_id)


func close() -> void:
	if not _is_open:
		return
	var finished_id := _speaker_id
	var unlock_id := _on_finish_unlock
	_is_open = false
	visible = false
	_choices_panel.visible = false
	_nodes = {}
	_current_node_id = ""
	_current_choices.clear()
	_on_finish_unlock = ""
	_clear_choices()
	get_viewport().gui_release_focus()
	if not unlock_id.is_empty():
		Achievements.unlock(unlock_id)
	conversation_finished.emit(finished_id)


func _show_node(node_id: String) -> void:
	if not _nodes.has(node_id):
		close()
		return
	_current_node_id = node_id
	var node: Dictionary = _nodes[node_id]
	var unlock_id := str(node.get("unlock", ""))
	if not unlock_id.is_empty():
		Achievements.unlock(unlock_id)

	_text_label.text = str(node.get("text", ""))
	_clear_choices()
	_current_choices.clear()

	var raw_choices: Array = node.get("choices", [])
	for raw in raw_choices:
		if not (raw is Dictionary):
			continue
		var c: Dictionary = raw
		var req := str(c.get("require_flag", ""))
		if not req.is_empty() and not Achievements.is_unlocked(req):
			continue
		var hide_if := str(c.get("hide_if_flag", ""))
		if not hide_if.is_empty() and Achievements.is_unlocked(hide_if):
			continue
		_current_choices.append(c)

	if not _current_choices.is_empty():
		_continue_hint.visible = false
		_choices_panel.visible = true
		var empty_sb := StyleBoxEmpty.new()
		for i in range(_current_choices.size()):
			var choice := _current_choices[i]
			var label := str(choice.get("label", "..."))
			var btn := Button.new()
			btn.text = "  " + label
			btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
			btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			btn.add_theme_font_override("font", FONT_REGULAR)
			btn.add_theme_font_size_override("font_size", 16)
			btn.add_theme_color_override("font_color", Color(0.80, 0.80, 0.80, 1))
			btn.add_theme_color_override("font_hover_color", Color(0.80, 0.80, 0.80, 1))
			btn.add_theme_color_override("font_focus_color", Color(1, 1, 1, 1))
			btn.add_theme_color_override("font_pressed_color", Color(1, 1, 1, 1))
			btn.add_theme_stylebox_override("normal", empty_sb)
			btn.add_theme_stylebox_override("hover", empty_sb)
			btn.add_theme_stylebox_override("pressed", empty_sb)
			btn.add_theme_stylebox_override("focus", empty_sb)
			btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			var captured := choice
			var idx := i
			btn.pressed.connect(func() -> void: _choose(captured))
			btn.mouse_entered.connect(func() -> void: btn.grab_focus())
			btn.focus_entered.connect(func() -> void: _set_active_choice(idx))
			_choices_box.add_child(btn)
			_choice_buttons.append(btn)
			_choice_labels.append(label)
		_set_active_choice(0)
		_choice_buttons[0].grab_focus.call_deferred()
	else:
		_choices_panel.visible = false
		_continue_hint.visible = true
		var has_next := not str(node.get("next", "")).is_empty()
		_continue_hint.text = "E / Enter ▸" if has_next else "E / Enter Close"

	_position_box.call_deferred()


func _set_active_choice(active_idx: int) -> void:
	for i in range(_choice_buttons.size()):
		var is_active := (i == active_idx)
		_choice_buttons[i].text = ("> " if is_active else "  ") + _choice_labels[i]


func _choose(choice: Dictionary) -> void:
	var action := str(choice.get("action", ""))
	var unlock_id := str(choice.get("unlock", ""))
	var next_id := str(choice.get("next", ""))
	if not unlock_id.is_empty():
		Achievements.unlock(unlock_id)
	if not action.is_empty():
		action_triggered.emit(action, _speaker_id)
		if next_id.is_empty():
			close()
			return
	if next_id.is_empty():
		close()
	else:
		_show_node(next_id)


func _advance() -> void:
	if not _is_open or not _current_choices.is_empty():
		return
	var node: Dictionary = _nodes.get(_current_node_id, {})
	var action := str(node.get("action", ""))
	var next_id := str(node.get("next", ""))
	if not action.is_empty():
		action_triggered.emit(action, _speaker_id)
	if next_id.is_empty():
		close()
	else:
		_show_node(next_id)


func _input(event: InputEvent) -> void:
	if not _is_open or event.is_echo():
		return
	if Engine.get_process_frames() <= _opened_frame:
		return
	if event.is_action_pressed("pause"):
		close()
		get_viewport().set_input_as_handled()
		return
	if _current_choices.is_empty():
		if event.is_action_pressed("interact") or event.is_action_pressed("ui_accept") or event.is_action_pressed("jump"):
			_advance()
			get_viewport().set_input_as_handled()
	else:
		if event.is_action_pressed("interact"):
			close()
			get_viewport().set_input_as_handled()


func _process(_delta: float) -> void:
	if _is_open and _use_world_anchor:
		_position_box()


func _position_box() -> void:
	var vp := get_viewport().get_visible_rect().size
	var show_choices := _choices_panel.visible and not _choice_buttons.is_empty()
	var choices_gap := 14.0
	var choices_min := _choices_panel.get_combined_minimum_size() if show_choices else Vector2.ZERO
	var choices_w := maxf(choices_min.x, 210.0) if show_choices else 0.0
	var choices_h := maxf(choices_min.y, _panel.size.y) if show_choices else 0.0

	var max_box_w := vp.x - 64.0 - (choices_w + choices_gap if show_choices else 0.0)
	var box_w := clampf(vp.x * 0.48, 380.0, minf(640.0, max_box_w))
	_panel.size.x = box_w
	var right_reserve := (choices_w + choices_gap) if show_choices else 0.0

	var target_x: float
	var target_y: float
	var tip_x: float
	if _use_world_anchor:
		var screen_pos := get_viewport().get_canvas_transform() * _anchor_world_pos
		target_x = clampf(screen_pos.x - box_w * 0.5, 28.0, maxf(28.0, vp.x - box_w - right_reserve - 28.0))
		target_y = clampf(screen_pos.y - _panel.size.y - 44.0, 52.0, vp.y * 0.52)
		tip_x = clampf(screen_pos.x - target_x, 42.0, box_w - 42.0)
	else:
		target_x = maxf(28.0, (vp.x - box_w - right_reserve) * 0.5)
		target_y = vp.y * 0.22
		tip_x = box_w * 0.5

	_panel.position = Vector2(target_x, target_y)
	_update_pointer(tip_x, _panel.size.y)

	if show_choices:
		_choices_panel.size = Vector2(choices_w, choices_h)
		var cx := clampf(target_x + box_w + choices_gap, 28.0, vp.x - choices_w - 20.0)
		var cy := clampf(target_y, 52.0, vp.y - choices_h - 28.0)
		_choices_panel.position = Vector2(cx, cy)


func _update_pointer(tip_x: float, bottom_y: float) -> void:
	var pts := PackedVector2Array([
		Vector2(tip_x - 10.0, bottom_y - 1.0),
		Vector2(tip_x, bottom_y + 18.0),
		Vector2(tip_x + 10.0, bottom_y - 1.0),
	])
	if _pointer != null:
		_pointer.polygon = pts
	if _pointer_outline != null:
		_pointer_outline.points = pts


func _clear_choices() -> void:
	for child in _choices_box.get_children():
		_choices_box.remove_child(child)
		child.queue_free()
	_choice_buttons.clear()
	_choice_labels.clear()
