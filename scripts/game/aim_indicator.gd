extends Node3D

@export_group("Trajectory")
@export var trajectory_length: float = 5.8
@export var dash_length: float = 0.22
@export var dash_gap: float = 0.16
@export var indicator_height: float = 0.226

@export_group("Direction Arcs")
@export var arc_radius: float = 0.34
@export_range(8, 48, 1) var arc_segments: int = 24

var _ball: Node3D
var _aim_angle: float = 0.0
var _is_aiming: bool = false

var _material: StandardMaterial3D
var _dashes: Array[MeshInstance3D] = []
var _arc_pieces: Array[MeshInstance3D] = []
var _arrow_wings: Array[MeshInstance3D] = []


func _ready() -> void:
    process_priority = 3
    _ball = get_node("../BowlingBall") as Node3D
    _create_visuals()
    visible = false


func set_aiming(enabled: bool) -> void:
    _is_aiming = enabled
    visible = enabled


func set_aim_angle(angle_radians: float) -> void:
    _aim_angle = angle_radians


func _process(_delta: float) -> void:
    if not _is_aiming or not is_instance_valid(_ball):
        return

    _update_visuals()


func _create_visuals() -> void:
    _material = StandardMaterial3D.new()
    _material.albedo_color = Color(1.0, 0.035, 0.015, 1.0)
    _material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    _material.emission_enabled = true
    _material.emission = Color(1.0, 0.02, 0.01)
    _material.emission_energy_multiplier = 1.4

    var dash_mesh := BoxMesh.new()
    dash_mesh.size = Vector3(0.055, 0.014, dash_length)

    var dash_spacing := dash_length + dash_gap
    var dash_count := int(ceil(trajectory_length / dash_spacing))

    for _i in range(dash_count):
        var dash := MeshInstance3D.new()
        dash.mesh = dash_mesh
        dash.material_override = _material
        add_child(dash)
        _dashes.append(dash)

    var arc_piece_length := maxf(
        arc_radius * (deg_to_rad(335.0) - deg_to_rad(205.0)) / float(arc_segments) * 1.2,
        0.04
    )
    var arc_mesh := BoxMesh.new()
    arc_mesh.size = Vector3(0.045, 0.014, arc_piece_length)

    for _i in range(arc_segments):
        var arc_piece := MeshInstance3D.new()
        arc_piece.mesh = arc_mesh
        arc_piece.material_override = _material
        add_child(arc_piece)
        _arc_pieces.append(arc_piece)

    var arrow_mesh := BoxMesh.new()
    arrow_mesh.size = Vector3(0.05, 0.014, 0.36)

    for _i in range(2):
        var arrow_wing := MeshInstance3D.new()
        arrow_wing.mesh = arrow_mesh
        arrow_wing.material_override = _material
        add_child(arrow_wing)
        _arrow_wings.append(arrow_wing)


func _update_visuals() -> void:
    var forward := Vector3(
        sin(_aim_angle),
        0.0,
        -cos(_aim_angle)
    ).normalized()

    var start := _ball.global_position + forward * 0.18
    start.y = indicator_height

    var side := Vector3(cos(_aim_angle), 0.0, sin(_aim_angle))

    # Dashed trajectory running from the ball towards the pin deck.
    var dash_spacing := dash_length + dash_gap

    for i in range(_dashes.size()):
        var dash := _dashes[i]
        var distance_along := float(i) * dash_spacing + dash_length * 0.5
        dash.visible = distance_along <= trajectory_length

        if not dash.visible:
            continue

        var dash_position := start + forward * distance_along
        dash_position.y = indicator_height
        dash.global_position = dash_position
        dash.global_rotation = Vector3(0.0, -_aim_angle, 0.0)

    # Two short segments form an arrow head at the far end of the trajectory.
    var tip := start + forward * trajectory_length
    tip.y = indicator_height
    var arrow_base := tip - forward * 0.34

    var left_base := arrow_base + side * 0.16
    var right_base := arrow_base - side * 0.16

    _align_arrow_wing(_arrow_wings[0], tip, left_base)
    _align_arrow_wing(_arrow_wings[1], tip, right_base)

    # Curved double-direction cue around the ball, like the Wii Sports aiming aid.
    var arc_start := deg_to_rad(205.0)
    var arc_end := deg_to_rad(335.0)

    for i in range(_arc_pieces.size()):
        var t := (float(i) + 0.5) / float(_arc_pieces.size())
        var angle := lerpf(arc_start, arc_end, t)

        var offset := Vector3(
            cos(angle) * arc_radius,
            0.0,
            sin(angle) * arc_radius
        )

        var arc_position := _ball.global_position + offset
        arc_position.y = indicator_height

        var tangent := Vector3(
            -sin(angle),
            0.0,
            cos(angle)
        )

        var arc_piece := _arc_pieces[i]
        arc_piece.global_position = arc_position
        arc_piece.look_at(arc_position + tangent, Vector3.UP)


func _align_arrow_wing(
    wing: MeshInstance3D,
    tip: Vector3,
    base: Vector3
) -> void:
    wing.global_position = (tip + base) * 0.5
    wing.look_at(tip, Vector3.UP)
    wing.scale = Vector3(1.0, 1.0, tip.distance_to(base) / 0.36)
