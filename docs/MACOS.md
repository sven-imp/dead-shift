# Porting and running on macOS

**Community-driven.** The maintainers have not tested the game on a Mac, so everything here is a
starting point written from Godot's documentation, not a verified recipe. If you get it running,
please fix this page and send a pull request with what actually worked (and what did not).

## Running from source (the easy route)
1. Download the macOS build of **Godot 4.7 or newer** (standard, not .NET) from godotengine.org.
   It is a universal app for both Apple silicon and Intel.
2. Open Godot, choose *Import*, and select this folder's `project.godot`.
3. Press **F5**. The first import takes a few minutes.

If the game starts but looks wrong or runs badly, try the other renderer. The project uses
*Forward+* and falls back to *Compatibility* (OpenGL):
- Rendering driver: Project Settings > Rendering > Rendering Device > Driver > macOS. Godot 4.4 and newer
  default to **Metal** on macOS; Vulkan runs through MoltenVK.
- Compatibility mode: start with `--rendering-method gl_compatibility`. macOS only offers OpenGL 4.1
  (deprecated by Apple but still present), which is enough.
- The in-game "High quality graphics" option (Options menu) turns off the heaviest effects.

## Making a `.app` build
1. Editor > Manage Export Templates > download the templates for your Godot version.
2. Project > Export > Add... > **macOS**. Pick *Universal* (or arm64 / x86_64).
3. Under *Code Signing* choose one of:
   - a Developer ID certificate (needed to share it widely, plus notarization), or
   - **Ad-hoc**, enough for running on your own Mac. Apple silicon refuses completely unsigned code.
4. Export. A build downloaded from the internet is quarantined by Gatekeeper; people can run it with
   right-click > Open, or `xattr -dr com.apple.quarantine "Dead Shift.app"`.

`export_presets.cfg` currently has only Linux and Windows presets. A macOS preset contains
signing identities, so add it to the repository only with those left blank.

## Rebuilding the assets (optional)
The generated assets are committed, so you only need this to change them (see the README, *Editing*).
- Python 3.10+, then `pip install numpy Pillow` for `tools/make_assets.py`.
- `pip install bpy` for `tools/make_models.py`. Wheels for macOS exist for recent Python versions; if
  yours does not install, install Blender from blender.org and run
  `/Applications/Blender.app/Contents/MacOS/Blender --background --python tools/make_models.py`.
- `tools/make_assets.py` uses the DejaVu font from `/usr/share/fonts/...` for the icon. On macOS
  point `ImageFont.truetype` in `icon()` at any bold font you have.

## Things worth checking and reporting
- [ ] Project opens and runs from the editor (Apple silicon and Intel)
- [ ] Metal vs MoltenVK vs Compatibility: which works, and how fast
- [ ] Mouse capture, mouse look and the **F11** full screen toggle (macOS uses its own full screen
      spaces; a window mode may behave differently)
- [ ] Audio output and volume
- [ ] Self-test passes: `Godot --headless --path . -- --bot`
- [ ] A signed export runs on a clean Mac
- [ ] Keyboard layouts: controls are defined by key position in `scripts/main.gd`
