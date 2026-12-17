"""Generate a bowling pin visual model and export it for Godot.

Run with Blender 4.x:
    blender --background --python blender/generate_bowling_pin.py

Outputs:
    assets/models/bowling_pin.blend
    assets/models/bowling_pin.glb

Dimensions are based on the current Godot pin scene, not guessed from a screenshot.
The current physics colliders are intentionally not modified by this script.
"""
from pathlib import Path
import bpy
import math
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[1]
OUTPUT_DIR = ROOT / "assets" / "models"
BLEND_PATH = OUTPUT_DIR / "bowling_pin.blend"
GLB_PATH = OUTPUT_DIR / "bowling_pin.glb"

# Current scene's visual envelope is approximately 0.38 m high and 0.11 m
# across at the base. This profile retains those proportions while replacing
# the overlapping primitive visuals with one continuous lathed surface.
HEIGHT = 0.38
RADIAL_SEGMENTS = 96
PROFILE = [
    (0.000, 0.000),
    (0.025, 0.001),
    (0.041, 0.005),
    (0.051, 0.014),
    (0.055, 0.030),
    (0.056, 0.052),
    (0.054, 0.080),
    (0.050, 0.110),
    (0.045, 0.140),
    (0.038, 0.175),
    (0.032, 0.210),
    (0.028, 0.240),
    (0.027, 0.263),
    (0.029, 0.282),
    (0.033, 0.298),
    (0.037, 0.319),
    (0.039, 0.338),
    (0.037, 0.354),
    (0.030, 0.368),
    (0.018, 0.377),
    (0.000, HEIGHT),
]

# Two narrow red neck bands, with a white gap between them.
RED_BANDS = ((0.292, 0.303), (0.313, 0.324))


def catmull_rom(p0, p1, p2, p3, t):
    t2 = t * t
    t3 = t2 * t
    return tuple(
        0.5 * (
            2.0 * p1[i]
            + (-p0[i] + p2[i]) * t
            + (2.0*p0[i] - 5.0*p1[i] + 4.0*p2[i] - p3[i]) * t2
            + (-p0[i] + 3.0*p1[i] - 3.0*p2[i] + p3[i]) * t3
        )
        for i in range(2)
    )


def smooth_profile(points, steps_per_segment=8):
    result = []
    for i in range(len(points) - 1):
        p0 = points[max(0, i - 1)]
        p1 = points[i]
        p2 = points[i + 1]
        p3 = points[min(len(points) - 1, i + 2)]
        for step in range(steps_per_segment):
            radius, z = catmull_rom(p0, p1, p2, p3, step / steps_per_segment)
            result.append((max(0.0, radius), max(0.0, min(HEIGHT, z))))
    result.append(points[-1])
    return result


def make_material(name, color, roughness):
    material = bpy.data.materials.new(name)
    material.diffuse_color = (*color, 1.0)
    # Build the node graph explicitly. Blender versions may create the
    # Principled node with a localized or version-dependent name.
    nodes = material.node_tree.nodes
    principled = next(
        (node for node in nodes if node.bl_idname == "ShaderNodeBsdfPrincipled"),
        None,
    )
    if principled is None:
        principled = nodes.new("ShaderNodeBsdfPrincipled")

    output = next(
        (node for node in nodes if node.bl_idname == "ShaderNodeOutputMaterial"),
        None,
    )
    if output is None:
        output = nodes.new("ShaderNodeOutputMaterial")

    principled.inputs["Base Color"].default_value = (*color, 1.0)
    principled.inputs["Roughness"].default_value = roughness

    surface_input = output.inputs.get("Surface")
    if surface_input is not None and not surface_input.is_linked:
        material.node_tree.links.new(principled.outputs["BSDF"], surface_input)
    return material


def main():
    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)

    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)

    white = make_material("Pin | warm white", (0.92, 0.91, 0.86), 0.24)
    red = make_material("Pin | signal red", (0.72, 0.015, 0.025), 0.25)

    rings = smooth_profile(PROFILE)
    vertices = []
    faces = []

    for radius, z in rings:
        for side in range(RADIAL_SEGMENTS):
            angle = 2.0 * math.pi * side / RADIAL_SEGMENTS
            vertices.append((
                radius * math.cos(angle),
                radius * math.sin(angle),
                z,
            ))

    for ring_index in range(len(rings) - 1):
        for side in range(RADIAL_SEGMENTS):
            next_side = (side + 1) % RADIAL_SEGMENTS
            a = ring_index * RADIAL_SEGMENTS + side
            b = ring_index * RADIAL_SEGMENTS + next_side
            c = (ring_index + 1) * RADIAL_SEGMENTS + next_side
            d = (ring_index + 1) * RADIAL_SEGMENTS + side
            faces.append((a, b, c, d))

    # Closed bottom and top poles.
    bottom_index = len(vertices)
    vertices.append((0.0, 0.0, 0.0))
    top_index = len(vertices)
    vertices.append((0.0, 0.0, HEIGHT))

    first_ring = 0
    last_ring = len(rings) - 1
    for side in range(RADIAL_SEGMENTS):
        next_side = (side + 1) % RADIAL_SEGMENTS
        faces.append((bottom_index, next_side, side))
        a = last_ring * RADIAL_SEGMENTS + side
        b = last_ring * RADIAL_SEGMENTS + next_side
        faces.append((top_index, a, b))

    mesh = bpy.data.meshes.new("BowlingPin_Mesh")
    mesh.from_pydata(vertices, [], faces)
    mesh.materials.append(white)
    mesh.materials.append(red)
    mesh.update()

    obj = bpy.data.objects.new("BowlingPin_Visual", mesh)
    bpy.context.collection.objects.link(obj)
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)

    for polygon in mesh.polygons:
        polygon.use_smooth = True
        center_z = sum(mesh.vertices[index].co.z for index in polygon.vertices) / len(polygon.vertices)
        polygon.material_index = int(any(low <= center_z <= high for low, high in RED_BANDS))

    # Keep object origin at the bottom center and dimensions in meters.
    obj.location = (0.0, 0.0, 0.0)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)

    # Useful metadata survives in the .blend file.
    obj["design_height_m"] = HEIGHT
    obj["design_max_diameter_m"] = 0.112
    obj["source"] = "Current scenes/bowling/bowling_pin.tscn proportions"

    bpy.ops.wm.save_as_mainfile(filepath=str(BLEND_PATH))

    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.export_scene.gltf(
        filepath=str(GLB_PATH),
        export_format="GLB",
        use_selection=True,
        export_apply=True,
        export_yup=True,
    )
    print(f"Created Blender model: {BLEND_PATH}")
    print(f"Exported Godot model: {GLB_PATH}")


if __name__ == "__main__":
    main()
