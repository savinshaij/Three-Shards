class_name GoblinBomb
extends CharacterBody2D
## Arcing bomb thrown by the Goblin Raider.
## Uses Goblin/Bomb_sprite.png: frames 0-11 (fuse lit), frames 12-18 (explosion).

@export var fuse_time: float = 1.35
@export var blast_radius: float = 52.0
@export var damage: int = 2
@export var gravity: float = 920.0
@export var bounce_factor: float = 0.42
@export var ground_friction: float = 340.0

@onready var _sprite: AnimatedSprite2D = $AnimatedSprite2D

var _fuse_timer: float = 0.0
var _exploded: bool = false
var _grounded: bool = false


func _ready() -> void:
	collision_layer = 0
	collision_mask = 1 # Bounce only on World tiles
	_fuse_timer = fuse_time
	if _sprite != null and _sprite.sprite_frames != null and _sprite.sprite_frames.has_animation("fuse"):
		_sprite.play("fuse")


func launch(initial_velocity: Vector2) -> void:
	velocity = initial_velocity


func _physics_process(delta: float) -> void:
	if _exploded:
		return

	_fuse_timer = maxf(_fuse_timer - delta, 0.0)
	velocity.y += gravity * delta
	_grounded = false

	var collision := move_and_collide(velocity * delta)
	if collision != null:
		var normal := collision.get_normal()
		velocity = velocity.bounce(normal) * bounce_factor
		if normal.y < -0.5:
			_grounded = true
			if absf(velocity.y) < 35.0:
				velocity.y = 0.0
			velocity.x = move_toward(velocity.x, 0.0, ground_friction * delta * 8.0)

	if _grounded:
		velocity.x = move_toward(velocity.x, 0.0, ground_friction * delta)

	queue_redraw()
	if _fuse_timer <= 0.0:
		_explode()


func _draw() -> void:
	if _exploded:
		return
	# Clear danger ring telegraphing the blast radius before detonation.
	var progress := clampf(1.0 - (_fuse_timer / maxf(fuse_time, 0.1)), 0.0, 1.0)
	var blink := 0.25 + 0.45 * absf(sin(progress * PI * 6.0))
	if progress > 0.35:
		draw_arc(Vector2.ZERO, blast_radius, 0.0, TAU, 28, Color(1.0, 0.45, 0.2, blink * 0.7), 1.5)


func _explode() -> void:
	if _exploded:
		return
	_exploded = true
	velocity = Vector2.ZERO
	collision_mask = 0
	queue_redraw()

	# Hurt player if still inside the blast radius when the bomb goes off.
	var root := get_tree().current_scene
	if root != null:
		var player := root.get_node_or_null("Player") as Player
		if player != null and is_instance_valid(player):
			if global_position.distance_to(player.global_position) <= blast_radius:
				player.take_damage(damage, global_position)

	if _sprite != null and _sprite.sprite_frames != null and _sprite.sprite_frames.has_animation("explode"):
		_sprite.stop()
		_sprite.play("explode")
		await _sprite.animation_finished
	queue_free()
