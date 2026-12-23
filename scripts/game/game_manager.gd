extends Node

enum GameState {
	READY,
	ROLLING,
	RESOLVING,
	GAME_OVER
}

@export_group("Throw Resolution")
@export_range(1.0, 30.0, 0.5) var maximum_throw_duration: float = 15.0
@export_range(0.5, 10.0, 0.1) var delay_after_reaching_pin_deck: float = 3.0
@export_range(0.0, 1.0, 0.01) var pin_deck_detection_offset: float = 0.2

@export_group("Controller")
@export var aim_angle_step_degrees: float = 0.1
@export var maximum_aim_angle_degrees: float = 3.0
@export var lane_half_width_for_aim: float = 0.49

@onready var ball = $"../BowlingBall"
@onready var pin_formation = $"../PinFormation"
@onready var bowling_controller = $"../BowlingController"
@onready var aim_indicator = $"../AimIndicator"
@onready var camera = $"../MainCamera"

var game_state: GameState = GameState.READY

var frame_number: int = 1
var throw_number: int = 1
var pins_before_throw: int = 10
var throw_elapsed_time: float = 0.0
var time_since_ball_reached_pin_deck: float = 0.0
var ball_reached_pin_deck: bool = false

var prepared_aim_angle_degrees: float = 0.0
var player_scores: Array[BowlingScore] = []
var tenth_first_rolls: Array[int] = []
var tenth_second_rolls: Array[int] = []
var players_completed_frame: int = 0
var _session_initialized: bool = false

var _turn_panel: PanelContainer
var _turn_label: Label


func _ready() -> void:
	GameSessionData.session_started.connect(_on_game_session_started)
	bowling_controller.position_axis_changed.connect(_on_position_axis_changed)
	bowling_controller.aim_mode_changed.connect(_on_aim_mode_changed)
	bowling_controller.aim_adjusted.connect(_on_aim_adjusted)
	bowling_controller.zoom_toggle_requested.connect(_on_zoom_toggle_requested)
	bowling_controller.throw_preparation_started.connect(_on_throw_preparation_started)
	bowling_controller.throw_requested.connect(_on_throw_requested)
	ball.manual_reset_requested.connect(_on_manual_ball_reset_requested)

	ball.aim_angle_radians = deg_to_rad(prepared_aim_angle_degrees)
	aim_indicator.set_aim_angle(ball.aim_angle_radians)
	aim_indicator.set_aiming(false)
	_create_turn_hud()
	_turn_panel.visible = false
	set_physics_process(false)

	# Supports running the gameplay scene directly during development.
	if GameSessionData.is_started:
		_initialize_game_session()


func _on_game_session_started() -> void:
	_initialize_game_session()


func _initialize_game_session() -> void:
	if _session_initialized:
		return
	if GameSessionData.players.is_empty():
		push_error("Cannot initialize bowling game without players.")
		return

	_session_initialized = true
	player_scores.clear()
	tenth_first_rolls.clear()
	tenth_second_rolls.clear()
	players_completed_frame = 0

	for _player in GameSessionData.players:
		player_scores.append(BowlingScore.new())
		tenth_first_rolls.append(0)
		tenth_second_rolls.append(0)

	GameSessionData.set_current_player(0)
	ball.aim_angle_radians = deg_to_rad(prepared_aim_angle_degrees)
	_turn_panel.visible = true
	_update_turn_hud()
	set_physics_process(true)

	var first_player: PlayerData = GameSessionData.get_current_player()
	bowling_controller.connect_to_player(first_player.controller_ip)

	print("============================")
	print("BOWLING GAME STARTED")
	print("Players: ", GameSessionData.players.size())
	print("First player: ", first_player.display_name)
	print("============================")


func _physics_process(delta: float) -> void:
	match game_state:
		GameState.READY:
			check_for_launch()
		GameState.ROLLING:
			update_throw_resolution(delta)
		GameState.RESOLVING:
			pass
		GameState.GAME_OVER:
			pass


