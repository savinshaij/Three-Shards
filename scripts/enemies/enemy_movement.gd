class_name EnemyMovement
extends Node
## Handles enemy movement physics: gravity, ground steering, wall/ledge/trap checks, jumping,
## flying steering, and knockback recovery.

@export var gravity: float = 1500.0
@export var max_fall_speed: float = 950.0
@export var ground_accel: float = 1400.0
@export var knockback_friction: float = 900.0
@export var jump_velocity: float = -420.0
@export var wall_probe_distance: float = 20.0
@export var ledge_probe_forward: float = 18.0
@export var ledge_probe_depth: float = 42.0
@export var trap_probe_distance: float = 28.0
@export var world_collision_mask: int = 1


## Moves a ground enemy along X while applying gravity and optional wall/ledge/trap avoidance.
## Returns a dictionary: {"blocked_wall": bool, "blocked_ledge": bool, "blocked_trap": bool}.
func step_ground(
	body: CharacterBody2D,
	desired_dir: float,
	speed: float,
	delta: float,
	avoid_ledges: bool = true,
	avoid_traps: bool = true
) -> Dictionary:
	var info := {"blocked_wall": false, "blocked_ledge": false, "blocked_trap": false}
	var dir := signf(desired_dir) if absf(desired_dir) > 0.05 else 0.0

	if dir != 0.0:
		if has_wall_ahead(body, dir, wall_probe_distance):
			info["blocked_wall"] = true
			dir = 0.0
		elif avoid_traps and has_trap_ahead(body, dir, trap_probe_distance):
			info["blocked_trap"] = true
			dir = 0.0
		elif avoid_ledges and body.is_on_floor() and not has_floor_ahead(body, dir):
			info["blocked_ledge"] = true
			dir = 0.0

	body.velocity.x = move_toward(body.velocity.x, dir * speed, ground_accel * delta)
	apply_gravity(body, delta)
	body.move_and_slide()
	return info


## Applies gravity and clamps fall speed.
func apply_gravity(body: CharacterBody2D, delta: float) -> void:
	if body.is_on_floor():
		if body.velocity.y > 0.0:
			body.velocity.y = 0.0
	else:
		body.velocity.y = minf(body.velocity.y + gravity * delta, max_fall_speed)


## Applies damped horizontal knockback during hurt states.
func step_hurt_ground(body: CharacterBody2D, delta: float) -> void:
	body.velocity.x = move_toward(body.velocity.x, 0.0, knockback_friction * delta)
	apply_gravity(body, delta)
	body.move_and_slide()


## Moves a flying enemy smoothly toward a target velocity without colliding into walls.
func step_fly(body: CharacterBody2D, target_velocity: Vector2, accel: float, delta: float) -> void:
	body.velocity = body.velocity.move_toward(target_velocity, accel * delta)
	body.move_and_slide()


func step_hurt_fly(body: CharacterBody2D, delta: float) -> void:
	body.velocity = body.velocity.move_toward(Vector2.ZERO, knockback_friction * 0.7 * delta)
	body.move_and_slide()


func try_jump(body: CharacterBody2D, forward_dir: float, horizontal_speed: float, custom_jump_vel: float = 0.0) -> bool:
	if not body.is_on_floor():
		return false
	if has_ceiling_above(body, 28.0):
		return false
	body.velocity.y = custom_jump_vel if custom_jump_vel < 0.0 else jump_velocity
	if absf(forward_dir) > 0.05:
		body.velocity.x = signf(forward_dir) * horizontal_speed
	return true


func apply_knockback(body: CharacterBody2D, source_position: Vector2, force: Vector2) -> void:
	var knock_dir := signf(body.global_position.x - source_position.x)
	if is_zero_approx(knock_dir):
		knock_dir = 1.0
	body.velocity = Vector2(knock_dir * force.x, force.y)


