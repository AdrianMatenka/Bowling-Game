extends Camera3D

@export_group("Camera Position")
@export var camera_position: Vector3 = Vector3(-0.4, 1.8, 12.0)
@export var focus_point: Vector3 = Vector3(0.0, 0.35, -7.8)
@export_range(20.0, 110.0, 1.0) var starting_fov: float = 70.0

@export_group("Shot Zoom")
@export_range(10.0, 90.0, 1.0) var zoom_fov: float = 36.0
@export_range(0.1, 5.0, 0.1) var zoom_in_duration: float = 1.7
@export_range(0.1, 5.0, 0.1) var zoom_out_duration: float = 0.8

var _ball: Node
var _shot_camera_active: bool = false
var _camera_tween: Tween


func _ready() -> void:
    _ball = get_node("../BowlingBall")

    # The camera is offset slightly to the left of the lane center.
    # This keeps the unchanged ball position visible in the lower-right
    # area of the frame without moving the ball to match the camera.
    global_position = camera_position
    look_at(focus_point, Vector3.UP)
    fov = starting_fov
    make_current()


func _process(_delta: float) -> void:
    if not is_instance_valid(_ball):
        return

    var ball_is_launched := bool(_ball.get("has_launched"))

    if ball_is_launched and not _shot_camera_active:
        _shot_camera_active = true
        _animate_fov(zoom_fov, zoom_in_duration)

    elif not ball_is_launched and _shot_camera_active:
        _shot_camera_active = false
        _animate_fov(starting_fov, zoom_out_duration)


func _animate_fov(target_fov: float, duration: float) -> void:
    if _camera_tween != null and _camera_tween.is_running():
        _camera_tween.kill()

    _camera_tween = create_tween()
    _camera_tween.set_trans(Tween.TRANS_CUBIC)
    _camera_tween.set_ease(Tween.EASE_IN_OUT)
    _camera_tween.tween_property(self, "fov", target_fov, duration)
