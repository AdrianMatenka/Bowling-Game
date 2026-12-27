"""Generate a seven-lane bowling hall for the Bowling Game project.

Run from the repository root with Blender 5.3:
    blender --background --python blender/generate_bowling_hall.py

Outputs:
    assets/models/bowling_hall.blend
    assets/models/bowling_hall.glb

The hall is a VISUAL environment. Gameplay physics stays in Godot:
the existing center lane, ball, pins, and colliders are not replaced.
Blender Z is up and Blender Y is the lane direction; glTF export converts
this to Godot's Y-up / Z-forward convention.
"""
from pathlib import Path
import math
import random
import tempfile
import bpy
from mathutils import Matrix, Vector

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "assets" / "models"
BLEND_PATH = OUT / "bowling_hall.blend"
GLB_PATH = OUT / "bowling_hall.glb"

LANE_COUNT = 8
LANE_PITCH = 1.52
LANE_WIDTH = 1.05
GUTTER_WIDTH = 0.235
LANE_LENGTH = 18.0
APPROACH_LENGTH = 4.5
CENTER_LANE = 3

# Side walls meet the outer gutter lips directly, with zero horizontal clearance.
ROOM_CENTER_X = LANE_PITCH / 2
LANE_CENTER_MIN_X = -CENTER_LANE * LANE_PITCH
LANE_CENTER_MAX_X = (LANE_COUNT - 1 - CENTER_LANE) * LANE_PITCH
LANE_GUTTER_HALF_SPAN = (
    (LANE_CENTER_MAX_X - LANE_CENTER_MIN_X) * 0.5
    + LANE_WIDTH * 0.5
    + GUTTER_WIDTH
)
ROOM_SIDE_CLEARANCE = 0.0  # outer gutter lips touch the inner wall faces
ROOM_WALL_THICKNESS = 0.25
ROOM_WIDTH = 2 * (
    LANE_GUTTER_HALF_SPAN
    + ROOM_SIDE_CLEARANCE
    + ROOM_WALL_THICKNESS * 0.5
)
ROOM_LEFT_X = ROOM_CENTER_X - ROOM_WIDTH / 2
ROOM_RIGHT_X = ROOM_CENTER_X + ROOM_WIDTH / 2

# Keep the front lounge in place, but bring the rear shell up to the pinsetter bays.
ROOM_FRONT_EXTENSION = 4.5
ROOM_FRONT_Y = 14.5 + ROOM_FRONT_EXTENSION
ROOM_BACK_Y = -12.80
ROOM_LENGTH = ROOM_FRONT_Y - ROOM_BACK_Y
ROOM_CENTER_Y = (ROOM_FRONT_Y + ROOM_BACK_Y) * 0.5
ROOM_HEIGHT = 5.2

# The facade is behind the complete four-row pin formation, at the end of the lane.
# Openings are visibly taller than the pins, leaving 20 cm of clear space above them.
BACK_WALL_FACE_Y = -7.70
PIN_RUNOUT_END_Y = -10.20
PINSETTER_REAR_Y = -12.48
PIN_HEIGHT_M = 15.0 * 0.0254
LANE_DECK_BOTTOM_Z = 0.10
LANE_DECK_TOP_Z = 0.21
PINSETTER_OPENING_BOTTOM_Z = LANE_DECK_BOTTOM_Z
PINSETTER_OPENING_TOP_Z = LANE_DECK_TOP_Z + PIN_HEIGHT_M + 0.20
PINSETTER_HEADER_HEIGHT = 0.08
PINSETTER_BAY_TOP_Z = PINSETTER_OPENING_TOP_Z + PINSETTER_HEADER_HEIGHT

def material(name, color, roughness=0.5, metallic=0.0, emission=None, emission_strength=0.0):
    m = bpy.data.materials.new(name)
    m.diffuse_color = (*color, 1.0)
    m.use_nodes = True
    p = next((n for n in m.node_tree.nodes if n.bl_idname == "ShaderNodeBsdfPrincipled"), None)
    if p is None:
        p = m.node_tree.nodes.new("ShaderNodeBsdfPrincipled")
    p.inputs["Base Color"].default_value = (*color, 1.0)
    p.inputs["Roughness"].default_value = roughness
    p.inputs["Metallic"].default_value = metallic
    if emission is not None:
        socket = p.inputs.get("Emission Color") or p.inputs.get("Emission")
        if socket:
            socket.default_value = (*emission, 1.0)
        strength = p.inputs.get("Emission Strength")
        if strength:
            strength.default_value = emission_strength
    return m


def get_principled(mat):
    return next((node for node in mat.node_tree.nodes if node.bl_idname == "ShaderNodeBsdfPrincipled"), None)


def set_shader_value(shader, names, value):
    for name in names:
        socket = shader.inputs.get(name)
        if socket is not None:
            socket.default_value = value
            return


def add_noise_finish(mat, noise_scale=80.0, bump_strength=0.12, bump_distance=0.008,
                     roughness_range=None, color_range=None, detail=3.0):
    """Add subtle micro-surface detail while preserving the material's base color fallback."""
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    shader = get_principled(mat)
    if shader is None:
        return

    texcoord = nodes.new("ShaderNodeTexCoord")
    texcoord.location = (-760, 40)
    noise = nodes.new("ShaderNodeTexNoise")
    noise.location = (-540, 40)
    noise.inputs["Scale"].default_value = noise_scale
    noise.inputs["Detail"].default_value = detail
    noise.inputs["Roughness"].default_value = 0.68
    links.new(texcoord.outputs["Generated"], noise.inputs["Vector"])

    if color_range:
        ramp = nodes.new("ShaderNodeValToRGB")
        ramp.location = (-270, 180)
        ramp.color_ramp.elements[0].position = 0.18
        ramp.color_ramp.elements[0].color = (*color_range[0], 1.0)
        ramp.color_ramp.elements[1].position = 0.82
        ramp.color_ramp.elements[1].color = (*color_range[1], 1.0)
        links.new(noise.outputs["Fac"], ramp.inputs["Fac"])
        links.new(ramp.outputs["Color"], shader.inputs["Base Color"])

    if roughness_range:
        rough_map = nodes.new("ShaderNodeMapRange")
        rough_map.location = (-270, -40)
        rough_map.inputs["From Min"].default_value = 0.0
        rough_map.inputs["From Max"].default_value = 1.0
        rough_map.inputs["To Min"].default_value = roughness_range[0]
        rough_map.inputs["To Max"].default_value = roughness_range[1]
        links.new(noise.outputs["Fac"], rough_map.inputs["Value"])
        links.new(rough_map.outputs["Result"], shader.inputs["Roughness"])

    if bump_strength > 0.0 and bump_distance > 0.0:
        bump = nodes.new("ShaderNodeBump")
        bump.location = (-30, -220)
        bump.inputs["Strength"].default_value = bump_strength
        bump.inputs["Distance"].default_value = bump_distance
        links.new(noise.outputs["Fac"], bump.inputs["Height"])
        links.new(bump.outputs["Normal"], shader.inputs["Normal"])


def add_wood_grain(mat, tones, roughness_range=(0.28, 0.36)):
    """Create restrained, elongated maple grain without repetitive wave bands."""
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    shader = get_principled(mat)
    if shader is None:
        return

    texcoord = nodes.new("ShaderNodeTexCoord")
    texcoord.location = (-900, 100)
    mapping = nodes.new("ShaderNodeMapping")
    mapping.location = (-700, 100)
    # X spans the board width; Y follows its length. Low Y scale stretches
    # the noise into long, subtle fibers running down the lane.
    mapping.inputs["Scale"].default_value = (2.0, 0.12, 1.0)
    links.new(texcoord.outputs["Generated"], mapping.inputs["Vector"])

    grain = nodes.new("ShaderNodeTexNoise")
    grain.location = (-460, 160)
    grain.inputs["Scale"].default_value = 5.5
    grain.inputs["Detail"].default_value = 2.2
    grain.inputs["Roughness"].default_value = 0.52
    grain.inputs["Distortion"].default_value = 0.12
    links.new(mapping.outputs["Vector"], grain.inputs["Vector"])

    ramp = nodes.new("ShaderNodeValToRGB")
    ramp.location = (-220, 180)
    first_stop = ramp.color_ramp.elements[0]
    last_stop = ramp.color_ramp.elements[1]
    mid_stop = ramp.color_ramp.elements.new(0.50)
    first_stop.position = 0.20
    first_stop.color = (*tones[0], 1.0)
    mid_stop.position = 0.50
    mid_stop.color = (*tones[1], 1.0)
    last_stop.position = 0.80
    last_stop.color = (*tones[2], 1.0)
    ramp.color_ramp.interpolation = "EASE"
    links.new(grain.outputs["Fac"], ramp.inputs["Fac"])
    links.new(ramp.outputs["Color"], shader.inputs["Base Color"])

    # Fine surface variation is deliberately almost imperceptible.
    fine_noise = nodes.new("ShaderNodeTexNoise")
    fine_noise.location = (-460, -160)
    fine_noise.inputs["Scale"].default_value = 115.0
    fine_noise.inputs["Detail"].default_value = 1.5
    fine_noise.inputs["Roughness"].default_value = 0.55
    links.new(mapping.outputs["Vector"], fine_noise.inputs["Vector"])

    bump = nodes.new("ShaderNodeBump")
    bump.location = (-190, -170)
    bump.inputs["Strength"].default_value = 0.018
    bump.inputs["Distance"].default_value = 0.00045
    links.new(fine_noise.outputs["Fac"], bump.inputs["Height"])
    links.new(bump.outputs["Normal"], shader.inputs["Normal"])

    rough_map = nodes.new("ShaderNodeMapRange")
    rough_map.location = (-190, -370)
    rough_map.inputs["From Min"].default_value = 0.0
    rough_map.inputs["From Max"].default_value = 1.0
    rough_map.inputs["To Min"].default_value = roughness_range[0]
    rough_map.inputs["To Max"].default_value = roughness_range[1]
    links.new(fine_noise.outputs["Fac"], rough_map.inputs["Value"])
    links.new(rough_map.outputs["Result"], shader.inputs["Roughness"])


def add_coat(mat, weight=0.28, roughness=0.18):
    shader = get_principled(mat)
    if shader is None:
        return
    set_shader_value(shader, ("Coat Weight", "Clearcoat"), weight)
    set_shader_value(shader, ("Coat Roughness", "Clearcoat Roughness"), roughness)


def detach_procedural_links_for_gltf():
    """Temporarily expose Principled fallback values for glTF's limited material model."""
    detached = []
    for mat in bpy.data.materials:
        if not mat.use_nodes:
            continue
        shader = get_principled(mat)
        if shader is None:
            continue
        for input_name in ("Base Color", "Roughness", "Normal"):
            socket = shader.inputs.get(input_name)
            if socket is None:
                continue
            for link in list(socket.links):
                detached.append((mat.node_tree, link.from_socket, socket))
                mat.node_tree.links.remove(link)
    return detached


def restore_procedural_links(detached):
    for node_tree, source_socket, target_socket in detached:
        node_tree.links.new(source_socket, target_socket)



def ensure_mesh_material_assignments(mesh_objects):
    """Fill any unassigned mesh material slots before saving or baking the hall."""
    fallback_by_keyword = (
        (("lane", "approach", "runout", "ramp"), "Lane | premium honey maple"),
        (("gutter", "separator", "steel", "metal", "rack"), "Structure | brushed satin steel"),
        (("wall", "panel", "poster", "sign"), "Walls | warm fine plaster"),
    )
    fallback_default = "Structure | textured charcoal powder coat"
    repaired = []
    for obj in mesh_objects:
        if not obj.data.materials:
            material_name = fallback_default
            lower_name = obj.name.lower()
            for keywords, candidate in fallback_by_keyword:
                if any(keyword in lower_name for keyword in keywords):
                    material_name = candidate
                    break
            fallback = bpy.data.materials.get(material_name)
            if fallback is None:
                raise RuntimeError("Missing fallback material: " + material_name)
            obj.data.materials.append(fallback)
            repaired.append(obj.name)
        else:
            for index, slot_material in enumerate(obj.data.materials):
                if slot_material is None:
                    obj.data.materials[index] = bpy.data.materials.get(fallback_default)
                    repaired.append(obj.name)
        valid_slots = len(obj.data.materials)
        if valid_slots == 0:
            raise RuntimeError("Mesh has no material after repair: " + obj.name)
        for polygon in obj.data.polygons:
            if polygon.material_index >= valid_slots:
                polygon.material_index = 0
                repaired.append(obj.name)
    if repaired:
        print("Repaired missing mesh material assignments:", sorted(set(repaired)))
    else:
        print("Material audit passed: every hall mesh has valid material assignments.")
    return sorted(set(repaired))


