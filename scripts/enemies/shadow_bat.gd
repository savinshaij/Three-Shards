class_name ShadowBat
extends EnemyBase
## Shadow Bat: hides asleep on cavern ceilings, wakes up for a telegraphed dive ambush,
## screeches to alert nearby enemies, and returns to its roost if it loses the player.

# --- Skill Switches (set any switch to false to turn off that power) ---
## Hangs asleep on the ceiling until the player comes close below, then ambushes.
@export var skill_ceiling_ambush: bool = true
## Hovers briefly as a telegraph, then dives diagonally at the player's locked spot.
@export var skill_dive_attack: bool = true
## Follows up at close range with a wing-lash strike using Bat-Attack2.
@export var skill_bite_flurry: bool = true
## Screeches when waking up from ambush to alert nearby enemies.
@export var skill_screech_call: bool = true
## Flies back up to its ceiling roost and hides again when it loses the player.
@export var skill_return_roost: bool = true

@export_group("Bat Tuning")
@export var ambush_trigger_radius: float = 210.0
@export var dive_windup: float = 0.36
@export var dive_speed: float = 310.0
@export var dive_duration: float = 0.42
@export var dive_cooldown: float = 2.4

enum BatAction { SLEEPING, WAKING, ACTIVE, DIVE_WINDUP, DIVING, FLURRY, RETURNING }

var _action: int = BatAction.SLEEPING
var _action_timer: float = 0.0
var _dive_cooldown_timer: float = 0.0
var _dive_dir: Vector2 = Vector2.DOWN
var _hit_dealt: bool = false
var _hover_phase: float = 0.0


func _on_enemy_ready() -> void:
	enemy_name = "Shadow Bat"
	is_flying = true
	sprite_faces_left = true # Bat art naturally faces LEFT
	attack_damage = 1
	_hover_phase = randf() * TAU
	if skill_ceiling_ambush:
		_action = BatAction.SLEEPING
		play_anim("sleep")
	else:
		_action = BatAction.ACTIVE
		play_anim("fly")


func _on_ally_alert_received(_target_pos: Vector2) -> void:
	if _action == BatAction.SLEEPING:
		_wake_up(false)


func _on_damaged(_source_position: Vector2) -> void:
	if _action == BatAction.SLEEPING or _action == BatAction.WAKING:
		_action = BatAction.ACTIVE
	elif _action == BatAction.DIVE_WINDUP or _action == BatAction.DIVING:
		_action = BatAction.ACTIVE