func check_for_launch() -> void:
	if ball.has_launched:
		ball.dpad_movement_axis = 0.0
		bowling_controller.set_aim_mode(false)
		aim_indicator.set_aiming(false)
		game_state = GameState.ROLLING
		reset_throw_tracking()
		_update_turn_hud()
		print(
			"Player ", GameSessionData.get_current_player().display_name,
			" | Frame ", frame_number, " | Throw ", throw_number, " started"
		)


func reset_throw_tracking() -> void:
	throw_elapsed_time = 0.0
	time_since_ball_reached_pin_deck = 0.0
	ball_reached_pin_deck = false


func update_throw_resolution(delta: float) -> void:
	throw_elapsed_time += delta
	var pin_deck_end_z = pin_formation.global_position.z + pin_deck_detection_offset

	if not ball_reached_pin_deck and ball.global_position.z <= pin_deck_end_z:
		ball_reached_pin_deck = true
		time_since_ball_reached_pin_deck = 0.0
		print("Ball reached the pin deck. End-of-lane timer started.")
	elif ball_reached_pin_deck:
		time_since_ball_reached_pin_deck += delta

	var standing_pins = pin_formation.get_standing_pins()

	if standing_pins == 0:
		print("Throw ended: all pins knocked down.")
		resolve_throw()
		return

	if throw_elapsed_time >= maximum_throw_duration:
		print("Throw ended: maximum duration reached.")
		resolve_throw()
		return

	if ball_reached_pin_deck and time_since_ball_reached_pin_deck >= delay_after_reaching_pin_deck:
		print("Throw ended: end-of-lane delay elapsed.")
		resolve_throw()


func stop_all_objects() -> void:
	ball.linear_velocity = Vector3.ZERO
	ball.angular_velocity = Vector3.ZERO
	ball.sleeping = true

	for pin in pin_formation.pins:
		if not is_instance_valid(pin):
			continue
		pin.linear_velocity = Vector3.ZERO
		pin.angular_velocity = Vector3.ZERO
		pin.sleeping = true


func resolve_throw() -> void:
	game_state = GameState.RESOLVING
	stop_all_objects()

	var standing_pins = pin_formation.get_standing_pins()
	var knocked_down = clampi(pins_before_throw - standing_pins, 0, pins_before_throw)
	var player_index := GameSessionData.current_player_index
	var current_player: PlayerData = GameSessionData.get_current_player()

	player_scores[player_index].record_roll(knocked_down)

	print("----------------------------")
	print("Player: ", current_player.display_name)
	print("Frame: ", frame_number, " / 10")
	print("Throw: ", throw_number)
	print("Knocked down: ", knocked_down)
	print("Standing: ", standing_pins)
	print("Player score: ", player_scores[player_index].calculate_score())
	print("----------------------------")

	if frame_number == 10:
		await resolve_tenth_frame(knocked_down, standing_pins)
	else:
		await resolve_normal_frame(knocked_down, standing_pins)


func resolve_normal_frame(knocked_down: int, standing_pins: int) -> void:
	pin_formation.remove_fallen_pins()
	ball.reset_ball()
	reset_aim_direction()

	if throw_number == 1 and knocked_down == 10:
		print("STRIKE by ", GameSessionData.get_current_player().display_name, "!")
		await complete_current_player_frame()
		return

	if throw_number == 1:
		throw_number = 2
		pins_before_throw = standing_pins
		game_state = GameState.READY
		_update_turn_hud()
		print("Second throw ready for ", GameSessionData.get_current_player().display_name)
		return

	if standing_pins == 0:
		print("SPARE!")
	else:
		print("OPEN FRAME")

	await complete_current_player_frame()


