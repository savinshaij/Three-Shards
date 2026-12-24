class_name EnemyProjectile
extends Area2D
## Fair, dodgeable ranged projectile fired by enemies (such as the Void Eye dark bolt).

@export var speed: float = 210.0
@export var damage: int = 1
@export var lifetime: float = 3.2

@onready var _sprite: AnimatedSprite2D = $AnimatedSprite2D

var direction: Vector2 = Vector2.RIGHT
var _age: float = 0.0
var _spent: bool = false


func _ready() -> void:
	collision_layer = 0
	collision_mask = 1 | 2 # World (1) and Player (2)
	monitoring = true
	monitorable = false
	body_entered.connect(_on_body_entered)
	if _sprite != null and _sprite.sprite_frames != null and _sprite.sprite_frames.has_animation("fly"):
		_sprite.play("fly")


func launch(dir: Vector2, custom_speed: float = -1.0, custom_damage: int = -1) -> void:
	direction = dir.normalized() if dir.length_squared() > 0.001 else Vector2.RIGHT
	if custom_speed > 0.0:
		speed = custom_speed
	if custom_damage >= 0:
		damage = custom_damage
	rotation = direction.angle()


func _physics_process(delta: float) -> void:
	if _spent:
		return
	_age += delta
	if _age >= lifetime:
		_destroy()
		return
	global_position += direction * speed * delta


func _on_body_entered(body: Node2D) -> void:
	if _spent:
		return
	if body is Player:
		(body as Player).take_damage(damage, global_position)
		_destroy()
	elif body is TileMapLayer or body is StaticBody2D:
		_destroy()


func _destroy() -> void:
	_spent = true
	monitoring = false
	queue_free()
