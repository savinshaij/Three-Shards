class_name VoidEye
extends EnemyBase
## Void Eye: aerial ranged sentinel that patrols open caverns, fires dodgeable dark bolts,
## retreats when rushed, swoops if cornered, and calls allies when spotting the player.

const BOLT_SCENE := preload("res://scenes/enemies/void_bolt.tscn")

# --- Skill Switches (set any switch to false to turn off that power) ---
## Hover-patrols smoothly back and forth through open cavern space avoiding walls.
@export var skill_patrol_route: bool = true
## Fires a glowing dark projectile bolt toward the player (1 damage, dodgeable).
@export var skill_ranged_bolt: bool = true
## Backs away and floats higher when the player gets too close.
@export var skill_keep_distance: bool = true
## Lunges with a melee bash if cornered close to the player.
@export var skill_swoop_bash: bool = true
## Sends an alert call to wake and draw nearby enemies when spotting the player.
@export var skill_alert_call: bool = true

@export_group("Void Eye Tuning")
@export var preferred_min_distance: float = 120.0
@export var preferred_max_distance: float = 290.0
@export var bolt_speed: float = 215.0
@export var bolt_windup: float = 0.45
@export var bolt_cooldown: float = 2.1
@export var bash_windup: float = 0.32
@export var bash_duration: float = 0.28
@export var bash_speed: float = 260.0

enum EyeAction { NONE, BOLT_WINDUP, BOLT_RECOVER, BASH_WINDUP, BASH_LUNGE }

var _action: int = EyeAction.NONE
var _action_timer: float = 0.0
var _bolt_cooldown_timer: float = 0.0
var _aim_dir: Vector2 = Vector2.RIGHT
var _bob_phase: float = 0.0
var _bash_dealt: bool = false


func _on_enemy_ready() -> void:
	enemy_name = "Void Eye"
	is_flying = true
	sprite_faces_left = false
	attack_damage = 1
	_bob_phase = randf() * TAU


func _on_player_spotted() -> void:
	super._on_player_spotted()
	if skill_alert_call:
		call_nearby_allies(player_ref.global_position if player_ref != null else global_position)


func _on_damaged(_source_position: Vector2) -> void:
	_action = EyeAction.NONE
	_action_timer = 0.0


func _process_ai(delta: float) -> void:
	_bob_phase += delta * 2.6
	_bolt_cooldown_timer = maxf(_bolt_cooldown_timer - delta, 0.0)
	_action_timer = maxf(_action_timer - delta, 0.0)

	if _action != EyeAction.NONE:
		_process_action(delta)
		return

	var sees := vision != null and vision.sees_player and player_ref != null
	if sees:
		var to_player := player_ref.global_position - global_position
		var dist := to_player.length()
		facing = 1 if to_player.x >= 0.0 else -1

		# Cornered melee swoop
		if skill_swoop_bash and _attack_cooldown_timer <= 0.0 and dist <= attack_range:
			_action = EyeAction.BASH_WINDUP
			_action_timer = bash_windup
			_aim_dir = to_player.normalized()
			_bash_dealt = false
			force_play_anim("attack")
			return

		# Ranged bolt attack
		if skill_ranged_bolt and _bolt_cooldown_timer <= 0.0 and dist >= preferred_min_distance * 0.7 and dist <= preferred_max_distance:
			_action = EyeAction.BOLT_WINDUP
			_action_timer = bolt_windup
			_aim_dir = to_player.normalized()
			_bolt_cooldown_timer = bolt_cooldown
			force_play_anim("spit")
			return

		# Kiting / spacing behavior
		var target_vel := Vector2(0.0, sin(_bob_phase) * 26.0)
		if skill_keep_distance and dist < preferred_min_distance:
			var retreat := (-to_player.normalized() + Vector2(0.0, -0.45)).normalized()
			target_vel = retreat * chase_speed
		elif dist > preferred_max_distance * 0.85:
			var wp := pathing.get_next_waypoint(room_ref, global_position, player_ref.global_position + Vector2(0.0, -48.0), delta)
			target_vel = (wp - global_position).normalized() * chase_speed
		movement.step_fly(self, target_vel, 440.0, delta)
		play_anim("fly")
		return

	if vision != null and vision.has_memory:
		if global_position.distance_to(vision.last_known_position) > 28.0:
			var wp := pathing.get_next_waypoint(room_ref, global_position, vision.last_known_position + Vector2(0.0, -32.0), delta)
			var dir := (wp - global_position).normalized()
			if absf(dir.x) > 0.05:
				facing = 1 if dir.x > 0.0 else -1
			movement.step_fly(self, dir * chase_speed * 0.85, 360.0, delta)
			play_anim("fly")
		else:
			vision.clear_memory()
			_do_patrol_or_idle(delta)
		return

	_do_patrol_or_idle(delta)


