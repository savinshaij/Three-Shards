class_name NpcBase
extends Area2D
## Universal interactive NPC script.
## Supports first-meeting dialogue (tracked via Achievements), repeat conversations,
## replayable intros, branching player responses, and custom action hooks (sell_azyr, open_skills, etc.).
##
## To add a new NPC:
##   1. Instance any sprite with this script attached.
##   2. Set npc_id, npc_name, npc_role, and met_achievement_id in the Inspector.
##   3. Override get_first_dialogue() / get_repeat_dialogue() OR edit the dialogue preset.

signal interacted(npc: NpcBase)

@export var npc_id: String = "npc"
@export var npc_name: String = "Stranger"
@export var npc_role: String = "guide"  ## "guide" | "blacksmith" | "trainer" | custom
@export var met_achievement_id: String = ""
@export var prompt_offset_y: float = -76.0
@export var face_player: bool = true

@onready var _sprite: AnimatedSprite2D = get_node_or_null("AnimatedSprite2D") as AnimatedSprite2D
@onready var _prompt: Sprite2D = get_node_or_null("InteractPrompt") as Sprite2D

var _player_in_range: Player = null
var _prompt_time: float = 0.0
var _trigger_enabled: bool = true


func _ready() -> void:
	collision_layer = 0
	collision_mask = 2  # Player layer
	monitorable = false
	if _sprite != null and _sprite.sprite_frames != null and _sprite.sprite_frames.has_animation("idle"):
		_sprite.play("idle")
	if _prompt != null:
		_prompt.visible = false


func _process(delta: float) -> void:
	if _prompt == null or not _prompt.visible:
		return
	_prompt_time += delta * 4.5
	_prompt.position.y = prompt_offset_y + sin(_prompt_time) * 4.0


func _physics_process(_delta: float) -> void:
	if not _trigger_enabled:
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

	if _player_in_range != null and face_player and _sprite != null:
		_sprite.flip_h = _player_in_range.global_position.x < global_position.x

	if _player_in_range != null and Input.is_action_just_pressed("interact"):
		if _sprite != null and _sprite.sprite_frames.has_animation("greeting"):
			_sprite.play("greeting")
		interacted.emit(self)


func set_trigger_enabled(enabled: bool) -> void:
	_trigger_enabled = enabled
	if not enabled and _prompt != null:
		_prompt.visible = false


func get_speech_anchor() -> Vector2:
	return global_position + Vector2(0.0, prompt_offset_y + 10.0)


func has_met() -> bool:
	return not met_achievement_id.is_empty() and Achievements.is_unlocked(met_achievement_id)


## Returns the dialogue graph + start node + optional unlock flag for this interaction.
func build_conversation() -> Dictionary:
	if not has_met():
		return {
			"nodes": _get_first_dialogue(),
			"start": "start",
			"unlock_on_finish": met_achievement_id,
		}
	return {
		"nodes": _get_repeat_dialogue(),
		"start": "start",
		"unlock_on_finish": "",
	}


