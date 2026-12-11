# DEAD SHIFT

Round-based zombie survival in an abandoned occupied city, with a physics
gravity tool. Original models, sounds and names, inspired by the feel of
Half-Life 2 and Call of Duty Zombies.

## Play
1. Install Godot 4.7 or newer (standard build): https://godotengine.org/download
2. Unzip, open Godot, choose **Import**, pick `project.godot`.
3. Press **F5**. (The first open takes a few seconds to import assets.)

## Graphics
PBR materials (normal and roughness maps) and custom shaders: rain puddles,
flowing water, pulsing parasite growths, plasma, burn-away deaths, a cloudy sky and a screen
post-process. Uses the Forward+ renderer, with an automatic OpenGL fallback.
If it runs slowly, turn off **High quality graphics** in the pause menu.

## Intro
A short cinematic plays at launch; any key or click skips it. The studio name on
the end card is `STUDIO` in `scripts/intro.gd`.

## Menu
The title screen plays over a live view of the plaza. Options and controls are there
and in the pause menu.

## Controls
| Key | Action |
|---|---|
| WASD / Shift / Space | move / sprint / jump |
| Left click / R | shoot / reload |
| V | wrench melee |
| 1, 2, mouse wheel | switch guns |
| Q or 3 | mag-tether (right click grab, left click hurl) |
| E | buy / use; hold to repair windows |
| F / Esc | flashlight / pause |

## How it works
- Survive rounds. Hits and kills earn points.
- Spend points on doors, wall guns (Shotgun 750, SMG 1200), the salvage crate
  (950, only source of the Arc Rifle), perks and the Overcharger (5000).
- Start the generator in the Workshop to power Plated Vest, Quick Hands and the
  Overcharger. Second Wind (start room) needs no power.
- Sawblades cut through lines of infected; barrels explode (shoot or throw them),
  with a fireball, smoke, debris, a scorch mark and camera shake.
- Dead infected and mites become physics ragdolls (Jolt) and bleed onto the street;
  explosions throw them around.
- The pistol and SMG eject brass; they and the Arc Rifle have separate reload animations.
- The shotgun throws its spent shell on the pump stroke. Each reload step has its own sound.
- Look down to see your legs; you cast a full shadow.
- Shots and blasts splash and ripple the water.
- The shotgun loads shell by shell, and you can fire partway through a reload.
- Aim for the head: body kills can release the parasite, which then hunts you.
- An armoured brute arrives every 5th round.
- Drops: Max Ammo, Instant Kill, Double Points, Purge.

## Editing
| Path | Contents |
|---|---|
| `scripts/defs.gd` | weapon, perk and zombie tuning |
| `scripts/level.gd` | map layout and lighting |
| `scripts/pbr.gd`, `shaders/` | materials and shaders |
| `blender/*.blend` | editable models, rigs and animations |
| `models/*.glb` | what the game loads |
| `tools/make_models.py` | rebuilds all models and animations in Blender |
| `tools/make_assets.py` | rebuilds textures and sounds |

`blender --background --python tools/make_models.py` regenerates the models.
This **overwrites** `blender/` and `models/`, so if you edit a .blend by hand,
export it to `models/` as glTF (animation mode: NLA tracks) and do not rerun the script.

Self-test: `godot --headless --fixed-fps 60 --path . -- --bot`
