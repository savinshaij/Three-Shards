class_name Game
extends Node
## Main game flow: title/start, room loading, checkpoints, death/respawn, pause, restart, finish.
## This node always processes, so it can handle input and fades while the tree is paused.

enum State { TITLE, PLAYING, PAUSED, SETTINGS, CHECKPOINT, DIALOGUE, INVENTORY, TRADE, TRANSITION, COMPLETE }

const LEGACY_ROOMS := [
	"res://scenes/rooms/room_01.tscn",
	"res://scenes/rooms/room_02.tscn",
]

## Old rooms kept intact so you can switch back anytime in the Inspector on Main:
## - "res://scenes/rooms/room_cavern.tscn" (previous per-block CaveBlock room)
## - "res://scenes/rooms/room_01.tscn" (original template room; set use_limbo_visuals = false)
@export_file("*.tscn") var initial_room: String = "res://scenes/rooms/room_labyrinth.tscn"
@export var use_limbo_visuals: bool = true

@onready var _world: Node2D = $World
@onready var _player: Player = $Player
@onready var _camera: GameCamera = $Camera
@onready var _limbo_filter: CanvasLayer = get_node_or_null("LimboFilter") as CanvasLayer
@onready var _hud: Hud = $Hud
@onready var _title_screen: TitleScreen = $TitleScreen
@onready var _pause_menu: PauseMenu = $PauseMenu
@onready var _settings_menu: SettingsMenu = $SettingsMenu
@onready var _checkpoint_menu: CheckpointMenu = $CheckpointMenu
@onready var _dialogue_box: DialogueBox = $DialogueBox
@onready var _inventory_ui: InventoryUI = $InventoryUI
@onready var _trade_popup: TradePopupUI = $TradePopupUI
@onready var _admin_deeds_ui: CanvasLayer = get_node_or_null("AdminDeedsUI") as CanvasLayer
@onready var _complete_screen: CompleteScreen = $CompleteScreen
@onready var _fade_rect: ColorRect = $FadeLayer/FadeRect

var _state: int = State.TITLE
var _room: Room = null
var _current_room_path: String = ""
var _respawn_room: String = ""
var _respawn_spawn: String = "start"
var _active_checkpoint_id: String = ""
var _discovered_checkpoints: Dictionary = {}
var _pending_open_trade: bool = false
var _pending_open_trainer_skills: bool = false
var _admin_prev_paused: bool = false
var _interact_block_frames: int = 0
var _settings_return_to: String = ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_respawn_room = initial_room

	_player.died.connect(_on_player_died)
	_title_screen.start_requested.connect(_on_start_requested)
	_title_screen.settings_requested.connect(_on_settings_requested)
	_pause_menu.resume_requested.connect(_on_resume_requested)
	_pause_menu.restart_requested.connect(_on_restart_requested)
	_pause_menu.settings_requested.connect(_on_settings_requested)
	_pause_menu.title_requested.connect(_on_title_requested)
	_settings_menu.closed.connect(_on_settings_closed)
	_checkpoint_menu.save_requested.connect(_on_checkpoint_save_requested)
	_checkpoint_menu.teleport_requested.connect(_on_checkpoint_teleport_requested)
	_checkpoint_menu.closed.connect(_on_checkpoint_menu_closed)
	_dialogue_box.action_triggered.connect(_on_dialogue_action)
	_dialogue_box.conversation_finished.connect(_on_dialogue_finished)
	_inventory_ui.opened.connect(_on_inventory_opened)
	_inventory_ui.closed.connect(_on_inventory_closed)
	_inventory_ui.item_used.connect(_on_inventory_item_used)
	_inventory_ui.toast_requested.connect(func(msg: String) -> void: _hud.show_toast(msg))
	_trade_popup.closed.connect(_on_trade_popup_closed)
	_trade_popup.toast_requested.connect(func(msg: String) -> void: _hud.show_toast(msg))
	if _admin_deeds_ui != null:
		_admin_deeds_ui.connect("opened", _on_admin_opened)
		_admin_deeds_ui.connect("closed", _on_admin_closed)
	Achievements.unlocked.connect(_on_achievement_unlocked)
	_complete_screen.play_again_requested.connect(_on_restart_requested)
	_complete_screen.title_requested.connect(_on_title_requested)

	_hud.bind_player(_player)
	_camera.set_target(_player)

	# Load the initial room behind the title screen so the title opens over the real level.
	_load_room(initial_room)
	_player.reset_for_room(_resolve_spawn("start"), true)
	_player.lock_for_transition()
	_fade_rect.modulate.a = 0.0
	_camera.snap_to_target()
	_enter_title_mode()


