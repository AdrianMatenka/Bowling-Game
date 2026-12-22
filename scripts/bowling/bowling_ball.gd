extends RigidBody3D

signal manual_reset_requested

@export_group("Movement")
@export var steering_force: float = 18.0
@export var launch_impulse: float = 110.0
@export var hook_lateral_acceleration: float = 0.6

var spawn_position: Vector3
var has_launched: bool = false
var hook_amount: float = 0.0
var aim_angle_radians: float = 0.0


func _ready() -> void:
    # Remember the raised starting position. Reset returns the ball here.
    spawn_position = global_position
    freeze = true


func _physics_process(delta: float) -> void:
    handle_movement(delta)
    handle_actions()


func handle_movement(delta: float) -> void:
    var direction := 0.0

    if Input.is_action_pressed("move_left"):
        direction -= 1.0

    if Input.is_action_pressed("move_right"):
        direction += 1.0

    if has_launched:
        var forward_speed := maxf(-linear_velocity.z, 0.0)
        var speed_factor := clampf(forward_speed / 8.0, 0.0, 1.0)
        var hook_force_x := hook_amount * hook_lateral_acceleration * mass * speed_factor
        apply_central_force(Vector3(direction * steering_force + hook_force_x, 0.0, 0.0))
    else:
        # Keyboard and D-pad both move the actual ball on the lane.
        global_position.x = clampf(
            global_position.x + direction * 3.0 * delta,
            -0.45,
            0.45
        )


func handle_actions() -> void:
    if Input.is_action_just_pressed("launch") and not has_launched:
        launch()

    if Input.is_action_just_pressed("reset_ball"):
        reset_ball()
        manual_reset_requested.emit()


func launch(strength: float = 1.0, hook: float = 0.0) -> void:
    if has_launched:
        return

    has_launched = true
    hook_amount = clampf(hook, -1.0, 1.0)
    freeze = false
    sleeping = false

    # The selected aim angle rotates the initial launch direction around Y.
    var launch_direction := Vector3(
        sin(aim_angle_radians),
        0.0,
        -cos(aim_angle_radians)
    ).normalized()

    var final_impulse := launch_impulse * clampf(strength, 0.0, 1.0)
    apply_central_impulse(launch_direction * final_impulse)

    print(
        "Ball launched! Impulse: ",
        final_impulse,
        " | Hook: ",
        hook_amount,
        " | Aim angle: ",
        rad_to_deg(aim_angle_radians),
        " degrees"
    )


func reset_ball() -> void:
    freeze = true

    linear_velocity = Vector3.ZERO
    angular_velocity = Vector3.ZERO
    sleeping = true

    global_position = spawn_position
    global_rotation = Vector3.ZERO

    has_launched = false
    hook_amount = 0.0
