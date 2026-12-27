"""Apply review-only edits to the generated bowling hall .blend.

This script deliberately does not bake textures, export GLB, or update the
repository's live Godot asset. It creates assets/models/bowling_hall_review.blend.
Run with Blender 5.3 after generate_bowling_hall.py in BLEND-ONLY mode.
"""
from pathlib import Path
import bpy

ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "assets" / "models"
SOURCE_BLEND = OUT / "bowling_hall.blend"
REVIEW_BLEND = OUT / "bowling_hall_review.blend"

ROOM_EXTENSION = 5.0
BALL_RACK_SHIFT = 2.8
LOUNGE_SHIFT = 4.5


def stretch_y_and_shift(obj, extra_length):
    """Extend an axis-aligned room surface toward +Y, keeping its rear edge fixed."""
    old_length = obj.dimensions.y
    if old_length <= 1e-6:
        return
    obj.scale.y *= (old_length + extra_length) / old_length
    obj.location.y += extra_length * 0.5


def shift_named_objects(prefixes, offset_y):
    moved = 0
    for obj in bpy.data.objects:
        if any(obj.name.startswith(prefix) for prefix in prefixes):
            obj.location.y += offset_y
            moved += 1
    return moved


def duplicate_last_row(prefix, offsets):
    """Continue repeated wall details using the last existing row on each side."""
    sources = [obj for obj in bpy.data.objects if obj.name.startswith(prefix)]
    if prefix == "Classic_Wainscot_Inset":
        sources = [obj for obj in sources if not obj.name.startswith("Classic_Wainscot_Inset_Trim")]
    if not sources:
        return 0

    max_y = max(obj.location.y for obj in sources)
    last_row = [obj for obj in sources if abs(obj.location.y - max_y) < 0.015]
    created = 0
    for offset in offsets:
        for source in last_row:
            duplicate = source.copy()
            if source.data is not None:
                duplicate.data = source.data.copy()
            duplicate.location = source.location.copy()
            duplicate.location.y += offset
            duplicate.name = source.name + "_ReviewExtension"
            bpy.context.collection.objects.link(duplicate)
            created += 1
    return created


def duplicate_row_at_y(prefix, source_y, offsets):
    """Copy a complete decorative row, preserving each object's mesh and materials."""
    sources = [
        obj for obj in bpy.data.objects
        if obj.name.startswith(prefix) and abs(obj.location.y - source_y) < 0.025
    ]
    created = 0
    for offset in offsets:
        for source in sources:
            duplicate = source.copy()
            if source.data is not None:
                duplicate.data = source.data.copy()
            duplicate.location = source.location.copy()
            duplicate.location.y += offset
            duplicate.name = source.name + "_ReviewExtension"
            bpy.context.collection.objects.link(duplicate)
            created += 1
    return created


def set_stucco_material(name, color_a, color_b, roughness=0.90):
    """Build subtle hand-trowelled plaster with soft tonal drift and tactile grain."""
    mat = bpy.data.materials.get(name)
    if mat is None:
        print("Review material not found, skipped:", name)
        return

    mat.diffuse_color = (*color_a, 1.0)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    nodes.clear()

    tex = nodes.new("ShaderNodeTexCoord")
    tex.location = (-900, 80)

    macro = nodes.new("ShaderNodeTexNoise")
    macro.location = (-680, 220)
    macro.inputs["Scale"].default_value = 24.0
    macro.inputs["Detail"].default_value = 4.0
    macro.inputs["Roughness"].default_value = 0.72
    links.new(tex.outputs["Generated"], macro.inputs["Vector"])

    tones = nodes.new("ShaderNodeValToRGB")
    tones.location = (-430, 250)
    tones.color_ramp.elements[0].position = 0.22
    tones.color_ramp.elements[0].color = (*color_a, 1.0)
    tones.color_ramp.elements[1].position = 0.78
    tones.color_ramp.elements[1].color = (*color_b, 1.0)
    links.new(macro.outputs["Fac"], tones.inputs["Fac"])

    fine = nodes.new("ShaderNodeTexNoise")
    fine.location = (-650, -100)
    fine.inputs["Scale"].default_value = 145.0
    fine.inputs["Detail"].default_value = 2.5
    fine.inputs["Roughness"].default_value = 0.68
    links.new(tex.outputs["Generated"], fine.inputs["Vector"])

    bump = nodes.new("ShaderNodeBump")
    bump.location = (-180, -70)
    bump.inputs["Strength"].default_value = 0.24
    bump.inputs["Distance"].default_value = 0.014
    links.new(fine.outputs["Fac"], bump.inputs["Height"])

    rough = nodes.new("ShaderNodeMapRange")
    rough.location = (-420, -180)
    rough.inputs["From Min"].default_value = 0.0
    rough.inputs["From Max"].default_value = 1.0
    rough.inputs["To Min"].default_value = roughness - 0.06
    rough.inputs["To Max"].default_value = min(0.98, roughness + 0.04)
    links.new(macro.outputs["Fac"], rough.inputs["Value"])

    shader = nodes.new("ShaderNodeBsdfPrincipled")
    shader.location = (80, 120)
    shader.inputs["Roughness"].default_value = roughness
    shader.inputs["Metallic"].default_value = 0.0
    specular_socket = shader.inputs.get("Specular IOR Level")
    if specular_socket is not None:
        specular_socket.default_value = 0.22
    links.new(tones.outputs["Color"], shader.inputs["Base Color"])
    links.new(rough.outputs["Result"], shader.inputs["Roughness"])
    links.new(bump.outputs["Normal"], shader.inputs["Normal"])

    output = nodes.new("ShaderNodeOutputMaterial")
    output.location = (380, 120)
    links.new(shader.outputs["BSDF"], output.inputs["Surface"])


