extends Node
## Global currency and inventory autoload.
## Accessible everywhere as `Inventory`.
## Tracks Silver Coins and items (starting with Azyr bottles dropped by enemies).

signal inventory_changed
signal coins_changed(amount: int)

const AZYR_SELL_VALUE := 3

## Item catalog. Add more items here and they automatically appear in the square-slot inventory.
const ITEMS: Dictionary = {
	"azyr_bottle": {
		"id": "azyr_bottle",
		"name": "Azyr Bottle",
		"icon": "res://assets/art/currency/Red Potion/01.png",
		"desc": "Demon blood — dropped by slain enemies and traded with Tarkin for 3 Silver Coins.",
		"sell_value": AZYR_SELL_VALUE,
	},
	"mending_vial": {
		"id": "mending_vial",
		"name": "Mending Vial",
		"icon": "res://assets/art/currency/Red Potion/03.png",
		"desc": "Healing tonic — bought from Tarkin and used to restore 2 health.",
		"sell_value": 2,
		"buy_price": 5,
		"usable": true,
	},
	"iron_shard": {
		"id": "iron_shard",
		"name": "Iron Shard",
		"icon": "res://assets/art/currency/Coin Effect/01.png",
		"desc": "Forging sliver — bought from Tarkin and saved for future upgrades.",
		"sell_value": 4,
		"buy_price": 8,
		"usable": false,
	},
	"silver_coin": {
		"id": "silver_coin",
		"name": "Silver Coin",
		"icon": "res://assets/art/currency/Silver Coin/01.png",
		"desc": "Labyrinth currency — earned from Tarkin and spent with Marrow to learn skills.",
		"sell_value": 0,
	},
}

var coins: int = 0
var _items: Dictionary = {}
var _dropped_enemies: Dictionary = {}


func add_item(item_id: String, amount: int = 1) -> void:
	if amount <= 0 or item_id.is_empty():
		return
	var next := int(_items.get(item_id, 0)) + amount
	_items[item_id] = next
	if item_id == "azyr_bottle":
		Achievements.unlock("first_azyr")
		if next >= 5:
			Achievements.unlock("azyr_hoarder")
	inventory_changed.emit()


func remove_item(item_id: String, amount: int = 1) -> bool:
	if amount <= 0:
		return false
	var current := int(_items.get(item_id, 0))
	if current < amount:
		return false
	var next := current - amount
	if next <= 0:
		_items.erase(item_id)
	else:
		_items[item_id] = next
	inventory_changed.emit()
	return true


func get_item_count(item_id: String) -> int:
	if item_id == "silver_coin":
		return coins
	return int(_items.get(item_id, 0))


func get_item_info(item_id: String) -> Dictionary:
	return ITEMS.get(item_id, {})


func get_owned_item_ids() -> Array[String]:
	var out: Array[String] = []
	for key in ITEMS.keys():
		var id := str(key)
		if id == "silver_coin":
			if coins > 0:
				out.append(id)
			continue
		if int(_items.get(id, 0)) > 0:
			out.append(id)
	return out


func add_coins(amount: int) -> void:
	if amount <= 0:
		return
	coins += amount
	coins_changed.emit(coins)
	inventory_changed.emit()


func spend_coins(amount: int) -> bool:
	if amount <= 0 or coins < amount:
		return false
	coins -= amount
	coins_changed.emit(coins)
	inventory_changed.emit()
	return true


func get_coins() -> int:
	return coins


func sell_item(item_id: String, amount: int) -> int:
	if amount <= 0 or item_id == "silver_coin":
		return 0
	var info := get_item_info(item_id)
	var unit_value := int(info.get("sell_value", 0))
	if unit_value <= 0:
		return 0
	var available := int(_items.get(item_id, 0))
	var qty := mini(amount, available)
	if qty <= 0:
		return 0
	remove_item(item_id, qty)
	var earned := qty * unit_value
	coins += earned
	if item_id == "azyr_bottle":
		Achievements.unlock("first_sale")
	coins_changed.emit(coins)
	inventory_changed.emit()
	return earned


func buy_item(item_id: String, amount: int, unit_price: int) -> bool:
	if amount <= 0 or unit_price <= 0:
		return false
	var total := amount * unit_price
	if not spend_coins(total):
		return false
	add_item(item_id, amount)
	return true


func sell_all_azyr() -> Dictionary:
	var count := int(_items.get("azyr_bottle", 0))
	if count <= 0:
		return { "sold": 0, "coins": 0 }
	var earned := sell_item("azyr_bottle", count)
	return { "sold": count, "coins": earned }


func has_enemy_dropped(enemy_key: String) -> bool:
	return _dropped_enemies.has(enemy_key)


func mark_enemy_dropped(enemy_key: String) -> void:
	if not enemy_key.is_empty():
		_dropped_enemies[enemy_key] = true


func reset_all() -> void:
	coins = 0
	_items.clear()
	_dropped_enemies.clear()
	coins_changed.emit(coins)
	inventory_changed.emit()
