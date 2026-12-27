"""Bake the bowling pin materials and export a Godot-ready GLB.

Run from the repository root with Blender 5.3:
    blender --background --python blender/generate_bowling_pin.py

The editable .blend retains the Principled materials. The GLB gets baked
Base Color, Roughness and tangent-space Normal atlases for reliable PBR import.
The visible pin mesh is reshaped to the USBC tenpin dimensional profile. Gameplay collision and physics settings are not changed.
This script is also the CI entry point after editing the source .blend file.
The shared GitHub Actions workflow detects this script by the pushed commit diff.
"""
from pathlib import Path
import math
import tempfile
import bpy
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[1]
ASSETS = ROOT / "assets" / "models"
BLEND_PATH = ASSETS / "bowling_pin.blend"
GLB_PATH = ASSETS / "bowling_pin.glb"

MATERIAL_SETTINGS = {
    "Pin | warm white": {"roughness": 0.18, "coat_weight": 0.28},
    "Pin | signal red": {"roughness": 0.16, "coat_weight": 0.28},
}


def principled(material):
    if not material.use_nodes:
        material.use_nodes = True
    return next(
        (node for node in material.node_tree.nodes
         if node.bl_idname == "ShaderNodeBsdfPrincipled"),
        None,
    )


def set_input(shader, names, value):
    for name in names:
        socket = shader.inputs.get(name)
        if socket is not None:
            socket.default_value = value
            return
    raise RuntimeError("Missing Principled BSDF input: " + ", ".join(names))


def configure_materials():
    materials = {}
    for name, settings in MATERIAL_SETTINGS.items():
        material = bpy.data.materials.get(name)
        if material is None:
            raise RuntimeError("Missing material: " + name)
        shader = principled(material)
        if shader is None:
            raise RuntimeError("No Principled BSDF in material: " + name)
        set_input(shader, ("Metallic",), 0.0)
        set_input(shader, ("Roughness",), settings["roughness"])
        set_input(shader, ("Coat Weight", "Clearcoat"), settings["coat_weight"])
        set_input(shader, ("Coat Roughness", "Clearcoat Roughness"), 0.08)
        materials[name] = material
    return list(materials.values())


def find_mesh_objects(materials):
    names = {material.name for material in materials}
    objects = [
        obj for obj in bpy.context.scene.objects
        if obj.type == "MESH" and len(obj.data.polygons) > 0
        and any(slot.material and slot.material.name in names for slot in obj.material_slots)
    ]
    if not objects:
        raise RuntimeError("No pin mesh found using the expected pin materials.")
    used = {
        slot.material.name
        for obj in objects for slot in obj.material_slots
        if slot.material is not None
    }
    missing = names - used
    if missing:
        raise RuntimeError("Pin mesh is missing material slots: " + ", ".join(sorted(missing)))
    return objects


def select_meshes(objects):
    if bpy.context.object and bpy.context.object.mode != "OBJECT":
        bpy.ops.object.mode_set(mode="OBJECT")
    bpy.ops.object.select_all(action="DESELECT")
    for obj in objects:
        obj.select_set(True)
    bpy.context.view_layer.objects.active = objects[0]


def prepare_uv_atlas(objects):
    for obj in objects:
        if obj.data.users > 1:
            obj.data = obj.data.copy()
        for layer in list(obj.data.uv_layers):
            obj.data.uv_layers.remove(layer)
        obj.data.uv_layers.new(name="UVMap")

    select_meshes(objects)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(island_margin=0.001)
    bpy.ops.uv.pack_islands(rotate=True, margin=0.004)
    bpy.ops.object.mode_set(mode="OBJECT")
    select_meshes(objects)


def new_image(name, size, colorspace):
    image = bpy.data.images.new(name, width=size, height=size, alpha=True, float_buffer=False)
    image.colorspace_settings.name = colorspace
    image.alpha_mode = "STRAIGHT"
    return image


