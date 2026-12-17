
extends Control

const PHONE_IP = "192.168.1.100"

var dsu: DSUController

var status_label: Label
var acc_label: Label
var gyro_label: Label
var tilt_label: Label
var buttons_label: Label

var refresh_timer := 0.0


func _ready():
	build_interface()

	dsu = DSUController.new()

	status_label.text = "Connecting..."

	if dsu.connect_to_phone(PHONE_IP):
		status_label.text = "Waiting for phone response..."
	else:
		status_label.text = "Socket initialization failed!"


func _process(delta):
	if dsu == null:
		return

	dsu.update_data()

	refresh_timer += delta

	if refresh_timer >= 0.1:
		refresh_timer = 0.0
		update_interface()


func build_interface():
	var background = ColorRect.new()
	background.color = Color("#171b24")
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)

	var margin = MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 30)
	margin.add_theme_constant_override("margin_right", 30)
	margin.add_theme_constant_override("margin_top", 25)
	margin.add_theme_constant_override("margin_bottom", 25)
	add_child(margin)

	var layout = VBoxContainer.new()
	layout.add_theme_constant_override("separation", 18)
	margin.add_child(layout)

	var title = Label.new()
	title.text = "DSU CONTROLLER"
	title.add_theme_font_size_override("font_size", 28)
	layout.add_child(title)

	status_label = Label.new()
	status_label.text = "Initializing..."
	layout.add_child(status_label)

	var separator = HSeparator.new()
	layout.add_child(separator)

	acc_label = Label.new()
	acc_label.add_theme_font_size_override("font_size", 18)
	layout.add_child(acc_label)

	gyro_label = Label.new()
	gyro_label.add_theme_font_size_override("font_size", 18)
	layout.add_child(gyro_label)

	tilt_label = Label.new()
	tilt_label.add_theme_font_size_override("font_size", 22)
	layout.add_child(tilt_label)

	separator = HSeparator.new()
	layout.add_child(separator)

	buttons_label = Label.new()
	buttons_label.add_theme_font_size_override("font_size", 18)
	layout.add_child(buttons_label)


func update_interface():
	var data = dsu.get_data()

	if data["connected"]:
		status_label.text = "CONNECTED | " + PHONE_IP
	else:
		status_label.text = "WAITING FOR DATA | " + PHONE_IP

	acc_label.text = (
		"ACCELEROMETER\n" +
        "X: %.4f    Y: %.4f    Z: %.4f"
		% [data["acc_x"], data["acc_y"], data["acc_z"]]
	)

	gyro_label.text = (
		"GYROSCOPE\n" +
        "Pitch: %.4f    Roll: %.4f    Yaw: %.4f"
		% [
			data["gyro_pitch"],
			data["gyro_roll"],
			data["gyro_yaw"]
		]
	)

	# The phone is neutral when ACC X is approximately -1 g.
	# Positive tilt means the phone is rotated to the user's right.
	var tilt_angle = rad_to_deg(atan2(-float(data["acc_y"]), -float(data["acc_x"])))
	var tilt_direction = "NEUTRAL"
	if tilt_angle > 3.0:
		tilt_direction = "RIGHT"
	elif tilt_angle < -3.0:
		tilt_direction = "LEFT"
	tilt_label.text = "PHONE TILT: %.1f° | %s" % [tilt_angle, tilt_direction]

	buttons_label.text = (
		"BUTTONS\n" +
		"A: " + str(data["button_a"]) +
		"    B: " + str(data["button_b"]) +
		"    1: " + str(data["button_one"]) +
		"    2: " + str(data["button_two"]) + "\n" +

		"PLUS: " + str(data["button_plus"]) +
		"    MINUS: " + str(data["button_minus"]) +
		"    HOME: " + str(data["button_home"]) + "\n" +

		"DPAD: ↑ " + str(data["dpad_up"]) +
		"    ↓ " + str(data["dpad_down"]) +
		"    ← " + str(data["dpad_left"]) +
		"    → " + str(data["dpad_right"])
	)


func _exit_tree():
	if dsu != null:
		dsu.disconnect_from_phone()
