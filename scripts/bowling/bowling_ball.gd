extends RigidBody3D

signal manual_reset_requested

@export_group("Movement")
@export var steering_force: float = 18.0
@export var launch_impulse: float = 110.0
@export var hook_lateral_acceleration: float = 0.6

@export_group("Throw Animation")
@export_range(0.05, 0.8, 0.05) var release_transition_duration: float = 0.22

var spawn_position: Vector3
var lane_offset_x: float = 0.0
var has_launched: bool = false
var hook_amount: float = 0.0
var _pending_launch_strength: float = 1.0
var is_releasing: bool = false
var _launch_tween: Tween


func _ready() -> void:
    spawn_position = global_position

    # The camera places the frozen ball in the player's right hand.
    freeze = true


func _physics_process(delta: float) -> void:
    if is_releasing:
        return

    handle_movement()
    handle_actions()


func handle_movement() -> void:
    var direction := 0.0

    if Input.is_action_pressed("move_left"):
        direction -= 1.0

    if Input.is_action_pressed("move_right"):
        direction += 1.0

    if has_launched:
        var forward_speed = maxf(-linear_velocity.z, 0.0)
        var speed_factor = clampf(forward_speed / 8.0, 0.0, 1.0)
        # Apply lateral acceleration only. Keep the forward launch impulse independent.
        var hook_force_x = hook_amount * hook_lateral_acceleration * mass * speed_factor
        apply_central_force(Vector3(direction * steering_force + hook_force_x, 0.0, 0.0))
    else:
        # Adjust the eventual release position, not the camera-relative hand position.
        lane_offset_x = clampf(
            lane_offset_x + direction * 3.0 * get_physics_process_delta_time(),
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
    is_releasing = true
    hook_amount = clampf(hook, -1.0, 1.0)
    _pending_launch_strength = clampf(strength, 0.0, 1.0)
    freeze = true

    var release_position := spawn_position + Vector3(lane_offset_x, 0.0, 0.0)

    # Move the ball from the hand to the lane's release point before applying physics.
    _launch_tween = create_tween()
    _launch_tween.set_trans(Tween.TRANS_CUBIC)
    _launch_tween.set_ease(Tween.EASE_IN)
    _launch_tween.tween_property(
        self,
        "global_position",
        release_position,
        release_transition_duration
    )
    _launch_tween.finished.connect(_finish_launch)

    print("Ball release animation started | Hook: ", hook_amount)


func _finish_launch() -> void:
    is_releasing = false
    freeze = false
    sleeping = false

    var final_impulse := launch_impulse * _pending_launch_strength
    apply_central_impulse(Vector3(0.0, 0.0, -final_impulse))

    print("Ball launched! Impulse: ", final_impulse, " | Hook: ", hook_amount)


func reset_ball() -> void:
    if _launch_tween != null and _launch_tween.is_running():
        _launch_tween.kill()

    is_releasing = false
    freeze = true

    linear_velocity = Vector3.ZERO
    angular_velocity = Vector3.ZERO
    sleeping = true

    global_position = spawn_position
    global_rotation = Vector3.ZERO

    has_launched = false
    hook_amount = 0.0