def set_image_targets(materials, image, label):
    targets = {}
    for material in materials:
        nodes = material.node_tree.nodes
        for node in nodes:
            node.select = False
        target = nodes.new("ShaderNodeTexImage")
        target.name = "Bake Target | " + label
        target.label = "BAKE TARGET | " + label
        target.image = image
        target.select = True
        nodes.active = target
        targets[material.name] = target
    return targets


def activate_targets(materials, targets):
    for material in materials:
        nodes = material.node_tree.nodes
        for node in nodes:
            node.select = False
        targets[material.name].select = True
        nodes.active = targets[material.name]


def save_pack(image, path):
    image.filepath_raw = str(path)
    image.file_format = "PNG"
    image.save()
    image.pack()


def bake_roughness(materials, targets):
    activate_targets(materials, targets)
    temporary_nodes = []
    surface_links = []
    try:
        for material in materials:
            tree = material.node_tree
            shader = principled(material)
            output = next(
                (node for node in tree.nodes
                 if node.bl_idname == "ShaderNodeOutputMaterial" and node.is_active_output),
                None,
            )
            if output is None:
                output = next(
                    (node for node in tree.nodes if node.bl_idname == "ShaderNodeOutputMaterial"),
                    None,
                )
            if shader is None or output is None:
                raise RuntimeError("Missing Principled/Output node in " + material.name)

            surface = output.inputs["Surface"]
            for link in list(surface.links):
                surface_links.append((tree, link.from_socket, surface))
                tree.links.remove(link)

            emission = tree.nodes.new("ShaderNodeEmission")
            emission.name = "Temporary Roughness Bake Output"
            emission.inputs["Strength"].default_value = 1.0
            rough = shader.inputs["Roughness"]
            if rough.is_linked:
                tree.links.new(rough.links[0].from_socket, emission.inputs["Color"])
            else:
                value = rough.default_value
                emission.inputs["Color"].default_value = (value, value, value, 1.0)
            tree.links.new(emission.outputs["Emission"], surface)
            temporary_nodes.append((tree, emission))

        scene = bpy.context.scene
        scene.render.bake.use_pass_color = True
        scene.render.bake.use_pass_direct = False
        scene.render.bake.use_pass_indirect = False
        bpy.ops.object.bake(
            type="EMIT", margin=16, margin_type="EXTEND",
            use_clear=True, target="IMAGE_TEXTURES",
        )
    finally:
        for tree, emission in temporary_nodes:
            for link in list(emission.outputs["Emission"].links):
                tree.links.remove(link)
            tree.nodes.remove(emission)
        for tree, source, target in surface_links:
            tree.links.new(source, target)


def bake_atlases(objects, materials, temp_dir):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    scene.cycles.samples = 16
    scene.render.bake.margin = 16
    scene.render.bake.margin_type = "EXTEND"
    prepare_uv_atlas(objects)

    color = new_image("BowlingPin_BaseColor", 2048, "sRGB")
    rough = new_image("BowlingPin_Roughness", 1024, "Non-Color")
    normal = new_image("BowlingPin_Normal", 2048, "Non-Color")

    color_targets = set_image_targets(materials, color, "Base Color")
    activate_targets(materials, color_targets)
    scene.render.bake.use_pass_color = True
    scene.render.bake.use_pass_direct = False
    scene.render.bake.use_pass_indirect = False
    bpy.ops.object.bake(
        type="DIFFUSE", pass_filter={"COLOR"}, margin=16,
        margin_type="EXTEND", use_clear=True, target="IMAGE_TEXTURES",
    )
    save_pack(color, Path(temp_dir) / "BowlingPin_BaseColor.png")

    rough_targets = set_image_targets(materials, rough, "Roughness")
    bake_roughness(materials, rough_targets)
    save_pack(rough, Path(temp_dir) / "BowlingPin_Roughness.png")

    normal_targets = set_image_targets(materials, normal, "Normal")
    activate_targets(materials, normal_targets)
    bpy.ops.object.bake(
        type="NORMAL", normal_space="TANGENT", margin=16,
        margin_type="EXTEND", use_clear=True, target="IMAGE_TEXTURES",
    )
    save_pack(normal, Path(temp_dir) / "BowlingPin_Normal.png")
    print("Baked pin PBR atlases: 2048px color, 1024px roughness, 2048px tangent normals")
    return {"color": color, "rough": rough, "normal": normal}


