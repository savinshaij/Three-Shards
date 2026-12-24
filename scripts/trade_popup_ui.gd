class_name TradePopupUI
extends CanvasLayer
## Reusable monochrome Trade & Skills popup window styled like CheckpointMenu.
## Works for ANY merchant (Blacksmith selling/buying items) and ANY trainer (learning/toggling skills).
##
## Usage:
##   trade_popup.open_blacksmith("Tarkin", ["mending_vial", "iron_shard"])
##   trade_popup.open_trade("Merchant", ["mending_vial"], "GOODS")
##   trade_popup.open_trainer("Marrow")

signal closed
signal toast_requested(message: String)

enum Mode { TRADE, TRAINER }

const FONT_REGULAR := preload("res://assets/fonts/Lekton/Lekton-Regular.ttf")
const FONT_BOLD := preload("res://assets/fonts/Lekton/Lekton-Bold.ttf")

@onready var _title_label: Label = $Root/Panel/Margin/VBox/Header/Title
@onready var _coin_label: Label = $Root/Panel/Margin/VBox/Header/CoinBox/CoinCount
@onready var _close_btn: Button = $Root/Panel/Margin/VBox/Header/CloseButton

@onready var _icon_frame: PanelContainer = $Root/Panel/Margin/VBox/Body/LeftPanel/IconFrame
@onready var _detail_icon: TextureRect = $Root/Panel/Margin/VBox/Body/LeftPanel/IconFrame/DetailIcon
@onready var _detail_title: Label = $Root/Panel/Margin/VBox/Body/LeftPanel/DetailTitle
@onready var _detail_badge: Label = $Root/Panel/Margin/VBox/Body/LeftPanel/DetailBadge
@onready var _detail_desc: Label = $Root/Panel/Margin/VBox/Body/LeftPanel/DetailDesc

@onready var _trade_controls: VBoxContainer = $Root/Panel/Margin/VBox/Body/LeftPanel/TradeControls
@onready var _unit_price_lbl: Label = $Root/Panel/Margin/VBox/Body/LeftPanel/TradeControls/UnitPriceLabel
@onready var _minus_btn: Button = $Root/Panel/Margin/VBox/Body/LeftPanel/TradeControls/QtyRow/MinusButton
@onready var _qty_lbl: Label = $Root/Panel/Margin/VBox/Body/LeftPanel/TradeControls/QtyRow/QtyLabel
@onready var _plus_btn: Button = $Root/Panel/Margin/VBox/Body/LeftPanel/TradeControls/QtyRow/PlusButton
@onready var _total_lbl: Label = $Root/Panel/Margin/VBox/Body/LeftPanel/TradeControls/QtyRow/TotalLabel
@onready var _trade_action_btn: Button = $Root/Panel/Margin/VBox/Body/LeftPanel/TradeControls/TradeActionButton

@onready var _skill_controls: VBoxContainer = $Root/Panel/Margin/VBox/Body/LeftPanel/SkillControls
@onready var _skill_status_lbl: Label = $Root/Panel/Margin/VBox/Body/LeftPanel/SkillControls/SkillStatusLabel
@onready var _skill_action_btn: Button = $Root/Panel/Margin/VBox/Body/LeftPanel/SkillControls/SkillActionButton

@onready var _shop_section: VBoxContainer = $Root/Panel/Margin/VBox/Body/RightScroll/RightVBox/ShopSection
@onready var _owned_grid: GridContainer = $Root/Panel/Margin/VBox/Body/RightScroll/RightVBox/ShopSection/OwnedGrid
@onready var _owned_empty: Label = $Root/Panel/Margin/VBox/Body/RightScroll/RightVBox/ShopSection/OwnedEmpty
@onready var _stock_grid: GridContainer = $Root/Panel/Margin/VBox/Body/RightScroll/RightVBox/ShopSection/StockGrid

@onready var _skills_section: VBoxContainer = $Root/Panel/Margin/VBox/Body/RightScroll/RightVBox/SkillsSection
@onready var _skills_list: VBoxContainer = $Root/Panel/Margin/VBox/Body/RightScroll/RightVBox/SkillsSection/SkillsList
@onready var _footnote: Label = $Root/Panel/Margin/VBox/Footnote

