"""Generate five editable bowling ball variants and bake Godot-ready PBR exports.

Run from the repository root with Blender 5.3:
    blender --background --python blender/generate_bowling_ball.py

Outputs:
    assets/models/bowling_ball.blend          # editable master with all five balls
    assets/models/bowling_ball.glb            # Cobalt Pearl (existing default path)
    assets/models/bowling_ball_crimson.glb
    assets/models/bowling_ball_nebula.glb
    assets/models/bowling_ball_copper.glb
    assets/models/bowling_ball_emerald.glb

All variants share the same visual geometry and the existing Godot SphereShape3D
radius (0.108 m). Finger holes are visual only; do not alter the physics collider.
The editable .blend keeps procedural shaders. Each GLB receives baked Base Color,
Roughness and tangent-space Normal textures.
"""
from pathlib import Path
import math
import tempfile
import bpy
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[1]
OUTPUT_DIR = ROOT / "assets" / "models"
BLEND_PATH = OUTPUT_DIR / "bowling_ball.blend"

BALL_RADIUS = 0.108
BALL_DIAMETER = BALL_RADIUS * 2.0
SPHERE_SEGMENTS = 128
SPHERE_RINGS = 96

FINGER_HOLE_RADIUS = 0.0105
THUMB_HOLE_RADIUS = 0.0120
HOLE_DEPTH = 0.042
HOLE_POLAR_ANGLE = math.radians(27.0)
HOLE_AZIMUTHS = (0.0, 120.0, 240.0)
CUTTER_OVERLAP = 0.002
EDGE_BEVEL = 0.0012

# Colors are authored in linear RGB so the baked result exports consistently.
VARIANTS = [
    {
        "id": "cobalt",
        "name": "Cobalt Pearl",
        "object_name": "BowlingBall_CobaltPearl",
        "filename": "bowling_ball.glb",
        "pattern": "pearl",
        "scale": 5.0,
        "distortion": 1.2,
        "metallic": 0.08,
        "roughness": (0.125, 0.17),
        "coat": 0.42,
        "palette": [
            (0.002, 0.008, 0.045),
            (0.006, 0.025, 0.15),
            (0.012, 0.055, 0.42),
            (0.025, 0.095, 0.62),
        ],
    },
    {
        "id": "crimson",
        "name": "Crimson Strike",
        "object_name": "BowlingBall_CrimsonStrike",
        "filename": "bowling_ball_crimson.glb",
        "pattern": "marble",
        "scale": 2.1,
        "distortion": 8.0,
        "metallic": 0.07,
        "roughness": (0.12, 0.175),
        "coat": 0.46,
        "palette": [
            (0.004, 0.005, 0.009),
            (0.035, 0.006, 0.012),
            (0.22, 0.008, 0.022),
            (0.62, 0.018, 0.032),
            (0.42, 0.46, 0.52),
        ],
    },
    {
        "id": "nebula",
        "name": "Nebula",
        "object_name": "BowlingBall_Nebula",
        "filename": "bowling_ball_nebula.glb",
        "pattern": "marble",
        "scale": 1.9,
        "distortion": 9.5,
        "metallic": 0.06,
        "roughness": (0.12, 0.18),
        "coat": 0.48,
        "palette": [
            (0.004, 0.008, 0.065),
            (0.008, 0.055, 0.32),
            (0.005, 0.42, 0.72),
            (0.12, 0.12, 0.58),
            (0.36, 0.10, 0.54),
        ],
    },
    {
        "id": "copper",
        "name": "Copper Strike",
        "object_name": "BowlingBall_CopperStrike",
        "filename": "bowling_ball_copper.glb",
        "pattern": "marble",
        "scale": 1.8,
        "distortion": 8.5,
        "metallic": 0.08,
        "roughness": (0.12, 0.18),
        "coat": 0.48,
        "palette": [
            (0.005, 0.006, 0.009),
            (0.035, 0.032, 0.035),
            (0.22, 0.065, 0.025),
            (0.62, 0.24, 0.055),
            (0.86, 0.56, 0.20),
        ],
    },
    {
        "id": "emerald",
        "name": "Emerald Wave",
        "object_name": "BowlingBall_EmeraldWave",
        "filename": "bowling_ball_emerald.glb",
        "pattern": "marble",
        "scale": 2.0,
        "distortion": 8.0,
        "metallic": 0.05,
        "roughness": (0.12, 0.18),
        "coat": 0.46,
        "palette": [
            (0.002, 0.018, 0.010),
            (0.004, 0.12, 0.045),
            (0.008, 0.34, 0.13),
            (0.08, 0.52, 0.26),
            (0.78, 0.82, 0.66),
        ],
    },
]


