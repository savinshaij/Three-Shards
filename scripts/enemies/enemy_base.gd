class_name EnemyBase
extends CharacterBody2D
## Shared base class for all Voidborn enemies.
## Wires together Vision, Movement, Pathing, Scent, Health, Hurtbox, and AnimatedSprite2D.
## Subclasses define their own boolean skill switches and unique attack/behavior states.

enum State { IDLE, PATROL, ALERT, CHASE, ATTACK, HURT, DEAD }

const AZYR_PICKUP_SCENE := preload("res://scenes/items/azyr_pickup.tscn")

@export_group("Core Stats")
@export var enemy_name: String = "Enemy"
@export var move_speed: float = 85.0
@export var chase_speed: float = 135.0
@export var patrol_distance: float = 96.0
@export var contact_damage: int = 1
@export var attack_damage: int = 1
@export var attack_range: float = 52.0
@export var attack_cooldown: float = 1.2
@export var knockback_force: Vector2 = Vector2(210.0, -140.0)
@export var hurt_lockout: float = 0.18
@export var alert_call_radius: float = 280.0
@export var alert_call_cooldown: float = 6.0
@export var is_flying: bool = false
@export var sprite_faces_left: bool = false

@onready var health: Health = $Health
@onready var sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var hurtbox: Area2D = $Hurtbox
@onready var vision: EnemyVision = $Vision
@onready var movement: EnemyMovement = $Movement
@onready var pathing: EnemyPathing = $Pathing
@onready var scent: EnemyScent = get_node_or_null("Scent") as EnemyScent

var state: int = State.PATROL
var facing: int = 1
var spawn_position: Vector2 = Vector2.ZERO
var patrol_dir: float = 1.0
var player_ref: Player = null
var room_ref: Node = null

var _hurt_timer: float = 0.0
var _flash_timer: float = 0.0
var _attack_cooldown_timer: float = 0.0
var _alert_call_timer: float = 0.0
var _state_timer: float = 0.0
var _alert_glyph_timer: float = 0.0
var _alert_glyph_color: Color = Color(1.0, 0.72, 0.25, 1.0)
var _dead: bool = false
var _has_dropped_item: bool = false
var _contact_damage_enabled: bool = true
var _had_sight_last_frame: bool = false


func _ready() -> void:
	add_to_group("enemies")
	spawn_position = global_position
	room_ref = _find_parent_room()
	EnemyPathing.ensure_grid_for_room(room_ref)
	if health != null:
		health.died.connect(_on_health_died)
	_on_enemy_ready()
	if pathing != null:
		pathing.is_flying = is_flying


func _on_enemy_ready() -> void:
	pass


func _physics_process(delta: float) -> void:
	if _dead:
		return

	_ensure_player_ref()
	_tick_base_timers(delta)

	# Keep vision updated even while dodging or patrolling.
	if vision != null:
		vision.update_vision(delta, self, facing, player_ref)
		if vision.sees_player and not _had_sight_last_frame:
			_on_player_spotted()
		_had_sight_last_frame = vision.sees_player

	# Update shared scent trail so scent hunters work seamlessly.
	if scent != null:
		scent.update_scent(room_ref, global_position, player_ref, delta)

	if _hurt_timer > 0.0:
		if is_flying:
			movement.step_hurt_fly(self, delta)
		else:
			movement.step_hurt_ground(self, delta)
	else:
		_process_ai(delta)

	_update_sprite_facing()
	_update_visual_feedback()
	if _contact_damage_enabled:
		_damage_touching_players()
	queue_redraw()


func _tick_base_timers(delta: float) -> void:
	_hurt_timer = maxf(_hurt_timer - delta, 0.0)
	_flash_timer = maxf(_flash_timer - delta, 0.0)
	_attack_cooldown_timer = maxf(_attack_cooldown_timer - delta, 0.0)
	_alert_call_timer = maxf(_alert_call_timer - delta, 0.0)
	_state_timer = maxf(_state_timer - delta, 0.0)
	_alert_glyph_timer = maxf(_alert_glyph_timer - delta, 0.0)


## Override in subclasses for unique behaviors.
func _process_ai(_delta: float) -> void:
	pass


## Override in subclasses to shout/howl/screech when spotting the player.
func _on_player_spotted() -> void:
	_show_alert_glyph(Color(1.0, 0.72, 0.25, 1.0), 0.7)


## Broadcasts the player's last seen position to all nearby enemies.
func call_nearby_allies(target_pos: Vector2, radius: float = -1.0) -> void:
	if _alert_call_timer > 0.0:
		return
	var r := alert_call_radius if radius < 0.0 else radius
	_alert_call_timer = alert_call_cooldown
	_show_alert_glyph(Color(1.0, 0.35, 0.25, 1.0), 1.0)
	for node in get_tree().get_nodes_in_group("enemies"):
		if node == self or not (node is EnemyBase):
			continue
		var ally := node as EnemyBase
		if ally._dead:
			continue
		if global_position.distance_to(ally.global_position) <= r:
			ally.receive_ally_alert(target_pos)


func receive_ally_alert(target_pos: Vector2) -> void:
	if _dead:
		return
	if vision != null:
		vision.alert_to(target_pos, 4.5)
	_show_alert_glyph(Color(1.0, 0.85, 0.35, 1.0), 0.65)
	_on_ally_alert_received(target_pos)


func _on_ally_alert_received(_target_pos: Vector2) -> void:
	pass


func _show_alert_glyph(color: Color, duration: float = 0.7) -> void:
	_alert_glyph_color = color
	_alert_glyph_timer = maxf(_alert_glyph_timer, duration)


