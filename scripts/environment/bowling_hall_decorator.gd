extends Node3D
## Visual-only upgrades for the imported bowling hall.
## This node deliberately does not touch lane dimensions, physics, pin positions,
## or gameplay objects. It replaces only decorative rack and pinsetter meshes.

const LANE_COUNT := 7
const LANE_PITCH := 1.52
const CENTER_LANE := 3
const PINSETTER_FRONT_Z := -10.50
const RACK_Z := 12.35

var _mat_dark: StandardMaterial3D
var _mat_black: StandardMaterial3D
var _mat_steel: StandardMaterial3D
var _mat_steel_light: StandardMaterial3D
var _mat_cyan: StandardMaterial3D
var _mat_violet: StandardMaterial3D
var _mat_magenta: StandardMaterial3D
var _mat_warm: StandardMaterial3D
var _mat_ball_blue: StandardMaterial3D
var _mat_ball_red: StandardMaterial3D
var _mat_ball_gold: StandardMaterial3D
var _mat_ball_green: StandardMaterial3D


func _ready() -> void:
    call_deferred("_build_visual_upgrade")


func _build_visual_upgrade() -> void:
    var hall := get_parent().get_node_or_null("BowlingHall")
    if hall == null:
        push_warning("BowlingHallDecorator: BowlingHall node was not found.")
        return

    _create_materials()
    _hide_replaced_imported_meshes(hall)

    for lane_index in range(LANE_COUNT):
        _build_pinsetter_recess(lane_index)
        _build_ball_rack(lane_index)

    _build_room_accents()
    print("Bowling hall visual upgrade created. Gameplay geometry was left unchanged.")


func _create_materials() -> void:
    _mat_dark = _make_material(Color(0.018, 0.025, 0.043), 0.38, 0.62)
    _mat_black = _make_material(Color(0.004, 0.007, 0.014), 0.56, 0.24)
    _mat_steel = _make_material(Color(0.16, 0.19, 0.23), 0.29, 0.82)
    _mat_steel_light = _make_material(Color(0.40, 0.46, 0.53), 0.24, 0.78)
    _mat_cyan = _make_material(Color(0.015, 0.44, 0.72), 0.25, 0.12, Color(0.01, 0.48, 1.0), 2.4)
    _mat_violet = _make_material(Color(0.30, 0.055, 0.72), 0.25, 0.08, Color(0.38, 0.045, 1.0), 2.1)
    _mat_magenta = _make_material(Color(0.68, 0.025, 0.25), 0.28, 0.06, Color(1.0, 0.015, 0.22), 1.7)
    _mat_warm = _make_material(Color(0.72, 0.39, 0.12), 0.3, 0.16, Color(1.0, 0.30, 0.06), 0.65)
    _mat_ball_blue = _make_material(Color(0.015, 0.075, 0.72), 0.17, 0.14)
    _mat_ball_red = _make_material(Color(0.68, 0.025, 0.045), 0.19, 0.1)
    _mat_ball_gold = _make_material(Color(0.95, 0.38, 0.025), 0.2, 0.08)
    _mat_ball_green = _make_material(Color(0.025, 0.46, 0.15), 0.2, 0.08)


func _make_material(
    color: Color,
    roughness: float,
    metallic: float,
    emission_color: Color = Color.BLACK,
    emission_strength: float = 0.0
) -> StandardMaterial3D:
    var material := StandardMaterial3D.new()
    material.albedo_color = color
    material.roughness = roughness
    material.metallic = metallic
    if emission_strength > 0.0:
        material.emission_enabled = true
        material.emission = emission_color
        material.emission_energy_multiplier = emission_strength
    return material