func _process_ai(delta: float) -> void:
	_hover_phase += delta * 3.4
	_dive_cooldown_timer = maxf(_dive_cooldown_timer - delta, 0.0)
	_action_timer = maxf(_action_timer - delta, 0.0)

	match _action:
		BatAction.SLEEPING:
			velocity = Vector2.ZERO
			play_anim("sleep")
			if player_ref != null and is_instance_valid(player_ref):
				var d := global_position.distance_to(player_ref.global_position)
				var below := player_ref.global_position.y > global_position.y - 16.0
				if d <= ambush_trigger_radius and below:
					if vision == null or vision.has_line_of_sight(self, global_position, player_ref.global_position):
						_wake_up(true)
			return

		BatAction.WAKING:
			velocity = Vector2.ZERO
			if _action_timer <= 0.0:
				_action = BatAction.ACTIVE
				play_anim("fly")
			return

		BatAction.DIVE_WINDUP:
			movement.step_fly(self, Vector2(0.0, -32.0), 420.0, delta)
			if _action_timer <= 0.0:
				_action = BatAction.DIVING
				_action_timer = dive_duration
				_hit_dealt = false
				force_play_anim("attack1")
			return

		BatAction.DIVING:
			movement.step_fly(self, _dive_dir * dive_speed, 1200.0, delta)
			if not _hit_dealt and damage_player_in_circle(global_position, 24.0, attack_damage):
				_hit_dealt = true
			if _action_timer <= 0.0 or is_on_wall() or is_on_floor() or is_on_ceiling():
				_action = BatAction.ACTIVE
				_dive_cooldown_timer = dive_cooldown
				play_anim("fly")
			return

		BatAction.FLURRY:
			movement.step_fly(self, Vector2(float(facing) * 60.0, 0.0), 300.0, delta)
			if not _hit_dealt and damage_player_in_circle(global_position + Vector2(float(facing) * 16.0, 0.0), 26.0, attack_damage):
				_hit_dealt = true
			if _action_timer <= 0.0:
				_action = BatAction.ACTIVE
				_attack_cooldown_timer = attack_cooldown
				play_anim("fly")
			return

		BatAction.RETURNING:
			var wp := pathing.get_next_waypoint(room_ref, global_position, spawn_position, delta)
			var to_roost := wp - global_position
			if vision != null and vision.sees_player:
				_action = BatAction.ACTIVE
				return
			if global_position.distance_to(spawn_position) <= 14.0:
				global_position = spawn_position
				velocity = Vector2.ZERO
				if skill_ceiling_ambush:
					_action = BatAction.SLEEPING
					play_anim("sleep")
				else:
					_action = BatAction.ACTIVE
					play_anim("fly")
				return
			movement.step_fly(self, to_roost.normalized() * move_speed, 460.0, delta)
			if absf(to_roost.x) > 4.0:
				facing = 1 if to_roost.x > 0.0 else -1
			play_anim("fly")
			return

	# ACTIVE flying chase / hover patrol
	var sees := vision != null and vision.sees_player and player_ref != null
	if sees:
		var to_player := player_ref.global_position - global_position
		var dist := to_player.length()
		facing = 1 if to_player.x >= 0.0 else -1

		if skill_bite_flurry and _attack_cooldown_timer <= 0.0 and dist <= attack_range:
			_action = BatAction.FLURRY
			_action_timer = 0.34
			_hit_dealt = false
			force_play_anim("attack2")
			return

		if skill_dive_attack and _dive_cooldown_timer <= 0.0 and dist > 68.0 and dist < 210.0:
			_action = BatAction.DIVE_WINDUP
			_action_timer = dive_windup
			_dive_dir = to_player.normalized()
			force_play_anim("run")
			return

		var target := player_ref.global_position + Vector2(0.0, -34.0 + sin(_hover_phase) * 14.0)
		var wp := pathing.get_next_waypoint(room_ref, global_position, target, delta)
		var desired := (wp - global_position).normalized() * chase_speed
		movement.step_fly(self, desired, 520.0, delta)
		play_anim("run")
		return

	if vision != null and vision.has_memory:
		if global_position.distance_to(vision.last_known_position) > 26.0:
			var wp := pathing.get_next_waypoint(room_ref, global_position, vision.last_known_position, delta)
			var dir := (wp - global_position).normalized()
			if absf(dir.x) > 0.05:
				facing = 1 if dir.x > 0.0 else -1
			movement.step_fly(self, dir * chase_speed * 0.85, 420.0, delta)
			play_anim("fly")
		else:
			vision.clear_memory()
		return

	if skill_return_roost and global_position.distance_to(spawn_position) > 18.0:
		_action = BatAction.RETURNING
		return

	# Gentle hovering idle near roost when ceiling ambush is off.
	var orbit_target := spawn_position + Vector2(sin(_hover_phase * 0.45) * 42.0, cos(_hover_phase * 0.7) * 12.0)
	var offset := orbit_target - global_position
	movement.step_fly(self, offset.limit_length(move_speed * 0.65), 240.0, delta)
	if absf(velocity.x) > 4.0:
		facing = 1 if velocity.x > 0.0 else -1
	play_anim("fly")


func _wake_up(can_screech: bool) -> void:
	_action = BatAction.WAKING
	_action_timer = 0.42
	force_play_anim("wakeup")
	if can_screech and skill_screech_call:
		var alert_pos := player_ref.global_position if player_ref != null else global_position
		call_nearby_allies(alert_pos)


func _get_ambient_tint() -> Color:
	if _action == BatAction.DIVE_WINDUP:
		return Color(1.6, 0.8, 0.7, 1.0)
	return Color.WHITE


func _draw_enemy_telegraph() -> void:
	if _action == BatAction.DIVE_WINDUP:
		draw_line(Vector2.ZERO, _dive_dir * 42.0, Color(1.0, 0.35, 0.3, 0.75), 2.0)