def collect_mesh_materials(mesh_objects):
    """Return unique node materials used by bakeable mesh objects."""
    materials = {}
    for obj in mesh_objects:
        for mat in obj.data.materials:
            if mat is not None:
                mat.use_nodes = True
                materials[mat.name] = mat
    result = list(materials.values())
    if not result:
        raise RuntimeError("No mesh materials were found for the bowling hall bake.")
    for mat in result:
        if get_principled(mat) is None:
            raise RuntimeError("Material has no Principled BSDF: " + mat.name)
    return result


def prepare_bake_uv_atlas(mesh_objects):
    """Create one non-overlapping UV atlas across all mesh objects without joining them."""
    for obj in mesh_objects:
        if obj.data.users > 1:
            obj.data = obj.data.copy()
        for uv_layer in list(obj.data.uv_layers):
            obj.data.uv_layers.remove(uv_layer)
        obj.data.uv_layers.new(name="UVMap")

    bpy.ops.object.select_all(action="DESELECT")
    for obj in mesh_objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = mesh_objects[0]

    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(island_margin=0.001)
    # Pack in multi-object Edit Mode so islands from different objects never overlap.
    bpy.ops.uv.pack_islands(rotate=True, margin=0.004)
    bpy.ops.object.mode_set(mode="OBJECT")


def create_bake_image(name, size, colorspace):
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


def create_bake_target_nodes(materials, image, label):
    """Add an active Image Texture target to every material that participates in baking."""
    targets = {}
    for mat in materials:
        nodes = mat.node_tree.nodes
        for node in nodes:
            node.select = False
        target = nodes.new("ShaderNodeTexImage")
        target.name = "Bake Target | " + label
        target.label = "BAKE TARGET | " + label
        target.image = image
        target.select = True
        nodes.active = target
        targets[mat.name] = target
    return targets


def activate_bake_targets(materials, targets):
    for mat in materials:
        nodes = mat.node_tree.nodes
        for node in nodes:
            node.select = False
        target = targets[mat.name]
        target.select = True
        nodes.active = target


def save_bake_image(image, filepath):
    image.filepath_raw = str(filepath)
    image.file_format = "PNG"
    image.save()
    # Keep the baked pixels available to Blender while GLB export reads the PNG.
    image.pack()


def bake_roughness_atlas(mesh_objects, materials, targets, image):
    """Bake the procedural Principled roughness input as an emission grayscale pass."""
    activate_bake_targets(materials, targets)
    temporary_nodes = []
    restored_links = []

    try:
        for mat in materials:
            tree = mat.node_tree
            shader = get_principled(mat)
            output = next(
                (
                    node for node in tree.nodes
                    if node.bl_idname == "ShaderNodeOutputMaterial" and node.is_active_output
                ),
                None,
            )
            if output is None:
                output = next(
                    (node for node in tree.nodes if node.bl_idname == "ShaderNodeOutputMaterial"),
                    None,
                )
            if output is None:
                raise RuntimeError("Material has no Material Output node: " + mat.name)

            surface = output.inputs["Surface"]
            for link in list(surface.links):
                restored_links.append((tree, link.from_socket, surface))
                tree.links.remove(link)

            emission = tree.nodes.new("ShaderNodeEmission")
            emission.name = "Temporary Roughness Bake Output"
            emission.inputs["Strength"].default_value = 1.0

            roughness_input = shader.inputs["Roughness"]
            if roughness_input.is_linked:
                tree.links.new(roughness_input.links[0].from_socket, emission.inputs["Color"])
            else:
                emission.inputs["Color"].default_value = (roughness_input.default_value,) * 3 + (1.0,)

            tree.links.new(emission.outputs["Emission"], surface)
            temporary_nodes.append((tree, emission))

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
        for tree, emission in temporary_nodes:
            for link in list(emission.outputs["Emission"].links):
                tree.links.remove(link)
            tree.nodes.remove(emission)
        for tree, source_socket, target_socket in restored_links:
            tree.links.new(source_socket, target_socket)


def bake_pbr_atlases(mesh_objects, materials, temp_dir):
    """Bake base color, roughness and tangent-space normals into shared GLB atlases."""
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 16
    scene.render.bake.margin = 16
    scene.render.bake.margin_type = "EXTEND"

    # Preserve the original material nodes and each object's Generated coordinates.
    # Only UVs and temporary bake targets are added after the editable .blend is saved.
    prepare_bake_uv_atlas(mesh_objects)

    base_color = create_bake_image("BowlingHall_BaseColor", 2048, "sRGB")
    roughness = create_bake_image("BowlingHall_Roughness", 1024, "Non-Color")
    normal = create_bake_image("BowlingHall_Normal", 2048, "Non-Color")

    base_targets = create_bake_target_nodes(materials, base_color, "Base Color")
    activate_bake_targets(materials, base_targets)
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
    save_bake_image(base_color, Path(temp_dir) / "BowlingHall_BaseColor.png")

    rough_targets = create_bake_target_nodes(materials, roughness, "Roughness")
    bake_roughness_atlas(mesh_objects, materials, rough_targets, roughness)
    save_bake_image(roughness, Path(temp_dir) / "BowlingHall_Roughness.png")

    normal_targets = create_bake_target_nodes(materials, normal, "Normal")
    activate_bake_targets(materials, normal_targets)
    bpy.ops.object.bake(
        type="NORMAL",
        normal_space="TANGENT",
        margin=16,
        margin_type="EXTEND",
        use_clear=True,
        target="IMAGE_TEXTURES",
    )
    save_bake_image(normal, Path(temp_dir) / "BowlingHall_Normal.png")

    print("Baked PBR atlases: 2048px base color, 1024px roughness, 2048px tangent normals")
    return {
        "base_color": base_color,
        "roughness": roughness,
        "normal": normal,
    }


def make_gltf_baked_material(source_mat, atlases):
    """Create a glTF-safe material that uses baked PBR atlases and keeps scalar settings."""
    baked_mat = source_mat.copy()
    baked_mat.name = source_mat.name + " | Godot Baked"
    tree = baked_mat.node_tree
    nodes = tree.nodes
    shader = get_principled(baked_mat)
    output = next(
        (
            node for node in nodes
            if node.bl_idname == "ShaderNodeOutputMaterial" and node.is_active_output
        ),
        None,
    )
    if output is None:
        output = next((node for node in nodes if node.bl_idname == "ShaderNodeOutputMaterial"), None)
    if shader is None or output is None:
        raise RuntimeError("Cannot create glTF material from: " + source_mat.name)

    # Strip Blender-only procedural nodes from the export copy, not from the source .blend.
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

    uv_node = nodes.new("ShaderNodeUVMap")
    uv_node.uv_map = "UVMap"
    uv_node.label = "Baked UV Atlas"

    def add_atlas_texture(name, image):
        texture = nodes.new("ShaderNodeTexImage")
        texture.name = name
        texture.label = name
        texture.image = image
        texture.interpolation = "Linear"
        texture.extension = "EXTEND"
        tree.links.new(uv_node.outputs["UV"], texture.inputs["Vector"])
        return texture

    color_texture = add_atlas_texture("Baked Base Color", atlases["base_color"])
    rough_texture = add_atlas_texture("Baked Roughness", atlases["roughness"])
    normal_texture = add_atlas_texture("Baked Tangent Normal", atlases["normal"])
    normal_map = nodes.new("ShaderNodeNormalMap")
    normal_map.space = "TANGENT"
    normal_map.inputs["Strength"].default_value = 1.0

    tree.links.new(color_texture.outputs["Color"], shader.inputs["Base Color"])
    tree.links.new(rough_texture.outputs["Color"], shader.inputs["Roughness"])
    tree.links.new(normal_texture.outputs["Color"], normal_map.inputs["Color"])
    tree.links.new(normal_map.outputs["Normal"], shader.inputs["Normal"])
    return baked_mat


def apply_gltf_baked_materials(mesh_objects, materials, atlases):
    replacements = {
        mat.name: make_gltf_baked_material(mat, atlases)
        for mat in materials
    }
    for obj in mesh_objects:
        for slot_index, mat in enumerate(obj.data.materials):
            if mat is not None and mat.name in replacements:
                obj.data.materials[slot_index] = replacements[mat.name]


def cube(name, loc, scale, mat, bevel=0.0):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc)
    o = bpy.context.object
    o.name = name
    o.dimensions = scale
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if mat:
        o.data.materials.append(mat)
    if bevel:
        mod = o.modifiers.new("Soft manufactured edges", "BEVEL")
        mod.width = bevel
        mod.segments = 3
        mod.limit_method = "ANGLE"
        bpy.context.view_layer.objects.active = o
        bpy.ops.object.modifier_apply(modifier=mod.name)
        for poly in o.data.polygons:
            poly.use_smooth = True
    return o

def cylinder_between(name, a, b, radius, mat, vertices=24):
    direction = Vector(b) - Vector(a)
    mid = (Vector(a) + Vector(b)) * 0.5
    bpy.ops.mesh.primitive_cylinder_add(vertices=vertices, radius=radius, depth=direction.length, location=mid)
    o = bpy.context.object
    o.name = name
    o.rotation_mode = "QUATERNION"
    o.rotation_quaternion = Vector((0, 0, 1)).rotation_difference(direction.normalized())
    if mat:
        o.data.materials.append(mat)
    for p in o.data.polygons:
        p.use_smooth = True
    return o

def sphere(name, loc, radius, mat, segments=32, rings=20):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segments, ring_count=rings, radius=radius, location=loc)
    o = bpy.context.object
    o.name = name
    o.data.materials.append(mat)
    for p in o.data.polygons:
        p.use_smooth = True
    return o

def make_gutter(name, x_center, y_start, y_end, mat):
    # Open U-channel cross-section extruded along the lane direction.
    half = GUTTER_WIDTH * 0.5
    profile = [
        (-half, 0.205), (-half * 0.82, 0.145), (-half * 0.48, 0.105),
        (0.0, 0.090), (half * 0.48, 0.105), (half * 0.82, 0.145),
        (half, 0.205)
    ]
    verts = []
    for y in (y_start, y_end):
        verts.extend((x_center + x, y, z) for x, z in profile)
    n = len(profile)
    faces = []
    for i in range(n - 1):
        faces.append((i, i + 1, n + i + 1, n + i))
    mesh = bpy.data.meshes.new(name + "_Mesh")
    mesh.from_pydata(verts, [], faces)
    mesh.materials.append(mat)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    solid = obj.modifiers.new("Gutter sheet thickness", "SOLIDIFY")
    solid.thickness = 0.018
    bevel = obj.modifiers.new("Rounded gutter lips", "BEVEL")
    bevel.width = 0.012
    bevel.segments = 3
    return obj