## Called by Player's AttackHitbox when a slash connects.
func take_damage(amount: int, source_position: Vector2) -> void:
	if _dead or health == null or not health.is_alive():
		return
	movement.apply_knockback(self, source_position, knockback_force)
	_hurt_timer = hurt_lockout
	_flash_timer = 0.16
	state = State.HURT
	if vision != null:
		vision.alert_to(source_position, 5.0)
	play_anim("hurt")
	_on_damaged(source_position)
	health.take_damage(amount)


func _on_damaged(_source_position: Vector2) -> void:
	pass


func _on_health_died() -> void:
	if _dead:
		return
	_dead = true
	state = State.DEAD
	collision_layer = 0
	collision_mask = 0
	if hurtbox != null:
		hurtbox.monitoring = false
	_contact_damage_enabled = false
	velocity = Vector2.ZERO
	Achievements.unlock("first_kill")
	_drop_azyr_bottle()

	if sprite != null and sprite.sprite_frames != null and sprite.sprite_frames.has_animation("die"):
		sprite.play("die")
		await sprite.animation_finished
	else:
		var tween := create_tween()
		tween.tween_property(self, "modulate:a", 0.0, 0.25)
		await tween.finished
	queue_free()


func _get_drop_key() -> String:
	if room_ref == null:
		room_ref = _find_parent_room()
	if room_ref != null and not room_ref.scene_file_path.is_empty():
		return "%s::%s" % [room_ref.scene_file_path, str(room_ref.get_path_to(self))]
	return "%s::%s" % [str(scene_file_path), str(name)]


func _drop_azyr_bottle() -> void:
	if _has_dropped_item or AZYR_PICKUP_SCENE == null:
		return
	var parent_node := get_parent()
	if parent_node == null:
		return
	var drop_key := _get_drop_key()
	if Inventory.has_enemy_dropped(drop_key):
		return
	var drop := AZYR_PICKUP_SCENE.instantiate() as Node2D
	if drop == null:
		return
	_has_dropped_item = true
	Inventory.mark_enemy_dropped(drop_key)
	drop.global_position = global_position + Vector2(0.0, -8.0)
	parent_node.call_deferred("add_child", drop)


func _damage_touching_players() -> void:
	if hurtbox == null:
		return
	for body in hurtbox.get_overlapping_bodies():
		if body is Player:
			(body as Player).take_damage(contact_damage, global_position)


func damage_player_in_circle(center: Vector2, radius: float, amount: int) -> bool:
	if player_ref == null or not is_instance_valid(player_ref):
		return false
	if center.distance_to(player_ref.global_position) <= radius:
		player_ref.take_damage(amount, center)
		return true
	return false


func damage_player_in_box(center: Vector2, half_size: Vector2, amount: int) -> bool:
	if player_ref == null or not is_instance_valid(player_ref):
		return false
	var diff := player_ref.global_position - center
	if absf(diff.x) <= half_size.x and absf(diff.y) <= half_size.y:
		player_ref.take_damage(amount, global_position)
		return true
	return false


func play_anim(anim_name: String) -> void:
	if sprite == null or sprite.sprite_frames == null:
		return
	if sprite.sprite_frames.has_animation(anim_name) and sprite.animation != anim_name:
		sprite.play(anim_name)


func force_play_anim(anim_name: String) -> void:
	if sprite == null or sprite.sprite_frames == null:
		return
	if sprite.sprite_frames.has_animation(anim_name):
		sprite.stop()
		sprite.play(anim_name)


func _update_sprite_facing() -> void:
	if sprite == null:
		return
	if sprite_faces_left:
		sprite.flip_h = facing > 0
	else:
		sprite.flip_h = facing < 0


func _update_visual_feedback() -> void:
	if sprite == null:
		return
	if _flash_timer > 0.0:
		sprite.modulate = Color(2.4, 2.4, 2.4, 1.0)
	else:
		sprite.modulate = _get_ambient_tint()


## Subclasses can override to show subtle attack windup telegraph colors.
func _get_ambient_tint() -> Color:
	return Color.WHITE


func _draw() -> void:
	# Subtle diegetic alert marker ('!' or howl/call pulse) without adding any UI menus.
	if _alert_glyph_timer > 0.0 and not _dead:
		var a := clampf(_alert_glyph_timer * 2.0, 0.0, 1.0)
		var c := Color(_alert_glyph_color.r, _alert_glyph_color.g, _alert_glyph_color.b, a)
		var top_y := -34.0
		draw_rect(Rect2(-2.0, top_y - 12.0, 4.0, 9.0), c)
		draw_rect(Rect2(-2.0, top_y - 1.0, 4.0, 3.0), c)
	_draw_enemy_telegraph()


func _draw_enemy_telegraph() -> void:
	pass


func distance_to_player() -> float:
	if player_ref == null or not is_instance_valid(player_ref):
		return INF
	return global_position.distance_to(player_ref.global_position)


func get_active_target_pos() -> Vector2:
	if vision != null and vision.sees_player and player_ref != null:
		return player_ref.global_position
	if vision != null and vision.has_memory:
		return vision.last_known_position
	return spawn_position


func _ensure_player_ref() -> void:
	if player_ref != null and is_instance_valid(player_ref):
		return
	var root := get_tree().current_scene
	if root != null:
		var p := root.get_node_or_null("Player")
		if p is Player:
			player_ref = p as Player


func _find_parent_room() -> Node:
	var n: Node = get_parent()
	while n != null:
		if n is Room:
			return n
		n = n.get_parent()
	return get_parent()
