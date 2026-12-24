class_name Player
extends CharacterBody2D
## Player controller: run, variable-height jump, dash, forward slash attack, and damage.
##
## ANIMATIONS: wired to $AnimatedSprite2D using Tommy (res://assets/art/char/tommy/Seeker_Void_*.png).
## Swap or tweak frames inside scenes/player.tscn (SpriteFrames):
## - idle: 24f (30x30) | run/dash: 10f (30x30) | jump: JumpFall 0..12 | fall: JumpFall 13..27
## - attack: 8f (90x50) | hurt: 9f (55x80) | death: 20f (40x50)
## Old placeholder Visual/Body is kept hidden inside scenes/player.tscn.

signal died

const OLD_PLAYER_FRAMES := preload("res://scenes/player_old_frames.tres")

# Per-animation local offsets so every Tommy sheet (different frame sizes) shares
# the exact same body center and foot line on the floor (y = +20 at scale 1.65).
const TOMMY_OFFSETS := {
	"idle": Vector2(0.5, -1.0),
	"run": Vector2(0.5, -1.0),
	"dash": Vector2(0.5, -1.0),
	"jump": Vector2(0.5, -1.0),
	"fall": Vector2(0.5, -1.0),
	"attack": Vector2(29.5, -1.0),
	"hurt": Vector2(2.0, 0.0),
	"death": Vector2(0.5, -11.0),
}
const TOMMY_SCALE := Vector2(1.65, 1.65)
const OLD_DEFAULT_OFFSET := Vector2(0.0, 5.0)

@export_group("Movement")
@export var move_speed: float = 270.0
@export var ground_acceleration: float = 2600.0
@export var ground_friction: float = 3000.0
@export var air_acceleration: float = 1900.0
@export var air_friction: float = 600.0

@export_group("Jump")
@export var jump_velocity: float = -450.0
@export var gravity: float = 1500.0
@export var fall_gravity_multiplier: float = 1.25
@export var max_fall_speed: float = 950.0
#@export_range(0.0, 1.0) var jump_cut_multiplier: float = 1
@export var coyote_time: float = 0.1
@export var jump_buffer_time: float = 0.12

@export_group("Dash")
@export var dash_speed: float = 640.0
@export var dash_duration: float = 0.16
@export var dash_cooldown: float = 0.4

@export_group("Attack")
@export var attack_damage: int = 1
@export var attack_duration: float = 0.24
@export var attack_active_start: float = 0.03
@export var attack_active_end: float = 0.16
@export var attack_cooldown: float = 0.28
@export var attack_recoil_speed: float = 90.0

@export_group("Damage")
@export var invincibility_duration: float = 1.0
@export var hurt_lockout: float = 0.16
@export var knockback_force: Vector2 = Vector2(300.0, -280.0)

@onready var health: Health = $Health
@onready var _sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var _attack_hitbox: Area2D = $AttackHitbox
@onready var _player_light: PointLight2D = $PlayerLight
@onready var _visual: Node2D = $Visual

var facing: int = 1

var _controls_enabled: bool = true
var _coyote_timer: float = 0.0
var _jump_buffer_timer: float = 0.0
var _dash_timer: float = 0.0
var _dash_cooldown_timer: float = 0.0
var _dash_direction: float = 1.0
var _air_dash_available: bool = true
var _attack_timer: float = 0.0
var _attack_cooldown_timer: float = 0.0
var _attack_hitbox_offset_x: float = 30.0
var _attack_hit_ids: Dictionary = {}
var _invincibility_timer: float = 0.0
var _hurt_timer: float = 0.0
var _is_dead: bool = false
var _double_jump_available: bool = false
var _base_max_health: int = 5
var _new_sprite_frames: SpriteFrames = null
var _active_offsets: Dictionary = TOMMY_OFFSETS
var _default_sprite_offset: Vector2 = Vector2(0.5, -1.0)


func _ready() -> void:
	health.died.connect(_on_health_died)
	_base_max_health = health.max_health
	Achievements.skill_toggled.connect(_on_skill_toggled)
	Settings.player_skin_changed.connect(_on_player_skin_changed)
	_sync_vital_vessel_skill()
	if _attack_hitbox != null:
		_attack_hitbox_offset_x = absf(_attack_hitbox.position.x)
		_attack_hitbox.monitoring = true
	if _sprite != null:
		_new_sprite_frames = _sprite.sprite_frames
		_apply_player_skin(Settings.get_player_skin())
		_play_anim("idle")


