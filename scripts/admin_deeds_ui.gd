class_name AdminDeedsUI
extends CanvasLayer
## ============================================================================
## DEV ONLY — EASY TO REMOVE BEFORE PUBLISHING!
## To remove completely before release:
##   1. Delete the `AdminDeedsUI` node inside `res://scenes/main.tscn`.
##   2. Delete `res://scenes/ui/admin_deeds_ui.tscn`.
##   3. Delete `res://scripts/admin_deeds_ui.gd`.
## ============================================================================
## Top bar developer button that displays ALL deeds/achievements, flags,
## and skills — including hidden and locked entries — with dev toggle buttons.

signal opened
signal closed

@onready var _admin_btn: Button = $Root/AdminButton
@onready var _panel: PanelContainer = $Root/Panel
@onready var _close_btn: Button = $Root/Panel/Margin/VBox/Header/CloseButton
@onready var _summary_lbl: Label = $Root/Panel/Margin/VBox/Summary
@onready var _list: VBoxContainer = $Root/Panel/Margin/VBox/Scroll/List

var _is_open: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_admin_btn.pressed.connect(_on_toggle)
	_close_btn.pressed.connect(close)
	_close_btn.mouse_entered.connect(func() -> void: _close_btn.grab_focus())
	Achievements.changed.connect(func() -> void: _refresh(false))
	_panel.visible = false


func is_open() -> bool:
	return _is_open


func set_button_visible(show_btn: bool) -> void:
	_admin_btn.visible = show_btn


func _on_toggle() -> void:
	if _is_open:
		close()
	else:
		open()


func open() -> void:
	_is_open = true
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


func _input(event: InputEvent) -> void:
	if _is_open and not event.is_echo() and event.is_action_pressed("pause"):
		close()
		get_viewport().set_input_as_handled()


func _refresh(grab_default_focus: bool = false) -> void:
	if not _is_open:
		return
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()

	var entries := Achievements.get_all_entries()
	var unlocked_count := 0
	var first_btn: Button = null
	for entry in entries:
		var id := str(entry.get("id", ""))
		var title := str(entry.get("title", id))
		var desc := str(entry.get("description", ""))
		var cat := str(entry.get("category", "achievement")).to_upper()
		var is_hidden := bool(entry.get("hidden", true))
		var is_done := Achievements.is_unlocked(id)
		if is_done:
			unlocked_count += 1

		var row := HBoxContainer.new()
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_theme_constant_override("separation", 10)

		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", 2)

		var title_lbl := Label.new()
		var vis_tag := "HIDDEN" if is_hidden else "PUBLIC"
		var state_tag := "UNLOCKED" if is_done else "LOCKED"
		title_lbl.text = "%s  [%s · %s · %s]" % [title, cat, vis_tag, state_tag]
		title_lbl.add_theme_font_size_override("font_size", 14)
		title_lbl.add_theme_color_override("font_color", Color(1, 1, 1, 1) if is_done else Color(0.68, 0.68, 0.68, 1))
		col.add_child(title_lbl)

		var desc_lbl := Label.new()
		desc_lbl.text = "%s — %s" % [id, desc]
		desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		desc_lbl.add_theme_font_size_override("font_size", 12)
		desc_lbl.add_theme_color_override("font_color", Color(0.55, 0.55, 0.55, 1))
		col.add_child(desc_lbl)

		row.add_child(col)

		var toggle_btn := Button.new()
		toggle_btn.custom_minimum_size = Vector2(78, 28)
		toggle_btn.add_theme_font_size_override("font_size", 12)
		toggle_btn.text = "LOCK" if is_done else "UNLOCK"
		var captured_id := id
		var next_val := not is_done
		toggle_btn.mouse_entered.connect(func() -> void: toggle_btn.grab_focus())
		toggle_btn.pressed.connect(func() -> void:
			Achievements.force_set_unlocked(captured_id, next_val)
		)
		row.add_child(toggle_btn)
		if first_btn == null:
			first_btn = toggle_btn

		_list.add_child(row)

	_summary_lbl.text = "Showing all %d entries (%d unlocked · includes hidden)" % [entries.size(), unlocked_count]
	if grab_default_focus:
		if first_btn != null:
			first_btn.grab_focus.call_deferred()
		else:
			_close_btn.grab_focus.call_deferred()
