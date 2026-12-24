class_name Room
extends Node2D
## One room of the level. Spawn markers are Marker2D children with metadata "spawn_id".
## Doors and checkpoints are direct children; this script wires them up and exposes lookups.

signal exit_requested(target_room: String, target_spawn: String, is_finish: bool)
signal checkpoint_activated(checkpoint_id: String, respawn_position: Vector2)
signal checkpoint_interacted(checkpoint_id: String, respawn_position: Vector2)
signal npc_interacted(npc: NpcBase)

@export var room_title: String = "Room"
@export_multiline var hint: String = ""
## Full room size in pixels. The camera uses this to stay inside the room.
@export var room_size: Vector2 = Vector2(1600.0, 832.0)

## Number of physics frames that checkpoints and doors stay off after the room loads.
const TRIGGER_ARM_DELAY_FRAMES := 3

var _spawn_points: Dictionary = {}
var _checkpoints: Dictionary = {}
var _trigger_arm_frames: int = 0


func _ready() -> void:
	for child in get_children():
		if child is Marker2D and child.has_meta("spawn_id"):
			_spawn_points[str(child.get_meta("spawn_id"))] = child
		elif child is Checkpoint:
			var checkpoint := child as Checkpoint
			_checkpoints[checkpoint.checkpoint_id] = checkpoint
			checkpoint.activated.connect(_on_checkpoint_activated)
			checkpoint.interacted.connect(_on_checkpoint_interacted)
			checkpoint.set_trigger_enabled(false)
		elif child is RoomDoor:
			var door := child as RoomDoor
			door.exit_requested.connect(_on_door_exit_requested)
			door.set_trigger_enabled(false)
		elif child is NpcBase:
			var npc := child as NpcBase
			npc.interacted.connect(_on_npc_interacted)
			npc.set_trigger_enabled(false)
	_trigger_arm_frames = TRIGGER_ARM_DELAY_FRAMES


func _physics_process(_delta: float) -> void:
	if _trigger_arm_frames <= 0:
		return
	_trigger_arm_frames -= 1
	if _trigger_arm_frames == 0:
		_set_triggers_enabled(true)


func _set_triggers_enabled(enabled: bool) -> void:
	for checkpoint in _checkpoints.values():
		(checkpoint as Checkpoint).set_trigger_enabled(enabled)
	for child in get_children():
		if child is RoomDoor:
			(child as RoomDoor).set_trigger_enabled(enabled)
		elif child is NpcBase:
			(child as NpcBase).set_trigger_enabled(enabled)


func _on_door_exit_requested(target_room: String, target_spawn: String, is_finish: bool) -> void:
	exit_requested.emit(target_room, target_spawn, is_finish)


func _on_checkpoint_activated(checkpoint_id: String, respawn_position: Vector2) -> void:
	checkpoint_activated.emit(checkpoint_id, respawn_position)


func _on_checkpoint_interacted(checkpoint_id: String, respawn_position: Vector2) -> void:
	checkpoint_interacted.emit(checkpoint_id, respawn_position)


func _on_npc_interacted(npc: NpcBase) -> void:
	npc_interacted.emit(npc)


func get_level_bounds() -> Rect2:
	return Rect2(global_position, room_size)


func get_spawn_position(spawn_id: String) -> Vector2:
	if _spawn_points.has(spawn_id):
		return (_spawn_points[spawn_id] as Marker2D).global_position
	push_warning("Room '%s' has no spawn marker '%s'. Using the first marker." % [name, spawn_id])
	if not _spawn_points.is_empty():
		return (_spawn_points.values()[0] as Marker2D).global_position
	return global_position + room_size * 0.5


func get_checkpoint(checkpoint_id: String) -> Checkpoint:
	return _checkpoints.get(checkpoint_id) as Checkpoint


## Lights only the checkpoint that matches the saved id.
func sync_checkpoints(active_checkpoint_id: String) -> void:
	for id in _checkpoints:
		(_checkpoints[id] as Checkpoint).set_active_state(id == active_checkpoint_id)
