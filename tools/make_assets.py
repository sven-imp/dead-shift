"""Generates the tiling textures and synthesised sound effects (numpy + Pillow)."""
import numpy as np, os, wave
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
rng = np.random.default_rng(42)
N = 256

def noise(scale):
    small = rng.random((scale, scale))
    tiled = np.tile(small, (3, 3))
    img = Image.fromarray((tiled * 255).astype(np.uint8)).resize((N * 3, N * 3), Image.BICUBIC)
    return np.asarray(img, dtype=float)[N:2 * N, N:2 * N] / 255.0

def fbm():
    return noise(4) * .4 + noise(16) * .3 + noise(64) * .2 + noise(256) * .1

def save(name, rgb):
    Image.fromarray(np.clip(rgb * 255, 0, 255).astype(np.uint8)).save(os.path.join(ROOT, "textures", name + ".png"))

def shade(color, k):
    return np.array(color)[None, None, :] * k[:, :, None]

def textures():
    yy, xx = np.mgrid[0:N, 0:N]
    # brick: 8 rows x 4 bricks
    row = yy // 32
    off = (row % 2) * 32
    col = ((xx + off) % N) // 64
    mortar = ((yy % 32) < 3) | (((xx + off) % 64) < 3)
    tone = rng.random((8, 4))[row, col]
    k = .55 + tone * .5 + (fbm() - .5) * .7
    brick = shade((.44, .22, .16), k)
    brick[mortar] = shade((.42, .40, .36), .7 + fbm() * .5)[mortar]
    brick *= (.65 + noise(6) * .6)[:, :, None]
    save("brick", brick)
    save("concrete", shade((.46, .46, .44), .55 + fbm() * .9) * (.8 + noise(5) * .35)[:, :, None])
    cob_k = .6 + rng.random((8, 8))[yy // 32, ((xx + ((yy // 32) % 2) * 16) % N) // 32] * .45 + (fbm() - .5) * .6
    cob = shade((.30, .30, .31), cob_k)
    gap = ((yy % 32) < 2) | (((xx + ((yy // 32) % 2) * 16) % 32) < 2)
    cob[gap] *= .45
    save("paving", cob)
    plank = xx // 32
    grain = np.sin(xx * .55 + noise(8) * 14) * .08
    wk = .7 + rng.random(8)[plank] * .4 + grain + (fbm() - .5) * .35
    wd = shade((.40, .27, .14), wk)
    wd[(xx % 32) < 2] *= .4
    save("wood", wd)
    metal = shade((.25, .30, .30), .7 + fbm() * .5)
    rust = np.clip((noise(8) * .6 + noise(32) * .4 - .55) * 5, 0, 1)[:, :, None]
    metal = metal * (1 - rust) + shade((.40, .18, .07), .6 + fbm() * .8) * rust
    metal[(xx % 32) < 3] *= .6
    save("metal", metal)

SR = 22050
def t(d): return np.linspace(0, d, int(SR * d), False)
def env(d, a=.003, p=3.0):
    x = t(d); return np.minimum(1, x / a) * (1 - x / d) ** p
def white(d): return rng.uniform(-1, 1, int(SR * d))
def lp(x, n): return np.convolve(x, np.ones(n) / n, mode="same")
def sine(f, d): return np.sin(2 * np.pi * np.cumsum(np.broadcast_to(f, t(d).shape)) / SR)
def wav(name, x, vol=.8):
    x = x / (np.abs(x).max() + 1e-9) * vol
    with wave.open(os.path.join(ROOT, "sounds", name + ".wav"), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR)
        w.writeframes((x * 32767).astype("<i2").tobytes())
def seq(*parts):
    return np.concatenate(parts)
def sil(d): return np.zeros(int(SR * d))
def click(f=1800, d=.04): return (lp(white(d), 2) + sine(f, d) * .6) * env(d, .001, 4)

def gun(d, body, bright, thump):
    return (lp(white(d), bright) * env(d, .001, 5) + sine(np.linspace(body, 40, int(SR * d)), d) * env(d, .001, 3) * thump)

def growl(d, f0, f1, rough):
    f = np.linspace(f0, f1, int(SR * d)) * (1 + lp(white(d), 400) * 3)
    ph = np.cumsum(f) / SR
    saw = (ph % 1) * 2 - 1
    x = lp(saw, 6) + lp(white(d), 8) * rough
    x *= 1 + .5 * np.sin(2 * np.pi * 27 * t(d))
    return x * np.minimum(1, t(d) / .08) * np.minimum(1, (d - t(d)) / .2)

def sounds():
    wav("pistol", gun(.28, 220, 2, .9), .75)
    wav("smg", gun(.16, 260, 2, .7), .6)
    wav("shotgun", gun(.6, 130, 4, 1.4), .95)
    wav("arc", (sine(np.linspace(1500, 90, int(SR * .4)), .4) + sine(np.linspace(760, 60, int(SR * .4)), .4) + white(.4) * .35) * env(.4, .002, 2), .75)
    wav("empty", click(2400))
    wav("reload", seq(click(900), sil(.45), click(700, .07), sil(.35), click(1500), sil(.06), click(1900)), .55)
    wav("swing", lp(white(.25), 12) * np.sin(np.pi * t(.25) / .25) ** 2, .6)
    wav("hit", lp(white(.12), 10) * env(.12) + sine(110, .12) * env(.12), .7)
    wav("headshot", seq(click(2600, .03), lp(white(.15), 5) * env(.15)), .75)
    for i, (a, b) in enumerate([(95, 70), (130, 80), (75, 105)]):
        wav("groan%d" % i, growl(1.1 + i * .2, a, b, .7), .55)
    wav("zattack", growl(.5, 170, 90, 1.4), .7)
    wav("zdie", growl(.8, 140, 40, 1.8), .6)
    wav("mite", seq(*[sine(2400 + 500 * (i % 3), .035) * env(.035) for i in range(7)]), .35)
    wav("hurt", sine(np.linspace(180, 90, int(SR * .25)), .25) * env(.25) + lp(white(.25), 20) * env(.25), .8)
    wav("board_break", seq(lp(white(.06), 3) * env(.06), lp(white(.2), 14) * env(.2)), .8)
    wav("board_fix", seq(click(500, .08), sil(.1), click(420, .08)), .7)
    wav("buy", seq(sine(880, .08) * env(.08, .002, 1), sine(1320, .18) * env(.18)), .5)
    wav("deny", sine(150, .22) * np.sign(sine(30, .22)) * env(.22, .002, 1), .45)
    wav("door", lp(white(1.2), 30) * env(1.2, .05, 1.5) + sine(55, 1.2) * env(1.2, .05, 2), .8)
    wav("power", (sine(np.linspace(30, 120, int(SR * 2)), 2) + lp(white(2), 25) * .8) * np.minimum(1, t(2) / 1.2) * np.minimum(1, (2 - t(2)) / .4), .8)
    wav("crate", seq(*[sine(f, .12) * env(.12, .005, 1) for f in (523, 659, 784, 659, 880, 784, 1046, 988, 1175, 1318, 1175, 1568)]), .4)
    wav("powerup", seq(*[sine(f, .09) * env(.09, .005, 1) for f in (660, 880, 1100, 1320, 1760)]), .5)
    def bell(f, d): return (sine(f, d) + sine(f * 2.76, d) * .4 + sine(f * 5.4, d) * .15) * env(d, .004, 2.5)
    wav("round_start", seq(bell(196, .7), bell(185, .7), bell(147, 1.6)), .6)
    wav("round_end", seq(bell(220, .5), bell(262, .5), bell(330, 1.4)), .5)
    wav("grab", sine(np.linspace(120, 480, int(SR * .25)), .25) * env(.25, .02, 1) + lp(white(.25), 6) * env(.25) * .3, .5)
    wav("launch", sine(np.linspace(600, 45, int(SR * .35)), .35) * env(.35) + lp(white(.35), 5) * env(.35, .001, 4), .85)
    wav("hum", (sine(96, 1.0) + sine(193, 1.0) * .5 + sine(289, 1.0) * .25), .22)
    wav("explode", lp(white(1.4), 18) * env(1.4, .002, 2.5) + sine(np.linspace(90, 25, int(SR * 1.4)), 1.4) * env(1.4, .002, 2), 1.0)
    wav("clank", (sine(740, .3) + sine(1180, .3) + sine(1930, .3) * .5) * env(.3, .001, 4), .5)
    wind = lp(lp(white(8.0), 40), 20) * (1 + .5 * np.sin(2 * np.pi * t(8.0) / 8))
    drone = (sine(55, 8.0) + sine(55.5, 8.0) + sine(82.5, 8.0) * .5) * .03
    wav("ambience", wind + drone, .35)

def lum(name):
    return np.asarray(Image.open(os.path.join(ROOT, "textures", name + ".png")).convert("L"), dtype=float) / 255.0

def normal_from(name, h, strength):
    h = (h + np.roll(h, 1, 0) + np.roll(h, 1, 1) + np.roll(h, -1, 0) + np.roll(h, -1, 1)) / 5
    dx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) * strength
    dy = (np.roll(h, -1, 0) - np.roll(h, 1, 0)) * strength
    n = np.dstack([-dx, dy, np.ones_like(h)])   # OpenGL convention, as Godot expects
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    save(name + "_n", n * .5 + .5)

def rough(name, r):
    save(name + "_r", np.dstack([r, r, r]))

def pbr_maps():
    """Normal and roughness maps for the world textures and the model surfaces."""
    yy, xx = np.mgrid[0:N, 0:N]
    mortar = ((yy % 32) < 3) | (((xx + ((yy // 32) % 2) * 32) % 64) < 3)
    h = lum("brick"); h = np.where(mortar, 0.0, .55 + h * .5)
    normal_from("brick", h, 3.0); rough("brick", np.clip(.82 + (fbm() - .5) * .4 + mortar * .12, 0, 1))
    gap = ((yy % 32) < 2) | (((xx + ((yy // 32) % 2) * 16) % 32) < 2)
    normal_from("paving", np.where(gap, 0.0, .6 + lum("paving") * .8), 2.6)
    rough("paving", np.clip(.62 + (fbm() - .5) * .8 + gap * .2, 0, 1))
    normal_from("concrete", lum("concrete"), 2.2); rough("concrete", np.clip(.85 + (fbm() - .5) * .4, 0, 1))
    normal_from("wood", np.where((xx % 32) < 2, 0.0, .5 + lum("wood")), 2.0); rough("wood", np.clip(.65 + (fbm() - .5) * .5, 0, 1))
    normal_from("metal", np.where((xx % 32) < 3, 0.0, .5 + lum("metal")), 2.0); rough("metal", np.clip(.35 + lum("metal") + (fbm() - .5) * .3, 0, 1))
    # surfaces for the Blender models (albedo comes from the material colour)
    weave = (np.sin(xx * np.pi / 2) * np.sin(yy * np.pi / 2)) * .12
    normal_from("cloth", weave + fbm() * 1.2, 1.6); rough("cloth", np.clip(.9 + (fbm() - .5) * .25, 0, 1))
    pores = noise(128) * .5 + noise(32) * .8 + noise(8)
    normal_from("skin", pores, 1.8); rough("skin", np.clip(.55 + (fbm() - .5) * .9, 0, 1))
    scratch = np.zeros((N, N))
    for _ in range(220):
        x, y, a, L = rng.integers(N), rng.integers(N), rng.uniform(0, np.pi), rng.integers(6, 40)
        i = np.arange(L)
        scratch[(y + (np.sin(a) * i).astype(int)) % N, (x + (np.cos(a) * i).astype(int)) % N] = 1
    normal_from("scratched", fbm() * .5 - scratch * .25, 2.0)
    rough("scratched", np.clip(.55 + (fbm() - .5) * .9 - scratch * .35, 0, 1))
    save("grime", np.dstack([np.clip(.55 + fbm() * .85, 0, 1)] * 3))
    save("noise", np.dstack([noise(4) * .6 + noise(16) * .4, noise(32), noise(8) * .5 + noise(64) * .5]))

def shotgun_sounds():
    wav("shell_insert", seq(lp(white(.05), 3) * env(.05, .001, 4), sil(.04), click(1100, .06)), .6)
    wav("splash", lp(white(.3), 5) * env(.3, .02, 3) + lp(white(.3), 18) * env(.3, .005, 2), .5)
    wav("pump", seq(click(650, .07) + lp(white(.07), 4) * env(.07), sil(.09), click(900, .09) + lp(white(.09), 3) * env(.09)), .75)

def fx_assets():
    """Soft particle sprites, a blood splat mask and two more sounds."""
    yy, xx = (np.mgrid[0:N, 0:N] - N / 2) / (N / 2)
    r = np.sqrt(xx * xx + yy * yy)
    def rgba(name, alpha):
        a = np.clip(alpha * 255, 0, 255).astype(np.uint8)
        white_px = np.full((N, N, 3), 255, np.uint8)
        Image.fromarray(np.dstack([white_px, a]), "RGBA").save(os.path.join(ROOT, "textures", name + ".png"))
    rgba("soft", np.clip(1 - r, 0, 1) ** 1.5)
    rgba("puff", np.clip((1 - r) * 2.0, 0, 1) * np.clip((fbm() - .18) * 2.6, 0, 1))
    blob = np.clip((.52 + (noise(8) - .5) * .75 - r) * 12, 0, 1)
    for _ in range(46):
        a, d = rng.uniform(0, 2 * np.pi), rng.uniform(.35, .92)
        cx, cy, s = np.cos(a) * d, np.sin(a) * d, rng.uniform(.012, .06) * (1.3 - d)
        blob = np.maximum(blob, np.clip((s - np.hypot(xx - cx, yy - cy)) * 60, 0, 1))
    rgba("splat", blob)
    wav("casing", seq((sine(4100, .05) + sine(6300, .05) * .5) * env(.05, .001, 3), sil(.03), sine(4600, .09) * env(.09, .001, 4)), .35)
    base = lp(white(4.0), 3) * .6 + lp(white(4.0), 14)
    gurgle = base * (1 + .35 * lp(white(4.0), 900) * 12)
    fade = int(SR * .25)
    gurgle[:fade] = gurgle[:fade] * np.linspace(0, 1, fade) + gurgle[-fade:] * np.linspace(1, 0, fade)
    wav("waterfall", gurgle[:-fade], .5)

def intro_sounds():
    """Relay clunk with a mains buzz for the lamp, and the studio card hit."""
    buzz = (sine(100, 1.4) + sine(200, 1.4) * .5 + sine(300, 1.4) * .25) * env(1.4, .05, 1.5) * .25
    clunk = seq(click(260, .09), sil(1.31))
    wav("intro_lamp", clunk + buzz, .6)
    d = 2.4
    boom = sine(np.linspace(75, 38, int(SR * d)), d) * env(d, .002, 2)
    ring = (sine(220, d) + sine(329.6, d) * .6 + sine(607, d) * .3) * env(d, .004, 3)
    wav("intro_hit", boom + ring * .45 + lp(white(d), 6) * env(d, .001, 14), .85)

textures(); sounds(); pbr_maps(); shotgun_sounds(); fx_assets(); intro_sounds(); print("textures and sounds written")
