extends Node
## Global progression, achievement, flag, and skill-tracking autoload.
## Accessible everywhere as `Achievements`.
##
## Examples:
##   Achievements.unlock("met_guide_vaelen")
##   if Achievements.is_unlocked("met_guide_vaelen"): ...
##   if Achievements.is_skill_enabled("skill_double_jump"): ...

signal unlocked(id: String, entry: Dictionary)
signal skill_toggled(skill_id: String, enabled: bool)
signal changed

## Add new achievements, hidden flags, or trainable skills here.
## category: "achievement" | "flag" | "skill"
## hidden: true keeps the entry hidden in the Achievements UI until unlocked.
const DEFAULT_ENTRIES: Array[Dictionary] = [
	# --- Hidden Progression Flags (NPC meetings, world state) ---
	{
		"id": "met_guide_vaelen",
		"title": "Voice in the Ash",
		"description": "Spoke with Vaelen, the Ash-Bound Guide.",
		"category": "flag",
		"hidden": true,
		"coin_cost": 0,
	},
	{
		"id": "met_blacksmith_tarkin",
		"title": "Cold Anvil",
		"description": "Met Tarkin at the silent forge.",
		"category": "flag",
		"hidden": true,
		"coin_cost": 0,
	},
	{
		"id": "met_trainer_marrow",
		"title": "Oath of Iron",
		"description": "Found Marrow, the Bladewarden.",
		"category": "flag",
		"hidden": true,
		"coin_cost": 0,
	},
	# --- Hidden Achievements ---
	{
		"id": "first_kill",
		"title": "Silence the Stalker",
		"description": "Felled your first creature inside the Labyrinth.",
		"category": "achievement",
		"hidden": true,
		"coin_cost": 0,
	},
	{
		"id": "first_azyr",
		"title": "First Drop",
		"description": "Collected a bottle of Azyr.",
		"category": "achievement",
		"hidden": true,
		"coin_cost": 0,
	},
	{
		"id": "azyr_hoarder",
		"title": "Vessel of Many",
		"description": "Carried five bottles of Azyr at once.",
		"category": "achievement",
		"hidden": true,
		"coin_cost": 0,
	},
	{
		"id": "first_sale",
		"title": "Coin for Blood",
		"description": "Sold Azyr to Tarkin for Silver Coins.",
		"category": "achievement",
		"hidden": true,
		"coin_cost": 0,
	},
	{
		"id": "first_skill",
		"title": "Lesson in Ash",
		"description": "Learned a technique from Marrow.",
		"category": "achievement",
		"hidden": true,
		"coin_cost": 0,
	},
	{
		"id": "monolith_awakened",
		"title": "Anchor of Bone",
		"description": "Bound your breath to a checkpoint monolith.",
		"category": "achievement",
		"hidden": true,
		"coin_cost": 0,
	},
	# --- Trainable Skills (stored in the same global system) ---
	{
		"id": "skill_double_jump",
		"title": "Ash Step",
		"description": "Jump a second time in midair.",
		"category": "skill",
		"hidden": false,
		"coin_cost": 6,
	},
	{
		"id": "skill_swift_dash",
		"title": "Pale Gale",
		"description": "Faster shadow dash with a shorter cooldown.",
		"category": "skill",
		"hidden": false,
		"coin_cost": 8,
	},
	{
		"id": "skill_heavy_slash",
		"title": "Rend",
		"description": "Your blade deals 2 damage instead of 1.",
		"category": "skill",
		"hidden": false,
		"coin_cost": 10,
	},
	{
		"id": "skill_vital_vessel",
		"title": "Sanguine Vessel",
		"description": "Adds +2 maximum health vessels.",
		"category": "skill",
		"hidden": false,
		"coin_cost": 12,
	},
]

var _registry: Dictionary = {}
var _order: Array[String] = []
var _unlocked: Dictionary = {}
var _skill_enabled: Dictionary = {}


func _ready() -> void:
	for entry in DEFAULT_ENTRIES:
		register_entry(entry)