# The six decorative lanes use the same USBC profile as the live Godot pin.
# They are shared instances and keep their own simple glTF materials rather than
# competing with the hall walls/floor for pixels in the hall-wide PBR atlas.
STATIC_PIN_MESH = None
STATIC_PIN_RADIAL_SEGMENTS = 64
STATIC_PIN_VERTICAL_STEP_M = 0.0025
STATIC_PIN_TOP_RADIUS_M = 0.0025
# Keep inactive-lane decorative pins aligned with the live USBC pin mesh.
STATIC_PIN_PROFILE_IN = (
    (0.0, 2.031),
    (0.75, 2.828),
    (2.25, 3.906),
    (3.375, 4.510),
    (4.5, 4.766),
    (5.875, 4.563),
    (7.25, 3.703),
    (8.625, 2.472),
    (9.375, 1.965),
    (10.0, 1.797),
    (10.875, 1.870),
    (11.75, 2.094),
    (12.625, 2.406),
    (13.5, 2.547),
)
STATIC_PIN_RED_BANDS_M = (
    (0.2925, 0.3045),
    (0.3145, 0.3250),
)


def pin_profile_slopes(profile):
    intervals = [profile[i + 1][0] - profile[i][0] for i in range(len(profile) - 1)]
    secants = [
        (profile[i + 1][1] - profile[i][1]) / intervals[i]
        for i in range(len(intervals))
    ]
    if len(profile) == 2:
        return [secants[0], secants[0]]

    slopes = [secants[0]] + [0.0] * (len(profile) - 2) + [secants[-1]]
    for index in range(1, len(profile) - 1):
        previous = secants[index - 1]
        following = secants[index]
        if previous == 0.0 or following == 0.0 or previous * following < 0.0:
            slopes[index] = 0.0
            continue
        h0 = intervals[index - 1]
        h1 = intervals[index]
        w0 = 2.0 * h1 + h0
        w1 = h1 + 2.0 * h0
        slopes[index] = (w0 + w1) / (w0 / previous + w1 / following)
    return slopes


def evaluate_pin_radius(profile, slopes, height):
    if height <= profile[0][0]:
        return profile[0][1]
    if height >= profile[-1][0]:
        return profile[-1][1]

    low = 0
    high = len(profile) - 1
    while high - low > 1:
        middle = (low + high) // 2
        if profile[middle][0] <= height:
            low = middle
        else:
            high = middle

    x0, y0 = profile[low]
    x1, y1 = profile[high]
    dx = x1 - x0
    t = (height - x0) / dx
    t2 = t * t
    t3 = t2 * t
    value = (
        (2.0 * t3 - 3.0 * t2 + 1.0) * y0
        + (t3 - 2.0 * t2 + t) * dx * slopes[low]
        + (-2.0 * t3 + 3.0 * t2) * y1
        + (t3 - t2) * dx * slopes[high]
    )
    return max(0.0, value)


def build_static_pin_mesh(white, red):
    """Build a smooth, high-resolution lathe mesh shared by all static pin instances."""
    profile = [
        (height_in * 0.0254, diameter_in * 0.5 * 0.0254)
        for height_in, diameter_in in STATIC_PIN_PROFILE_IN
    ]
    slopes = pin_profile_slopes(profile)
    # Give the crown a horizontal tangent where it joins the neck.
    slopes[-1] = 0.0

    pin_height = 15.0 * 0.0254
    cap_start = 13.5 * 0.0254
    cap_start_radius = profile[-1][1]
    cap_height = pin_height - cap_start

    def radius_at(height):
        if height <= cap_start:
            return evaluate_pin_radius(profile, slopes, height)
        t = min(max((height - cap_start) / cap_height, 0.0), 1.0)
        # Smooth elliptical crown with a tiny flat rounded top, not a sharp needle.
        return math.sqrt(
            cap_start_radius * cap_start_radius * (1.0 - t * t)
            + STATIC_PIN_TOP_RADIUS_M * STATIC_PIN_TOP_RADIUS_M * (t * t)
        )

    heights = [
        index * STATIC_PIN_VERTICAL_STEP_M
        for index in range(int(pin_height / STATIC_PIN_VERTICAL_STEP_M) + 1)
        if index * STATIC_PIN_VERTICAL_STEP_M < pin_height
    ]
    heights.extend((
        cap_start,
        pin_height,
        *(height for band in STATIC_PIN_RED_BANDS_M for height in band),
    ))
    heights = sorted(set(round(height, 7) for height in heights))

    segments = STATIC_PIN_RADIAL_SEGMENTS
    vertices = [(0.0, 0.0, 0.0)]
    faces = []
    face_materials = []
    face_smooth = []
    ring_starts = []

    for height in heights:
        radius = radius_at(height)
        ring_starts.append(len(vertices))
        for segment in range(segments):
            angle = 2.0 * math.pi * segment / segments
            vertices.append((
                radius * math.cos(angle),
                radius * math.sin(angle),
                height,
            ))

    # Flat base disk facing downwards.
    first_ring = ring_starts[0]
    for segment in range(segments):
        current = first_ring + segment
        following = first_ring + ((segment + 1) % segments)
        faces.append((0, following, current))
        face_materials.append(0)
        face_smooth.append(False)

    for ring_index in range(len(ring_starts) - 1):
        lower_start = ring_starts[ring_index]
        upper_start = ring_starts[ring_index + 1]
        lower_height = heights[ring_index]
        upper_height = heights[ring_index + 1]
        middle_height = (lower_height + upper_height) * 0.5
        material_index = int(any(
            start <= middle_height <= end
            for start, end in STATIC_PIN_RED_BANDS_M
        ))

        for segment in range(segments):
            current = lower_start + segment
            following = lower_start + ((segment + 1) % segments)
            next_following = upper_start + ((segment + 1) % segments)
            next_current = upper_start + segment
            faces.append((current, following, next_following, next_current))
            face_materials.append(material_index)
            face_smooth.append(True)

    # Tiny flat disk at the top keeps the crown rounded instead of pointed.
    top_center = len(vertices)
    vertices.append((0.0, 0.0, pin_height))
    top_ring = ring_starts[-1]
    for segment in range(segments):
        current = top_ring + segment
        following = top_ring + ((segment + 1) % segments)
        faces.append((current, following, top_center))
        face_materials.append(0)
        face_smooth.append(False)

    mesh = bpy.data.meshes.new("StaticBowlingPin_USBC_Mesh")
    mesh.from_pydata(vertices, [], faces)
    mesh.materials.append(white)
    mesh.materials.append(red)
    mesh.update(calc_edges=True)

    for polygon, material_index, use_smooth in zip(
        mesh.polygons, face_materials, face_smooth
    ):
        polygon.material_index = material_index
        polygon.use_smooth = use_smooth

    print(
        "Created shared static pin mesh: {:,} vertices, {:,} polygons, "
        "{:d} radial segments.".format(
            len(mesh.vertices), len(mesh.polygons), segments
        )
    )
    return mesh


def make_pin(name, loc, white, red):
    global STATIC_PIN_MESH
    if STATIC_PIN_MESH is None:
        STATIC_PIN_MESH = build_static_pin_mesh(white, red)

    obj = bpy.data.objects.new(name, STATIC_PIN_MESH)
    bpy.context.collection.objects.link(obj)
    obj.location = loc
    return obj


