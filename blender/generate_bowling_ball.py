"""Generate an editable bowling ball model and export it for Godot 4.8.

Run from the repository root:
    blender --background --python blender/generate_bowling_ball.py

Outputs:
    assets/models/bowling_ball.blend
    assets/models/bowling_ball.glb

The visual mesh matches the current Godot sphere collider radius (0.108 m).
Finger holes are visual geometry only; keep the existing SphereShape3D collider.
"""
from pathlib import Path
import math
import bpy
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[1]
OUTPUT_DIR = ROOT / "assets" / "models"
BLEND_PATH = OUTPUT_DIR / "bowling_ball.blend"
GLB_PATH = OUTPUT_DIR / "bowling_ball.glb"

# Read directly from scenes/bowling/bowling_ball.tscn:
# SphereShape3D.radius = 0.108 m; SphereMesh.radius = 0.108 m.
BALL_RADIUS = 0.108
BALL_DIAMETER = BALL_RADIUS * 2.0
SPHERE_SEGMENTS = 128
SPHERE_RINGS = 96

# Realistic recessed finger holes. Dimensions are design estimates, kept
# editable here; they do not alter the Godot physics collider.
FINGER_HOLE_RADIUS = 0.0105
THUMB_HOLE_RADIUS = 0.0120
HOLE_DEPTH = 0.042
HOLE_POLAR_ANGLE = math.radians(27.0)
HOLE_AZIMUTHS = (0.0, 120.0, 240.0)
CUTTER_OVERLAP = 0.002
EDGE_BEVEL = 0.0012


def make_ball_material():
    material = bpy.data.materials.new("Ball | deep cobalt blue")
    material.diffuse_color = (0.012, 0.055, 0.62, 1.0)
    material.use_nodes = True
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
    principled.inputs["Base Color"].default_value = (0.012, 0.055, 0.62, 1.0)
    principled.inputs["Metallic"].default_value = 0.12
    principled.inputs["Roughness"].default_value = 0.16
    principled.inputs["Coat Weight"].default_value = 0.32
    principled.inputs["Coat Roughness"].default_value = 0.12
    surface = output.inputs.get("Surface")
    if surface is not None and not surface.is_linked:
        material.node_tree.links.new(principled.outputs["BSDF"], surface)
    return material


def make_hole_direction(polar_angle, azimuth_degrees):
    azimuth = math.radians(azimuth_degrees)
    return Vector((
        math.sin(polar_angle) * math.cos(azimuth),
        math.sin(polar_angle) * math.sin(azimuth),
        math.cos(polar_angle),
    )).normalized()


def create_hole_cutter(name, direction, radius):
    # Cylinder local Z points outward along the radial direction. Its outer
    # cap slightly crosses the sphere surface to guarantee a clean boolean.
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


def main():
    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)

    bpy.ops.object.select_all(action="SELECT")
    bpy.ops.object.delete(use_global=False)

    bpy.ops.mesh.primitive_uv_sphere_add(
        segments=SPHERE_SEGMENTS,
        ring_count=SPHERE_RINGS,
        radius=BALL_RADIUS,
        location=(0.0, 0.0, 0.0),
    )
    ball = bpy.context.object
    ball.name = "BowlingBall_Visual"
    ball.data.name = "BowlingBall_Mesh"
    ball.data.materials.append(make_ball_material())

    # Smooth shading before booleans; normals are recalculated afterwards.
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

    # A tiny bevel softens the machined hole lips without changing the
    # overall ball diameter in any meaningful way.
    bevel = ball.modifiers.new(name="Soft hole rims", type="BEVEL")
    bevel.width = EDGE_BEVEL
    bevel.segments = 3
    bevel.limit_method = "ANGLE"
    bevel.angle_limit = math.radians(35.0)
    bpy.context.view_layer.objects.active = ball
    bpy.ops.object.modifier_apply(modifier=bevel.name)

    # Recalculate normals for the boolean result.
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.mesh.normals_make_consistent(inside=False)
    bpy.ops.object.mode_set(mode="OBJECT")

    ball.location = (0.0, 0.0, 0.0)
    ball["design_diameter_m"] = BALL_DIAMETER
    ball["design_radius_m"] = BALL_RADIUS
    ball["finger_hole_depth_m"] = HOLE_DEPTH
    ball["source"] = "scenes/bowling/bowling_ball.tscn SphereMesh/SphereShape3D"
    ball["physics_note"] = "Visual holes only; retain the Godot sphere collider."

    # Set a useful studio view when the .blend file is opened interactively.
    for area in bpy.context.screen.areas:
        if area.type == "VIEW_3D":
            area.spaces.active.region_3d.view_distance = 0.42
            area.spaces.active.region_3d.view_location = (0.0, 0.0, 0.0)

    bpy.ops.wm.save_as_mainfile(filepath=str(BLEND_PATH))

    bpy.ops.object.select_all(action="DESELECT")
    ball.select_set(True)
    bpy.context.view_layer.objects.active = ball
    bpy.ops.export_scene.gltf(
        filepath=str(GLB_PATH),
        export_format="GLB",
        use_selection=True,
        export_apply=True,
        export_yup=True,
    )
    print("Created Blender model: %s" % BLEND_PATH)
    print("Exported Godot model: %s" % GLB_PATH)
    print("Ball diameter: %.3f m" % BALL_DIAMETER)


if __name__ == "__main__":
    main()
