extends Node

signal controller_connected
signal controller_disconnected
signal controller_data_updated(data: Dictionary)
signal connection_state_changed(state: StringName)

signal throw_requested(strength: float, hook: float)
signal position_axis_changed(axis: float)
signal aim_mode_changed(enabled: bool)
signal aim_adjusted(direction: int)
signal zoom_toggle_requested
signal throw_preparation_started
signal ball_selection_toggle_requested
signal ball_selection_move_requested(direction: int)
signal ball_selection_confirm_requested
signal ball_selection_cancel_requested
signal game_over_continue_requested
signal game_over_menu_requested

# Wartości odczytane w pionowej pozycji telefonu.
# Są tymczasowe i będą później kalibrowane.
const NEUTRAL_GYRO_PITCH = 0.0055
const NEUTRAL_GYRO_ROLL = 0.0033
const NEUTRAL_GYRO_YAW = 0.6862

# Wstępny próg wykrywania zamachu.
@export var swing_threshold: float = 50.0

# Wartość, przy której zamach osiąga maksymalną siłę.
@export var maximum_swing_value: float = 400.0

# Non-linear response keeps light swings controllable and reserves full power for strong swings.
@export_range(1.0, 3.0, 0.1) var swing_response_power: float = 1.8

# Minimalna siła dopuszczająca wykonanie rzutu.
@export_range(0.0, 1.0) var minimum_throw_strength: float = 0.30

# Phone tilt mapping for the bowling hook.
@export_range(0.0, 15.0) var tilt_dead_zone_degrees: float = 0.0
@export_range(5.0, 90.0) var maximum_hook_tilt_degrees: float = 90.0
@export_range(1.0, 4.0) var hook_response_power: float = 1.8
@export_range(-0.3, 0.3, 0.01) var default_hook_bias: float = 0.0
@export_range(0.0, 1.5, 0.05) var tilt_adjustment_strength: float = 1.0
@export var neutral_tilt_angle_degrees: float = 90.0

# D-Pad: pojedynczy ruch po naciśnięciu, potem powtarzanie przy trzymaniu.
@export var dpad_release_debounce: float = 0.12
@export var dpad_initial_repeat_delay: float = 0.25
@export var dpad_repeat_interval: float = 0.08

var dsu_controller: DSUController

var socket_initialized: bool = false
var connected: bool = false
var connection_state: StringName = &"disconnected"
var connection_started_at_msec: int = 0
const INITIAL_CONNECTION_TIMEOUT_MSEC: int = 3000

var latest_data: Dictionary = {}

var button_a_previous: bool = false
var button_one_previous: bool = false
var button_b_previous: bool = false
var button_two_previous: bool = false
var ball_selection_active: bool = false
var ignore_swing_until_b_release: bool = false
var aim_mode_active: bool = false
var position_axis: float = 0.0
var position_release_time: float = 0.0

var left_previous: bool = false
var right_previous: bool = false
var left_release_time: float = 0.0
var right_release_time: float = 0.0
var left_hold_time: float = 0.0
var right_hold_time: float = 0.0
var left_repeat_time: float = 0.0
var right_repeat_time: float = 0.0

var swing_armed: bool = false
var swing_peak: float = 0.0
var swing_peak_axes: Vector3 = Vector3.ZERO
var prepared_hook_amount: float = 0.0

var game_over_controls_active: bool = false
var game_over_controllers: Array[Dictionary] = []


func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS
	print("Initializing DSU Controller...")
	dsu_controller = DSUController.new()

	_apply_saved_control_settings()

	# The startup menu collects the player IPs first. The GameManager opens
	# the active player's DSU connection after GameSessionData starts.
	if GameSessionData.is_started:
		var active_player = GameSessionData.get_current_player()
		if active_player != null:
			connect_to_player(active_player.controller_ip)


