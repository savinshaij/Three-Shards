@tool
class_name TileBlock
extends StaticBody2D
## Solid block of 32x32 tiles with automatic collision.
## Place the node at the top-left corner of the block and set size in pixels (multiples of 32).
## Set one_way = true to make a platform the player can jump through from below.
##
## PLACEHOLDER ART: dark gray squares drawn in _draw(). There are no texture files yet.
## REPLACE WITH TILES: delete the TileBlock nodes in a room and paint the same area with a
## TileMapLayer that has collision on layer 1 (World). Put your tileset in res://assets/art/tiles/.

const TILE_SIZE := 16.0
const TILE_GAP := 0
const TILE_COLOR := Color(0.053, 0.054, 0.055, 1.0)
const TILE_EDGE_COLOR := Color(0.053, 0.054, 0.055, 1.0)

@export var size: Vector2 = Vector2(128.0, 32.0):
	set(value):
		size = value
		if is_inside_tree():
			_rebuild()
@export var one_way: bool = false:
	set(value):
		one_way = value
		if is_inside_tree():
			_rebuild()


func _ready() -> void:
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


func _draw() -> void:
	# PLACEHOLDER ART: one dark gray square per tile. No textures are used.
	var columns := maxi(1, int(round(size.x / TILE_SIZE)))
	var rows := maxi(1, int(round(size.y / TILE_SIZE)))
	var inset := TILE_GAP * 0.5
	var tile_side := TILE_SIZE - TILE_GAP
	for row in range(rows):
		for column in range(columns):
			var rect := Rect2(
				column * TILE_SIZE + inset,
				row * TILE_SIZE + inset,
				tile_side,
				tile_side
			)
			draw_rect(rect, TILE_COLOR)
			draw_rect(rect, TILE_EDGE_COLOR, false, 1.0)