func _hide_replaced_imported_meshes(root: Node) -> void:
    var replaced_names := [
        "Pinsetter_Masking",
        "Pinsetter_Light",
        "BallRack_Rail",
        "BallRack_Leg",
        "BallRack_Foot",
        "Decorative_BowlingBall_1",
        "Decorative_BowlingBall_2",
        "Decorative_BowlingBall_3",
        "Ball_FingerHole"
    ]

    for child in root.get_children():
        var child_name := str(child.name)
        var should_hide := false
        for base_name in replaced_names:
            if child_name == base_name or child_name.begins_with(base_name + "."):
                should_hide = true
                break

        if should_hide:
            var visual := child as VisualInstance3D
            if visual != null:
                visual.visible = false
        _hide_replaced_imported_meshes(child)


func _box(
    parent: Node3D,
    node_name: String,
    at: Vector3,
    dimensions: Vector3,
    material: Material
) -> MeshInstance3D:
    var instance := MeshInstance3D.new()
    instance.name = node_name
    var mesh := BoxMesh.new()
    mesh.size = dimensions
    instance.mesh = mesh
    instance.material_override = material
    instance.position = at
    parent.add_child(instance)
    return instance


func _sphere(
    parent: Node3D,
    node_name: String,
    at: Vector3,
    radius: float,
    material: Material
) -> MeshInstance3D:
    var instance := MeshInstance3D.new()
    instance.name = node_name
    var mesh := SphereMesh.new()
    mesh.radius = radius
    mesh.height = radius * 2.0
    mesh.radial_segments = 32
    mesh.rings = 20
    instance.mesh = mesh
    instance.material_override = material
    instance.position = at
    parent.add_child(instance)
    return instance


func _cylinder(
    parent: Node3D,
    node_name: String,
    at: Vector3,
    radius: float,
    length: float,
    material: Material,
    rotation: Vector3 = Vector3.ZERO
) -> MeshInstance3D:
    var instance := MeshInstance3D.new()
    instance.name = node_name
    var mesh := CylinderMesh.new()
    mesh.top_radius = radius
    mesh.bottom_radius = radius
    mesh.height = length
    mesh.radial_segments = 24
    instance.mesh = mesh
    instance.material_override = material
    instance.position = at
    instance.rotation = rotation
    parent.add_child(instance)
    return instance


func _label(
    parent: Node3D,
    text_value: String,
    at: Vector3,
    font_size: int,
    color: Color,
    pixel_size: float = 0.0035
) -> Label3D:
    var label := Label3D.new()
    label.text = text_value
    label.position = at
    label.font_size = font_size
    label.pixel_size = pixel_size
    label.modulate = color
    label.outline_size = 8
    label.outline_modulate = Color(0.004, 0.008, 0.018, 1.0)
    label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
    label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
    parent.add_child(label)
    return label


