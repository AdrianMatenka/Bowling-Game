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

var _scorecard_layer: CanvasLayer
var _scorecard_panel: PanelContainer
var _scorecard_content: VBoxContainer
var _game_over_screen_layer: CanvasLayer
var _game_over_choice_locked: bool = false

var _bottom_hud_layer: CanvasLayer
var _speed_panel: PanelContainer
var _speed_label: Label
var _pin_map_panel: PanelContainer
var _pin_dot_styles: Dictionary = {}
var _celebration_layer: CanvasLayer
var _celebration_tween: Tween


func _ready() -> void:
	GameSessionData.session_started.connect(_on_game_session_started)
	bowling_controller.position_axis_changed.connect(_on_position_axis_changed)
	bowling_controller.aim_mode_changed.connect(_on_aim_mode_changed)
	bowling_controller.aim_adjusted.connect(_on_aim_adjusted)
	bowling_controller.zoom_toggle_requested.connect(_on_zoom_toggle_requested)
	bowling_controller.throw_preparation_started.connect(_on_throw_preparation_started)
	bowling_controller.throw_requested.connect(_on_throw_requested)
	bowling_controller.controller_disconnected.connect(_on_controller_disconnected)
	bowling_controller.game_over_continue_requested.connect(_on_game_over_continue_requested)
	bowling_controller.game_over_menu_requested.connect(_on_game_over_menu_requested)
	ball.manual_reset_requested.connect(_on_manual_ball_reset_requested)

	ball.aim_angle_radians = deg_to_rad(prepared_aim_angle_degrees)
	aim_indicator.set_aim_angle(ball.aim_angle_radians)
	aim_indicator.set_aiming(false)
	_create_scorecard_hud()
	_create_bottom_hud()
	_scorecard_panel.visible = false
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
	_scorecard_panel.visible = true
	_update_scorecard()
	_update_bottom_hud()
	AudioManager.start_music()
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

	_update_bottom_hud()


func check_for_launch() -> void:
	if ball.has_launched:
		ball.dpad_movement_axis = 0.0
		bowling_controller.set_aim_mode(false)
		aim_indicator.set_aiming(false)
		game_state = GameState.ROLLING
		reset_throw_tracking()
		_update_scorecard()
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
	if knocked_down == 0:
		AudioManager.play_miss()
	_show_roll_celebration_if_needed(knocked_down, standing_pins, player_index)
	_update_scorecard()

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
		_update_scorecard()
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
		_update_scorecard()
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
			_update_scorecard()
			print("Tenth frame: bonus throw ready for ", GameSessionData.get_current_player().display_name)
			return

		if tenth_first_rolls[player_index] + tenth_second_rolls[player_index] == 10:
			print("TENTH FRAME: SPARE!")
			await pin_formation.reset_formation()
			pins_before_throw = 10
			throw_number = 3
			game_state = GameState.READY
			_update_scorecard()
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
			await finish_game()
		else:
			await advance_frame()
		return

	await prepare_next_player()


func complete_current_player_game() -> void:
	players_completed_frame += 1
	if players_completed_frame >= GameSessionData.players.size():
		await finish_game()
		return

	await prepare_next_player()


func prepare_next_player() -> void:
	GameSessionData.advance_turn()
	var next_player: PlayerData = GameSessionData.get_current_player()
	bowling_controller.connect_to_player(next_player.controller_ip)

	ball.reset_ball()
	reset_aim_direction()
	await pin_formation.reset_formation()

	pins_before_throw = 10
	throw_number = 1
	game_state = GameState.READY
	reset_throw_tracking()

	_update_scorecard()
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
	_update_scorecard()

	print("============================")
	print("NEW FRAME: ", frame_number, " / 10")
	print("Starting player: ", first_player.display_name)
	print("============================")


func finish_game() -> void:
	if game_state == GameState.GAME_OVER:
		return

	game_state = GameState.GAME_OVER
	set_physics_process(false)
	_game_over_choice_locked = false
	print("")
	print("================================")
	print("          GAME OVER")
	print("================================")

	for index in range(GameSessionData.players.size()):
		var player: PlayerData = GameSessionData.players[index]
		var final_score := player_scores[index].calculate_score()
		print(player.display_name, ": ", final_score)

	print("================================")
	_update_scorecard()
	_scorecard_panel.visible = false
	if _bottom_hud_layer != null:
		_bottom_hud_layer.visible = false

	# The last roll may itself have shown a STRIKE/SPARE animation.
	# Replace it with one dedicated winner celebration lasting 1.5 seconds.
	if _celebration_tween != null and _celebration_tween.is_running():
		_celebration_tween.kill()
	if _celebration_layer != null and is_instance_valid(_celebration_layer):
		_celebration_layer.queue_free()
	_celebration_layer = null
	_celebration_tween = null

	AudioManager.play_strike()
	await _show_game_over_winner(_get_game_winner_announcement())
	if not is_inside_tree():
		return

	_show_final_scoreboard()
	bowling_controller.set_game_over_controls_active(true)


