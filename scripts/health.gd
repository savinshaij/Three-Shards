class_name Health
extends Node
## Reusable health component. Add it as a child of any node that can take damage.

signal health_changed(current: int, maximum: int)
signal damaged(amount: int)
signal healed(amount: int)
signal died

@export var max_health: int = 5

var current: int = 0


func _ready() -> void:
	max_health = maxi(max_health, 1)
	current = max_health
	health_changed.emit(current, max_health)


func take_damage(amount: int) -> bool:
	if amount <= 0 or current <= 0:
		return false
	current = maxi(current - amount, 0)
	health_changed.emit(current, max_health)
	damaged.emit(amount)
	if current == 0:
		died.emit()
	return true


func heal(amount: int) -> void:
	if amount <= 0 or current <= 0:
		return
	_set_current(mini(current + amount, max_health))


func restore_full() -> void:
	_set_current(max_health)


func is_alive() -> bool:
	return current > 0


func _set_current(value: int) -> void:
	var previous := current
	current = value
	if current == previous:
		return
	health_changed.emit(current, max_health)
	if current > previous:
		healed.emit(current - previous)