func connect_to_player(ip: String) -> bool:
	var clean_ip := ip.strip_edges()
	if not GameSessionData.is_valid_ipv4(clean_ip):
		push_error("Cannot connect DSU controller: invalid player IP: " + clean_ip)
		if socket_initialized and dsu_controller != null:
			dsu_controller.disconnect_from_phone()
		socket_initialized = false
		connected = false
		latest_data.clear()
		_set_active_player_connected(false)
		_set_connection_state(&"disconnected")
		return false

	if dsu_controller == null:
		dsu_controller = DSUController.new()

	if socket_initialized:
		dsu_controller.disconnect_from_phone()

	socket_initialized = false
	connected = false
	latest_data.clear()
	connection_started_at_msec = Time.get_ticks_msec()
	reset_swing_state()
	reset_dpad_state()
	if GameSessionData.is_started:
		for player in GameSessionData.players:
			player.controller_connected = false
	_set_active_player_connected(false)

	print("Connecting DSU controller to: ", clean_ip)
	socket_initialized = dsu_controller.connect_to_phone(clean_ip)

	if socket_initialized:
		_set_connection_state(&"connecting")
		print("DSU socket initialized for ", clean_ip, ". Waiting for controller data...")
	else:
		_set_connection_state(&"disconnected")
		print("ERROR: DSU initialization failed for ", clean_ip)

	return socket_initialized


func _process(delta: float) -> void:
	if game_over_controls_active:
		_process_game_over_controllers()
		return

	if not socket_initialized:
		return

	dsu_controller.update_data()
	latest_data = dsu_controller.get_data()

	var connection_status := bool(latest_data.get("connected", false))

	if connection_status != connected:
		connected = connection_status

		if connected:
			_set_connection_state(&"connected")
			_set_active_player_connected(true)
			print("DSU CONNECTED!")
			controller_connected.emit()
		else:
			_handle_connection_lost()
	elif not connected and connection_state == &"connecting":
		if Time.get_ticks_msec() - connection_started_at_msec >= INITIAL_CONNECTION_TIMEOUT_MSEC:
			_set_connection_state(&"disconnected")
			_set_active_player_connected(false)
			print("DSU CONNECTION TIMEOUT")
			controller_disconnected.emit()

	if not connected or (get_tree().paused and not ball_selection_active):
		return

	controller_data_updated.emit(latest_data)
	process_ball_selection_button()
	process_aim_button()
	process_zoom_button()
	process_dpad(delta)
	process_swing()


func _handle_connection_lost() -> void:
	_set_connection_state(&"disconnected")
	_set_active_player_connected(false)
	print("DSU DISCONNECTED!")
	controller_disconnected.emit()
	set_aim_mode(false)
	reset_swing_state()
	reset_dpad_state()


func _set_connection_state(new_state: StringName) -> void:
	if connection_state == new_state:
		return
	connection_state = new_state
	connection_state_changed.emit(connection_state)


func _set_active_player_connected(value: bool) -> void:
	if not GameSessionData.is_started:
		return
	var active_player: PlayerData = GameSessionData.get_current_player()
	if active_player != null:
		active_player.controller_connected = value


func set_game_over_controls_active(enabled: bool) -> void:
	if game_over_controls_active == enabled:
		return

	game_over_controls_active = enabled
	if not enabled:
		for entry in game_over_controllers:
			var end_controller := entry.get("controller") as DSUController
			if end_controller != null:
				end_controller.disconnect_from_phone()
		game_over_controllers.clear()
		return

	# Stop the active player's normal input connection. During the results screen,
	# open one lightweight DSU listener per player so anyone can choose A or B.
	if dsu_controller != null and socket_initialized:
		dsu_controller.disconnect_from_phone()
	socket_initialized = false
	connected = false
	latest_data.clear()
	_set_active_player_connected(false)
	_set_connection_state(&"disconnected")
	set_aim_mode(false)
	set_position_axis(0.0)
	reset_swing_state()

	game_over_controllers.clear()
	for player in GameSessionData.players:
		var end_controller := DSUController.new()
		if not end_controller.connect_to_phone(player.controller_ip):
			print("Could not open results-screen controller listener for ", player.display_name)
			continue

		game_over_controllers.append({
			"controller": end_controller,
			"player_name": player.display_name,
			"button_a_previous": false,
			"button_b_previous": false,
			"input_armed": false,
		})
		print("Results-screen controller listener started for ", player.display_name)

	print("Results-screen controller listeners: ", game_over_controllers.size())


