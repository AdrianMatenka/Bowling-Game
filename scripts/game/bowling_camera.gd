extends Camera3D

@export_group("Camera Position")
@export var camera_lateral_offset: float = -0.08
@export var camera_height: float = 1.8
@export var camera_distance_behind_ball: float = 0.9
@export var focus_height: float = 0.35
@export var focus_point_z: float = -7.8
@export var first_pin_aim_height_offset: float = 0.19
@export_range(20.0, 110.0, 1.0) var starting_fov: float = 70.0

@export_group("Shot Zoom")
@export_range(10.0, 90.0, 1.0) var zoom_fov: float = 36.0
@export_range(0.1, 5.0, 0.1) var zoom_in_duration: float = 1.7
@export_range(0.1, 5.0, 0.1) var zoom_out_duration: float = 0.8

var _ball: Node3D
var _camera_z_position: float
var _first_pin_aim_point: Vector3
var _shot_camera_locked_x: float
var _shot_camera_active: bool = false
var _camera_tween: Tween


func _ready() -> void:
    _ball = get_node("../BowlingBall") as Node3D
    _camera_z_position = _ball.global_position.z + camera_distance_behind_ball
    _first_pin_aim_point = Vector3(0.0, focus_height, focus_point_z)

    _update_lateral_position()
    fov = starting_fov
    make_current()

    # PinFormation creates its pin nodes in _ready(). Resolve the front pin
    # after all scene nodes have completed their own _ready callbacks.
    call_deferred("_cache_first_pin_aim_point")


func _process(_delta: float) -> void:
    if not is_instance_valid(_ball):
        return

    var ball_is_launched := bool(_ball.get("has_launched"))

    if ball_is_launched:
        if not _shot_camera_active:
            _shot_camera_active = true
            _shot_camera_locked_x = global_position.x

            # Lock the camera at its current lateral position and aim at the
            # fixed starting position of the front-most pin.
            look_at(_first_pin_aim_point, Vector3.UP)
            _animate_fov(zoom_fov, zoom_in_duration)
        else:
            global_position.x = _shot_camera_locked_x

        # Do not follow the ball or change the camera aim while it is in motion.
        return

    if _shot_camera_active:
        _shot_camera_active = false
        _animate_fov(starting_fov, zoom_out_duration)

    # Before the next throw, resume the one-to-one lateral follow.
    _update_lateral_position()


func _cache_first_pin_aim_point() -> void:
    var pin_formation := get_node("../PinFormation") as Node3D

    if pin_formation.get_child_count() == 0:
        return

    var first_pin := pin_formation.get_child(0) as Node3D

    if first_pin != null:
        _first_pin_aim_point = (
            first_pin.global_position
            + Vector3.UP * first_pin_aim_height_offset
        )


func _update_lateral_position() -> void:
    var ball_x := _ball.global_position.x

    global_position = Vector3(
        ball_x + camera_lateral_offset,
        camera_height,
        _camera_z_position
    )
    look_at(
        Vector3(ball_x, focus_height, focus_point_z),
        Vector3.UP
    )


func _animate_fov(target_fov: float, duration: float) -> void:
    if _camera_tween != null and _camera_tween.is_running():
        _camera_tween.kill()

    _camera_tween = create_tween()
    _camera_tween.set_trans(Tween.TRANS_CUBIC)
    _camera_tween.set_ease(Tween.EASE_IN_OUT)
    _camera_tween.tween_property(self, "fov", target_fov, duration)
