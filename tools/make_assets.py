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
    wav("rifle", gun(.22, 190, 2, 1.1), .8)
    wav("shotgun", gun(.6, 130, 4, 1.4), .95)
    wav("arc", (sine(np.linspace(1500, 90, int(SR * .4)), .4) + sine(np.linspace(760, 60, int(SR * .4)), .4) + white(.4) * .35) * env(.4, .002, 2), .75)
    wav("empty", click(2400))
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
    wav("tung", (sine(np.linspace(330, 170, int(SR * .28)), .28) * env(.28, .001, 9) + lp(white(.28), 6) * env(.28, .0005, 40) * .5), .8)
    wav("ssg", gun(.75, 105, 4, 1.7), 1.0)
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
    # blood is a thick liquid: the mask is also a height field for a normal map, so it catches the light
    from numpy import gradient
    h = blob.copy()
    for _ in range(3):   # soften the edge into a meniscus
        h = (h + np.roll(h, 1, 0) + np.roll(h, -1, 0) + np.roll(h, 1, 1) + np.roll(h, -1, 1)) / 5
    h = h * (.8 + .2 * fbm())
    gy, gx = gradient(h)
    nx, ny = -gx * 14, -gy * 14
    nz = np.ones_like(nx)
    ln = np.sqrt(nx * nx + ny * ny + nz * nz)
    n = np.dstack([nx / ln, ny / ln, nz / ln]) * .5 + .5
    Image.fromarray((n * 255).astype(np.uint8), "RGB").save(os.path.join(ROOT, "textures", "splat_n.png"))
    wav("casing", seq((sine(4100, .05) + sine(6300, .05) * .5) * env(.05, .001, 3), sil(.03), sine(4600, .09) * env(.09, .001, 4)), .35)
    base = lp(white(4.0), 3) * .6 + lp(white(4.0), 14)
    gurgle = base * (1 + .35 * lp(white(4.0), 900) * 12)
    fade = int(SR * .25)
    gurgle[:fade] = gurgle[:fade] * np.linspace(0, 1, fade) + gurgle[-fade:] * np.linspace(1, 0, fade)
    wav("waterfall", gurgle[:-fade], .5)