var _is_open: bool = false
var _opened_frame: int = -1
var _mode: int = Mode.TRADE
var _stock_ids: Array[String] = []
var _selected_id: String = ""
var _selected_is_sell: bool = true  # true = player's item (sell), false = stock item (buy)
var _quantity: int = 1
var _owned_slot_buttons: Dictionary = {}
var _stock_slot_buttons: Dictionary = {}
var _skill_row_buttons: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_close_btn.pressed.connect(close)
	_minus_btn.pressed.connect(_on_minus_pressed)
	_plus_btn.pressed.connect(_on_plus_pressed)
	_trade_action_btn.pressed.connect(_on_trade_action_pressed)
	_skill_action_btn.pressed.connect(_on_skill_action_pressed)
	var trade_buttons: Array[Button] = [_close_btn, _minus_btn, _plus_btn, _trade_action_btn, _skill_action_btn]
	for btn: Button in trade_buttons:
		var b: Button = btn
		b.mouse_entered.connect(func() -> void:
			if not b.disabled:
				b.grab_focus()
		)
	Inventory.inventory_changed.connect(_on_data_changed)
	Inventory.coins_changed.connect(func(_c: int) -> void: _on_data_changed())
	Achievements.changed.connect(_on_data_changed)
	visible = false


func is_open() -> bool:
	return _is_open


func open_blacksmith(npc_name: String, stock_ids: Array[String]) -> void:
	open_trade(npc_name, stock_ids, "FORGE")


func open_trade(npc_name: String, stock_ids: Array[String], subtitle: String = "TRADE") -> void:
	_mode = Mode.TRADE
	_stock_ids = stock_ids.duplicate()
	_title_label.text = "%s · %s" % [npc_name.to_upper(), subtitle.to_upper()]
	_footnote.text = "Click an item to inspect · Use + to add quantity · Esc Close"
	_shop_section.visible = true
	_skills_section.visible = false
	_trade_controls.visible = true
	_skill_controls.visible = false
	_icon_frame.visible = true

	var owned := _get_sellable_item_ids()
	if not owned.is_empty():
		_selected_id = owned[0]
		_selected_is_sell = true
	elif not _stock_ids.is_empty():
		_selected_id = _stock_ids[0]
		_selected_is_sell = false
	else:
		_selected_id = ""
	_quantity = 1
	_open_common()


func open_trainer(npc_name: String, subtitle: String = "TRAINING") -> void:
	_mode = Mode.TRAINER
	_stock_ids.clear()
	_title_label.text = "%s · %s" % [npc_name.to_upper(), subtitle.to_upper()]
	_footnote.text = "Select a skill to inspect, learn, or toggle · Esc Close"
	_shop_section.visible = false
	_skills_section.visible = true
	_trade_controls.visible = false
	_skill_controls.visible = true
	_icon_frame.visible = false

	var skills := Achievements.get_all_skills()
	_selected_id = str(skills[0].get("id", "")) if not skills.is_empty() else ""
	_open_common()


func _open_common() -> void:
	_is_open = true
	_opened_frame = Engine.get_process_frames()
	visible = true
	_refresh(true)


func close() -> void:
	if not _is_open:
		return
	_is_open = false
	visible = false
	get_viewport().gui_release_focus()
	closed.emit()


func _input(event: InputEvent) -> void:
	if not _is_open or event.is_echo():
		return
	if Engine.get_process_frames() <= _opened_frame:
		return
	if event.is_action_pressed("pause") or event.is_action_pressed("interact"):
		close()
		get_viewport().set_input_as_handled()


func _on_data_changed() -> void:
	if _is_open:
		_refresh(false)


func _refresh(grab_default_focus: bool = false) -> void:
	_coin_label.text = "%d" % Inventory.get_coins()
	if _mode == Mode.TRADE:
		_refresh_trade_grids(grab_default_focus)
		_refresh_trade_detail()
	else:
		_refresh_skills_list(grab_default_focus)
		_refresh_skill_detail()


# ---------------------------------------------------------------------------
# Trade (Blacksmith / Merchants)
# ---------------------------------------------------------------------------