def set_acoustic_wood_material(name):
    """Create restrained dark-walnut acoustic wood with visible elongated grain."""
    mat = bpy.data.materials.get(name)
    if mat is None:
        print("Review material not found, skipped:", name)
        return

    mat.diffuse_color = (0.047, 0.024, 0.013, 1.0)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    nodes.clear()

    tex = nodes.new("ShaderNodeTexCoord")
    tex.location = (-900, 80)
    mapping = nodes.new("ShaderNodeMapping")
    mapping.location = (-700, 80)
    mapping.inputs["Scale"].default_value = (2.2, 0.12, 1.0)
    links.new(tex.outputs["Generated"], mapping.inputs["Vector"])

    grain = nodes.new("ShaderNodeTexNoise")
    grain.location = (-470, 180)
    grain.inputs["Scale"].default_value = 7.0
    grain.inputs["Detail"].default_value = 3.0
    grain.inputs["Roughness"].default_value = 0.62
    grain.inputs["Distortion"].default_value = 0.18
    links.new(mapping.outputs["Vector"], grain.inputs["Vector"])

    ramp = nodes.new("ShaderNodeValToRGB")
    ramp.location = (-220, 200)
    ramp.color_ramp.elements[0].position = 0.20
    ramp.color_ramp.elements[0].color = (0.020, 0.009, 0.005, 1.0)
    middle = ramp.color_ramp.elements.new(0.52)
    middle.color = (0.046, 0.022, 0.011, 1.0)
    ramp.color_ramp.elements[1].position = 0.82
    ramp.color_ramp.elements[1].color = (0.082, 0.043, 0.022, 1.0)
    links.new(grain.outputs["Fac"], ramp.inputs["Fac"])

    fine = nodes.new("ShaderNodeTexNoise")
    fine.location = (-460, -130)
    fine.inputs["Scale"].default_value = 125.0
    fine.inputs["Detail"].default_value = 2.0
    links.new(mapping.outputs["Vector"], fine.inputs["Vector"])

    bump = nodes.new("ShaderNodeBump")
    bump.location = (-160, -90)
    bump.inputs["Strength"].default_value = 0.14
    bump.inputs["Distance"].default_value = 0.006
    links.new(fine.outputs["Fac"], bump.inputs["Height"])

    shader = nodes.new("ShaderNodeBsdfPrincipled")
    shader.location = (100, 100)
    shader.inputs["Roughness"].default_value = 0.72
    shader.inputs["Metallic"].default_value = 0.0
    links.new(ramp.outputs["Color"], shader.inputs["Base Color"])
    links.new(bump.outputs["Normal"], shader.inputs["Normal"])

    output = nodes.new("ShaderNodeOutputMaterial")
    output.location = (400, 100)
    links.new(shader.outputs["BSDF"], output.inputs["Surface"])


