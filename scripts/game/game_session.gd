extends Node

signal session_started

## Holds the configuration and turn order for one game session.
## It deliberately does not create UI or open controller connections.

const MIN_PLAYERS: int = 1
const MAX_PLAYERS: int = 4

var players: Array[PlayerData] = []
var game_mode_id: StringName = &"classic_bowling"
var current_player_index: int = 0
var is_started: bool = false

var _next_player_id: int = 1


func add_player(display_name: String, controller_ip: String) -> PlayerData:
	if is_started or players.size() >= MAX_PLAYERS:
		return null

	var clean_name := display_name.strip_edges()
	var clean_ip := controller_ip.strip_edges()

	if clean_name.is_empty() or clean_ip.is_empty():
		return null

	if _has_duplicate_name(clean_name) or _has_duplicate_ip(clean_ip):
		return null

	var player := PlayerData.new(_next_player_id, clean_name, clean_ip)
	_next_player_id += 1
	players.append(player)
	return player


func remove_player(player_id: int) -> bool:
	if is_started:
		return false

	for index in range(players.size()):
		if players[index].player_id == player_id:
			players.remove_at(index)
			if players.is_empty():
				current_player_index = 0
			else:
				current_player_index = posmod(current_player_index, players.size())
			return true

	return false


func get_player(player_id: int) -> PlayerData:
	for player in players:
		if player.player_id == player_id:
			return player
	return null


func get_current_player() -> PlayerData:
	if players.is_empty():
		return null
	return players[current_player_index]


func advance_turn() -> PlayerData:
	if players.is_empty():
		return null

	current_player_index = (current_player_index + 1) % players.size()
	return get_current_player()


func start() -> bool:
	if is_started or players.size() < MIN_PLAYERS or players.size() > MAX_PLAYERS:
		return false

	for player in players:
		if not player.has_valid_identity() or not _is_valid_ipv4(player.controller_ip):
			return false

	is_started = true
	current_player_index = 0
	session_started.emit()
	return true


func set_current_player(index: int) -> void:
	if players.is_empty():
		current_player_index = 0
		return
	current_player_index = posmod(index, players.size())


func _is_valid_ipv4(address: String) -> bool:
	var parts := address.split(".", false)
	if parts.size() != 4:
		return false

	for part in parts:
		if part.is_empty() or not part.is_valid_int():
			return false
		for character in part:
			if not character.is_valid_int():
				return false
		if part.length() > 1 and part.begins_with("0"):
			return false
		var octet := int(part)
		if octet < 0 or octet > 255:
			return false

	return true


func reset() -> void:
	players.clear()
	game_mode_id = &"classic_bowling"
	current_player_index = 0
	is_started = false
	_next_player_id = 1


func _has_duplicate_name(candidate: String) -> bool:
	for player in players:
		if player.display_name.to_lower() == candidate.to_lower():
			return true
	return false


func _has_duplicate_ip(candidate: String) -> bool:
	for player in players:
		if player.controller_ip == candidate:
			return true
	return false
