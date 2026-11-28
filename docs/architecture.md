# Drone Craft: code layout

Godot 4.3, GDScript, Compatibility renderer. The web export (preset "Web") writes `index.*` at the repo root, and the Pages workflow publishes those files.

## Folders

| Folder | What lives there |
| --- | --- |
| `scenes/` | `main.tscn`: the only scene (World root, Player, sun, sky). |
| `scripts/world/` | `World` (scene root and game state), `Terrain`, `Trees`, `Scenery` (grass, clouds, dust), `CompanionRobot`. |
| `scripts/player/` | `Player`: the drone's flight, cannon, collector beam, battery, hull and touch controls. |
| `scripts/enemies/` | `Enemy` base class, `Scavenger`, `WalkingTurret`, `RockRoller`, night-only `SparkMoth` swarms (`spawn_moths`), the rare `ScrapDragon` flyby (its own timer in `EnemySpawner`), and `EnemySpawner`. |
| `scripts/combat/` | `Combat` (spawns shots, resolves hits) and `Projectile`. |
| `scripts/building/` | `Crafting` (recipes, kit, placing pieces) and `DefenseTurret`. |
| `scripts/systems/` | `Inventory`, `Loot` (pickups and the lost-cargo crate), `Scanner`, `SaveSystem`, `Music`, `Fx` (sounds and effects), `DayNight` (sun, sky, stars, night lamps; nights spawn more enemies). |
| `scripts/ui/` | `Hud`, `PauseMenu`, `TitleScreen` (Continue / New Game / Load Game), `HowToPlay` (shared help screen), `OptionsMenu` (auto-saves), `QuickBar`, `GameOver`, `UiKit` (shared styling), `ItemIcon`. |
| `assets/models/` | Polyforge Studio `.glb` models. |
| `assets/audio/` | Music and the day ambience (`.ogg`), sound effects (`.wav`; `Fx.sfx` plays one, `Fx.loop` attaches a looping one to a node). |
| `assets/shaders/` | `wind.gdshader` (trees and grass sway). |
| `tests/` | Headless smoke test (not exported). |

## How the pieces talk

`World` builds everything in `_ready()` and keeps a typed reference to each subsystem, all added as its children. Other scripts hold `w: World` (their parent, or the parent's parent) and go through it:

```gdscript
w.fx.sfx("pop")                         # sound effect
w.hud.toast("Game saved")               # message line
w.inventory.add({"wood": 2}, pos)       # resources
w.enemies.spawn(pos, "crab")            # enemies
w.enemies.spawn_dragon()                # a Scrap Dragon flyby past the drone
w.terrain.height(x, z)                  # ground height
```

Game state is `World.state`: `"start"` (title screen or click to continue), `"playing"`, `"menu"` (paused) or `"over"` (Game Over).

## Saves

`SaveSystem` keeps five slots in `user://save_N.json`. A save stores the world seeds (the terrain and trees regrow from them) plus what changed: resources taken, pieces built, inventory, kit, quick bar, balloons, nearby enemies (not the dragon, only its timer), and loot on the ground. Settings live in `user://settings.json` (`OptionsMenu`).

## Testing

```sh
godot --headless --import
xvfb-run -a godot --rendering-driver opengl3 -s tests/smoke_test.gd
xvfb-run -a godot --rendering-driver opengl3 -s tests/touch_test.gd -- --touch
```

The smoke test plays through the title screen, gathering, crafting and placing every recipe, the quick bar, the scan pulse, a fight, loot, the options, save and load, the Scrap Dragon, and Game Over with the respawn at the Charging Port. It uses save slot 5 and restores your settings afterwards. The touch test runs the game in phone mode (`--touch` turns on the touch controls on desktop) and drives the stick, aiming, the buttons, the menu, the quick bar and placing with real touch events. Both print `CHECK ok` / `CHECK FAIL` lines and `FAILS n` at the end, and exit non-zero on a failure.

Walking enemies steer around anything on the obstacle physics layer (`World.OBSTACLE_LAYER`): built pieces, the pad, trees, rocks and the companion robots. Put new solid things on that layer too.