# ---------------------------------------------------------------------------
# State changes
# ---------------------------------------------------------------------------

func _enter_title_mode() -> void:
	_state = State.TITLE
	get_tree().paused = true
	_pause_menu.close()
	_settings_menu.close()
	_checkpoint_menu.close()
	_dialogue_box.close()
	_inventory_ui.close()
	_inventory_ui.set_dock_visible(false)
	_trade_popup.close()
	if _admin_deeds_ui != null:
		_admin_deeds_ui.call("close")
		_admin_deeds_ui.call("set_button_visible", false)
	_complete_screen.close()
	_title_screen.open()


func _on_start_requested() -> void:
	if _state != State.TITLE:
		return
	_title_screen.close()
	_inventory_ui.set_dock_visible(true)
	if _admin_deeds_ui != null:
		_admin_deeds_ui.call("set_button_visible", true)
	get_tree().paused = false
	_player.set_controls_enabled(true)
	_state = State.PLAYING


func _pause_game() -> void:
	if _state != State.PLAYING:
		return
	_state = State.PAUSED
	get_tree().paused = true
	_pause_menu.open()


func _on_resume_requested() -> void:
	_resume_game()


func _resume_game() -> void:
	if _state != State.PAUSED:
		return
	_pause_menu.close()
	get_tree().paused = false
	_state = State.PLAYING


func _on_settings_requested() -> void:
	if _state == State.TITLE:
		_settings_return_to = "title"
		_title_screen.close()
	elif _state == State.PAUSED:
		_settings_return_to = "pause"
		_pause_menu.close()
	else:
		return
	_state = State.SETTINGS
	_settings_menu.open()


func _on_settings_closed() -> void:
	if _state != State.SETTINGS:
		return
	_settings_menu.close()
	if _settings_return_to == "title":
		_state = State.TITLE
		_title_screen.open()
	else:
		_state = State.PAUSED
		_pause_menu.open()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		if _state == State.PLAYING:
			_pause_game()
			get_viewport().set_input_as_handled()
		elif _state == State.PAUSED:
			_resume_game()
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed("inventory"):
		if _state == State.PLAYING:
			_inventory_ui.open()
			get_viewport().set_input_as_handled()
	elif event.is_action_pressed("restart"):
		if _state == State.PLAYING or _state == State.PAUSED or _state == State.COMPLETE:
			_restart_run()
			get_viewport().set_input_as_handled()


func _physics_process(_delta: float) -> void:
	if _interact_block_frames > 0:
		_interact_block_frames -= 1


func _on_restart_requested() -> void:
	_restart_run()


func _restart_run() -> void:
	# Restart returns to the last saved checkpoint (or room start if none saved)
	# while keeping inventory, coins, skills, achievements, and discovered checkpoints.
	if _state == State.TRANSITION or _state == State.TITLE:
		return
	get_tree().paused = false
	_pause_menu.close()
	_settings_menu.close()
	_checkpoint_menu.close()
	_dialogue_box.close()
	_inventory_ui.close()
	_trade_popup.close()
	if _admin_deeds_ui != null:
		_admin_deeds_ui.call("close")
	_complete_screen.close()
	_title_screen.close()
	_camera.set_dialogue_focus(Vector2.ZERO, false)
	_state = State.TRANSITION
	_player.lock_for_transition()

	await _fade_to(1.0, 0.22)
	var target_room := _respawn_room if not _respawn_room.is_empty() else initial_room
	var target_spawn := _respawn_spawn if not _respawn_spawn.is_empty() else "start"
	_inventory_ui.set_dock_visible(true)
	if _admin_deeds_ui != null:
		_admin_deeds_ui.call("set_button_visible", true)
	_load_room(target_room)
	_player.reset_for_room(_resolve_spawn(target_spawn), true)
	_player.set_controls_enabled(false)
	_camera.snap_to_target()
	await _fade_to(0.0, 0.25)
	_player.set_controls_enabled(true)
	_state = State.PLAYING