def add_ceiling_panel_seams():
    """Add fine recessed joints that break the ceiling into large acoustic panels."""
    if any(obj.name.startswith("Review_Ceiling_Seam") for obj in bpy.data.objects):
        return

    room_left = bpy.data.objects.get("Hall_Ceiling")
    if room_left is None:
        return
    width = room_left.dimensions.x
    length = room_left.dimensions.y
    left = room_left.location.x - width * 0.5 + 0.18
    back = room_left.location.y - length * 0.5 + 0.18
    count_x = 13
    pitch_x = (width - 0.36) / count_x
    seam_mat = bpy.data.materials.get("Structure | textured charcoal powder coat")

    # Narrow longitudinal seams between broad walnut acoustic panels.
    for index in range(1, count_x):
        x = left + index * pitch_x
        bpy.ops.mesh.primitive_cube_add(size=1, location=(x, room_left.location.y, 5.039))
        seam = bpy.context.object
        seam.name = "Review_Ceiling_Seam_Long_%02d" % index
        seam.dimensions = (0.018, length - 0.36, 0.009)
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
        if seam_mat is not None:
            seam.data.materials.append(seam_mat)

    # Short cross joints every three metres create separate serviceable panels.
    panel_depth = 3.0
    joint_count = max(1, int((length - 0.36) / panel_depth))
    for index in range(1, joint_count):
        y = back + index * panel_depth
        bpy.ops.mesh.primitive_cube_add(size=1, location=(room_left.location.x, y, 5.039))
        seam = bpy.context.object
        seam.name = "Review_Ceiling_Seam_Cross_%02d" % index
        seam.dimensions = (width - 0.36, 0.018, 0.009)
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
        if seam_mat is not None:
            seam.data.materials.append(seam_mat)


def main():
    if not SOURCE_BLEND.exists():
        raise FileNotFoundError("Generated source .blend is missing: " + str(SOURCE_BLEND))

    # Lengthen the architectural shell and continuous approach floor by five metres.
    for name in (
        "Hall_Floor",
        "Hall_Ceiling",
        "Left_Wall",
        "Right_Wall",
        "Approach_Floor",
        "Classic_Wainscot_Backboard",
        "Classic_Wainscot_Long_Rail",
    ):
        obj = bpy.data.objects.get(name)
        if obj is not None:
            stretch_y_and_shift(obj, ROOM_EXTENSION)
    # Repeated objects can have Blender suffixes (.001, .002, ...).
    for obj in bpy.data.objects:
        if obj.name.startswith("Classic_Wainscot_Backboard") or obj.name.startswith("Classic_Wainscot_Long_Rail"):
            if obj.name not in ("Classic_Wainscot_Backboard", "Classic_Wainscot_Long_Rail"):
                stretch_y_and_shift(obj, ROOM_EXTENSION)

    # Move the front wall and its club signboard as one assembly.
    shift_named_objects(("Front_Wall", "Lounge_Back_Wall_"), ROOM_EXTENSION)
    # Keep side-wall joinery continuous into the new lounge section.
    duplicate_last_row("Classic_Wainscot_Stile", (1.62, 3.24, 4.86))
    duplicate_last_row("Classic_Wainscot_Inset", (1.62, 3.24, 4.86))
    duplicate_last_row("Classic_Wainscot_Inset_Trim", (1.62, 3.24, 4.86))
    # Continue the warm wall lighting and the pendant row over the expanded lounge.
    duplicate_row_at_y("Classic_Wall_Sconce_", 17.0, (3.2, 4.8))
    duplicate_row_at_y("Classic_Pendant_", 13.8, (5.4,))

    # Move the return stations away from the lane approaches, then move seating
    # farther into the enlarged lounge so a clear circulation area remains.
    rack_count = shift_named_objects(
        ("BallRack_", "BallReturn_", "BowlingBall_On_Return_", "Ball_FingerHole"),
        BALL_RACK_SHIFT,
    )
    lounge_count = shift_named_objects(("Lounge_Sofa_", "Lounge_Table_"), LOUNGE_SHIFT)

    # Replace coarse, mottled procedural finishes with restrained retro-club materials.
    set_stucco_material(
        "Walls | heritage forest green",
        (0.030, 0.075, 0.049),
        (0.048, 0.112, 0.075),
        0.90,
    )
    set_stucco_material(
        "Back wall | deep oxblood plaster",
        (0.145, 0.024, 0.033),
        (0.205, 0.043, 0.052),
        0.91,
    )
    set_stucco_material(
        "Walls | warm fine plaster",
        (0.405, 0.365, 0.305),
        (0.485, 0.445, 0.375),
        0.91,
    )
    set_acoustic_wood_material("Ceiling | stained walnut acoustic panels")
    add_ceiling_panel_seams()

    bpy.ops.object.select_all(action="DESELECT")
    bpy.context.view_layer.update()
    bpy.ops.wm.save_as_mainfile(filepath=str(REVIEW_BLEND))

    print("REVIEW-ONLY BLEND saved:", REVIEW_BLEND)
    print("Room extension:", ROOM_EXTENSION, "m")
    print("Moved ball-return objects:", rack_count)
    print("Moved lounge objects:", lounge_count)
    print("No PBR bake was run.")
    print("No GLB was exported or replaced.")


if __name__ == "__main__":
    main()
