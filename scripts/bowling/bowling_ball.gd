extends RigidBody3D

signal manual_reset_requested

@export_group("Movement")
@export var steering_force: float = 18.0
@export var launch_impulse: float = 35.0

var spawn_position: Vector3
var has_launched: bool = false


func _ready():
    spawn_position = global_position

    # Kula czeka na rozpoczęcie rzutu.
    freeze = true


func _physics_process(delta):
    handle_movement()
    handle_actions()


func handle_movement():
    var direction := 0.0

    if Input.is_action_pressed("move_left"):
        direction -= 1.0

    if Input.is_action_pressed("move_right"):
        direction += 1.0

    if has_launched:
        apply_central_force(Vector3(direction * steering_force, 0.0, 0.0))
    else:
        global_position.x += direction * 3.0 * get_physics_process_delta_time()


func handle_actions():
    if Input.is_action_just_pressed("launch") and not has_launched:
        launch()

    if Input.is_action_just_pressed("reset_ball"):
        reset_ball()
        manual_reset_requested.emit()


func launch(strength: float = 1.0):
    has_launched = true
    freeze = false

    var final_impulse = launch_impulse * strength

    apply_central_impulse(
        Vector3(0.0, 0.0, -final_impulse)
    )

    print("Ball launched! Impulse: ", final_impulse)


func reset_ball():
    freeze = true

    linear_velocity = Vector3.ZERO
    angular_velocity = Vector3.ZERO

    sleeping = true

    global_position = spawn_position
    global_rotation = Vector3.ZERO

    has_launched = false
