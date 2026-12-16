# DEAD SHIFT

Round-based zombie survival in an abandoned occupied city, with a physics
gravity tool. Original models, sounds and names, inspired by the feel of
Half-Life 2 and Call of Duty Zombies.

macOS: not tested by the maintainers, but there is a community-driven guide in
[docs/MACOS.md](docs/MACOS.md). Contributions welcome.

## Running in a browser
Godot can export the game to the web, and it technically runs there, but it is **not recommended**:
expect very poor performance (the web build has no threads or Vulkan, and this game is heavy on
physics, particles and post-processing), and some assets may be displayed wrongly (some shaders,
materials and effects are not supported by the WebGL renderer). Use the Windows or Linux build.

## System requirements
Hardware figures are estimates from a software-rendered test machine, not measured on real
hardware, so treat them as a guide.

| | Minimum | Recommended |
|---|---|---|
| CPU | 4 cores, 2.5 GHz (x86-64 or ARM64) | 6+ cores, 3.5 GHz |
| RAM | 4 GB | 8 GB |
| GPU | Vulkan 1.0 or OpenGL 3.3 capable (integrated graphics, "High quality graphics" off) | Dedicated GPU with Vulkan 1.2, 4 GB VRAM |
| Display | 1280x720 | 1920x1080 |
| Disk | 500 MB free | 1 GB free (editor and imported assets) |
| Input | Keyboard and mouse | Keyboard and mouse, or a gamepad |

Software:
- Windows 10/11 64-bit or a current 64-bit Linux (export presets for both are included).
- Godot 4.8 or newer (standard build, not .NET) to run from source; an exported build needs nothing else.
- Up to date graphics drivers. Without Vulkan the game falls back to OpenGL (OpenGL 3.3).
- Only to rebuild assets: Python 3.10+ with `numpy` and `Pillow` (`tools/make_assets.py`) and
  Blender 4.x or the `bpy` pip module (`tools/make_models.py`).

## Play
(The project targets Godot 4.8. Self-tested with 4.8.stable: 131 checks pass.)

1. Install Godot 4.8 or newer (standard build): https://godotengine.org/download
2. Unzip, open Godot, choose **Import**, pick `project.godot`.
3. Press **F5**. (The first open takes a few seconds to import assets.)

## Graphics
PBR materials (normal and roughness maps) and custom shaders: rain puddles,
flowing water, pulsing parasite growths, plasma, burn-away deaths, a cloudy sky and a screen
post-process. The field of view (55-148) is a slider in Options; the weapon keeps its own. Uses the Forward+ renderer, with an automatic OpenGL fallback.
Graphics quality (Low, Medium, High) is an option in the pause menu. The first launch picks Low on integrated graphics or the OpenGL fallback and Medium on a discrete GPU. Low renders at 75% scale without shadows or screen effects; Medium adds SSAO, shadows and FXAA; High adds volumetric fog, SSIL, reflections and MSAA.

## Intro
A short cinematic plays at launch; any key or click skips it. After the engine card, a notice card gives the AI disclosure and the licence (GPL v2). Put the creator's profile picture at `textures/creator.png` and it is shown above the studio plate. The studio name on
the studio card is `STUDIO` in `scripts/intro.gd`; a second card names the engine (Godot).

## Menu
Options (mouse, field of view, volume, graphics, full screen / F11) are saved to
`user://settings.cfg`; Credits is in the menu.

**Archive** (menu) is the game's lore: nine entries, found by playing (first infected, a mite, a brute,
Tung Tung Tung Sahur, rounds 3, 5 and 10). Which ones you have found is saved in the same file.

## Enemies
- **Infected**: shamble until they see, hear or are hurt by you, then hunt. They sometimes fight the parasite and beg.
- **Brute**: paws the ground, then charges in a straight line. Sidestep it; if it hits a wall it is dazed and takes
  extra damage. Front plates shrug off bullets (back and head do not); enrages below 40% health.
- **Tung Tung Tung Sahur**: keeps out of reach, circles and drums, dodges when you line him up, fakes charges
  and now and then really swings. Sometimes he bonks a zombie instead.

The title screen plays over a live view of the plaza. Options and controls are there
and in the pause menu.

## Controls
| Key | Action |
|---|---|
| WASD / Shift / Space | move / sprint / jump |
| Ctrl or C (hold) | crouch |
| ` (backtick) | developer console (`help` lists commands: god, give, points, round, spawn...) |
| Right mouse (hold) | aim down the sights: tighter spread, zoom, slower sway (LT on a pad) |
| G | throw a frag grenade (start with 2, refilled by max ammo and the ammo station) |
| T | inspect your weapon (any gun; firing or reloading cancels it) |
| Left click / R | shoot / reload |
| V | wrench melee |
| 1, 2, mouse wheel | switch guns |
| Q or 3 | mag-tether (right click grab, left click hurl) |
| E | buy / use; hold to repair windows |
| F / Esc | flashlight / pause |

Gamepad: left stick move, right stick look, RT / LT shoot / aim, A jump, X reload, Y use,
B wrench, L3 sprint, R3 crouch, bumpers cycle guns, D-pad left / right pick a gun, up the tether,
down the flashlight, Back inspect, Share grenade, Start pause. The menus are still mouse-driven.

## How it works
- Survive rounds. Hits and kills earn points.
- Spend points on doors, wall guns (Shotgun 750, SMG 1200, HK433 2200), the salvage crate
  (950, the only source of the Arc Rifle and the Super Shotgun), ammo resupply chests (500), perks and the Overcharger (5000).
- Start the generator in the Workshop to power Plated Vest, Quick Hands and the
  Overcharger. Second Wind (start room) needs no power.
- Health shows lower left. It recovers on its own only up to half; green medkits (one per area,
  restocked after 45 s) restore 50.
- Sawblades cut infected clean in half and slice through lines of them; barrels explode (shoot or throw them),
  with a fireball, smoke, debris, a scorch mark and camera shake, and leave a fire that burns
  anything standing in it. From round 3 a rare wooden infected, Tung Tung Tung Sahur, drums its way in.
  (Tung Tung Tung Sahur is an internet meme. It was added as a funny joke, on purpose, and it is also
  mentioned in the in-game Credits.)
  The double-barrelled Super Shotgun is a reference to the one in Doom II (also in the Credits): it
  fires both barrels at once, reloads by itself when empty, and gibs infected at close range.
- Dead infected and mites become physics ragdolls (Jolt) and bleed onto the street;
  explosions throw them around.
- The pistol, SMG and HK433 eject brass; they and the Arc Rifle have separate reload animations.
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

## Godot logo in the intro

The engine card shows the Godot logo from `textures/godot_logo.png` (the Godot icon, CC BY 4.0, by Andrea Calabro,
https://godotengine.org/press/). Replace the file with `textures/godot_logo.svg` or another png to change it.
