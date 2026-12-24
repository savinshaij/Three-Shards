class_name AzyrPickup
extends Area2D
## Collectible bottle of Azyr dropped when an enemy dies.
## Pops upward, settles on the floor, pulses with a soft red-silver glow,
## and adds 1 Azyr Bottle to Inventory when the player touches it.

@export var item_id: String = "azyr_bottle"
@export var amount: int = 1
@export var fall_gravity: float = 760.0
@export var bounce_factor: float = 0.35

@onready var _sprite: AnimatedSprite2D = $AnimatedSprite2D
@onready var _glow: PointLight2D = get_node_or_null("Glow") as PointLight2D

var _velocity: Vector2 = Vector2.ZERO
var _grounded: bool = false
var _collected: bool = false
var _bob_time: float = 0.0
var _base_sprite_y: float = -10.0


func _ready() -> void:
	collision_layer = 0
	collision_mask = 2  # Player layer
	monitorable = false
	_velocity = Vector2(randf_range(-55.0, 55.0), -220.0)
	if _sprite != null:
		_base_sprite_y = _sprite.position.y
		_sprite.play("idle")
	body_entered.connect(_on_body_entered)


func _physics_process(delta: float) -> void:
	if _collected:
		return
	if not _grounded:
		_velocity.y += fall_gravity * delta
		var step := _velocity * delta
		var space := get_world_2d().direct_space_state
		var query := PhysicsRayQueryParameters2D.create(
			global_position,
			global_position + Vector2(step.x, step.y + 8.0),
			1  # World tile layer
		)
		var hit := space.intersect_ray(query)
		if hit:
			global_position = Vector2(global_position.x + step.x, hit.position.y - 8.0)
			if absf(_velocity.y) > 90.0:
				_velocity.y = -_velocity.y * bounce_factor
				_velocity.x *= 0.5
			else:
				_velocity = Vector2.ZERO
				_grounded = true
		else:
			global_position += step
	else:
		_bob_time += delta * 3.8
		if _sprite != null:
			_sprite.position.y = _base_sprite_y + sin(_bob_time) * 3.0
		if _glow != null:
			_glow.energy = 0.65 + sin(_bob_time) * 0.18


func _on_body_entered(body: Node) -> void:
	if _collected or not (body is Player):
		return
	_collected = true
	monitoring = false
	Inventory.add_item(item_id, amount)
	var hud := get_tree().root.find_child("Hud", true, false)
	if hud != null and hud.has_method("show_toast"):
		hud.show_toast("+%d AZYR BOTTLE" % amount)
	if _sprite != null and _sprite.sprite_frames.has_animation("pickup"):
		_sprite.play("pickup")
		await _sprite.animation_finished
	queue_free()