## Checks whether a solid wall sits directly ahead at body height.
func has_wall_ahead(body: CharacterBody2D, dir: float, dist: float = 20.0) -> bool:
	if is_zero_approx(dir) or not body.is_inside_tree():
		return false
	var space := body.get_world_2d().direct_space_state
	var d := signf(dir)
	var foot_offset := _get_body_half_height(body)
	var from_low := body.global_position + Vector2(0.0, foot_offset - 8.0)
	var from_mid := body.global_position + Vector2(0.0, -4.0)
	var q1 := PhysicsRayQueryParameters2D.create(from_low, from_low + Vector2(d * dist, 0.0), world_collision_mask)
	var q2 := PhysicsRayQueryParameters2D.create(from_mid, from_mid + Vector2(d * dist, 0.0), world_collision_mask)
	return not space.intersect_ray(q1).is_empty() or not space.intersect_ray(q2).is_empty()


## Checks whether there is a jumpable low wall (blocked at feet, clear higher up).
func can_jump_wall_ahead(body: CharacterBody2D, dir: float, dist: float = 26.0, clearance_height: float = 52.0) -> bool:
	if is_zero_approx(dir) or not body.is_inside_tree():
		return false
	if not has_wall_ahead(body, dir, dist):
		return false
	var space := body.get_world_2d().direct_space_state
	var d := signf(dir)
	var foot_y := body.global_position.y + _get_body_half_height(body)
	var high_from := Vector2(body.global_position.x, foot_y - clearance_height)
	var q := PhysicsRayQueryParameters2D.create(high_from, high_from + Vector2(d * (dist + 10.0), 0.0), world_collision_mask)
	return space.intersect_ray(q).is_empty() and not has_ceiling_above(body, 36.0)


func has_floor_ahead(body: CharacterBody2D, dir: float) -> bool:
	if is_zero_approx(dir) or not body.is_inside_tree():
		return true
	var space := body.get_world_2d().direct_space_state
	var d := signf(dir)
	var foot_y := body.global_position.y + _get_body_half_height(body)
	var from := Vector2(body.global_position.x + d * ledge_probe_forward, foot_y - 6.0)
	var to := from + Vector2(0.0, ledge_probe_depth)
	var q := PhysicsRayQueryParameters2D.create(from, to, world_collision_mask)
	return not space.intersect_ray(q).is_empty()


func has_ceiling_above(body: CharacterBody2D, check_height: float = 28.0) -> bool:
	if not body.is_inside_tree():
		return false
	var space := body.get_world_2d().direct_space_state
	var top_y := body.global_position.y - _get_body_half_height(body)
	var from := Vector2(body.global_position.x, top_y)
	var q := PhysicsRayQueryParameters2D.create(from, from + Vector2(0.0, -check_height), world_collision_mask)
	return not space.intersect_ray(q).is_empty()


## Checks if a Trap node sits directly ahead along the floor using cached grid cells.
func has_trap_ahead(body: CharacterBody2D, dir: float, dist: float = 28.0) -> bool:
	if is_zero_approx(dir) or not EnemyPathing.has_room_tilemap():
		return false
	var d := signf(dir)
	var foot_y := body.global_position.y + _get_body_half_height(body) - 4.0
	var p1 := Vector2(body.global_position.x + d * 14.0, foot_y)
	var p2 := Vector2(body.global_position.x + d * dist, foot_y)
	return EnemyPathing.is_point_near_trap(p1) or EnemyPathing.is_point_near_trap(p2)


## Returns true if there is clear space across a small trap patch to jump over it.
func is_trap_jumpable(body: CharacterBody2D, dir: float, max_jump_span: float = 80.0) -> bool:
	if not EnemyPathing.has_room_tilemap() or has_ceiling_above(body, 40.0):
		return false
	var d := signf(dir)
	var foot_y := body.global_position.y + _get_body_half_height(body) - 4.0
	var land_pos := Vector2(body.global_position.x + d * max_jump_span, foot_y)
	return not EnemyPathing.is_point_near_trap(land_pos)


func _get_body_half_height(body: CharacterBody2D) -> float:
	var col := body.get_node_or_null("CollisionShape2D") as CollisionShape2D
	if col != null and col.shape is RectangleShape2D:
		return (col.shape as RectangleShape2D).size.y * 0.5 + col.position.y
	if col != null and col.shape is CapsuleShape2D:
		return (col.shape as CapsuleShape2D).height * 0.5 + col.position.y
	if col != null and col.shape is CircleShape2D:
		return (col.shape as CircleShape2D).radius + col.position.y
	return 16.0
