class_name DemonSwordsman
extends EnemyBase
## Demon Swordsman: disciplined guard with a telegraphed charge stab, leaping slam attack,
## ledge jumping, and rally cry to summon nearby allies.

# --- Skill Switches (set any switch to false to turn off that power) ---
## Walks a steady patrol route while guarding its area, avoiding ledges and traps.
@export var skill_patrol_route: bool = true
## Winds up and dashes forward with a piercing charge stab (2 damage).
@export var skill_charge_stab: bool = true
## Leaps up and slams down onto the player or hops onto ledges/over traps (2 damage).
@export var skill_leap_attack: bool = true
## Shouts a rally cry when spotting the player to call nearby allies.
@export var skill_rally_call: bool = true

@export_group("Swordsman Tuning")
@export var stab_windup: float = 0.44
@export var stab_dash_duration: float = 0.24
@export var stab_dash_speed: float = 320.0
@export var leap_range_min: float = 90.0
@export var leap_range_max: float = 210.0
@export var leap_cooldown: float = 3.2
@export var leap_windup: float = 0.36
@export var leap_speed_x: float = 250.0
@export var leap_jump_velocity: float = -430.0
@export var leap_slam_damage: int = 2

enum SwordAction { NONE, STAB_WINDUP, STAB_DASH, STAB_RECOVER, LEAP_WINDUP, LEAP_AIR, LEAP_SLAM }

var _action: int = SwordAction.NONE
var _action_timer: float = 0.0
var _leap_cooldown_timer: float = 0.0
var _hit_dealt: bool = false


func _on_enemy_ready() -> void:
	enemy_name = "Demon Swordsman"
	is_flying = false
	sprite_faces_left = false
	attack_damage = 2


func _on_player_spotted() -> void:
	super._on_player_spotted()
	if skill_rally_call:
		call_nearby_allies(player_ref.global_position if player_ref != null else global_position)


func _on_damaged(_source_position: Vector2) -> void:
	if _action == SwordAction.STAB_WINDUP or _action == SwordAction.LEAP_WINDUP:
		_action = SwordAction.NONE
		_action_timer = 0.0


func _process_ai(delta: float) -> void:
	_leap_cooldown_timer = maxf(_leap_cooldown_timer - delta, 0.0)

	if _action != SwordAction.NONE:
		_process_action(delta)
		return

	var sees := vision != null and vision.sees_player and player_ref != null
	if sees:
		var dist := distance_to_player()
		var dy := absf(player_ref.global_position.y - global_position.y)

		if skill_charge_stab and _attack_cooldown_timer <= 0.0 and dist <= attack_range and dy < 44.0:
			_start_stab(player_ref.global_position)
			return

		if skill_leap_attack and is_on_floor() and _leap_cooldown_timer <= 0.0 and dist >= leap_range_min and dist <= leap_range_max and dy < 110.0:
			_start_leap(player_ref.global_position)
			return

		_move_toward_point(player_ref.global_position, chase_speed, delta)
		return

	if vision != null and vision.has_memory:
		if global_position.distance_to(vision.last_known_position) > 22.0:
			_move_toward_point(vision.last_known_position, chase_speed * 0.9, delta)
		else:
			vision.clear_memory()
			_do_patrol_or_idle(delta)
		return

	_do_patrol_or_idle(delta)


func _move_toward_point(target_pos: Vector2, speed: float, delta: float) -> void:
	state = State.CHASE
	var wp := pathing.get_next_waypoint(room_ref, global_position, target_pos, delta)
	var dx := wp.x - global_position.x
	var move_dir := signf(dx) if absf(dx) > 6.0 else signf(target_pos.x - global_position.x)
	if is_zero_approx(move_dir):
		move_dir = float(facing)
	facing = 1 if move_dir >= 0.0 else -1

	var res := movement.step_ground(self, move_dir, speed, delta, true, true)
	if skill_leap_attack and is_on_floor():
		if res["blocked_wall"] and movement.can_jump_wall_ahead(self, move_dir, 26.0, 58.0):
			movement.try_jump(self, move_dir, speed * 1.1, leap_jump_velocity)
			play_anim("jump")
		elif res["blocked_trap"] and movement.is_trap_jumpable(self, move_dir, 82.0):
			movement.try_jump(self, move_dir, leap_speed_x, leap_jump_velocity * 0.92)
			play_anim("jump")

	if not is_on_floor():
		play_anim("jump" if velocity.y < 0.0 else "fall")
	elif absf(velocity.x) > 10.0:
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
	play_anim("run" if is_on_floor() else "fall")


