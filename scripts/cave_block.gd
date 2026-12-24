@tool
class_name CaveBlock
extends StaticBody2D
## Sculpted dark Limbo/Hollow Knight-style terrain built from 16x16 geometric shapes
## with NO outlines or borders.
##
## PLACEHOLDER ART: pure procedural geometric shapes in _draw().
## Swap with a real TileMapLayer (collision on layer 1: World) later if desired.
## Old flat TileBlock remains untouched in scripts/tile_block.gd for legacy rooms.

const TILE_SIZE := 16.0

## Very dark near-black body colors with tiny tonal shifts for subtle stone texture.
const BODY_COLOR := Color(0.032, 0.036, 0.042, 1.0)
const BODY_ALT_COLOR := Color(0.052, 0.058, 0.068, 1.0)
const CRUST_COLOR := Color(0.082, 0.092, 0.108, 1.0)
const RIM_HIGHLIGHT_COLOR := Color(0.24, 0.27, 0.31, 1.0)
const HANG_COLOR := Color(0.026, 0.030, 0.036, 1.0)

@export var size: Vector2 = Vector2(192.0, 48.0):
	set(value):
		size = value
		if is_inside_tree():
			_rebuild()
@export var one_way: bool = false:
	set(value):
		one_way = value
		if is_inside_tree():
			_rebuild()
## Adds a sculpted top lip and tiny stone/grass tufts along the walkable top edge.
@export var has_top_crust: bool = true:
	set(value):
		has_top_crust = value
		if is_inside_tree():
			queue_redraw()
## Adds jagged stepped underside chunks and short stalactites (great for floating platforms & ceilings).
@export var hanging_underside: bool = false:
	set(value):
		hanging_underside = value
		if is_inside_tree():
			queue_redraw()
## Adds stepped rock corners and hanging side edges so blocks don't look like plain bars.
@export var sculpted_sides: bool = true:
	set(value):
		sculpted_sides = value
		if is_inside_tree():
			queue_redraw()
## Extra vertical hang depth in pixels when hanging_underside is enabled.
@export_range(0.0, 160.0) var underside_depth: float = 38.0:
	set(value):
		underside_depth = value
		if is_inside_tree():
			queue_redraw()


func _ready() -> void:
	collision_layer = 1
	collision_mask = 0
	_rebuild()


func _rebuild() -> void:
	var shape_node := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if shape_node == null:
		shape_node = CollisionShape2D.new()
		shape_node.name = "CollisionShape2D"
		add_child(shape_node)
	var rect := RectangleShape2D.new()
	rect.size = size
	shape_node.shape = rect
	shape_node.position = size * 0.5
	shape_node.one_way_collision = one_way
	shape_node.one_way_collision_margin = 4.0 if one_way else 1.0
	queue_redraw()


func _hash(a: int, b: int) -> float:
	var seed_offset: int = int(round(position.x * 0.0625)) * 73 + int(round(position.y * 0.0625)) * 131
	var n: int = ((a + seed_offset) * 374761 + (b + seed_offset) * 668265) & 0x7fffffff
	n = ((n ^ (n >> 13)) * 127412) & 0x7fffffff
	n = (n ^ (n >> 16)) & 0x7fffffff
	return float(n % 1000) / 1000.0