def icon():
    """The project icon: orange crosshair and the initials on a rusty dark plate, with a blood splat."""
    from PIL import ImageDraw, ImageFont, ImageFilter
    S = 512
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle((8, 8, S - 8, S - 8), 84, fill=(24, 18, 16, 255), outline=(196, 88, 24, 255), width=14)
    for i in range(0, S, 48):   # hazard stripes along the bottom
        d.polygon([(i, S - 70), (i + 24, S - 70), (i + 48, S - 20), (i + 24, S - 20)], fill=(196, 88, 24, 255))
    mask = Image.new("L", (S, S), 0)
    ImageDraw.Draw(mask).rounded_rectangle((8, 8, S - 8, S - 8), 84, fill=255)
    layer = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    ld = ImageDraw.Draw(layer)
    r0 = np.random.default_rng(4)
    for _ in range(26):
        x, y, r = r0.normal(330, 70), r0.normal(190, 70), r0.uniform(6, 34)
        ld.ellipse((x - r, y - r, x + r, y + r), fill=(120, 6, 4, 235))
    layer = layer.filter(ImageFilter.GaussianBlur(1.5))
    img.alpha_composite(Image.composite(layer, Image.new("RGBA", (S, S), (0, 0, 0, 0)), mask))
    d = ImageDraw.Draw(img)
    c = (S // 2, S // 2 - 22)
    d.ellipse((c[0] - 170, c[1] - 170, c[0] + 170, c[1] + 170), outline=(232, 120, 36, 255), width=16)
    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        d.line((c[0] + dx * 120, c[1] + dy * 120, c[0] + dx * 214, c[1] + dy * 214), fill=(232, 120, 36, 255), width=16)
    f = ImageFont.truetype("/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf", 190)
    d.text((c[0], c[1] + 4), "DS", font=f, fill=(244, 238, 226, 255), anchor="mm", stroke_width=6, stroke_fill=(24, 18, 16, 255))
    img.save(os.path.join(ROOT, "icon.png"))

def intro_sounds():
    """Relay clunk with a mains buzz for the lamp, and the studio card hit."""
    # clunk: the relay on its own, played at every flicker; the buzz is a separate loop-length sound
    # that the intro gates by the lamp, so nothing hums while the bulb is dark
    clunk = click(260, .09)
    wav("intro_lamp", clunk, .6)
    wav("intro_buzz", (sine(100, 4.0) + sine(200, 4.0) * .5 + sine(300, 4.0) * .25) * env(4.0, .01, .4) * .25, .35)
    d = 2.4
    boom = sine(np.linspace(75, 38, int(SR * d)), d) * env(d, .002, 2)
    ring = (sine(220, d) + sine(329.6, d) * .6 + sine(607, d) * .3) * env(d, .004, 3)
    wav("intro_hit", boom + ring * .45 + lp(white(d), 6) * env(d, .001, 14), .85)

def reload_sounds():
    """Layered mechanical foley: struck-metal resonances, slides, springs and thunks."""
    def put(d, *layers):
        """layers: (start seconds, samples, gain)"""
        out = np.zeros(int(SR * d))
        for at, x, g in layers:
            i = int(SR * at)
            n = min(len(x), len(out) - i)
            out[i:i + n] += x[:n] * g
        return out
    def strike(freqs, d, decay, grit=.6):
        """A hit: inharmonic ringing modes plus a very short noise transient."""
        x = sum(sine(f * rng.uniform(.98, 1.02), d) * np.exp(-t(d) * decay * (1 + i * .5)) / (1 + i * .6) for i, f in enumerate(freqs))
        return x * .5 + (white(d) - lp(white(d), 6)) * np.exp(-t(d) * 420) * grit
    def thunk(f, d=.09): return sine(np.linspace(f, f * .55, int(SR * d)), d) * env(d, .001, 3) + lp(white(d), 14) * env(d, .001, 6)
    def slide(d, rough, smooth=2):
        """Parts dragging: band-passed noise with a juddering envelope."""
        x = lp(white(d), smooth) - lp(white(d), 18)
        judder = 1 + .7 * np.sign(np.sin(2 * np.pi * rough * t(d) + lp(white(d), 200) * 9))
        return x * judder * np.sin(np.pi * np.minimum(1, t(d) / d)) ** .6
    def room(x):
        """A touch of early reflections so nothing sounds bone dry."""
        out = np.concatenate([x, sil(.09)])
        for delay, g in ((.017, .22), (.031, .14), (.053, .08)):
            i = int(SR * delay)
            out[i:i + len(x)] += lp(x, 4) * g
        return out
    def make(name, x, vol): wav(name, room(x), vol)

    make("mag_release", put(.09, (0, strike((2300, 3700), .04, 120), .8), (.018, strike((1500, 2600), .06, 90), .5)), .45)
    make("mag_out", put(.24, (0, slide(.11, 90), .55), (.09, thunk(230), .5), (.095, strike((900, 1750), .12, 55), .45)), .6)
    make("mag_in", put(.22, (0, slide(.07, 120), .45), (.06, thunk(150, .11), 1.0), (.062, strike((760, 1900, 3100), .14, 48), .6),
                       (.105, strike((2500, 3900), .05, 110), .55)), .8)
    make("slide_release", put(.22, (0, strike((1250, 2750, 4300), .1, 60), .8), (.012, slide(.03, 200), .5),
                              (.04, thunk(210, .07), .8), (.042, strike((1050, 2300, 3600), .17, 36, 1.0), 1.0)), .8)
    make("bolt_back", put(.3, (0, strike((1800, 3000), .05, 100), .4), (.01, slide(.13, 140), .8), (.14, thunk(190, .07), .7),
                          (.142, strike((880, 2100, 3400), .15, 40), .7)), .7)
    make("bolt_forward", put(.28, (0, slide(.045, 220), .6), (.04, thunk(170, .1), 1.0), (.042, strike((990, 2450, 3900), .2, 30, 1.0), 1.0),
                             (.07, sine(np.linspace(420, 380, int(SR * .18)), .18) * env(.18, .005, 3), .12)), .85)
    hiss = lambda d: (white(d) - lp(white(d), 5)) * env(d, .01, 2.2)
    make("vent_open", put(.34, (0, strike((1400, 2900), .06, 80), .8), (.05, hiss(.28), .35), (.07, strike((1100, 2100), .08, 60), .5)), .6)
    make("vent_close", put(.2, (0, slide(.06, 150), .4), (.055, strike((1300, 2500, 3800), .12, 55), .9), (.058, thunk(240, .06), .5)), .65)
    make("cell_twist", put(.2, *[(i * .045, strike((1600 + i * 190, 3100), .05, 100), .6) for i in range(3)], (0, slide(.14, 70), .25)), .55)
    make("cell_out", put(.4, (0, thunk(120, .12), .8), (.01, strike((520, 1310), .2, 30), .6), (.04, hiss(.3), .25),
                         (0, sine(np.linspace(520, 140, int(SR * .35)), .35) * env(.35, .01, 2), .18)), .7)
    make("cell_in", put(.3, (0, slide(.06, 90), .35), (.055, thunk(95, .17), 1.0), (.058, strike((430, 1180, 2300), .22, 28), .7),
                        (.1, strike((2100, 3500), .05, 100), .5)), .85)
    d = .7
    rise = np.linspace(180, 1250, int(SR * d)) ** 1.0
    whine = (sine(rise, d) + sine(rise * 1.5, d) * .4 + sine(rise * 2.01, d) * .25) * np.minimum(1, t(d) / .05) * (t(d) / d) ** .7 * np.minimum(1, (d - t(d)) / .1)
    make("charge", put(.8, (0, whine, .8), (.66, strike((1900, 2850), .1, 50), .5)), .4)
    make("shell_insert", put(.17, (0, slide(.05, 130, 4), .4), (.045, thunk(280, .05), .7), (.048, strike((1150, 2350), .07, 85), .6),
                             (.095, strike((2700, 4100), .035, 140), .45)), .65)
    make("pump_back", put(.22, (0, strike((1500, 2600), .05, 90), .5), (.008, slide(.09, 110, 3), .9), (.095, thunk(160, .09), .9),
                          (.097, strike((700, 1650, 2900), .12, 45), .7)), .8)
    make("pump_forward", put(.22, (0, slide(.075, 130, 3), .8), (.07, thunk(135, .11), 1.0), (.072, strike((820, 2000, 3300), .15, 38, 1.0), .85)), .85)
    rustle = (lp(white(.28), 4) - lp(white(.28), 30)) * np.sin(np.pi * t(.28) / .28) ** 2 * (1 + 1.5 * np.abs(lp(white(.28), 300)) * 8)
    wav("cloth", rustle, .28)
    def hull(d): return strike((640, 1480, 2250), d, 70, .5) + thunk(300, d) * .3
    make("shell_drop", put(.34, (0, hull(.08), 1.0), (.13, hull(.07), .45), (.21, hull(.05), .22), (.26, hull(.04), .1)), .5)
    drop = sine(np.linspace(380, 1100, int(SR * .09)), .09) * env(.09, .002, 2)
    wav("water_hit", put(.38, (0, (white(.06) - lp(white(.06), 8)) * env(.06, .001, 3), .9), (.01, lp(white(.3), 7) * env(.3, .01, 3), .8),
                         (.05, drop, .45), (.17, drop[::2], .2)), .6)

def menu_sounds():
    """Interface blips and a looping minor-key pad for the title screen."""
    wav("menu_hover", sine(1500, .035) * env(.035, .002, 2), .25)
    wav("menu_click", seq(sine(900, .03) * env(.03, .001, 2), sine(600, .07) * env(.07, .001, 3)) , .45)
    length, bar = 24.0, 6.0
    out = np.zeros(int(SR * (length + 2.0)))
    hz = lambda n: 440.0 * 2 ** ((n - 69) / 12.0)
    for i, chord in enumerate(((38, 50, 57, 65), (34, 46, 58, 62), (31, 43, 55, 62), (33, 45, 57, 61))):
        d = bar + 2.0
        swell = np.minimum(1, t(d) / 2.0) * np.minimum(1, (d - t(d)) / 2.0)
        voice = sum(sine(hz(n) * k, d) * (.5 if n < 45 else .3) for n in chord for k in (1.0, 1.004))
        voice += sum(sine(hz(n) * 2.002, d) * .07 for n in chord[1:])
        voice *= 1 + .12 * np.sin(2 * np.pi * .23 * t(d))
        a = int(SR * bar * i)
        out[a:a + len(voice)] += voice * swell
        note = hz(chord[3] + 12)
        ping = (sine(note, 3.0) + sine(note * 2, 3.0) * .25) * env(3.0, .02, 4) * .55
        b = a + int(SR * 3.0)
        out[b:b + len(ping)] += ping
    n = int(SR * length)
    tail = out[n:]
    out = out[:n]
    out[:len(tail)] += tail   # the last chord rings into the first, so the loop is seamless
    wav("menu_music", out, .4)

textures(); sounds(); pbr_maps(); shotgun_sounds(); fx_assets(); icon(); intro_sounds(); reload_sounds(); menu_sounds(); print("textures and sounds written")
