
extends Node

const PHONE_IP = "192.168.1.100"

var dsu: DSUController


func _ready():
	dsu = DSUController.new()

	print("Initializing DSU connection...")

	if dsu.connect_to_phone(PHONE_IP):
		print("DSU socket initialized successfully!")
	else:
		print("Failed to initialize DSU connection!")


func _process(_delta):
	if dsu == null:
		return

	dsu.update_data()

	var data = dsu.get_data()

	if data["connected"]:
		print(
			"ACC: ",
			data["acc_x"], ", ",
			data["acc_y"], ", ",
			data["acc_z"],
			" | GYRO: ",
			data["gyro_pitch"], ", ",
			data["gyro_roll"], ", ",
			data["gyro_yaw"]
		)