func _get_game_winner_announcement() -> String:
	var highest_score := -1
	var winner_names: Array[String] = []

	for index in range(player_scores.size()):
		var final_score := player_scores[index].calculate_score()
		if final_score > highest_score:
			highest_score = final_score
			winner_names.clear()
			winner_names.append(GameSessionData.players[index].display_name)
		elif final_score == highest_score:
			winner_names.append(GameSessionData.players[index].display_name)

	if winner_names.is_empty():
		return "KONIEC GRY"
	if winner_names.size() == 1:
		return "%s WYGRAŁ!" % winner_names[0]

	var tied_names := ""
	for winner_index in range(winner_names.size()):
		if winner_index > 0:
			tied_names += "  •  "
		tied_names += winner_names[winner_index]
	return "REMIS!  " + tied_names


func _show_game_over_winner(winner_text: String) -> void:
	var winner_layer := CanvasLayer.new()
	winner_layer.name = "GameOverWinnerCelebration"
	winner_layer.layer = 50
	add_child(winner_layer)

	var burst_root := Node2D.new()
	burst_root.name = "WinnerBurst"
	winner_layer.add_child(burst_root)

	var viewport_size := get_viewport().get_visible_rect().size
	var center := viewport_size * 0.5
	for ray_index in range(24):
		var angle := TAU * float(ray_index) / 24.0
		var direction := Vector2(cos(angle), sin(angle))
		var inner_radius := 155.0 if ray_index % 2 == 0 else 178.0
		var outer_radius := 250.0 if ray_index % 2 == 0 else 220.0

		var ray := Line2D.new()
		ray.width = 3.2 if ray_index % 2 == 0 else 2.0
		ray.default_color = Color("#ffad43") if ray_index % 2 == 0 else Color("#b52d1e")
		ray.antialiased = true
		ray.add_point(center + direction * inner_radius)
		ray.add_point(center + direction * outer_radius)
		burst_root.add_child(ray)

	var result_label := Label.new()
	result_label.name = "WinnerText"
	result_label.text = winner_text
	result_label.anchor_left = 0.5
	result_label.anchor_right = 0.5
	result_label.anchor_top = 0.5
	result_label.anchor_bottom = 0.5
	result_label.offset_left = -520.0
	result_label.offset_right = 520.0
	result_label.offset_top = -70.0
	result_label.offset_bottom = 70.0
	result_label.pivot_offset = Vector2(520.0, 70.0)
	result_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	result_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	result_label.add_theme_font_size_override("font_size", 68 if winner_text.length() < 30 else 48)
	result_label.add_theme_color_override("font_color", Color("#fff1cc"))
	result_label.add_theme_color_override("font_outline_color", Color("#9f261c"))
	result_label.add_theme_constant_override("outline_size", 8)
	result_label.add_theme_color_override("font_shadow_color", Color("#ff5a24"))
	result_label.add_theme_constant_override("shadow_offset_x", 0)
	result_label.add_theme_constant_override("shadow_offset_y", 0)
	result_label.add_theme_constant_override("shadow_outline_size", 14)
	result_label.modulate.a = 0.0
	result_label.scale = Vector2(0.58, 0.58)
	winner_layer.add_child(result_label)

	var winner_tween := create_tween()
	winner_tween.set_parallel(true)
	winner_tween.tween_property(result_label, "modulate:a", 1.0, 0.14)
	winner_tween.tween_property(result_label, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	winner_tween.tween_property(burst_root, "modulate:a", 1.0, 0.14)
	winner_tween.chain().tween_interval(1.03)
	winner_tween.chain().tween_property(result_label, "modulate:a", 0.0, 0.25)
	winner_tween.parallel().tween_property(burst_root, "modulate:a", 0.0, 0.25)
	await winner_tween.finished

	if is_instance_valid(winner_layer):
		winner_layer.queue_free()


func _show_final_scoreboard() -> void:
	_game_over_screen_layer = CanvasLayer.new()
	_game_over_screen_layer.name = "GameOverScoreboard"
	_game_over_screen_layer.layer = 35
	add_child(_game_over_screen_layer)

	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	_game_over_screen_layer.add_child(root)

	var shade := ColorRect.new()
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.012, 0.008, 0.006, 0.76)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	root.add_child(shade)

	# Move the existing scorecard rather than making a second scoring implementation.
	var old_parent := _scorecard_panel.get_parent()
	if old_parent != null:
		old_parent.remove_child(_scorecard_panel)
	root.add_child(_scorecard_panel)
	_scorecard_panel.visible = true
	_scorecard_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scorecard_panel.anchor_left = 0.5
	_scorecard_panel.anchor_right = 0.5
	_scorecard_panel.anchor_top = 0.5
	_scorecard_panel.anchor_bottom = 0.5

	var table_width := SCORECARD_WIDTH + 14.0
	var table_height := SCORECARD_HEADER_HEIGHT + float(GameSessionData.players.size()) * SCORECARD_ROW_HEIGHT + float(GameSessionData.players.size()) * 2.0 + 12.0
	var viewport_size := get_viewport().get_visible_rect().size
	var scale_factor := minf(
		1.45,
		minf((viewport_size.x - 80.0) / table_width, (viewport_size.y - 260.0) / table_height)
	)
	scale_factor = clampf(scale_factor, 0.9, 1.45)

	_scorecard_panel.custom_minimum_size = Vector2(table_width, table_height)
	_scorecard_panel.offset_left = -table_width * 0.5
	_scorecard_panel.offset_right = table_width * 0.5
	_scorecard_panel.offset_top = -table_height * 0.5 + 12.0
	_scorecard_panel.offset_bottom = table_height * 0.5 + 12.0
	_scorecard_panel.pivot_offset = Vector2(table_width * 0.5, table_height * 0.5)
	_scorecard_panel.scale = Vector2.ONE * scale_factor

	var heading := Label.new()
	heading.text = "WYNIKI KOŃCOWE"
	heading.anchor_left = 0.5
	heading.anchor_right = 0.5
	heading.anchor_top = 0.13
	heading.anchor_bottom = 0.13
	heading.offset_left = -330.0
	heading.offset_right = 330.0
	heading.offset_top = -28.0
	heading.offset_bottom = 28.0
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size", 34)
	heading.add_theme_color_override("font_color", Color("#f2e4c9"))
	heading.add_theme_color_override("font_outline_color", Color("#4b2020"))
	heading.add_theme_constant_override("outline_size", 2)
	root.add_child(heading)

	var instructions := Label.new()
	instructions.text = "A  •  ZAGRAJ PONOWNIE          B  •  MENU GŁÓWNE"
	instructions.anchor_left = 0.0
	instructions.anchor_right = 1.0
	instructions.anchor_top = 0.84
	instructions.anchor_bottom = 0.91
	instructions.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	instructions.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	instructions.add_theme_font_size_override("font_size", 22)
	instructions.add_theme_color_override("font_color", Color("#f2e4c9"))
	instructions.add_theme_color_override("font_shadow_color", Color("#2a1110"))
	instructions.add_theme_constant_override("shadow_offset_x", 1)
	instructions.add_theme_constant_override("shadow_offset_y", 2)
	root.add_child(instructions)