func _on_title_requested() -> void:
	if _state == State.TRANSITION or _state == State.TITLE:
		return
	get_tree().paused = false
	_pause_menu.close()
	_settings_menu.close()
	_checkpoint_menu.close()
	_dialogue_box.close()
	_inventory_ui.close()
	_trade_popup.close()
	if _admin_deeds_ui != null:
		_admin_deeds_ui.call("close")
	_complete_screen.close()
	_camera.set_dialogue_focus(Vector2.ZERO, false)
	_state = State.TRANSITION
	_player.lock_for_transition()

	await _fade_to(1.0, 0.2)
	_respawn_room = initial_room
	_respawn_spawn = "start"
	_active_checkpoint_id = ""
	_discovered_checkpoints.clear()
	Achievements.reset_all()
	Inventory.reset_all()
	_load_room(initial_room)
	_player.reset_for_room(_resolve_spawn("start"), true)
	_player.lock_for_transition()
	_camera.snap_to_target()
	_fade_rect.modulate.a = 0.0
	_enter_title_mode()


# ---------------------------------------------------------------------------
# Room loading and transitions
# ---------------------------------------------------------------------------

func _load_room(room_path: String) -> void:
	if _room != null and is_instance_valid(_room):
		# Remove the old room right away so its doors and traps stop working during the fade.
		_world.remove_child(_room)
		_room.queue_free()

	var packed := load(room_path) as PackedScene
	if packed == null:
		push_error("Game: could not load room '%s'." % room_path)
		return
	_room = packed.instantiate() as Room
	_world.add_child(_room)
	_current_room_path = room_path
	_room.exit_requested.connect(_on_room_exit_requested)
	_room.checkpoint_activated.connect(_on_checkpoint_activated)
	_room.checkpoint_interacted.connect(_on_checkpoint_interacted)
	_room.npc_interacted.connect(_on_npc_interacted)
	_room.sync_checkpoints(_active_checkpoint_id)
	_hud.set_room_info(_room.room_title, _room.hint)
	_camera.set_bounds(_room.get_level_bounds())
	_apply_visual_mode(room_path)


func _apply_visual_mode(room_path: String) -> void:
	var limbo_active := use_limbo_visuals and not LEGACY_ROOMS.has(room_path)
	if _limbo_filter != null:
		_limbo_filter.visible = limbo_active
	_player.set_limbo_light_enabled(limbo_active)


func _resolve_spawn(spawn_id: String) -> Vector2:
	# A checkpoint id wins over a plain spawn marker.
	var checkpoint := _room.get_checkpoint(spawn_id)
	if checkpoint != null:
		return checkpoint.get_respawn_position()
	return _room.get_spawn_position(spawn_id)


func _on_room_exit_requested(target_room: String, target_spawn: String, is_finish: bool) -> void:
	if _state != State.PLAYING:
		return
	if is_finish or target_room.is_empty():
		_complete_level()
	else:
		_transition_to_room(target_room, target_spawn)


func _transition_to_room(target_room: String, target_spawn: String) -> void:
	_state = State.TRANSITION
	_player.lock_for_transition()

	await _fade_to(1.0, 0.2)
	_load_room(target_room)
	_player.reset_for_room(_resolve_spawn(target_spawn), false)
	_player.set_controls_enabled(false)
	_camera.snap_to_target()
	await _fade_to(0.0, 0.25)
	_player.set_controls_enabled(true)
	_state = State.PLAYING


func _complete_level() -> void:
	_state = State.COMPLETE
	_inventory_ui.close()
	_inventory_ui.set_dock_visible(false)
	_trade_popup.close()
	if _admin_deeds_ui != null:
		_admin_deeds_ui.call("close")
		_admin_deeds_ui.call("set_button_visible", false)
	_player.lock_for_transition()
	get_tree().paused = true
	_complete_screen.open()