def make_export_material(source, atlases):
    material = source.copy()
    material.name = source.name + " | Godot Baked"
    tree = material.node_tree
    nodes = tree.nodes
    shader = principled(material)
    output = next(
        (node for node in nodes
         if node.bl_idname == "ShaderNodeOutputMaterial" and node.is_active_output),
        None,
    )
    if output is None:
        output = next((node for node in nodes if node.bl_idname == "ShaderNodeOutputMaterial"), None)
    if shader is None or output is None:
        raise RuntimeError("Cannot prepare export material: " + source.name)

    for node in list(nodes):
        if node not in (shader, output):
            nodes.remove(node)
    for name in ("Base Color", "Roughness", "Normal"):
        socket = shader.inputs[name]
        for link in list(socket.links):
            tree.links.remove(link)
    for link in list(output.inputs["Surface"].links):
        tree.links.remove(link)
    tree.links.new(shader.outputs["BSDF"], output.inputs["Surface"])

    uv = nodes.new("ShaderNodeUVMap")
    uv.uv_map = "UVMap"
    uv.label = "Baked UV Atlas"

    def texture(name, image):
        node = nodes.new("ShaderNodeTexImage")
        node.name = name
        node.label = name
        node.image = image
        node.interpolation = "Linear"
        node.extension = "EXTEND"
        tree.links.new(uv.outputs["UV"], node.inputs["Vector"])
        return node

    color = texture("Baked Base Color", atlases["color"])
    rough = texture("Baked Roughness", atlases["rough"])
    normal = texture("Baked Tangent Normal", atlases["normal"])
    normal_map = nodes.new("ShaderNodeNormalMap")
    normal_map.space = "TANGENT"
    normal_map.inputs["Strength"].default_value = 1.0
    tree.links.new(color.outputs["Color"], shader.inputs["Base Color"])
    tree.links.new(rough.outputs["Color"], shader.inputs["Roughness"])
    tree.links.new(normal.outputs["Color"], normal_map.inputs["Color"])
    tree.links.new(normal_map.outputs["Normal"], shader.inputs["Normal"])
    return material


def export_glb(objects, materials, atlases):
    replacements = {mat.name: make_export_material(mat, atlases) for mat in materials}
    for obj in objects:
        for index, material in enumerate(obj.data.materials):
            if material is not None and material.name in replacements:
                obj.data.materials[index] = replacements[material.name]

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