def make_ball_rack(x, y, metal, dark, ball_mats):
    """Build a modern minimalist bowling-ball return with a compact head and open feed track."""
    ball_radius = 0.112

    led = bpy.data.materials.get("Ball Return | restrained cyan status")
    if led is None:
        led = material(
            "Ball Return | restrained cyan status",
            (0.012, 0.25, 0.36),
            0.28,
            0.35,
            (0.015, 0.36, 0.55),
            0.9,
        )
    black_glass = bpy.data.materials.get("Ball Return | black glass")
    if black_glass is None:
        black_glass = material("Ball Return | black glass", (0.004, 0.007, 0.011), 0.16, 0.28)
        add_coat(black_glass, 0.55, 0.12)
    track_insert = bpy.data.materials.get("Ball Return | graphite track insert")
    if track_insert is None:
        track_insert = material("Ball Return | graphite track insert", (0.035, 0.043, 0.052), 0.34, 0.42)

    # Machine head: a compact, softly rounded charcoal housing at the lane end.
    # The approach surface is at Z=0.21 m, so the shell sits flush on the floor.
    body_y = y - 0.66
    cube("BallRack_Machine_Base", (x, body_y, 0.265), (0.98, 1.02, 0.11), dark, 0.055)
    cube("BallRack_Machine_Base_Trim", (x, body_y, 0.326), (0.91, 0.95, 0.025), metal, 0.018)
    cube("BallRack_Machine_Housing", (x, body_y, 0.735), (0.86, 0.91, 0.80), dark, 0.115)

    # Smooth silver side cheeks and a narrow casing seam give the shell a manufactured look.
    for side in (-1, 1):
        cube(
            "BallRack_Machine_Side_Cheek",
            (x + side * 0.438, body_y - 0.015, 0.735),
            (0.035, 0.72, 0.66),
            metal,
            0.018,
        )
        cube(
            "BallRack_Machine_Side_Seam",
            (x + side * 0.459, body_y - 0.015, 0.49),
            (0.012, 0.72, 0.018),
            dark,
            0.005,
        )

    # Low-profile top panel: no bulky controls, just a subtle service lid and status light.
    cube("BallRack_Machine_Top_Inset", (x, body_y - 0.015, 1.142), (0.54, 0.57, 0.018), metal, 0.025)
    cube("BallRack_Machine_Top_Glass", (x, body_y - 0.015, 1.154), (0.42, 0.44, 0.012), black_glass, 0.018)
    cube("BallRack_Machine_Top_Status", (x, body_y + 0.29, 1.165), (0.18, 0.018, 0.009), led, 0.004)

    # Front fascia faces the returning balls. A dark circular inlet is surrounded by
    # a machined metal lip and a second inset ring to create visible depth.
    face_y = body_y + 0.466
    cube("BallRack_Machine_Front_Fascia", (x, face_y, 0.75), (0.70, 0.035, 0.69), black_glass, 0.075)

    bpy.ops.mesh.primitive_cylinder_add(
        vertices=64,
        radius=0.205,
        depth=0.018,
        location=(x, face_y + 0.024, 0.785),
        rotation=(math.radians(90), 0.0, 0.0),
    )
    inlet = bpy.context.object
    inlet.name = "BallRack_Return_Inlet_Shadow"
    inlet.data.materials.append(track_insert)

    bpy.ops.mesh.primitive_torus_add(
        major_segments=64,
        minor_segments=16,
        location=(x, face_y + 0.046, 0.785),
        rotation=(math.radians(90), 0.0, 0.0),
        major_radius=0.205,
        minor_radius=0.027,
    )
    inlet_lip = bpy.context.object
    inlet_lip.name = "BallRack_Return_Inlet_Metal_Lip"
    inlet_lip.data.materials.append(metal)
    for polygon in inlet_lip.data.polygons:
        polygon.use_smooth = True

    bpy.ops.mesh.primitive_torus_add(
        major_segments=64,
        minor_segments=12,
        location=(x, face_y + 0.050, 0.785),
        rotation=(math.radians(90), 0.0, 0.0),
        major_radius=0.166,
        minor_radius=0.009,
    )
    inner_lip = bpy.context.object
    inner_lip.name = "BallRack_Return_Inlet_Inner_Rim"
    inner_lip.data.materials.append(dark)
    for polygon in inner_lip.data.polygons:
        polygon.use_smooth = True

    # A thin cyan line below the inlet is the only illuminated element on the face.
    cube("BallRack_Machine_Front_Status", (x, face_y + 0.028, 0.365), (0.30, 0.012, 0.014), led, 0.005)

    # Subtle side ventilation slots and a lower protective trim.
    for side in (-1, 1):
        for slot_index in range(4):
            cube(
                "BallRack_Machine_Vent",
                (x + side * 0.46, body_y - 0.20 + slot_index * 0.105, 0.89),
                (0.012, 0.055, 0.012),
                black_glass,
                0.004,
            )
    cube("BallRack_Machine_Lower_Trim", (x, body_y, 0.385), (0.88, 0.84, 0.022), metal, 0.012)

    # The open return track projects toward the player from the machine front.
    track_start = face_y + 0.035
    track_end = y + 1.20
    track_length = track_end - track_start
    track_center_y = (track_start + track_end) * 0.5
    tray_base_z = 0.685

    # A shallow formed U-channel, rather than a flat board or a pair of loose pipes.
    # The channel has a thin underside and raised, gently sloping side flanges.
    section = [
        (-0.385, 0.000),
        (-0.365, 0.065),
        (-0.315, 0.125),
        (-0.270, 0.115),
        (-0.225, 0.060),
        (-0.165, 0.026),
        (0.000, 0.014),
        (0.165, 0.026),
        (0.225, 0.060),
        (0.270, 0.115),
        (0.315, 0.125),
        (0.365, 0.065),
        (0.385, 0.000),
    ]
    half_thickness = 0.035
    vertices = []
    section_count = len(section)
    for yy in (track_start, track_end):
        vertices.extend((x + xx, yy, tray_base_z + zz) for xx, zz in section)
    for yy in (track_start, track_end):
        vertices.extend((x + xx, yy, tray_base_z + zz - half_thickness) for xx, zz in section)

    faces = []
    # Upper and lower channel skins.
    faces.append(tuple(range(section_count)))
    faces.append(tuple(range(section_count, 2 * section_count)))
    faces.append(tuple(range(2 * section_count, 3 * section_count)))
    faces.append(tuple(range(3 * section_count, 4 * section_count)))
    # Longitudinal surfaces between the two ends.
    for index in range(section_count - 1):
        faces.append((index, index + 1, section_count + index + 1, section_count + index))
        faces.append((
            2 * section_count + index,
            3 * section_count + index,
            3 * section_count + index + 1,
            2 * section_count + index + 1,
        ))
    # Close both end profiles.
    for index in range(section_count - 1):
        faces.append((index, 2 * section_count + index, 2 * section_count + index + 1, index + 1))
        faces.append((
            section_count + index,
            section_count + index + 1,
            3 * section_count + index + 1,
            3 * section_count + index,
        ))

    mesh = bpy.data.meshes.new("BallReturn_U_Channel_Mesh")
    mesh.from_pydata(vertices, [], faces)
    mesh.materials.append(track_insert)
    mesh.update()
    channel = bpy.data.objects.new("BallRack_Formed_Return_Channel", mesh)
    bpy.context.collection.objects.link(channel)

    # Fine brushed-steel lips sit on the two raised edges of the channel.
    for side in (-1, 1):
        cylinder_between(
            "BallRack_Track_Edge_Rail",
            (x + side * 0.345, track_start + 0.045, tray_base_z + 0.112),
            (x + side * 0.345, track_end - 0.06, tray_base_z + 0.112),
            0.025,
            metal,
            vertices=32,
        )
        cylinder_between(
            "BallRack_Track_Inner_Guide",
            (x + side * 0.255, track_start + 0.06, tray_base_z + 0.085),
            (x + side * 0.255, track_end - 0.08, tray_base_z + 0.085),
            0.012,
            dark,
            vertices=24,
        )

    # The exposed player-side nose is rounded and finished, not a sharp cut-off.
    cube(
        "BallRack_Track_End_Cap",
        (x, track_end - 0.012, tray_base_z + 0.025),
        (0.70, 0.075, 0.075),
        metal,
        0.035,
    )
    cube(
        "BallRack_Track_End_Inset",
        (x, track_end - 0.050, tray_base_z + 0.065),
        (0.24, 0.012, 0.012),
        led,
        0.004,
    )

    # One slim, slightly raked pedestal keeps the long track visually light.
    support_y = track_start + track_length * 0.62
    cylinder_between(
        "BallRack_Track_Support_Post",
        (x - 0.015, support_y + 0.075, 0.265),
        (x + 0.035, support_y, tray_base_z - 0.035),
        0.052,
        metal,
        vertices=32,
    )
    cube("BallRack_Track_Support_Foot", (x - 0.015, support_y + 0.075, 0.235), (0.30, 0.34, 0.045), dark, 0.025)
    cube("BallRack_Track_Support_Foot_Trim", (x - 0.015, support_y + 0.075, 0.260), (0.25, 0.29, 0.012), metal, 0.012)
    cylinder_between(
        "BallRack_Track_Support_Collar",
        (x + 0.035, support_y, tray_base_z - 0.10),
        (x + 0.035, support_y, tray_base_z - 0.02),
        0.066,
        dark,
        vertices=32,
    )

    # Five balls are arranged in a single queue, one behind the next.
    hole_mat = bpy.data.materials.get("Ball | finger-hole recess")
    if hole_mat is None:
        hole_mat = material("Ball | finger-hole recess", (0.009, 0.012, 0.019), 0.94)
    usable_ball_mats = list(ball_mats[:5]) if ball_mats else []
    if not usable_ball_mats:
        raise RuntimeError("Ball return station requires at least one bowling-ball material.")

    ball_z = tray_base_z + 0.150
    for index in range(5):
        ball_y = track_start + 0.19 + index * 0.255
        mat = usable_ball_mats[index % len(usable_ball_mats)]
        sphere(
            "BowlingBall_On_Return_%d" % (index + 1),
            (x, ball_y, ball_z),
            ball_radius,
            mat,
            segments=40,
            rings=28,
        )
        # Finger holes face outward toward the approach side of the return.
        for angle in (0.2, 2.3, 4.4):
            sphere(
                "Ball_FingerHole",
                (
                    x + ball_radius * 0.88,
                    ball_y + 0.025 * math.cos(angle),
                    ball_z + 0.025 * math.sin(angle),
                ),
                0.010,
                hole_mat,
                12,
                8,
            )

    # A narrow, low-contrast cyan light traces only the outer edge near the base.
    for side in (-1, 1):
        cube(
            "BallRack_Base_Accent",
            (x + side * 0.475, body_y, 0.315),
            (0.010, 0.66, 0.012),
            led,
            0.004,
        )


def make_lounge_l_prism(name, outer_x, center_y, side, outline, z_bottom, z_top, mat, bevel_width):
    """Create one clean extruded L-shaped upholstery/base footprint."""
    inward = -side
    points = list(outline)
    if inward < 0:
        points.reverse()

    count = len(points)
    vertices = []
    for z in (z_bottom, z_top):
        vertices.extend((outer_x + inward * u, center_y + v, z) for u, v in points)

    faces = []
    faces.append(tuple(range(count - 1, -1, -1)))
    faces.append(tuple(range(count, 2 * count)))
    for index in range(count):
        nxt = (index + 1) % count
        faces.append((index, nxt, count + nxt, count + index))

    mesh = bpy.data.meshes.new(name + "_Mesh")
    mesh.from_pydata(vertices, [], faces)
    mesh.materials.append(mat)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    bevel = obj.modifiers.new("Soft tailored upholstery edges", "BEVEL")
    bevel.width = bevel_width
    bevel.segments = 3
    bevel.limit_method = "ANGLE"
    return obj


def make_lounge_sofa(x, y, side, station_index, leather, seat_leather,
                     dark, metal, warm_trim, underglow):
    """Create a refined two-seat L sectional with a small, connected corner return."""
    prefix = "Lounge_Sofa_%02d_%s" % (
        station_index,
        "Left" if side < 0 else "Right",
    )
    inward = -side
    outer_x = x + side * 0.28
    seat_z = 0.585

    # A single L-shaped footprint: the main two-seat run turns inward by a short
    # corner at its far end. The small return is visible in plan, not a bulky wall.
    outline = (
        (0.00, -1.12),
        (0.72, -1.12),
        (0.72, 0.58),
        (0.96, 0.58),
        (0.96, 1.12),
        (0.00, 1.12),
    )
    make_lounge_l_prism(
        prefix + "_Plinth_L",
        outer_x,
        y,
        side,
        outline,
        0.215,
        0.355,
        dark,
        0.035,
    )
    make_lounge_l_prism(
        prefix + "_Bronze_Reveal_L",
        outer_x,
        y,
        side,
        tuple((u + 0.035, v) for u, v in outline[:-1]) + ((0.035, 1.085),),
        0.355,
        0.374,
        warm_trim,
        0.009,
    )
    make_lounge_l_prism(
        prefix + "_Seat_Deck_L",
        outer_x,
        y,
        side,
        (
            (0.055, -1.04),
            (0.665, -1.04),
            (0.665, 0.65),
            (0.905, 0.65),
            (0.905, 1.04),
            (0.055, 1.04),
        ),
        0.375,
        0.485,
        leather,
        0.025,
    )

    # Two broad, low-profile cushions on the main run.
    for index, offset_y in enumerate((-0.535, 0.535), start=1):
        cube(
            prefix + "_Seat_Cushion_%02d" % index,
            (outer_x + inward * 0.385, y + offset_y, seat_z),
            (0.55, 0.94, 0.15),
            seat_leather,
            0.045,
        )

    # One short corner cushion overlaps the rear main cushion to read as a
    # continuous L rather than two disconnected benches.
    cube(
        prefix + "_Corner_Seat_Cushion",
        (outer_x + inward * 0.795, y + 0.825, seat_z),
        (0.43, 0.46, 0.15),
        seat_leather,
        0.045,
    )

    # Slim outer back along the full two-seat side.
    cube(
        prefix + "_Main_Back_Shell",
        (outer_x + inward * 0.085, y, 0.825),
        (0.17, 2.12, 0.62),
        leather,
        0.055,
    )
    cube(
        prefix + "_Main_Back_Pad",
        (outer_x + inward * 0.195, y, 0.83),
        (0.075, 1.94, 0.48),
        seat_leather,
        0.035,
    )

    # A short perpendicular back closes only the corner end of the L.
    # It is lower and thinner than the main back so the set stays visually light.
    cube(
        prefix + "_Corner_Back_Shell",
        (outer_x + inward * 0.485, y + 1.035, 0.795),
        (0.91, 0.15, 0.55),
        leather,
        0.05,
    )
    cube(
        prefix + "_Corner_Back_Pad",
        (outer_x + inward * 0.485, y + 0.935, 0.80),
        (0.75, 0.075, 0.40),
        seat_leather,
        0.032,
    )

    # Low, compact armrest at the open end facing the lanes.
    cube(
        prefix + "_Front_Armrest",
        (outer_x + inward * 0.365, y - 1.015, 0.675),
        (0.68, 0.20, 0.26),
        leather,
        0.055,
    )
    cube(
        prefix + "_Front_Armrest_Pad",
        (outer_x + inward * 0.365, y - 1.015, 0.815),
        (0.58, 0.15, 0.035),
        seat_leather,
        0.014,
    )

    # Small, grounded satin-metal feet. No decorative piping or floating seams.
    for u in (0.12, 0.61):
        for v in (-0.88, 0.88):
            cylinder_between(
                prefix + "_Main_Foot",
                (outer_x + inward * u, y + v, 0.215),
                (outer_x + inward * u, y + v, 0.255),
                0.027,
                metal,
                vertices=24,
            )
    for u in (0.38, 0.82):
        cylinder_between(
            prefix + "_Corner_Foot",
            (outer_x + inward * u, y + 0.86, 0.215),
            (outer_x + inward * u, y + 0.86, 0.255),
            0.027,
            metal,
            vertices=24,
        )


def make_lounge_table(x, y, station_index, tabletop, dark, metal, warm_trim):
    """Create a low rectangular coffee table centred between the L-shaped sofas."""
    prefix = "Lounge_Table_%02d" % station_index

    for sx in (-0.25, 0.25):
        for sy in (-0.31, 0.31):
            cylinder_between(
                prefix + "_Leg",
                (x + sx, y + sy, 0.235),
                (x + sx * 0.88, y + sy * 0.88, 0.475),
                0.021,
                metal,
                vertices=24,
            )

    cube(
        prefix + "_Undertop_Frame",
        (x, y, 0.475),
        (0.62, 0.78, 0.045),
        dark,
        0.018,
    )
    cube(
        prefix + "_Walnut_Top",
        (x, y, 0.525),
        (0.70, 0.90, 0.065),
        tabletop,
        0.035,
    )
    cube(
        prefix + "_Bronze_Inlay",
        (x, y, 0.559),
        (0.62, 0.82, 0.006),
        warm_trim,
        0.016,
    )