def set_socket(shader, names, value):
    for name in names:
        socket = shader.inputs.get(name)
        if socket is not None:
            socket.default_value = value
            return
    raise RuntimeError("Missing Principled BSDF socket: " + ", ".join(names))


def make_ball_material(config):
    material = bpy.data.materials.new("Ball | " + config["name"])
    material.use_nodes = True
    nodes = material.node_tree.nodes
    links = material.node_tree.links
    nodes.clear()

    output = nodes.new("ShaderNodeOutputMaterial")
    output.location = (520, 80)
    shader = nodes.new("ShaderNodeBsdfPrincipled")
    shader.location = (250, 80)
    shader.inputs["Metallic"].default_value = config["metallic"]
    shader.inputs["Roughness"].default_value = sum(config["roughness"]) * 0.5
    set_socket(shader, ("Coat Weight", "Clearcoat"), config["coat"])
    set_socket(shader, ("Coat Roughness", "Clearcoat Roughness"), 0.085)
    links.new(shader.outputs["BSDF"], output.inputs["Surface"])

    texcoord = nodes.new("ShaderNodeTexCoord")
    texcoord.location = (-1000, 180)

    primary_noise = nodes.new("ShaderNodeTexNoise")
    primary_noise.location = (-780, 220)
    primary_noise.inputs["Scale"].default_value = config["scale"]
    primary_noise.inputs["Detail"].default_value = 4.0
    primary_noise.inputs["Roughness"].default_value = 0.68
    primary_noise.inputs["Distortion"].default_value = config["distortion"] * 0.38
    links.new(texcoord.outputs["Generated"], primary_noise.inputs["Vector"])

    color_ramp = nodes.new("ShaderNodeValToRGB")
    color_ramp.location = (-300, 240)
    color_ramp.color_ramp.interpolation = "EASE"
    elements = color_ramp.color_ramp.elements
    elements.remove(elements[1])
    palette = config["palette"]
    if config["pattern"] == "pearl":
        positions = [0.08, 0.34, 0.66, 0.92]
    else:
        positions = [0.10, 0.29, 0.47, 0.65, 0.86]
    for index, (position, color) in enumerate(zip(positions, palette)):
        element = elements[0] if index == 0 else elements.new(position)
        element.position = position
        element.color = (*color, 1.0)

    if config["pattern"] == "pearl":
        links.new(primary_noise.outputs["Fac"], color_ramp.inputs["Fac"])
    else:
        wave = nodes.new("ShaderNodeTexWave")
        wave.location = (-540, 250)
        wave.wave_type = "BANDS"
        wave.bands_direction = "DIAGONAL"
        wave.wave_profile = "SIN"
        wave.inputs["Scale"].default_value = 1.45
        wave.inputs["Distortion"].default_value = config["distortion"]
        wave.inputs["Detail"].default_value = 3.0
        wave.inputs["Detail Scale"].default_value = 1.35
        wave.inputs["Detail Roughness"].default_value = 0.72
        links.new(texcoord.outputs["Generated"], wave.inputs["Vector"])
        links.new(primary_noise.outputs["Fac"], wave.inputs["Distortion"])
        links.new(wave.outputs["Color"], color_ramp.inputs["Fac"])

    links.new(color_ramp.outputs["Color"], shader.inputs["Base Color"])

    # Fine, nearly invisible resin texture breaks up perfect CG reflections.
    fine_noise = nodes.new("ShaderNodeTexNoise")
    fine_noise.location = (-540, -180)
    fine_noise.inputs["Scale"].default_value = 190.0
    fine_noise.inputs["Detail"].default_value = 2.0
    fine_noise.inputs["Roughness"].default_value = 0.58
    links.new(texcoord.outputs["Generated"], fine_noise.inputs["Vector"])

    roughness_map = nodes.new("ShaderNodeMapRange")
    roughness_map.location = (-250, -90)
    roughness_map.inputs["From Min"].default_value = 0.0
    roughness_map.inputs["From Max"].default_value = 1.0
    roughness_map.inputs["To Min"].default_value = config["roughness"][0]
    roughness_map.inputs["To Max"].default_value = config["roughness"][1]
    links.new(fine_noise.outputs["Fac"], roughness_map.inputs["Value"])
    links.new(roughness_map.outputs["Result"], shader.inputs["Roughness"])

    bump = nodes.new("ShaderNodeBump")
    bump.location = (-10, -180)
    bump.inputs["Strength"].default_value = 0.012
    bump.inputs["Distance"].default_value = 0.00014
    links.new(fine_noise.outputs["Fac"], bump.inputs["Height"])
    links.new(bump.outputs["Normal"], shader.inputs["Normal"])

    material.diffuse_color = (*palette[len(palette) // 2], 1.0)
    material["variant_id"] = config["id"]
    material["design_name"] = config["name"]
    return material


def make_hole_direction(polar_angle, azimuth_degrees):
    azimuth = math.radians(azimuth_degrees)
    return Vector((
        math.sin(polar_angle) * math.cos(azimuth),
        math.sin(polar_angle) * math.sin(azimuth),
        math.cos(polar_angle),
    )).normalized()


def create_hole_cutter(name, direction, radius):
    length = HOLE_DEPTH + CUTTER_OVERLAP
    center_distance = BALL_RADIUS - HOLE_DEPTH * 0.5 + CUTTER_OVERLAP * 0.5
    bpy.ops.mesh.primitive_cylinder_add(
        vertices=64,
        radius=radius,
        depth=length,
        end_fill_type="NGON",
        location=direction * center_distance,
    )
    cutter = bpy.context.object
    cutter.name = name
    cutter.rotation_mode = "QUATERNION"
    cutter.rotation_quaternion = Vector((0.0, 0.0, 1.0)).rotation_difference(direction)
    return cutter


def apply_boolean(ball, cutter):
    bpy.context.view_layer.objects.active = ball
    modifier = ball.modifiers.new(name="Finger hole cut", type="BOOLEAN")
    modifier.operation = "DIFFERENCE"
    modifier.solver = "EXACT"
    modifier.object = cutter
    bpy.ops.object.modifier_apply(modifier=modifier.name)
    bpy.data.objects.remove(cutter, do_unlink=True)


def create_base_mesh():
    bpy.ops.mesh.primitive_uv_sphere_add(
        segments=SPHERE_SEGMENTS,
        ring_count=SPHERE_RINGS,
        radius=BALL_RADIUS,
        location=(0.0, 0.0, 0.0),
    )
    ball = bpy.context.object
    ball.name = "BowlingBall_GeometrySource"
    ball.data.name = "BowlingBall_Mesh_Source"

    for polygon in ball.data.polygons:
        polygon.use_smooth = True

    for index, azimuth in enumerate(HOLE_AZIMUTHS):
        direction = make_hole_direction(HOLE_POLAR_ANGLE, azimuth)
        radius = THUMB_HOLE_RADIUS if index == 0 else FINGER_HOLE_RADIUS
        cutter = create_hole_cutter(
            "Temporary_Hole_Cutter_%d" % (index + 1),
            direction,
            radius,
        )
        apply_boolean(ball, cutter)

    bevel = ball.modifiers.new(name="Soft hole rims", type="BEVEL")
    bevel.width = EDGE_BEVEL
    bevel.segments = 3
    bevel.limit_method = "ANGLE"
    bevel.angle_limit = math.radians(35.0)
    bpy.context.view_layer.objects.active = ball
    bpy.ops.object.modifier_apply(modifier=bevel.name)

    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode="OBJECT")

    ball.location = (0.0, 0.0, 0.0)
    ball["design_diameter_m"] = BALL_DIAMETER
    ball["design_radius_m"] = BALL_RADIUS
    ball["finger_hole_depth_m"] = HOLE_DEPTH
    ball["source"] = "scenes/bowling/bowling_ball.tscn SphereShape3D radius"
    ball["physics_note"] = "Visual finger holes only; retain the Godot sphere collider."
    return ball


def create_variants(base_ball):
    variants = []
    for index, config in enumerate(VARIANTS):
        mesh = base_ball.data.copy()
        mesh.name = "Mesh | " + config["name"]
        obj = bpy.data.objects.new(config["object_name"], mesh)
        bpy.context.collection.objects.link(obj)
        obj.location = ((index - 2) * 0.255, 0.0, 0.0)
        obj.data.materials.clear()
        obj.data.materials.append(make_ball_material(config))
        obj["variant_id"] = config["id"]
        obj["design_name"] = config["name"]
        obj["design_diameter_m"] = BALL_DIAMETER
        obj["design_radius_m"] = BALL_RADIUS
        obj["finger_hole_depth_m"] = HOLE_DEPTH
        obj["physics_note"] = "Visual-only asset. All variants use the same Godot collider."
        variants.append((obj, config))
    bpy.data.objects.remove(base_ball, do_unlink=True)
    return variants


def select_only(obj):
    if bpy.context.object and bpy.context.object.mode != "OBJECT":
        bpy.ops.object.mode_set(mode="OBJECT")
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj


def prepare_uv_atlas(obj):
    if obj.data.users > 1:
        obj.data = obj.data.copy()
    for layer in list(obj.data.uv_layers):
        obj.data.uv_layers.remove(layer)
    obj.data.uv_layers.new(name="UVMap")

    select_only(obj)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(island_margin=0.002)
    bpy.ops.uv.pack_islands(rotate=True, margin=0.006)
    bpy.ops.object.mode_set(mode="OBJECT")
    select_only(obj)


def new_bake_image(name, size, colorspace):
    image = bpy.data.images.new(
        name=name,
        width=size,
        height=size,
        alpha=True,
        float_buffer=False,
    )
    image.colorspace_settings.name = colorspace
    image.alpha_mode = "STRAIGHT"
    return image


def set_image_target(material, image, label):
    nodes = material.node_tree.nodes
    for node in nodes:
        node.select = False
    target = nodes.new("ShaderNodeTexImage")
    target.name = "Bake Target | " + label
    target.label = "BAKE TARGET | " + label
    target.image = image
    target.select = True
    nodes.active = target
    return target


def save_and_pack_image(image, path):
    image.filepath_raw = str(path)
    image.file_format = "PNG"
    image.save()
    image.pack()


def bake_roughness(material, target):
    tree = material.node_tree
    shader = next(
        (node for node in tree.nodes if node.bl_idname == "ShaderNodeBsdfPrincipled"),
        None,
    )
    output = next(
        (node for node in tree.nodes
         if node.bl_idname == "ShaderNodeOutputMaterial" and node.is_active_output),
        None,
    )
    if shader is None or output is None:
        raise RuntimeError("Missing Principled or Material Output node for roughness bake.")

    surface = output.inputs["Surface"]
    restored_surface_links = []
    for link in list(surface.links):
        restored_surface_links.append((link.from_socket, surface))
        tree.links.remove(link)

    emission = tree.nodes.new("ShaderNodeEmission")
    emission.name = "Temporary Roughness Bake Output"
    emission.inputs["Strength"].default_value = 1.0
    roughness = shader.inputs["Roughness"]
    if roughness.is_linked:
        tree.links.new(roughness.links[0].from_socket, emission.inputs["Color"])
    else:
        value = roughness.default_value
        emission.inputs["Color"].default_value = (value, value, value, 1.0)
    tree.links.new(emission.outputs["Emission"], surface)

    try:
        bpy.context.scene.render.bake.use_pass_color = True
        bpy.context.scene.render.bake.use_pass_direct = False
        bpy.context.scene.render.bake.use_pass_indirect = False
        bpy.ops.object.bake(
            type="EMIT",
            margin=16,
            margin_type="EXTEND",
            use_clear=True,
            target="IMAGE_TEXTURES",
        )
    finally:
        for link in list(emission.outputs["Emission"].links):
            tree.links.remove(link)
        tree.nodes.remove(emission)
        for source_socket, target_socket in restored_surface_links:
            tree.links.new(source_socket, target_socket)


def bake_pbr_textures(obj, source_material, temp_dir, variant_id):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 16
    scene.render.bake.margin = 16
    scene.render.bake.margin_type = "EXTEND"

    prepare_uv_atlas(obj)

    base_color = new_bake_image("Ball_%s_BaseColor" % variant_id, 2048, "sRGB")
    roughness = new_bake_image("Ball_%s_Roughness" % variant_id, 1024, "Non-Color")
    normal = new_bake_image("Ball_%s_Normal" % variant_id, 1024, "Non-Color")

    color_target = set_image_target(source_material, base_color, "Base Color")
    select_only(obj)
    scene.render.bake.use_pass_color = True
    scene.render.bake.use_pass_direct = False
    scene.render.bake.use_pass_indirect = False
    bpy.ops.object.bake(
        type="DIFFUSE",
        pass_filter={"COLOR"},
        margin=16,
        margin_type="EXTEND",
        use_clear=True,
        target="IMAGE_TEXTURES",
    )
    save_and_pack_image(base_color, Path(temp_dir) / (variant_id + "_BaseColor.png"))

    rough_target = set_image_target(source_material, roughness, "Roughness")
    bake_roughness(source_material, rough_target)
    save_and_pack_image(roughness, Path(temp_dir) / (variant_id + "_Roughness.png"))

    normal_target = set_image_target(source_material, normal, "Normal")
    bpy.context.scene.render.bake.use_pass_color = True
    select_only(obj)
    bpy.ops.object.bake(
        type="NORMAL",
        normal_space="TANGENT",
        margin=16,
        margin_type="EXTEND",
        use_clear=True,
        target="IMAGE_TEXTURES",
    )
    save_and_pack_image(normal, Path(temp_dir) / (variant_id + "_Normal.png"))

    print("Baked PBR maps for %s: 2048px color, 1024px roughness, 1024px tangent normal"
          % variant_id)
    return {"base_color": base_color, "roughness": roughness, "normal": normal}


def make_gltf_material(source_material, atlases):
    material = source_material.copy()
    material.name = source_material.name + " | Godot Baked"
    tree = material.node_tree
    nodes = tree.nodes
    shader = next(
        (node for node in nodes if node.bl_idname == "ShaderNodeBsdfPrincipled"),
        None,
    )
    output = next(
        (node for node in nodes
         if node.bl_idname == "ShaderNodeOutputMaterial" and node.is_active_output),
        None,
    )
    if shader is None or output is None:
        raise RuntimeError("Cannot create glTF material from " + source_material.name)

    for node in list(nodes):
        if node not in (shader, output):
            nodes.remove(node)
    for socket_name in ("Base Color", "Roughness", "Normal"):
        socket = shader.inputs.get(socket_name)
        if socket is not None:
            for link in list(socket.links):
                tree.links.remove(link)
    for link in list(output.inputs["Surface"].links):
        tree.links.remove(link)
    tree.links.new(shader.outputs["BSDF"], output.inputs["Surface"])

    uv = nodes.new("ShaderNodeUVMap")
    uv.uv_map = "UVMap"
    uv.label = "Baked UV Atlas"

    def add_texture(name, image):
        texture = nodes.new("ShaderNodeTexImage")
        texture.name = name
        texture.label = name
        texture.image = image
        texture.interpolation = "Linear"
        texture.extension = "EXTEND"
        tree.links.new(uv.outputs["UV"], texture.inputs["Vector"])
        return texture

    color_texture = add_texture("Baked Base Color", atlases["base_color"])
    roughness_texture = add_texture("Baked Roughness", atlases["roughness"])
    normal_texture = add_texture("Baked Tangent Normal", atlases["normal"])
    normal_map = nodes.new("ShaderNodeNormalMap")
    normal_map.space = "TANGENT"
    normal_map.inputs["Strength"].default_value = 1.0

    tree.links.new(color_texture.outputs["Color"], shader.inputs["Base Color"])
    tree.links.new(roughness_texture.outputs["Color"], shader.inputs["Roughness"])
    tree.links.new(normal_texture.outputs["Color"], normal_map.inputs["Color"])
    tree.links.new(normal_map.outputs["Normal"], shader.inputs["Normal"])
    return material


def export_variant(obj, config, atlases, source_material):
    export_material = make_gltf_material(source_material, atlases)
    original_location = obj.location.copy()
    obj.data.materials[0] = export_material
    obj.location = (0.0, 0.0, 0.0)

    select_only(obj)
    glb_path = OUTPUT_DIR / config["filename"]
    bpy.ops.export_scene.gltf(
        filepath=str(glb_path),
        export_format="GLB",
        use_selection=True,
        export_apply=True,
        export_yup=True,
        export_materials="EXPORT",
        export_image_format="AUTO",
    )

    obj.location = original_location
    obj.data.materials[0] = source_material
    bpy.data.materials.remove(export_material)
    print("Exported %s: %s" % (config["name"], glb_path))


def main():
    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)

    base = create_base_mesh()
    variants = create_variants(base)

    # Arrange a useful five-ball overview when the master .blend is opened.
    for area in bpy.context.screen.areas:
        if area.type == "VIEW_3D":
            area.spaces.active.region_3d.view_distance = 1.45
            area.spaces.active.region_3d.view_location = (0.0, 0.0, 0.0)

    bpy.ops.object.select_all(action="DESELECT")
    for obj, _config in variants:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = variants[0][0]
    bpy.ops.wm.save_as_mainfile(filepath=str(BLEND_PATH))
    print("Saved editable five-variant Blender master:", BLEND_PATH)

    # Bake each object independently. Procedural source materials remain intact
    # in the saved .blend; temporary baked copies are used only for each GLB.
    for obj, config in variants:
        source_material = obj.data.materials[0]
        with tempfile.TemporaryDirectory(prefix="bowling_ball_pbr_") as temp_dir:
            atlases = bake_pbr_textures(obj, source_material, temp_dir, config["id"])
            export_variant(obj, config, atlases, source_material)

        for image in atlases.values():
            bpy.data.images.remove(image)

    print("Created five bowling ball variants.")
    print("Shared visual diameter: %.3f m" % BALL_DIAMETER)
    print("Existing Godot path remains Cobalt Pearl: assets/models/bowling_ball.glb")


if __name__ == "__main__":
    main()