func _refresh_trade_grids(grab_default_focus: bool = false) -> void:
	_clear_children(_owned_grid)
	_clear_children(_stock_grid)
	_owned_slot_buttons.clear()
	_stock_slot_buttons.clear()

	var owned := _get_sellable_item_ids()
	_owned_empty.visible = owned.is_empty()
	var first_btn: Button = null

	for item_id in owned:
		var count := Inventory.get_item_count(item_id)
		var selected := _selected_is_sell and _selected_id == item_id
		var slot := _build_item_slot(item_id, "x%d" % count, selected)
		var cid := item_id
		_owned_slot_buttons[cid] = slot
		slot.mouse_entered.connect(func() -> void: slot.grab_focus())
		slot.focus_entered.connect(func() -> void:
			if (not _selected_is_sell) or _selected_id != cid:
				_selected_id = cid
				_selected_is_sell = true
				_quantity = 1
				_update_trade_slot_visuals()
				_refresh_trade_detail()
		)
		slot.gui_input.connect(func(event: InputEvent) -> void:
			_handle_select_only_input(event, slot)
		)
		_owned_grid.add_child(slot)
		if first_btn == null:
			first_btn = slot

	for item_id in _stock_ids:
		var info := Inventory.get_item_info(item_id)
		var price := int(info.get("buy_price", 0))
		var selected := (not _selected_is_sell) and _selected_id == item_id
		var slot := _build_item_slot(item_id, "%dc" % price, selected)
		var cid := item_id
		_stock_slot_buttons[cid] = slot
		slot.mouse_entered.connect(func() -> void: slot.grab_focus())
		slot.focus_entered.connect(func() -> void:
			if _selected_is_sell or _selected_id != cid:
				_selected_id = cid
				_selected_is_sell = false
				_quantity = 1
				_update_trade_slot_visuals()
				_refresh_trade_detail()
		)
		slot.gui_input.connect(func(event: InputEvent) -> void:
			_handle_select_only_input(event, slot)
		)
		_stock_grid.add_child(slot)
		if first_btn == null:
			first_btn = slot

	if grab_default_focus:
		if first_btn != null:
			first_btn.grab_focus.call_deferred()
		else:
			_close_btn.grab_focus.call_deferred()


func _update_trade_slot_visuals() -> void:
	for key in _owned_slot_buttons.keys():
		var item_id := str(key)
		var btn := _owned_slot_buttons[key] as Button
		if btn == null:
			continue
		var is_sel := _selected_is_sell and _selected_id == item_id
		btn.add_theme_stylebox_override("normal", _make_slot_style(is_sel))
		btn.add_theme_stylebox_override("hover", _make_slot_style(is_sel))
	for key in _stock_slot_buttons.keys():
		var item_id := str(key)
		var btn := _stock_slot_buttons[key] as Button
		if btn == null:
			continue
		var is_sel := (not _selected_is_sell) and _selected_id == item_id
		btn.add_theme_stylebox_override("normal", _make_slot_style(is_sel))
		btn.add_theme_stylebox_override("hover", _make_slot_style(is_sel))


func _handle_select_only_input(event: InputEvent, btn: Button) -> void:
	if event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed:
		btn.grab_focus()
		btn.accept_event()
		return
	if event.is_action_pressed("ui_accept"):
		btn.accept_event()
		return
	if event is InputEventMouseButton:
		btn.accept_event()


func _build_item_slot(item_id: String, badge_text: String, selected: bool) -> Button:
	var slot := Button.new()
	slot.custom_minimum_size = Vector2(68, 68)
	slot.mouse_default_cursor_shape = Control.CURSOR_ARROW
	slot.add_theme_stylebox_override("normal", _make_slot_style(selected))
	slot.add_theme_stylebox_override("hover", _make_slot_style(selected))
	slot.add_theme_stylebox_override("pressed", _make_slot_style(selected))
	slot.add_theme_stylebox_override("focus", _make_slot_style(true))

	var info := Inventory.get_item_info(item_id)
	var icon_path := str(info.get("icon", ""))
	if not icon_path.is_empty() and ResourceLoader.exists(icon_path):
		var tex_rect := TextureRect.new()
		tex_rect.texture = load(icon_path)
		tex_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tex_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tex_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tex_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
		tex_rect.offset_left = 12
		tex_rect.offset_top = 8
		tex_rect.offset_right = -12
		tex_rect.offset_bottom = -20
		slot.add_child(tex_rect)

	var lbl := Label.new()
	lbl.text = badge_text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.add_theme_font_override("font", FONT_BOLD)
	lbl.add_theme_font_size_override("font_size", 11)
	lbl.add_theme_color_override("font_color", Color(0.95, 0.95, 0.95, 1))
	lbl.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	lbl.offset_left = 4
	lbl.offset_right = -6
	lbl.offset_top = -17
	lbl.offset_bottom = -2
	slot.add_child(lbl)
	return slot


