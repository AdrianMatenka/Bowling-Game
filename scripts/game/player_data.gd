extends RefCounted
class_name PlayerData

## Runtime data for one participant in a game session.

var player_id: int
var display_name: String
var controller_ip: String
var controller_connected: bool = false

# Kept independent of a specific game mode. Each mode can store its own
# scoring/progress structure here without changing the player identity model.
var game_data: Dictionary = {}


func _init(
	p_player_id: int = 0,
	p_display_name: String = "",
	p_controller_ip: String = ""
) -> void:
	player_id = p_player_id
	display_name = p_display_name.strip_edges()
	controller_ip = p_controller_ip.strip_edges()


func has_valid_identity() -> bool:
	return player_id > 0 and not display_name.is_empty()


func has_controller_address() -> bool:
	return not controller_ip.is_empty()
