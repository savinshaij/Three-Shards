class_name GoblinRaider
extends EnemyBase
## Goblin Raider: trap-savvy skirmisher that patrols platforms, throws arcing bombs,
## slashes up close, backsteps when rushed, and calls nearby allies for help.

const BOMB_SCENE := preload("res://scenes/enemies/goblin_bomb.tscn")

# --- Skill Switches (set any switch to false to turn off that power) ---
## Patrols platforms cautiously while avoiding spike traps and cliff edges.
@export var skill_patrol_route: bool = true
## Throws an arcing bomb with a fuse telegraph that explodes for 2 damage.
@export var skill_throw_bomb: bool = true
## Swings a close-range melee slash (1 damage) if the player rushes in.
@export var skill_melee_slash: bool = true
## Hops backward to keep distance when the player closes in.
@export var skill_evade_hop: bool = true
## Alerts nearby allies the moment it spots the player.
@export var skill_call_for_help: bool = true

@export_group("Goblin Tuning")
@export var bomb_range_min: float = 95.0
@export var bomb_range_max: float = 310.0
@export var bomb_cooldown: float = 2.6
@export var bomb_windup: float = 0.42
@export var melee_windup: float = 0.30
@export var evade_distance: float = 82.0
@export var evade_cooldown: float = 2.2

enum GoblinAction { NONE, BOMB_WINDUP, BOMB_RECOVER, MELEE_WINDUP, MELEE_ACTIVE, MELEE_RECOVER }

var _action: int = GoblinAction.NONE
var _action_timer: float = 0.0
var _bomb_cooldown_timer: float = 0.0
var _evade_cooldown_timer: float = 0.0
var _bomb_thrown: bool = false
var _slash_dealt: bool = false


func _on_enemy_ready() -> void:
	enemy_name = "Goblin Raider"
	is_flying = false
	sprite_faces_left = false
	attack_damage = 1


func _on_player_spotted() -> void:
	super._on_player_spotted()
	if skill_call_for_help:
		call_nearby_allies(player_ref.global_position if player_ref != null else global_position)


func _on_damaged(_source_position: Vector2) -> void:
	_action = GoblinAction.NONE
	_action_timer = 0.0


func _process_ai(delta: float) -> void:
	_bomb_cooldown_timer = maxf(_bomb_cooldown_timer - delta, 0.0)
	_evade_cooldown_timer = maxf(_evade_cooldown_timer - delta, 0.0)

	if _action != GoblinAction.NONE:
		_process_action(delta)
		return

	var sees := vision != null and vision.sees_player and player_ref != null
	if sees:
		var dist := distance_to_player()
		var to_player := player_ref.global_position - global_position
		facing = 1 if to_player.x >= 0.0 else -1

		# Evade hop backward if the player gets too close and we have safe ground behind us.
		if skill_evade_hop and is_on_floor() and _evade_cooldown_timer <= 0.0 and dist < evade_distance and _attack_cooldown_timer > 0.2:
			var back_dir := -float(facing)
			if not movement.has_wall_ahead(self, back_dir, 26.0) and movement.has_floor_ahead(self, back_dir) and not movement.has_trap_ahead(self, back_dir, 30.0):
				_evade_cooldown_timer = evade_cooldown
				movement.try_jump(self, back_dir, 175.0, -250.0)
				play_anim("run")
				return

		# Close-range melee slash
		if skill_melee_slash and _attack_cooldown_timer <= 0.0 and dist <= attack_range and absf(to_player.y) < 42.0:
			_start_melee()
			return

		# Mid/long-range bomb throw
		if skill_throw_bomb and _bomb_cooldown_timer <= 0.0 and dist >= bomb_range_min and dist <= bomb_range_max:
			_start_bomb_throw()
			return

		# Reposition carefully using pathing while avoiding traps & cliffs.
		if dist < bomb_range_min * 0.8:
			var back_res := movement.step_ground(self, -float(facing), move_speed * 0.9, delta, true, true)
			play_anim("run" if absf(velocity.x) > 10.0 and not back_res["blocked_ledge"] else "idle")
		else:
			var wp := pathing.get_next_waypoint(room_ref, global_position, player_ref.global_position, delta)
			var dir := signf(wp.x - global_position.x)
			movement.step_ground(self, dir, chase_speed, delta, true, true)
			play_anim("run" if absf(velocity.x) > 10.0 else "idle")
		return

	if vision != null and vision.has_memory:
		if global_position.distance_to(vision.last_known_position) > 26.0:
			var wp := pathing.get_next_waypoint(room_ref, global_position, vision.last_known_position, delta)
			var dir := signf(wp.x - global_position.x)
			if not is_zero_approx(dir):
				facing = 1 if dir > 0.0 else -1
			movement.step_ground(self, dir, chase_speed * 0.85, delta, true, true)
			play_anim("run" if absf(velocity.x) > 10.0 else "idle")
		else:
			vision.clear_memory()
			_do_patrol_or_idle(delta)
		return

	_do_patrol_or_idle(delta)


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
	play_anim("run" if is_on_floor() else "idle")


