# Bowling Game

**A 3D bowling game built with Godot 4.8 and C++, featuring DSU phone controls, 1–4 local players, customizable bowling balls, and classic scoring.**

[Repository](https://github.com/AdrianMatenka/Bowling-Game) · [Releases](https://github.com/AdrianMatenka/Bowling-Game/releases) · [Issues](https://github.com/AdrianMatenka/Bowling-Game/issues)

> **Status: Preparing the first Windows release (v1.0.0).**
>
> The project is being prepared for its first public release. A packaged Windows `.exe` is not available yet. The initial release is planned as **v1.0.0** after the final environment, gameplay and release-build tests.

---

## About the game

Bowling Game is a 3D bowling project focused on a cozy, retro-style bowling alley and motion-based phone controls. Players use their phones to position the ball, aim and perform a bowling swing. The game keeps the familiar ten-frame scoring system and supports matches with up to four participants.

The project is built with **Godot 4.8**, **GDScript** and a native **C++ GDExtension** that receives controller data through the DSU protocol.

## Features

- **1–4 players** – configure each participant with a display name and their phone's local IP address.
- **Phone motion controls** – use the phone's motion sensors to perform a bowling swing and influence the ball's hook.
- **Aiming and positioning** – move the ball across the approach and fine-tune the aim with the D-pad.
- **Classic bowling rules** – ten frames, strikes, spares, tenth-frame bonus throws and cumulative scoring.
- **Live scorecard** – follow each player's rolls and frame totals during the match.
- **End-of-game screen** – winner celebration, final score table, replay or return to the main menu.
- **Five bowling ball designs** – preview and select different ball appearances during a match.
- **Cinematic main menu** – a looping camera tour of the bowling alley.
- **Graphics settings** – quality presets and custom options, alongside audio and controller calibration settings.
- **Retro bowling alley** – a warm interior with wooden lanes, classic finishes and a lounge area.

### Available game modes

| Mode | Status |
| --- | --- |
| Classic Bowling – 10 pins, 10 frames | Available |
| 100 Pins | Planned |

## Playing with phone controllers

The game uses the **DSU controller protocol** to receive input from phones.

1. Connect the gaming PC and the phones to the same local network.
2. Start a phone app that exposes controller data through the DSU protocol.
3. In the game setup, choose the number of players (1–4).
4. Enter each player's name and the phone's local IPv4 address.
5. Start the match.

The DSU client listens on **UDP port 26760**. Allow the game through the Windows Firewall on the private network if the phones cannot connect.

### Phone controls

| Input | Action |
| --- | --- |
| Hold and release **B** | Prepare and perform a throw; release after the phone swing is detected |
| **A** | Toggle aiming mode |
| D-pad left / right | Move the ball before the throw; adjust aim while aiming mode is active |
| **1** | Toggle camera zoom |
| **2** | Open or close the ball selection screen |
| D-pad in ball selection | Browse ball designs |
| **A** in ball selection | Confirm the selected ball |
| **B** in ball selection | Cancel selection |

The exact button labels depend on the DSU-compatible controller app and its button mapping.

### Keyboard controls

Keyboard input is also available for basic local testing:

| Key | Action |
| --- | --- |
| **A** | Move the ball left |
| **D** | Move the ball right |
| **Space** | Launch the ball |
| **R** | Reset the ball |

Phone controls are the intended way to play a match.

## Running the project from Godot

The repository contains the Godot project source. A standalone Windows package will be published on the GitHub Releases page.

### Requirements

- Windows 10/11, 64-bit (current development target).
- [Godot Engine 4.8](https://godotengine.org/).
- The project's native C++ GDExtension, built for the matching Godot version.
- For building the extension: a compatible C++ toolchain, SCons and **godot-cpp 4.8**.

### Open the project

1. Clone the repository.
2. Open the repository folder in Godot 4.8 by selecting `project.godot`.
3. Build the GDExtension using the supplied `gdextension/SConstruct` and the matching godot-cpp 4.8 dependency.
4. Make sure the generated Windows debug library is present at `gdextension/bin/bowling.dll`.
5. Run the project from the editor.

The generated `gdextension/bin` files are intentionally excluded from Git. The GDExtension declares both Windows debug and release configurations. The Windows release workflow builds the matching native library before exporting the game.

## Technology

- **Godot 4.8** – game engine, rendering, physics and UI.
- **GDScript** – gameplay, scoring, menus, camera and settings.
- **C++ / GDExtension** – DSU controller client and Windows UDP networking.
- **Jolt Physics** – 3D rigid-body simulation.
- **Blender 5.x** – editable models and bowling-alley environment assets.

## Repository layout

| Path | Purpose |
| --- | --- |
| `assets/` | Models, textures, audio and other game assets |
| `blender/` | Blender asset-generation scripts and notes |
| `docs/` | Project architecture and development notes |
| `gdextension/` | Native C++ extension and SCons build configuration |
| `scenes/` | Godot scenes |
| `scripts/` | Gameplay, UI, audio, camera and session scripts |
| `src/dsu/` | DSU protocol and UDP client implementation |

## Development workflow

- `main` is the stable branch.
- `development` is the active development branch.
- Features and fixes are integrated into `main` after testing.
- Blender source files and generated game assets are maintained alongside the Godot project.

## Roadmap

- [x] Classic ten-frame bowling gameplay and scoring
- [x] Phone-based DSU controls
- [x] Local matches for up to four players
- [x] Ball selection and multiple ball designs
- [x] Graphics, audio and controller settings
- [x] End-of-game results and replay flow
- [x] Finish and verify the final bowling-alley environment bake
- [x] Configure an automated Windows x86_64 release build
- [ ] Publish the first public **v1.0.0** release
- [ ] Develop additional game modes, including 100 Pins

## Releases

The first standalone Windows x86_64 package is built by GitHub Actions and published on the [GitHub Releases page](https://github.com/AdrianMatenka/Bowling-Game/releases) after a successful release build.

The **v1.0.0** download is a Windows ZIP archive containing the game executable, the native DSU controller extension, required MinGW runtime libraries and a quick-start README. Godot Engine and the editor are not required to run the packaged game.

---

*Bowling Game – a small independent project built around the joy of bowling, motion controls and a classic bowling-alley atmosphere.*