func _on_game_over_continue_requested() -> void:
	if game_state != GameState.GAME_OVER or _game_over_choice_locked:
		return

	_game_over_choice_locked = true
	bowling_controller.set_game_over_controls_active(false)
	AudioManager.stop_music()
	GameSessionData.set_current_player(0)
	for player in GameSessionData.players:
		player.controller_connected = false
	get_tree().paused = false
	print("Restarting bowling session with the same players.")
	get_tree().reload_current_scene()


func _on_game_over_menu_requested() -> void:
	if game_state != GameState.GAME_OVER or _game_over_choice_locked:
		return

	_game_over_choice_locked = true
	bowling_controller.set_game_over_controls_active(false)
	bowling_controller.disconnect_from_phone()
	AudioManager.stop_music()
	get_tree().paused = false
	GameSessionData.reset()
	print("Returning to the main menu after the bowling game.")
	get_tree().reload_current_scene()


func reset_aim_direction() -> void:
	prepared_aim_angle_degrees = 0.0
	ball.aim_angle_radians = 0.0
	aim_indicator.set_aim_angle(0.0)


func _show_roll_celebration_if_needed(
	knocked_down: int,
	standing_pins: int,
	player_index: int
) -> void:
	var celebration_text := ""

	if frame_number < 10:
		if throw_number == 1 and knocked_down == 10:
			celebration_text = "STRIKE"
		elif throw_number == 2 and standing_pins == 0:
			celebration_text = "SPARE"
	else:
		if throw_number == 1 and knocked_down == 10:
			celebration_text = "STRIKE"
		elif throw_number == 2:
			if tenth_first_rolls[player_index] == 10 and knocked_down == 10:
				celebration_text = "STRIKE"
			elif (
				tenth_first_rolls[player_index] < 10
				and tenth_first_rolls[player_index] + knocked_down == 10
			):
				celebration_text = "SPARE"
		elif throw_number == 3 and knocked_down == 10:
			celebration_text = "STRIKE"

	if not celebration_text.is_empty():
		if celebration_text == "STRIKE":
			AudioManager.play_strike()
		else:
			AudioManager.play_spare()
		_show_roll_celebration(celebration_text)