func _process_game_over_controllers() -> void:
	var selected_action: StringName = &""

	for index in range(game_over_controllers.size()):
		var entry: Dictionary = game_over_controllers[index]
		var end_controller := entry.get("controller") as DSUController
		if end_controller == null:
			continue

		end_controller.update_data()
		var data: Dictionary = end_controller.get_data()
		var is_connected := bool(data.get("connected", false))
		var button_a := bool(data.get("button_a", false)) if is_connected else false
		var button_b := bool(data.get("button_b", false)) if is_connected else false
		var button_a_previous := bool(entry.get("button_a_previous", false))
		var button_b_previous := bool(entry.get("button_b_previous", false))
		var input_armed := bool(entry.get("input_armed", false))

		if is_connected and not input_armed:
			# Sample the initial button state first so a button held during the
			# final throw cannot immediately trigger a restart or menu exit.
			button_a_previous = button_a
			button_b_previous = button_b
			input_armed = true
		elif selected_action == &"" and is_connected:
			if button_a and not button_a_previous:
				selected_action = &"continue"
			elif button_b and not button_b_previous:
				selected_action = &"menu"

		entry["button_a_previous"] = button_a if is_connected else false
		entry["button_b_previous"] = button_b if is_connected else false
		entry["input_armed"] = input_armed if is_connected else false
		game_over_controllers[index] = entry

	# Emit after polling every client. The receiver can safely close this listener
	# array and reload the scene without invalidating the loop above.
	if selected_action == &"continue":
		game_over_continue_requested.emit()
	elif selected_action == &"menu":
		game_over_menu_requested.emit()


func process_ball_selection_button() -> void:
	var button_two := bool(latest_data.get("button_two", false))

	if button_two and not button_two_previous:
		ball_selection_toggle_requested.emit()

	button_two_previous = button_two


func process_aim_button() -> void:
	var button_a := bool(latest_data.get("button_a", false))

	if ball_selection_active:
		if button_a and not button_a_previous:
			ball_selection_confirm_requested.emit()
		button_a_previous = button_a
		return

	if button_a and not button_a_previous:
		set_aim_mode(not aim_mode_active)

	button_a_previous = button_a


func process_zoom_button() -> void:
	var button_one := bool(latest_data.get("button_one", false))

	if not ball_selection_active and button_one and not button_one_previous:
		zoom_toggle_requested.emit()

	button_one_previous = button_one


func set_aim_mode(enabled: bool):
	if aim_mode_active == enabled:
		return

	aim_mode_active = enabled
	if aim_mode_active:
		set_position_axis(0.0)

	reset_dpad_repeat_state()
	aim_mode_changed.emit(aim_mode_active)

	if aim_mode_active:
		print("AIM MODE ON")
	else:
		print("AIM MODE OFF")


func set_position_axis(axis: float):
	if is_equal_approx(position_axis, axis):
		return

	position_axis = axis
	position_axis_changed.emit(position_axis)


func set_ball_selection_mode(enabled: bool) -> void:
	if ball_selection_active == enabled:
		return

	ball_selection_active = enabled
	set_position_axis(0.0)
	position_release_time = 0.0
	reset_dpad_repeat_state()
	set_aim_mode(false)

	var button_a_held := bool(latest_data.get("button_a", false))
	var button_b_held := bool(latest_data.get("button_b", false))
	reset_swing_state()
	button_a_previous = button_a_held
	button_b_previous = button_b_held
	ignore_swing_until_b_release = button_b_held


func process_dpad(delta: float):
	if ball_selection_active:
		process_ball_selection_dpad(delta)
		return

	var left_pressed = bool(latest_data.get("dpad_left", false))
	var right_pressed = bool(latest_data.get("dpad_right", false))

	# In normal mode, report the held direction as an axis.
	# Movement is applied continuously by the ball while it is frozen.
	if not aim_mode_active:
		var requested_axis = 0.0
		if left_pressed != right_pressed:
			requested_axis = -1.0 if left_pressed else 1.0

		if requested_axis != 0.0:
			position_release_time = 0.0
			set_position_axis(requested_axis)
		elif not is_zero_approx(position_axis):
			position_release_time += delta
			if position_release_time >= dpad_release_debounce:
				set_position_axis(0.0)
				position_release_time = 0.0
		else:
			position_release_time = 0.0

		reset_dpad_repeat_state()
		return

	# Never let D-pad positioning leak into aiming mode.
	set_position_axis(0.0)
	position_release_time = 0.0

	if left_pressed:
		left_release_time = 0.0
		if not left_previous:
			aim_adjusted.emit(-1)
			print("D-PAD LEFT - AIM")
			left_hold_time = 0.0
			left_repeat_time = 0.0
		else:
			left_hold_time += delta
			if left_hold_time >= dpad_initial_repeat_delay:
				left_repeat_time += delta
				while left_repeat_time >= dpad_repeat_interval:
					left_repeat_time -= dpad_repeat_interval
					aim_adjusted.emit(-1)
		left_previous = true
	elif left_previous:
		left_release_time += delta
		if left_release_time >= dpad_release_debounce:
			left_previous = false
			left_release_time = 0.0
			left_hold_time = 0.0
			left_repeat_time = 0.0

	if right_pressed:
		right_release_time = 0.0
		if not right_previous:
			aim_adjusted.emit(1)
			print("D-PAD RIGHT - AIM")
			right_hold_time = 0.0
			right_repeat_time = 0.0
		else:
			right_hold_time += delta
			if right_hold_time >= dpad_initial_repeat_delay:
				right_repeat_time += delta
				while right_repeat_time >= dpad_repeat_interval:
					right_repeat_time -= dpad_repeat_interval
					aim_adjusted.emit(1)
		right_previous = true
	elif right_previous:
		right_release_time += delta
		if right_release_time >= dpad_release_debounce:
			right_previous = false
			right_release_time = 0.0
			right_hold_time = 0.0
			right_repeat_time = 0.0


