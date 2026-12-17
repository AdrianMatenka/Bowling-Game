
extends Node

signal controller_connected
signal controller_disconnected
signal controller_data_updated(data: Dictionary)

signal throw_requested(strength: float)
signal position_adjusted(direction: int)

const PHONE_IP = "192.168.1.101"

# Wartości odczytane w pionowej pozycji telefonu.
# Są tymczasowe i będą później kalibrowane.
const NEUTRAL_GYRO_PITCH = 0.0055
const NEUTRAL_GYRO_ROLL = 0.0033
const NEUTRAL_GYRO_YAW = 0.6862

# Wstępny próg wykrywania zamachu.
@export var swing_threshold: float = 50.0

# Wartość, przy której zamach osiąga maksymalną siłę.
@export var maximum_swing_value: float = 230.0

# Minimalna siła dopuszczająca wykonanie rzutu.
@export_range(0.0, 1.0) var minimum_throw_strength: float = 0.15

var dsu_controller: DSUController

var socket_initialized: bool = false
var connected: bool = false

var latest_data: Dictionary = {}

var button_b_previous: bool = false
var left_previous: bool = false
var right_previous: bool = false

var swing_armed: bool = false
var swing_peak: float = 0.0


func _ready():
	print("!!! NEW BOWLING CONTROLLER SCRIPT !!!")

	print("Initializing DSU Controller...")

	dsu_controller = DSUController.new()
	socket_initialized = dsu_controller.connect_to_phone(PHONE_IP)

	if socket_initialized:
		print("DSU initialized. Waiting for data...")
	else:
		print("ERROR: DSU initialization failed")


func _process(_delta):
	if not socket_initialized:
		return

	dsu_controller.update_data()

	latest_data = dsu_controller.get_data()

	var connection_status = bool(
		latest_data.get("connected", false)
	)

	if connection_status != connected:
		connected = connection_status

		if connected:
			print("DSU CONNECTED!")
			controller_connected.emit()
		else:
			print("DSU DISCONNECTED!")
			controller_disconnected.emit()
			reset_swing_state()

	if not connected:
		return

	controller_data_updated.emit(latest_data)

	print("PROCESSING NEW CONTROLLER INPUT")
	process_dpad()
	process_swing()


func process_dpad():
	var left_pressed = bool(latest_data.get("dpad_left", false))
	var right_pressed = bool(latest_data.get("dpad_right", false))

	if left_pressed and not left_previous:
		position_adjusted.emit(-1)
		print("D-PAD LEFT")

	if right_pressed and not right_previous:
		position_adjusted.emit(1)
		print("D-PAD RIGHT")

	left_previous = left_pressed
	right_previous = right_pressed


func process_swing():
	var button_b = bool(latest_data.get("button_b", false))

	# Przytrzymanie B rozpoczyna przygotowanie rzutu.
	if button_b and not button_b_previous:
		swing_armed = false
		swing_peak = 0.0

		print("B PRESSED - THROW PREPARATION")

	if button_b:
		var gyro_roll = float(
			latest_data.get("gyro_roll", 0.0)
		)

		var swing_value = abs(
			gyro_roll - NEUTRAL_GYRO_ROLL
		)

		swing_peak = max(swing_peak, swing_value)

		if not swing_armed and swing_peak >= swing_threshold:
			swing_armed = true
			print("SWING DETECTED!")

	# Puszczenie B wykonuje rzut tylko po wykryciu zamachu.
	if not button_b and button_b_previous:
		if swing_armed:
			var strength = clamp(
				(swing_peak - swing_threshold) /
				(maximum_swing_value - swing_threshold),
				minimum_throw_strength,
				1.0
			)

			print("THROW RELEASED")
			print("Swing strength: ", strength)

			throw_requested.emit(strength)
		else:
			print("B RELEASED - NO VALID SWING")

		reset_swing_state()

	button_b_previous = button_b


func reset_swing_state():
	swing_armed = false
	swing_peak = 0.0
	button_b_previous = false


func get_controller_data() -> Dictionary:
	return latest_data


func disconnect_from_phone():
	if dsu_controller != null and socket_initialized:
		dsu_controller.disconnect_from_phone()

	socket_initialized = false
	connected = false
	latest_data.clear()

	reset_swing_state()

	controller_disconnected.emit()
	print("DSU disconnected")
