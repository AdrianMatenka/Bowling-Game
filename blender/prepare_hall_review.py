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


def set_matte_material(name, color, roughness, specular=0.25):
    """Replace coarse procedural wall/ceiling noise with a clean matte finish."""
    mat = bpy.data.materials.get(name)
    if mat is None:
        print("Review material not found, skipped:", name)
        return

    mat.diffuse_color = (*color, 1.0)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    nodes.clear()

    shader = nodes.new("ShaderNodeBsdfPrincipled")
    shader.location = (0, 0)
    shader.inputs["Base Color"].default_value = (*color, 1.0)
    shader.inputs["Roughness"].default_value = roughness
    shader.inputs["Metallic"].default_value = 0.0
    specular_socket = shader.inputs.get("Specular IOR Level")
    if specular_socket is not None:
        specular_socket.default_value = specular

    output = nodes.new("ShaderNodeOutputMaterial")
    output.location = (300, 0)
    links.new(shader.outputs["BSDF"], output.inputs["Surface"])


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
    set_matte_material(
        "Walls | heritage forest green",
        (0.038, 0.095, 0.062),
        0.90,
        0.22,
    )
    set_matte_material(
        "Back wall | deep oxblood plaster",
        (0.17, 0.031, 0.043),
        0.90,
        0.20,
    )
    set_matte_material(
        "Walls | warm fine plaster",
        (0.46, 0.42, 0.36),
        0.90,
        0.20,
    )
    set_matte_material(
        "Ceiling | stained walnut acoustic panels",
        (0.043, 0.024, 0.015),
        0.88,
        0.22,
    )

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
