
extends Node3D

signal standing_pins_changed(count: int)

const PIN_SCENE = preload("res://scenes/bowling/bowling_pin.tscn")
const EQUILATERAL_ROW_DEPTH_FACTOR: float = 0.8660254037844386

@export var pin_spacing: float = 0.3048
@export_range(0.0, 1.0) var standing_threshold: float = 0.6

var pins: Array[RigidBody3D] = []
var previous_standing_count: int = -1


func _ready():
    GameSessionData.session_started.connect(_on_game_session_started)
    set_process(GameSessionData.is_started)
    create_formation()
    previous_standing_count = get_standing_pins()
    print("Standing pins: ", previous_standing_count, " / 10")


func _on_game_session_started() -> void:
    set_process(true)
    for pin in pins:
        if not is_instance_valid(pin):
            continue
        pin.freeze = false
        pin.sleeping = false


func _process(_delta):
    var current_count = get_standing_pins()

    if current_count != previous_standing_count:
        previous_standing_count = current_count
        standing_pins_changed.emit(current_count)

        print(
            "Standing pins: ",
            current_count,
            " / 10"
        )


func create_formation():
    for row in range(4):
        for column in range(row + 1):
            var pin = PIN_SCENE.instantiate()

            var x_position = (column - row / 2.0) * pin_spacing
            # Keep all nearest-neighbor distances equal to 12 inches:
            # the rows are separated by pin_spacing * sin(60 degrees).
            var z_position = -row * pin_spacing * EQUILATERAL_ROW_DEPTH_FACTOR

            pin.position = Vector3(x_position, 0.21, z_position)
            pin.set_meta("formation_row", row)
            pin.set_meta("formation_column", column)
            # Keep the pin formation stable behind the setup menu.
            pin.freeze = not GameSessionData.is_started
            pin.sleeping = not GameSessionData.is_started

            add_child(pin)
            pins.append(pin)


func get_standing_pins() -> int:
    var standing_count = 0

    for pin in pins:
        if not is_instance_valid(pin):
            continue

        var uprightness = pin.global_transform.basis.y.normalized().dot(Vector3.UP)

        if uprightness >= standing_threshold:
            standing_count += 1

    return standing_count


func get_fallen_pins() -> Array[RigidBody3D]:
    var fallen_pins: Array[RigidBody3D] = []

    for pin in pins:
        if not is_instance_valid(pin):
            continue

        var uprightness = pin.global_transform.basis.y.normalized().dot(Vector3.UP)

        if uprightness < standing_threshold:
            fallen_pins.append(pin)

    return fallen_pins


func remove_fallen_pins():
    var fallen_pins = get_fallen_pins()

    for pin in fallen_pins:
        pins.erase(pin)
        pin.queue_free()

    previous_standing_count = get_standing_pins()
    standing_pins_changed.emit(previous_standing_count)



func reset_formation():
    for pin in pins:
        if is_instance_valid(pin):
            pin.queue_free()

    pins.clear()

    await get_tree().process_frame

    create_formation()

    previous_standing_count = get_standing_pins()
    standing_pins_changed.emit(previous_standing_count)

    print("Pin formation reset: 10 / 10")

