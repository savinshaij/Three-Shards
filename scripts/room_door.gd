@tool
class_name RoomDoor
extends Area2D
## Exit trigger at the end of a room. Place the node at the top-left of its trigger area.
## - target_room: scene to load when touched.
## - target_spawn: spawn id in the next room.
## - is_finish: true shows the "template complete" screen instead of loading a room.
##
## PLACEHOLDER ART: a dark gray frame with an orange bar, drawn in _draw().
## Replace _draw() with a sprite or animation. Art folder: res://assets/art/doors/.

signal exit_requested(target_room: String, target_spawn: String, is_finish: bool)

const FRAME_COLOR := Color(0.21, 0.23, 0.28, 1.0)
const ACCENT_COLOR := Color(0.887, 0.871, 0.788, 1.0)

@export_file("*.tscn") var target_room: String = ""
@export var target_spawn: String = "start"
@export var is_finish: bool = false:
	set(value):
		is_finish = value
		if is_inside_tree():
			queue_redraw()
@export var door_size: Vector2 = Vector2(96.0, 96.0):
	set(value):
		door_size = value
		if is_inside_tree():
			_refresh_shape()
			queue_redraw()

var _cooldown: float = 0.0
var _trigger_enabled: bool = true


func _ready() -> void:
	_refresh_shape()
	queue_redraw()


## The room turns triggers on after a few physics frames. This lets the physics server
## forget the player's old position after a room change or respawn.
func set_trigger_enabled(enabled: bool) -> void:
	_trigger_enabled = enabled


func _physics_process(delta: float) -> void:
	if Engine.is_editor_hint() or not _trigger_enabled:
		return
	if _cooldown > 0.0:
		_cooldown -= delta
		return
	for body in get_overlapping_bodies():
		if body is Player:
			_cooldown = 0.75
			exit_requested.emit(target_room, target_spawn, is_finish)
			# Do not fire again while this room is still on screen during the fade.
			set_trigger_enabled(false)
			return


func _refresh_shape() -> void:
	# Editor preview needs only the drawing. The trigger shape is created in game.
	if Engine.is_editor_hint():
		return
	collision_layer = 0
	collision_mask = 2
	monitorable = false
	var shape_node := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if shape_node == null:
		shape_node = CollisionShape2D.new()
		shape_node.name = "CollisionShape2D"
		add_child(shape_node)
	var rect := RectangleShape2D.new()
	rect.size = door_size
	shape_node.shape = rect
	shape_node.position = door_size * 0.5


func _draw() -> void:
	# PLACEHOLDER ART: the frame sits on the right edge; the orange bar marks the exit.
	if door_size.x <= 0.0 or door_size.y <= 0.0:
		return
	var frame_width := minf(36.0, door_size.x)
	draw_rect(Rect2(door_size.x - frame_width, 0.0, frame_width, door_size.y), FRAME_COLOR)
	var bar_height := maxf(door_size.y - 40.0, 12.0)
	draw_rect(Rect2(door_size.x - frame_width + 10.0, 16.0, 12.0, bar_height), ACCENT_COLOR)
