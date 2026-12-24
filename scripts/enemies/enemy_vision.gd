class_name EnemyVision
extends Node
## Handles line-of-sight and vision cone checks for an enemy.
## Uses physics raycasts against Layer 1 (World), so it works with TileMapLayer and solid blocks.

@export var vision_range: float = 280.0
@export var peripheral_range: float = 72.0
@export_range(10.0, 360.0) var vision_angle_deg: float = 150.0
@export var eye_offset: Vector2 = Vector2(0.0, -14.0)
@export var memory_duration: float = 3.0
@export var world_collision_mask: int = 1

var sees_player: bool = false
var has_memory: bool = false
var last_known_position: Vector2 = Vector2.ZERO
var memory_timer: float = 0.0
var alert_position: Vector2 = Vector2.ZERO
var alert_timer: float = 0.0


func update_vision(delta: float, body: Node2D, facing: int, target: Node2D) -> void:
	memory_timer = maxf(memory_timer - delta, 0.0)
	alert_timer = maxf(alert_timer - delta, 0.0)
	if memory_timer <= 0.0:
		has_memory = false

	sees_player = false
	if target == null or not is_instance_valid(target):
		return

	if can_see_target(body, facing, target):
		sees_player = true
		has_memory = true
		last_known_position = target.global_position
		memory_timer = memory_duration


func can_see_target(body: Node2D, facing: int, target: Node2D) -> bool:
	if body == null or target == null or not is_instance_valid(target):
		return false

	var origin := body.global_position + eye_offset
	var target_pos := target.global_position + Vector2(0.0, -8.0)
	var to_target := target_pos - origin
	var dist := to_target.length()
	if dist > vision_range:
		return false

	# Close-range peripheral awareness still requires line of sight so walls always block vision.
	var in_cone := dist <= peripheral_range
	if not in_cone:
		var look_dir := Vector2(float(facing if facing != 0 else 1), 0.0)
		var half_angle := deg_to_rad(vision_angle_deg * 0.5)
		var angle := look_dir.angle_to(to_target)
		in_cone = absf(angle) <= half_angle

	if not in_cone:
		return false

	return has_line_of_sight(body, origin, target_pos)


func has_line_of_sight(body: Node2D, from_pos: Vector2, to_pos: Vector2) -> bool:
	if body == null or not body.is_inside_tree():
		return false
	var world := body.get_world_2d()
	if world == null:
		return false
	var query := PhysicsRayQueryParameters2D.create(from_pos, to_pos, world_collision_mask)
	query.collide_with_areas = false
	query.collide_with_bodies = true
	var result := world.direct_space_state.intersect_ray(query)
	return result.is_empty()


## Receives an alert call from another enemy (does not grant true line of sight).
func alert_to(position: Vector2, duration: float = 4.0) -> void:
	alert_position = position
	alert_timer = maxf(alert_timer, duration)
	if not sees_player:
		last_known_position = position
		has_memory = true
		memory_timer = maxf(memory_timer, duration)


func clear_memory() -> void:
	sees_player = false
	has_memory = false
	memory_timer = 0.0
	alert_timer = 0.0