func _do_patrol_or_idle(delta: float) -> void:
	if not skill_patrol_route:
		var bob := Vector2(0.0, sin(_bob_phase) * 16.0)
		movement.step_fly(self, bob, 200.0, delta)
		play_anim("fly")
		return

	var target := spawn_position + Vector2(patrol_dir * patrol_distance, sin(_bob_phase) * 18.0)
	var to_t := target - global_position
	if to_t.length() < 16.0 or is_on_wall():
		patrol_dir = -patrol_dir
	facing = 1 if patrol_dir >= 0.0 else -1
	var wp := pathing.get_next_waypoint(room_ref, global_position, spawn_position + Vector2(patrol_dir * patrol_distance, 0.0), delta)
	var dir := (wp - global_position).normalized()
	movement.step_fly(self, Vector2(dir.x * move_speed, dir.y * move_speed + sin(_bob_phase) * 14.0), 280.0, delta)
	play_anim("fly")


func _process_action(delta: float) -> void:
	match _action:
		EyeAction.BOLT_WINDUP:
			movement.step_fly(self, Vector2.ZERO, 400.0, delta)
			if _action_timer <= 0.0:
				_fire_bolt()
				_action = EyeAction.BOLT_RECOVER
				_action_timer = 0.25
		EyeAction.BOLT_RECOVER:
			movement.step_fly(self, Vector2(0.0, sin(_bob_phase) * 14.0), 220.0, delta)
			if _action_timer <= 0.0:
				_action = EyeAction.NONE
				play_anim("fly")
		EyeAction.BASH_WINDUP:
			movement.step_fly(self, -_aim_dir * 35.0, 400.0, delta)
			if _action_timer <= 0.0:
				_action = EyeAction.BASH_LUNGE
				_action_timer = bash_duration
		EyeAction.BASH_LUNGE:
			movement.step_fly(self, _aim_dir * bash_speed, 900.0, delta)
			if not _bash_dealt and damage_player_in_circle(global_position, 26.0, attack_damage):
				_bash_dealt = true
			if _action_timer <= 0.0 or is_on_wall():
				_action = EyeAction.NONE
				_attack_cooldown_timer = attack_cooldown
				play_anim("fly")


func _fire_bolt() -> void:
	if room_ref == null:
		return
	var bolt := BOLT_SCENE.instantiate() as EnemyProjectile
	if bolt == null:
		return
	room_ref.add_child(bolt)
	bolt.global_position = global_position + _aim_dir * 18.0
	bolt.launch(_aim_dir, bolt_speed, attack_damage)


func _get_ambient_tint() -> Color:
	if _action == EyeAction.BOLT_WINDUP:
		return Color(1.4, 0.75, 1.75, 1.0)
	if _action == EyeAction.BASH_WINDUP:
		return Color(1.6, 0.75, 0.6, 1.0)
	return Color.WHITE


func _draw_enemy_telegraph() -> void:
	if _action == EyeAction.BOLT_WINDUP:
		draw_circle(_aim_dir * 18.0, 4.5 + sin(Time.get_ticks_msec() * 0.02) * 1.5, Color(0.95, 0.35, 1.0, 0.85))
	elif _action == EyeAction.BASH_WINDUP:
		draw_line(Vector2.ZERO, _aim_dir * 38.0, Color(1.0, 0.35, 0.25, 0.75), 2.0)