func _get_max_qty() -> int:
	if _selected_id.is_empty():
		return 1
	if _selected_is_sell:
		return maxi(1, Inventory.get_item_count(_selected_id))
	var info := Inventory.get_item_info(_selected_id)
	var price := int(info.get("buy_price", 0))
	if price <= 0:
		return 1
	return clampi(Inventory.get_coins() / price, 1, 99)


func _refresh_trade_detail() -> void:
	# If currently selected owned item ran out, pick another gracefully.
	if _selected_is_sell and (not _selected_id.is_empty()) and Inventory.get_item_count(_selected_id) <= 0:
		var owned := _get_sellable_item_ids()
		if not owned.is_empty():
			_selected_id = owned[0]
			_selected_is_sell = true
		elif not _stock_ids.is_empty():
			_selected_id = _stock_ids[0]
			_selected_is_sell = false
		else:
			_selected_id = ""
		_quantity = 1

	if _selected_id.is_empty():
		_detail_icon.texture = null
		_detail_title.text = "No item selected"
		_detail_badge.text = ""
		_detail_desc.text = "Defeat creatures to gather Azyr bottles, or browse goods for sale."
		_trade_controls.visible = false
		return

	_trade_controls.visible = true
	var info := Inventory.get_item_info(_selected_id)
	var icon_path := str(info.get("icon", ""))
	_detail_icon.texture = load(icon_path) if (not icon_path.is_empty() and ResourceLoader.exists(icon_path)) else null
	_detail_title.text = str(info.get("name", _selected_id))
	_detail_desc.text = str(info.get("desc", ""))

	var max_qty := _get_max_qty()
	_quantity = clampi(_quantity, 1, max_qty)
	_qty_lbl.text = "%d" % _quantity

	if _selected_is_sell:
		var owned_count := Inventory.get_item_count(_selected_id)
		var unit_val := int(info.get("sell_value", 0))
		var total_val := _quantity * unit_val
		_detail_badge.text = "YOUR ITEM · OWNED x%d" % owned_count
		_unit_price_lbl.text = "Sell value: %d Silver Coin%s each" % [unit_val, "" if unit_val == 1 else "s"]
		_total_lbl.text = "+%dc" % total_val
		var can_sell := owned_count > 0 and unit_val > 0
		_minus_btn.disabled = (not can_sell) or _quantity <= 1
		_plus_btn.disabled = (not can_sell) or _quantity >= owned_count
		_trade_action_btn.disabled = not can_sell
		_trade_action_btn.text = "SELL %d (+%dc)" % [_quantity, total_val] if can_sell else "CANNOT SELL"
	else:
		var buy_price := int(info.get("buy_price", 0))
		var total_cost := _quantity * buy_price
		var coins := Inventory.get_coins()
		var can_buy := buy_price > 0 and coins >= total_cost
		_detail_badge.text = "FOR SALE · OWNED x%d" % Inventory.get_item_count(_selected_id)
		_unit_price_lbl.text = "Price: %d Silver Coin%s each" % [buy_price, "" if buy_price == 1 else "s"]
		_total_lbl.text = "-%dc" % total_cost
		_minus_btn.disabled = _quantity <= 1
		_plus_btn.disabled = buy_price <= 0 or (_quantity + 1) * buy_price > coins
		_trade_action_btn.disabled = not can_buy
		_trade_action_btn.text = ("BUY %d (-%dc)" % [_quantity, total_cost]) if can_buy else ("NEED %dc" % total_cost)


func _on_minus_pressed() -> void:
	if _mode != Mode.TRADE:
		return
	if _quantity > 1:
		_quantity -= 1
		_refresh_trade_detail()


func _on_plus_pressed() -> void:
	if _mode != Mode.TRADE or _selected_id.is_empty():
		return
	if _selected_is_sell:
		var owned_count := Inventory.get_item_count(_selected_id)
		if _quantity < owned_count:
			_quantity += 1
			_refresh_trade_detail()
	else:
		var info := Inventory.get_item_info(_selected_id)
		var buy_price := int(info.get("buy_price", 0))
		if buy_price > 0 and (_quantity + 1) * buy_price <= Inventory.get_coins():
			_quantity += 1
			_refresh_trade_detail()


