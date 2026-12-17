# Blender asset generators

Run the generators from the repository root with Blender 5.x:

```powershell
& "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" --background --python blender/generate_bowling_pin.py
& "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" --background --python blender/generate_bowling_ball.py
```

## Bowling pin

Creates:
- `assets/models/bowling_pin.blend` - editable Blender project.
- `assets/models/bowling_pin.glb` - visual model for Godot 4.8.

Dimensions are based on `scenes/bowling/bowling_pin.tscn`:
- Height: 0.38 m.
- Maximum base diameter: approximately 0.112 m.
- Continuous smooth mesh with two red neck bands.

## Bowling ball

Creates:
- `assets/models/bowling_ball.blend` - editable Blender project.
- `assets/models/bowling_ball.glb` - visual model for Godot 4.8.

Dimensions are read from `scenes/bowling/bowling_ball.tscn`:
- Sphere radius: 0.108 m.
- Diameter: 0.216 m.
- Three recessed finger holes: two finger holes and one slightly larger thumb hole.
- Deep cobalt-blue glossy material.

The ball's finger holes are part of the visual mesh only. Keep the existing Godot `SphereShape3D` collider at radius 0.108 m, along with the current rigid-body mass and physics settings. The model origin is at the sphere center.


## Seven-lane bowling hall

Run:

```powershell
& "C:\Program Files\Blender Foundation\Blender 5.3\blender.exe" --background --python blender/generate_bowling_hall.py
```

Creates:
- `assets/models/bowling_hall.blend` - editable hall project.
- `assets/models/bowling_hall.glb` - static visual environment for Godot 4.8.

The hall contains seven lanes, gutters, approach areas, foul lines, aiming marks, decorative pins on the six inactive lanes, seven ball racks with colored balls, overhead display housings, a ceiling, walls, columns and ceiling-light fixtures.

Lane 4 is intended to remain the playable lane. This asset is visual architecture only: keep the existing Godot ball, pin formation, lane collision and gameplay scripts. Add real-time lights and shadows in Godot after importing the environment. The screens are decorative and do not implement scoring.