func _build_pinsetter_recess(lane_index: int) -> void:
    # Blender lane X is mirrored by the existing hall transform in main.tscn.
    var lane_x := float(CENTER_LANE - lane_index) * LANE_PITCH
    var z := PINSETTER_FRONT_Z
    var prefix := "PinsetterBay_%02d_" % (lane_index + 1)

    # Open portal frame. The old full-height masking block is hidden above.
    _box(self, prefix + "LeftJamb", Vector3(lane_x - 0.69, 1.18, z), Vector3(0.14, 2.34, 0.24), _mat_dark)
    _box(self, prefix + "RightJamb", Vector3(lane_x + 0.69, 1.18, z), Vector3(0.14, 2.34, 0.24), _mat_dark)
    _box(self, prefix + "Header", Vector3(lane_x, 2.37, z), Vector3(1.52, 0.24, 0.26), _mat_steel)
    _box(self, prefix + "HeaderFace", Vector3(lane_x, 2.38, z + 0.14), Vector3(1.26, 0.095, 0.025), _mat_black)

    # Recessed cavity and dark machine-room backing.
    _box(self, prefix + "RecessBack", Vector3(lane_x, 1.18, z - 1.38), Vector3(1.22, 2.15, 0.10), _mat_black)
    _box(self, prefix + "LeftInnerWall", Vector3(lane_x - 0.59, 1.15, z - 0.70), Vector3(0.08, 2.12, 1.30), _mat_dark)
    _box(self, prefix + "RightInnerWall", Vector3(lane_x + 0.59, 1.15, z - 0.70), Vector3(0.08, 2.12, 1.30), _mat_dark)
    _box(self, prefix + "CavityCeiling", Vector3(lane_x, 2.18, z - 0.70), Vector3(1.18, 0.10, 1.38), _mat_steel)

    # Visible pinsetter machinery inside the opening: casing, rollers and guides.
    _box(self, prefix + "MachineHousing", Vector3(lane_x, 1.88, z - 0.92), Vector3(0.94, 0.34, 0.76), _mat_steel)
    _box(self, prefix + "ConveyorBed", Vector3(lane_x, 0.27, z - 0.76), Vector3(0.88, 0.07, 1.30), _mat_steel_light)
    for roller_index in range(3):
        var roller_z := z - 0.42 - float(roller_index) * 0.39
        _cylinder(
            self,
            prefix + "ConveyorRoller_%d" % roller_index,
            Vector3(lane_x, 0.39, roller_z),
            0.055,
            0.91,
            _mat_steel,
            Vector3(0.0, 0.0, PI / 2.0)
        )
    for side in [-1.0, 1.0]:
        _box(
            self,
            prefix + "Guide_%s" % str(side),
            Vector3(lane_x + side * 0.46, 1.05, z - 0.80),
            Vector3(0.045, 1.30, 0.07),
            _mat_steel_light
        )

    # Cool vertical edge lighting gives each open bay a clean silhouette.
    _box(self, prefix + "LeftCyanTrim", Vector3(lane_x - 0.57, 1.20, z + 0.15), Vector3(0.025, 1.82, 0.035), _mat_cyan)
    _box(self, prefix + "RightVioletTrim", Vector3(lane_x + 0.57, 1.20, z + 0.15), Vector3(0.025, 1.82, 0.035), _mat_violet)
    _box(self, prefix + "HeaderGlow", Vector3(lane_x, 2.49, z + 0.14), Vector3(0.82, 0.022, 0.035), _mat_magenta)

    # Lane number plaque floats above the opening, not over the pin deck.
    _box(self, prefix + "NumberPlate", Vector3(lane_x, 2.68, z + 0.12), Vector3(0.70, 0.32, 0.075), _mat_dark)
    _label(
        self,
        "%02d" % (lane_index + 1),
        Vector3(lane_x, 2.68, z + 0.165),
        38,
        Color(0.62, 0.88, 1.0),
        0.0032
    )


func _build_ball_rack(lane_index: int) -> void:
    # Same footprint as the imported rack, but with a solid cradle beneath each ball.
    var lane_x := float(CENTER_LANE - lane_index) * LANE_PITCH
    var rack_x := lane_x - 0.78
    var rack_z := RACK_Z
    var prefix := "BallRackUpgrade_%02d_" % (lane_index + 1)

    _box(self, prefix + "Base", Vector3(rack_x, 0.26, rack_z), Vector3(0.66, 0.10, 1.52), _mat_dark)
    _box(self, prefix + "TopTray", Vector3(rack_x, 0.315, rack_z), Vector3(0.58, 0.025, 1.42), _mat_steel)
    for side in [-1.0, 1.0]:
        for end in [-1.0, 1.0]:
            _box(
                self,
                prefix + "Leg",
                Vector3(rack_x + side * 0.25, 0.12, rack_z + end * 0.64),
                Vector3(0.055, 0.22, 0.055),
                _mat_steel_light
            )
        _box(
            self,
            prefix + "SideGuard",
            Vector3(rack_x + side * 0.285, 0.405, rack_z),
            Vector3(0.04, 0.17, 1.38),
            _mat_steel
        )

    var ball_materials: Array[StandardMaterial3D] = [
        _mat_ball_blue,
        _mat_ball_red,
        _mat_ball_gold,
        _mat_ball_green
    ]
    for ball_index in range(3):
        var ball_z := rack_z + (float(ball_index) - 1.0) * 0.44
        var ball_center := Vector3(rack_x, 0.422, ball_z)
        var ball_material: StandardMaterial3D = ball_materials[(lane_index + ball_index) % ball_materials.size()]
        _sphere(self, prefix + "Ball_%d" % ball_index, ball_center, 0.107, ball_material)

        # Small dark insets suggest finger holes on the player-facing side.
        var hole_material := _mat_black
        _sphere(self, prefix + "FingerHoleA_%d" % ball_index, ball_center + Vector3(-0.032, 0.060, 0.082), 0.012, hole_material)
        _sphere(self, prefix + "FingerHoleB_%d" % ball_index, ball_center + Vector3(0.032, 0.060, 0.082), 0.012, hole_material)
        _sphere(self, prefix + "ThumbHole_%d" % ball_index, ball_center + Vector3(0.0, 0.015, 0.101), 0.013, hole_material)


