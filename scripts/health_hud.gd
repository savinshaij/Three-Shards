class_name HealthHud
extends Control
## Monochrome Three Shreds health HUD: diamond crest + carved white/charcoal shard vessels
## plus an explicit tabular HP readout (matches the approved web preview).

const FONT_REG := preload("res://assets/fonts/Lekton/Lekton-Regular.ttf")
const FLASH_TIME := 0.22
const SHARD_COUNT_GAP := 30.0

var _health: Health
var _flash_left: float = 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	queue_redraw()


func bind_health(new_health: Health) -> void:
	if new_health == null:
		return
	if _health != null and is_instance_valid(_health):
		if _health.health_changed.is_connected(_on_health_changed):
			_health.health_changed.disconnect(_on_health_changed)
		if _health.damaged.is_connected(_on_damaged):
			_health.damaged.disconnect(_on_damaged)
	_health = new_health
	_health.health_changed.connect(_on_health_changed)
	_health.damaged.connect(_on_damaged)
	_on_health_changed(_health.current, _health.max_health)


func _process(delta: float) -> void:
	if _flash_left <= 0.0:
		return
	_flash_left = maxf(_flash_left - delta, 0.0)
	queue_redraw()


func _on_health_changed(_current: int, _maximum: int) -> void:
	queue_redraw()


func _on_damaged(_amount: int) -> void:
	_flash_left = FLASH_TIME
	queue_redraw()


func _draw() -> void:
	if _health == null:
		return

	var shake_x := 0.0
	if _flash_left > 0.0:
		shake_x = sin(_flash_left * 70.0) * 4.0

	var base := Vector2(shake_x, 0.0)

	# Diamond crest anchor
	var crest_center := base + Vector2(16.0, 18.0)
	var outer_d := PackedVector2Array([
		crest_center + Vector2(0, -15),
		crest_center + Vector2(14, 0),
		crest_center + Vector2(0, 15),
		crest_center + Vector2(-14, 0),
	])
	var inner_d := PackedVector2Array([
		crest_center + Vector2(0, -8),
		crest_center + Vector2(7.5, 0),
		crest_center + Vector2(0, 8),
		crest_center + Vector2(-7.5, 0),
	])
	draw_colored_polygon(outer_d, Color(0.08, 0.08, 0.08, 1.0))
	draw_polyline(outer_d + PackedVector2Array([outer_d[0]]), Color.WHITE if _health.current > 0 else Color(0.35, 0.35, 0.35, 1.0), 2.0)
	draw_colored_polygon(inner_d, Color.WHITE if _health.current > 0 else Color(0.18, 0.18, 0.18, 1.0))

	# Shard vessels
	var start_x := 46.0
	for i in range(_health.max_health):
		var filled := i < _health.current
		var critical := filled and _health.current == 1
		var cx := base.x + start_x + float(i) * SHARD_COUNT_GAP + 10.0
		var cy := base.y + 14.0

		var shell := PackedVector2Array([
			Vector2(cx, cy - 13.0),
			Vector2(cx + 9.0, cy - 7.0),
			Vector2(cx + 7.5, cy + 8.0),
			Vector2(cx, cy + 13.0),
			Vector2(cx - 7.5, cy + 8.0),
			Vector2(cx - 9.0, cy - 7.0),
		])
		var inner := PackedVector2Array([
			Vector2(cx, cy - 10.0),
			Vector2(cx + 6.5, cy - 5.2),
			Vector2(cx + 5.4, cy + 6.0),
			Vector2(cx, cy + 10.0),
			Vector2(cx - 5.4, cy + 6.0),
			Vector2(cx - 6.5, cy - 5.2),
		])
		draw_colored_polygon(shell, Color(0.08, 0.08, 0.08, 1.0))
		var border_col := Color.WHITE if filled else Color(0.30, 0.30, 0.30, 1.0)
		draw_polyline(shell + PackedVector2Array([shell[0]]), border_col, 1.5)

		var fill_col := Color(0.125, 0.125, 0.125, 1.0) # #202020 empty
		if filled:
			fill_col = Color(0.76, 0.76, 0.76, 1.0) if critical else Color.WHITE
			if _flash_left > 0.0:
				fill_col = Color.WHITE
		draw_colored_polygon(inner, fill_col)

		if filled and _flash_left <= 0.0:
			var lower := PackedVector2Array([
				Vector2(cx, cy + 0.5),
				Vector2(cx + 5.4, cy + 5.0),
				Vector2(cx, cy + 9.8),
				Vector2(cx - 5.4, cy + 5.0),
			])
			draw_colored_polygon(lower, Color(0.55, 0.55, 0.55, 0.75) if critical else Color(0.82, 0.82, 0.82, 0.7))

	# Explicit numeric status text
	var status := "FALLEN"
	if _health.current == 1:
		status = "CRITICAL"
	elif _health.current > 1:
		status = "ALIVE"
	var label_text := "%d/%d  ·  %s" % [_health.current, _health.max_health, status]
	draw_string(FONT_REG, base + Vector2(start_x + 1.0, 44.0), label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.78, 0.78, 0.78, 1.0))