func _on_player_skin_changed(skin_id: String) -> void:
	_apply_player_skin(skin_id)


func _apply_player_skin(skin_id: String) -> void:
	if _sprite == null:
		return
	var current_anim := _sprite.animation
	var was_playing := _sprite.is_playing()
	if skin_id == Settings.SKIN_OLD:
		_sprite.sprite_frames = OLD_PLAYER_FRAMES
		_sprite.scale = Vector2.ONE
		_active_offsets = {}
		_default_sprite_offset = OLD_DEFAULT_OFFSET
	else:
		if _new_sprite_frames != null:
			_sprite.sprite_frames = _new_sprite_frames
		_sprite.scale = TOMMY_SCALE
		_active_offsets = TOMMY_OFFSETS
		_default_sprite_offset = Vector2(0.5, -1.0)
	if _sprite.sprite_frames == null:
		return
	var next_anim := current_anim if _sprite.sprite_frames.has_animation(current_anim) else &"idle"
	_apply_sprite_offset(next_anim)
	if was_playing or current_anim != next_anim:
		_sprite.play(next_anim)
	else:
		_sprite.animation = next_anim


func _on_skill_toggled(skill_id: String, _enabled: bool) -> void:
	if skill_id == "skill_vital_vessel":
		_sync_vital_vessel_skill()


func _sync_vital_vessel_skill() -> void:
	if health == null:
		return
	var bonus := 2 if Achievements.is_skill_enabled("skill_vital_vessel") else 0
	var target_max := _base_max_health + bonus
	if health.max_health != target_max:
		var delta_max := target_max - health.max_health
		health.max_health = target_max
		if delta_max > 0:
			health.current = mini(health.current + delta_max, health.max_health)
		else:
			health.current = mini(health.current, health.max_health)
		health.health_changed.emit(health.current, health.max_health)


func _physics_process(delta: float) -> void:
	if _is_dead:
		if not is_on_floor():
			velocity.y = minf(velocity.y + gravity * fall_gravity_multiplier * delta, max_fall_speed)
		elif velocity.y > 0.0:
			velocity.y = 0.0
		var fric := ground_friction if is_on_floor() else air_friction
		velocity.x = move_toward(velocity.x, 0.0, fric * delta)
		move_and_slide()
		return

	_tick_timers(delta)

	var input_axis := 0.0
	if _controls_enabled and _hurt_timer <= 0.0 and _dash_timer <= 0.0:
		input_axis = Input.get_axis("move_left", "move_right")
		if absf(input_axis) > 0.01 and _attack_timer <= 0.0:
			facing = 1 if input_axis > 0.0 else -1

	if _controls_enabled:
		if Input.is_action_just_pressed("jump"):
			_jump_buffer_timer = jump_buffer_time
		if Input.is_action_just_pressed("dash"):
			_try_start_dash(input_axis)
		if Input.is_action_just_pressed("attack"):
			_try_start_attack()
		# Releasing jump early cuts the upward speed, so a tap gives a short hop.
		#if Input.is_action_just_released("jump") and velocity.y < 0.0 and _dash_timer <= 0.0:
		#	velocity.y *= jump_cut_multiplier

	if _dash_timer > 0.0:
		# Dash: fixed horizontal speed and no gravity for a short time.
		var cur_dash_speed := dash_speed * (1.25 if Achievements.is_skill_enabled("skill_swift_dash") else 1.0)
		velocity = Vector2(_dash_direction * cur_dash_speed, 0.0)
		_dash_timer -= delta
		if _dash_timer <= 0.0:
			velocity.x = clampf(velocity.x, -move_speed, move_speed)
	else:
		if _jump_buffer_timer > 0.0 and _hurt_timer <= 0.0:
			if _coyote_timer > 0.0:
				velocity.y = jump_velocity
				_jump_buffer_timer = 0.0
				_coyote_timer = 0.0
				_double_jump_available = Achievements.is_skill_enabled("skill_double_jump")
			elif _double_jump_available and Achievements.is_skill_enabled("skill_double_jump"):
				velocity.y = jump_velocity * 0.94
				_jump_buffer_timer = 0.0
				_double_jump_available = false

		if not is_on_floor():
			var current_gravity := gravity * (fall_gravity_multiplier if velocity.y > 0.0 else 1.0)
			velocity.y = minf(velocity.y + current_gravity * delta, max_fall_speed)
		elif velocity.y > 0.0:
			velocity.y = 0.0

		var acceleration := ground_acceleration if is_on_floor() else air_acceleration
		var friction := ground_friction if is_on_floor() else air_friction
		if absf(input_axis) > 0.01:
			velocity.x = move_toward(velocity.x, input_axis * move_speed, acceleration * delta)
		else:
			velocity.x = move_toward(velocity.x, 0.0, friction * delta)

	move_and_slide()

	if is_on_floor():
		_coyote_timer = coyote_time
		_air_dash_available = true
		_double_jump_available = Achievements.is_skill_enabled("skill_double_jump")

	_update_facing_nodes()
	_process_attack_hits()
	_update_animation()
	_update_invincibility_visual()


