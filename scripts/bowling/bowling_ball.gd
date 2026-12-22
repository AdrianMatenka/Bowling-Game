extends RigidBody3D

signal manual_reset_requested

@export_group("Movement")
@export var steering_force: float = 18.0
@export var launch_impulse: float = 110.0
@export var hook_lateral_acceleration: float = 0.6

@export_group("Throw Animation")
@export_range(0.1, 0.8, 0.05) var release_transition_duration: float = 0.32
@export_range(0.0, 0.8, 0.05) var release_forward_offset: float = 0.25

var spawn_position: Vector3
var lane_offset_x: float = 0.0
var has_launched: bool = false
var hook_amount: float = 0.0
var _pending_launch_strength: float = 1.0
var is_releasing: bool = false
var _launch_tween: Tween
var _release_start_position: Vector3
var _release_control_position: Vector3
var _release_end_position: Vector3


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

    # Align the camera first, then capture the ball's final hand position.
    var camera := get_node_or_null("../MainCamera")
    if camera != null and camera.has_method("align_to_lane_offset"):
        camera.align_to_lane_offset(lane_offset_x)

    _release_start_position = global_position
    _release_end_position = spawn_position + Vector3(
        lane_offset_x,
        0.0,
        -release_forward_offset
    )

    var release_delta := _release_end_position - _release_start_position
    _release_control_position = Vector3(
        _release_start_position.x + release_delta.x * 0.25,
        lerpf(_release_start_position.y, _release_end_position.y, 0.45) + 0.04,
        _release_start_position.z + release_delta.z * 0.75
    )

    has_launched = true
    is_releasing = true
    hook_amount = clampf(hook, -1.0, 1.0)
    _pending_launch_strength = clampf(strength, 0.0, 1.0)
    freeze = true

    # One curved movement: the ball recenters from the right hand while
    # already moving forward, instead of sliding sideways and then launching.
    _launch_tween = create_tween()
    _launch_tween.set_trans(Tween.TRANS_CUBIC)
    _launch_tween.set_ease(Tween.EASE_IN_OUT)
    _launch_tween.tween_method(
        _update_release_path,
        0.0,
        1.0,
        release_transition_duration
    )
    _launch_tween.finished.connect(_finish_launch)

    print("Ball release animation started | Hook: ", hook_amount)


func _update_release_path(progress: float) -> void:
    var inverse_progress := 1.0 - progress
    global_position = (
        inverse_progress * inverse_progress * _release_start_position
        + 2.0 * inverse_progress * progress * _release_control_position
        + progress * progress * _release_end_position
    )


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
