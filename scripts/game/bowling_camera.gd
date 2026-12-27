extends Camera3D

@export_group("Camera Position")
@export var camera_lateral_offset: float = 0.0
@export var camera_height: float = 0.85
@export var camera_distance_behind_ball: float = 1.6
@export var focus_height: float = 0.35
@export_range(0.1, 2.0, 0.05) var shot_focus_transition_duration: float = 0.85
@export var focus_point_z: float = -7.7
@export_range(20.0, 110.0, 1.0) var starting_fov: float = 55.0
@export_range(10.0, 90.0, 0.1) var manual_zoom_fov: float = 29.2
@export_range(0.05, 2.0, 0.05) var manual_zoom_duration: float = 0.25

@export_group("Shot Zoom")
@export_range(10.0, 90.0, 1.0) var zoom_fov: float = 36.0
@export_range(0.1, 5.0, 0.1) var zoom_in_duration: float = 1.7
@export_range(0.1, 5.0, 0.1) var zoom_out_duration: float = 0.8

var _ball: Node3D
var _pin_formation: Node3D
var _front_pin_focus_position: Vector3
var _camera_z_position: float
var _shot_camera_active: bool = false
var _manual_zoom_active: bool = false
var _locked_camera_x: float
var _current_focus_target: Vector3
var _camera_tween: Tween
var _focus_tween: Tween


func _ready() -> void:
    process_priority = 2
    _ball = get_node("../BowlingBall") as Node3D
    _pin_formation = get_node("../PinFormation") as Node3D
    # Capture the nominal head-pin focus point once from the formation origin.
    # It stays fixed even when the physical pin is knocked over or removed.
    _front_pin_focus_position = _pin_formation.to_global(Vector3(0.0, focus_height, 0.0))
    _camera_z_position = _ball.global_position.z + camera_distance_behind_ball
    _current_focus_target = Vector3(
        _ball.global_position.x,
        focus_height,
        focus_point_z
    )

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
        _animate_focus_target(_front_pin_focus_position, shot_focus_transition_duration)
        _animate_fov(zoom_fov, zoom_in_duration)

    elif not ball_is_launched and _shot_camera_active:
        _shot_camera_active = false
        var idle_focus_target := Vector3(
            _ball.global_position.x,
            focus_height,
            focus_point_z
        )
        _animate_focus_target(idle_focus_target, zoom_out_duration)
        _animate_fov(_get_idle_fov(), zoom_out_duration)

    if _shot_camera_active:
        global_position.x = _locked_camera_x
        _apply_camera_focus()
    else:
        _update_lateral_position()


func _update_lateral_position() -> void:
    var ball_x := _ball.global_position.x

    global_position = Vector3(
        ball_x + camera_lateral_offset,
        camera_height,
        _camera_z_position
    )

    # Follow the player's lateral ball placement while idle. During a focus
    # transition, let the tween finish instead of overwriting its target.
    if _focus_tween == null or not _focus_tween.is_running():
        _current_focus_target = Vector3(ball_x, focus_height, focus_point_z)

    _apply_camera_focus()


func _animate_focus_target(target: Vector3, duration: float) -> void:
    if _focus_tween != null and _focus_tween.is_running():
        _focus_tween.kill()

    _focus_tween = create_tween()
    _focus_tween.set_trans(Tween.TRANS_CUBIC)
    _focus_tween.set_ease(Tween.EASE_IN_OUT)
    _focus_tween.tween_property(self, "_current_focus_target", target, duration)


func _apply_camera_focus() -> void:
    look_at(_current_focus_target, Vector3.UP)


func _animate_fov(target_fov: float, duration: float) -> void:
    if _camera_tween != null and _camera_tween.is_running():
        _camera_tween.kill()

    _camera_tween = create_tween()
    _camera_tween.set_trans(Tween.TRANS_CUBIC)
    _camera_tween.set_ease(Tween.EASE_IN_OUT)
    _camera_tween.tween_property(self, "fov", target_fov, duration)