func _show_roll_celebration(result_text: String) -> void:
	if _celebration_tween != null and _celebration_tween.is_running():
		_celebration_tween.kill()
	if _celebration_layer != null and is_instance_valid(_celebration_layer):
		_celebration_layer.queue_free()

	_celebration_layer = CanvasLayer.new()
	_celebration_layer.name = "RollCelebration"
	_celebration_layer.layer = 30
	add_child(_celebration_layer)

	var is_strike := result_text == "STRIKE"
	var text_color := Color("#fff1cc") if is_strike else Color("#eaf5ff")
	var outline_color := Color("#b52d1e") if is_strike else Color("#1766aa")
	var burst_color := Color("#ff9a32") if is_strike else Color("#45baff")
	var glow_color := Color("#ff5a24") if is_strike else Color("#238df0")

	var viewport_size := get_viewport().get_visible_rect().size
	var center := viewport_size * 0.5

	# Draw a compact radial burst behind the word, without covering the HUD.
	var burst_root := Node2D.new()
	burst_root.name = "CelebrationBurst"
	_celebration_layer.add_child(burst_root)

	for ray_index in range(18):
		var angle := TAU * float(ray_index) / 18.0
		var direction := Vector2(cos(angle), sin(angle))
		var inner_radius := 176.0 if ray_index % 2 == 0 else 204.0
		var outer_radius := 270.0 if ray_index % 2 == 0 else 238.0

		var ray := Line2D.new()
		ray.width = 3.0 if ray_index % 2 == 0 else 2.0
		ray.default_color = burst_color
		ray.antialiased = true
		ray.add_point(center + direction * inner_radius)
		ray.add_point(center + direction * outer_radius)
		burst_root.add_child(ray)

	var result_label := Label.new()
	result_label.name = "ResultText"
	result_label.text = result_text
	result_label.anchor_left = 0.5
	result_label.anchor_right = 0.5
	result_label.anchor_top = 0.5
	result_label.anchor_bottom = 0.5
	result_label.offset_left = -290.0
	result_label.offset_right = 290.0
	result_label.offset_top = -64.0
	result_label.offset_bottom = 64.0
	result_label.pivot_offset = Vector2(290.0, 64.0)
	result_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	result_label.add_theme_font_size_override("font_size", 78)
	result_label.add_theme_color_override("font_color", text_color)
	result_label.add_theme_color_override("font_outline_color", outline_color)
	result_label.add_theme_constant_override("outline_size", 7)
	result_label.add_theme_color_override("font_shadow_color", glow_color)
	result_label.add_theme_constant_override("shadow_offset_x", 0)
	result_label.add_theme_constant_override("shadow_offset_y", 0)
	result_label.add_theme_constant_override("shadow_outline_size", 12)
	result_label.modulate.a = 0.0
	result_label.scale = Vector2(0.62, 0.62)
	_celebration_layer.add_child(result_label)

	_celebration_tween = create_tween()
	_celebration_tween.set_parallel(true)
	_celebration_tween.tween_property(result_label, "modulate:a", 1.0, 0.16)
	_celebration_tween.tween_property(result_label, "scale", Vector2.ONE, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_celebration_tween.tween_property(burst_root, "modulate:a", 1.0, 0.12)
	_celebration_tween.chain().tween_interval(0.8)
	_celebration_tween.chain().tween_property(result_label, "modulate:a", 0.0, 0.28)
	_celebration_tween.parallel().tween_property(burst_root, "modulate:a", 0.0, 0.28)
	_celebration_tween.chain().tween_callback(_clear_roll_celebration)


func _clear_roll_celebration() -> void:
	if _celebration_layer != null and is_instance_valid(_celebration_layer):
		_celebration_layer.queue_free()
	_celebration_layer = null
	_celebration_tween = null


const BOTTOM_HUD_MARGIN := 14.0
const SPEED_PANEL_WIDTH := 112.0
const SPEED_PANEL_HEIGHT := 28.0
const PIN_MAP_WIDTH := 64.0
const PIN_MAP_HEIGHT := 66.0


func _create_bottom_hud() -> void:
	_bottom_hud_layer = CanvasLayer.new()
	_bottom_hud_layer.name = "BottomHUD"
	_bottom_hud_layer.layer = 21
	add_child(_bottom_hud_layer)

	_speed_panel = PanelContainer.new()
	_speed_panel.name = "BallSpeed"
	_speed_panel.anchor_left = 0.0
	_speed_panel.anchor_right = 0.0
	_speed_panel.anchor_top = 1.0
	_speed_panel.anchor_bottom = 1.0
	_speed_panel.offset_left = BOTTOM_HUD_MARGIN
	_speed_panel.offset_right = BOTTOM_HUD_MARGIN + SPEED_PANEL_WIDTH
	_speed_panel.offset_top = -BOTTOM_HUD_MARGIN - SPEED_PANEL_HEIGHT
	_speed_panel.offset_bottom = -BOTTOM_HUD_MARGIN
	_speed_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_speed_panel.visible = false

	var speed_style := StyleBoxFlat.new()
	speed_style.bg_color = Color("#f2e4c9")
	speed_style.border_color = Color("#673037")
	speed_style.set_border_width_all(1)
	speed_style.set_corner_radius_all(3)
	speed_style.content_margin_left = 5
	speed_style.content_margin_right = 5
	speed_style.content_margin_top = 2
	speed_style.content_margin_bottom = 2
	_speed_panel.add_theme_stylebox_override("panel", speed_style)
	_bottom_hud_layer.add_child(_speed_panel)

	_speed_label = Label.new()
	_speed_label.text = "0.0 km/h"
	_speed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_speed_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_speed_label.add_theme_font_size_override("font_size", 12)
	_speed_label.add_theme_color_override("font_color", Color("#681f29"))
	_speed_panel.add_child(_speed_label)

	_pin_map_panel = PanelContainer.new()
	_pin_map_panel.name = "PinMap"
	_pin_map_panel.anchor_left = 1.0
	_pin_map_panel.anchor_right = 1.0
	_pin_map_panel.anchor_top = 1.0
	_pin_map_panel.anchor_bottom = 1.0
	_pin_map_panel.offset_left = -BOTTOM_HUD_MARGIN - PIN_MAP_WIDTH
	_pin_map_panel.offset_right = -BOTTOM_HUD_MARGIN
	_pin_map_panel.offset_top = -BOTTOM_HUD_MARGIN - PIN_MAP_HEIGHT
	_pin_map_panel.offset_bottom = -BOTTOM_HUD_MARGIN
	_pin_map_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pin_map_panel.visible = false

	var map_style := StyleBoxFlat.new()
	map_style.bg_color = Color("#f2e4c9")
	map_style.border_color = Color("#673037")
	map_style.set_border_width_all(1)
	map_style.set_corner_radius_all(3)
	map_style.content_margin_left = 4
	map_style.content_margin_right = 4
	map_style.content_margin_top = 3
	map_style.content_margin_bottom = 3
	_pin_map_panel.add_theme_stylebox_override("panel", map_style)
	_bottom_hud_layer.add_child(_pin_map_panel)

	var map_layout := VBoxContainer.new()
	map_layout.add_theme_constant_override("separation", 2)
	_pin_map_panel.add_child(map_layout)

	var map_title := Label.new()
	map_title.text = "KRĘGLE"
	map_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	map_title.add_theme_font_size_override("font_size", 8)
	map_title.add_theme_color_override("font_color", Color("#80695b"))
	map_layout.add_child(map_title)

	_pin_dot_styles.clear()
	for formation_row in [3, 2, 1, 0]:
		var dot_row := HBoxContainer.new()
		dot_row.alignment = BoxContainer.ALIGNMENT_CENTER
		dot_row.add_theme_constant_override("separation", 3)
		map_layout.add_child(dot_row)

		for column in range(formation_row + 1):
			var dot := Panel.new()
			dot.custom_minimum_size = Vector2(7.0, 7.0)
			dot.mouse_filter = Control.MOUSE_FILTER_IGNORE

			var dot_style := StyleBoxFlat.new()
			dot_style.bg_color = Color("#681f29")
			dot_style.border_color = Color("#673037")
			dot_style.set_border_width_all(1)
			dot_style.set_corner_radius_all(5)
			dot.add_theme_stylebox_override("panel", dot_style)
			dot_row.add_child(dot)

			var slot_index := _pin_slot_index(formation_row, column)
			_pin_dot_styles[slot_index] = dot_style


func _pin_slot_index(formation_row: int, column: int) -> int:
	match formation_row:
		0:
			return 0
		1:
			return 1 + column
		2:
			return 3 + column
		3:
			return 6 + column
	return -1


func _update_bottom_hud() -> void:
	if _speed_panel == null or _pin_map_panel == null:
		return

	var ball_is_rolling: bool = (
		_session_initialized
		and game_state == GameState.ROLLING
		and ball.has_launched
	)
	_speed_panel.visible = ball_is_rolling
	_pin_map_panel.visible = _session_initialized

	if ball_is_rolling:
		var speed_kmh: float = ball.linear_velocity.length() * 3.6
		_speed_label.text = "%.1f km/h" % speed_kmh

	if not _session_initialized:
		return

	var standing_by_slot: Dictionary = {}
	for pin in pin_formation.pins:
		if not is_instance_valid(pin):
			continue

		var formation_row := int(pin.get_meta("formation_row", -1))
		var column := int(pin.get_meta("formation_column", -1))
		var slot_index := _pin_slot_index(formation_row, column)
		if slot_index < 0:
			continue

		var uprightness: float = pin.global_transform.basis.y.normalized().dot(Vector3.UP)
		standing_by_slot[slot_index] = uprightness >= pin_formation.standing_threshold

	for slot_index in range(10):
		var dot_style: StyleBoxFlat = _pin_dot_styles.get(slot_index)
		if dot_style == null:
			continue

		var is_standing := bool(standing_by_slot.get(slot_index, false))
		dot_style.bg_color = Color("#681f29") if is_standing else Color("#f2e4c9")


const SCORECARD_WIDTH := 472.0
const SCORECARD_NAME_WIDTH := 82.0
const SCORECARD_FRAME_WIDTH := 34.0
const SCORECARD_TENTH_WIDTH := 48.0
const SCORECARD_HEADER_HEIGHT := 16.0
const SCORECARD_ROW_HEIGHT := 36.0


func _create_scorecard_hud() -> void:
	_scorecard_layer = CanvasLayer.new()
	_scorecard_layer.name = "ScorecardHUD"
	_scorecard_layer.layer = 20
	add_child(_scorecard_layer)

	_scorecard_panel = PanelContainer.new()
	_scorecard_panel.name = "ScorecardPanel"
	_scorecard_panel.anchor_left = 1.0
	_scorecard_panel.anchor_right = 1.0
	_scorecard_panel.offset_left = -SCORECARD_WIDTH - 14.0
	_scorecard_panel.offset_right = -14.0
	_scorecard_panel.offset_top = 14.0
	_scorecard_panel.offset_bottom = 180.0
	_scorecard_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var panel_style := StyleBoxFlat.new()
	panel_style.bg_color = Color("#ead9b7")
	panel_style.border_color = Color("#654632")
	panel_style.set_border_width_all(1)
	panel_style.set_corner_radius_all(3)
	panel_style.content_margin_left = 7
	panel_style.content_margin_right = 7
	panel_style.content_margin_top = 6
	panel_style.content_margin_bottom = 6
	_scorecard_panel.add_theme_stylebox_override("panel", panel_style)
	_scorecard_layer.add_child(_scorecard_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 0)
	margin.add_theme_constant_override("margin_right", 0)
	margin.add_theme_constant_override("margin_top", 0)
	margin.add_theme_constant_override("margin_bottom", 0)
	_scorecard_panel.add_child(margin)

	_scorecard_content = VBoxContainer.new()
	_scorecard_content.add_theme_constant_override("separation", 2)
	margin.add_child(_scorecard_content)


func _update_scorecard() -> void:
	if _scorecard_panel == null or _scorecard_content == null:
		return

	var player_count := GameSessionData.players.size()
	var can_show := _session_initialized and game_state != GameState.ROLLING and game_state != GameState.RESOLVING
	_scorecard_panel.visible = can_show

	if not _session_initialized or player_count == 0:
		return

	var content_height := SCORECARD_HEADER_HEIGHT + float(player_count) * SCORECARD_ROW_HEIGHT + float(player_count) * 2.0
	_scorecard_panel.offset_bottom = _scorecard_panel.offset_top + content_height + 12.0
	_rebuild_scorecard()


func _rebuild_scorecard() -> void:
	for child in _scorecard_content.get_children():
		_scorecard_content.remove_child(child)
		child.queue_free()

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 0)
	header.custom_minimum_size.y = SCORECARD_HEADER_HEIGHT
	_scorecard_content.add_child(header)
	header.add_child(_make_scorecard_header_label("GRACZ", SCORECARD_NAME_WIDTH))

	for frame_index in range(10):
		var frame_width := SCORECARD_TENTH_WIDTH if frame_index == 9 else SCORECARD_FRAME_WIDTH
		header.add_child(_make_scorecard_header_label(str(frame_index + 1), frame_width))


	for player_index in range(GameSessionData.players.size()):
		var player: PlayerData = GameSessionData.players[player_index]
		var score: BowlingScore = player_scores[player_index]
		var active_player := game_state != GameState.GAME_OVER and player_index == GameSessionData.current_player_index

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 0)
		row.custom_minimum_size.y = SCORECARD_ROW_HEIGHT
		_scorecard_content.add_child(row)

		var player_label := Label.new()
		player_label.custom_minimum_size = Vector2(SCORECARD_NAME_WIDTH, SCORECARD_ROW_HEIGHT)
		player_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		player_label.text = ("▶ " if active_player else "") + player.display_name
		player_label.add_theme_font_size_override("font_size", 11)
		player_label.add_theme_color_override(
			"font_color",
			Color("#7d2028") if active_player else Color("#4b3427")
		)
		if active_player:
			player_label.add_theme_color_override("font_shadow_color", Color("#d7bd91"))
		row.add_child(player_label)

		var roll_index := 0
		var running_total := 0
		var cumulative_is_known := true

		for frame_index in range(10):
			var frame_data := _get_frame_display_data(score.rolls, roll_index, frame_index)
			roll_index = int(frame_data["next_index"])

			var cumulative_text := ""
			if bool(frame_data["resolved"]) and cumulative_is_known:
				running_total += int(frame_data["points"])
				cumulative_text = str(running_total)
			else:
				cumulative_is_known = false

			var marks: Array[String] = frame_data["marks"]
			var frame_width := SCORECARD_TENTH_WIDTH if frame_index == 9 else SCORECARD_FRAME_WIDTH
			row.add_child(
				_create_scorecard_frame_cell(
					marks,
					cumulative_text,
					frame_width,
					frame_index == 9,
					active_player
				)
			)