func _tick_timers(delta: float) -> void:
	_dash_cooldown_timer = maxf(_dash_cooldown_timer - delta, 0.0)
	_attack_timer = maxf(_attack_timer - delta, 0.0)
	_attack_cooldown_timer = maxf(_attack_cooldown_timer - delta, 0.0)
	_hurt_timer = maxf(_hurt_timer - delta, 0.0)
	_jump_buffer_timer = maxf(_jump_buffer_timer - delta, 0.0)
	_coyote_timer = maxf(_coyote_timer - delta, 0.0)
	_invincibility_timer = maxf(_invincibility_timer - delta, 0.0)


func _try_start_dash(input_axis: float) -> void:
	if _hurt_timer > 0.0 or _dash_timer > 0.0 or _dash_cooldown_timer > 0.0:
		return
	# One air dash per jump. Landing (or starting the dash on the floor) refills it.
	if not is_on_floor() and not _air_dash_available:
		return
	_dash_direction = signf(input_axis) if absf(input_axis) > 0.1 else float(facing)
	facing = 1 if _dash_direction >= 0.0 else -1
	_dash_timer = dash_duration
	_dash_cooldown_timer = dash_cooldown * (0.6 if Achievements.is_skill_enabled("skill_swift_dash") else 1.0)
	_attack_timer = 0.0
	_air_dash_available = is_on_floor()
	if _sprite != null and _sprite.sprite_frames.has_animation("dash"):
		_play_anim("dash", true)


func _try_start_attack() -> void:
	if _hurt_timer > 0.0 or _dash_timer > 0.0 or _attack_cooldown_timer > 0.0:
		return
	_attack_timer = attack_duration
	_attack_cooldown_timer = attack_cooldown
	_attack_hit_ids.clear()
	_update_facing_nodes()
	# Attack animation uses Seeker_Void_Attack1_90x50_8f.png (8 frames with slash arc).
	if _sprite != null and _sprite.sprite_frames.has_animation("attack"):
		_play_anim("attack", true)


func _process_attack_hits() -> void:
	if _attack_timer <= 0.0 or _attack_hitbox == null:
		return
	var elapsed := attack_duration - _attack_timer
	if elapsed < attack_active_start or elapsed > attack_active_end:
		return
	var hit_any := false
	for body in _attack_hitbox.get_overlapping_bodies():
		if body == self or not body.has_method("take_damage"):
			continue
		var id := body.get_instance_id()
		if _attack_hit_ids.has(id):
			continue
		_attack_hit_ids[id] = true
		var dmg := attack_damage + (1 if Achievements.is_skill_enabled("skill_heavy_slash") else 0)
		body.take_damage(dmg, global_position)
		hit_any = true
	if hit_any:
		# Subtle Hollow Knight-style pushback when connecting a slash.
		velocity.x = -float(facing) * attack_recoil_speed


func _update_facing_nodes() -> void:
	if _sprite != null:
		_sprite.flip_h = facing < 0
		_apply_sprite_offset(_sprite.animation)
	if _attack_hitbox != null:
		_attack_hitbox.position.x = _attack_hitbox_offset_x * float(facing)


func _apply_sprite_offset(anim_name: StringName) -> void:
	if _sprite == null:
		return
	var base: Vector2 = _active_offsets.get(String(anim_name), _default_sprite_offset)
	_sprite.offset = Vector2(base.x * float(facing), base.y)


func _play_anim(anim_name: StringName, restart: bool = false) -> void:
	if _sprite == null or _sprite.sprite_frames == null:
		return
	if not _sprite.sprite_frames.has_animation(anim_name):
		return
	_apply_sprite_offset(anim_name)
	if restart:
		_sprite.stop()
		_sprite.play(anim_name)
	elif _sprite.animation != anim_name:
		_sprite.play(anim_name)


