class_name DemonHound
extends EnemyBase
## Demon Hound: tracks the player by scent around walls, leaps gaps/traps, howls for backup,
## and strikes with a telegraphed biting lunge.

# --- Skill Switches (set any switch to false to turn off that power) ---
## Follows the player's fading scent trail and attacks even without line of sight.
@export var skill_scent_tracking: bool = true
## Crouches and leaps over traps/gaps or pounces toward the player.
@export var skill_pounce_jump: bool = true
## Howls when spotting the player to alert nearby enemies.
@export var skill_howl_alert: bool = true
## Performs a telegraphed high-speed biting lunge attack.
@export var skill_bite_lunge: bool = true
## Walks a patrol route avoiding walls, ledges, and traps when no target is known.
@export var skill_patrol_route: bool = true

@export_group("Hound Tuning")
@export var bite_windup: float = 0.34
@export var bite_active_duration: float = 0.22
@export var bite_lunge_speed: float = 310.0
@export var pounce_range_min: float = 95.0
@export var pounce_range_max: float = 195.0
@export var pounce_cooldown: float = 2.6
@export var pounce_windup: float = 0.28
@export var pounce_speed_x: float = 285.0
@export var pounce_jump_velocity: float = -390.0

enum HoundAction { NONE, BITE_WINDUP, BITE_LUNGE, BITE_RECOVER, POUNCE_WINDUP, POUNCE_AIR }

var _action: int = HoundAction.NONE
var _action_timer: float = 0.0
var _pounce_cooldown_timer: float = 0.0
var _bite_dealt_damage: bool = false
var _scent_pulse_timer: float = 0.0


func _on_enemy_ready() -> void:
	enemy_name = "Demon Hound"
	is_flying = false
	sprite_faces_left = false
	if patrol_dir == 0.0:
		patrol_dir = 1.0


func _on_player_spotted() -> void:
	super._on_player_spotted()
	if skill_howl_alert:
		call_nearby_allies(player_ref.global_position if player_ref != null else global_position)


func _on_damaged(_source_position: Vector2) -> void:
	_action = HoundAction.NONE
	_action_timer = 0.0


func _process_ai(delta: float) -> void:
	_pounce_cooldown_timer = maxf(_pounce_cooldown_timer - delta, 0.0)
	_scent_pulse_timer = maxf(_scent_pulse_timer - delta, 0.0)

	if _action != HoundAction.NONE:
		_process_action(delta)
		return

	var sees := vision != null and vision.sees_player and player_ref != null
	var has_mem := vision != null and vision.has_memory
	var has_scent := skill_scent_tracking and scent != null and scent.is_tracking_scent

	# Priority 1: Direct sight (chase, pounce, bite)
	if sees:
		_chase_target(player_ref.global_position, delta, true)
		return

	# Priority 2: Scent tracking — hunts around walls and attacks even without sight!
	if has_scent:
		_scent_pulse_timer = 0.25
		_chase_target(scent.current_scent_point, delta, false)
		return

	# Priority 3: Last seen / ally alert memory
	if has_mem:
		if global_position.distance_to(vision.last_known_position) > 22.0:
			_chase_target(vision.last_known_position, delta, false)
		else:
			vision.clear_memory()
			_do_patrol_or_idle(delta)
		return

	# Priority 4: Patrol route
	_do_patrol_or_idle(delta)


func _chase_target(target_pos: Vector2, delta: float, direct_sight: bool) -> void:
	state = State.CHASE
	var dist := global_position.distance_to(target_pos)
	var player_dist := distance_to_player()

	# Close-range bite works on sight OR when tracking right onto the player by scent!
	var can_bite_by_scent := skill_scent_tracking and player_ref != null and player_dist <= attack_range + 6.0 and absf(player_ref.global_position.y - global_position.y) < 38.0
	if skill_bite_lunge and _attack_cooldown_timer <= 0.0 and player_ref != null and ((direct_sight and player_dist <= attack_range) or can_bite_by_scent):
		_start_bite(player_ref.global_position)
		return

	# Pounce leap at mid-range when player is visible.
	if skill_pounce_jump and direct_sight and is_on_floor() and _pounce_cooldown_timer <= 0.0:
		if player_dist >= pounce_range_min and player_dist <= pounce_range_max and absf(player_ref.global_position.y - global_position.y) < 90.0:
			_start_pounce(player_ref.global_position)
			return

	# Path around walls and traps toward the target point.
	var waypoint := pathing.get_next_waypoint(room_ref, global_position, target_pos, delta)
	var dx := waypoint.x - global_position.x
	var move_dir := signf(dx) if absf(dx) > 6.0 else signf(target_pos.x - global_position.x)
	if is_zero_approx(move_dir):
		move_dir = float(facing)
	facing = 1 if move_dir >= 0.0 else -1

	var res := movement.step_ground(self, move_dir, chase_speed, delta, not skill_pounce_jump, true)

	# Jump over a low wall or small trap patch if pounce is enabled.
	if skill_pounce_jump and is_on_floor():
		if res["blocked_wall"] and movement.can_jump_wall_ahead(self, move_dir, 28.0, 56.0):
			movement.try_jump(self, move_dir, chase_speed * 1.15, pounce_jump_velocity)
			play_anim("jump")
		elif res["blocked_trap"] and movement.is_trap_jumpable(self, move_dir, 78.0):
			movement.try_jump(self, move_dir, pounce_speed_x * 0.9, pounce_jump_velocity * 0.92)
			play_anim("jump")
		elif waypoint.y < global_position.y - 26.0 and absf(dx) < 52.0:
			movement.try_jump(self, move_dir, chase_speed, pounce_jump_velocity)
			play_anim("jump")

	if not is_on_floor():
		play_anim("jump" if velocity.y < 0.0 else "fall")
	elif absf(velocity.x) > 12.0:
		play_anim("run")
	else:
		play_anim("idle")