func _add_wall_light(side: float, z_position: float, index: int) -> void:
    var x := side * 6.08
    var prefix := "WallSconce_%s_%d_" % ["L" if side < 0.0 else "R", index]

    _box(self, prefix + "Housing", Vector3(x, 3.25, z_position), Vector3(0.10, 0.92, 0.66), _mat_dark)
    _box(self, prefix + "TopAccent", Vector3(x - side * 0.055, 3.58, z_position), Vector3(0.025, 0.035, 0.48), _mat_violet)
    _box(self, prefix + "MainDiffuser", Vector3(x - side * 0.058, 3.25, z_position), Vector3(0.025, 0.58, 0.055), _mat_cyan)
    _box(self, prefix + "BottomAccent", Vector3(x - side * 0.055, 2.92, z_position), Vector3(0.025, 0.035, 0.48), _mat_magenta)

    var light := OmniLight3D.new()
    light.name = prefix + "Light"
    light.position = Vector3(side * 5.72, 3.25, z_position)
    light.light_color = Color(0.20, 0.46, 1.0)
    light.light_energy = 0.48
    light.omni_range = 4.5
    light.shadow_enabled = false
    add_child(light)


func _build_room_accents() -> void:
    # Long ceiling coves visually connect the lane bays and the wall artwork.
    for side in [-1.0, 1.0]:
        _box(
            self,
            "CeilingCove_%s" % str(side),
            Vector3(side * 5.72, 4.93, 0.0),
            Vector3(0.055, 0.045, 24.0),
            _mat_violet
        )
        _box(
            self,
            "WallBaseTrim_%s" % str(side),
            Vector3(side * 6.08, 0.08, 0.0),
            Vector3(0.08, 0.16, 27.5),
            _mat_steel
        )

        var sconce_positions := [-10.2, -4.7, 2.6, 8.9, 13.8]
        for sconce_index in range(sconce_positions.size()):
            _add_wall_light(side, sconce_positions[sconce_index], sconce_index)

    # A thin neon frame gives the existing STRIKE ZONE back-wall sign a focal point.
    var sign_z := -14.16
    _box(self, "BackSignFrameTop", Vector3(0.0, 4.43, sign_z), Vector3(5.85, 0.035, 0.035), _mat_violet)
    _box(self, "BackSignFrameBottom", Vector3(0.0, 2.73, sign_z), Vector3(5.85, 0.035, 0.035), _mat_cyan)
    _box(self, "BackSignFrameLeft", Vector3(-2.91, 3.58, sign_z), Vector3(0.035, 1.70, 0.035), _mat_violet)
    _box(self, "BackSignFrameRight", Vector3(2.91, 3.58, sign_z), Vector3(0.035, 1.70, 0.035), _mat_violet)

    # Small warm markers at the transition from approach to seating area.
    for side in [-1.0, 1.0]:
        for z_position in [9.0, 13.2]:
            _box(
                self,
                "ApproachMarker_%s_%s" % [str(side), str(z_position)],
                Vector3(side * 5.35, 0.015, z_position),
                Vector3(0.045, 0.035, 0.82),
                _mat_warm
            )
