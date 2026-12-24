class_name GameCamera
extends Camera2D
## Smooth side-scrolling camera that follows the player and stays inside the current room.
## The Game node calls set_bounds() and snap_to_target() when a room loads.

@export var follow_speed: float = 7.0
@export var look_ahead: float = 70.0
@export var vertical_offset: float = -36.0
@export var fall_look_ahead: float = 0.06
@export var dialogue_zoom_multiplier: float = 1.24
@export var zoom_speed: float = 6.5

var _target: Player
var _bounds := Rect2()
var _base_zoom: Vector2 = Vector2(2.0, 2.0)
var _dialogue_active: bool = false
var _dialogue_focus_pos: Vector2 = Vector2.ZERO


func _ready() -> void:
	enabled = true
	position_smoothing_enabled = false
	process_mode = Node.PROCESS_MODE_ALWAYS
	_base_zoom = zoom
	make_current()


func set_target(target: Player) -> void:
	_target = target


func set_bounds(bounds: Rect2) -> void:
	_bounds = bounds
	# Built-in limits are a second safety net; our own clamp below handles any viewport size.
	limit_left = int(floor(bounds.position.x))
	limit_top = int(floor(bounds.position.y))
	limit_right = int(ceil(bounds.end.x))
	limit_bottom = int(ceil(bounds.end.y))


## Jumps straight to the target. Use it after loading a room or respawning.
func snap_to_target() -> void:
	if _target == null or not is_instance_valid(_target):
		return
	global_position = _desired_position()


func set_dialogue_focus(focus_world_pos: Vector2, active: bool) -> void:
	_dialogue_active = active
	_dialogue_focus_pos = focus_world_pos


func _process(delta: float) -> void:
	if _target == null or not is_instance_valid(_target) or _bounds.size == Vector2.ZERO:
		return
	var desired_zoom := _base_zoom * (dialogue_zoom_multiplier if _dialogue_active else 1.0)
	var z_weight := 1.0 - exp(-zoom_speed * delta)
	zoom = zoom.lerp(desired_zoom, z_weight)
	if _dialogue_active:
		var midpoint := _target.global_position.lerp(_dialogue_focus_pos, 0.5) + Vector2(0.0, -34.0)
		var p_weight := 1.0 - exp(-follow_speed * delta)
		global_position = _clamp_to_bounds(global_position.lerp(midpoint, p_weight))


func _physics_process(delta: float) -> void:
	if _dialogue_active:
		return
	if _target == null or not is_instance_valid(_target) or _bounds.size == Vector2.ZERO:
		return
	var weight := 1.0 - exp(-follow_speed * delta)
	global_position = _clamp_to_bounds(global_position.lerp(_desired_position(), weight))


func _desired_position() -> Vector2:
	# Look a little in the facing direction and a little down when falling.
	var vertical_look := maxf(_target.velocity.y, 0.0) * fall_look_ahead
	var desired := _target.global_position + Vector2(
		_target.facing * look_ahead,
		vertical_offset + vertical_look
	)
	return _clamp_to_bounds(desired)


func _clamp_to_bounds(point: Vector2) -> Vector2:
	if _bounds.size == Vector2.ZERO:
		return point
	var half_view := get_viewport_rect().size * 0.5 / zoom
	var min_x := _bounds.position.x + half_view.x
	var max_x := _bounds.end.x - half_view.x
	var min_y := _bounds.position.y + half_view.y
	var max_y := _bounds.end.y - half_view.y
	var center_x := (_bounds.position.x + _bounds.end.x) * 0.5
	var center_y := (_bounds.position.y + _bounds.end.y) * 0.5
	var x := clampf(point.x, min_x, max_x) if min_x <= max_x else center_x
	var y := clampf(point.y, min_y, max_y) if min_y <= max_y else center_y
	return Vector2(x, y)
