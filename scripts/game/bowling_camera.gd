extends Camera3D

@export_group("First-Person View")
@export var camera_position: Vector3 = Vector3(0.0, 1.8, 13.0)
@export var focus_point: Vector3 = Vector3(0.0, 0.35, -7.8)
@export var held_ball_offset: Vector3 = Vector3(0.38, -0.65, -1.25)
@export_range(20.0, 110.0, 1.0) var starting_fov: float = 70.0

@export_group("Shot Zoom")
@export_range(10.0, 90.0, 1.0) var zoom_fov: float = 36.0
@export_range(0.1, 5.0, 0.1) var zoom_in_duration: float = 1.7
@export_range(0.1, 5.0, 0.1) var zoom_out_duration: float = 0.8

var _ball: RigidBody3D
var _shot_camera_active: bool = false
var _camera_tween: Tween


func _ready() -> void:
    _ball = get_node("../BowlingBall") as RigidBody3D

    global_position = camera_position
    look_at(focus_point, Vector3.UP)
    fov = starting_fov
    make_current()
    _position_ball_in_hand()


func _process(_delta: float) -> void:
    if not is_instance_valid(_ball):
        return

    var ball_is_launched := bool(_ball.get("has_launched"))

    if not ball_is_launched:
        _position_ball_in_hand()

    if ball_is_launched and not _shot_camera_active:
        _shot_camera_active = true
        _animate_fov(zoom_fov, zoom_in_duration)

    elif not ball_is_launched and _shot_camera_active:
        _shot_camera_active = false
        _animate_fov(starting_fov, zoom_out_duration)


func _position_ball_in_hand() -> void:
    # Camera-relative position: the ball sits low and to the right,
    # like it is being held in the player's right hand.
    _ball.global_position = global_transform * held_ball_offset


func _animate_fov(target_fov: float, duration: float) -> void:
    if _camera_tween != null and _camera_tween.is_running():
        _camera_tween.kill()

    _camera_tween = create_tween()
    _camera_tween.set_trans(Tween.TRANS_CUBIC)
    _camera_tween.set_ease(Tween.EASE_IN_OUT)
    _camera_tween.tween_property(self, "fov", target_fov, duration)
