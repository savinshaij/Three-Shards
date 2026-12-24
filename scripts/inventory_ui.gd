class_name InventoryUI
extends CanvasLayer
## Clean monochrome player Inventory drawer matching the dialogue box style.
## Right-side dock shows ONLY the temporary inventory icon and the word "Inventory".
## NO coins, NO skills, and NO deeds/achievements are displayed here.

signal opened
signal closed
signal item_used(item_id: String)
signal toast_requested(message: String)

@onready var _toggle_button: Button = $Root/SideDock/BagButton
@onready var _panel: PanelContainer = $Root/Panel
@onready var _close_button: Button = $Root/Panel/Margin/VBox/Header/CloseButton
@onready var _slot_grid: GridContainer = $Root/Panel/Margin/VBox/SlotGrid
@onready var _item_name: Label = $Root/Panel/Margin/VBox/DetailBox/DetailMargin/DetailVBox/ItemName
@onready var _item_desc: Label = $Root/Panel/Margin/VBox/DetailBox/DetailMargin/DetailVBox/ItemDesc
@onready var _use_button: Button = $Root/Panel/Margin/VBox/DetailBox/DetailMargin/DetailVBox/UseButton

var _is_open: bool = false
var _selected_item_id: String = ""
var _opened_frame: int = -1


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_toggle_button.pressed.connect(_on_toggle_pressed)
	_close_button.pressed.connect(close)
	_use_button.pressed.connect(_on_use_pressed)
	Inventory.inventory_changed.connect(func() -> void: _refresh(false))
	_panel.visible = false


func is_open() -> bool:
	return _is_open


func set_dock_visible(show_dock: bool) -> void:
	$Root/SideDock.visible = show_dock


func open() -> void:
	_is_open = true
	_opened_frame = Engine.get_process_frames()
	_panel.visible = true
	_refresh(true)
	opened.emit()


func close() -> void:
	if not _is_open:
		return
	_is_open = false
	_panel.visible = false
	get_viewport().gui_release_focus()
	closed.emit()


func _on_toggle_pressed() -> void:
	if _is_open:
		close()
	else:
		open()


func _input(event: InputEvent) -> void:
	if not _is_open or event.is_echo():
		return
	if Engine.get_process_frames() <= _opened_frame:
		return
	if event.is_action_pressed("pause") or event.is_action_pressed("inventory"):
		close()
		get_viewport().set_input_as_handled()


func _on_use_pressed() -> void:
	if _selected_item_id.is_empty():
		return
	var info := Inventory.get_item_info(_selected_item_id)
	if not bool(info.get("usable", false)):
		return
	if Inventory.get_item_count(_selected_item_id) <= 0:
		return
	item_used.emit(_selected_item_id)


func _refresh(grab_default_focus: bool = false) -> void:
	if not _is_open:
		return
	for child in _slot_grid.get_children():
		_slot_grid.remove_child(child)
		child.queue_free()

	var owned := Inventory.get_owned_item_ids()
	if owned.is_empty():
		_selected_item_id = ""
	elif not owned.has(_selected_item_id):
		_selected_item_id = owned[0]

	var first_slot: Button = null
	var total_slots := 8
	for i in range(total_slots):
		var slot := Button.new()
		slot.custom_minimum_size = Vector2(72, 72)
		slot.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		slot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var has_item := i < owned.size()
		var item_id := owned[i] if has_item else ""
		var is_selected := has_item and item_id == _selected_item_id
		slot.add_theme_stylebox_override("normal", _make_slot_style(is_selected))
		slot.add_theme_stylebox_override("hover", _make_slot_style(is_selected))
		slot.add_theme_stylebox_override("pressed", _make_slot_style(true))
		slot.add_theme_stylebox_override("focus", _make_slot_style(true))
		slot.add_theme_stylebox_override("disabled", _make_slot_style(false))

		if has_item:
			var info := Inventory.get_item_info(item_id)
			var icon_path := str(info.get("icon", ""))
			if not icon_path.is_empty() and ResourceLoader.exists(icon_path):
				var tex_rect := TextureRect.new()
				tex_rect.texture = load(icon_path)
				tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				tex_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
				tex_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
				tex_rect.offset_left = 14
				tex_rect.offset_top = 10
				tex_rect.offset_right = -14
				tex_rect.offset_bottom = -20
				slot.add_child(tex_rect)

			var count_lbl := Label.new()
			count_lbl.text = "x%d" % Inventory.get_item_count(item_id)
			count_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			count_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
			count_lbl.add_theme_font_size_override("font_size", 12)
			count_lbl.add_theme_color_override("font_color", Color(0.95, 0.95, 0.95, 1))
			count_lbl.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
			count_lbl.offset_left = 4
			count_lbl.offset_right = -6
			count_lbl.offset_top = -18
			count_lbl.offset_bottom = -2
			slot.add_child(count_lbl)

			var captured_id := item_id
			slot.mouse_entered.connect(func() -> void: slot.grab_focus())
			slot.focus_entered.connect(func() -> void:
				if _selected_item_id != captured_id:
					_selected_item_id = captured_id
					_show_item_detail(captured_id)
			)
			slot.pressed.connect(func() -> void:
				_selected_item_id = captured_id
				_refresh(false)
			)
			if first_slot == null:
				first_slot = slot
		else:
			slot.disabled = true

		_slot_grid.add_child(slot)

	_show_item_detail(_selected_item_id)
	if grab_default_focus:
		if first_slot != null:
			first_slot.grab_focus.call_deferred()
		else:
			_close_button.grab_focus.call_deferred()


func _show_item_detail(item_id: String) -> void:
	if item_id.is_empty():
		_item_name.text = "Empty"
		_item_desc.text = "No items carried yet."
		_use_button.visible = false
		return
	var info := Inventory.get_item_info(item_id)
	var count := Inventory.get_item_count(item_id)
	_item_name.text = "%s  (x%d)" % [str(info.get("name", item_id)), count]
	_item_desc.text = str(info.get("desc", ""))
	_use_button.visible = bool(info.get("usable", false)) and count > 0


func _make_slot_style(selected: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.14, 0.14, 0.14, 0.94) if selected else Color(0.06, 0.06, 0.06, 0.85)
	sb.border_width_left = 1
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 1
	sb.border_color = Color(1, 1, 1, 1) if selected else Color(0.45, 0.45, 0.45, 0.85)
	return sb