def make_pinsetter_recess(x, lane_number, frame_mat, dark_mat, glow_mat, lane_mat):
    """Build a pin-height recess with one clean, downward-sloping ball channel."""
    bay_width = LANE_PITCH - 0.075
    cavity_front_y = BACK_WALL_FACE_Y - 0.12
    cavity_back_y = PINSETTER_REAR_Y
    cavity_depth = cavity_front_y - cavity_back_y
    cavity_center_y = (cavity_front_y + cavity_back_y) * 0.5
    cavity_height = PINSETTER_BAY_TOP_Z - PINSETTER_OPENING_BOTTOM_Z
    cavity_center_z = (PINSETTER_BAY_TOP_Z + PINSETTER_OPENING_BOTTOM_Z) * 0.5

    # Dark end panel and a short ceiling define the depth of the recess.
    cube(
        "Pinsetter_Recess_Back_%02d" % lane_number,
        (x, cavity_back_y, cavity_center_z),
        (bay_width, 0.14, cavity_height),
        dark_mat,
        0.025,
    )
    cube(
        "Pinsetter_Recess_Ceiling_%02d" % lane_number,
        (x, cavity_center_y, PINSETTER_BAY_TOP_Z - PINSETTER_HEADER_HEIGHT * 0.5),
        (bay_width, cavity_depth, PINSETTER_HEADER_HEIGHT),
        dark_mat,
        0.018,
    )

    # A single solid ramp continues from the wooden runout and descends into
    # the ball collection area. No rollers, pipes or conveyor parts are used.
    ramp_start_y = PIN_RUNOUT_END_Y + 0.05
    ramp_end_y = cavity_back_y + 0.20
    ramp_start_z = LANE_DECK_TOP_Z
    ramp_end_z = -0.02
    ramp_half_width = LANE_WIDTH * 0.5
    ramp_thickness = 0.09

    vertices = [
        (x - ramp_half_width, ramp_start_y, ramp_start_z),
        (x + ramp_half_width, ramp_start_y, ramp_start_z),
        (x + ramp_half_width, ramp_end_y, ramp_end_z),
        (x - ramp_half_width, ramp_end_y, ramp_end_z),
        (x - ramp_half_width, ramp_start_y, ramp_start_z - ramp_thickness),
        (x + ramp_half_width, ramp_start_y, ramp_start_z - ramp_thickness),
        (x + ramp_half_width, ramp_end_y, ramp_end_z - ramp_thickness),
        (x - ramp_half_width, ramp_end_y, ramp_end_z - ramp_thickness),
    ]
    faces = [
        (0, 3, 2, 1),  # sloped top surface
        (4, 5, 6, 7),  # underside
        (0, 4, 7, 3),  # left side
        (1, 2, 6, 5),  # right side
        (0, 1, 5, 4),  # entrance edge
        (3, 7, 6, 2),  # lower end
    ]
    ramp_mesh = bpy.data.meshes.new("Pinsetter_Ball_Slope_Mesh_%02d" % lane_number)
    ramp_mesh.from_pydata(vertices, [], faces)
    ramp_mesh.materials.append(lane_mat)
    ramp_mesh.update()
    ramp_obj = bpy.data.objects.new("Pinsetter_Ball_Slope_%02d" % lane_number, ramp_mesh)
    bpy.context.collection.objects.link(ramp_obj)
    bevel = ramp_obj.modifiers.new("Soft ramp edges", "BEVEL")
    bevel.width = 0.012
    bevel.segments = 3

    # Compact number plate remains above the opening, on the solid facade.
    marker_mat = material("Pinsetter | lane marker", (0.10, 0.12, 0.15), 0.36, 0.45)
    visible_face_y = BACK_WALL_FACE_Y + 0.025
    lane_number_z = 1.02
    cube(
        "Pinsetter_Lane_Number_Plate_%02d" % lane_number,
        (x, visible_face_y, lane_number_z),
        (0.44, 0.035, 0.16),
        marker_mat,
        0.018,
    )
    make_wall_text(
        "%02d" % lane_number,
        (x, visible_face_y + 0.022, lane_number_z),
        (-1, 0, 0),
        (0, 1, 0),
        0.10,
        glow_mat,
        "Pinsetter_Lane_Number_%02d" % lane_number,
    )


def make_monitor(x, y, z, frame, screen, cyan, pink):
    cube("Monitor_Housing", (x, y, z), (0.92, 0.12, 0.58), frame, 0.045)
    cube("Monitor_Glass", (x, y + 0.068, z), (0.82, 0.018, 0.47), screen, 0.012)
    # Decorative, non-functional lane graphics. No score logic is implied.
    cube("Screen_Header", (x, y + 0.082, z + 0.14), (0.70, 0.008, 0.035), cyan)
    for row in range(2):
        for col in range(5):
            cube("Screen_Pin_Icon", (x - 0.27 + col * 0.135, y + 0.084, z + 0.055 - row * 0.105),
                 (0.035, 0.008, 0.055), pink if row else cyan, 0.006)
    cylinder_between("Monitor_Hanger", (x, y, z + 0.30), (x, y, 4.98), 0.025, frame)



def make_wall_text(body, loc, horizontal_axis, normal_axis, size, mat, name):
    # Build an explicit orientation for text on vertical walls. The hall is
    # rotated 180 degrees in main.tscn after export, so the local horizontal
    # axis is chosen to keep lettering readable from inside the room.
    x_axis = Vector(horizontal_axis).normalized()
    z_axis = Vector(normal_axis).normalized()
    y_axis = z_axis.cross(x_axis).normalized()
    orientation = Matrix((x_axis, y_axis, z_axis)).transposed()

    bpy.ops.object.text_add(location=loc)
    obj = bpy.context.object
    obj.name = name
    obj.rotation_mode = "QUATERNION"
    obj.rotation_quaternion = orientation.to_quaternion()
    obj.data.body = body
    obj.data.size = size
    obj.data.extrude = 0.0015
    obj.data.bevel_depth = 0.0008
    obj.data.align_x = "CENTER"
    obj.data.align_y = "CENTER"
    obj.data.materials.append(mat)
    return obj

def make_wall_art_panel(x, y, z, facing, frame_mat, panel_mat, accent_mat, title_mat):
    # A framed illuminated poster mounted to either side wall.
    cube("Wall_Poster_Frame", (x, y, z), (0.12, 2.25, 1.45), frame_mat, 0.045)
    surface_x = x + (0.075 if facing == "left" else -0.075)
    cube("Wall_Poster_Surface", (surface_x, y, z), (0.025, 2.08, 1.28), panel_mat, 0.018)
    # Subtle accent strips sit on the top and bottom edges of the poster.
    # They must not run through the title or subtitle.
    accent_x = surface_x + (0.018 if facing == "left" else -0.018)
    for z_offset, mat in ((-0.54, accent_mat), (0.54, title_mat)):
        cube(
            "Poster_Graphic_Band",
            (accent_x, y, z + z_offset),
            (0.012, 1.78, 0.022),
            mat,
            0.008,
        )
    # Text faces into the room and remains readable after the hall's
    # 180-degree scene rotation in Godot.
    if facing == "left":
        text_horizontal = (0, 1, 0)
        text_normal = (1, 0, 0)
        text_x = surface_x + 0.026
    else:
        text_horizontal = (0, -1, 0)
        text_normal = (-1, 0, 0)
        text_x = surface_x - 0.026

    make_wall_text("STRIKE", (text_x, y, z + 0.12), text_horizontal, text_normal, 0.30, title_mat, "Poster_Title")
    make_wall_text("BOWL  •  PLAY  •  REPEAT", (text_x, y, z - 0.24), text_horizontal, text_normal, 0.095, accent_mat, "Poster_Subtitle")

def make_classic_wainscoting(side, walnut_mat, inset_mat, brass_mat):
    """Traditional walnut lower-wall panelling with restrained brass trim."""
    wall_x = ROOM_LEFT_X if side > 0 else ROOM_RIGHT_X
    face_x = wall_x + side * 0.145
    detail_x = face_x + side * 0.035
    start_y = ROOM_BACK_Y + 0.45
    end_y = ROOM_FRONT_Y - 0.45
    panel_length = end_y - start_y
    center_y = (start_y + end_y) * 0.5

    cube("Classic_Wainscot_Backboard", (detail_x, center_y, 0.72),
         (0.075, panel_length, 1.34), walnut_mat, 0.025)
    for z, height, mat in (
        (0.15, 0.12, walnut_mat),
        (0.72, 0.075, brass_mat),
        (1.34, 0.13, walnut_mat),
        (1.42, 0.025, brass_mat),
    ):
        cube("Classic_Wainscot_Long_Rail", (detail_x + side * 0.045, center_y, z),
             (0.035, panel_length, height), mat, 0.012)

    bay_pitch = 1.62
    bay_count = int(panel_length / bay_pitch)
    for index in range(bay_count + 1):
        y = start_y + index * bay_pitch
        cube("Classic_Wainscot_Stile", (detail_x + side * 0.05, y, 0.76),
             (0.075, 0.065, 1.02), walnut_mat, 0.018)
    for index in range(bay_count):
        y = start_y + (index + 0.5) * bay_pitch
        cube("Classic_Wainscot_Inset", (detail_x + side * 0.062, y, 0.76),
             (0.018, bay_pitch - 0.27, 0.77), inset_mat, 0.018)
        for z in (0.36, 1.16):
            cube("Classic_Wainscot_Inset_Trim", (detail_x + side * 0.075, y, z),
                 (0.014, bay_pitch - 0.42, 0.018), brass_mat, 0.006)


def make_classic_wall_sconce(side, y, brass_mat, glow_mat):
    """An antique-brass wall light with a warm opal globe."""
    wall_x = ROOM_LEFT_X if side > 0 else ROOM_RIGHT_X
    plate_x = wall_x + side * 0.155
    cube("Classic_Wall_Sconce_Backplate", (plate_x, y, 2.55),
         (0.045, 0.22, 0.34), brass_mat, 0.025)
    cylinder_between("Classic_Wall_Sconce_Arm",
                     (plate_x + side * 0.02, y, 2.53),
                     (plate_x + side * 0.22, y, 2.53), 0.025, brass_mat)
    cylinder_between("Classic_Wall_Sconce_Globe_Collar",
                     (plate_x + side * 0.22, y, 2.62),
                     (plate_x + side * 0.25, y, 2.62), 0.06, brass_mat)
    sphere("Classic_Wall_Sconce_Opal_Globe",
           (plate_x + side * 0.27, y, 2.62), 0.115, glow_mat)


def make_classic_wall_poster(side, y, heading, subtitle, frame_mat, paper_mat, brass_mat, ink_mat):
    """A framed vintage bowling-club poster above the wood panelling."""
    wall_x = ROOM_LEFT_X if side > 0 else ROOM_RIGHT_X
    frame_x = wall_x + side * 0.17
    face_x = wall_x + side * 0.247
    text_x = wall_x + side * 0.272
    z = 2.78
    cube("Classic_Poster_Frame", (frame_x, y, z), (0.14, 1.60, 1.86), frame_mat, 0.035)
    cube("Classic_Poster_Paper", (face_x, y, z), (0.025, 1.39, 1.64), paper_mat, 0.012)
    for z_offset in (-0.64, 0.64):
        cube("Classic_Poster_Brass_Rule", (text_x, y, z + z_offset),
             (0.012, 1.20, 0.025), brass_mat, 0.006)
    # Keep poster typography inside the narrow frame: two short lines, no overhang.
    wrapped_heading = heading.replace(" ", chr(10), 1)
    make_wall_text(wrapped_heading, (text_x + side * 0.012, y, z + 0.34),
                   (0, side, 0), (side, 0, 0), 0.115, ink_mat, "Classic_Poster_Heading")
    sphere("Classic_Poster_Bowling_Ball_Icon",
           (text_x + side * 0.018, y, z - 0.10), 0.082, frame_mat)
    make_wall_text(subtitle, (text_x + side * 0.014, y, z - 0.49),
                   (0, side, 0), (side, 0, 0), 0.058, ink_mat, "Classic_Poster_Subtitle")