# USBC tenpin profile. Heights are measured upward from the flat base.
# Diameters are the target dimensions in the current USBC Equipment Specifications.
USBC_PIN_PROFILE_VERSION = 4
USBC_PIN_HEIGHT_M = 15.0 * 0.0254
USBC_CAP_START_HEIGHT_IN = 13.5
USBC_CAP_TOP_RADIUS_M = 0.0025
# A small flat cap gives the live mesh the same rounded, non-pointed crown.
PIN_RADIAL_SEGMENTS = 192
PIN_VERTICAL_STEP_M = 0.001
PIN_RED_BANDS_M = (
    (0.2925, 0.3045),
    (0.3145, 0.3250),
)
USBC_PIN_STATIONS_IN = (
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


def monotone_profile_slopes(profile):
    """Return shape-preserving cubic Hermite slopes for a sampled radius profile."""
    if len(profile) < 2:
        raise RuntimeError("A pin profile needs at least two vertical samples.")

    intervals = [profile[i + 1][0] - profile[i][0] for i in range(len(profile) - 1)]
    if any(interval <= 0.0 for interval in intervals):
        raise RuntimeError("Pin profile heights must be strictly increasing.")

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
        h_previous = intervals[index - 1]
        h_following = intervals[index]
        weight_a = 2.0 * h_following + h_previous
        weight_b = h_following + 2.0 * h_previous
        slopes[index] = (weight_a + weight_b) / (
            weight_a / previous + weight_b / following
        )
    return slopes


def evaluate_pin_profile(profile, height, slopes=None):
    """Evaluate a monotone cubic profile without overshooting its measured stations."""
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

    if slopes is None:
        slopes = monotone_profile_slopes(profile)
    x0, y0 = profile[low]
    x1, y1 = profile[high]
    interval = x1 - x0
    t = (height - x0) / interval
    t2 = t * t
    t3 = t2 * t
    value = (
        (2.0 * t3 - 3.0 * t2 + 1.0) * y0
        + (t3 - 2.0 * t2 + t) * interval * slopes[low]
        + (-2.0 * t3 + 3.0 * t2) * y1
        + (t3 - t2) * interval * slopes[high]
    )
    return max(0.0, value)


def evaluate_usbc_pin_radius(profile, slopes, height):
    """Evaluate the measured body profile and a smooth ellipsoidal crown."""
    cap_start_height = USBC_CAP_START_HEIGHT_IN * 0.0254
    cap_start_radius = profile[-1][1]

    if height <= cap_start_height:
        return evaluate_pin_profile(profile, height, slopes)

    cap_height = USBC_PIN_HEIGHT_M - cap_start_height
    t = min(max((height - cap_start_height) / cap_height, 0.0), 1.0)
    return math.sqrt(
        cap_start_radius * cap_start_radius * (1.0 - t * t)
        + USBC_CAP_TOP_RADIUS_M * USBC_CAP_TOP_RADIUS_M * (t * t)
    )


def build_procedural_pin_mesh(existing_objects, materials):
    """Replace the old pin topology with a clean, evenly sampled lathed surface."""
    scene = bpy.context.scene
    if int(scene.get("usbc_pin_profile_version", 0)) >= USBC_PIN_PROFILE_VERSION:
        print("Procedural USBC pin mesh already exists; skipping rebuild.")
        return find_mesh_objects(materials)

    target_profile = [
        (height_in * 0.0254, diameter_in * 0.5 * 0.0254)
        for height_in, diameter_in in USBC_PIN_STATIONS_IN
    ]
    target_slopes = monotone_profile_slopes(target_profile)
    # A horizontal tangent at the start of the crown avoids a visible shoulder.
    target_slopes[-1] = 0.0

    cap_start_height = USBC_CAP_START_HEIGHT_IN * 0.0254
    sample_count = int(math.floor(USBC_PIN_HEIGHT_M / PIN_VERTICAL_STEP_M))
    heights = [
        index * PIN_VERTICAL_STEP_M
        for index in range(sample_count + 1)
        if index * PIN_VERTICAL_STEP_M < USBC_PIN_HEIGHT_M
    ]
    heights.extend((cap_start_height, USBC_PIN_HEIGHT_M))
    heights = sorted(set(round(value, 7) for value in heights if value <= USBC_PIN_HEIGHT_M))

    vertices = []
    faces = []
    material_indices = []
    smooth_flags = []
    ring_starts = []

    # Bottom center vertex for a real flat underside.
    vertices.append((0.0, 0.0, 0.0))
    bottom_center_index = 0

    for height in heights:
        radius = evaluate_usbc_pin_radius(target_profile, target_slopes, height)
        ring_starts.append(len(vertices))
        for segment in range(PIN_RADIAL_SEGMENTS + 1):
            angle = (2.0 * math.pi * segment) / PIN_RADIAL_SEGMENTS
            vertices.append((
                radius * math.cos(angle),
                radius * math.sin(angle),
                height,
            ))

    def material_for_height(height):
        for band_start, band_end in PIN_RED_BANDS_M:
            if band_start <= height <= band_end:
                return 1
        return 0

    # Flat base disk, wound downward so its normal points out of the pin.
    first_ring = ring_starts[0]
    for segment in range(PIN_RADIAL_SEGMENTS):
        faces.append((
            bottom_center_index,
            first_ring + segment + 1,
            first_ring + segment,
        ))
        material_indices.append(0)
        smooth_flags.append(False)

    # Body and crown. Every ring has the same angular resolution and even spacing.
    for ring_index in range(len(ring_starts) - 1):
        lower_start = ring_starts[ring_index]
        upper_start = ring_starts[ring_index + 1]
        lower_height = heights[ring_index]
        upper_height = heights[ring_index + 1]
        band_material = material_for_height((lower_height + upper_height) * 0.5)

        for segment in range(PIN_RADIAL_SEGMENTS):
            faces.append((
                lower_start + segment,
                lower_start + segment + 1,
                upper_start + segment + 1,
                upper_start + segment,
            ))
            material_indices.append(band_material)
            smooth_flags.append(True)

    # Tiny flat disk on the rounded crown: avoid a sharp needle point.
    top_center_index = len(vertices)
    vertices.append((0.0, 0.0, USBC_PIN_HEIGHT_M))
    last_ring = ring_starts[-1]
    for segment in range(PIN_RADIAL_SEGMENTS):
        faces.append((
            last_ring + segment,
            last_ring + ((segment + 1) % PIN_RADIAL_SEGMENTS),
            top_center_index,
        ))
        material_indices.append(0)
        smooth_flags.append(False)

    # Remove the old white body and the old separate red-band meshes.
    for old_object in existing_objects:
        bpy.data.objects.remove(old_object, do_unlink=True)

    mesh = bpy.data.meshes.new("BowlingPin_Mesh")
    mesh.from_pydata(vertices, [], faces)
    mesh.materials.append(materials[0])
    mesh.materials.append(materials[1])
    mesh.update(calc_edges=True)

    for polygon, material_index, use_smooth in zip(
        mesh.polygons, material_indices, smooth_flags
    ):
        polygon.material_index = material_index
        polygon.use_smooth = use_smooth

    pin_object = bpy.data.objects.new("BowlingPin_Visual", mesh)
    scene.collection.objects.link(pin_object)
    pin_object.location = (0.0, 0.0, 0.0)
    pin_object.rotation_euler = (0.0, 0.0, 0.0)
    pin_object.scale = (1.0, 1.0, 1.0)

    scene["usbc_pin_profile_version"] = USBC_PIN_PROFILE_VERSION
    bpy.context.view_layer.update()

    print(
        "Created procedural USBC bowling pin: {:,} vertices, {:,} polygons, "
        "{:d} radial segments.".format(
            len(mesh.vertices), len(mesh.polygons), PIN_RADIAL_SEGMENTS
        )
    )
    return [pin_object]


def apply_smooth_shading(objects):
    """Use interpolated vertex normals without changing the visible mesh geometry."""
    polygon_count = 0
    for obj in objects:
        for polygon in obj.data.polygons:
            polygon.use_smooth = True
            polygon_count += 1
        obj.data.update()
    print("Enabled smooth shading on {:,} pin polygons.".format(polygon_count))


def main():
    if not BLEND_PATH.exists():
        raise FileNotFoundError("Pin source file not found: " + str(BLEND_PATH))
    ASSETS.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.open_mainfile(filepath=str(BLEND_PATH))

    materials = configure_materials()
    objects = find_mesh_objects(materials)
    objects = build_procedural_pin_mesh(objects, materials)
    apply_smooth_shading(objects)
    print("Using live bowling pin profile version:", USBC_PIN_PROFILE_VERSION)

    # Save the editable source before adding temporary bake targets and export copies.
    bpy.ops.wm.save_as_mainfile(filepath=str(BLEND_PATH))

    with tempfile.TemporaryDirectory(prefix="bowling_pin_pbr_") as temp_dir:
        atlases = bake_atlases(objects, materials, temp_dir)
        export_glb(objects, materials, atlases)

    print("Created editable Blender pin source:", BLEND_PATH)
    print("Exported Godot PBR pin model:", GLB_PATH)
    print("Mesh objects:", len(objects), "| source materials:", len(materials))


if __name__ == "__main__":
    main()
