# Bowling pin Blender source

Run the generator with Blender 4.x:

```powershell
blender --background --python blender/generate_bowling_pin.py
```

The script creates:

- `assets/models/bowling_pin.blend` - editable Blender project.
- `assets/models/bowling_pin.glb` - visual model for Godot 4.8.

## Dimensions

The profile is based on the current `scenes/bowling/bowling_pin.tscn` visual proportions:

- Height: 0.38 m.
- Maximum base diameter: approximately 0.112 m.
- Body and neck proportions follow the existing compound pin layout.
- Two red bands are modeled as material regions on the continuous mesh.

This is a visual asset only. It does not replace or modify the existing Godot collision shapes, rigid body mass, friction, damping, or CCD settings. The model origin is at the center of the bottom face so it can be aligned with the current pin root.