## Register a new achievement, flag, or skill at runtime from any script.
func register_entry(entry: Dictionary) -> void:
	var id := str(entry.get("id", ""))
	if id.is_empty():
		return
	if not _registry.has(id):
		_order.append(id)
	_registry[id] = entry.duplicate(true)


func unlock(id: String) -> bool:
	if id.is_empty():
		return false
	if not _registry.has(id):
		register_entry({
			"id": id,
			"title": id,
			"description": "",
			"category": "flag",
			"hidden": true,
			"coin_cost": 0,
		})
	if _unlocked.has(id):
		return false
	_unlocked[id] = true
	var entry: Dictionary = _registry[id]
	if str(entry.get("category", "")) == "skill":
		_skill_enabled[id] = true
		skill_toggled.emit(id, true)
	unlocked.emit(id, entry)
	changed.emit()
	return true


func is_unlocked(id: String) -> bool:
	return _unlocked.has(id)


## Alias for readable NPC/world condition checks.
func has_flag(id: String) -> bool:
	return _unlocked.has(id)


func learn_skill(skill_id: String) -> bool:
	var newly := unlock(skill_id)
	if not _skill_enabled.has(skill_id):
		_skill_enabled[skill_id] = true
		skill_toggled.emit(skill_id, true)
	if newly:
		unlock("first_skill")
	return newly


func has_skill(skill_id: String) -> bool:
	return is_unlocked(skill_id)


func is_skill_enabled(skill_id: String) -> bool:
	return _unlocked.has(skill_id) and bool(_skill_enabled.get(skill_id, false))


func set_skill_enabled(skill_id: String, enabled: bool) -> void:
	if not _unlocked.has(skill_id):
		return
	if bool(_skill_enabled.get(skill_id, false)) == enabled:
		return
	_skill_enabled[skill_id] = enabled
	skill_toggled.emit(skill_id, enabled)
	changed.emit()


func toggle_skill(skill_id: String) -> bool:
	if not _unlocked.has(skill_id):
		return false
	var next := not bool(_skill_enabled.get(skill_id, false))
	set_skill_enabled(skill_id, next)
	return next


func get_entry(id: String) -> Dictionary:
	return _registry.get(id, {})


func get_all_skills() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id in _order:
		var entry: Dictionary = _registry[id]
		if str(entry.get("category", "")) == "skill":
			out.append(entry)
	return out


## Returns achievements shown in the Deeds tab.
## Most remain hidden until unlocked so players aren't spoiled.
func get_visible_achievements() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id in _order:
		var entry: Dictionary = _registry[id]
		var cat := str(entry.get("category", ""))
		if cat != "achievement":
			continue
		if _unlocked.has(id) or not bool(entry.get("hidden", true)):
			out.append(entry)
	return out


func get_hidden_locked_count() -> int:
	var count := 0
	for id in _order:
		var entry: Dictionary = _registry[id]
		if str(entry.get("category", "")) == "achievement" and bool(entry.get("hidden", true)) and not _unlocked.has(id):
			count += 1
	return count


func get_unlocked_achievement_count() -> int:
	var count := 0
	for id in _order:
		var entry: Dictionary = _registry[id]
		if str(entry.get("category", "")) == "achievement" and _unlocked.has(id):
			count += 1
	return count


## Returns every registered entry (achievements, flags, skills), including hidden and locked ones.
## Used by the removable dev-only AdminDeedsUI panel.
func get_all_entries() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for id in _order:
		out.append(_registry[id])
	return out


func force_set_unlocked(id: String, value: bool) -> void:
	if id.is_empty():
		return
	if value:
		unlock(id)
	elif _unlocked.has(id):
		_unlocked.erase(id)
		_skill_enabled.erase(id)
		var entry: Dictionary = _registry.get(id, {})
		if str(entry.get("category", "")) == "skill":
			skill_toggled.emit(id, false)
		changed.emit()


func reset_all() -> void:
	_unlocked.clear()
	_skill_enabled.clear()
	changed.emit()
