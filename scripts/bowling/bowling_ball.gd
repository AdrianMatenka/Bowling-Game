extends RigidBody3D

signal manual_reset_requested

@export_group("Movement")
@export var steering_force: float = 18.0
@export var launch_impulse: float = 70.0
@export var hook_force: float = 1.5
@export var hook_spin_torque: float = 0.12

var spawn_position: Vector3
var has_launched: bool = false
var hook_amount: float = 0.0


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
        var forward_speed = maxf(-linear_velocity.z, 0.0)
        var speed_factor = clampf(forward_speed / 8.0, 0.0, 1.0)
        var hook_force_x = hook_amount * hook_force * speed_factor
        apply_central_force(Vector3(direction * steering_force + hook_force_x, 0.0, 0.0))

        if speed_factor > 0.0 and absf(hook_amount) > 0.001:
            apply_torque(Vector3(0.0, 0.0, hook_amount * hook_spin_torque * speed_factor))
    else:
        global_position.x += direction * 3.0 * get_physics_process_delta_time()


func handle_actions():
    if Input.is_action_just_pressed("launch") and not has_launched:
        launch()

    if Input.is_action_just_pressed("reset_ball"):
        reset_ball()
        manual_reset_requested.emit()


func launch(strength: float = 1.0, hook: float = 0.0):
    has_launched = true
    hook_amount = clampf(hook, -1.0, 1.0)
    freeze = false

    var final_impulse = launch_impulse * strength

    apply_central_impulse(
        Vector3(0.0, 0.0, -final_impulse)
    )

    print("Ball launched! Impulse: ", final_impulse, " | Hook: ", hook_amount)


func reset_ball():
    freeze = true

    linear_velocity = Vector3.ZERO
    angular_velocity = Vector3.ZERO

    sleeping = true

    global_position = spawn_position
    global_rotation = Vector3.ZERO

    has_launched = false
    hook_amount = 0.0