func _start_stab(target_pos: Vector2) -> void:
	state = State.ATTACK
	_action = SwordAction.STAB_WINDUP
	_action_timer = stab_windup
	_hit_dealt = false
	facing = 1 if target_pos.x >= global_position.x else -1
	force_play_anim("charge_stab")


func _start_leap(target_pos: Vector2) -> void:
	state = State.ATTACK
	_action = SwordAction.LEAP_WINDUP
	_action_timer = leap_windup
	_leap_cooldown_timer = leap_cooldown
	_hit_dealt = false
	facing = 1 if target_pos.x >= global_position.x else -1
	force_play_anim("prepare_leap")


func _process_action(delta: float) -> void:
	_action_timer = maxf(_action_timer - delta, 0.0)

	match _action:
		SwordAction.STAB_WINDUP:
			movement.step_ground(self, 0.0, 0.0, delta, true, true)
			if _action_timer <= 0.0:
				_action = SwordAction.STAB_DASH
				_action_timer = stab_dash_duration
		SwordAction.STAB_DASH:
			var res := movement.step_ground(self, float(facing), stab_dash_speed, delta, true, true)
			if not _hit_dealt:
				var hit_center := global_position + Vector2(float(facing) * 32.0, -10.0)
				if damage_player_in_box(hit_center, Vector2(32.0, 22.0), attack_damage):
					_hit_dealt = true
			if res["blocked_wall"] or res["blocked_trap"] or _action_timer <= 0.0:
				_action = SwordAction.STAB_RECOVER
				_action_timer = 0.35
				_attack_cooldown_timer = attack_cooldown
		SwordAction.STAB_RECOVER:
			movement.step_ground(self, 0.0, 0.0, delta, true, true)
			play_anim("idle")
			if _action_timer <= 0.0:
				_action = SwordAction.NONE
		SwordAction.LEAP_WINDUP:
			movement.step_ground(self, 0.0, 0.0, delta, true, true)
			if _action_timer <= 0.0:
				if movement.try_jump(self, float(facing), leap_speed_x, leap_jump_velocity):
					_action = SwordAction.LEAP_AIR
					_action_timer = 1.1
					force_play_anim("attack_leap")
				else:
					_action = SwordAction.NONE
		SwordAction.LEAP_AIR:
			movement.apply_gravity(self, delta)
			move_and_slide()
			if is_on_floor() or _action_timer <= 0.0:
				_action = SwordAction.LEAP_SLAM
				_action_timer = 0.38
				_hit_dealt = false
				force_play_anim("attack_landed")
		SwordAction.LEAP_SLAM:
			movement.step_ground(self, 0.0, 0.0, delta, true, true)
			if not _hit_dealt:
				var slam_center := global_position + Vector2(float(facing) * 18.0, -6.0)
				if damage_player_in_box(slam_center, Vector2(44.0, 26.0), leap_slam_damage):
					_hit_dealt = true
			if _action_timer <= 0.0:
				_action = SwordAction.NONE
				_attack_cooldown_timer = attack_cooldown


func _get_ambient_tint() -> Color:
	if _action == SwordAction.STAB_WINDUP or _action == SwordAction.LEAP_WINDUP:
		return Color(1.6, 0.72, 0.6, 1.0)
	return Color.WHITE


func _draw_enemy_telegraph() -> void:
	if _action == SwordAction.STAB_WINDUP:
		draw_line(Vector2(0, -14), Vector2(float(facing) * 44.0, -14), Color(1.0, 0.25, 0.25, 0.8), 2.5)
	elif _action == SwordAction.LEAP_WINDUP:
		draw_arc(Vector2(0, -14), 18.0, -PI, 0.0, 14, Color(1.0, 0.45, 0.2, 0.8), 2.0)