# ---------------------------------------------------------------------------
# Checkpoints, death, and respawn
# ---------------------------------------------------------------------------

func _on_checkpoint_activated(checkpoint_id: String, _respawn_position: Vector2) -> void:
	if _room == null:
		return
	_discovered_checkpoints[checkpoint_id] = _current_room_path
	_active_checkpoint_id = checkpoint_id
	_respawn_room = _current_room_path
	_respawn_spawn = checkpoint_id
	_room.sync_checkpoints(checkpoint_id)
	_player.health.restore_full()
	_hud.show_toast("SAVED · HEALTH RESTORED")


func _on_checkpoint_interacted(checkpoint_id: String, _respawn_position: Vector2) -> void:
	if _state != State.PLAYING or _room == null or _interact_block_frames > 0:
		return
	_discovered_checkpoints[checkpoint_id] = _current_room_path
	var ids: Array[String] = []
	for key in _discovered_checkpoints.keys():
		ids.append(str(key))
	var anchor_pos := _player.global_position
	var cp := _room.get_checkpoint(checkpoint_id)
	if cp != null:
		anchor_pos = Vector2(
			maxf(_player.global_position.x, cp.global_position.x),
			minf(_player.global_position.y, cp.global_position.y) - 24.0
		)
	_state = State.CHECKPOINT
	get_tree().paused = true
	_checkpoint_menu.open(checkpoint_id, ids, anchor_pos, true)


func _on_checkpoint_menu_closed() -> void:
	if _state != State.CHECKPOINT:
		return
	_checkpoint_menu.close()
	_interact_block_frames = 6
	get_tree().paused = false
	_state = State.PLAYING


func _on_checkpoint_save_requested(checkpoint_id: String) -> void:
	if _state != State.CHECKPOINT or _room == null:
		return
	_discovered_checkpoints[checkpoint_id] = _current_room_path
	_active_checkpoint_id = checkpoint_id
	_respawn_room = _current_room_path
	_respawn_spawn = checkpoint_id
	_room.sync_checkpoints(checkpoint_id)
	_player.health.restore_full()
	Achievements.unlock("monolith_awakened")
	_checkpoint_menu.close()
	get_tree().paused = false
	_state = State.PLAYING
	_hud.show_toast("SAVED · HEALTH RESTORED")


# ---------------------------------------------------------------------------
# NPC Dialogue, Inventory, Skills, and Achievements
# ---------------------------------------------------------------------------

func _on_npc_interacted(npc: NpcBase) -> void:
	if _state != State.PLAYING or npc == null or _interact_block_frames > 0:
		return
	var convo := npc.build_conversation()
	_pending_open_trade = false
	_pending_open_trainer_skills = false
	_state = State.DIALOGUE
	# Keep the game running during conversations (do NOT pause the tree).
	_player.set_controls_enabled(false)
	_player.velocity.x = 0.0
	_camera.set_dialogue_focus(npc.global_position, true)
	_dialogue_box.start_conversation(
		npc.npc_name,
		convo.get("nodes", {}),
		str(convo.get("start", "start")),
		npc.npc_id,
		npc.get_speech_anchor(),
		true,
		str(convo.get("unlock_on_finish", ""))
	)


func _on_dialogue_action(action_name: String, _speaker_id: String) -> void:
	match action_name:
		"open_trade":
			_pending_open_trade = true
		"sell_azyr":
			var res := Inventory.sell_all_azyr()
			var sold := int(res.get("sold", 0))
			var earned := int(res.get("coins", 0))
			if sold > 0:
				_hud.show_toast("SOLD %d AZYR · +%d COINS" % [sold, earned])
			else:
				_hud.show_toast("NO AZYR TO SELL")
		"open_skills":
			_pending_open_trainer_skills = true