func process_ball_selection_dpad(delta: float) -> void:
	set_position_axis(0.0)
	position_release_time = 0.0

	var left_pressed := bool(latest_data.get("dpad_left", false))
	var right_pressed := bool(latest_data.get("dpad_right", false))

	if left_pressed != right_pressed:
		if left_pressed:
			if not left_previous:
				ball_selection_move_requested.emit(-1)
				left_hold_time = 0.0
				left_repeat_time = 0.0
			else:
				left_hold_time += delta
				if left_hold_time >= dpad_initial_repeat_delay:
					left_repeat_time += delta
					while left_repeat_time >= dpad_repeat_interval:
						left_repeat_time -= dpad_repeat_interval
						ball_selection_move_requested.emit(-1)
		else:
			if not right_previous:
				ball_selection_move_requested.emit(1)
				right_hold_time = 0.0
				right_repeat_time = 0.0
			else:
				right_hold_time += delta
				if right_hold_time >= dpad_initial_repeat_delay:
					right_repeat_time += delta
					while right_repeat_time >= dpad_repeat_interval:
						right_repeat_time -= dpad_repeat_interval
						ball_selection_move_requested.emit(1)
	else:
		left_hold_time = 0.0
		left_repeat_time = 0.0
		right_hold_time = 0.0
		right_repeat_time = 0.0

	left_previous = left_pressed
	right_previous = right_pressed


func reset_dpad_repeat_state():
	left_previous = false
	right_previous = false
	left_release_time = 0.0
	right_release_time = 0.0
	left_hold_time = 0.0
	right_hold_time = 0.0
	left_repeat_time = 0.0
	right_repeat_time = 0.0


func process_swing():
	var button_b = bool(latest_data.get("button_b", false))

	if ball_selection_active:
		if button_b and not button_b_previous:
			ball_selection_cancel_requested.emit()
		button_b_previous = button_b
		swing_armed = false
		swing_peak = 0.0
		swing_peak_axes = Vector3.ZERO
		prepared_hook_amount = 0.0
		return

	if ignore_swing_until_b_release:
		button_b_previous = button_b
		if not button_b:
			ignore_swing_until_b_release = false
		return

	# Przytrzymanie B rozpoczyna przygotowanie rzutu.
	if button_b and not button_b_previous:
		throw_preparation_started.emit()
		swing_armed = false
		swing_peak = 0.0
		swing_peak_axes = Vector3.ZERO
		prepared_hook_amount = calculate_hook_amount()
		print("B PRESSED - THROW PREPARATION")
		print("Prepared hook: ", prepared_hook_amount)

	if button_b:
		# Use all three gyroscope axes so the swing is detected regardless
		# of how the phone rotates in the user's hand.
		var gyro_delta = Vector3(
			float(latest_data.get("gyro_pitch", 0.0)) - NEUTRAL_GYRO_PITCH,
			float(latest_data.get("gyro_roll", 0.0)) - NEUTRAL_GYRO_ROLL,
			float(latest_data.get("gyro_yaw", 0.0)) - NEUTRAL_GYRO_YAW
		)
		var swing_value = gyro_delta.length()

		if swing_value > swing_peak:
			swing_peak = swing_value
			swing_peak_axes = gyro_delta

		if not swing_armed and swing_peak >= swing_threshold:
			swing_armed = true
			print("SWING DETECTED! Peak: ", swing_peak)

	# Puszczenie B wykonuje rzut tylko po wykryciu zamachu.
	if not button_b and button_b_previous:
		if swing_armed:
			var strength_range = maxf(
				maximum_swing_value - swing_threshold,
				0.001
			)
			var normalized_swing := clampf(
				(swing_peak - swing_threshold) / strength_range,
				0.0,
				1.0
			)
			var curved_swing := pow(normalized_swing, swing_response_power)
			var strength := lerpf(minimum_throw_strength, 1.0, curved_swing)

			print("THROW RELEASED")
			print("Swing peak: ", swing_peak)
			print("Swing peak axes (pitch, roll, yaw): ", swing_peak_axes)
			print("Swing normalized: ", snappedf(normalized_swing, 0.001))
			print("Swing response: ", snappedf(curved_swing, 0.001))
			print("Swing strength: ", snappedf(strength, 0.001))
			print("Hook amount: ", prepared_hook_amount)
			throw_requested.emit(strength, prepared_hook_amount)
		else:
			print("B RELEASED - NO VALID SWING. Peak: ", swing_peak)

		reset_swing_state()

	button_b_previous = button_b