func resolve_tenth_frame(knocked_down: int, standing_pins: int) -> void:
	var player_index := GameSessionData.current_player_index

	if throw_number == 1:
		tenth_first_rolls[player_index] = knocked_down
		if knocked_down == 10:
			print("TENTH FRAME: STRIKE!")
			await pin_formation.reset_formation()
			pins_before_throw = 10
		else:
			pin_formation.remove_fallen_pins()
			pins_before_throw = standing_pins

		ball.reset_ball()
		reset_aim_direction()
		throw_number = 2
		game_state = GameState.READY
		_update_turn_hud()
		print("Tenth frame: second throw ready for ", GameSessionData.get_current_player().display_name)
		return

	if throw_number == 2:
		tenth_second_rolls[player_index] = knocked_down
		pin_formation.remove_fallen_pins()
		ball.reset_ball()
		reset_aim_direction()

		if tenth_first_rolls[player_index] == 10:
			throw_number = 3
			if knocked_down == 10:
				await pin_formation.reset_formation()
				pins_before_throw = 10
			else:
				pins_before_throw = standing_pins
			game_state = GameState.READY
			_update_turn_hud()
			print("Tenth frame: bonus throw ready for ", GameSessionData.get_current_player().display_name)
			return

		if tenth_first_rolls[player_index] + tenth_second_rolls[player_index] == 10:
			print("TENTH FRAME: SPARE!")
			await pin_formation.reset_formation()
			pins_before_throw = 10
			throw_number = 3
			game_state = GameState.READY
			_update_turn_hud()
			print("Tenth frame: bonus throw ready for ", GameSessionData.get_current_player().display_name)
			return

		await complete_current_player_game()
		return

	# The third throw is the final bonus ball in the tenth frame.
	pin_formation.remove_fallen_pins()
	ball.reset_ball()
	reset_aim_direction()
	await complete_current_player_game()


func complete_current_player_frame() -> void:
	players_completed_frame += 1
	if players_completed_frame >= GameSessionData.players.size():
		players_completed_frame = 0
		if frame_number >= 10:
			finish_game()
		else:
			await advance_frame()
		return

	await prepare_next_player()


func complete_current_player_game() -> void:
	players_completed_frame += 1
	if players_completed_frame >= GameSessionData.players.size():
		finish_game()
		return

	await prepare_next_player()


func prepare_next_player() -> void:
	GameSessionData.advance_turn()
	ball.reset_ball()
	reset_aim_direction()
	await pin_formation.reset_formation()

	pins_before_throw = 10
	throw_number = 1
	game_state = GameState.READY
	reset_throw_tracking()

	var next_player: PlayerData = GameSessionData.get_current_player()
	bowling_controller.connect_to_player(next_player.controller_ip)
	_update_turn_hud()
	print("Next player: ", next_player.display_name, " | controller: ", next_player.controller_ip)


func advance_frame() -> void:
	await pin_formation.reset_formation()
	GameSessionData.set_current_player(0)

	frame_number += 1
	throw_number = 1
	pins_before_throw = 10
	ball.reset_ball()
	reset_aim_direction()
	game_state = GameState.READY
	reset_throw_tracking()

	var first_player: PlayerData = GameSessionData.get_current_player()
	bowling_controller.connect_to_player(first_player.controller_ip)
	_update_turn_hud()

	print("============================")
	print("NEW FRAME: ", frame_number, " / 10")
	print("Starting player: ", first_player.display_name)
	print("============================")


func finish_game() -> void:
	game_state = GameState.GAME_OVER
	print("")
	print("================================")
	print("          GAME OVER")
	print("================================")

	for index in range(GameSessionData.players.size()):
		var player: PlayerData = GameSessionData.players[index]
		var final_score := player_scores[index].calculate_score()
		print(player.display_name, ": ", final_score)

	print("================================")
	if _turn_label != null:
		_turn_label.text = "PARTIA ZAKOŃCZONA  ·  WYNIKI W KONSOLI"


func reset_aim_direction() -> void:
	prepared_aim_angle_degrees = 0.0
	ball.aim_angle_radians = 0.0
	aim_indicator.set_aim_angle(0.0)


