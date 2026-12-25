extends RigidBody3D

signal manual_reset_requested

const DEFAULT_BALL_COLLISION_RADIUS: float = 0.108

@export_group("Movement")
@export var steering_force: float = 18.0
@export var launch_impulse: float = 68.0
@export var hook_lateral_acceleration: float = 0.6

var spawn_position: Vector3
var has_launched: bool = false
var hook_amount: float = 0.0
var aim_angle_radians: float = 0.0
var dpad_movement_axis: float = 0.0
var _rolling_audio_player: AudioStreamPlayer3D

@export var keyboard_movement_speed: float = 3.0
@export var dpad_movement_speed: float = 0.65


func _ready() -> void:
    # Remember the raised starting position. Reset returns the ball here.
    spawn_position = global_position
    freeze = true
    process_priority = 1
    body_entered.connect(_on_body_entered)


func _process(delta: float) -> void:
    if not GameSessionData.is_started:
        return
    if not has_launched:
        handle_pre_launch_movement(delta)


func _physics_process(delta: float) -> void:
    if not GameSessionData.is_started:
        return
    if has_launched:
        handle_in_flight_movement()
        if _rolling_audio_player != null and is_instance_valid(_rolling_audio_player):
            AudioManager.update_rolling_player(_rolling_audio_player, linear_velocity.length())
    handle_actions()


func handle_pre_launch_movement(delta: float) -> void:
    var keyboard_direction := 0.0

    if Input.is_action_pressed("move_left"):
        keyboard_direction -= 1.0

    if Input.is_action_pressed("move_right"):
        keyboard_direction += 1.0

    var movement_speed := (
        keyboard_direction * keyboard_movement_speed
        + dpad_movement_axis * dpad_movement_speed
    )

    if is_zero_approx(movement_speed):
        return

    global_position.x = clampf(
        global_position.x + movement_speed * delta,
        -0.45,
        0.45
    )


func handle_in_flight_movement() -> void:
    var direction := 0.0

    if Input.is_action_pressed("move_left"):
        direction -= 1.0

    if Input.is_action_pressed("move_right"):
        direction += 1.0

    var forward_speed := maxf(-linear_velocity.z, 0.0)
    var speed_factor := clampf(forward_speed / 8.0, 0.0, 1.0)
    var hook_force_x := hook_amount * hook_lateral_acceleration * mass * speed_factor
    apply_central_force(Vector3(direction * steering_force + hook_force_x, 0.0, 0.0))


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
    dpad_movement_axis = 0.0
    hook_amount = clampf(hook, -1.0, 1.0)
    freeze = false
    sleeping = false

    # The selected aim angle rotates the initial launch direction around Y.
    var launch_direction := Vector3(
        sin(aim_angle_radians),
        0.0,
        -cos(aim_angle_radians)
    ).normalized()

    var normalized_strength := clampf(strength, 0.0, 1.0)
    var final_impulse := launch_impulse * normalized_strength
    apply_central_impulse(launch_direction * final_impulse)

    # Give the ball a realistic initial forward roll instead of making it
    # slide from a standstill and lose excessive speed while friction spins it up.
    var rolling_axis := Vector3(cos(aim_angle_radians), 0.0, sin(aim_angle_radians))
    var initial_linear_speed := final_impulse / maxf(mass, 0.001)
    var target_rolling_speed := initial_linear_speed / _get_ball_collision_radius()
    angular_velocity = rolling_axis.normalized() * target_rolling_speed

    _rolling_audio_player = AudioManager.create_rolling_player(self)

    print(
        "Ball launched! Impulse: ",
        final_impulse,
        " | Expected speed: ",
        snappedf(initial_linear_speed * 3.6, 0.1),
        " km/h | Rolling spin: ",
        snappedf(target_rolling_speed, 0.1),
        " rad/s | Hook: ",
        hook_amount,
        " | Aim angle: ",
        rad_to_deg(aim_angle_radians),
        " degrees"
    )


func _get_ball_collision_radius() -> float:
    var collision_shape := get_node_or_null("CollisionShape3D") as CollisionShape3D
    if collision_shape != null and collision_shape.shape is SphereShape3D:
        var sphere_shape := collision_shape.shape as SphereShape3D
        return sphere_shape.radius
    return DEFAULT_BALL_COLLISION_RADIUS


func set_visual_model(model_path: String) -> bool:
    var packed_scene := load(model_path) as PackedScene
    if packed_scene == null:
        push_error("Could not load bowling ball model: " + model_path)
        return false

    var model_instance := packed_scene.instantiate() as Node3D
    if model_instance == null:
        push_error("Bowling ball model root must be Node3D: " + model_path)
        return false

    var previous_model := get_node_or_null("BowlingBallModel")
    var insert_index := get_child_count()
    if previous_model != null:
        insert_index = previous_model.get_index()
        previous_model.name = "BowlingBallModel_Old"

    model_instance.name = "BowlingBallModel"
    add_child(model_instance)
    move_child(model_instance, insert_index)

    if previous_model != null:
        previous_model.queue_free()

    print("Selected bowling ball visual: ", model_path)
    return true


func reset_ball() -> void:
    if _rolling_audio_player != null and is_instance_valid(_rolling_audio_player):
        _rolling_audio_player.stop()
        _rolling_audio_player.queue_free()
    _rolling_audio_player = null

    freeze = true

    linear_velocity = Vector3.ZERO
    angular_velocity = Vector3.ZERO
    sleeping = true

    global_position = spawn_position
    global_rotation = Vector3.ZERO

    has_launched = false
    hook_amount = 0.0
    dpad_movement_axis = 0.0


func _on_body_entered(body: Node) -> void:
    if not has_launched:
        return

    if body.is_in_group("bowling_pin"):
        AudioManager.play_ball_pin_impact(global_position)
