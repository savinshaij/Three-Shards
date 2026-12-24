@tool
class_name Checkpoint
extends Area2D
## Saves the respawn point and refills health when the player stands near it
## and presses the interact button (E or F). Place the node at floor level.
## checkpoint_id must be unique in the whole game.
##
## ART:
## - Monolith sprite: res://assets/art/tiles/checkpoint-32x32.png (Sprite node)
## - Interact prompt: res://assets/art/tiles/interact-16x16.png (InteractPrompt node)

signal activated(checkpoint_id: String, respawn_position: Vector2)
signal interacted(checkpoint_id: String, respawn_position: Vector2)

const INACTIVE_MODULATE := Color(0.62, 0.65, 0.70, 1.0)
const ACTIVE_MODULATE := Color(1.18, 1.16, 1.12, 1.0)
const PROMPT_BASE_Y := -68.0
const PROMPT_BOB_AMP := 4.0
const PROMPT_BOB_SPEED := 4.5

@export var checkpoint_id: String = "checkpoint"
@export var active: bool = false:
	set(value):
		active = value
		if is_inside_tree():
			_sync_visuals()

@onready var _sprite: Sprite2D = get_node_or_null("Sprite") as Sprite2D
@onready var _prompt: Sprite2D = get_node_or_null("InteractPrompt") as Sprite2D
@onready var _glow: PointLight2D = get_node_or_null("Glow") as PointLight2D

var _trigger_enabled: bool = true
var _player_in_range: Player = null
var _prompt_time: float = 0.0


func _ready() -> void:
	_sync_visuals()
	if _prompt != null:
		_prompt.visible = false


func _process(delta: float) -> void:
	if Engine.is_editor_hint() or _prompt == null or not _prompt.visible:
		return
	_prompt_time += delta * PROMPT_BOB_SPEED
	_prompt.position.y = PROMPT_BASE_Y + sin(_prompt_time) * PROMPT_BOB_AMP


func _physics_process(_delta: float) -> void:
	if Engine.is_editor_hint() or not _trigger_enabled:
		if _prompt != null:
			_prompt.visible = false
		return

	_player_in_range = null
	for body in get_overlapping_bodies():
		if body is Player:
			_player_in_range = body as Player
			break

	var show_prompt := _player_in_range != null
	if _prompt != null and _prompt.visible != show_prompt:
		_prompt.visible = show_prompt
		_prompt_time = 0.0

	if _player_in_range != null and Input.is_action_just_pressed("interact"):
		_interact(_player_in_range)


func _interact(_player: Player) -> void:
	interacted.emit(checkpoint_id, get_respawn_position())


func _sync_visuals() -> void:
	if _sprite != null:
		_sprite.modulate = ACTIVE_MODULATE if active else INACTIVE_MODULATE
	if _glow != null:
		_glow.energy = 1.25 if active else 0.28
		_glow.texture_scale = 2.4 if active else 1.35


## The room turns triggers on after a few physics frames. This lets the physics server
## forget the player's old position after a room change or respawn.
func set_trigger_enabled(enabled: bool) -> void:
	_trigger_enabled = enabled
	if not enabled and _prompt != null:
		_prompt.visible = false


## Used by the game when a room loads, so the saved checkpoint is lit again.
func set_active_state(value: bool) -> void:
	active = value


func get_respawn_position() -> Vector2:
	# The player's origin is its center. A small gap above the floor avoids clipping.
	return global_position + Vector2(0.0, -24.0)
