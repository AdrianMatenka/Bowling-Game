extends Camera3D

@export_group("Camera Position")
@export var camera_lateral_offset: float = 0.0
@export var camera_height: float = 0.85
@export var camera_distance_behind_ball: float = 1.6
@export var focus_height: float = 0.35
@export var focus_point_z: float = -7.7
@export_range(20.0, 110.0, 1.0) var starting_fov: float = 42.0
@export_range(10.0, 90.0, 0.1) var manual_zoom_fov: float = 29.2
@export_range(0.05, 2.0, 0.05) var manual_zoom_duration: float = 0.25

@export_group("Shot Zoom")
@export_range(10.0, 90.0, 1.0) var zoom_fov: float = 36.0
@export_range(0.1, 5.0, 0.1) var zoom_in_duration: float = 1.7
@export_range(0.1, 5.0, 0.1) var zoom_out_duration: float = 0.8

var _ball: Node3D
var _pin_formation: Node3D
var _camera_z_position: float
var _shot_camera_active: bool = false
var _manual_zoom_active: bool = false
var _locked_camera_x: float
var _camera_tween: Tween


func _ready() -> void:
    process_priority = 2
    _ball = get_node("../BowlingBall") as Node3D
    _pin_formation = get_node("../PinFormation") as Node3D
    _camera_z_position = _ball.global_position.z + camera_distance_behind_ball

    _update_lateral_position()
    fov = starting_fov
    make_current()


func toggle_manual_zoom() -> void:
    if _shot_camera_active:
        return

    set_manual_zoom(not _manual_zoom_active)


func set_manual_zoom(enabled: bool) -> void:
    if _shot_camera_active:
        enabled = false

    if _manual_zoom_active == enabled:
        return

    _manual_zoom_active = enabled

    if not _shot_camera_active:
        _animate_fov(_get_idle_fov(), manual_zoom_duration)


func _get_idle_fov() -> float:
    return manual_zoom_fov if _manual_zoom_active else starting_fov


func _process(_delta: float) -> void:
    if not is_instance_valid(_ball):
        return

    var ball_is_launched := bool(_ball.get("has_launched"))

    if ball_is_launched and not _shot_camera_active:
        _shot_camera_active = true
        _manual_zoom_active = false
        _locked_camera_x = _ball.global_position.x + camera_lateral_offset
        _animate_fov(zoom_fov, zoom_in_duration)

    elif not ball_is_launched and _shot_camera_active:
        _shot_camera_active = false
        _animate_fov(_get_idle_fov(), zoom_out_duration)

    if _shot_camera_active:
        global_position.x = _locked_camera_x
        _look_at_front_pin()
    else:
        _update_lateral_position()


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


func _look_at_front_pin() -> void:
    var target_x := _pin_formation.global_position.x
    var target_z := focus_point_z

    # PinFormation creates the head pin first (row 0, column 0).
    if _pin_formation.get_child_count() > 0:
        var front_pin := _pin_formation.get_child(0) as Node3D
        if is_instance_valid(front_pin):
            target_x = front_pin.global_position.x
            target_z = front_pin.global_position.z

    look_at(
        Vector3(target_x, focus_height, target_z),
        Vector3.UP
    )


func _animate_fov(target_fov: float, duration: float) -> void:
    if _camera_tween != null and _camera_tween.is_running():
        _camera_tween.kill()

    _camera_tween = create_tween()
    _camera_tween.set_trans(Tween.TRANS_CUBIC)
    _camera_tween.set_ease(Tween.EASE_IN_OUT)
    _camera_tween.tween_property(self, "fov", target_fov, duration)