func _on_dialogue_finished(_speaker_id: String) -> void:
	_camera.set_dialogue_focus(Vector2.ZERO, false)
	_interact_block_frames = 6
	if _pending_open_trade:
		_pending_open_trade = false
		_state = State.TRADE
		get_tree().paused = true
		_trade_popup.open_blacksmith("Tarkin", ["mending_vial", "iron_shard"])
		return
	if _pending_open_trainer_skills:
		_pending_open_trainer_skills = false
		_state = State.TRADE
		get_tree().paused = true
		_trade_popup.open_trainer("Marrow")
		return
	if _state == State.DIALOGUE:
		_player.set_controls_enabled(true)
		_state = State.PLAYING


func _on_trade_popup_closed() -> void:
	if _state == State.TRADE:
		_interact_block_frames = 6
		get_tree().paused = false
		_player.set_controls_enabled(true)
		_state = State.PLAYING


func _on_inventory_opened() -> void:
	if _state == State.PLAYING or _state == State.DIALOGUE:
		var was_dialogue := (_state == State.DIALOGUE)
		_state = State.INVENTORY
		get_tree().paused = true
		if was_dialogue:
			_camera.set_dialogue_focus(Vector2.ZERO, false)
			_dialogue_box.close()


func _on_inventory_closed() -> void:
	if _state == State.INVENTORY:
		get_tree().paused = false
		_player.set_controls_enabled(true)
		_state = State.PLAYING


func _on_inventory_item_used(item_id: String) -> void:
	if item_id == "mending_vial":
		if Inventory.remove_item("mending_vial", 1):
			_player.health.heal(2)
			_hud.show_toast("USED MENDING VIAL · +2 HP")


func _on_admin_opened() -> void:
	_admin_prev_paused = get_tree().paused
	get_tree().paused = true


func _on_admin_closed() -> void:
	if _state == State.PLAYING and not _admin_prev_paused:
		get_tree().paused = false


func _on_achievement_unlocked(_id: String, entry: Dictionary) -> void:
	if str(entry.get("category", "")) == "achievement":
		_hud.show_toast("DEED UNLOCKED · " + str(entry.get("title", "")).to_upper())


func _on_checkpoint_teleport_requested(target_checkpoint_id: String) -> void:
	if _state != State.CHECKPOINT or _room == null:
		return
	var target_room := str(_discovered_checkpoints.get(target_checkpoint_id, ""))
	if target_room.is_empty():
		_on_checkpoint_menu_closed()
		return
	_checkpoint_menu.close()
	get_tree().paused = false
	_state = State.TRANSITION
	_player.lock_for_transition()

	await _fade_to(1.0, 0.2)
	if target_room != _current_room_path:
		_load_room(target_room)
	_active_checkpoint_id = target_checkpoint_id
	_respawn_room = target_room
	_respawn_spawn = target_checkpoint_id
	_room.sync_checkpoints(target_checkpoint_id)
	_player.reset_for_room(_resolve_spawn(target_checkpoint_id), false)
	_player.set_controls_enabled(false)
	_camera.snap_to_target()
	await _fade_to(0.0, 0.22)
	_player.set_controls_enabled(true)
	_state = State.PLAYING
	_hud.show_toast("TELEPORTED · " + target_checkpoint_id)


func _on_player_died() -> void:
	if _state != State.PLAYING:
		return
	_state = State.TRANSITION
	_player.set_controls_enabled(false)

	await _player.play_death_and_wait()
	await _fade_to(1.0, 0.3)
	# Always reload the room so enemies, traps, and doors start fresh.
	_load_room(_respawn_room)
	_player.reset_for_room(_resolve_spawn(_respawn_spawn), true)
	_player.set_controls_enabled(false)
	_camera.snap_to_target()
	await _fade_to(0.0, 0.3)
	_player.set_controls_enabled(true)
	_state = State.PLAYING
	var message := "Respawned at checkpoint"
	if _room.get_checkpoint(_respawn_spawn) == null:
		message = "Respawned at room start"
	_hud.show_toast(message)


func _fade_to(alpha: float, duration: float) -> void:
	var tween := create_tween()
	tween.tween_property(_fade_rect, "modulate:a", alpha, duration)
	await tween.finished
