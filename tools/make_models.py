"""Builds every model and animation for Dead Shift in Blender.
Run:  blender --background --python tools/make_models.py
  or: python tools/make_models.py        (with the 'bpy' pip module)
Writes editable .blend files to blender/ and game-ready .glb files to models/.
Axes (Blender): Z up. Characters face -Y. Weapon barrels point +Y.
"""
import bpy, bmesh, math, os, random
from mathutils import Vector, Matrix, Euler, Quaternion

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FPS = 30
LOC_SCALE = 1.0

# ---------------------------------------------------------------- materials
def mat(name, color, rough=0.85, metal=0.0, emit=0.0):
    m = bpy.data.materials.get(name)
    if m: return m
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes.get("Principled BSDF")
    b.inputs["Base Color"].default_value = (*color, 1)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    if emit > 0:
        b.inputs["Emission Color"].default_value = (*color, 1)
        b.inputs["Emission Strength"].default_value = emit
    return m

def M(key):
    table = {
        "skin": ((0.30, 0.34, 0.24), .8, 0, 0), "skin_dark": ((0.14, 0.13, 0.09), .8, 0, 0),
        "shirt": ((0.07, 0.12, 0.19), .95, 0, 0), "pants": ((0.055, 0.075, 0.10), .95, 0, 0),
        "boot": ((0.025, 0.02, 0.018), .7, 0, 0), "blood": ((0.12, 0.006, 0.004), .35, 0, 0),
        "bone": ((0.55, 0.48, 0.33), .6, 0, 0), "growth": ((0.35, 0.09, 0.03), .55, 0, 0),
        "glow": ((1.0, 0.38, 0.04), .4, 0, 3.0), "eye": ((1.0, 0.75, 0.2), .3, 0, 4.0),
        "steel": ((0.22, 0.23, 0.25), .38, .9, 0), "gunmetal": ((0.045, 0.05, 0.058), .42, .8, 0),
        "polymer": ((0.018, 0.019, 0.021), .6, .1, 0), "wood": ((0.16, 0.07, 0.025), .6, 0, 0),
        "wood_pale": ((0.34, 0.22, 0.10), .8, 0, 0), "rust": ((0.22, 0.07, 0.025), .8, .4, 0),
        "red": ((0.38, 0.025, 0.015), .55, .3, 0), "yellow": ((0.75, 0.46, 0.02), .55, .2, 0),
        "olive": ((0.09, 0.115, 0.04), .65, .3, 0), "fde": ((0.105, 0.088, 0.052), .55, .35, 0), "medgreen": ((0.015, 0.23, 0.07), .5, .2, 0), "teal": ((0.02, 0.17, 0.18), .5, .4, 0),
        "glove": ((0.035, 0.03, 0.024), .8, 0, 0), "sleeve": ((0.10, 0.085, 0.05), .95, 0, 0),
        "orange": ((0.8, 0.24, 0.015), .45, .4, 0), "cyan": ((0.05, 0.75, 1.0), .3, 0, 4.0),
        "arc": ((0.25, 1.0, 0.35), .3, 0, 3.5), "white": ((0.55, 0.55, 0.52), .6, 0, 0),
        "glass": ((0.015, 0.03, 0.04), .08, .6, 0), "tyre": ((0.012, 0.012, 0.012), .9, 0, 0),
        "carpaint": ((0.055, 0.10, 0.095), .45, .55, 0), "stone": ((0.045, 0.055, 0.07), .5, .7, 0),
    }
    c, r, me, e = table[key]
    return mat(key, c, r, me, e)

# ---------------------------------------------------------------- mesh builder
class Mesh:
    def __init__(self):
        self.v, self.f, self.fm, self.vb, self.smooth, self.mats = [], [], [], [], [], []

    def _add(self, verts, faces, m, bone, smooth):
        base = len(self.v)
        if m not in self.mats: self.mats.append(m)
        self.v += [tuple(p) for p in verts]
        self.vb += [bone] * len(verts)
        for face in faces:
            self.f.append([base + i for i in face])
            self.fm.append(self.mats.index(m))
            self.smooth.append(smooth)

    def box(self, c, s, m, bone="root", rot=(0, 0, 0), bevel=0.0, taper=1.0):
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1.0)
        for v in bm.verts:
            k = taper if v.co.z > 0 else 1.0
            v.co = Vector((v.co.x * s[0] * k, v.co.y * s[1] * k, v.co.z * s[2]))
        if bevel > 0:
            bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=1, affect='EDGES')
        mtx = Matrix.Translation(c) @ Euler([math.radians(a) for a in rot]).to_matrix().to_4x4()
        bm.verts.ensure_lookup_table(); bm.verts.index_update()
        self._add([mtx @ v.co for v in bm.verts], [[v.index for v in f.verts] for f in bm.faces], M(m), bone, False)
        bm.free()

    def tube(self, p0, p1, r0, r1, m, bone="root", sides=10, caps="round", smooth=True, jitter=0.0):
        p0, p1 = Vector(p0), Vector(p1)
        d = (p1 - p0); L = d.length; d.normalize()
        a = d.orthogonal().normalized(); b = d.cross(a)
        if caps == "round":
            prof = [(-0.55 * r0, r0 * 0.55), (-0.3 * r0, r0 * 0.85), (0, r0), (L * .33, r0 * .67 + r1 * .33),
                    (L * .66, r0 * .34 + r1 * .66), (L, r1), (L + 0.3 * r1, r1 * .85), (L + 0.55 * r1, r1 * .55)]
        else:
            prof = [(0, r0), (L, r1)]
        verts, faces = [], []
        for t, r in prof:
            for i in range(sides):
                ang = 2 * math.pi * i / sides
                rr = r * (1 + random.uniform(-jitter, jitter))
                verts.append(p0 + d * t + (a * math.cos(ang) + b * math.sin(ang)) * rr)
        for k in range(len(prof) - 1):
            for i in range(sides):
                j = (i + 1) % sides
                faces.append([k * sides + i, k * sides + j, (k + 1) * sides + j, (k + 1) * sides + i])
        faces.append(list(range(sides))[::-1])
        faces.append([(len(prof) - 1) * sides + i for i in range(sides)])
        self._add(verts, faces, M(m), bone, smooth)

    def cyl(self, p0, p1, r, m, bone="root", sides=12, r1=None):
        self.tube(p0, p1, r, r if r1 is None else r1, m, bone, sides, "flat", False)

    def ball(self, c, r, m, bone="root", scale=(1, 1, 1), sub=2, jitter=0.0, smooth=True):
        bm = bmesh.new()
        bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=r)
        bm.verts.index_update()
        verts = []
        for v in bm.verts:
            k = 1 + random.uniform(-jitter, jitter)
            verts.append(Vector(c) + Vector((v.co.x * scale[0], v.co.y * scale[1], v.co.z * scale[2])) * k)
        self._add(verts, [[v.index for v in f.verts] for f in bm.faces], M(m), bone, smooth)
        bm.free()

    def prism(self, profile, width, m, bone="root", bevel=0.006, x=0.0):
        """Extrude a side profile [(y, z), ...] across the X axis."""
        bm = bmesh.new()
        face = bm.faces.new([bm.verts.new((x - width / 2, y, z)) for y, z in profile])
        out = bmesh.ops.extrude_face_region(bm, geom=[face])["geom"]
        for v in [g for g in out if isinstance(g, bmesh.types.BMVert)]:
            v.co.x += width
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        if bevel > 0:
            bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=2, affect='EDGES')
        bm.verts.index_update()
        self._add([v.co.copy() for v in bm.verts], [[v.index for v in f.verts] for f in bm.faces], M(m), bone, False)
        bm.free()

    def make(self, name):
        me = bpy.data.meshes.new(name)
        me.from_pydata(self.v, [], self.f)
        for m in self.mats: me.materials.append(m)
        for p, mi, s in zip(me.polygons, self.fm, self.smooth):
            p.material_index = mi
            p.use_smooth = s
        bm = bmesh.new(); bm.from_mesh(me)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.to_mesh(me); bm.free()
        # box-projected UVs, so PBR detail maps stick to the surface while it animates
        uv = me.uv_layers.new(name="UVMap")
        for p in me.polygons:
            axis = max(range(3), key=lambda i: abs(p.normal[i]))
            a, b = [i for i in range(3) if i != axis]
            for li in p.loop_indices:
                co = me.vertices[me.loops[li].vertex_index].co
                uv.data[li].uv = (co[a] * 3.0, co[b] * 3.0)
        ob = bpy.data.objects.new(name, me)
        bpy.context.collection.objects.link(ob)
        return ob

# ---------------------------------------------------------------- rig + animation
def reset():
    FINGERS.clear(); BEND.clear(); _digits[0] = 0
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.context.scene.render.fps = FPS

def rig(name, mesh, bones):
    """bones: list of (name, head, tail, parent)"""
    arm = bpy.data.armatures.new(name + "_rig")
    ob = bpy.data.objects.new(name + "_rig", arm)
    bpy.context.collection.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.mode_set(mode='EDIT')
    have = {b[0] for b in bones}
    bones = list(bones)
    for f in FINGERS:
        if f[3] in have:
            bones.append(f); have.add(f[0])
    for bn, head, tail, parent in bones:
        eb = arm.edit_bones.new(bn)
        eb.head, eb.tail = head, tail
        if parent: eb.parent = arm.edit_bones[parent]
    bpy.ops.object.mode_set(mode='OBJECT')
    me = mesh.make(name)
    me.parent = ob
    groups = {b[0]: me.vertex_groups.new(name=b[0]) for b in bones}
    for i, bn in enumerate(mesh.vb):
        groups[bn].add([i], 1.0, 'REPLACE')
    mod = me.modifiers.new("Armature", 'ARMATURE')
    mod.object = ob
    return ob

ROLL = float(os.environ.get('ROLL', '1'))