func _create_turn_hud() -> void:
	var layer := CanvasLayer.new()
	layer.name = "TurnHUD"
	add_child(layer)

	_turn_panel = PanelContainer.new()
	_turn_panel.anchor_left = 0.5
	_turn_panel.anchor_right = 0.5
	_turn_panel.offset_left = -230.0
	_turn_panel.offset_right = 230.0
	_turn_panel.offset_top = 18.0
	_turn_panel.offset_bottom = 76.0

	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.035, 0.065, 0.095, 0.92)
	style.border_color = Color(0.08, 0.72, 0.70, 0.9)
	style.set_border_width_all(1)
	style.set_corner_radius_all(10)
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	_turn_panel.add_theme_stylebox_override("panel", style)
	layer.add_child(_turn_panel)

	_turn_label = Label.new()
	_turn_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_turn_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_turn_label.add_theme_font_size_override("font_size", 15)
	_turn_label.add_theme_color_override("font_color", Color("#f3f6f8"))
	_turn_panel.add_child(_turn_label)


func _update_turn_hud() -> void:
	if _turn_label == null or GameSessionData.players.is_empty():
		return

	if game_state == GameState.GAME_OVER:
		_turn_label.text = "PARTIA ZAKOŃCZONA"
		return

	var player_index := GameSessionData.current_player_index
	var player: PlayerData = GameSessionData.get_current_player()
	var score_value := player_scores[player_index].calculate_score()
	_turn_label.text = "%s  ·  GRACZ %d/%d  ·  RUNDA %d/10  ·  RZUT %d  ·  %d PKT" % [
		player.display_name,
		player_index + 1,
		GameSessionData.players.size(),
		frame_number,
		throw_number,
		score_value
	]


func _on_position_axis_changed(axis: float) -> void:
	if game_state != GameState.READY or ball.has_launched:
		ball.dpad_movement_axis = 0.0
		return
	ball.dpad_movement_axis = axis


func _on_zoom_toggle_requested() -> void:
	camera.toggle_manual_zoom()


func _on_throw_preparation_started() -> void:
	camera.set_manual_zoom(false)


func _on_aim_mode_changed(enabled: bool) -> void:
	if enabled and (game_state != GameState.READY or ball.has_launched):
		bowling_controller.set_aim_mode(false)
		return

	aim_indicator.set_aiming(enabled)
	if enabled:
		aim_indicator.set_aim_angle(ball.aim_angle_radians)


func _on_aim_adjusted(direction: int) -> void:
	if game_state != GameState.READY or ball.has_launched:
		return

	var distance_to_pins = maxf(
		absf(ball.global_position.z - pin_formation.global_position.z),
		1.0
	)
	var maximum_left_angle = minf(
		maximum_aim_angle_degrees,
		rad_to_deg(atan2(lane_half_width_for_aim + ball.global_position.x, distance_to_pins))
	)
	var maximum_right_angle = minf(
		maximum_aim_angle_degrees,
		rad_to_deg(atan2(lane_half_width_for_aim - ball.global_position.x, distance_to_pins))
	)

	prepared_aim_angle_degrees = clampf(
		prepared_aim_angle_degrees + direction * aim_angle_step_degrees,
		-maximum_left_angle,
		maximum_right_angle
	)
	ball.aim_angle_radians = deg_to_rad(prepared_aim_angle_degrees)
	aim_indicator.set_aim_angle(ball.aim_angle_radians)
	print("Aim angle: ", prepared_aim_angle_degrees, " degrees")


func _on_throw_requested(strength: float, hook: float) -> void:
	if game_state != GameState.READY:
		print("Throw ignored: game is not ready.")
		return
	if ball.has_launched:
		print("Throw ignored: ball is already launched.")
		return

	bowling_controller.set_aim_mode(false)
	ball.dpad_movement_axis = 0.0
	print("Player: ", GameSessionData.get_current_player().display_name)
	print("Phone throw strength: ", strength)
	print("Phone hook amount: ", hook)
	print("Aim angle: ", prepared_aim_angle_degrees, " degrees")
	ball.launch(strength, hook)


func _on_manual_ball_reset_requested() -> void:
	bowling_controller.set_aim_mode(false)
	aim_indicator.set_aiming(false)
	ball.dpad_movement_axis = 0.0
	reset_aim_direction()

	if game_state == GameState.ROLLING:
		game_state = GameState.READY
		reset_throw_tracking()
		_update_turn_hud()
		print("Throw cancelled. Ball reset. Ready for another throw.")