func _do_patrol_or_idle(delta: float) -> void:
	if not skill_patrol_route:
		state = State.IDLE
		movement.step_ground(self, 0.0, 0.0, delta, true, true)
		play_anim("idle")
		return

	state = State.PATROL
	var res := movement.step_ground(self, patrol_dir, move_speed, delta, true, true)
	if res["blocked_wall"] or res["blocked_ledge"] or res["blocked_trap"]:
		patrol_dir = -patrol_dir
	elif global_position.x >= spawn_position.x + patrol_distance:
		patrol_dir = -1.0
	elif global_position.x <= spawn_position.x - patrol_distance:
		patrol_dir = 1.0

	facing = 1 if patrol_dir >= 0.0 else -1
	if not is_on_floor():
		play_anim("fall")
	else:
		play_anim("run")


func _start_bite(target_pos: Vector2) -> void:
	state = State.ATTACK
	_action = HoundAction.BITE_WINDUP
	_action_timer = bite_windup
	_bite_dealt_damage = false
	facing = 1 if target_pos.x >= global_position.x else -1
	force_play_anim("prepare_jump")


func _start_pounce(target_pos: Vector2) -> void:
	state = State.ATTACK
	_action = HoundAction.POUNCE_WINDUP
	_action_timer = pounce_windup
	_pounce_cooldown_timer = pounce_cooldown
	facing = 1 if target_pos.x >= global_position.x else -1
	force_play_anim("prepare_jump")


func _process_action(delta: float) -> void:
	_action_timer = maxf(_action_timer - delta, 0.0)

	match _action:
		HoundAction.BITE_WINDUP:
			movement.step_ground(self, 0.0, 0.0, delta, true, true)
			if _action_timer <= 0.0:
				_action = HoundAction.BITE_LUNGE
				_action_timer = bite_active_duration
				force_play_anim("bite")
		HoundAction.BITE_LUNGE:
			var res := movement.step_ground(self, float(facing), bite_lunge_speed, delta, true, true)
			if not _bite_dealt_damage:
				var hit_center := global_position + Vector2(float(facing) * 26.0, -6.0)
				if damage_player_in_box(hit_center, Vector2(28.0, 20.0), attack_damage):
					_bite_dealt_damage = true
			if res["blocked_wall"] or _action_timer <= 0.0:
				_action = HoundAction.BITE_RECOVER
				_action_timer = 0.28
				_attack_cooldown_timer = attack_cooldown
		HoundAction.BITE_RECOVER:
			movement.step_ground(self, 0.0, 0.0, delta, true, true)
			play_anim("idle")
			if _action_timer <= 0.0:
				_action = HoundAction.NONE
		HoundAction.POUNCE_WINDUP:
			movement.step_ground(self, 0.0, 0.0, delta, true, true)
			if _action_timer <= 0.0:
				if movement.try_jump(self, float(facing), pounce_speed_x, pounce_jump_velocity):
					_action = HoundAction.POUNCE_AIR
					_action_timer = 0.85
					play_anim("jump")
				else:
					_action = HoundAction.NONE
		HoundAction.POUNCE_AIR:
			movement.apply_gravity(self, delta)
			move_and_slide()
			play_anim("jump" if velocity.y < 0.0 else "fall")
			if damage_player_in_circle(global_position + Vector2(float(facing) * 14.0, -4.0), 26.0, attack_damage):
				_action = HoundAction.BITE_RECOVER
				_action_timer = 0.3
				_attack_cooldown_timer = attack_cooldown
				return
			if is_on_floor() or _action_timer <= 0.0:
				_action = HoundAction.BITE_RECOVER
				_action_timer = 0.22
				play_anim("recover")


func _get_ambient_tint() -> Color:
	if _action == HoundAction.BITE_WINDUP or _action == HoundAction.POUNCE_WINDUP:
		return Color(1.55, 0.85, 0.65, 1.0)
	if _scent_pulse_timer > 0.0 and not (vision != null and vision.sees_player):
		return Color(1.15, 0.92, 1.25, 1.0)
	return Color.WHITE


func _draw_enemy_telegraph() -> void:
	if _action == HoundAction.BITE_WINDUP:
		draw_line(Vector2(0, -10), Vector2(float(facing) * 34.0, -10), Color(1.0, 0.35, 0.2, 0.75), 2.0)
	elif _scent_pulse_timer > 0.0 and not (vision != null and vision.sees_player):
		# Soft purple nose-ring hint while actively following the player's scent trail.
		var r := 8.0 + sin(Time.get_ticks_msec() * 0.012) * 3.0
		draw_arc(Vector2(float(facing) * 12.0, -18.0), r, 0.0, TAU, 16, Color(0.75, 0.45, 1.0, 0.65), 1.5)
