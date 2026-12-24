class_name Enemy
extends CharacterBody2D
## Simple walker enemy. It patrols around its start point, hurts the player on touch,
## takes damage from the player's attack, and dies when health hits zero.
##
## PLACEHOLDER ART: the enemy is a dark square with a glowing core in scenes/enemy.tscn.
## Replace Visual with an AnimatedSprite2D and put your files in res://assets/art/enemy/.
## The enemy must start on flat ground. patrol_distance is measured in pixels each way.

@export var move_speed: float = 70.0
@export var patrol_distance: float = 80.0
@export var contact_damage: int = 1
@export var gravity: float = 1500.0
@export var knockback_force: Vector2 = Vector2(220.0, -140.0)
@export var hurt_lockout: float = 0.16

@onready var health: Health = $Health
@onready var _visual: Node2D = $Visual
@onready var _hurtbox: Area2D = $Hurtbox

var _origin_x: float = 0.0
var _direction: float = 1.0
var _hurt_timer: float = 0.0
var _flash_timer: float = 0.0
var _dead: bool = false


func _ready() -> void:
	_origin_x = global_position.x
	health.died.connect(_on_health_died)


func _physics_process(delta: float) -> void:
	if _dead:
		return

	_hurt_timer = maxf(_hurt_timer - delta, 0.0)
	_flash_timer = maxf(_flash_timer - delta, 0.0)

	if _hurt_timer > 0.0:
		velocity.x = move_toward(velocity.x, 0.0, 900.0 * delta)
	else:
		velocity.x = _direction * move_speed

	if is_on_floor():
		velocity.y = 0.0 if velocity.y >= 0.0 else velocity.y
	else:
		velocity.y = minf(velocity.y + gravity * delta, 950.0)

	move_and_slide()

	# Turn around at walls, and at the two ends of the patrol path.
	if _hurt_timer <= 0.0:
		if is_on_wall():
			_direction = -_direction
		var left_limit := _origin_x - patrol_distance
		var right_limit := _origin_x + patrol_distance
		if global_position.x >= right_limit:
			global_position.x = right_limit
			_direction = -1.0
		elif global_position.x <= left_limit:
			global_position.x = left_limit
			_direction = 1.0

	_update_hit_flash()
	_damage_touching_players()


## Called by the player's AttackHitbox when a slash connects.
func take_damage(amount: int, source_position: Vector2) -> void:
	if _dead or not health.is_alive():
		return
	var knock_direction := signf(global_position.x - source_position.x)
	if is_zero_approx(knock_direction):
		knock_direction = 1.0
	velocity = Vector2(knock_direction * knockback_force.x, knockback_force.y)
	_hurt_timer = hurt_lockout
	_flash_timer = 0.14
	health.take_damage(amount)


func _on_health_died() -> void:
	if _dead:
		return
	_dead = true
	collision_layer = 0
	collision_mask = 0
	_hurtbox.monitoring = false
	# PLACEHOLDER ART: quick shrink + white flash before removal. Swap for death anim later.
	_visual.modulate = Color(2.0, 2.0, 2.0, 1.0)
	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(_visual, "scale", Vector2(1.3, 0.2), 0.14)
	tween.tween_property(_visual, "modulate:a", 0.0, 0.14)
	await tween.finished
	queue_free()


func _update_hit_flash() -> void:
	if _visual == null:
		return
	# PLACEHOLDER ART: tint white on hit. Swap for a hurt animation or shader later.
	if _flash_timer > 0.0:
		_visual.modulate = Color(2.2, 2.2, 2.2, 1.0)
	else:
		_visual.modulate = Color.WHITE


func _damage_touching_players() -> void:
	# Polling instead of body_entered also hurts a player who stays inside the enemy
	# after the invincibility time runs out.
	for body in _hurtbox.get_overlapping_bodies():
		if body is Player:
			(body as Player).take_damage(contact_damage, global_position)