func _get_first_dialogue() -> Dictionary:
	match npc_role:
		"guide":
			return {
				"start": {
					"text": "You woke inside the Mirror Labyrinth. Hold tight to what remains of your breath.",
					"next": "line2",
				},
				"line2": {
					"text": "Every beast you fell spills Azyr — bottle it, bring it to Tarkin, and trade blood for silver.",
					"next": "line3",
				},
				"line3": {
					"text": "Just past the monolith waits Marrow. Pay him well, and he will carve sharper strength into your bones.",
					"choices": [
						{ "label": "I understand", "next": "bye" },
						{ "label": "Tell me about the monolith", "next": "monolith" },
					],
				},
				"monolith": {
					"text": "Monoliths anchor your soul. Interact to save, restore your vessels, or leap between any you have awakened.",
					"next": "bye",
				},
				"bye": {
					"text": "Don't let the Labyrinth get into your head.",
				},
			}
		"blacksmith":
			return {
				"start": {
					"text": "Hm. Another shadow dragging itself past my cold anvil.",
					"next": "line2",
				},
				"line2": {
					"text": "Name's Tarkin. I have no use for prayers, but I pay 3 Silver Coins for every bottle of Azyr.",
					"choices": [
						{ "label": "Trade / Sell Azyr", "action": "open_trade" },
						{ "label": "Who are you?", "next": "who" },
						{ "label": "Not yet", "next": "" },
					],
				},
				"who": {
					"text": "Used to forge blades for the hollow ward. Now I melt dark blood into quiet silver.",
				},
			}
		"trainer":
			return {
				"start": {
					"text": "Your stance is brittle, wanderer. The hounds will tear straight through that.",
					"next": "line2",
				},
				"line2": {
					"text": "I am Marrow. Bring me Silver Coins from Tarkin, and I will teach you arts built for surviving the dark.",
					"choices": [
						{ "label": "Show skills", "action": "open_skills" },
						{ "label": "Leave", "next": "" },
					],
				},
			}
	return {
		"start": {
			"text": "The stone remembers your footsteps.",
		}
	}


func _get_repeat_dialogue() -> Dictionary:
	match npc_role:
		"guide":
			var has_sold := Achievements.is_unlocked("first_sale")
			var greeting := "Ah — I see silver clinking in your pouch now. Tarkin never wastes a drop." if has_sold else "Still breathing, wanderer? Remember the road ahead holds sharper teeth."
			return {
				"start": {
					"text": greeting,
					"choices": [
						{ "label": "About the Labyrinth", "next": "lab" },
						{ "label": "About Azyr", "next": "azyr" },
						{ "label": "Replay intro", "next": "replay" },
						{ "label": "Leave", "next": "" },
					],
				},
				"lab": {
					"text": "Stay off the spikes — though the beasts aren't clever enough to respect them either.",
				},
				"azyr": {
					"text": "Check your Inventory on the right anytime to inspect the items you carry.",
				},
				"replay": {
					"text": "You woke inside the Mirror Labyrinth. Gather Azyr from the fallen, sell it to Tarkin, and train with Marrow.",
				},
			}
		"blacksmith":
			var bottles := Inventory.get_item_count("azyr_bottle")
			var greet := "Back already? Smells like %d bottle%s of Azyr on you." % [bottles, "" if bottles == 1 else "s"] if bottles > 0 else "No Azyr yet? Come back once the walls stop dripping quietly."
			return {
				"start": {
					"text": greet,
					"choices": [
						{ "label": "Trade / Sell Azyr", "action": "open_trade" },
						{ "label": "About the forge", "next": "forge" },
						{ "label": "Replay intro", "next": "replay" },
						{ "label": "Leave", "next": "" },
					],
				},
				"forge": {
					"text": "Three coins a bottle. Clean work, no haggling.",
				},
				"replay": {
					"text": "Name's Tarkin. Bring me bottles of Azyr and I'll turn dark blood into Silver Coins.",
				},
			}
		"trainer":
			var learned := Achievements.is_unlocked("first_skill")
			var greet := "Good — your blade carries my lessons now. Ready for another?" if learned else "Got coin yet? Strength isn't handed out in the dark."
			return {
				"start": {
					"text": greet,
					"choices": [
						{ "label": "Learn / Toggle Skills", "action": "open_skills" },
						{ "label": "Combat advice", "next": "advice" },
						{ "label": "Replay intro", "next": "replay" },
						{ "label": "Leave", "next": "" },
					],
				},
				"advice": {
					"text": "Dash through telegraphs, let spikes bleed the hounds, and return here anytime to toggle your learned skills.",
				},
				"replay": {
					"text": "I am Marrow. Bring Silver Coins from Tarkin, and I will teach you arts built for surviving the dark.",
				},
			}
	return {
		"start": {
			"text": "We have spoken before.",
		}
	}