func _on_trade_action_pressed() -> void:
	if _mode != Mode.TRADE or _selected_id.is_empty():
		return
	var info := Inventory.get_item_info(_selected_id)
	var item_name := str(info.get("name", _selected_id)).to_upper()
	if _selected_is_sell:
		var qty := _quantity
		var earned := Inventory.sell_item(_selected_id, qty)
		if earned > 0:
			toast_requested.emit("SOLD %d %s · +%d COINS" % [qty, item_name, earned])
			_quantity = 1
			_refresh()
	else:
		var buy_price := int(info.get("buy_price", 0))
		var qty := _quantity
		if Inventory.buy_item(_selected_id, qty, buy_price):
			toast_requested.emit("BOUGHT %d %s · -%d COINS" % [qty, item_name, qty * buy_price])
			_quantity = 1
			_refresh()


# ---------------------------------------------------------------------------
# Trainer (Skills)
# ---------------------------------------------------------------------------

func _refresh_skills_list(grab_default_focus: bool = false) -> void:
	_clear_children(_skills_list)
	_skill_row_buttons.clear()
	var skills := Achievements.get_all_skills()
	var first_btn: Button = null
	for skill in skills:
		var sid := str(skill.get("id", ""))
		var title := str(skill.get("title", sid))
		var cost := int(skill.get("coin_cost", 0))
		var learned := Achievements.has_skill(sid)
		var enabled := Achievements.is_skill_enabled(sid)
		var selected := (sid == _selected_id)

		var row_btn := Button.new()
		row_btn.custom_minimum_size = Vector2(0, 56)
		row_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row_btn.mouse_default_cursor_shape = Control.CURSOR_ARROW
		row_btn.add_theme_stylebox_override("normal", _make_row_style(selected))
		row_btn.add_theme_stylebox_override("hover", _make_row_style(selected))
		row_btn.add_theme_stylebox_override("pressed", _make_row_style(selected))
		row_btn.add_theme_stylebox_override("focus", _make_row_style(true))

		var status_text := ("ON" if enabled else "OFF") if learned else ("%dc" % cost)
		row_btn.add_theme_font_override("font", FONT_BOLD)
		row_btn.add_theme_font_size_override("font_size", 15)
		row_btn.add_theme_color_override("font_color", Color(1, 1, 1, 1) if (learned or selected) else Color(0.84, 0.84, 0.84, 1))
		row_btn.add_theme_color_override("font_hover_color", Color(1, 1, 1, 1) if (learned or selected) else Color(0.84, 0.84, 0.84, 1))
		row_btn.text = "%s" % title

		var tag := Label.new()
		tag.text = status_text
		tag.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		tag.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tag.add_theme_font_override("font", FONT_BOLD)
		tag.add_theme_font_size_override("font_size", 13)
		tag.add_theme_color_override("font_color", Color(1, 1, 1, 1) if enabled else Color(0.68, 0.68, 0.68, 1))
		tag.set_anchors_preset(Control.PRESET_RIGHT_WIDE)
		tag.offset_left = -80
		tag.offset_right = -14
		row_btn.add_child(tag)

		var desc_lbl := Label.new()
		desc_lbl.text = str(skill.get("description", ""))
		desc_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		desc_lbl.add_theme_font_override("font", FONT_REGULAR)
		desc_lbl.add_theme_font_size_override("font_size", 12)
		desc_lbl.add_theme_color_override("font_color", Color(0.62, 0.62, 0.62, 1))
		desc_lbl.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		desc_lbl.offset_left = 14
		desc_lbl.offset_right = -70
		desc_lbl.offset_top = -20
		desc_lbl.offset_bottom = -4
		row_btn.add_child(desc_lbl)

		var captured_id := sid
		_skill_row_buttons[captured_id] = row_btn
		row_btn.mouse_entered.connect(func() -> void: row_btn.grab_focus())
		row_btn.focus_entered.connect(func() -> void:
			if _selected_id != captured_id:
				_selected_id = captured_id
				_update_skill_row_visuals()
				_refresh_skill_detail()
		)
		row_btn.gui_input.connect(func(event: InputEvent) -> void:
			_handle_select_only_input(event, row_btn)
		)
		_skills_list.add_child(row_btn)
		if first_btn == null:
			first_btn = row_btn

	if grab_default_focus:
		if first_btn != null:
			first_btn.grab_focus.call_deferred()
		else:
			_close_btn.grab_focus.call_deferred()