func calculate_hook_amount() -> float:
	# Natural phone position is the former maximum-right pose (about +90 degrees).
	# Hook is measured relative to that fixed reference angle.
	var acc_x = float(latest_data.get("acc_x", -1.0))
	var acc_y = float(latest_data.get("acc_y", 0.0))
	var measured_angle = rad_to_deg(atan2(-acc_y, -acc_x))
	var tilt_angle = wrapf(measured_angle - neutral_tilt_angle_degrees, -180.0, 180.0)
	var absolute_angle = absf(tilt_angle)

	# A normal release has a small natural right-to-left hook by default.
	# Phone tilt adjusts this bias; a skilled player can compensate it to zero.
	var hook_value = default_hook_bias
	var tilt_adjustment = 0.0

	if absolute_angle > tilt_dead_zone_degrees:
		var usable_angle = minf(absolute_angle, maximum_hook_tilt_degrees)
		var normalized = inverse_lerp(
			tilt_dead_zone_degrees,
			maximum_hook_tilt_degrees,
			usable_angle
		)
		# Curved response keeps small movements gentle.
		tilt_adjustment = signf(tilt_angle) * pow(
			clampf(normalized, 0.0, 1.0),
			hook_response_power
		) * tilt_adjustment_strength

	hook_value = clampf(default_hook_bias + tilt_adjustment, -1.0, 1.0)

	print(
		"PHONE TILT | measured: ", snappedf(measured_angle, 0.1),
		" deg | offset: ", snappedf(tilt_angle, 0.1),
		" deg | base hook: ", snappedf(default_hook_bias, 0.001),
		" | tilt adjustment: ", snappedf(tilt_adjustment, 0.001),
		" | final hook: ", snappedf(hook_value, 0.001)
	)
	return hook_value


func reset_swing_state():
	swing_armed = false
	swing_peak = 0.0
	swing_peak_axes = Vector3.ZERO
	prepared_hook_amount = 0.0
	button_b_previous = false


func reset_dpad_state():
	button_a_previous = false
	button_one_previous = false
	button_two_previous = false
	set_position_axis(0.0)
	position_release_time = 0.0
	reset_dpad_repeat_state()


func get_controller_data() -> Dictionary:
	return latest_data


func disconnect_from_phone() -> void:
	if game_over_controls_active:
		set_game_over_controls_active(false)

	var was_active := socket_initialized or connected or connection_state != &"disconnected"
	if dsu_controller != null and socket_initialized:
		dsu_controller.disconnect_from_phone()

	socket_initialized = false
	connected = false
	latest_data.clear()
	_set_active_player_connected(false)
	_set_connection_state(&"disconnected")

	set_aim_mode(false)
	reset_swing_state()
	reset_dpad_state()

	if was_active:
		controller_disconnected.emit()
	print("DSU disconnected")


func _apply_saved_control_settings() -> void:
	swing_threshold = AudioManager.controller_swing_threshold
	minimum_throw_strength = AudioManager.controller_minimum_throw_strength
	tilt_dead_zone_degrees = AudioManager.controller_tilt_dead_zone_degrees
	tilt_adjustment_strength = AudioManager.controller_tilt_adjustment_strength
