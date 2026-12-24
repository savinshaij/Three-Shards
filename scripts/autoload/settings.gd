extends Node
## Global game settings autoload.
## Accessible everywhere as `Settings`.

signal player_skin_changed(skin_id: String)

const CONFIG_PATH := "user://settings.cfg"
const SKIN_NEW := "new"
const SKIN_OLD := "old"

var player_skin: String = SKIN_NEW


func _ready() -> void:
	_load_settings()


func get_player_skin() -> String:
	return player_skin


func set_player_skin(skin_id: String) -> void:
	var normalized := SKIN_OLD if skin_id == SKIN_OLD else SKIN_NEW
	if player_skin == normalized:
		return
	player_skin = normalized
	_save_settings()
	player_skin_changed.emit(player_skin)


func _load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(CONFIG_PATH) != OK:
		return
	var saved := str(cfg.get_value("player", "skin", SKIN_NEW))
	player_skin = SKIN_OLD if saved == SKIN_OLD else SKIN_NEW


func _save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("player", "skin", player_skin)
	cfg.save(CONFIG_PATH)
