@tool
class_name Trap
extends Area2D
## Floor spikes. Place the node at floor level and set width_tiles.
## The node has no physical collision: it hurts both the player and enemies.
##
## ART: uses res://assets/art/tiles/trap16x16.png tiled horizontally by width_tiles.
## Swap the texture path below if you replace the spike art later.

const SPIKE_TEXTURE := preload("res://assets/art/tiles/trap16x16.png")
const TILE_SIZE := 16.0
const HAZARD_HEIGHT := 12.0

@export_range(1, 24) var width_tiles: int = 2:
	set(value):
		width_tiles = value
		if is_inside_tree():
			_refresh()
			queue_redraw()
@export var damage: int = 1
@export var enemy_hit_interval: float = 0.55
@export var flip_v: bool = false:
	set(value):
		flip_v = value
		if is_inside_tree():
			_refresh()
			queue_redraw()

@onready var _shape_node: CollisionShape2D = $CollisionShape2D

var _enemy_hit_cooldowns: Dictionary = {}


func _ready() -> void:
	_refresh()
	queue_redraw()


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint():
		return
	if not _enemy_hit_cooldowns.is_empty():
		var expired: Array = []
		for body_id in _enemy_hit_cooldowns.keys():
			var remaining := float(_enemy_hit_cooldowns[body_id]) - delta
			if remaining <= 0.0:
				expired.append(body_id)
			else:
				_enemy_hit_cooldowns[body_id] = remaining
		for body_id in expired:
			_enemy_hit_cooldowns.erase(body_id)

	var offset_y := HAZARD_HEIGHT * 0.5 if flip_v else -HAZARD_HEIGHT * 0.5
	var center := global_position + Vector2(width_tiles * TILE_SIZE * 0.5, offset_y)
	for body in get_overlapping_bodies():
		if body is Player:
			(body as Player).take_damage(damage, center)
		elif body.has_method("take_damage"):
			var body_id := body.get_instance_id()
			if not _enemy_hit_cooldowns.has(body_id):
				body.take_damage(damage, center)
				_enemy_hit_cooldowns[body_id] = enemy_hit_interval


func _refresh() -> void:
	# Editor preview needs only the drawing. The collision shape is created in game.
	if Engine.is_editor_hint() or _shape_node == null:
		return
	collision_layer = 0
	collision_mask = 6
	monitorable = false
	var rect := RectangleShape2D.new()
	rect.size = Vector2(maxf(8.0, width_tiles * TILE_SIZE - 4.0), HAZARD_HEIGHT)
	_shape_node.shape = rect
	var offset_y := HAZARD_HEIGHT * 0.5 if flip_v else -HAZARD_HEIGHT * 0.5
	_shape_node.position = Vector2(width_tiles * TILE_SIZE * 0.5, offset_y)


func _draw() -> void:
	for i in range(width_tiles):
		var y := 0.0 if flip_v else -TILE_SIZE
		var rect := Rect2(float(i) * TILE_SIZE, y, TILE_SIZE, TILE_SIZE)
		if flip_v:
			rect.size.y = -TILE_SIZE
			rect.position.y = TILE_SIZE
		draw_texture_rect(SPIKE_TEXTURE, rect, false)