func _update_animation() -> void:
	if _sprite == null or _sprite.sprite_frames == null:
		return
	var anim_name := &"idle"
	if _hurt_timer > 0.0 and _sprite.sprite_frames.has_animation("hurt"):
		anim_name = &"hurt"
	elif _attack_timer > 0.0 and _sprite.sprite_frames.has_animation("attack"):
		anim_name = &"attack"
	elif _dash_timer > 0.0 and _sprite.sprite_frames.has_animation("dash"):
		anim_name = &"dash"
	elif not is_on_floor():
		if velocity.y < 0.0 and _sprite.sprite_frames.has_animation("jump"):
			anim_name = &"jump"
		elif _sprite.sprite_frames.has_animation("fall"):
			anim_name = &"fall"
	elif absf(velocity.x) > 10.0 and _sprite.sprite_frames.has_animation("run"):
		anim_name = &"run"

	_play_anim(anim_name)


func _update_invincibility_visual() -> void:
	# PLACEHOLDER ART: blinking is done with alpha. Swap in an animation or shader later.
	var alpha := 1.0
	if _invincibility_timer > 0.0:
		alpha = 0.35 if int(_invincibility_timer * 18.0) % 2 == 0 else 1.0
	if _sprite != null:
		_sprite.modulate.a = alpha
	if _visual != null:
		_visual.modulate.a = alpha


## Turns the soft radial light around the player on/off (on in Limbo cave, off in old template).
func set_limbo_light_enabled(enabled: bool) -> void:
	if _player_light != null:
		_player_light.visible = enabled


## Called by enemies, traps, or any other hazard.
func take_damage(amount: int, source_position: Vector2) -> void:
	if not _controls_enabled or _invincibility_timer > 0.0 or not health.is_alive():
		return
	var knock_direction := signf(global_position.x - source_position.x)
	if is_zero_approx(knock_direction):
		knock_direction = -float(facing)
	velocity = Vector2(knock_direction * knockback_force.x, knockback_force.y)
	_dash_timer = 0.0
	_attack_timer = 0.0
	_hurt_timer = hurt_lockout
	_invincibility_timer = invincibility_duration
	_play_anim("hurt", true)
	health.take_damage(amount)


func _on_health_died() -> void:
	_is_dead = true
	_controls_enabled = false
	_dash_timer = 0.0
	_attack_timer = 0.0
	_hurt_timer = 0.0
	_invincibility_timer = 0.0
	_jump_buffer_timer = 0.0
	if _sprite != null:
		_sprite.modulate.a = 1.0
		_play_anim("death", true)
	if _visual != null:
		_visual.modulate.a = 1.0
	died.emit()


## Waits for the death animation to finish playing before fading out to respawn.
func play_death_and_wait() -> void:
	if _sprite == null or _sprite.sprite_frames == null or not _sprite.sprite_frames.has_animation("death"):
		return
	if _sprite.animation != &"death":
		_play_anim("death", true)
	var frames := _sprite.sprite_frames.get_frame_count("death")
	var speed := maxf(_sprite.sprite_frames.get_animation_speed("death"), 1.0)
	var duration := (float(frames) / speed) / maxf(_sprite.speed_scale, 0.01)
	await get_tree().create_timer(duration, false).timeout


## Moves the player to a new room or respawn point and clears all movement state.
func reset_for_room(spawn_position: Vector2, restore_health: bool) -> void:
	global_position = spawn_position
	velocity = Vector2.ZERO
	facing = 1
	_controls_enabled = true
	_coyote_timer = 0.0
	_jump_buffer_timer = 0.0
	_dash_timer = 0.0
	_dash_cooldown_timer = 0.0
	_attack_timer = 0.0
	_attack_cooldown_timer = 0.0
	_attack_hit_ids.clear()
	_air_dash_available = true
	_invincibility_timer = 0.0
	_hurt_timer = 0.0
	_is_dead = false
	_update_facing_nodes()
	_update_animation()
	if _sprite != null:
		_sprite.modulate.a = 1.0
	_visual.modulate.a = 1.0
	if restore_health:
		health.restore_full()


## Freezes the player during fades, room changes, and the end screen.
func lock_for_transition() -> void:
	_controls_enabled = false
	_is_dead = false
	velocity = Vector2.ZERO
	_dash_timer = 0.0
	_attack_timer = 0.0
	_hurt_timer = 0.0
	_invincibility_timer = 0.0
	_jump_buffer_timer = 0.0
	if _sprite != null:
		_sprite.modulate.a = 1.0
		_play_anim("idle")
	_visual.modulate.a = 1.0


func set_controls_enabled(enabled: bool) -> void:
	_controls_enabled = enabled