func _make_scorecard_header_label(text_value: String, width: float) -> Label:
	var label := Label.new()
	label.text = text_value
	label.custom_minimum_size = Vector2(width, SCORECARD_HEADER_HEIGHT)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 10)
	label.add_theme_color_override("font_color", Color("#5b4030"))
	label.add_theme_color_override("font_shadow_color", Color("#f8edda"))
	return label


func _create_scorecard_frame_cell(
	marks: Array[String],
	cumulative_score: String,
	frame_width: float,
	is_tenth_frame: bool,
	is_active_player: bool
) -> PanelContainer:
	var cell := PanelContainer.new()
	cell.custom_minimum_size = Vector2(frame_width, SCORECARD_ROW_HEIGHT)

	var cell_style := StyleBoxFlat.new()
	cell_style.bg_color = Color("#f5ead3")
	cell_style.border_color = Color("#8c7358") if is_active_player else Color("#a18a6b")
	cell_style.set_border_width_all(1)
	cell_style.set_corner_radius_all(0)
	cell_style.content_margin_left = 0
	cell_style.content_margin_right = 0
	cell_style.content_margin_top = 0
	cell_style.content_margin_bottom = 0
	cell.add_theme_stylebox_override("panel", cell_style)

	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 0)
	cell.add_child(layout)

	var roll_row := HBoxContainer.new()
	roll_row.add_theme_constant_override("separation", 0)
	roll_row.custom_minimum_size.y = 20.0
	layout.add_child(roll_row)

	var slot_count := 3 if is_tenth_frame else 2
	for slot_index in range(slot_count):
		if slot_index > 0:
			var divider := ColorRect.new()
			divider.color = Color("#b39a79")
			divider.custom_minimum_size = Vector2(1.0, 20.0)
			roll_row.add_child(divider)

		var mark_label := Label.new()
		mark_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mark_label.custom_minimum_size = Vector2(0.0, 20.0)
		mark_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		mark_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		mark_label.text = marks[slot_index] if slot_index < marks.size() else ""
		mark_label.add_theme_font_size_override("font_size", 12)
		mark_label.add_theme_color_override("font_color", Color("#8e2730"))
		roll_row.add_child(mark_label)

	var separator := ColorRect.new()
	separator.color = Color("#a18a6b")
	separator.custom_minimum_size = Vector2(0.0, 1.0)
	layout.add_child(separator)

	var score_label := Label.new()
	score_label.custom_minimum_size.y = 14.0
	score_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	score_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	score_label.text = cumulative_score
	score_label.add_theme_font_size_override("font_size", 10)
	score_label.add_theme_color_override("font_color", Color("#4b3427"))
	layout.add_child(score_label)

	return cell


