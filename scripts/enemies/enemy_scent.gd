class_name EnemyScent
extends Node
## Shared player scent-trail tracker used by scent-hunting enemies (such as the Demon Hound).
## Stores fading breadcrumbs in a static buffer per room so no autoload or player edits are needed.

@export var scent_detect_range: float = 340.0
@export var scent_follow_distance: float = 26.0
@export var scent_max_age: float = 14.0
@export var sample_interval: float = 0.14
@export var min_sample_spacing: float = 18.0
@export var max_samples: int = 120

static var _samples: Array[Dictionary] = []
static var _room_instance_id: int = 0
static var _last_physics_frame: int = -1
static var _elapsed_time: float = 0.0
static var _last_record_time: float = -10.0

var is_tracking_scent: bool = false
var current_scent_point: Vector2 = Vector2.ZERO
var current_scent_strength: float = 0.0
var _tracked_index: int = -1


## Records the player's current position once per physics frame and prunes expired samples.
static func update_shared_trail(room: Node, player: Node2D, delta: float, max_age: float, interval: float, spacing: float, limit: int) -> void:
	var frame := Engine.get_physics_frames()
	if frame == _last_physics_frame:
		return
	_last_physics_frame = frame

	var rid := room.get_instance_id() if room != null and is_instance_valid(room) else 0
	if rid != _room_instance_id:
		_room_instance_id = rid
		_samples.clear()
		_elapsed_time = 0.0
		_last_record_time = -10.0

	_elapsed_time += delta

	# Remove old scent points.
	while not _samples.is_empty():
		var age := _elapsed_time - float(_samples[0]["time"])
		if age > max_age:
			_samples.remove_at(0)
		else:
			break

	if player == null or not is_instance_valid(player):
		return
	if _elapsed_time - _last_record_time < interval:
		return

	var pos := player.global_position
	if not _samples.is_empty():
		var prev_pos: Vector2 = _samples[_samples.size() - 1]["pos"]
		if pos.distance_to(prev_pos) < spacing:
			# Refresh timestamp slightly if the player is standing still so the trail stays warm.
			_samples[_samples.size() - 1]["time"] = _elapsed_time
			_last_record_time = _elapsed_time
			return

	_samples.append({"pos": pos, "time": _elapsed_time})
	_last_record_time = _elapsed_time
	while _samples.size() > limit:
		_samples.remove_at(0)


static func clear_trail() -> void:
	_samples.clear()
	_elapsed_time = 0.0
	_last_record_time = -10.0


## Updates this enemy's scent tracking state. Returns true if a scent trail target is active.
func update_scent(room: Node, origin: Vector2, player: Node2D, delta: float) -> bool:
	update_shared_trail(room, player, delta, scent_max_age, sample_interval, min_sample_spacing, max_samples)

	if _samples.is_empty():
		is_tracking_scent = false
		current_scent_strength = 0.0
		_tracked_index = -1
		return false

	# If we are already on the trail, advance to the next fresher sample within reach.
	var best_idx := -1
	var best_score := -1.0

	for i in range(_samples.size()):
		var sample := _samples[i]
		var pos: Vector2 = sample["pos"]
		var age := _elapsed_time - float(sample["time"])
		var freshness := clampf(1.0 - (age / maxf(scent_max_age, 0.1)), 0.0, 1.0)
		if freshness <= 0.02:
			continue
		var dist := origin.distance_to(pos)
		if dist > scent_detect_range:
			continue
		# Prefer fresher samples closer to the player so the hound tracks forward, not backward.
		var recency_bias := float(i + 1) / float(_samples.size())
		var dist_factor := clampf(1.0 - (dist / maxf(scent_detect_range, 1.0)), 0.0, 1.0)
		var score := freshness * 0.45 + recency_bias * 0.35 + dist_factor * 0.20
		if score > best_score:
			best_score = score
			best_idx = i

	if best_idx < 0:
		is_tracking_scent = false
		current_scent_strength = 0.0
		_tracked_index = -1
		return false

	# When standing close to the chosen breadcrumb, step forward along the trail toward the player.
	var target_idx := best_idx
	while target_idx < _samples.size() - 1:
		var pt: Vector2 = _samples[target_idx]["pos"]
		if origin.distance_to(pt) <= scent_follow_distance:
			target_idx += 1
		else:
			break

	# Clamp so we follow the trail step-by-step instead of warping awareness straight across a wall.
	var picked: Dictionary = _samples[target_idx]
	_tracked_index = target_idx
	current_scent_point = picked["pos"]
	var picked_age := _elapsed_time - float(picked["time"])
	current_scent_strength = clampf(1.0 - (picked_age / maxf(scent_max_age, 0.1)), 0.0, 1.0)
	is_tracking_scent = true
	return true


## Returns all currently live trail points (newest last), useful for subtle debug/visual hints.
static func get_samples() -> Array[Dictionary]:
	return _samples