func _update_skill_row_visuals() -> void:
	for key in _skill_row_buttons.keys():
		var sid := str(key)
		var btn := _skill_row_buttons[key] as Button
		if btn == null:
			continue
		var is_sel := (sid == _selected_id)
		var learned := Achievements.has_skill(sid)
		var text_col := Color(1, 1, 1, 1) if (learned or is_sel) else Color(0.84, 0.84, 0.84, 1)
		btn.add_theme_stylebox_override("normal", _make_row_style(is_sel))
		btn.add_theme_stylebox_override("hover", _make_row_style(is_sel))
		btn.add_theme_stylebox_override("pressed", _make_row_style(is_sel))
		btn.add_theme_color_override("font_color", text_col)
		btn.add_theme_color_override("font_hover_color", text_col)


func _refresh_skill_detail() -> void:
	if _selected_id.is_empty():
		_detail_title.text = "No skill selected"
		_detail_badge.text = ""
		_detail_desc.text = "Choose an art from the list to inspect its effect and cost."
		_skill_controls.visible = false
		return

	var skill := Achievements.get_entry(_selected_id)
	if skill.is_empty():
		_skill_controls.visible = false
		return

	_skill_controls.visible = true
	var learned := Achievements.has_skill(_selected_id)
	var enabled := Achievements.is_skill_enabled(_selected_id)
	var cost := int(skill.get("coin_cost", 0))
	_detail_title.text = str(skill.get("title", _selected_id))
	_detail_badge.text = ("LEARNED · ACTIVE" if enabled else "LEARNED · INACTIVE") if learned else ("UNLEARNED · %d COINS" % cost)
	_detail_desc.text = str(skill.get("description", ""))

	if learned:
		_skill_status_lbl.text = "Status: %s" % ("Active" if enabled else "Disabled")
		_skill_action_btn.disabled = false
		_skill_action_btn.text = "TURN OFF" if enabled else "TURN ON"
	else:
		var can_afford := Inventory.get_coins() >= cost
		_skill_status_lbl.text = "Cost: %d Silver Coin%s" % [cost, "" if cost == 1 else "s"]
		_skill_action_btn.disabled = not can_afford
		_skill_action_btn.text = ("LEARN (%dc)" % cost) if can_afford else ("NEED %dc" % cost)


func _on_skill_action_pressed() -> void:
	if _mode != Mode.TRAINER or _selected_id.is_empty():
		return
	var skill := Achievements.get_entry(_selected_id)
	var title := str(skill.get("title", _selected_id)).to_upper()
	if Achievements.has_skill(_selected_id):
		var now_on := Achievements.toggle_skill(_selected_id)
		toast_requested.emit("%s · %s" % [title, "ON" if now_on else "OFF"])
	else:
		var cost := int(skill.get("coin_cost", 0))
		if Inventory.spend_coins(cost):
			Achievements.learn_skill(_selected_id)
			toast_requested.emit("LEARNED · " + title)
		else:
			toast_requested.emit("NEED %d COINS" % cost)
	_refresh()


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------

func _make_slot_style(selected: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.18, 0.18, 0.18, 0.96) if selected else Color(0.06, 0.06, 0.06, 0.88)
	sb.border_width_left = 1
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 1
	sb.border_color = Color(1, 1, 1, 1) if selected else Color(0.45, 0.45, 0.45, 0.85)
	return sb


func _make_row_style(selected: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.18, 0.18, 0.18, 0.95) if selected else Color(0.1, 0.1, 0.1, 0.78)
	sb.border_width_left = 1
	sb.border_width_top = 1
	sb.border_width_right = 1
	sb.border_width_bottom = 1
	sb.border_color = Color(1, 1, 1, 1) if selected else Color(0.42, 0.42, 0.42, 0.72)
	sb.content_margin_left = 14.0
	sb.content_margin_top = 8.0
	sb.content_margin_right = 14.0
	sb.content_margin_bottom = 22.0
	return sb


func _get_sellable_item_ids() -> Array[String]:
	var out: Array[String] = []
	for id: String in Inventory.get_owned_item_ids():
		if id != "silver_coin":
			out.append(id)
	return out


func _clear_children(node: Node) -> void:
	for child in node.get_children():
		node.remove_child(child)
		child.queue_free()