def make_classic_trophy_case(side, y, walnut_mat, brass_mat, trophy_mat):
    """An open-front, wood-framed trophy cabinet with brass cups."""
    wall_x = ROOM_LEFT_X if side > 0 else ROOM_RIGHT_X
    cabinet_x = wall_x + side * 0.17
    face_x = wall_x + side * 0.245
    center_z = 2.80
    cube("Classic_Trophy_Case_Back", (cabinet_x, y, center_z),
         (0.13, 1.92, 2.10), walnut_mat, 0.025)
    for offset in (-0.91, 0.91):
        cube("Classic_Trophy_Case_Side", (face_x, y + offset, center_z),
             (0.09, 0.09, 2.12), brass_mat, 0.018)
    for z in (1.78, 3.82):
        cube("Classic_Trophy_Case_Rail", (face_x, y, z),
             (0.09, 1.90, 0.08), brass_mat, 0.018)
    for shelf_z in (2.20, 2.76, 3.32):
        cube("Classic_Trophy_Case_Shelf", (face_x - side * 0.025, y, shelf_z),
             (0.16, 1.72, 0.045), brass_mat, 0.012)
        for offset in (-0.48, 0.0, 0.48):
            trophy_y = y + offset
            base_z = shelf_z + 0.045
            cube("Classic_Trophy_Base", (face_x + side * 0.04, trophy_y, base_z + 0.035),
                 (0.08, 0.17, 0.07), walnut_mat, 0.008)
            cylinder_between("Classic_Trophy_Stem",
                             (face_x + side * 0.04, trophy_y, base_z + 0.07),
                             (face_x + side * 0.04, trophy_y, base_z + 0.19),
                             0.018, trophy_mat)
            bpy.ops.mesh.primitive_cone_add(vertices=24, radius1=0.065, radius2=0.105,
                                            depth=0.12,
                                            location=(face_x + side * 0.04, trophy_y, base_z + 0.25))
            cup = bpy.context.object
            cup.name = "Classic_Trophy_Cup"
            cup.data.materials.append(trophy_mat)


def make_classic_pendant_light(x, y, brass_mat, dark_mat, opal_mat):
    """A compact mid-century brass pendant with a warm opal globe."""
    bpy.ops.mesh.primitive_cylinder_add(
        vertices=32, radius=0.105, depth=0.045,
        location=(x, y, 5.015),
    )
    canopy = bpy.context.object
    canopy.name = "Classic_Pendant_Ceiling_Canopy"
    canopy.data.materials.append(brass_mat)

    cylinder_between(
        "Classic_Pendant_Stem",
        (x, y, 4.995),
        (x, y, 4.68),
        0.018,
        brass_mat,
    )
    bpy.ops.mesh.primitive_cone_add(
        vertices=40,
        radius1=0.30,
        radius2=0.115,
        depth=0.18,
        location=(x, y, 4.59),
    )
    shade = bpy.context.object
    shade.name = "Classic_Pendant_Brass_Shade"
    shade.data.materials.append(brass_mat)
    bpy.ops.mesh.primitive_torus_add(
        major_radius=0.292,
        minor_radius=0.012,
        major_segments=40,
        minor_segments=8,
        location=(x, y, 4.50),
    )
    rim = bpy.context.object
    rim.name = "Classic_Pendant_Shade_Rim"
    rim.data.materials.append(dark_mat)
    sphere("Classic_Pendant_Opal_Globe", (x, y, 4.42), 0.115, opal_mat)


def make_classic_side_wall_decor(walnut_mat, inset_mat, brass_mat, glow_mat,
                                 paper_mat, ink_mat, trophy_mat):
    """Give both long walls the traditional bowling-club treatment."""
    for side in (1, -1):
        make_classic_wainscoting(side, walnut_mat, inset_mat, brass_mat)
        for y, heading, subtitle in (
            (-5.9, "LEAGUE NIGHT", "BOWL WITH FRIENDS"),
            (4.2, "STRIKE CLUB", "EST. 1978"),
            (15.0, "BOWLING CLASSICS", "GOOD TIMES"),
        ):
            make_classic_wall_poster(side, y, heading, subtitle,
                                     walnut_mat, paper_mat, brass_mat, ink_mat)
        case_y = -1.5 if side > 0 else 9.0
        make_classic_trophy_case(side, case_y, walnut_mat, brass_mat, trophy_mat)
        for y in (-10.5, -4.5, 2.3, 8.9, 17.0):
            if abs(y - case_y) > 1.7:
                make_classic_wall_sconce(side, y, brass_mat, glow_mat)


def make_backwall_heritage_plaques(center_x, wall_face_y, walnut_mat, inset_mat, brass_mat):
    """Five restrained bowling-club emblems fill the wall below the lane sign."""
    plaque_z = 1.88
    plaque_width = 1.72
    plaque_height = 0.94
    front_y = wall_face_y + 0.06
    for index, offset in enumerate((-4.35, -2.175, 0.0, 2.175, 4.35), start=1):
        x = center_x + offset
        cube(
            "Back_Wall_Heritage_Plaque_Frame_%02d" % index,
            (x, front_y, plaque_z),
            (plaque_width, 0.12, plaque_height),
            walnut_mat,
            0.025,
        )
        cube(
            "Back_Wall_Heritage_Plaque_Inset_%02d" % index,
            (x, front_y + 0.073, plaque_z),
            (plaque_width - 0.15, 0.025, plaque_height - 0.15),
            inset_mat,
            0.014,
        )
        for z_offset in (-0.34, 0.34):
            cube(
                "Back_Wall_Heritage_Plaque_Brass_Rule",
                (x, front_y + 0.093, plaque_z + z_offset),
                (plaque_width - 0.36, 0.018, 0.018),
                brass_mat,
                0.006,
            )
        # Three stylised pins and one ball form a simple repeated bowling crest.
        icon_y = front_y + 0.115
        for pin_offset in (-0.22, 0.0, 0.22):
            cylinder_between(
                "Back_Wall_Heritage_Pin",
                (x + pin_offset, icon_y, plaque_z - 0.11),
                (x + pin_offset, icon_y, plaque_z + 0.12),
                0.032,
                brass_mat,
            )
            sphere(
                "Back_Wall_Heritage_Pin_Cap",
                (x + pin_offset, icon_y, plaque_z + 0.13),
                0.043,
                brass_mat,
            )
        sphere(
            "Back_Wall_Heritage_Ball",
            (x + 0.47, icon_y, plaque_z - 0.02),
            0.095,
            walnut_mat,
        )