func _draw() -> void:
	# PLACEHOLDER ART: 16x16 borderless dark geometric blocks + sculpted edges.
	var cols := maxi(1, int(round(size.x / TILE_SIZE)))
	var rows := maxi(1, int(round(size.y / TILE_SIZE)))

	# 1. Core 16x16 dark tile body (no outlines/borders).
	for row in range(rows):
		for col in range(cols):
			var h := _hash(col, row)
			var tile_color := BODY_COLOR
			if h > 0.72:
				tile_color = BODY_ALT_COLOR
			# Slightly round bottom corners visually when sculpted_sides + hanging_underside.
			if hanging_underside and row == rows - 1 and (col == 0 or col == cols - 1) and cols >= 4:
				var corner_x := float(col) * TILE_SIZE + (4.0 if col == 0 else 0.0)
				draw_rect(Rect2(corner_x, float(row) * TILE_SIZE, TILE_SIZE - 4.0, TILE_SIZE - 4.0), tile_color)
				continue
			draw_rect(Rect2(float(col) * TILE_SIZE, float(row) * TILE_SIZE, TILE_SIZE, TILE_SIZE), tile_color)

	# 2. Subtle sculpted vertical stone ribs inside tall blocks (walls/floors).
	if rows >= 3:
		for col in range(0, cols, 2):
			var h := _hash(col, 91)
			if h > 0.55:
				var rib_h: float = minf(size.y - TILE_SIZE, (1.0 + floorf(h * 3.0)) * TILE_SIZE)
				var rib_y := TILE_SIZE if has_top_crust else 0.0
				draw_rect(Rect2(float(col) * TILE_SIZE + 2.0, rib_y, 6.0, maxf(0.0, rib_h - rib_y)), BODY_ALT_COLOR)

	# 3. Sculpted top crust (Hollow Knight-style ground edge with faint top rim light).
	if has_top_crust:
		for col in range(cols):
			var h := _hash(col, 17)
			var x := float(col) * TILE_SIZE
			var crust_h: float = 4.0 + floorf(h * 5.0)
			var overhang_l := 2.0 if (col == 0 and sculpted_sides) else 0.0
			var overhang_r := 2.0 if (col == cols - 1 and sculpted_sides) else 0.0
			draw_rect(Rect2(x - overhang_l, 0.0, TILE_SIZE + overhang_l + overhang_r, crust_h), CRUST_COLOR)
			# Crisp 2px dim rim catches the player's soft light cleanly against the dark ground.
			draw_rect(Rect2(x - overhang_l, 0.0, TILE_SIZE + overhang_l + overhang_r, 2.0), RIM_HIGHLIGHT_COLOR)
			# Occasional tiny organic stone lip or blade tuft above edge (pure shape, no outline).
			if h > 0.62:
				var tx := x + 3.0 + _hash(col, 31) * 7.0
				var th := 3.0 + _hash(col, 43) * 6.0
				draw_colored_polygon(PackedVector2Array([
					Vector2(tx - 2.0, 0.5),
					Vector2(tx + 0.5, -th),
					Vector2(tx + 3.0, 0.5),
				]), CRUST_COLOR)

	# 4. Sculpted side bevels / rocky protrusions so walls aren't ruler-flat.
	if sculpted_sides and rows >= 2:
		for row in range(rows):
			var hl := _hash(row, 57)
			if hl > 0.45:
				var w: float = 4.0 + floorf(hl * 6.0)
				draw_colored_polygon(PackedVector2Array([
					Vector2(0.0, float(row) * TILE_SIZE),
					Vector2(-w, float(row) * TILE_SIZE + 5.0),
					Vector2(-w * 0.6, float(row + 1) * TILE_SIZE - 2.0),
					Vector2(0.0, float(row + 1) * TILE_SIZE),
				]), BODY_COLOR)
			var hr := _hash(row, 83)
			if hr > 0.45:
				var wr: float = 4.0 + floorf(hr * 6.0)
				draw_colored_polygon(PackedVector2Array([
					Vector2(size.x, float(row) * TILE_SIZE),
					Vector2(size.x + wr, float(row) * TILE_SIZE + 4.0),
					Vector2(size.x + wr * 0.6, float(row + 1) * TILE_SIZE - 3.0),
					Vector2(size.x, float(row + 1) * TILE_SIZE),
				]), BODY_COLOR)

	# 5. Hanging tapered rock underside & stalactites (floating platforms + cavern ceiling).
	if hanging_underside and underside_depth > 0.0:
		var base_y := size.y
		var edge_pad := 1 if cols >= 5 else 0
		for col in range(cols):
			var x := float(col) * TILE_SIZE
			var center_dist := absf(float(col) + 0.5 - float(cols) * 0.5) / maxf(float(cols) * 0.5, 1.0)
			var taper := clampf(1.0 - center_dist * 0.72, 0.25, 1.0)
			var h := _hash(col, 127)
			if col < edge_pad or col >= cols - edge_pad:
				taper *= 0.45
			var drop := underside_depth * taper * (0.45 + h * 0.85)
			if drop < 4.0:
				continue
			# Stepped dark rock chunk right under the 16x16 cell.
			var chunk_h := minf(drop * 0.55, 16.0)
			draw_rect(Rect2(x, base_y - 1.0, TILE_SIZE, chunk_h + 1.0), HANG_COLOR)
			# Tapered stone tooth/stalactite polygon.
			var tip_x := x + 4.0 + _hash(col, 149) * 8.0
			draw_colored_polygon(PackedVector2Array([
				Vector2(x, base_y + chunk_h - 1.0),
				Vector2(tip_x, base_y + drop),
				Vector2(x + TILE_SIZE, base_y + chunk_h - 1.0),
			]), HANG_COLOR)