func _get_frame_display_data(rolls: Array[int], start_index: int, frame_index: int) -> Dictionary:
	var marks: Array[String] = ["", "", ""]
	var next_index := start_index
	var resolved := false
	var points := 0

	if start_index >= rolls.size():
		return {
			"marks": marks,
			"next_index": next_index,
			"resolved": resolved,
			"points": points
		}

	var first_roll := rolls[start_index]
	marks[0] = "X" if first_roll == 10 else _format_roll_number(first_roll)

	if frame_index < 9:
		if first_roll == 10:
			# A strike uses one ball, so the next frame starts at the next roll.
			next_index = start_index + 1
			if rolls.size() > start_index + 2:
				points = 10 + rolls[start_index + 1] + rolls[start_index + 2]
				resolved = true
		else:
			# Reserve both balls for this frame even while the second one is pending.
			# This prevents the first ball from being repeated in every later column.
			next_index = start_index + 2
			if rolls.size() > start_index + 1:
				var second_roll := rolls[start_index + 1]
				marks[1] = "/" if first_roll + second_roll == 10 else _format_roll_number(second_roll)

				if first_roll + second_roll == 10:
					if rolls.size() > start_index + 2:
						points = 10 + rolls[start_index + 2]
						resolved = true
				else:
					points = first_roll + second_roll
					resolved = true
	else:
		# The tenth frame can use up to three balls.
		next_index = rolls.size()

		if first_roll == 10:
			if rolls.size() > start_index + 1:
				var second_roll := rolls[start_index + 1]
				marks[1] = "X" if second_roll == 10 else _format_roll_number(second_roll)

				if rolls.size() > start_index + 2:
					var third_roll := rolls[start_index + 2]
					if second_roll == 10:
						marks[2] = "X" if third_roll == 10 else _format_roll_number(third_roll)
					else:
						marks[2] = "/" if second_roll + third_roll == 10 else _format_roll_number(third_roll)
					points = first_roll + second_roll + third_roll
					resolved = true
		elif rolls.size() > start_index + 1:
			var second_roll := rolls[start_index + 1]
			if first_roll + second_roll == 10:
				marks[1] = "/"
				if rolls.size() > start_index + 2:
					var third_roll := rolls[start_index + 2]
					marks[2] = "X" if third_roll == 10 else _format_roll_number(third_roll)
					points = first_roll + second_roll + third_roll
					resolved = true
			else:
				marks[1] = _format_roll_number(second_roll)
				points = first_roll + second_roll
				resolved = true

	return {
		"marks": marks,
		"next_index": next_index,
		"resolved": resolved,
		"points": points
	}


func _format_roll_number(pins: int) -> String:
	return "–" if pins == 0 else str(pins)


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
	if not bool(bowling_controller.get("connected")):
		print("Throw blocked: active player's phone is disconnected.")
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
		_update_scorecard()
		print("Throw cancelled. Ball reset. Ready for another throw.")


func _on_controller_disconnected() -> void:
	# A roll already in motion is allowed to finish. The next roll cannot
	# start because _on_throw_requested checks the live controller state.
	ball.dpad_movement_axis = 0.0
	bowling_controller.set_aim_mode(false)
	aim_indicator.set_aiming(false)
	print("Active player's phone disconnected. Waiting for reconnection.")