def action(arm, name, keys):
    """keys: {bone: [(frame, (rx,ry,rz) degrees, (x,y,z) offset), ...]} in armature axes."""
    if not arm.animation_data: arm.animation_data_create()
    keys = dict(keys)
    if (name.startswith("reload") or name == "inspect") and "lhand" in keys:
        # the wrist follows the hand's own motion: it rolls and tilts into every move and settles when still
        seq = [(k[0], k[1] if len(k) > 1 else (0, 0, 0), k[2] if len(k) > 2 else (0, 0, 0)) for k in keys["lhand"]]
        seq.sort(key=lambda t: t[0])
        turned = []
        for i, (f, rot, loc) in enumerate(seq):
            if any(abs(c) > 1e-6 for c in rot):
                turned.append((f, rot, loc)); continue
            a_, b_ = seq[max(0, i - 1)], seq[min(len(seq) - 1, i + 1)]
            dt = max(1, b_[0] - a_[0])
            v = [(b_[2][c] - a_[2][c]) / dt * 30.0 for c in range(3)]      # metres per second
            roll = max(-16.0, min(16.0, -v[0] * 22.0 + v[1] * 6.0))
            tilt = max(-12.0, min(12.0, v[2] * 14.0))
            twist = max(-8.0, min(8.0, v[0] * 8.0))
            turned.append((f, (tilt * ROLL, roll * ROLL, twist * ROLL), loc))
        keys["lhand"] = turned
    last = max(k[0] for seq in keys.values() for k in seq)
    for bn, axis in BEND.items():
        if bn in keys or arm.pose.bones.get(bn) is None: continue
        mult = (1.0, 1.25, .8)[int(bn.rsplit("_", 1)[1]) % 3]
        right = bn.startswith("fr")
        if name == "idle":    # breathing: the grip eases and tightens
            curve = [(1, 0), (max(2, last // 2), 3.0), (last, 0)]
        elif name.startswith("fire"):    # recoil squeezes the hand
            curve = [(1, 0), (2, 15 if right else 7), (min(last, 9), 5), (last, 0)]
        elif name.startswith("reload") and not right:    # the support hand lets go and takes hold again
            curve = [(1, 0), (max(2, int(last * .25)), 0), (max(3, int(last * .4)), -18),
                     (max(4, int(last * .68)), -18), (max(5, int(last * .82)), 3), (last, 0)]
        elif name == "raise":    # fingers close as the weapon comes up
            curve = [(1, -20), (last, 0)]
        else:
            curve = [(1, 0), (max(2, last), 0)]
        seq, used = [], set()
        for f, deg in curve:
            if f in used: continue
            used.add(f)
            e = Quaternion(axis, math.radians(deg * mult)).to_euler('XYZ')
            seq.append((f, tuple(math.degrees(c) for c in e)))
        keys[bn] = seq
    act = bpy.data.actions.new(name)
    arm.animation_data.action = act
    for pb in arm.pose.bones:
        pb.rotation_mode = 'QUATERNION'
        rest = pb.bone.matrix_local.to_quaternion()
        inv = rest.inverted()
        seq = keys.get(pb.name, [(1, (0, 0, 0), (0, 0, 0))])
        prev = None
        for k in seq:
            frame, rot = k[0], k[1]
            loc = k[2] if len(k) > 2 else (0, 0, 0)
            q = inv @ Euler([math.radians(a) for a in rot], 'XYZ').to_quaternion() @ rest
            if prev is not None: q.make_compatible(prev)
            prev = q
            pb.rotation_quaternion = q
            pb.location = inv @ (Vector(loc) * LOC_SCALE)
            pb.keyframe_insert('rotation_quaternion', frame=frame)
            pb.keyframe_insert('location', frame=frame)
    track = arm.animation_data.nla_tracks.new()
    track.name = name
    track.strips.new(name, 1, act)
    arm.animation_data.action = None
    for pb in arm.pose.bones:
        pb.rotation_quaternion = (1, 0, 0, 0); pb.location = (0, 0, 0)

def inspect_anim(sc=1.0, push=0.0):
    """A long look at the weapon: turn it over, check both sides and the top, hold it back up."""
    arm = next((o for o in bpy.data.objects if o.type == 'ARMATURE'), None)
    if arm is None or arm.pose.bones.get("gun") is None or arm.pose.bones.get("lhand") is None:
        return
    n = 96
    # long guns swing their stock through the camera: turn less, push the gun out ahead
    gun = keys(n, (0, Z, Z), (.14, (-6, 8, 6), (-.02, .03, .05)), (.30, (-8, 62, 16), (-.045, .05, .08)),
               (.46, (6, -58, -22), (.02, .05, .08)), (.62, (-18, 12, 32), (-.01, .05, .07)),
               (.78, (-10, 4, 6), (-.01, .03, .04)), (.90, (3, 0, -2), (0, .0, .01)), (1, Z, Z))
    gun = [(f, r, (l[0], l[1], l[2] - push * math.sin(math.pi * f / n))) for f, r, l in gun]
    gun = [(f, tuple(c * sc for c in r), l) for f, r, l in gun]
    lh = keys(n, (0, Z, Z), (.14, Z, (-.01, -.02, -.02)), (.30, Z, (-.02, -.03, -.03)), (.46, Z, (-.02, -.05, -.03)),
              (.62, Z, (-.03, -.04, -.04)), (.78, Z, (-.01, -.02, -.01)), (1, Z, Z))
    k = {"gun": gun, "lhand": lh}
    if arm.pose.bones.get("load") is not None:      # the shotgun's loose shell stays out of sight
        away = tuple(b - r for b, r in zip(SHELL_AWAY, SHELL_REST))
        k["load"] = [(1, Z, away)]
    action(arm, "inspect", k)

def save(name):
    if name in ("pistol", "smg", "hk433", "shotgun", "ssg", "arcrifle"):
        inspect_anim(*{"shotgun": (.4, .1), "ssg": (.45, .09), "arcrifle": (.7, .05), "hk433": (.8, .03)}.get(name, (1.0, 0.0)))
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(ROOT, "blender", name + ".blend"), compress=True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(ROOT, "models", name + ".glb"),
                              export_format='GLB', export_yup=True,
                              export_animation_mode='NLA_TRACKS', export_force_sampling=True)
    print("built", name)

def static(name, mesh):
    mesh.make(name); save(name)

# ---------------------------------------------------------------- infected
def humanoid_bones(w=1.0):
    b = [("root", (0, 0, 0), (0, .2, 0), None),
         ("hips", (0, 0, 0.95), (0, 0, 1.10), "root"),
         ("spine", (0, 0, 1.10), (0, 0, 1.32), "hips"),
         ("chest", (0, 0, 1.32), (0, 0, 1.55), "spine"),
         ("head", (0, 0, 1.58), (0, 0, 1.82), "chest")]
    for s, x in (("L", 1), ("R", -1)):
        b += [("upperarm." + s, (x * .23 * w, 0, 1.48), (x * .27 * w, 0, 1.18), "chest"),
              ("forearm." + s, (x * .27 * w, 0, 1.18), (x * .29 * w, -.02, 0.88), "upperarm." + s),
              ("thigh." + s, (x * .11 * w, 0, 0.95), (x * .12 * w, -.01, 0.52), "hips"),
              ("shin." + s, (x * .12 * w, -.01, 0.52), (x * .12 * w, 0, 0.08), "thigh." + s)]
    return b

def humanoid_anims(arm, heavy=False):
    k = 0.65 if heavy else 1.0
    def cyc(n, amp_leg, knee, lean, arm_base, arm_sw, bob, name):
        keys = {}
        def add(bone, f, r, l=(0, 0, 0)): keys.setdefault(bone, []).append((f, r, l))
        for i in range(9):
            t = i / 8.0; f = 1 + t * n
            s = math.sin(2 * math.pi * t); c = math.cos(2 * math.pi * t)
            add("thigh.L", f, (-amp_leg * s - 5, 0, 0)); add("thigh.R", f, (amp_leg * s * .75 - 5, 0, 0))
            add("shin.L", f, (max(0, c) * knee + 8, 0, 0)); add("shin.R", f, (max(0, -c) * knee * .7 + 12, 0, 0))
            add("hips", f, (0, s * 4, s * 6), (s * .02, 0, abs(c) * bob - bob - .02))
            add("spine", f, (lean, -s * 4, -s * 5)); add("chest", f, (lean * .6, 0, -s * 4))
            add("head", f, (-lean * .8, 12 + s * 7, c * 5))
            add("upperarm.L", f, (arm_base + arm_sw * s, 0, -6)); add("upperarm.R", f, (arm_base * .75 - arm_sw * s, 0, 8))
            add("forearm.L", f, (-18 - 8 * c, 0, 0)); add("forearm.R", f, (-35 + 8 * s, 0, 0))
        action(arm, name, keys)
    cyc(36, 24 * k, 40, 12, -62 * k, 8, .035, "walk")
    cyc(20, 48 * k, 80, 24, -35, 55, .09, "run")
    idle = {"spine": [(1, (8, 0, 0)), (30, (12, 3, 4)), (60, (8, 0, 0))],
            "head": [(1, (-5, 12, 0)), (20, (0, 18, 8)), (40, (-8, 6, -6)), (60, (-5, 12, 0))],
            "upperarm.L": [(1, (-18, 0, -6)), (30, (-26, 0, -6)), (60, (-18, 0, -6))],
            "upperarm.R": [(1, (-10, 0, 8)), (30, (-5, 0, 8)), (60, (-10, 0, 8))]}
    action(arm, "idle", idle)
    atk = {"spine": [(1, (10, 0, 0)), (8, (-10, 0, -18)), (14, (32, 0, 20)), (24, (10, 0, 0))],
           "upperarm.L": [(1, (-60, 0, 0)), (8, (-140, 0, -25)), (14, (-55, 0, 18)), (24, (-60, 0, 0))],
           "upperarm.R": [(1, (-50, 0, 0)), (8, (-130, 0, 30)), (14, (-45, 0, -20)), (24, (-50, 0, 0))],
           "forearm.L": [(1, (-20, 0, 0)), (8, (-55, 0, 0)), (14, (-8, 0, 0)), (24, (-20, 0, 0))],
           "forearm.R": [(1, (-25, 0, 0)), (8, (-60, 0, 0)), (14, (-8, 0, 0)), (24, (-25, 0, 0))],
           "head": [(1, (0, 10, 0)), (14, (-22, 0, 0)), (24, (0, 10, 0))]}
    action(arm, "attack", atk)
    climb = {"hips": [(1, (10, 0, 0)), (10, (35, 0, 0), (0, 0, .35)), (22, (40, 0, 0), (0, -.1, .45)), (33, (0, 0, 0))],
             "thigh.L": [(1, (0, 0, 0)), (10, (-100, 0, 0)), (22, (-50, 0, 0)), (33, (0, 0, 0))],
             "shin.L": [(1, (0, 0, 0)), (10, (95, 0, 0)), (33, (0, 0, 0))],
             "thigh.R": [(1, (0, 0, 0)), (10, (20, 0, 0)), (22, (-95, 0, 0)), (33, (0, 0, 0))],
             "shin.R": [(1, (0, 0, 0)), (22, (100, 0, 0)), (33, (0, 0, 0))],
             "upperarm.L": [(1, (-90, 0, 0)), (10, (-65, 0, -20)), (33, (-60, 0, 0))],
             "upperarm.R": [(1, (-90, 0, 0)), (10, (-65, 0, 20)), (33, (-50, 0, 0))]}
    action(arm, "climb", climb)

def build_infected(name, heavy=False):
    reset(); random.seed(7 if not heavy else 11)
    m = Mesh(); w = 1.45 if heavy else 1.0; g = 1.5 if heavy else 1.0
    # torso
    m.tube((0, 0, .93), (0, 0, 1.10), .145 * g, .125 * g, "pants", "hips", 12)
    m.tube((0, 0, 1.12), (0, -.01, 1.30), .125 * g, .15 * g, "shirt", "spine", 12, jitter=.06)
    m.tube((0, -.01, 1.34), (0, 0, 1.47), .17 * g, .175 * g, "shirt", "chest", 12, jitter=.04)
    for x in (1, -1):
        m.ball((x * .15 * w, 0, 1.46), .09 * g, "shirt", "chest")
    m.box((0, 0, .99), (.31 * g, .24 * g, .055), "boot", "hips", bevel=.01)
    # ripped chest wound with ribs
    m.ball((.05, -.15 * g, 1.32), .07 * g, "blood", "chest", (1, .45, 1.4), jitter=.2)
    for i in range(3):
        m.tube((.0, -.18 * g, 1.27 + i * .045), (.11, -.165 * g, 1.285 + i * .045), .009, .007, "bone", "chest", 6)
    # neck + head
    m.tube((0, 0, 1.52), (0, -.015, 1.62), .062 * g, .055 * g, "skin", "chest", 10)
    m.ball((0, -.02, 1.70), .115, "skin", "head", (.95, 1.0, 1.12), 3, .035)
    m.box((0, -.105, 1.625), (.10, .06, .045), "skin_dark", "head", rot=(18, 0, 0), bevel=.012)
    m.box((0, -.122, 1.652), (.072, .02, .022), "blood", "head")
    for i in range(5):
        m.box((-.028 + i * .014, -.133, 1.66 - (i % 2) * .006), (.008, .008, .018), "bone", "head")
    for x in (.04, -.04):
        m.ball((x, -.115, 1.722), .026, "skin_dark", "head", (1, .6, .8))
        m.ball((x, -.132, 1.722), .012, "eye", "head")
    m.box((0, -.115, 1.752), (.15, .035, .022), "skin", "head", rot=(-12, 0, 0), bevel=.008)
    m.tube((0, -.12, 1.715), (0, -.14, 1.68), .012, .018, "skin", "head", 8)
    # parasitic growth: the original "bloom" that drives the infected
    for c, r in [((.07, .03, 1.79), .062), ((.02, .08, 1.76), .048), ((.12, .01, 1.72), .04),
                 ((.19 * w, .03, 1.52), .085 * g), ((.13 * w, .09, 1.45), .065 * g), ((.25 * w, .02, 1.45), .05 * g)]:
        bone = "head" if c[2] > 1.6 else "chest"
        m.ball(c, r, "growth", bone, jitter=.22)
        m.ball((c[0] + r * .5, c[1] - r * .1, c[2] + r * .65), r * .34, "glow", bone)
    for i in range(4):
        a = (.17 * w + i * .025, .03, 1.57)
        m.tube(a, (a[0] + .06 + i * .02, a[1] + .05 * (i - 1.5), a[2] + .16 - i * .02), .014 * g, .002, "growth", "chest", 6)
    # limbs
    for s, x in (("L", 1), ("R", -1)):
        sh = (x * .23 * w, 0, 1.46); el = (x * .27 * w, 0, 1.18); wr = (x * .29 * w, -.02, .90)
        m.tube(sh, el, .062 * g, .047 * g, "shirt" if s == "L" else "skin", "upperarm." + s, 10, jitter=.05)
        m.tube(el, wr, .046 * g, .032 * g, "skin", "forearm." + s, 10, jitter=.08)
        m.box((x * .292 * w, -.025, .845), (.04 * g, .085 * g, .10), "skin_dark", "forearm." + s, bevel=.012)
        for i in range(3):
            fy = -.06 + i * .033
            m.tube((x * .292 * w, fy * g, .80), (x * .29 * w, (fy - .035) * g, .715), .013 * g, .003, "skin_dark", "forearm." + s, 6)
        hip = (x * .11 * w, 0, .93); kn = (x * .12 * w, -.01, .52); an = (x * .12 * w, 0, .12)
        m.tube(hip, kn, .09 * g, .065 * g, "pants", "thigh." + s, 10, jitter=.05)
        m.tube(kn, an, .064 * g, .048 * g, "pants", "shin." + s, 10, jitter=.05)
        m.box((x * .12 * w, -.045, .055), (.12 * g, .25 * g, .11), "boot", "shin." + s, bevel=.03)
    m.ball((-.27 * w, -.03, 1.20), .045 * g, "blood", "upperarm.R", jitter=.3)
    if heavy:  # scavenged riot armour
        m.box((0, -.25, 1.32), (.40, .07, .36), "gunmetal", "chest", bevel=.025)
        m.box((0, -.29, 1.36), (.20, .03, .06), "yellow", "chest")
        m.box((-.34, 0, 1.54), (.24, .28, .10), "rust", "chest", rot=(0, -20, 0), bevel=.025)
        m.box((0, -.16, 1.80), (.22, .03, .07), "gunmetal", "head", bevel=.01)
        for s, x in (("L", 1), ("R", -1)):
            m.box((x * .17, -.13, .35), (.15, .06, .26), "gunmetal", "shin." + s, bevel=.015)
    k = 1.2 if heavy else 1.0
    m.v = [tuple(c * k for c in p) for p in m.v]
    a = rig(name, m, [(n, Vector(h) * k, Vector(t) * k, par) for n, h, t, par in humanoid_bones(w)])
    global LOC_SCALE
    LOC_SCALE = k
    humanoid_anims(a, heavy)
    LOC_SCALE = 1.0
    save(name)

def build_mite():
    reset(); random.seed(3)
    m = Mesh()
    m.ball((0, 0, .20), .17, "growth", "body", (1, 1.15, .72), 3, .07)
    m.ball((0, .12, .27), .09, "growth", "body", jitter=.2)
    for c in [(.06, .06, .31), (-.07, .01, .30), (0, .14, .34)]:
        m.ball(c, .033, "glow", "body")
    m.ball((0, -.18, .19), .075, "skin_dark", "body", (1, .9, .8))
    for x in (.03, -.03): m.ball((x, -.245, .21), .014, "eye", "body")
    for x in (1, -1):
        m.tube((x * .04, -.23, .17), (x * .02, -.31, .09), .016, .002, "bone", "body", 6)
    bones = [("root", (0, 0, 0), (0, .1, 0), None), ("body", (0, 0, .2), (0, -.15, .2), "root")]
    legs = []
    for s, x in (("L", 1), ("R", -1)):
        for i, y in enumerate((-.10, .01, .12)):
            n = "leg%s%d" % (s, i)
            hip = (x * .12, y, .18); knee = (x * .27, y * 1.6, .31); foot = (x * .37, y * 2.1, .0)
            bones.append((n, hip, knee, "body"))
            m.tube(hip, knee, .028, .02, "skin_dark", n, 7)
            m.tube(knee, foot, .022, .003, "bone", n, 7)
            legs.append((n, i, x))
    a = rig("mite", m, bones)
    walk = {}
    for n, i, x in legs:
        ph = (i % 2) * math.pi + (0 if x > 0 else math.pi)
        walk[n] = [(1 + t * 2, (0, -x * max(0, math.sin(ph + t * math.pi / 3)) * 22, math.cos(ph + t * math.pi / 3) * 24 * x)) for t in range(7)]
    walk["body"] = [(1, (0, 0, 0)), (4, (0, 4, 0), (0, 0, .02)), (7, (0, 0, 0)), (10, (0, -4, 0), (0, 0, .02)), (13, (0, 0, 0))]
    action(a, "walk", walk)
    leap = {"body": [(1, (0, 0, 0)), (5, (18, 0, 0), (0, .05, -.05)), (10, (-35, 0, 0), (0, -.1, .08)), (18, (0, 0, 0))]}
    for n, i, x in legs:
        leap[n] = [(1, (0, 0, 0)), (5, (0, x * 14, 0)), (10, (0, -x * 40, (i - 1) * 28 * x)), (18, (0, 0, 0))]
    action(a, "attack", leap)
    save("mite")

# ---------------------------------------------------------------- the player
def build_player():
    """The night-shift worker. "legs" is what you see looking down; "upper" only casts a shadow."""
    reset(); random.seed(5)
    low, up = Mesh(), Mesh()
    low.tube((0, 0, .93), (0, 0, 1.09), .135, .125, "pants", "hips", 14)
    low.cyl((0, 0, 1.07), (0, 0, 1.13), .128, "orange", "hips", 14)            # hem of the hi-vis vest
    low.cyl((0, 0, 1.09), (0, 0, 1.108), .131, "white", "hips", 14)
    up.tube((0, 0, 1.13), (0, 0, 1.28), .128, .142, "orange", "spine", 14)
    low.box((0, 0, 1.005), (.29, .25, .052), "boot", "hips", bevel=.012)       # tool belt
    low.box((0, -.132, 1.005), (.05, .015, .038), "steel", "hips", bevel=.004)
    for x in (.145, -.145):
        low.box((x, -.03, .965), (.06, .10, .11), "boot", "hips", bevel=.016)
    for s, x in (("L", 1), ("R", -1)):
        hip, knee, ankle = (x * .105, 0, .94), (x * .12, -.01, .52), (x * .12, 0, .14)
        low.tube(hip, knee, .087, .064, "pants", "thigh." + s, 12)
        low.box((x * .113, -.062, .73), (.105, .035, .14), "pants", "thigh." + s, bevel=.014)   # cargo pocket
        low.tube(knee, ankle, .062, .050, "pants", "shin." + s, 12)
        low.box((x * .12, -.062, .53), (.10, .03, .11), "polymer", "shin." + s, bevel=.012)     # knee pad
        low.cyl((x * .12, -.003, .09), (x * .12, 0, .23), .060, "boot", "shin." + s, 12)
        low.box((x * .12, -.045, .062), (.115, .23, .085), "boot", "shin." + s, bevel=.032)
        low.box((x * .12, -.045, .014), (.124, .245, .028), "tyre", "shin." + s, bevel=.006)
        sh, el, wr = (x * .22, 0, 1.45), (x * .27, 0, 1.18), (x * .29, -.02, .90)
        up.tube(sh, el, .062, .048, "sleeve", "upperarm." + s, 10)
        up.tube(el, wr, .047, .034, "sleeve", "forearm." + s, 10)
        up.box((x * .292, -.025, .85), (.045, .08, .095), "glove", "forearm." + s, bevel=.016)
    up.tube((0, 0, 1.31), (0, 0, 1.46), .145, .160, "orange", "chest", 14)
    for x in (.14, -.14):
        up.ball((x, 0, 1.45), .09, "sleeve", "chest")
    up.tube((0, 0, 1.52), (0, 0, 1.62), .055, .052, "skin_dark", "chest", 10)
    up.ball((0, -.01, 1.70), .105, "skin_dark", "head", (.95, 1.0, 1.1), 3)
    up.ball((0, 0, 1.76), .125, "yellow", "head", (1, 1.08, .72), 3)           # hard hat
    up.cyl((0, -.01, 1.745), (0, -.01, 1.757), .145, "yellow", "head", 16)
    bones = humanoid_bones(1.0)
    a = rig("legs", low, bones)
    me = up.make("upper")
    me.parent = a
    groups = {b[0]: me.vertex_groups.new(name=b[0]) for b in bones}
    for i, bn in enumerate(up.vb):
        groups[bn].add([i], 1.0, 'REPLACE')
    me.modifiers.new("Armature", 'ARMATURE').object = a
    # arms held forward as if shouldering a gun (seen only as a shadow)
    arms = {"upperarm.L": (-48, 0, -12), "upperarm.R": (-30, 0, 10), "forearm.L": (-40, 0, -20), "forearm.R": (-62, 0, 18)}
    def hold(n): return {k: [(1, v), (n, v)] for k, v in arms.items()}
    idle = hold(61)
    idle["spine"] = [(1, Z), (30, (1.2, 0, 0)), (61, Z)]
    action(a, "idle", idle)
    for name, n, swing, knee, bob, lean in (("walk", 30, 26, 44, .028, 2), ("run", 20, 40, 78, .055, 5)):
        k = hold(n + 1)
        def add(bone, f, r, l=Z): k.setdefault(bone, []).append((f, r, l))
        for i in range(13):
            t = i / 12.0; f = 1 + t * n
            sn, cs = math.sin(2 * math.pi * t), math.cos(2 * math.pi * t)
            add("thigh.L", f, (-swing * sn - 3, 0, 0)); add("thigh.R", f, (swing * sn - 3, 0, 0))
            add("shin.L", f, (max(0, cs) * knee + 4, 0, 0)); add("shin.R", f, (max(0, -cs) * knee + 4, 0, 0))
            add("hips", f, (0, 0, sn * 4), (0, 0, abs(cs) * bob - bob))
            add("spine", f, (lean, 0, -sn * 4))
        action(a, name, k)
    jump = hold(16)
    jump.update({"thigh.L": [(1, Z), (9, (-48, 0, 0)), (16, (-38, 0, 0))], "shin.L": [(1, Z), (9, (72, 0, 0)), (16, (60, 0, 0))],
                 "thigh.R": [(1, Z), (9, (-14, 0, 0)), (16, (-8, 0, 0))], "shin.R": [(1, Z), (9, (46, 0, 0)), (16, (36, 0, 0))]})
    action(a, "jump", jump)
    # crouching: hips down, knees folded, back leaned; the crouch walk shuffles with a shorter stride
    def squat(n, swing, bob):
        k = hold(n + 1)
        def add(bone, f, r, l=Z): k.setdefault(bone, []).append((f, r, l))
        for i in range(13):
            t = i / 12.0; f = 1 + t * n
            sn, cs = math.sin(2 * math.pi * t), math.cos(2 * math.pi * t)
            add("thigh.L", f, (-72 - swing * sn, 0, 0)); add("thigh.R", f, (-72 + swing * sn, 0, 0))
            add("shin.L", f, (112 + max(0, cs) * swing * .6, 0, 0)); add("shin.R", f, (112 + max(0, -cs) * swing * .6, 0, 0))
            add("hips", f, (0, 0, sn * 2 if swing else 0), (0, .02, -.40 + abs(cs) * bob))
            add("spine", f, (14, 0, -sn * 2 if swing else 0))
        return k
    action(a, "crouch", squat(61, 0, 0))
    action(a, "crouch_walk", squat(36, 14, .015))
    save("player")

# ---------------------------------------------------------------- first person weapons
FINGERS = []   # (bone, head, tail, parent): every articulated finger segment of the model being built
BEND = {}      # finger bone -> the axis it curls about (armature space)
_digits = [0]

def digit(m, pts, r, bone):
    """A finger or thumb as a chain of rounded joints, thinning to the tip. On the hands (bone gun or
    lhand) every segment gets its own bone, so the joints can bend."""
    segs = list(zip(pts, pts[1:]))
    if bone not in ("gun", "lhand"):
        for i, (p, q) in enumerate(segs):
            m.tube(p, q, r * (1 - .09 * i), r * (1 - .09 * (i + 1)), "glove", bone, 8)
        return
    _digits[0] += 1
    prefix = "fr" if bone == "gun" else "fl"
    dirs = [(Vector(q) - Vector(p)).normalized() for p, q in segs]
    parent, axis = bone, Vector((1, 0, 0))
    for i, (p, q) in enumerate(segs):
        a = dirs[i - 1].cross(dirs[i]) if i > 0 else (dirs[0].cross(dirs[1]) if len(dirs) > 1 else Vector())
        axis = a.normalized() if a.length > 1e-4 else axis
        name = "%s%d_%d" % (prefix, _digits[0], i)
        m.tube(p, q, r * (1 - .09 * i), r * (1 - .09 * (i + 1)), "glove", name, 8)
        m.ball(p, r * (1 - .09 * i) * .98, "glove", name, sub=1)
        FINGERS.append((name, tuple(p), tuple(q), parent)); BEND[name] = axis.copy()
        parent = name

def forearm(m, heel, wrist, side, bone):
    elbow = (wrist[0] + .235 * side, wrist[1] - .41, wrist[2] - .32)
    m.tube(heel, wrist, .030, .031, "glove", bone, 10)
    m.tube(wrist, elbow, .042, .082, "sleeve", bone, 10)

def grip_hand(m, fingers, w, back, top, trigger=None, knuckle=None, bone="gun"):
    """Right hand wrapped around a grip of half width w.
    fingers: [(y, z)] on the front strap, below the trigger guard.  back: (y, z) of the back strap.
    top: height the thumb passes over the back of the grip.
    trigger: (y, z) of the finger face; the last joint rides the trigger bone."""
    side = w + .010
    by, bz = back
    for y, z in fingers:
        digit(m, [(side, y - .030, z), (side - .004, y + .004, z), (.002, y + .012, z - .002), (-side + .003, y - .006, z - .004)], .0108, bone)
    ky = sum(f[0] for f in fingers) / len(fingers) - .030
    kz = sum(f[1] for f in fingers) / len(fingers)
    # palm along the right side and the heel behind the back strap
    m.tube((side + .002, by + .012, bz - .004), (side, ky, kz + .006), .017, .014, "glove", bone, 10)
    m.tube((side + .001, by + .012, bz + .010), (side - .002, ky, fingers[0][1] + .008), .014, .012, "glove", bone, 10)
    m.tube((.008, by - .008, top - .008), (.010, by - .006, bz - .030), .019, .022, "glove", bone, 10)
    # thumb over the top of the grip and forward along the left side
    digit(m, [(side - .006, by + .004, top - .004), (0, by - .004, top + .008), (-side, by + .024, top + .002), (-side + .002, by + .056, top)], .0125, bone)
    if trigger:
        ty, tz = trigger
        k = knuckle
        mid = (side - .004, ty - .012, tz + .002)
        digit(m, [(side + .001, k[0], k[1]), mid], .0108, bone)
        digit(m, [mid, (.010, ty + .006, tz - .002), (.000, ty + .004, tz - .003)], .0096, "trigger")
    else:
        y, z = fingers[0][0] + .006, fingers[0][1] + .026
        digit(m, [(side, y - .030, z), (side - .004, y + .004, z), (.002, y + .012, z), (-side + .003, y - .006, z)], .0108, bone)
    forearm(m, (.012, by - .006, bz - .022), (.030, by - .050, bz - .048), 1, bone)

def post_hand(m, y, top, bottom, r, bone="lhand"):
    """Left hand closed around a vertical handle: fingers round the front, thumb round the back."""
    mid = (top + bottom) / 2
    for i in range(4):
        z = top - .016 - i * .021
        digit(m, [(-r - .017, y - .012, z), (-r - .009, y + r * .9, z), (.002, y + r + .011, z), (r + .010, y + r * .6, z)], .0102, bone)
    m.box((-r - .020, y - .020, mid + .002), (.026, .050, .098), "glove", bone, bevel=.011)
    digit(m, [(-r - .018, y - .036, top - .012), (-r + .002, y - r - .014, top - .016), (r + .006, y - r * .3, top - .016)], .0125, bone)
    forearm(m, (-r - .024, y - .040, mid), (-r - .040, y - .085, mid - .014), -1, bone)

def support_hand(m, y, bottom, w, x=0.0, bone="lhand"):
    """Left hand cradling a forend from below: fingers up the far side, thumb on the near side."""
    z = bottom - .013
    m.box((x - .002, y, z), (w * 1.7, .084, .027), "glove", bone, bevel=.012)
    for i in range(4):
        fy = y + .031 - i * .0205
        digit(m, [(x + w * .5, fy, z), (x + w + .008, fy + .002, bottom + .002), (x + w + .006, fy + .003, bottom + .026), (x + w - .006, fy + .004, bottom + .040)], .0102, bone)
    digit(m, [(x - w * .6, y - .030, z), (x - w - .008, y - .002, bottom + .004), (x - w - .007, y + .030, bottom + .018), (x - w - .004, y + .054, bottom + .022)], .0128, bone)
    forearm(m, (x - w * .35, y - .030, z - .002), (x - w - .012, y - .074, z - .018), -1, bone)

def cup_hand(m, fingers, w, bone="lhand"):
    """Two-handed pistol hold: the left fingers close over the right ones."""
    side = w + .016
    for y, z in fingers:
        digit(m, [(-side, y - .032, z - .008), (-side + .004, y + .016, z - .010), (.002, y + .031, z - .010), (side - .004, y + .012, z - .011)], .0108, bone)
    ky = sum(f[0] for f in fingers) / len(fingers) - .032
    kz = sum(f[1] for f in fingers) / len(fingers)
    m.tube((-side - .002, ky - .028, kz - .018), (-side, ky, kz - .006), .019, .015, "glove", bone, 10)
    digit(m, [(-side, ky - .020, kz + .014), (-side + .001, ky + .016, kz + .040), (-side + .003, ky + .052, kz + .046)], .0122, bone)
    forearm(m, (-side - .004, ky - .028, kz - .020), (-side - .018, ky - .066, kz - .046), -1, bone)

def trigger_blade(m, y, top, drop=.026):
    """A curved steel trigger hanging from (y, top)."""
    m.prism([(y - .001, top), (y + .007, top), (y + .002, top - drop * .45), (y + .001, top - drop * .75),
             (y + .005, top - drop), (y - .002, top - drop - .002), (y - .005, top - drop * .65), (y - .003, top - drop * .35)],
            .0075, "steel", "trigger", .0012)

def guard(m, pts, mat_name="gunmetal", r=.0036):
    for p, q in zip(pts, pts[1:]):
        m.tube((0, p[0], p[1]), (0, q[0], q[1]), r, r, mat_name, "gun", 8)

PULL = (-20, 0, 0)   # trigger rotation when squeezed

def weapon_rig(name, m, extra):
    bones = [("root", (0, 0, 0), (0, .1, 0), None), ("gun", (0, 0, 0), (0, .15, 0), "root"),
             ("lhand", (-.02, .15, -.05), (-.02, .25, -.05), "gun")]
    bones += [(n, h, (h[0], h[1] + .08, h[2]), "gun") for n, h in extra]
    return rig(name, m, bones)

Z = (0, 0, 0)

def keys(n, *seq):
    """seq: (fraction of n, rotation, offset)"""
    return [(max(1, round(n * t)), r, l) for t, r, l in seq]

def common_anims(a, extra_idle=None):
    idle = {"gun": [(1, Z), (30, (.7, 0, 0), (0, 0, .004)), (60, Z)]}
    action(a, "idle", idle)
    action(a, "raise", {"gun": [(1, (-45, 0, 0), (0, -.08, -.25)), (8, (4, 0, 0)), (12, Z)]})

def build_pistol():
    reset(); m = Mesh()
    # slide with serrations, ejection port, barrel hood and sights
    m.prism([(-.066, .012), (.188, .012), (.200, .022), (.200, .050), (.188, .062), (-.058, .062), (-.066, .052)], .033, "gunmetal", "slide", .004)
    for i in range(7):
        for x in (.0172, -.0172):
            m.box((x, -.050 + i * .008, .037), (.0016, .0035, .036), "polymer", "slide")
    m.box((.0170, .042, .052), (.0014, .052, .018), "polymer", "slide")
    m.box((.0105, .040, .0625), (.012, .050, .0016), "steel", "slide")
    m.prism([(.180, .060), (.192, .060), (.190, .072), (.184, .072)], .007, "polymer", "slide", .001)
    m.box((.0045, .193, .0668), (.0016, .001, .004), "white", "slide")
    for x in (.0095, -.0095):
        m.prism([(-.056, .060), (-.038, .060), (-.042, .075), (-.056, .075)], .008, "polymer", "slide", .001, x=x)
    m.cyl((0, .150, .037), (0, .205, .037), .0095, "steel", "gun", 16)
    m.cyl((0, .2045, .037), (0, .2062, .037), .0062, "polymer", "gun", 14)
    # frame, rail, grip
    m.prism([(-.062, -.012), (.186, -.012), (.190, .004), (.186, .012), (-.066, .012), (-.084, .004), (-.076, -.006)], .029, "polymer", "gun", .003)
    for i in range(3):
        m.box((0, .125 + i * .018, -.014), (.027, .008, .004), "polymer", "gun")
    m.prism([(-.060, -.010), (.010, -.010), (.001, -.040), (-.006, -.062), (-.022, -.133), (-.086, -.128),
             (-.078, -.085), (-.070, -.045), (-.078, -.012)], .031, "polymer", "gun", .008)
    for x in (.0165, -.0165):
        m.prism([(-.058, -.030), (-.012, -.032), (-.030, -.118), (-.074, -.115)], .003, "gunmetal", "gun", .001, x=x)
    for x in (.018,):
        m.cyl((x - .002, -.028, -.012), (x + .002, -.028, -.012), .0045, "steel", "gun", 10)
    m.box((-.0172, .030, .004), (.004, .042, .006), "steel", "gun", bevel=.001)
    # trigger guard, trigger, hammer
    guard(m, [(.008, -.012), (.058, -.014), (.056, -.047), (.004, -.049)], "polymer")
    trigger_blade(m, .024, -.012)
    m.prism([(-.072, .030), (-.062, .030), (-.064, .056), (-.078, .062), (-.080, .052)], .008, "steel", "hammer", .0015)
    # magazine
    m.prism([(-.048, -.022), (-.006, -.022), (-.030, -.131), (-.074, -.129)], .020, "steel", "mag", .002)
    m.prism([(-.084, -.130), (-.020, -.135), (-.022, -.150), (-.086, -.145)], .033, "gunmetal", "mag", .003)
    m.cyl((0, -.034, -.022), (0, -.012, -.022), .0058, "yellow", "mag", 10)
    front = [(-.004, -.061), (-.011, -.083), (-.016, -.105)]
    grip_hand(m, front, .016, (-.076, -.072), -.020, trigger=(.029, -.030), knuckle=(-.046, -.036))
    cup_hand(m, front, .016)
    a = weapon_rig("pistol", m, [("slide", (0, .05, .037)), ("mag", (0, -.04, -.09)),
                                 ("trigger", (0, .026, -.012)), ("hammer", (0, -.068, .032))])
    common_anims(a)
    back = (0, -.048, 0)
    cocked = (34, 0, 0)
    action(a, "idle_empty", {"gun": [(1, Z), (30, (.7, 0, 0), (0, 0, .004)), (60, Z)],
                             "slide": [(1, Z, back)], "hammer": [(1, cocked)]})
    kick = [(1, Z), (3, (14, 0, -2), (0, -.045, .018)), (5, (8, 0, 0), (0, -.025, .008)), (10, Z)]
    action(a, "fire", {"gun": kick, "slide": [(1, Z), (3, Z, back), (6, Z)], "hammer": [(1, Z), (3, cocked), (6, Z)],
                       "trigger": [(1, Z), (2, PULL), (7, Z)]})
    action(a, "fire_last", {"gun": kick, "slide": [(1, Z), (3, Z, back), (10, Z, back)], "hammer": [(1, Z), (3, cocked), (10, cocked)],
                            "trigger": [(1, Z), (2, PULL), (7, Z)]})
    for empty in (False, True):
        n = 52 if empty else 44
        axis = lambda d, extra=(0, 0, 0): (extra[0], -.22 * d + extra[1], -d + extra[2])
        tilt = ((22, 36, 8), (-.055, .035, .095))
        k = {"gun": keys(n, (0, Z, Z), (.12, *tilt), (.16, (26, 42, 8), (-.055, .035, .095)), (.20, *tilt),
                         (.58, (25, 34, 7), (-.055, .035, .10)), (.63, (17, 32, 6), (-.055, .035, .118)), (.68, *tilt),
                         (.80, (6, -8, 2), Z), (.84 if empty else .86, (12, -4, 0), (0, -.012, .006)), (.94, Z, Z)),
             # old magazine drops free, a fresh one comes up from the belt
             "mag": keys(n, (0, Z, Z), (.12, Z, Z), (.20, (4, 0, 0), axis(.07)), (.30, (50, 20, 0), (-.02, -.12, -.60)),
                         (.31, Z, (-.10, -.12, -.52)), (.47, (0, 0, 0), axis(.12, (-.012, 0, 0))), (.56, Z, axis(.07)),
                         (.63, Z, Z), (1, Z, Z)),
             "lhand": keys(n, (0, Z, Z), (.12, Z, (-.03, -.05, -.07)), (.30, Z, (-.088, -.17, -.52)), (.47, Z, axis(.12, (.0, -.01, -.045))),
                           (.56, Z, axis(.07, (0, -.01, -.05))), (.63, Z, (.012, -.01, -.048)), (.70, Z, (.0, -.02, -.055)), (.88, Z, Z), (1, Z, Z))}
        if empty:
            k["slide"] = keys(n, (0, Z, back), (.82, Z, back), (.86, Z, Z), (1, Z, Z))
            k["hammer"] = [(1, cocked)]
        action(a, "reload_empty" if empty else "reload", k)
    save("pistol")

def box_mag_reload(a, grab, handle, travel=.085):
    """reload / reload_empty for a box magazine gun. grab and handle are left hand offsets to the
    magazine and the cocking handle, travel is how far the handle is racked."""
    pulled = (0, -.01, -.14)
    for empty in (False, True):
        n = 72 if empty else 60
        e = (lambda t: t * 60 / 72) if empty else (lambda t: t)
        tilt = ((12, 24, 9), (-.05, .02, .09))
        gun = [(0, Z, Z), (e(.13), *tilt), (e(.22), (14, 28, 10), (-.05, .02, .09)), (e(.62), *tilt),
               (e(.72), (9, 22, 7), (-.05, .02, .11)), (e(.78), *tilt)]
        mag = [(0, Z, Z), (e(.18), Z, Z), (e(.28), (-12, 0, 0), pulled), (e(.34), (35, 18, 6), (-.03, -.04, -.45)), (e(.40), (80, 40, 10), (-.05, -.08, -1.1)),
               (e(.405), Z, (-.14, -.10, -.55)), (e(.60), (-16, 0, 0), (-.01, .0, -.17)), (e(.70), (-10, 0, 0), (0, .0, -.04)),
               (e(.75), Z, Z), (1, Z, Z)]
        add = lambda a_, b_: tuple(x + y for x, y in zip(a_, b_))
        lh = [(0, Z, Z), (e(.15), Z, grab), (e(.18), Z, grab), (e(.28), Z, add(grab, pulled)), (e(.41), Z, add(grab, (-.14, -.10, -.55))),
              (e(.60), Z, add(grab, (-.01, 0, -.17))), (e(.70), Z, add(grab, (0, 0, -.04))), (e(.75), Z, grab)]
        k = {}
        if empty:
            gun += [(.72, (8, -14, 6), (-.01, 0, .02)), (.80, (10, 20, 4), (0, 0, .02)), (.88, (4, 4, 0), (0, -.025, .01)), (1, Z, Z)]
            lh += [(.72, Z, handle), (.80, Z, add(handle, (0, -travel, 0))), (.83, Z, add(handle, (0, -travel, 0))),
                   (.86, Z, add(handle, (-.04, .025 - travel, -.02))), (1, Z, Z)]
            k["charge"] = keys(n, (0, Z, Z), (.72, Z, Z), (.80, Z, (0, -travel, 0)), (.83, Z, (0, -travel, 0)), (.86, Z, Z), (1, Z, Z))
            k["bolt"] = keys(n, (0, Z, (0, -.05, 0)), (.72, Z, (0, -.05, 0)), (.83, Z, (0, -.05, 0)), (.86, Z, Z), (1, Z, Z))
        else:
            gun += [(.92, Z, Z), (1, Z, Z)]
            lh += [(.92, Z, Z), (1, Z, Z)]
        # realism: the release kicks the gun as the mag drops, the new mag is slapped home,
        # then given a tug to check it is seated
        gun += [(e(.27), (14, 37, 9), (-.055, .028, .105)), (e(.61), (21, 45, 12), (-.055, .005, .085)),
                (e(.655), (17, 40, 10), (-.055, .03, .112)), (e(.68), (16, 38, 10), (-.055, .02, .105))]
        gun.sort(key=lambda t: t[0])
        gun = [g for i, g in enumerate(gun) if i == 0 or g[0] > gun[i - 1][0]]
        k.update({"gun": keys(n, *gun), "mag": keys(n, *mag), "lhand": keys(n, *lh)})
        action(a, "reload_empty" if empty else "reload", k)

def build_ssg():
    """Break-action double barrel: barrels, forend and loaded shells hinge down together."""
    reset(); m = Mesh()
    # receiver with hinge pin and top lever
    m.prism([(-.085, -.030), (.115, -.030), (.130, -.004), (.130, .058), (.105, .072), (-.050, .072), (-.085, .045)], .056, "gunmetal", "gun", .008)
    m.cyl((-.030, .100, .018), (.030, .100, .018), .008, "steel", "gun", 8)
    m.prism([(-.050, .070), (-.010, .070), (-.014, .082), (-.044, .084)], .012, "steel", "gun", .002)
    for x in (.0285, -.0285):
        m.cyl((x - .002, .060, .020), (x + .002, .060, .020), .016, "steel", "gun", 12)
    # the barrel group: two tubes, rib, forend, muzzle bead
    for x in (.0185, -.0185):
        m.cyl((x, .115, .040), (x, .640, .040), .0178, "gunmetal", "barrels", 18)
        m.cyl((x, .630, .040), (x, .646, .040), .0198, "steel", "barrels", 18)
    m.box((0, .380, .0615), (.020, .500, .006), "steel", "barrels")
    m.box((0, .120, .035), (.050, .035, .050), "gunmetal", "barrels", bevel=.004)
    m.box((0, .325, .010), (.058, .190, .040), "wood", "barrels", bevel=.010)
    for i in range(6):
        m.box((0, .245 + i * .028, .010), (.062, .008, .028), "wood", "barrels", bevel=.002)
    m.ball((0, .640, .065), .005, "yellow", "barrels", sub=1)
    # chamber taper, barrel bands, sling swivel and a bold muzzle
    for x in (.0185, -.0185):
        m.cyl((x, .115, .040), (x, .190, .040), .0215, "steel", "barrels", 18)
        m.cyl((x, .190, .040), (x, .212, .040), .0192, "steel", "barrels", 18)
    for y in (.335, .500):
        m.box((0, y, .040), (.092, .020, .052), "steel", "barrels", bevel=.007)
        m.box((0, y, .066), (.030, .020, .012), "steel", "barrels", bevel=.003)
    m.cyl((0, .500, -.006), (0, .500, -.022), .0075, "steel", "barrels", 8)
    m.tube((0, .500, -.022), (0, .520, -.030), .004, .004, "steel", "barrels", 6)
    m.box((0, .105, .0675), (.050, .030, .004), "steel", "barrels")   # breech face plate
    # hammers, engraved side plates and a second trigger
    for x in (.0295, -.0295):
        m.prism([(-.040, .030), (-.062, .048), (-.074, .046), (-.064, .026)], .010, "steel", "gun", .002, x=x)
        m.prism([(-.040, .000), (.048, .000), (.058, .018), (.050, .040), (-.040, .040)], .004, "steel", "gun", .001, x=x * 1.02)
        for k in range(3):
            m.box((x * 1.06, -.010 + k * .028, .020), (.002, .014, .004), "gunmetal", "gun")
    m.box((0, -.060, -.052), (.006, .012, .024), "gunmetal", "gun", bevel=.002)
    m.box((0, .325, .0335), (.065, .150, .004), "steel", "barrels")   # forend shield
    m.box((0, .105, .0225), (.058, .018, .052), "steel", "barrels", bevel=.003)
    # live shells, hidden in the chambers until the barrels open
    for x in (.0185, -.0185):
        shell(m, (x, .135, .040), "shells")
    # trigger group, grip and stock
    m.prism([(-.060, -.030), (.045, -.030), (.035, -.044), (-.050, -.044)], .026, "polymer", "gun", .003)
    guard(m, [(-.084, -.044), (-.068, -.076), (-.016, -.078), (.004, -.044)], "gunmetal", .0042)
    trigger_blade(m, -.040, -.043, .027)
    m.prism([(-.082, .042), (-.135, .018), (-.190, .020), (-.400, .004), (-.405, -.118), (-.340, -.112),
             (-.200, -.070), (-.165, -.095), (-.128, -.092), (-.108, -.058), (-.082, -.032)], .042, "wood", "gun", .012)
    m.prism([(-.400, .007), (-.428, .003), (-.432, -.120), (-.403, -.121)], .045, "steel", "gun", .008)
    for k in range(6):   # checkering on the grip
        m.box((0, -.105 - k * .008, -.030 - k * .008), (.046, .003, .003), "gunmetal", "gun")
    m.box((0, -.180, .016), (.040, .150, .006), "gunmetal", "gun", bevel=.002)   # tang strap
    grip_hand(m, [(-.094, -.048), (-.108, -.065), (-.119, -.083)], .020, (-.168, -.052), .026,
              trigger=(-.034, -.061), knuckle=(-.108, -.034))
    support_hand(m, .330, -.012, .029)
    bones = [("root", (0, 0, 0), (0, .1, 0), None), ("gun", (0, 0, 0), (0, .15, 0), "root"),
             ("lhand", (0, .33, -.025), (0, .41, -.025), "gun"), ("barrels", (0, .100, .018), (0, .2, .018), "gun"),
             ("shells", (0, .135, .040), (0, .175, .040), "barrels"), ("trigger", (0, -.040, -.043), (0, -.008, -.043), "gun")]
    a = rig("ssg", m, bones)
    common_anims(a)
    action(a, "fire", {"gun": [(1, Z), (3, (16, 0, 2), (0, -.115, .024)), (9, (5, 0, 0), (0, -.025, 0)), (16, (3, -8, 0)), (26, Z)],
                       "trigger": [(1, Z), (2, PULL), (9, Z)]})
    n = 84
    tilt = ((11, 20, 8), (-.035, .01, .03))
    pouch = (-.10, -.34, -.33)
    away = (0, -1.0, -.5)
    swing = (-26, 0, 0)
    follow = (-.012, -.03, -.105)      # the hand rides the forend down as the barrels break open
    # spent shells pop out of the chambers, tumble up and back past the camera; fresh ones come from the pouch
    shell_pouch = (-.07, -.30, -.09)
    action(a, "reload", {
        "gun": keys(n, (0, Z, Z), (.12, *tilt), (.24, (12, 21, 8), (-.035, .014, .036)), (.66, *tilt), (.76, (7, 14, 5), (-.034, .0, .05)),
                    (.80, (14, 18, 8), (-.035, .01, .02)), (.88, (3, 4, 0), Z), (1, Z, Z)),
        "barrels": keys(n, (0, Z, Z), (.14, Z, Z), (.25, (-29, 0, 0), Z), (.28, swing, Z), (.72, swing, Z), (.77, (3, 0, 0), Z), (.80, (-1, 0, 0), Z),
                        (.84, Z, Z), (1, Z, Z)),
        "shells": keys(n, (0, Z, Z), (.26, Z, Z), (.31, Z, (0, -.045, .10)), (.37, (35, 0, 12), (.03, -.17, .32)),
                       (.42, (90, 0, 25), (.06, -.34, .10)), (.425, Z, away), (.50, Z, away),
                       (.51, Z, shell_pouch), (.60, Z, (-.03, -.16, -.06)), (.67, Z, (0, -.06, -.03)), (.72, Z, (0, 0, -.01)), (1, Z, Z)),
        "lhand": keys(n, (0, Z, Z), (.16, Z, (-.01, -.01, -.03)), (.25, Z, follow), (.36, Z, follow), (.44, Z, pouch), (.52, Z, pouch),
                      (.62, Z, (-.03, -.10, -.13)), (.70, Z, follow), (.77, Z, follow), (.84, Z, (-.01, -.01, -.02)), (.92, Z, Z), (1, Z, Z))})
    save("ssg")

def build_hk433():
    """Heckler & Koch HK433: railed monolithic upper, slotted handguard, forward cocking handle,
    polymer magazine and side-folding stock in the green-brown service finish."""
    reset(); m = Mesh()
    # upper receiver and handguard in one line, lower receiver below
    m.prism([(-.092, .008), (.205, .008), (.205, .052), (-.080, .052), (-.092, .040)], .044, "fde", "gun", .005)
    m.prism([(.200, -.016), (.235, -.022), (.405, -.018), (.420, -.002), (.420, .052), (.200, .052)], .046, "fde", "gun", .008)
    m.prism([(-.090, -.012), (.062, -.012), (.066, -.040), (.132, -.044), (.136, .010), (-.090, .010)], .040, "fde", "gun", .004)
    for i in range(4):
        for x in (.0235, -.0235):
            m.box((x, .245 + i * .043, .008), (.0016, .028, .008), "polymer", "gun")
            m.box((x, .245 + i * .043, .030), (.0016, .028, .008), "polymer", "gun")
    # full length top rail
    m.box((0, .166, .055), (.022, .492, .006), "gunmetal", "gun")
    for i in range(30):
        m.box((0, -.070 + i * .0165, .060), (.026, .0085, .005), "gunmetal", "gun")
    # flip-up sights
    for y in (-.058, .392):
        m.box((0, y, .066), (.026, .022, .010), "polymer", "gun", bevel=.002)
        for x in (.0085, -.0085):
            m.prism([(y - .006, .068), (y + .006, .068), (y + .004, .096), (y - .004, .096)], .004, "polymer", "gun", .001, x=x)
        m.box((0, y, .080), (.0022, .003, .022), "polymer", "gun")
    # ejection port with reciprocating bolt, brass deflector
    m.box((.0225, .065, .030), (.0016, .062, .022), "polymer", "gun")
    m.box((.0234, .067, .030), (.0014, .050, .015), "steel", "bolt")
    m.prism([(.012, .016), (.030, .016), (.030, .042)], .008, "fde", "gun", .001, x=.024)
    # barrel, gas block and three-prong flash hider
    m.cyl((0, .418, .018), (0, .490, .018), .0105, "gunmetal", "gun", 14)
    m.cyl((0, .418, .018), (0, .436, .018), .015, "gunmetal", "gun", 12)
    m.cyl((0, .488, .018), (0, .505, .018), .0135, "gunmetal", "gun", 14)
    for ang in (90, 210, 330):
        c, s = math.cos(math.radians(ang)) * .0095, math.sin(math.radians(ang)) * .0095
        m.tube((c, .503, .018 + s), (c, .532, .018 + s), .0045, .0035, "gunmetal", "gun", 6)
    # cocking handle on the left, ahead of the receiver
    m.box((-.0235, .150, .040), (.0016, .095, .007), "polymer", "gun")
    m.cyl((-.020, .190, .040), (-.042, .190, .040), .0055, "gunmetal", "charge", 8)
    m.box((-.046, .192, .040), (.012, .020, .013), "polymer", "charge", bevel=.003)
    # selector, magazine release and takedown pins
    for x in (.0208, -.0208):
        m.cyl((x - .002, -.030, .000), (x + .002, -.030, .000), .007, "gunmetal", "gun", 10)
        m.box((x * 1.08, -.020, .000), (.0025, .022, .006), "gunmetal", "gun")
        for y in (-.075, .050):
            m.cyl((x - .001, y, -.002), (x + .001, y, -.002), .0045, "steel", "gun", 8)
    m.cyl((.019, .050, -.022), (.024, .050, -.022), .006, "polymer", "gun", 10)
    # grip, trigger group
    m.prism([(-.058, -.012), (-.008, -.012), (-.030, -.135), (-.082, -.128), (-.070, -.070)], .034, "polymer", "gun", .010)
    guard(m, [(-.014, -.062), (.044, -.062), (.062, -.040)], "fde", .0042)
    trigger_blade(m, .014, -.014, .042)
    # folding stock (collapsed): hinge, skeleton, cheek rest, butt pad
    m.box((0, -.100, .018), (.040, .022, .050), "gunmetal", "gun", bevel=.004)
    m.prism([(-.108, .044), (-.215, .042), (-.215, .018), (-.108, .018)], .032, "fde", "gun", .006)
    m.prism([(-.108, .000), (-.126, .006), (-.202, -.046), (-.215, -.034), (-.215, -.062), (-.190, -.062)], .028, "fde", "gun", .005)
    m.prism([(-.128, .050), (-.200, .050), (-.205, .040), (-.124, .040)], .034, "polymer", "gun", .004)
    m.prism([(-.212, .048), (-.232, .046), (-.234, -.066), (-.212, -.068)], .034, "polymer", "gun", .007)
    # curved 30 round magazine with witness ribs
    m.prism([(.070, -.036), (.124, -.040), (.130, -.100), (.146, -.160), (.162, -.196), (.112, -.212),
             (.094, -.165), (.076, -.100)], .028, "polymer", "mag", .004)
    m.prism([(.110, -.210), (.164, -.193), (.169, -.205), (.114, -.223)], .033, "fde", "mag", .002)
    for x in (.0146, -.0146):
        for k in (0, .020):
            m.prism([(.082 + k, -.050), (.088 + k, -.050), (.120 + k, -.180), (.114 + k, -.182)], .0016, "gunmetal", "mag", 0, x=x)
    grip_hand(m, [(-.016, -.072), (-.021, -.094), (-.026, -.116)], .017, (-.074, -.078), -.028,
              trigger=(.020, -.046), knuckle=(-.046, -.046))
    support_hand(m, .300, -.019, .023)
    a = weapon_rig("hk433", m, [("bolt", (0, .065, .030)), ("charge", (-.03, .19, .040)), ("mag", (0, .097, -.04)), ("trigger", (0, .017, -.014))])
    common_anims(a)
    action(a, "fire", {"gun": [(1, Z), (2, (2.6, 0, .8), (0, -.030, .004)), (4, (1.2, 0, -.5), (0, -.012, 0)), (7, Z)],
                       "bolt": [(1, Z), (2, Z, (0, -.045, 0)), (4, Z)],
                       "trigger": [(1, Z), (2, PULL), (6, Z)]})
    box_mag_reload(a, (-.005, -.190, -.104), (-.064, -.115, .078), .080)
    save("hk433")

def build_smg():
    reset(); m = Mesh()
    # stamped receiver with top tube
    m.prism([(-.095, -.012), (.215, -.012), (.225, .004), (.225, .052), (-.080, .052), (-.095, .036)], .048, "gunmetal", "gun", .006)
    m.cyl((0, -.075, .052), (0, .335, .052), .0185, "gunmetal", "gun", 16)
    for i in range(3):
        m.box((.0248, -.04 + i * .09, .008), (.002, .055, .006), "polymer", "gun")
    # ejection port with reciprocating bolt
    m.box((.0243, .060, .033), (.0016, .066, .022), "polymer", "gun")
    m.box((.0252, .062, .033), (.0014, .052, .015), "steel", "bolt")
    # handguard with vent slots
    m.prism([(.185, -.030), (.215, -.040), (.320, -.036), (.340, -.014), (.340, .032), (.185, .032)], .056, "polymer", "gun", .010)
    for i in range(5):
        for x in (.0285, -.0285):
            m.box((x, .214 + i * .024, .004), (.002, .010, .030), "gunmetal", "gun")
    # barrel, lugs, front sight hood
    m.cyl((0, .335, .020), (0, .430, .020), .0125, "steel", "gun", 14)
    m.cyl((0, .395, .020), (0, .410, .020), .0165, "gunmetal", "gun", 12)
    m.cyl((0, .429, .020), (0, .432, .020), .0075, "polymer", "gun", 12)
    m.prism([(.318, .050), (.336, .050), (.332, .078), (.322, .078)], .012, "gunmetal", "gun", .002)
    for i in range(12):
        p, q = math.radians(i * 30), math.radians(i * 30 + 30)
        m.tube((math.cos(p) * .018, .327, .090 + math.sin(p) * .018), (math.cos(q) * .018, .327, .090 + math.sin(q) * .018), .0035, .0035, "gunmetal", "gun", 6)
    m.box((0, .327, .088), (.003, .004, .018), "polymer", "gun")
    # rear drum sight
    m.prism([(-.060, .068), (-.022, .068), (-.028, .086), (-.054, .086)], .030, "gunmetal", "gun", .003)
    m.cyl((-.017, -.041, .088), (.017, -.041, .088), .012, "polymer", "gun", 12)
    # cocking handle on the left of the top tube
    m.cyl((-.016, .250, .054), (-.046, .250, .058), .006, "gunmetal", "charge", 10)
    m.ball((-.048, .250, .058), .0095, "polymer", "charge", sub=1)
    # grip, trigger group
    m.prism([(-.082, -.012), (.055, -.012), (.045, -.032), (-.075, -.034)], .040, "polymer", "gun", .004)
    m.prism([(-.058, -.030), (-.008, -.032), (-.030, -.135), (-.082, -.128), (-.070, -.070)], .034, "polymer", "gun", .010)
    guard(m, [(-.014, -.062), (.044, -.062), (.052, -.030)], "polymer", .0042)
    trigger_blade(m, .014, -.031, .025)
    # retracted stock
    for x in (.020, -.020):
        m.cyl((x, -.155, .016), (x, -.080, .016), .0055, "steel", "gun", 10)
    m.prism([(-.170, .042), (-.150, .042), (-.146, -.012), (-.160, -.058), (-.176, -.052), (-.172, -.006)], .036, "polymer", "gun", .006)
    # curved magazine
    m.prism([(.070, -.012), (.116, -.012), (.124, -.075), (.142, -.140), (.166, -.196), (.122, -.214),
             (.098, -.150), (.078, -.082)], .026, "gunmetal", "mag", .004)
    m.prism([(.120, -.212), (.168, -.193), (.174, -.206), (.125, -.227)], .032, "polymer", "mag", .002)
    for x in (.0136, -.0136):
        m.prism([(.088, -.040), (.100, -.040), (.140, -.180), (.129, -.184)], .0016, "steel", "mag", 0, x=x)
    grip_hand(m, [(-.016, -.072), (-.021, -.094), (-.026, -.116)], .017, (-.074, -.078), -.028,
              trigger=(.020, -.048), knuckle=(-.046, -.048))
    support_hand(m, .255, -.036, .028)
    a = weapon_rig("smg", m, [("bolt", (0, .06, .033)), ("charge", (-.03, .25, .055)), ("mag", (0, .095, -.02)), ("trigger", (0, .017, -.031))])
    common_anims(a)
    action(a, "fire", {"gun": [(1, Z), (2, (3.5, 0, 1.2), (0, -.028, .004)), (4, (1.5, 0, -.8), (0, -.012, 0)), (7, Z)],
                       "bolt": [(1, Z), (2, Z, (0, -.050, 0)), (4, Z)],
                       "trigger": [(1, Z), (2, PULL), (6, Z)]})
    box_mag_reload(a, (-.005, -.145, -.088), (-.075, -.010, .112))
    save("smg")

def shell(m, c, bone):
    """A 12 gauge cartridge lying along +Y."""
    x, y, z = c
    m.cyl((x, y - .032, z), (x, y - .018, z), .0135, "yellow", bone, 12)
    m.cyl((x, y - .018, z), (x, y + .032, z), .0125, "red", bone, 12)

SHELL_REST = (0, .300, .004)       # inside the magazine tube, so display copies never show it
SHELL_HAND = (.005, .350, -.058)   # at the left hand
SHELL_AWAY = (0, -1.0, -.5)        # behind the camera whenever nothing is being loaded

def build_shotgun():
    """Pump-action shotgun with separate pump, trigger and live/spent shells."""
    reset(); m = Mesh()
    # receiver, ejection port, loading gate
    m.prism([(-.085, -.030), (.130, -.030), (.140, .000), (.140, .060), (.120, .070), (-.050, .070), (-.085, .045)], .050, "gunmetal", "gun", .007)
    m.box((.0258, .040, .038), (.002, .090, .028), "polymer", "gun")
    m.box((.0268, .040, .037), (.002, .078, .019), "steel", "gun")
    m.box((0, .060, -.031), (.030, .095, .004), "polymer", "gun")
    for y in (-.045, .095):
        m.cyl((-.027, y, .000), (.027, y, .000), .005, "steel", "gun", 8)
    # barrel, rib, bead
    m.cyl((0, .135, .045), (0, .665, .045), .0165, "gunmetal", "gun", 18)
    m.cyl((0, .655, .045), (0, .672, .045), .0185, "steel", "gun", 18)
    m.cyl((0, .668, .045), (0, .674, .045), .0115, "polymer", "gun", 14)
    for i in range(12):
        m.box((0, .16 + i * .043, .064), (.006, .012, .008), "gunmetal", "gun")
    m.box((0, .395, .069), (.010, .515, .004), "gunmetal", "gun")
    m.ball((0, .645, .076), .005, "yellow", "gun", sub=1)
    # magazine tube, cap and barrel clamp
    m.cyl((0, .135, .004), (0, .575, .004), .0155, "gunmetal", "gun", 16)
    m.cyl((0, .575, .004), (0, .605, .004), .018, "steel", "gun", 14)
    m.box((0, .555, .025), (.030, .022, .060), "gunmetal", "gun", bevel=.006)
    # ribbed forend with action bars
    m.prism([(.255, -.026), (.290, -.034), (.425, -.034), (.455, -.020), (.455, .022), (.255, .022)], .052, "wood", "pump", .011)
    for i in range(8):
        m.box((0, .292 + i * .018, -.006), (.056, .006, .040), "wood", "pump", bevel=.002)
    for x in (.020, -.020):
        m.box((x, .200, -.004), (.004, .130, .008), "steel", "pump")
    # trigger group
    m.prism([(-.060, -.030), (.045, -.030), (.035, -.044), (-.050, -.044)], .026, "polymer", "gun", .003)
    guard(m, [(-.084, -.044), (-.068, -.076), (-.016, -.078), (.004, -.044)], "gunmetal", .0042)
    trigger_blade(m, -.040, -.043, .027)
    # one-piece stock with semi-pistol grip and recoil pad
    m.prism([(-.082, .042), (-.135, .018), (-.190, .020), (-.420, .004), (-.425, -.118), (-.350, -.112),
             (-.200, -.070), (-.165, -.095), (-.128, -.092), (-.108, -.058), (-.082, -.032)], .040, "wood", "gun", .012)
    m.prism([(-.420, .007), (-.448, .003), (-.452, -.120), (-.423, -.121)], .043, "polymer", "gun", .008)
    grip_hand(m, [(-.094, -.048), (-.108, -.065), (-.119, -.083)], .020, (-.168, -.052), .026,
              trigger=(-.034, -.061), knuckle=(-.108, -.034))
    support_hand(m, .350, -.034, .029)
    shell(m, SHELL_REST, "load")   # modelled inside the magazine tube; the animations move it
    bones = [("root", (0, 0, 0), (0, .1, 0), None), ("gun", (0, 0, 0), (0, .15, 0), "root"),
             ("lhand", (0, .35, -.058), (0, .43, -.058), "gun"), ("load", (.005, .35, -.058), (.005, .39, -.058), "lhand"),
             ("pump", (0, .35, 0), (0, .43, 0), "gun"), ("trigger", (0, -.040, -.043), (0, -.008, -.043), "gun")]
    a = rig("shotgun", m, bones)
    shotgun_anims(a); save("shotgun")

def shotgun_anims(a):
    z = (0, 0, 0)
    offset = lambda p: tuple(b - r for b, r in zip(p, SHELL_REST))
    away = offset(SHELL_AWAY)
    held = lambda d: offset(tuple(h + x for h, x in zip(SHELL_HAND, d)))
    stow = [(1, z, away)]
    def pump_stroke(start):
        """12 frames: rack back and slam forward (the game throws the spent shell)."""
        back = (0, -.115, 0)
        return [(start, z, z), (start + 5, z, back), (start + 7, z, back), (start + 12, z, z)]
    action(a, "idle", {"gun": [(1, z), (30, (.7, 0, 0), (0, 0, .004)), (60, z)], "load": stow})
    stroke = pump_stroke(9)
    action(a, "fire", {"gun": [(1, z), (3, (13, 0, 2), (0, -.095, .02)), (8, (4, 0, 0), (0, -.02, 0)),
                               (14, (3, -10, 0)), (24, z)],
                       "trigger": [(1, z), (2, PULL), (8, z)],
                       "pump": [(1, z)] + stroke + [(25, z)], "lhand": [(1, z)] + stroke + [(25, z)], "load": stow})
    # shell-by-shell loading: roll the port into view, feed, repeat, return
    pose = ((15, 30, 8), (-.035, .01, .025))
    port = (0, -.285, -.012)      # thumb at the loading gate
    below = (-.03, -.335, -.125)  # fingers holding the next shell
    pouch = (-.10, -.40, -.33)    # down at the belt
    out = (.0, .012, .045)        # shell offset: pinched above the glove
    action(a, "reload_start", {"gun": [(1, z), (11, *pose)],
                               "lhand": [(1, z), (6, z, (-.04, -.18, -.14)), (11, z, pouch)],
                               "load": [(1, z, away), (10, z, away), (11, z, held(out))]})
    action(a, "reload_shell", {"gun": [(1, *pose), (9, (16, 32, 8), (-.035, .01, .027)), (11, (12, 27, 8), (-.035, .006, .014)),
                                       (13, (16, 31, 8), (-.035, .008, .03)), (15, *pose)],
                               "lhand": [(1, z, pouch), (6, z, below), (10, z, port), (12, z, (0, -.255, -.012)), (15, z, pouch)],
                               "load": [(1, z, held(out)), (6, z, held(out)), (10, z, held((0, .035, .048))),
                                        (12, z, held((0, .115, .075))), (13, z, away), (14, z, away), (15, z, held(out))]})
    action(a, "reload_end", {"gun": [(1, *pose), (6, (12, 24, 6), (-.03, .0, .03)), (11, z)], "lhand": [(1, z, pouch), (6, z, (-.04, -.15, -.12)), (11, z, z)],
                             "load": stow})
    stroke = pump_stroke(11)
    action(a, "reload_end_pump", {"gun": [(1, *pose), (11, z), (16, (6, -8, 0)), (24, z)],
                                  "lhand": [(1, z, pouch), (6, z, (-.04, -.15, -.12))] + stroke + [(25, z)],
                                  "pump": [(1, z)] + stroke + [(25, z)], "load": stow})
    action(a, "raise", {"gun": [(1, (-45, 0, 0), (0, -.08, -.25)), (12, z)], "load": stow})

def build_arc():
    """Coil rifle: twin accelerator rails, venting shroud and a twist-lock cell."""
    reset(); m = Mesh()
    m.prism([(-.075, -.025), (.150, -.030), (.215, .000), (.215, .060), (.150, .085), (-.040, .085), (-.095, .050)], .074, "teal", "gun", .012)
    m.prism([(-.030, .084), (.140, .084), (.115, .100), (-.012, .100)], .040, "gunmetal", "gun", .004)
    m.box((0, .062, .1005), (.010, .085, .002), "arc", "gun")
    m.prism([(-.030, .098), (-.004, .098), (-.008, .122), (-.026, .122)], .026, "gunmetal", "gun", .003)
    m.cyl((0, -.0305, .113), (0, -.024, .113), .0075, "arc", "gun", 10)
    # accelerator rails, core and coils
    for z in (.060, .002):
        m.prism([(.200, z - .008), (.455, z - .006), (.470, z), (.455, z + .006), (.200, z + .008)], .030, "steel", "gun", .003)
    m.cyl((0, .205, .031), (0, .440, .031), .0075, "arc", "gun", 10)
    for i in range(5):
        y = .232 + i * .043
        for p in range(14):
            a0, a1 = math.radians(p * 360 / 14), math.radians((p + 1) * 360 / 14)
            r = .034 - i * .0022
            m.tube((math.cos(a0) * r, y, .031 + math.sin(a0) * r), (math.cos(a1) * r, y, .031 + math.sin(a1) * r), .0058, .0058, "gunmetal", "gun", 6)
    # hinged heat vents
    for side, x in (("L", -1), ("R", 1)):
        m.prism([(.010, .020), (.130, .020), (.118, .072), (.022, .072)], .007, "gunmetal", "vent" + side, .002, x=x * .041)
        for i in range(4):
            m.box((x * .045, .037 + i * .024, .046), (.002, .007, .036), "orange", "vent" + side)
        m.box((x * .0375, .070, .046), (.002, .100, .030), "arc", "gun")
    # grip, trigger, stock
    m.prism([(-.062, -.025), (-.008, -.028), (-.030, -.138), (-.086, -.130), (-.074, -.065)], .036, "polymer", "gun", .010)
    guard(m, [(-.016, -.062), (.040, -.060), (.050, -.027)], "gunmetal", .0045)
    trigger_blade(m, .014, -.028, .027)
    m.prism([(-.085, .048), (-.175, .040), (-.190, -.070), (-.150, -.074), (-.125, -.016), (-.085, -.005)], .040, "gunmetal", "gun", .010)
    m.box((0, -.188, -.016), (.044, .014, .105), "polymer", "gun", bevel=.005)
    # power cell
    m.cyl((0, .058, -.062), (0, .168, -.062), .034, "gunmetal", "mag", 14)
    for i in range(4):
        m.cyl((0, .072 + i * .024, -.062), (0, .083 + i * .024, -.062), .0375, "arc", "mag", 14)
    m.cyl((0, .042, -.062), (0, .058, -.062), .027, "steel", "mag", 12)
    for x in (.030, -.030):
        m.box((x, .113, -.062), (.012, .122, .010), "steel", "mag", bevel=.002)
    m.box((0, .115, -.030), (.040, .130, .012), "polymer", "gun", bevel=.003)
    grip_hand(m, [(-.016, -.073), (-.021, -.095), (-.026, -.117)], .018, (-.078, -.076), -.024,
              trigger=(.020, -.047), knuckle=(-.048, -.046))
    support_hand(m, .275, -.008, .032)
    a = weapon_rig("arcrifle", m, [("mag", (0, .11, -.062)), ("ventL", (-.041, .07, .02)), ("ventR", (.041, .07, .02)), ("trigger", (0, .017, -.028))])
    common_anims(a)
    flick = lambda d: {"ventL": [(1, Z), (3, (0, -d, 0)), (12, Z)], "ventR": [(1, Z), (3, (0, d, 0)), (12, Z)]}
    action(a, "fire", dict(gun=[(1, Z), (3, (7, 0, 0), (0, -.06, .008)), (8, (-1.5, 0, 0), (0, -.01, 0)), (13, Z)],
                           trigger=[(1, Z), (2, PULL), (8, Z)], **flick(28)))
    n = 66
    tilt = ((16, -40, 14), (-.065, .02, .10))
    grab = (-.005, -.163, -.078)
    add = lambda p, q: tuple(x + y for x, y in zip(p, q))
    twist = (0, 75, 0)
    drop = (0, 0, -.09)
    cell = [(0, Z, Z), (.18, Z, Z), (.24, twist, Z), (.31, twist, drop), (.42, (30, 120, 0), (-.05, -.05, -.62)),
            (.43, twist, (-.14, -.10, -.55)), (.60, twist, (0, 0, -.12)), (.67, twist, Z), (.73, Z, Z), (1, Z, Z)]
    lh = [(0, Z, Z), (.15, Z, grab), (.24, (0, 40, 0), grab), (.31, (0, 40, 0), add(grab, drop)), (.43, Z, add(grab, (-.14, -.10, -.55))),
          (.60, (0, 40, 0), add(grab, (0, 0, -.12))), (.67, (0, 40, 0), grab), (.73, Z, grab), (.90, Z, Z), (1, Z, Z)]
    gun = [(0, Z, Z), (.14, *tilt), (.66, *tilt), (.71, (22, -40, 14), (-.065, .02, .115)), (.78, (4, -6, 2), Z),
           (.82, (5, 2, -2), (.004, -.006, 0)), (.85, (3, -2, 2), (-.004, 0, 0)), (.88, (5, 1, -1), (.003, -.004, 0)), (.94, Z, Z), (1, Z, Z)]
    vent = lambda s_: keys(n, (0, Z, Z), (.08, Z, Z), (.16, (0, s_ * 55, 0), Z), (.74, (0, s_ * 55, 0), Z), (.79, (0, -s_ * 4, 0), Z), (.84, Z, Z), (1, Z, Z))
    action(a, "reload", {"gun": keys(n, *gun), "mag": keys(n, *cell), "lhand": keys(n, *lh), "ventL": vent(-1), "ventR": vent(1)})
    save("arcrifle")

def build_pipe():
    """Burst water main: riser, flanges, valve wheel and a torn mouth. Wall at y = 0, water leaves toward +Y."""
    reset(); m = Mesh(); random.seed(21)
    r = .125
    m.cyl((0, .17, 0), (0, .17, 1.72), r, "rust", sides=20)
    pts = [(0, .17, 1.72)]
    for i in range(1, 7):
        t = math.radians(i * 15)
        pts.append((0, .17 + .20 * (1 - math.cos(t)), 1.72 + .20 * math.sin(t)))
    for p, q in zip(pts, pts[1:]):
        m.cyl(p, q, r, "rust", sides=20)
        m.ball(q, r * .995, "rust", sub=2, smooth=False)
    mouth_y, z = .50, pts[-1][2]
    m.cyl(pts[-1], (0, mouth_y, z), r, "rust", sides=20)
    m.cyl((0, mouth_y - .004, z), (0, mouth_y + .001, z), r * .8, "polymer", sides=20)
    for i in range(14):  # torn edge
        a = i * 2 * math.pi / 14
        tip = (math.cos(a) * r * 1.12, mouth_y + random.uniform(.015, .085), z + math.sin(a) * r * 1.12)
        m.tube((math.cos(a) * r * .94, mouth_y - .01, z + math.sin(a) * r * .94), tip, .028, .002, "rust", sides=5, caps="flat", smooth=False)
    for height in (.25, 1.05, 1.66):  # bolted flanges
        m.cyl((0, .17, height - .03), (0, .17, height + .03), r * 1.38, "gunmetal", sides=20)
        for i in range(8):
            a = i * math.pi / 4
            c = (math.cos(a) * r * 1.2, .17 + math.sin(a) * r * 1.2, height)
            m.cyl((c[0], c[1], height - .045), (c[0], c[1], height + .045), .014, "steel", sides=6)
        m.box((0, .035, height - .09), (.36, .07, .05), "gunmetal", bevel=.008)
    m.cyl((0, .17, 1.35), (0, .41, 1.35), .025, "steel", sides=10)
    for i in range(16):
        p, q = i * math.pi / 8, (i + 1) * math.pi / 8
        m.tube((math.cos(p) * .13, .41, 1.35 + math.sin(p) * .13), (math.cos(q) * .13, .41, 1.35 + math.sin(q) * .13), .016, .016, "red", sides=6)
    for i in range(3):
        p = i * 2 * math.pi / 3 + .4
        m.tube((0, .41, 1.35), (math.cos(p) * .13, .41, 1.35 + math.sin(p) * .13), .011, .011, "red", sides=6)
    static("pipe", m)

def build_tether():
    """The mag-tether: a heavy cordless clamp tool with a battery, side handle, vents and three jaws around a magnet."""
    reset(); m = Mesh()
    # housing: orange shell over a gunmetal motor can, steel nose plate
    m.box((0, .035, .0), (.135, .230, .125), "orange", "gun", bevel=.030)
    m.box((0, -.030, .0), (.100, .050, .105), "gunmetal", "gun", bevel=.012)
    m.cyl((0, .150, .0), (0, .175, .0), .078, "steel", "gun", 18)
    m.cyl((0, .175, .0), (0, .205, .0), .060, "gunmetal", "gun", 16)
    for i in range(5):
        for x in (.0685, -.0685):
            m.box((x, -.005 + i * .030, .012), (.004, .014, .060), "gunmetal", "gun")
    for x in (.0685, -.0685):
        m.box((x, .085, -.030), (.004, .100, .010), "yellow", "gun")
    # fixings, hazard band and status lights
    for y in (.150, .020):
        for x, z in ((.045, .052), (-.045, .052), (.045, -.052), (-.045, -.052)):
            m.cyl((x, y, z), (x, y, z + (.008 if z > 0 else -.008)), .0075, "steel", "gun", 6)
    m.box((0, .060, .0645), (.085, .030, .004), "yellow", "gun")
    for k, c in enumerate(("arc", "yellow", "red")):
        m.box((-.030 + k * .030, -.040, .0585), (.016, .012, .004), c, "gun")
    m.box((0, .105, .0645), (.060, .004, .0045), "gunmetal", "gun")
    # carry loop over the top and the battery pack behind
    m.tube((-.045, .010, .062), (-.040, .010, .105), .012, .012, "polymer", "gun", 8)
    m.tube((-.040, .010, .105), (.040, .010, .105), .012, .012, "polymer", "gun", 8)
    m.tube((.040, .010, .105), (.045, .010, .062), .012, .012, "polymer", "gun", 8)
    m.box((0, -.078, -.004), (.070, .070, .052), "gunmetal", "gun", bevel=.013)
    m.box((0, -.116, -.004), (.064, .010, .046), "yellow", "gun", bevel=.004)
    for k in range(3):
        m.box((.0505, -.085 + k * .028, .005), (.003, .014, .050), "arc" if k == 0 else "polymer", "gun")
    # pistol grip, trigger guard, and a knurled side handle for the other hand
    m.box((0, -.060, -.115), (.044, .070, .120), "polymer", "gun", rot=(-16, 0, 0), bevel=.010)
    for k in range(5):
        m.box((0, -.088, -.070 - k * .020), (.048, .006, .008), "gunmetal", "gun")
    guard(m, [(-.046, -.096), (.012, -.094), (.022, -.058)], "gunmetal", .0045)
    trigger_blade(m, -.006, -.058, .025)
    m.tube((0, .060, -.055), (0, .120, -.075), .014, .014, "polymer", "gun", 8)
    m.cyl((0, .100, -.050), (0, .100, -.160), .019, "polymer", "gun", 10)
    m.cyl((0, .100, -.160), (0, .100, -.170), .024, "gunmetal", "gun", 10)
    grip_hand(m, [(-.040, -.104), (-.044, -.124), (-.048, -.144)], .022, (-.098, -.088), -.046,
              trigger=(-.012, -.071), knuckle=(-.032, -.078))
    post_hand(m, .100, -.050, -.160, .019)
    # coiled hose from the housing to the jaw hinge
    for k in range(10):
        a0, a1 = k * .9, (k + 1) * .9
        p0 = (.072 + .012 * math.cos(a0), .030 + k * .014, .020 + .012 * math.sin(a0))
        p1 = (.072 + .012 * math.cos(a1), .030 + (k + 1) * .014, .020 + .012 * math.sin(a1))
        m.tube(p0, p1, .0055, .0055, "rust", "gun", 6)
    # the magnet and the jaws that close around it
    m.ball((0, .245, .0), .040, "cyan", "core", sub=2)
    m.cyl((0, .205, .0), (0, .232, .0), .050, "steel", "core", 14)
    prongs = []
    for i, ang in enumerate((90, 210, 330)):
        c, s_ = math.cos(math.radians(ang)), math.sin(math.radians(ang))
        n = "prong%d" % i
        hinge = (c * .072, .19, s_ * .072); elbow = (c * .115, .29, s_ * .115); tip = (c * .065, .38, s_ * .065)
        m.box((c * .072, .185, s_ * .072), (.040, .045, .040), "gunmetal", "gun", bevel=.008)
        m.cyl((c * .072 - s_ * .024, .19, s_ * .072 + c * .024), (c * .072 + s_ * .024, .19, s_ * .072 - c * .024), .010, "steel", n, 8)
        m.tube(hinge, elbow, .021, .017, "yellow", n, 8); m.tube(elbow, tip, .017, .011, "steel", n, 8)
        m.ball(elbow, .021, "gunmetal", n)
        m.ball(tip, .017, "polymer", n)
        prongs.append((n, hinge, c, s_))
    a = weapon_rig("tether", m, [("core", (0, .24, 0)), ("trigger", (0, -.003, -.058))] + [(p[0], p[1]) for p in prongs])
    def openpose(deg): return {n: (-s * deg, 0, c * deg) for n, h, c, s in prongs}
    idle = {"gun": [(1, (0, 0, 0)), (30, (.8, 0, 0), (0, 0, .005)), (60, (0, 0, 0))]}
    action(a, "idle", idle)
    # rotating a +Y prong about (-s, 0, c) swings its tip outward
    hold = {n: [(1, openpose(24)[n]), (8, openpose(30)[n]), (15, openpose(24)[n])] for n, h, c, s in prongs}
    hold["trigger"] = [(1, PULL)]
    hold["gun"] = [(1, (1, 0, 0)), (4, (-1, 1, 0), (.003, 0, 0)), (8, (1, -1, 0)), (12, (0, 1, 0), (-.003, 0, 0)), (15, (1, 0, 0))]
    action(a, "hold", hold)
    fire = {n: [(1, openpose(24)[n]), (3, openpose(42)[n]), (14, (0, 0, 0))] for n, h, c, s in prongs}
    fire["gun"] = [(1, (0, 0, 0)), (3, (12, 0, 0), (0, -.09, .01)), (14, (0, 0, 0))]
    fire["trigger"] = [(1, (0, 0, 0)), (2, PULL), (9, (0, 0, 0))]
    action(a, "fire", fire)
    action(a, "raise", {"gun": [(1, (-45, 0, 0), (0, -.08, -.25)), (12, (0, 0, 0))]})
    save("tether")

def build_wrench():
    reset(); m = Mesh()
    m.cyl((0, -.04, -.12), (0, .08, .16), .019, "red", "gun", 10)
    m.cyl((0, -.04, -.12), (0, .0, -.027), .024, "polymer", "gun", 10)
    m.box((0, .10, .20), (.038, .055, .10), "steel", "gun", rot=(-23, 0, 0), bevel=.008)
    m.box((0, .165, .235), (.036, .11, .035), "steel", "gun", rot=(-5, 0, 0), bevel=.008)
    m.box((0, .165, .165), (.036, .085, .028), "steel", "gun", rot=(-5, 0, 0), bevel=.008)
    grip_hand(m, [(.004, -.058), (-.006, -.080), (-.015, -.102)], .022, (-.048, -.070), -.028)
    a = weapon_rig("wrench", m, [])
    swing = {"gun": [(1, (0, 0, 0)), (5, (30, -20, -20), (.08, -.05, .08)), (9, (-70, 35, 40), (-.22, .14, -.05)),
                     (13, (-85, 40, 50), (-.26, .08, -.12)), (22, (0, 0, 0))]}
    action(a, "fire", swing)
    action(a, "idle", {"gun": [(1, (0, 0, 0)), (30, (1.2, 0, 0), (0, 0, .004)), (60, (0, 0, 0))]})
    action(a, "raise", {"gun": [(1, (-60, 0, 0), (0, -.08, -.25)), (12, (0, 0, 0))]})
    save("wrench")

# ---------------------------------------------------------------- props
def build_props():
    reset(); m = Mesh()
    m.cyl((0, 0, -.55), (0, 0, .55), .36, "red", sides=18)
    for z in (-.55, -.19, .19, .55): m.cyl((0, 0, z - .022), (0, 0, z + .022), .385, "rust", sides=18)
    m.box((0, -.365, 0), (.22, .012, .22), "yellow", rot=(0, 45, 0))
    m.cyl((.15, .1, .55), (.15, .1, .60), .055, "gunmetal")
    static("barrel", m)
    reset(); m = Mesh()
    m.box((0, 0, 0), (.80, .80, .80), "wood_pale", bevel=.015)
    for x in (-.37, .37):
        for y in (-.37, .37): m.box((x, y, 0), (.09, .09, .83), "wood", bevel=.008)
        for z in (-.37, .37):
            m.box((x, 0, z), (.09, .74, .09), "wood"); m.box((0, x, z), (.74, .09, .09), "wood")
    for y in (-.405, .405): m.box((0, y, 0), (.92, .02, .085), "wood", rot=(0, 45, 0))
    static("crate", m)
    reset(); m = Mesh()
    teeth = 22
    m.cyl((0, 0, -.018), (0, 0, .018), .36, "steel", sides=22)
    for i in range(teeth):
        a = 2 * math.pi * i / teeth
        m.box((math.cos(a) * .385, math.sin(a) * .385, 0), (.075, .045, .022), "steel", rot=(0, 0, math.degrees(a) + 28))
    m.cyl((0, 0, -.045), (0, 0, .045), .09, "rust", sides=12)
    for i in range(4):
        a = i * math.pi / 2
        m.cyl((math.cos(a) * .22, math.sin(a) * .22, -.022), (math.cos(a) * .22, math.sin(a) * .22, .022), .04, "gunmetal")
    static("sawblade", m)
    reset(); m = Mesh()  # cinder block
    for z in (-.09, .09): m.box((0, 0, z), (.55, .27, .06), "white", bevel=.008)
    for x in (-.245, 0, .245): m.box((x, 0, 0), (.06, .27, .13), "white")
    static("block", m)

    reset(); m = Mesh()  # wrecked hatchback (4.2 m x 2 m)
    m.box((0, 0, .62), (1.9, 4.1, .55), "carpaint", bevel=.12)
    m.box((0, .35, 1.12), (1.75, 2.2, .52), "carpaint", bevel=.10, taper=.82)
    for y, rx in ((-.74, 28), (1.43, -22)): m.box((0, y, 1.14), (1.50, .05, .46), "glass", rot=(rx * -1, 0, 0))
    for x in (-.815, .815):
        m.box((x, -.15, 1.14), (.05, .78, .34), "glass"); m.box((x, .82, 1.14), (.05, .78, .34), "glass")
    for x in (-.92, .92):
        for y in (-1.35, 1.35):
            m.cyl((x - .14, y, .40), (x + .14, y, .40), .40, "tyre", sides=16)
            m.cyl((x - .15, y, .40), (x + .15, y, .40), .20, "rust", sides=10)
    for x in (-.65, .65):
        m.box((x, -2.06, .70), (.36, .05, .16), "white"); m.box((x, 2.06, .70), (.30, .05, .16), "red")
    m.box((0, -2.07, .46), (1.85, .12, .16), "gunmetal", bevel=.03); m.box((0, 2.07, .46), (1.85, .12, .16), "gunmetal", bevel=.03)
    m.box((.45, -1.35, .91), (.8, .9, .04), "rust", rot=(3, 0, 8))
    static("car", m)

    reset(); m = Mesh()  # first aid case (green with a white cross)
    m.box((0, 0, .095), (.48, .30, .19), "medgreen", bevel=.035)
    m.box((0, 0, .095), (.49, .31, .018), "gunmetal", bevel=.004)
    for w, h in ((.17, .055), (.055, .17)):
        m.box((0, 0, .192), (w, h, .008), "white")
        m.box((0, -.152, .10), (w * .8, .006, (h if h < w else .13) * .8), "white")
    for x in (-.17, .17): m.box((x, -.155, .11), (.045, .014, .05), "steel", bevel=.004)
    m.tube((-.07, .05, .19), (-.06, .05, .235), .012, .012, "polymer", sides=8)
    m.tube((-.06, .05, .235), (.06, .05, .235), .012, .012, "polymer", sides=8)
    m.tube((.06, .05, .235), (.07, .05, .19), .012, .012, "polymer", sides=8)
    static("medkit", m)

    reset(); m = Mesh()  # open ammunition chest on legs, front faces -Y
    for x in (-.50, .50):
        for y in (-.22, .22): m.box((x, y, .22), (.07, .07, .44), "gunmetal", bevel=.008)
    m.box((0, 0, .46), (1.18, .60, .06), "gunmetal", bevel=.012)
    for y in (-.27, .27): m.box((0, y, .62), (1.14, .045, .28), "olive", bevel=.012)
    for x in (-.55, .55): m.box((x, 0, .62), (.045, .50, .28), "olive", bevel=.012)
    m.box((0, .36, .94), (1.14, .045, .40), "olive", rot=(-16, 0, 0), bevel=.012)
    m.box((0, -.296, .62), (.62, .008, .13), "yellow")
    for i in range(5):
        x = -.42 + i * .21
        m.box((x, .06, .66), (.17, .30, .22), "olive", bevel=.012)
        for r in range(4):
            for c in range(3):
                p = (x - .05 + c * .05, -.04 + r * .065, .77)
                m.cyl(p, (p[0], p[1], .815), .016, "yellow", sides=8)
                m.tube((p[0], p[1], .815), (p[0], p[1], .85), .014, .002, "rust", sides=8)
    for i in range(7):
        x = -.45 + i * .15
        m.cyl((x, -.20, .66), (x, -.20, .76), .033, "red", sides=10)
        m.cyl((x, -.20, .64), (x, -.20, .66), .036, "yellow", sides=10)
    static("ammocrate", m)

    reset(); m = Mesh()  # street lamp
    m.cyl((0, 0, 0), (0, 0, .5), .16, "gunmetal"); m.cyl((0, 0, .4), (0, 0, 4.2), .065, "gunmetal")
    m.tube((0, 0, 4.15), (0, -.7, 4.35), .05, .04, "gunmetal", sides=8)
    m.box((0, -.75, 4.30), (.30, .45, .16), "gunmetal", bevel=.05)
    m.box((0, -.75, 4.21), (.20, .33, .03), "glow")
    static("lamp", m)

    reset(); m = Mesh()  # perk vending machine, front faces -Y
    m.box((0, 0, 1.05), (1.05, .72, 2.10), "white", bevel=.06)
    m.box((0, -.37, 1.30), (.85, .04, 1.10), "glass", bevel=.01)
    for r in range(3):
        m.box((0, -.40, .92 + r * .34), (.80, .03, .025), "steel")
        for c in range(5): m.cyl((-.30 + c * .15, -.40, .94 + r * .34), (-.30 + c * .15, -.40, 1.12 + r * .34), .045, "steel", sides=8)
    m.box((0, -.38, 1.98), (.88, .05, .18), "gunmetal", bevel=.01)
    m.box((0, -.38, .38), (.55, .05, .20), "polymer", bevel=.01)
    m.box((.36, -.39, .64), (.14, .04, .24), "gunmetal")
    static("vending", m)

    reset(); m = Mesh()  # diesel generator with throw lever
    m.box((0, 0, .12), (2.0, 1.0, .12), "gunmetal", "root", bevel=.02)
    m.box((-.25, 0, .70), (1.25, .85, 1.02), "olive", "root", bevel=.07)
    for i in range(6): m.box((-.70 + i * .13, -.44, .72), (.055, .03, .70), "polymer", "root")
    m.cyl((.40, 0, .65), (.95, 0, .65), .34, "gunmetal", "root", 16)
    m.cyl((-.6, .2, 1.2), (-.6, .2, 1.75), .09, "rust", "root")
    m.box((.35, -.46, 1.0), (.42, .08, .50), "yellow", "root", bevel=.02)
    m.cyl((.35, -.52, 1.0), (.35, -.80, 1.28), .028, "steel", "lever", 8)
    m.ball((.35, -.80, 1.28), .065, "red", "lever")
    a = rig("generator", m, [("root", (0, 0, 0), (0, .2, 0), None), ("lever", (.35, -.52, 1.0), (.35, -.8, 1.28), "root")])
    action(a, "off", {"lever": [(1, (0, 0, 0)), (2, (0, 0, 0))]})
    action(a, "on", {"lever": [(1, (0, 0, 0)), (14, (85, 0, 0)), (18, (78, 0, 0))]})
    save("generator")

    reset(); m = Mesh()  # salvage crate (random weapon box)
    m.box((0, 0, .08), (1.7, .75, .14), "gunmetal", "root", bevel=.02)
    for y in (-.34, .34): m.box((0, y, .40), (1.66, .07, .52), "olive", "root", bevel=.015)
    for x in (-.80, .80): m.box((x, 0, .40), (.08, .68, .52), "olive", "root", bevel=.015)
    m.box((0, 0, .20), (1.5, .60, .06), "cyan", "root")
    for x in (-.55, .55): m.box((x, -.385, .42), (.14, .02, .48), "yellow", "root")
    m.box((0, 0, .73), (1.70, .76, .13), "olive", "lid", bevel=.035)
    for x in (-.55, .55): m.box((x, 0, .80), (.14, .78, .025), "yellow", "lid")
    m.box((0, -.40, .70), (.22, .05, .10), "steel", "lid")
    a = rig("supplycrate", m, [("root", (0, 0, 0), (0, .2, 0), None), ("lid", (0, .37, .68), (0, .17, .68), "root")])
    action(a, "closed", {"lid": [(1, (0, 0, 0)), (2, (0, 0, 0))]})
    action(a, "open", {"lid": [(1, (0, 0, 0)), (12, (-112, 0, 0)), (16, (-100, 0, 0)), (20, (-104, 0, 0))]})
    action(a, "close", {"lid": [(1, (-104, 0, 0)), (14, (0, 0, 0)), (17, (-5, 0, 0)), (20, (0, 0, 0))]})
    save("supplycrate")

    reset(); m = Mesh(); random.seed(5)  # overcharger workbench
    m.box((0, 0, .45), (1.5, .8, .9), "gunmetal", bevel=.05)
    m.box((0, 0, .95), (1.6, .9, .10), "steel", bevel=.02)
    for x in (-.6, .6):
        m.cyl((x, .15, 1.0), (x, .15, 1.75), .07, "rust", sides=10)
        for i in range(4): m.cyl((x, .15, 1.12 + i * .16), (x, .15, 1.17 + i * .16), .13, "teal", sides=12)
        m.ball((x, .15, 1.82), .10, "cyan")
    m.box((0, -.41, .55), (.8, .03, .25), "cyan")
    static("overcharger", m)

    reset(); m = Mesh(); random.seed(9)  # occupation spire for the skyline
    for i, ang in enumerate((0, 120, 240)):
        c, s = math.cos(math.radians(ang)), math.sin(math.radians(ang))
        pts = [(c * 14, s * 14, 0), (c * 7, s * 7, 30), (c * 3.5, s * 3.5, 62), (c * 6, s * 6, 92), (c * 1.5, s * 1.5, 118)]
        rad = [4.2, 2.8, 2.0, 1.5, .1]
        for k in range(4):
            m.tube(pts[k], pts[k + 1], rad[k], rad[k + 1], "stone", sides=5, caps="flat", smooth=False)
        for k in range(1, 4):
            m.ball((pts[k][0] * 1.25, pts[k][1] * 1.25, pts[k][2]), .8, "cyan", sub=1)
    for z, r in ((40, 9), (66, 12), (80, 6)):
        n = 18
        for i in range(n):
            a, b = 2 * math.pi * i / n, 2 * math.pi * (i + 1) / n
            m.tube((math.cos(a) * r, math.sin(a) * r, z), (math.cos(b) * r, math.sin(b) * r, z), .8, .8, "stone", sides=5, caps="flat", smooth=False)
    m.ball((0, 0, 66), 3.5, "cyan", sub=1, smooth=False)
    static("spire", m)

# ---------------------------------------------------------------- tung tung tung sahur
def build_tung():
    """A walking log with a face, stick limbs and a baseball bat. Same skeleton and animations as the infected."""
    reset(); random.seed(21)
    m = Mesh(); w = 1.0
    # the body is one tall log, split over three bones so it can sway
    m.tube((0, 0, .93), (0, 0, 1.12), .17, .19, "wood_pale", "hips", 14, jitter=.02)
    m.tube((0, 0, 1.12), (0, 0, 1.34), .19, .20, "wood_pale", "spine", 14, jitter=.02)
    m.tube((0, 0, 1.34), (0, 0, 1.52), .20, .19, "wood_pale", "chest", 14, jitter=.02)
    for z, bone in ((1.0, "hips"), (1.22, "spine"), (1.43, "chest")):     # dark growth rings round the trunk
        m.cyl((0, 0, z - .012), (0, 0, z + .012), .205, "wood", bone, sides=14)
    for c, r, bone in (((.13, -.17, 1.25), .035, "spine"), ((-.12, -.18, 1.4), .03, "chest"), ((.1, -.18, 1.05), .028, "hips")):
        m.ball(c, r, "wood", bone, scale=(1, .5, 1), sub=1)               # knots
    # head: the end of a log, face forward
    m.cyl((0, -.13, 1.76), (0, .14, 1.76), .185, "wood_pale", "head", sides=18)
    m.cyl((0, -.135, 1.76), (0, -.125, 1.76), .15, "wood", "head", sides=18)
    for x in (-.065, .065):
        m.ball((x, -.14, 1.80), .05, "white", "head", scale=(1, .45, 1.25), sub=2)
        m.ball((x * 1.1, -.16, 1.80), .022, "polymer", "head", scale=(1, .5, 1.2), sub=1)
    m.box((0, -.14, 1.70), (.10, .02, .028), "polymer", "head", rot=(0, 0, 0))   # flat little mouth
    m.box((0, -.14, 1.855), (.17, .02, .02), "polymer", "head", rot=(0, 0, 8))   # heavy brow
    # stick limbs
    for side, x in (("L", 1), ("R", -1)):
        sh = (x * .23, 0, 1.46); el = (x * .27, 0, 1.18); wr = (x * .29, -.02, .90)
        m.tube(sh, el, .045, .038, "wood", "upperarm." + side, 8, jitter=.03)
        m.tube(el, wr, .038, .03, "wood", "forearm." + side, 8, jitter=.03)
        m.ball((x * .292, -.03, .86), .05, "wood_pale", "forearm." + side, sub=2)
        hip = (x * .11, 0, .93); kn = (x * .12, -.01, .52); an = (x * .12, 0, .12)
        m.tube(hip, kn, .055, .045, "wood", "thigh." + side, 8, jitter=.03)
        m.tube(kn, an, .045, .038, "wood", "shin." + side, 8, jitter=.03)
        m.box((x * .12, -.05, .055), (.12, .26, .11), "white", "shin." + side, bevel=.03)    # sneakers
        m.box((x * .12, -.05, .03), (.125, .265, .03), "polymer", "shin." + side)
    # the bat, gripped in the right fist and held up and forward
    hand = (-.292, -.03, .86)
    tip = (-.30, -.34, 1.50)
    m.tube(hand, tip, .02, .052, "wood_pale", "forearm.R", 10, "round")
    m.cyl((hand[0], hand[1] + .005, hand[2] - .01), (hand[0], hand[1] - .01, hand[2] + .06), .026, "polymer", "forearm.R", sides=10)  # tape grip
    for t in (.55, .7, .85):
        p = [hand[i] + (tip[i] - hand[i]) * t for i in range(3)]
        m.ball(p, .045 + .006 * t, "wood", "forearm.R", scale=(1, 1, .25), sub=1)
    k = 1.0
    a = rig("tung", m, [(n, Vector(h), Vector(t), par) for n, h, t, par in humanoid_bones(w)])
    humanoid_anims(a, False)
    save("tung")

# ---------------------------------------------------------------- gibs (Super Shotgun)
def build_gibs():
    random.seed(7)
    # torso: torn shirt, split open at the front: ribcage, spine and a spill of guts
    reset(); m = Mesh()
    m.box((0, .035, 0), (.36, .13, .34), "shirt", bevel=.02, taper=.92)      # the back, still dressed
    m.box((-.17, -.03, .0), (.05, .1, .32), "shirt", bevel=.01)             # ragged side flaps
    m.box((.17, -.03, -.02), (.05, .1, .26), "shirt", bevel=.01)
    m.ball((0, -.03, .0), .17, "blood", scale=(1, .45, 1.0), sub=3, jitter=.1)  # raw flesh where the front was
    for z in (-.11, -.04, .03, .10):
        for side in (-1, 1):
            m.tube((side * .015, -.01, z), (side * .17, -.1, z + .03), .016, .011, "bone", sides=6, jitter=.05)
    m.cyl((0, .01, -.17), (0, .01, .19), .024, "bone", sides=8)
    for i in range(9):
        m.ball((0, .01, -.15 + i * .04), .032, "bone", scale=(1, .8, .6), sub=1, smooth=False)
    m.ball((-.07, -.09, .03), .07, "blood", scale=(1, .8, .9), sub=2, jitter=.15)
    m.ball((.07, -.08, .0), .06, "skin_dark", scale=(1, .8, 1.1), sub=2, jitter=.18)
    for k in range(4):
        m.tube((random.uniform(-.06, .06), -.08, -.12), (random.uniform(-.12, .12), -.2 - k * .02, -.28 - k * .05), .03, .022, "blood", sides=7, jitter=.2)
    m.box((0, .0, .185), (.3, .12, .04), "skin_dark", bevel=.01)
    static("gib_torso", m)
    # head: scalp half torn off, jaw hanging, one glowing eye
    reset(); m = Mesh()
    m.ball((0, 0, 0), .12, "skin", scale=(.9, 1, 1.05), sub=3, jitter=.04)
    m.ball((0, .03, .075), .10, "bone", scale=(.95, .95, .55), sub=2, jitter=.05)
    m.ball((0, -.01, .095), .075, "blood", scale=(1, 1, .6), sub=2, jitter=.18)
    m.ball((-.05, -.06, -.02), .04, "blood", scale=(1.2, .8, 1), sub=2, jitter=.2)
    m.ball((-.045, -.1, .02), .018, "eye", sub=1)
    m.box((0, -.04, -.115), (.09, .1, .035), "bone", rot=(-25, 0, 0), bevel=.006)
    for x in (-.03, -.01, .01, .03): m.box((x, -.075, -.095), (.008, .008, .016), "white")
    m.tube((0, .02, -.1), (0, .05, -.21), .045, .03, "blood", sides=8, jitter=.25)
    m.cyl((0, .035, -.1), (0, .045, -.2), .012, "bone", sides=6)
    static("gib_head", m)
    # arm: sleeve, forearm, ragged hand, bone sticking out of the shoulder end
    reset(); m = Mesh()
    m.tube((0, 0, .2), (0, 0, 0), .05, .04, "shirt", sides=9, jitter=.04)
    m.tube((0, 0, 0), (0, 0, -.22), .04, .03, "skin", sides=9, jitter=.04)
    m.ball((0, 0, -.27), .045, "skin", scale=(1, .5, 1.1), sub=2)
    for i in range(4): m.tube((-.02 + i * .013, 0, -.3), (-.02 + i * .013, 0, -.35), .007, .005, "skin", sides=5)
    m.cyl((0, 0, .19), (0, 0, .30), .014, "bone", sides=7)
    m.ball((0, 0, .2), .055, "blood", scale=(1, 1, .45), sub=2, jitter=.15)
    static("gib_arm", m)
    # leg: trouser, boot, torn thigh with the bone showing
    reset(); m = Mesh()
    m.tube((0, 0, .28), (0, 0, -.1), .07, .05, "pants", sides=9, jitter=.04)
    m.tube((0, 0, -.1), (0, 0, -.34), .05, .042, "pants", sides=9, jitter=.04)
    m.box((0, -.04, -.40), (.09, .22, .09), "boot", bevel=.01)
    m.cyl((0, 0, .26), (0, 0, .39), .018, "bone", sides=7)
    m.ball((0, 0, .28), .075, "blood", scale=(1, 1, .45), sub=2, jitter=.15)
    static("gib_leg", m)
    # a few shapeless lumps of meat, one with a shard of bone
    for i in range(3):
        reset(); m = Mesh()
        m.ball((0, 0, 0), .09 + i * .02, "blood", scale=(1.2, .9, .8), sub=2, jitter=.28)
        m.ball((.03, .02, .03), .05, "growth", sub=1, jitter=.3, smooth=False)
        if i != 1: m.cyl((.0, .0, .0), (.06, .03, .1), .012, "bone", sides=6)
        static("gib_meat%d" % i, m)

def build_gibs_special():
    """Gibs for the armoured brute (steel plates and a big torso) and for Tung Tung Tung Sahur (splintered wood)."""
    random.seed(31)
    # ---- brute
    reset(); m = Mesh()                                   # torso with the riot plate still bolted on
    m.box((0, .04, 0), (.52, .2, .46), "shirt", bevel=.03, taper=.92)
    m.box((0, -.13, .02), (.46, .06, .40), "gunmetal", bevel=.02)
    m.box((0, -.17, .08), (.24, .03, .06), "yellow")
    m.ball((.13, -.1, -.1), .11, "blood", scale=(1, .6, 1), sub=2, jitter=.18)           # the torn corner
    for z in (-.14, -.07, 0):
        m.tube((-.25, -.05, z), (-.05, -.15, z + .02), .018, .013, "bone", sides=6)
    m.cyl((0, .09, -.22), (0, .09, .24), .03, "bone", sides=8)
    for k in range(4):
        m.tube((random.uniform(-.12, .12), -.1, -.2), (random.uniform(-.16, .16), -.2 - k * .02, -.38 - k * .05), .04, .03, "blood", sides=7, jitter=.2)
    static("gib_b_torso", m)
    reset(); m = Mesh()                                   # helmet-and-face half
    m.ball((0, 0, 0), .15, "skin", scale=(.95, 1, 1.05), sub=3, jitter=.04)
    m.box((0, -.04, .12), (.27, .27, .09), "gunmetal", bevel=.02)
    m.box((0, -.17, .02), (.2, .03, .06), "gunmetal")
    m.ball((.05, -.1, -.02), .05, "blood", scale=(1.2, .7, 1), sub=2, jitter=.2)
    m.ball((-.055, -.14, .03), .02, "eye", sub=1)
    m.tube((0, .02, -.13), (0, .05, -.26), .06, .04, "blood", sides=8, jitter=.25)
    static("gib_b_head", m)
    reset(); m = Mesh()                                   # arm with a rusty pauldron
    m.tube((0, 0, .24), (0, 0, 0), .08, .065, "shirt", sides=9, jitter=.03)
    m.tube((0, 0, 0), (0, 0, -.26), .065, .05, "skin", sides=9, jitter=.04)
    m.ball((0, 0, -.33), .075, "skin", scale=(1, .6, 1.1), sub=2)
    m.box((0, 0, .2), (.2, .2, .08), "rust", rot=(0, 18, 0), bevel=.02)
    m.cyl((0, 0, .24), (0, 0, .36), .02, "bone", sides=7)
    m.ball((0, 0, .26), .08, "blood", scale=(1, 1, .45), sub=2, jitter=.15)
    static("gib_b_arm", m)
    reset(); m = Mesh()                                   # leg with a steel shin guard
    m.tube((0, 0, .32), (0, 0, -.12), .1, .075, "pants", sides=9, jitter=.04)
    m.tube((0, 0, -.12), (0, 0, -.38), .075, .06, "pants", sides=9, jitter=.04)
    m.box((0, -.07, -.25), (.14, .05, .28), "gunmetal", bevel=.015)
    m.box((0, -.05, -.46), (.12, .26, .11), "boot", bevel=.02)
    m.cyl((0, 0, .3), (0, 0, .44), .024, "bone", sides=7)
    m.ball((0, 0, .32), .1, "blood", scale=(1, 1, .45), sub=2, jitter=.15)
    static("gib_b_leg", m)
    for i in range(2):                                    # bent plates of armour
        reset(); m = Mesh()
        m.box((0, 0, 0), (.22 + i * .08, .02, .17 + i * .06), "gunmetal", rot=(10 * i, 0, 14), bevel=.006)
        m.box((.03, .0, .0), (.07, .022, .07), "yellow" if i == 0 else "rust", rot=(0, 0, 14))
        static("gib_plate%d" % i, m)
    # ---- tung tung tung sahur
    reset(); m = Mesh()                                   # a log section: split open, pale inside with rings
    m.cyl((0, 0, -.17), (0, 0, .17), .19, "wood_pale", sides=14)
    for r in (.06, .11, .16):
        m.cyl((0, 0, .171), (0, 0, .176), r + .008, "wood", sides=14)
        m.cyl((0, 0, .1715), (0, 0, .1765), r - .004, "wood_pale", sides=14)
    for k in range(7):                                    # jagged splinters round the break
        a = k / 7 * 6.28
        m.tube((math.cos(a) * .15, math.sin(a) * .15, -.17), (math.cos(a) * .12, math.sin(a) * .12, -.34 - random.random() * .08), .03, .002, "wood", sides=4, caps="flat", smooth=False)
    static("gib_t_torso", m)
    reset(); m = Mesh()                                   # the face, still staring
    m.cyl((0, -.13, 0), (0, .14, 0), .185, "wood_pale", sides=18)
    m.cyl((0, -.135, 0), (0, -.125, 0), .15, "wood", sides=18)
    for x in (-.065, .065):
        m.ball((x, -.14, .04), .05, "white", scale=(1, .45, 1.25), sub=2)
        m.ball((x * 1.1, -.16, .04), .022, "polymer", scale=(1, .5, 1.2), sub=1)
    m.box((0, -.14, -.06), (.10, .02, .028), "polymer")
    m.box((0, -.14, .095), (.17, .02, .02), "polymer", rot=(0, 0, 8))
    for k in range(5):
        a = k / 5 * 6.28
        m.tube((math.cos(a) * .12, .14, math.sin(a) * .12), (math.cos(a) * .1, .22 + random.random() * .05, math.sin(a) * .1), .025, .002, "wood", sides=4, caps="flat", smooth=False)
    static("gib_t_head", m)
    reset(); m = Mesh()                                   # stick arm, snapped, with the fist
    m.tube((0, 0, .2), (0, 0, -.12), .042, .035, "wood", sides=8, jitter=.03)
    m.ball((0, 0, -.17), .05, "wood_pale", sub=2)
    m.tube((0, 0, .19), (.02, 0, .27), .03, .002, "wood_pale", sides=4, caps="flat", smooth=False)
    static("gib_t_arm", m)
    reset(); m = Mesh()                                   # stick leg with a sneaker
    m.tube((0, 0, .3), (0, 0, -.2), .052, .042, "wood", sides=8, jitter=.03)
    m.box((0, -.05, -.28), (.12, .26, .11), "white", bevel=.03)
    m.box((0, -.05, -.31), (.125, .265, .03), "polymer")
    m.tube((0, 0, .29), (-.02, 0, .38), .035, .002, "wood_pale", sides=4, caps="flat", smooth=False)
    static("gib_t_leg", m)
    reset(); m = Mesh()                                   # the bat, snapped in half
    m.tube((0, 0, -.28), (0, 0, .28), .03, .05, "wood_pale", sides=10, caps="flat", smooth=True)
    m.cyl((0, 0, -.28), (0, 0, -.14), .032, "polymer", sides=10)
    for k in range(5):
        a = k / 5 * 6.28
        m.tube((math.cos(a) * .04, math.sin(a) * .04, .28), (math.cos(a) * .03, math.sin(a) * .03, .36), .018, .002, "wood", sides=4, caps="flat", smooth=False)
    static("gib_t_bat", m)
    for i in range(2):                                    # loose splinters
        reset(); m = Mesh()
        m.tube((0, 0, -.14 - i * .03), (0, 0, .14 + i * .03), .035, .003, "wood_pale", sides=4, caps="flat", smooth=False)
        m.box((.01, 0, 0), (.04, .015, .1), "wood", rot=(0, 0, 10 * i))
        static("gib_splinter%d" % i, m)

if __name__ == "__main__":
    build_infected("infected")
    build_infected("brute", heavy=True)
    build_mite()
    build_tung()
    build_pistol(); build_smg(); build_hk433(); build_ssg(); build_shotgun(); build_arc(); build_tether(); build_wrench()
    build_props()
    build_gibs()
    build_gibs_special()
    build_pipe()
    build_player()
