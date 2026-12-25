"""Bake the bowling pin materials and export a Godot-ready GLB.

Run from the repository root with Blender 5.3:
    blender --background --python blender/generate_bowling_pin.py

The editable .blend retains the Principled materials. The GLB gets baked
Base Color, Roughness and tangent-space Normal atlases for reliable PBR import.
The pin mesh, proportions, transforms and gameplay collision are not changed.
This script is also the CI entry point after editing the source .blend file.
The shared GitHub Actions workflow detects this script by the pushed commit diff.
"""
from pathlib import Path
import tempfile
import bpy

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


def main():
    if not BLEND_PATH.exists():
        raise FileNotFoundError("Pin source file not found: " + str(BLEND_PATH))
    ASSETS.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.open_mainfile(filepath=str(BLEND_PATH))

    materials = configure_materials()
    objects = find_mesh_objects(materials)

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
