<p align="center"><img src="icon.png" alt="Dope Racer icon" width="128"/></p>

# Dope Racer

A 3D arcade racing game built with **Godot 4.7** (Forward Plus & Jolt Physics).

<p align="center"><img src="screenshots/screenshot.png" alt="Dope Racer screenshot"/></p>

## Features

- Arcade-style vehicle controls (car and motorcycle scenes included)
- 3 playable levels (`level_1`, `level_2`, `level_3`) with GridMap-based tracks
- Opponent vehicles following track paths
- Race manager, main menu, level select, pause menu, and loading screen
- Persistent progress tracking (`Progress` autoload)
- Dynamic music player and racing soundtrack
- Engine, skid, impact, and time-slow sound effects
- Smoke particle effects

## Controls

| Action | Default Keys |
| --- | --- |
| Accelerate (`forward`) | `A`, `S`, `D`, `F`, or `Space` |
| Steer Left (`left`) | `Left Arrow` |
| Steer Right (`right`) | `Right Arrow` |
| Brake / Reverse (`back`) | `Down Arrow` |

*(Controls can be customized in Godot under Project → Project Settings → Input Map.)*

## Project Structure

- `audio/` – Sound effects and music tracks
- `menu/` – Main menu, level select, pause menu, loading screen, music player, fonts, and scripts
- `models/` – 3D vehicle, track, and decoration `.glb` models, textures, and `MeshLibrary`
- `scenes/` – Vehicle scenes, opponent vehicle scene, environment, and `levels/` (`level_1.tscn` – `level_3.tscn`)
- `scripts/` – Gameplay scripts (`vehicle.gd`, `vehicle-motorcycle.gd`, `ai_vehicle.gd`, `race_manager.gd`, `track_path.gd`, `level_music.gd`, `view.gd`)
- `sprites/` – 2D particle sprites

## Getting Started

1. Install **Godot 4.7** (standard version).
2. Open Godot and click **Import**.
3. Select `project.godot` inside this repository.
4. Run the project (`F5`) — it launches into `menu/Scenes/Main_menu.tscn`.

## Credits & License

Built on top of [Kenney's Starter Kit Racing](https://github.com/KenneyNL/Starter-Kit-Racing) (MIT License — see [LICENSE](LICENSE)).

- 2D sprites, 3D models, and base sound effects from Starter Kit Racing are [CC0 licensed](https://creativecommons.org/publicdomain/zero/1.0/).
- Skid sound effect by [Landeplage](https://github.com/Landeplage) (CC0 licensed).