func _start_bomb_throw() -> void:
	state = State.ATTACK
	_action = GoblinAction.BOMB_WINDUP
	_action_timer = bomb_windup
	_bomb_thrown = false
	_bomb_cooldown_timer = bomb_cooldown
	force_play_anim("throw")


func _start_melee() -> void:
	state = State.ATTACK
	_action = GoblinAction.MELEE_WINDUP
	_action_timer = melee_windup
	_slash_dealt = false
	force_play_anim("attack")


func _process_action(delta: float) -> void:
	_action_timer = maxf(_action_timer - delta, 0.0)
	movement.step_ground(self, 0.0, 0.0, delta, true, true)

	match _action:
		GoblinAction.BOMB_WINDUP:
			if _action_timer <= 0.0:
				if not _bomb_thrown:
					_spawn_bomb()
					_bomb_thrown = true
				_action = GoblinAction.BOMB_RECOVER
				_action_timer = 0.42
		GoblinAction.BOMB_RECOVER:
			if _action_timer <= 0.0:
				_action = GoblinAction.NONE
				play_anim("idle")
		GoblinAction.MELEE_WINDUP:
			if _action_timer <= 0.0:
				_action = GoblinAction.MELEE_ACTIVE
				_action_timer = 0.16
		GoblinAction.MELEE_ACTIVE:
			if not _slash_dealt:
				var hit_center := global_position + Vector2(float(facing) * 28.0, -8.0)
				if damage_player_in_box(hit_center, Vector2(28.0, 24.0), attack_damage):
					_slash_dealt = true
			if _action_timer <= 0.0:
				_action = GoblinAction.MELEE_RECOVER
				_action_timer = 0.28
				_attack_cooldown_timer = attack_cooldown
		GoblinAction.MELEE_RECOVER:
			play_anim("idle")
			if _action_timer <= 0.0:
				_action = GoblinAction.NONE


func _spawn_bomb() -> void:
	if player_ref == null or not is_instance_valid(player_ref) or room_ref == null:
		return
	var bomb := BOMB_SCENE.instantiate() as GoblinBomb
	if bomb == null:
		return
	var spawn_pos := global_position + Vector2(float(facing) * 14.0, -20.0)
	room_ref.add_child(bomb)
	bomb.global_position = spawn_pos

	# Solve a clean lob trajectory toward the player's current spot.
	var dx := player_ref.global_position.x - spawn_pos.x
	var dy := player_ref.global_position.y - spawn_pos.y
	var flight_time := clampf(absf(dx) / 230.0, 0.48, 0.95)
	var vx := dx / flight_time
	var vy := (dy - 0.5 * bomb.gravity * flight_time * flight_time) / flight_time
	vx = clampf(vx, -320.0, 320.0)
	vy = clampf(vy, -440.0, -140.0)
	bomb.launch(Vector2(vx, vy))


func _get_ambient_tint() -> Color:
	if _action == GoblinAction.BOMB_WINDUP:
		return Color(1.5, 1.15, 0.6, 1.0)
	if _action == GoblinAction.MELEE_WINDUP:
		return Color(1.55, 0.78, 0.65, 1.0)
	return Color.WHITE