def make_front_lounge_feature_wall(center_x, wall_center_y, room_width,
                                   walnut_mat, inset_mat, plaque_mat, burgundy_mat,
                                   brass_mat, cream_mat, glow_mat):
    """A warm focal wall behind the lounge seating, with club signage and joinery."""
    face_y = wall_center_y - 0.125
    board_y = face_y - 0.065
    cube(
        "Lounge_Back_Wall_Walnut_Wainscot",
        (center_x, board_y, 0.72),
        (room_width - 0.30, 0.11, 1.34),
        walnut_mat,
        0.025,
    )
    for z, height, mat in (
        (0.15, 0.11, walnut_mat),
        (0.72, 0.055, brass_mat),
        (1.32, 0.12, walnut_mat),
        (1.42, 0.025, brass_mat),
    ):
        cube(
            "Lounge_Back_Wall_Wainscot_Rail",
            (center_x, face_y - 0.13, z),
            (room_width - 0.30, 0.035, height),
            mat,
            0.010,
        )
    for index in range(9):
        x = center_x - (room_width - 0.9) * 0.5 + index * ((room_width - 0.9) / 8)
        cube(
            "Lounge_Back_Wall_Wainscot_Stile",
            (x, face_y - 0.145, 0.77),
            (0.065, 0.045, 1.02),
            walnut_mat,
            0.014,
        )
    for index in range(8):
        x = center_x - (room_width - 0.9) * 0.5 + (index + 0.5) * ((room_width - 0.9) / 8)
        cube(
            "Lounge_Back_Wall_Wainscot_Inset",
            (x, face_y - 0.151, 0.77),
            ((room_width - 0.9) / 8 - 0.16, 0.018, 0.76),
            inset_mat,
            0.014,
        )

    # Large framed club sign above the sofas.
    sign_width = 7.25
    sign_height = 1.92
    sign_z = 3.36
    sign_y = face_y - 0.14
    cube(
        "Lounge_Back_Wall_Club_Sign_Frame",
        (center_x, sign_y, sign_z),
        (sign_width, 0.18, sign_height),
        walnut_mat,
        0.045,
    )
    cube(
        "Lounge_Back_Wall_Club_Sign_Inset",
        (center_x, sign_y - 0.105, sign_z),
        (sign_width - 0.30, 0.035, sign_height - 0.28),
        burgundy_mat,
        0.025,
    )
    text_y = sign_y - 0.13
    for z in (sign_z - 0.70, sign_z + 0.70):
        cube(
            "Lounge_Back_Wall_Club_Sign_Brass_Rule",
            (center_x, text_y, z),
            (sign_width - 0.70, 0.018, 0.025),
            brass_mat,
            0.006,
        )
    make_wall_text(
        "BOWLING CLUB",
        (center_x, text_y - 0.018, sign_z + 0.22),
        (1, 0, 0),
        (0, -1, 0),
        0.52,
        cream_mat,
        "Lounge_Back_Wall_Club_Title",
    )
    make_wall_text(
        "LEAGUE NIGHTS  •  EST. 1978  •  GOOD TIMES",
        (center_x, text_y - 0.018, sign_z - 0.43),
        (1, 0, 0),
        (0, -1, 0),
        0.135,
        cream_mat,
        "Lounge_Back_Wall_Club_Tagline",
    )

    # Compact side plaques balance the centrepiece without crowding the wall.
    for side, title in ((-1, "OPEN" + chr(10) + "BOWLING"), (1, "LEAGUE" + chr(10) + "NIGHTS")):
        x = center_x + side * 4.78
        plaque_y = face_y - 0.13
        cube(
            "Lounge_Back_Wall_Side_Plaque_Frame",
            (x, plaque_y, 3.30),
            (1.35, 0.14, 1.72),
            walnut_mat,
            0.035,
        )
        cube(
            "Lounge_Back_Wall_Side_Plaque_Inset",
            (x, plaque_y - 0.085, 3.30),
            (1.14, 0.025, 1.51),
            plaque_mat,
            0.018,
        )
        make_wall_text(
            title,
            (x, plaque_y - 0.105, 3.52),
            (1, 0, 0),
            (0, -1, 0),
            0.155,
            cream_mat,
            "Lounge_Back_Wall_Side_Plaque_Title",
        )
        sphere(
            "Lounge_Back_Wall_Side_Plaque_Ball",
            (x, plaque_y - 0.13, 3.02),
            0.085,
            brass_mat,
        )
        make_wall_text(
            "EST. 1978",
            (x, plaque_y - 0.105, 2.78),
            (1, 0, 0),
            (0, -1, 0),
            0.075,
            cream_mat,
            "Lounge_Back_Wall_Side_Plaque_Footer",
        )

    # Pair of small brass wall lamps flanking the feature.
    for x in (center_x - 5.85, center_x + 5.85):
        cube(
            "Lounge_Back_Wall_Sconce_Backplate",
            (x, face_y - 0.10, 3.38),
            (0.22, 0.055, 0.34),
            brass_mat,
            0.018,
        )
        cylinder_between(
            "Lounge_Back_Wall_Sconce_Arm",
            (x, face_y - 0.13, 3.38),
            (x, face_y - 0.32, 3.38),
            0.022,
            brass_mat,
        )
        sphere(
            "Lounge_Back_Wall_Sconce_Globe",
            (x, face_y - 0.36, 3.38),
            0.105,
            glow_mat,
        )


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)

    # Premium bowling palette: warm maple, graphite, satin steel and restrained neon.
    wood = material("Lane | premium honey maple", (0.48, 0.255, 0.105), 0.25)
    add_wood_grain(
        wood,
        ((0.37, 0.205, 0.105), (0.45, 0.265, 0.145), (0.53, 0.325, 0.19)),
        (0.24, 0.32),
    )

    approach = material("Approach | satin maple", (0.52, 0.30, 0.135), 0.33)
    add_wood_grain(
        approach,
        ((0.40, 0.235, 0.13), (0.48, 0.29, 0.17), (0.56, 0.35, 0.21)),
        (0.32, 0.40),
    )

    gutter = material("Gutters | brushed graphite", (0.055, 0.065, 0.075), 0.30, 0.78)
    add_noise_finish(gutter, 185.0, 0.16, 0.009, (0.26, 0.36))
    dark = material("Structure | textured charcoal powder coat", (0.025, 0.032, 0.043), 0.48, 0.25)
    add_noise_finish(dark, 95.0, 0.13, 0.006, (0.40, 0.54),
                     ((0.018, 0.023, 0.031), (0.042, 0.052, 0.067)))
    metal = material("Structure | brushed satin steel", (0.28, 0.31, 0.34), 0.28, 0.82)
    add_noise_finish(metal, 210.0, 0.20, 0.010, (0.22, 0.34),
                     ((0.19, 0.22, 0.25), (0.36, 0.39, 0.42)))
    floor = material("Floor | graphite woven carpet", (0.075, 0.055, 0.052), 0.92)
    add_noise_finish(floor, 260.0, 0.24, 0.018, (0.84, 0.98),
                     ((0.035, 0.030, 0.031), (0.095, 0.070, 0.066)))
    wall = material("Walls | warm fine plaster", (0.48, 0.45, 0.40), 0.82)
    add_noise_finish(wall, 38.0, 0.12, 0.010, (0.76, 0.90),
                     ((0.39, 0.37, 0.33), (0.53, 0.49, 0.43)))
    brick = material("Back wall | deep oxblood plaster", (0.19, 0.035, 0.045), 0.82)
    add_noise_finish(brick, 42.0, 0.10, 0.008, (0.78, 0.92),
                     ((0.145, 0.022, 0.030), (0.235, 0.055, 0.060)))

    heritage_green = material("Walls | heritage forest green", (0.045, 0.105, 0.072), 0.84)
    add_noise_finish(heritage_green, 34.0, 0.08, 0.006, (0.78, 0.92),
                     ((0.025, 0.070, 0.048), (0.070, 0.145, 0.095)))
    walnut_panelling = material("Walls | dark walnut panelling", (0.095, 0.038, 0.019), 0.32, 0.08)
    add_wood_grain(walnut_panelling,
                   ((0.045, 0.017, 0.009), (0.085, 0.032, 0.016), (0.14, 0.060, 0.027)),
                   (0.28, 0.38))
    green_inset = material("Walls | deep green panel inlay", (0.018, 0.055, 0.038), 0.56, 0.04)
    brass = material("Decor | aged brass", (0.43, 0.27, 0.105), 0.29, 0.72)
    # One shared warm cream stock keeps every vintage poster the same beige,
    # including panels farther from the wall sconces.
    poster_paper = material(
        "Decor | uniform warm beige poster stock",
        (0.64, 0.49, 0.32),
        0.78,
        0.0,
        (0.38, 0.25, 0.13),
        0.18,
    )
    poster_ink = material("Decor | warm ivory lettering", (0.88, 0.72, 0.48), 0.62, 0.0)
    trophy_gold = material("Decor | trophy gold", (0.62, 0.39, 0.12), 0.22, 0.78)
    warm_glow = material("Lighting | warm opal glow", (0.95, 0.66, 0.34), 0.24, 0.0,
                         (1.0, 0.46, 0.16), 1.5)
    brand_gold = material("Branding | vintage warm gold", (0.82, 0.59, 0.29), 0.34, 0.28,
                          (0.85, 0.43, 0.13), 0.55)
    brand_cream = material("Branding | warm cream", (0.88, 0.76, 0.54), 0.52, 0.0,
                            (0.78, 0.45, 0.19), 0.30)
    ceiling = material("Ceiling | stained walnut acoustic panels", (0.055, 0.027, 0.015), 0.72)
    add_wood_grain(
        ceiling,
        ((0.025, 0.011, 0.006), (0.048, 0.022, 0.011), (0.085, 0.040, 0.020)),
        (0.48, 0.62),
    )
    white = material("Pins | polished ivory resin", (0.90, 0.89, 0.82), 0.22)
    add_coat(white, 0.22, 0.16)
    red = material("Pins | glossy red enamel", (0.72, 0.018, 0.025), 0.20)
    add_coat(red, 0.30, 0.13)
    screen = material("Displays | smoked black glass", (0.004, 0.009, 0.016), 0.12, 0.30)
    add_coat(screen, 0.62, 0.10)
    cyan = material("Displays | cyan LED", (0.01, 0.48, 0.72), 0.25, 0.0, (0.01, 0.55, 0.95), 2.5)
    pink = material("Displays | magenta LED", (0.72, 0.015, 0.18), 0.28, 0.0, (0.9, 0.01, 0.16), 1.8)
    ball_mats = [
        material("Ball | cobalt high gloss", (0.015, 0.06, 0.62), 0.13, 0.10),
        material("Ball | ruby high gloss", (0.62, 0.018, 0.035), 0.14, 0.08),
        material("Ball | amber high gloss", (0.68, 0.30, 0.035), 0.15, 0.08),
        material("Ball | emerald high gloss", (0.025, 0.28, 0.11), 0.15, 0.08),
        material("Ball | plum high gloss", (0.30, 0.035, 0.20), 0.15, 0.08),
    ]
    for ball_mat in ball_mats:
        add_coat(ball_mat, 0.42, 0.12)

    # Premium lounge furniture: cognac leather, smoked walnut and subtle warm metal.
    lounge_leather = material("Lounge | cognac leather", (0.30, 0.105, 0.045), 0.42, 0.02)
    add_coat(lounge_leather, 0.16, 0.34)
    lounge_seat_leather = material("Lounge | caramel seat leather", (0.43, 0.19, 0.085), 0.34, 0.02)
    add_coat(lounge_seat_leather, 0.20, 0.30)
    lounge_walnut = material("Lounge | smoked walnut", (0.095, 0.040, 0.020), 0.30, 0.08)
    add_wood_grain(
        lounge_walnut,
        ((0.055, 0.022, 0.012), (0.085, 0.035, 0.018), (0.13, 0.060, 0.028)),
        (0.28, 0.36),
    )
    lounge_trim = material("Lounge | warm brushed bronze", (0.34, 0.19, 0.085), 0.28, 0.72)
    lounge_underglow = material(
        "Lounge | soft amber underglow",
        (0.34, 0.12, 0.025),
        0.3,
        0.0,
        (0.95, 0.26, 0.045),
        0.65,
    )

    # Architectural shell. The rear facade now sits on the pin line and is
    # built around eight open bays instead of a flat wall behind a separate block.
    cube("Hall_Floor", (ROOM_CENTER_X, ROOM_CENTER_Y, -0.22), (ROOM_WIDTH, ROOM_LENGTH, 0.42), floor, 0.08)
    cube("Hall_Ceiling", (ROOM_CENTER_X, ROOM_CENTER_Y, ROOM_HEIGHT), (ROOM_WIDTH, ROOM_LENGTH, 0.32), ceiling, 0.06)
    rear_wall_center_y = BACK_WALL_FACE_Y - 0.125
    # Solid masonry above the openings and a low plinth below the lane deck.
    # This leaves only a pin-height slot for each lane, not a full-height doorway.
    upper_wall_height = ROOM_HEIGHT - PINSETTER_OPENING_TOP_Z
    cube(
        "Back_Wall_Upper",
        (ROOM_CENTER_X, rear_wall_center_y, PINSETTER_OPENING_TOP_Z + upper_wall_height * 0.5),
        (ROOM_WIDTH, 0.25, upper_wall_height),
        brick,
        0.035,
    )
    lower_wall_height = LANE_DECK_BOTTOM_Z - (-0.01)
    cube(
        "Back_Wall_Lower",
        (ROOM_CENTER_X, rear_wall_center_y, -0.01 + lower_wall_height * 0.5),
        (ROOM_WIDTH, 0.25, lower_wall_height),
        brick,
        0.018,
    )
    cube("Left_Wall", (ROOM_LEFT_X, ROOM_CENTER_Y, ROOM_HEIGHT / 2), (0.25, ROOM_LENGTH, ROOM_HEIGHT), heritage_green, 0.04)
    cube("Right_Wall", (ROOM_RIGHT_X, ROOM_CENTER_Y, ROOM_HEIGHT / 2), (0.25, ROOM_LENGTH, ROOM_HEIGHT), heritage_green, 0.04)
    # The front wall moves out with the extended lounge floor; the original rear wall is fixed.
    cube("Front_Wall", (ROOM_CENTER_X, ROOM_FRONT_Y, (ROOM_HEIGHT - 0.7) / 2),
         (ROOM_WIDTH, 0.25, ROOM_HEIGHT - 0.7), heritage_green, 0.04)
    cube("Front_Wall_Lintel", (ROOM_CENTER_X, ROOM_FRONT_Y, ROOM_HEIGHT - 0.35),
         (ROOM_WIDTH, 0.25, 0.7), heritage_green, 0.04)

    # Eight fixed lanes, followed by one continuous maple approach/lounge floor.
    # Extend the wooden surface all the way to the inner face of the new front wall.
    lane_centers = [(i - CENTER_LANE) * LANE_PITCH for i in range(LANE_COUNT)]
    approach_start_y = LANE_LENGTH / 2
    approach_end_y = ROOM_FRONT_Y - 0.14
    # Exact combined width of all lane decks and the two outer gutters.
    approach_width = (LANE_COUNT - 1) * LANE_PITCH + LANE_WIDTH + 2 * GUTTER_WIDTH
    approach_length = approach_end_y - approach_start_y
    approach_center_y = (approach_start_y + approach_end_y) * 0.5
    cube(
        "Approach_Floor",
        (ROOM_CENTER_X, approach_center_y, 0.155),
        (approach_width, approach_length, 0.11),
        approach,
        0.025,
    )

    for i, x in enumerate(lane_centers):
        cube("Lane_%02d_Wood" % (i + 1), (x, 0, 0.155), (LANE_WIDTH, LANE_LENGTH, 0.11), wood, 0.018)
        for side in (-1, 1):
            gx = x + side * (LANE_WIDTH / 2 + GUTTER_WIDTH / 2)
            # Gutters end at the foul line; the approach itself remains a flat floor.
            make_gutter("Lane_%02d_Gutter" % (i + 1), gx, -9.0, 9.0, gutter)
        # Foul line and subtle lane-board seams / aiming arrows.
        cube("Foul_Line", (x, 8.72, 0.214), (LANE_WIDTH, 0.035, 0.008), dark)
        for arrow_y in (3.4, 0.4):
            for a in (-1, 0, 1):
                tri = cube("Lane_Aiming_Mark", (x + a * 0.18, arrow_y, 0.214), (0.035, 0.18, 0.008), dark, 0.004)
                tri.rotation_euler[2] = math.radians(35 if a < 0 else (-35 if a > 0 else 0))
        # Continue the wooden lane beyond the pin formation into the recessed bay.
        runout_length = -9.0 - PIN_RUNOUT_END_Y
        runout_center_y = (-9.0 + PIN_RUNOUT_END_Y) * 0.5
        cube(
            "Pin_Runout_Wood_%02d" % (i + 1),
            (x, runout_center_y, 0.155),
            (LANE_WIDTH, runout_length, 0.11),
            wood,
            0.018,
        )
        for side in (-1, 1):
            gx = x + side * (LANE_WIDTH / 2 + GUTTER_WIDTH / 2)
            make_gutter("Pin_Runout_Gutter_%02d" % (i + 1), gx, PIN_RUNOUT_END_Y, -9.0, gutter)
        make_pinsetter_recess(x, i + 1, metal, dark, brand_gold, wood)
        # Decorative pins on the six inactive lanes; lane 4 uses live Godot rigid bodies.
        if i != CENTER_LANE:
            for row in range(4):
                for col in range(row + 1):
                    # Rotate the complete four-row formation 180 degrees around Z.
                    # The single-pin apex is placed 0.5 m before the far end of the lane.
                    px = x + (col - row / 2) * 0.28
                    py = -7.70 - row * 0.28
                    make_pin("Static_Pin_Lane_%02d" % (i + 1), (px, py, 0.215), white, red)

        # The divider sits exactly on the meeting line of the two neighbouring
        # gutter lips and runs flush from the pin deck start to the foul-line end.
        if i < LANE_COUNT - 1:
            divider_x = x + LANE_WIDTH / 2 + GUTTER_WIDTH
            divider_start_y = -LANE_LENGTH / 2
            divider_end_y = LANE_LENGTH / 2
            divider_length = divider_end_y - divider_start_y
            divider_center_y = (divider_start_y + divider_end_y) * 0.5
            # The lower edge slightly overlaps the gutter lips so no dark slit remains.
            cube(
                "Lane_Separator",
                (divider_x, divider_center_y, 0.250),
                (0.050, divider_length, 0.120),
                dark,
                0.012,
            )
            cube(
                "Lane_Separator_Cap",
                (divider_x, divider_center_y, 0.315),
                (0.078, divider_length, 0.022),
                metal,
                0.010,
            )
        # Keep ball racks on alternating lanes only: 1, 3, 5 and 7 from the left.
        if i % 2 == 0:
            make_ball_rack(x + 0.78, 12.35, metal, dark, ball_mats)

    # Thin partitions continue the lane separators through the rear facade
    # and into the individual pinsetter recesses.
    partition_start_y = BACK_WALL_FACE_Y - 0.125
    partition_end_y = PINSETTER_REAR_Y + 0.10
    partition_length = partition_start_y - partition_end_y
    partition_center_y = (partition_start_y + partition_end_y) * 0.5
    partition_height = PINSETTER_BAY_TOP_Z - PINSETTER_OPENING_BOTTOM_Z
    partition_center_z = (PINSETTER_BAY_TOP_Z + PINSETTER_OPENING_BOTTOM_Z) * 0.5
    for i in range(LANE_COUNT - 1):
        partition_x = (lane_centers[i] + lane_centers[i + 1]) * 0.5
        cube(
            "Pinsetter_Bay_Partition_%02d" % (i + 1),
            (partition_x, partition_center_y, partition_center_z),
            (0.075, partition_length, partition_height),
            dark,
            0.018,
        )

    # No exposed metal cross-beam above the openings. The upper wall starts
    # directly at the opening height and provides the clean finished edge.

    # Four mirrored lounge groups behind the ball returns.
    # Each group has a left and right L-shaped sofa facing inward toward a shared table.
    # The open end of every group points toward the bowling lanes.
    return_centers = [lane_centers[i] + 0.78 for i in range(0, LANE_COUNT, 2)]
    lounge_sofa_y = 16.10
    lounge_sofa_x_offset = 1.14
    lounge_table_y = 16.05
    for station_index, lounge_x in enumerate(return_centers, start=1):
        make_lounge_sofa(
            lounge_x - lounge_sofa_x_offset,
            lounge_sofa_y,
            -1,
            station_index,
            lounge_leather,
            lounge_seat_leather,
            dark,
            metal,
            lounge_trim,
            lounge_underglow,
        )
        make_lounge_table(
            lounge_x,
            lounge_table_y,
            station_index,
            lounge_walnut,
            dark,
            metal,
            lounge_trim,
        )
        make_lounge_sofa(
            lounge_x + lounge_sofa_x_offset,
            lounge_sofa_y,
            1,
            station_index,
            lounge_leather,
            lounge_seat_leather,
            dark,
            metal,
            lounge_trim,
            lounge_underglow,
        )


    # Monitor row, one display per lane, with a matching overhead support beam.
    cube("Monitor_Support_Beam", (ROOM_CENTER_X, 3.2, 4.72),
         (10.4 + LANE_PITCH, 0.16, 0.16), walnut_panelling, 0.035)
    for i, x in enumerate(lane_centers):
        make_monitor(x, 2.9, 4.12, walnut_panelling, screen, brand_gold, brand_cream)

    # Vintage branding above the pinsetter openings.
    backwall_text_horizontal = (-1, 0, 0)
    backwall_text_normal = (0, 1, 0)
    make_wall_text(
        "STRIKE ZONE",
        (ROOM_CENTER_X, BACK_WALL_FACE_Y + 0.035, 3.45),
        backwall_text_horizontal,
        backwall_text_normal,
        0.82,
        brand_gold,
        "Main_Backwall_Sign",
    )
    make_wall_text(
        "BOWLING  •  FRIENDS  •  GOOD TIMES",
        (ROOM_CENTER_X, BACK_WALL_FACE_Y + 0.035, 2.82),
        backwall_text_horizontal,
        backwall_text_normal,
        0.20,
        brand_cream,
        "Main_Backwall_Tagline",
    )

    # Frame the oxblood feature wall like an old bowling-club signboard.
    trim_y = BACK_WALL_FACE_Y + 0.065
    sign_width = 10.1
    sign_center_z = 3.32
    sign_height = 1.54
    for z in (2.55, 4.09):
        cube(
            "Back_Wall_Walnut_Horizontal_Frame",
            (ROOM_CENTER_X, trim_y, z),
            (sign_width, 0.12, 0.13),
            walnut_panelling,
            0.025,
        )
        cube(
            "Back_Wall_Brass_Inlay",
            (ROOM_CENTER_X, trim_y + 0.068, z - (0.045 if z > 4.0 else -0.045)),
            (sign_width - 0.18, 0.018, 0.018),
            brass,
            0.006,
        )
    for side_offset in (-sign_width * 0.5, sign_width * 0.5):
        cube(
            "Back_Wall_Walnut_Vertical_Frame",
            (ROOM_CENTER_X + side_offset, trim_y, sign_center_z),
            (0.14, 0.12, sign_height),
            walnut_panelling,
            0.025,
        )
        cube(
            "Back_Wall_Brass_Vertical_Inlay",
            (ROOM_CENTER_X + side_offset + (0.0 if side_offset > 0 else 0.0),
             trim_y + 0.068, sign_center_z),
            (0.018, 0.018, sign_height - 0.16),
            brass,
            0.006,
        )

    # Traditional walnut, forest-green, brass, posters and trophy cabinets.
    make_classic_side_wall_decor(
        walnut_panelling, green_inset, brass, warm_glow,
        poster_paper, poster_ink, trophy_gold,
    )

    # Fill the lower rear-wall field without touching the lane openings.
    make_backwall_heritage_plaques(
        ROOM_CENTER_X, BACK_WALL_FACE_Y, walnut_panelling, green_inset, brass,
    )

    # The lounge-end wall becomes a framed club feature instead of a blank plaster plane.
    make_front_lounge_feature_wall(
        ROOM_CENTER_X, ROOM_FRONT_Y, ROOM_WIDTH,
        walnut_panelling, green_inset, wall, brick, brass, brand_cream, warm_glow,
    )

    # Classic brass-and-opal pendants replace the dense grid of cool office panels.
    pendant_xs = [
        (lane_centers[i] + lane_centers[i + 1]) * 0.5
        for i in range(0, LANE_COUNT, 2)
    ]
    for y in (-5.8, 0.4, 7.0, 13.8):
        for x in pendant_xs:
            make_classic_pendant_light(x, y, brass, dark, warm_glow)

    # Full PBR bake is required for the in-game GLB; preview mode is separate.
    # Audit every mesh before saving so the editable source and baked GLB
    # never contain geometry with empty or invalid material assignments.
    ensure_mesh_material_assignments([
        obj for obj in bpy.context.scene.objects
        if obj.type == "MESH" and len(obj.data.polygons) > 0
    ])

    # Save the editable source first: it keeps the original procedural materials intact.
    # Static pin instances intentionally keep their origin at the base.
    # Their mesh datablock is shared, so do not run origin_set on these instances.
    bpy.ops.object.select_all(action="DESELECT")
    # Primitive meshes already have centered origins. Only custom meshes built
    # from world-space vertices need their origins recentered; doing this to every
    # decorative cube, sphere and text object becomes expensive as the hall grows.
    origin_objects = [
        obj for obj in bpy.context.scene.objects
        if obj.type == "MESH" and (
            "Gutter" in obj.name
            or obj.name == "BallRack_Formed_Return_Channel"
            or obj.name.startswith("Lounge_Sofa_")
            or obj.name.startswith("Pinsetter_Ball_Slope_")
        )
    ]
    for obj in origin_objects:
        obj.select_set(True)
    if origin_objects:
        bpy.context.view_layer.objects.active = origin_objects[0]
        bpy.ops.object.origin_set(type="ORIGIN_GEOMETRY", center="BOUNDS")
    bpy.ops.object.select_all(action="SELECT")

    # Apply the user-approved review layout and procedural wall/ceiling materials
    # only for the production bake. Preview generation remains non-destructive.
    if __import__("os").environ.get("BLENDER_HALL_APPLY_REVIEW", "").strip() == "1":
        review_script = ROOT / "blender" / "prepare_hall_review.py"
        if not review_script.exists():
            raise FileNotFoundError("Approved hall review script is missing: " + str(review_script))
        review_namespace = {
            "__name__": "__main__",
            "__file__": str(review_script),
        }
        exec(compile(review_script.read_text(encoding="utf-8"), str(review_script), "exec"), review_namespace)
        bpy.context.view_layer.update()
        bpy.ops.object.select_all(action="SELECT")

    bpy.ops.wm.save_as_mainfile(filepath=str(BLEND_PATH))

    # Quick preview mode: save the editable .blend and skip the expensive GLB bake/export.
    if __import__("os").environ.get("BLENDER_HALL_BLEND_ONLY", "").strip() == "1":
        print("BLEND-ONLY PREVIEW complete:", BLEND_PATH)
        raise SystemExit(0)

    # Bake the original per-object procedural shaders into shared UV atlases.
    # The export-only material copies use those atlases; the .blend remains procedural.
    mesh_objects = [
        obj for obj in bpy.context.scene.objects
        if obj.type == "MESH" and len(obj.data.polygons) > 0
    ]
    bake_mesh_objects = [
        obj for obj in mesh_objects
        if not obj.name.startswith("Static_Pin_Lane_")
    ]
    materials = collect_mesh_materials(bake_mesh_objects)
    with tempfile.TemporaryDirectory(prefix="bowling_hall_pbr_") as temp_dir:
        atlases = bake_pbr_atlases(bake_mesh_objects, materials, temp_dir)
        # Static pins keep their clean ivory/enamel Principled materials.
        apply_gltf_baked_materials(mesh_objects, materials, atlases)

        bpy.ops.object.select_all(action="SELECT")
        bpy.ops.export_scene.gltf(
            filepath=str(GLB_PATH),
            export_format="GLB",
            use_selection=True,
            export_apply=True,
            export_yup=True,
            export_materials="EXPORT",
            export_image_format="AUTO",
        )

    print("Created procedural Blender source:", BLEND_PATH)
    print("Exported Godot PBR environment:", GLB_PATH)
    print("Lanes:", LANE_COUNT, "| playable center lane:", CENTER_LANE + 1)

if __name__ == "__main__":
    main()
