"""Builds assets/props/props.glb: the organic scenery the arenas scatter
(0.8): palm trees, faceted rocks, bushes, driftwood, beach grass, starfish;
(0.9) the forest: pines, oaks, a fallen log, a stump, ferns, mushrooms,
flowers, and its animals (deer, fox, rabbit, bird), whose legs and wings
are their own meshes so the game can swing them (src/arenas/animals.gd).

    python tools/blender/build_props.py          (Blender 5.3 as a module)

Modelled in code with the weapon kit (weapon_kit.py) in Godot's space: Y up,
metres, the prop standing on its origin. Colours are per corner (toon-lit
in the game by src/shaders/toon_vertex.gdshader); low-poly and faceted so
they sit with the block fighters. One mesh per prop id; src/arenas/props.gd
loads them and draws each kind as one MultiMesh.
"""

import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bpy  # noqa: E402  (first: it makes bmesh importable)
import bmesh  # noqa: E402,I001
from mathutils import Matrix, Vector  # noqa: E402

from weapon_kit import T, Builder  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "props", "props.glb")
MAX_TRIS = 1600

BARK = (0.55, 0.42, 0.28)
BARK_DARK = (0.42, 0.31, 0.2)
LEAF = (0.22, 0.62, 0.24)
LEAF_DARK = (0.14, 0.45, 0.18)
COCONUT = (0.42, 0.3, 0.16)
ROCK = (0.56, 0.54, 0.5)
ROCK_DARK = (0.4, 0.39, 0.37)
SAND_DUST = (0.86, 0.78, 0.58)
MOSS = (0.36, 0.5, 0.26)
DRIFT = (0.66, 0.6, 0.52)
GRASS = (0.55, 0.62, 0.3)
GRASS_DRY = (0.74, 0.7, 0.42)
STAR = (0.95, 0.45, 0.2)
PINE = (0.13, 0.42, 0.25)
PINE_DARK = (0.09, 0.32, 0.2)
PINE_TIP = (0.24, 0.55, 0.3)
OAK = (0.34, 0.62, 0.22)
OAK_DARK = (0.24, 0.5, 0.18)
RING = (0.86, 0.72, 0.5)
FERN = (0.3, 0.58, 0.22)
CAP = (0.88, 0.18, 0.12)
STEM = (0.95, 0.92, 0.84)
DEER = (0.62, 0.4, 0.22)
CREAM = (0.93, 0.86, 0.72)
HOOF = (0.16, 0.12, 0.1)
ANTLER = (0.82, 0.74, 0.6)
FOX = (0.92, 0.45, 0.12)
BUNNY = (0.66, 0.56, 0.46)
ROBIN = (0.45, 0.32, 0.22)
BREAST = (0.95, 0.5, 0.2)
EYE = (0.05, 0.04, 0.05)


# --------------------------------------------------------------- helpers

def blob(b, radius, color, m=Matrix(), rough=0.25, subdiv=1, seed=0, flat_top=0.0, top_color=None, squash=(1, 1, 1)):
    """A faceted lump: an icosphere pushed in and out at random. With
    `top_color`, faces looking up take that colour (sand dust, moss)."""
    rnd = random.Random(seed)
    before = b._start()
    res = bmesh.ops.create_icosphere(b.bm, subdivisions=subdiv, radius=radius)
    verts = res["verts"]
    for v in verts:
        d = v.co.normalized()
        k = 1.0 + rnd.uniform(-rough, rough)
        p = Vector((d.x * squash[0], d.y * squash[1], d.z * squash[2])) * radius * k
        if flat_top > 0.0 and p.y > radius * squash[1] * (1.0 - flat_top):
            p.y = radius * squash[1] * (1.0 - flat_top)
        v.co = m @ p
    faces = b._finish(before, color, smooth=False)
    if top_color is not None:
        bmesh.ops.recalc_face_normals(b.bm, faces=faces)
        for f in faces:
            f.normal_update()
            if f.normal.y > 0.62:   # Y up in prop space
                for loop in f.loops:
                    loop[b.col] = (top_color[0], top_color[1], top_color[2], 1.0)
    return faces


def leaf(b, length, width, color, m, droop=0.5, segs=4):
    """A palm frond: a tapered strip bending down along its length."""
    pts_l, pts_r = [], []
    for i in range(segs + 1):
        u = i / segs
        w = width * math.sin(math.pi * min(u * 1.15, 1.0)) * 0.5 + 0.02
        z = u * length
        y = -droop * (u ** 2) * length
        pts_l.append(m @ Vector((-w, y, z)))
        pts_r.append(m @ Vector((w, y + w * 0.25, z)))
    before = b._start()
    vl = [b.bm.verts.new(p) for p in pts_l]
    vr = [b.bm.verts.new(p) for p in pts_r]
    for i in range(segs):
        b._face([vl[i], vr[i], vr[i + 1], vl[i + 1]])      # one face: the props shader draws both sides
    return b._finish(before, color, smooth=False)


def palm(b, seed, height=6.0, lean=0.18):
    rnd = random.Random(seed)
    side = rnd.uniform(0, math.tau)
    pts = []
    for i in range(6):
        u = i / 5
        off = lean * height * (u ** 1.6)
        pts.append((math.cos(side) * off, u * height, math.sin(side) * off))
    # Trunk: rings of bark, thinner towards the top.
    for i in range(5):
        a, c = Vector(pts[i]), Vector(pts[i + 1])
        r0 = 0.24 - 0.025 * i
        b.tube([tuple(a), tuple(c)], r0, BARK if i % 2 == 0 else BARK_DARK, segs=8, caps=False, smooth=False)
        b.torus(r0 + 0.015, 0.03, BARK_DARK, T(tuple(c), (90, 0, 0)), segs=8, tube_segs=3, smooth=False)
    top = Vector(pts[-1])
    # Crown: fronds all round, coconuts underneath.
    n = 8
    for k in range(n):
        yaw = k * (360.0 / n) + rnd.uniform(-12, 12)
        rise = rnd.uniform(15, 35)
        m = (Matrix.Translation(top) @ Matrix.Rotation(math.radians(yaw), 4, "Y")
             @ Matrix.Rotation(math.radians(-rise), 4, "X"))
        leaf(b, rnd.uniform(2.4, 3.0), rnd.uniform(0.7, 0.9), LEAF if k % 2 == 0 else LEAF_DARK, m, droop=rnd.uniform(0.35, 0.55))
    for k in range(3):
        a = k * 2.1 + rnd.uniform(0, 0.4)
        b.sphere(0.13, COCONUT, T(tuple(top + Vector((math.cos(a) * 0.2, -0.15, math.sin(a) * 0.2)))), segs=6, rings=4, smooth=False)


def rock(b, seed, size, squash):
    blob(b, size, ROCK, rough=0.22, subdiv=2, seed=seed, squash=squash, top_color=SAND_DUST, m=T((0, size * squash[1] * 0.55, 0)))


def bush(b, seed):
    rnd = random.Random(seed)
    for k in range(6):
        a = rnd.uniform(0, math.tau)
        r = rnd.uniform(0.0, 0.45)
        s = rnd.uniform(0.35, 0.55)
        blob(b, s, LEAF if k % 2 else LEAF_DARK, T((math.cos(a) * r, s * 0.75 + rnd.uniform(0, 0.2), math.sin(a) * r)),
             rough=0.18, subdiv=1, seed=seed * 10 + k)


def driftwood(b, seed):
    rnd = random.Random(seed)
    pts = [(-1.4, 0.12, 0.0), (-0.5, 0.18, 0.15), (0.4, 0.14, -0.1), (1.3, 0.1, 0.12)]
    b.tube(pts, 0.13, DRIFT, segs=7, subdiv=2, smooth=False)
    b.tube([(0.2, 0.15, -0.05), (0.6, 0.35, -0.45), (0.8, 0.5, -0.7)], 0.06, DRIFT, segs=6, subdiv=1, smooth=False)
    b.tube([(-0.8, 0.15, 0.1), (-1.0, 0.3, 0.5)], 0.05, DRIFT, segs=6, smooth=False)
    blob(b, 0.22, DRIFT, T((-1.45, 0.14, 0.0)), rough=0.3, subdiv=1, seed=seed)


def grass(b, seed, dry=False):
    rnd = random.Random(seed)
    for k in range(9):
        a = rnd.uniform(0, math.tau)
        h = rnd.uniform(0.45, 0.85)
        tilt = rnd.uniform(10, 32)
        m = T((math.cos(a) * 0.08, 0.0, math.sin(a) * 0.08), (0.0, -math.degrees(a), 0.0)) @ T(rot=(0.0, 0.0, -tilt))
        col = GRASS_DRY if (dry or k % 3 == 0) else GRASS
        b.slab([(-0.035, 0.0), (0.035, 0.0), (0.0, h)], 0.01, col, m)


def starfish(b, seed):
    pts = []
    for k in range(10):
        a = math.pi * 0.5 + k * math.pi / 5
        r = 0.2 if k % 2 == 0 else 0.08
        pts.append((math.cos(a) * r, math.sin(a) * r))
    b.slab(pts, 0.03, STAR, T((0, 0.02, 0), (90, 0, 0)), bevel=0.01)


# ---------------------------------------------------------------- forest (0.9)

def pine(b, seed, height=8.0, tiers=4):
    """A toon pine: a straight trunk and stacked faceted cones, darker at
    the bottom, a lighter tip."""
    rnd = random.Random(seed)
    b.cylinder(0.26, 0.0, height * 0.45, BARK_DARK, segs=7, r1=0.16, smooth=False)
    y = height * 0.2
    for k in range(tiers):
        u = k / max(tiers - 1, 1)
        r = (2.0 - 1.15 * u) * rnd.uniform(0.92, 1.08) * height / 8.0
        h = (2.9 - 0.6 * u) * height / 8.0
        col = PINE_DARK if k % 2 == 0 else PINE
        b.cylinder(r, y, y + h, col, T((0, 0, 0), (0, rnd.uniform(0, 60), 0)), segs=7, r1=0.0, smooth=False)
        y += h * 0.58
    b.cylinder(0.45 * height / 8.0, y, y + 1.1 * height / 8.0, PINE_TIP, segs=6, r1=0.0, smooth=False)


def oak(b, seed):
    rnd = random.Random(seed)
    b.tube([(0, 0, 0), (0.1, 1.6, 0.05), (0.0, 3.0, -0.1)], [0.42, 0.3, 0.24], BARK, segs=8, smooth=False)
    b.tube([(0.0, 2.4, 0.0), (1.1, 3.4, 0.3)], [0.16, 0.1], BARK, segs=6, smooth=False)
    b.tube([(0.0, 2.7, 0.0), (-0.9, 3.7, -0.4)], [0.15, 0.09], BARK, segs=6, smooth=False)
    for k, (x, y, z, r) in enumerate([(0, 4.6, 0, 2.1), (1.4, 4.0, 0.5, 1.5), (-1.3, 4.2, -0.6, 1.6), (0.3, 4.0, -1.4, 1.4),
                                      (-0.4, 3.9, 1.4, 1.4), (0.2, 5.6, 0.2, 1.3)]):
        blob(b, r, OAK if k % 2 == 0 else OAK_DARK, T((x, y, z)), rough=0.16, subdiv=1, seed=seed * 7 + k, squash=(1.0, 0.82, 1.0))


def log(b, seed):
    """A fallen log lying along X (4 m), cut ends showing the rings, moss on top."""
    b.tube([(-2.0, 0.42, 0.0), (0.0, 0.45, 0.04), (2.0, 0.42, 0.0)], 0.42, BARK, segs=9, caps=False, smooth=False)
    for x in (-2.0, 2.0):
        b.cylinder(0.4, -0.02, 0.02, RING, T((x, 0.42, 0.0), (0, 0, 90)), segs=9, smooth=False)
        b.cylinder(0.2, -0.03, 0.03, (0.7, 0.55, 0.36), T((x, 0.42, 0.0), (0, 0, 90)), segs=9, smooth=False)
    blob(b, 0.5, MOSS, T((0.6, 0.78, 0.0)), rough=0.2, subdiv=1, seed=seed, squash=(2.2, 0.35, 0.9))
    b.tube([(0.9, 0.6, 0.2), (1.3, 1.1, 0.6)], [0.09, 0.05], BARK, segs=5, smooth=False)


def log_bridge(b, seed):
    """A tall pine fallen across the gorge: 15 m along X, branch stubs,
    moss along the top, the root plate at one end."""
    b.tube([(-7.5, 0.0, 0.0), (-2.5, 0.06, 0.05), (2.5, 0.04, -0.05), (7.5, -0.02, 0.0)], [0.62, 0.58, 0.52, 0.46], BARK, segs=10,
           caps=False, smooth=False)
    b.cylinder(0.44, -0.02, 0.02, RING, T((7.5, -0.02, 0.0), (0, 0, 90)), segs=10, smooth=False)
    blob(b, 1.3, BARK_DARK, T((-7.9, 0.0, 0.0)), rough=0.3, subdiv=1, seed=seed, squash=(0.45, 1.0, 1.0))
    for k, x in enumerate([-5.0, -1.5, 2.0, 5.2]):
        side = 1 if k % 2 else -1
        b.tube([(x, 0.2, side * 0.4), (x + 0.4, 0.7, side * 1.1)], [0.12, 0.06], BARK, segs=5, smooth=False)
    for k, x in enumerate([-4.0, -0.5, 3.5]):
        blob(b, 0.6, MOSS, T((x, 0.5, 0.0)), rough=0.2, subdiv=1, seed=seed + k, squash=(2.0, 0.22, 0.75))


def stump(b, seed):
    b.cylinder(0.55, 0.0, 0.7, BARK, segs=9, r1=0.48, smooth=False)
    b.cylinder(0.46, 0.7, 0.74, RING, segs=9, smooth=False)
    for a in (0, 130, 250):
        r = math.radians(a)
        b.tube([(math.cos(r) * 0.4, 0.15, math.sin(r) * 0.4), (math.cos(r) * 0.85, 0.0, math.sin(r) * 0.85)], [0.16, 0.08], BARK,
               segs=5, smooth=False)
    blob(b, 0.22, MOSS, T((0.3, 0.6, 0.25)), rough=0.2, subdiv=1, seed=seed, squash=(1.2, 0.5, 1.0))


def fern(b, seed):
    rnd = random.Random(seed)
    for k in range(7):
        yaw = k * 360.0 / 7 + rnd.uniform(-15, 15)
        m = T((0, 0.05, 0), (0, yaw, 0)) @ T(rot=(-55 + rnd.uniform(-10, 10), 0, 0))
        leaf(b, rnd.uniform(0.7, 1.0), 0.32, FERN if k % 2 else LEAF_DARK, m, droop=0.6, segs=4)


def mushrooms(b, seed):
    rnd = random.Random(seed)
    for k, (x, z, s) in enumerate([(0.0, 0.0, 1.0), (0.22, 0.12, 0.65), (-0.18, 0.16, 0.5)]):
        b.cylinder(0.05 * s, 0.0, 0.28 * s, STEM, T((x, 0, z)), segs=6, smooth=False)
        b.lathe([(0.0, 0.24 * s), (0.17 * s, 0.25 * s, "S"), (0.16 * s, 0.31 * s), (0.08 * s, 0.37 * s), (0.0, 0.38 * s)], CAP,
                T((x, 0, z)), segs=8, smooth=False)
        for d in range(4):
            a = d * 1.6 + k
            b.sphere(0.022 * s, STEM, T((x + math.cos(a) * 0.1 * s, 0.335 * s, z + math.sin(a) * 0.1 * s)), segs=4, rings=2, smooth=False)


def flowers(b, seed):
    rnd = random.Random(seed)
    cols = [(0.98, 0.85, 0.2), (0.95, 0.95, 0.95), (0.75, 0.45, 0.95), (1.0, 0.5, 0.6)]
    for k in range(6):
        x, z = rnd.uniform(-0.35, 0.35), rnd.uniform(-0.35, 0.35)
        h = rnd.uniform(0.25, 0.45)
        b.tube([(x, 0.0, z), (x + 0.02, h, z)], 0.012, GRASS, segs=4, caps=False, smooth=False)
        c = cols[k % len(cols)]
        for p in range(5):
            a = p * math.tau / 5
            b.slab([(0, 0), (0.045, 0.02), (0.06, 0), (0.045, -0.02)], 0.01, c, T((x + 0.02, h, z), (90, math.degrees(a), 0)))
        b.sphere(0.025, (1.0, 0.75, 0.15), T((x + 0.02, h + 0.01, z)), segs=5, rings=3, smooth=False)


# Animals stand on their origin facing +Z. Legs hang from the origin (the
# hip) down -Y, so turning them about X swings them.

def deer(b, seed, stag=True):
    b.sphere(0.5, DEER, T((0, 1.05, 0), scale=1.0) @ Matrix.Diagonal((0.48, 0.5, 1.15, 1.0)), segs=10, rings=6, smooth=False)
    b.sphere(0.4, CREAM, T((0, 0.92, 0.05)) @ Matrix.Diagonal((0.4, 0.32, 0.95, 1.0)), segs=8, rings=5, smooth=False)
    b.tube([(0, 1.2, 0.45), (0, 1.6, 0.62), (0, 1.78, 0.7)], [0.16, 0.12, 0.11], DEER, segs=7, smooth=False)
    b.sphere(0.17, DEER, T((0, 1.82, 0.78)) @ Matrix.Diagonal((0.8, 0.85, 1.1, 1.0)), segs=8, rings=5, smooth=False)
    b.cylinder(0.08, 0.0, 0.2, DEER, T((0, 1.76, 0.86), (90, 0, 0)), segs=6, r1=0.06, smooth=False)
    b.sphere(0.04, HOOF, T((0, 1.77, 1.06)), segs=5, rings=3, smooth=False)
    for sx in (-1, 1):
        b.sphere(0.03, EYE, T((sx * 0.11, 1.87, 0.86)), segs=5, rings=3, smooth=False)
        b.slab([(0, 0), (0.07, 0.06), (0.17, 0.05), (0.1, -0.02)], 0.02, DEER, T((sx * 0.1, 1.92, 0.7), (0, 0, sx * 30)) @ Matrix.Diagonal((sx, 1, 1, 1)))
        if stag:
            b.tube([(sx * 0.07, 1.95, 0.75), (sx * 0.2, 2.25, 0.7), (sx * 0.3, 2.45, 0.58)], [0.03, 0.022, 0.015], ANTLER, segs=5, smooth=False)
            b.tube([(sx * 0.16, 2.18, 0.71), (sx * 0.14, 2.38, 0.84)], [0.02, 0.012], ANTLER, segs=4, smooth=False)
            b.tube([(sx * 0.25, 2.35, 0.64), (sx * 0.36, 2.52, 0.74)], [0.018, 0.01], ANTLER, segs=4, smooth=False)
    b.cylinder(0.08, 0.0, 0.18, CREAM, T((0, 1.18, -0.56), (-120, 0, 0)), segs=6, r1=0.03, smooth=False)


def deer_leg(b, seed):
    b.tube([(0, 0.05, 0), (0, -0.38, 0.03), (0, -0.82, -0.02)], [0.085, 0.05, 0.04], DEER, segs=6, smooth=False)
    b.cylinder(0.045, -0.95, -0.82, HOOF, segs=6, smooth=False)


def fox(b, seed):
    b.sphere(0.3, FOX, T((0, 0.42, 0)) @ Matrix.Diagonal((0.55, 0.55, 1.2, 1.0)), segs=9, rings=6, smooth=False)
    b.sphere(0.2, CREAM, T((0, 0.38, 0.2)) @ Matrix.Diagonal((0.6, 0.6, 0.9, 1.0)), segs=7, rings=4, smooth=False)
    b.sphere(0.15, FOX, T((0, 0.58, 0.42)) @ Matrix.Diagonal((1.0, 0.9, 1.0, 1.0)), segs=8, rings=5, smooth=False)
    b.cylinder(0.08, 0.0, 0.18, CREAM, T((0, 0.54, 0.5), (90, 0, 0)), segs=6, r1=0.02, smooth=False)
    b.sphere(0.025, EYE, T((0, 0.55, 0.69)), segs=4, rings=2, smooth=False)
    for sx in (-1, 1):
        b.sphere(0.022, EYE, T((sx * 0.08, 0.62, 0.53)), segs=4, rings=3, smooth=False)
        b.cylinder(0.06, 0.0, 0.14, FOX, T((sx * 0.08, 0.68, 0.4), (0, 0, -sx * 12)), segs=4, r1=0.0, smooth=False)
    b.tube([(0, 0.45, -0.32), (0, 0.45, -0.6), (0, 0.38, -0.85)], [0.08, 0.14, 0.1], FOX, segs=7, smooth=False)
    b.sphere(0.08, CREAM, T((0, 0.37, -0.93)), segs=6, rings=4, smooth=False)


def fox_leg(b, seed):
    b.tube([(0, 0.02, 0), (0, -0.3, 0.0)], [0.05, 0.035], HOOF, segs=5, smooth=False)


def rabbit(b, seed):
    b.sphere(0.16, BUNNY, T((0, 0.17, 0)) @ Matrix.Diagonal((0.85, 0.95, 1.15, 1.0)), segs=8, rings=5, smooth=False)
    b.sphere(0.1, BUNNY, T((0, 0.3, 0.14)), segs=7, rings=5, smooth=False)
    b.sphere(0.05, CREAM, T((0, 0.15, -0.18)), segs=5, rings=3, smooth=False)
    for sx in (-1, 1):
        b.sphere(0.02, EYE, T((sx * 0.06, 0.33, 0.2)), segs=4, rings=2, smooth=False)
        b.sphere(0.06, BUNNY, T((sx * 0.04, 0.47, 0.1), (-15, 0, sx * 10)) @ Matrix.Diagonal((0.4, 1.6, 0.25, 1.0)), segs=6, rings=4, smooth=False)
    b.sphere(0.06, CREAM, T((0, 0.1, 0.12)) @ Matrix.Diagonal((1.2, 0.6, 1.2, 1.0)), segs=5, rings=3, smooth=False)


def bird(b, seed):
    b.sphere(0.1, ROBIN, T((0, 0.12, 0)) @ Matrix.Diagonal((0.8, 0.85, 1.2, 1.0)), segs=7, rings=5, smooth=False)
    b.sphere(0.07, BREAST, T((0, 0.1, 0.05)) @ Matrix.Diagonal((0.9, 1.0, 0.8, 1.0)), segs=6, rings=4, smooth=False)
    b.sphere(0.06, ROBIN, T((0, 0.2, 0.08)), segs=6, rings=4, smooth=False)
    b.cylinder(0.018, 0.0, 0.06, (0.95, 0.75, 0.2), T((0, 0.2, 0.13), (90, 0, 0)), segs=4, r1=0.0, smooth=False)
    b.slab([(-0.04, 0), (0.04, 0), (0.05, -0.14), (-0.05, -0.14)], 0.012, ROBIN, T((0, 0.13, -0.1), (100, 0, 0)))
    for sx in (-1, 1):
        b.sphere(0.012, EYE, T((sx * 0.04, 0.22, 0.11)), segs=4, rings=2, smooth=False)


def bird_wing(b, seed):
    """The right wing, from the shoulder out along +X (the left is mirrored)."""
    b.slab([(0.0, 0.05), (0.08, 0.06), (0.2, 0.0), (0.24, -0.06), (0.1, -0.08), (0.0, -0.05)], 0.012, ROBIN, T((0, 0, 0), (90, 0, 0)))


PROPS = {
    "palm_a": lambda b: palm(b, 1, 6.2, 0.18),
    "palm_b": lambda b: palm(b, 7, 5.2, 0.28),
    "palm_c": lambda b: palm(b, 13, 7.0, 0.1),
    "rock_a": lambda b: rock(b, 3, 1.0, (1.2, 0.8, 1.0)),
    "rock_b": lambda b: rock(b, 5, 1.0, (1.0, 1.1, 0.9)),
    "rock_c": lambda b: rock(b, 9, 1.0, (1.5, 0.55, 1.1)),
    "rock_d": lambda b: rock(b, 21, 1.0, (0.8, 1.4, 0.8)),
    "bush": lambda b: bush(b, 4),
    "driftwood": lambda b: driftwood(b, 2),
    "grass": lambda b: grass(b, 6),
    "grass_dry": lambda b: grass(b, 8, True),
    "starfish": lambda b: starfish(b, 1),
    "pine_a": lambda b: pine(b, 3, 8.5, 4),
    "pine_b": lambda b: pine(b, 8, 6.5, 3),
    "oak": lambda b: oak(b, 5),
    "log": lambda b: log(b, 2),
    "stump": lambda b: stump(b, 4),
    "log_bridge": lambda b: log_bridge(b, 3),
    "fern": lambda b: fern(b, 6),
    "mushrooms": lambda b: mushrooms(b, 1),
    "flowers": lambda b: flowers(b, 9),
    "deer": lambda b: deer(b, 1, True),
    "doe": lambda b: deer(b, 2, False),
    "deer_leg": lambda b: deer_leg(b, 1),
    "fox": lambda b: fox(b, 1),
    "fox_leg": lambda b: fox_leg(b, 1),
    "rabbit": lambda b: rabbit(b, 1),
    "bird": lambda b: bird(b, 1),
    "bird_wing": lambda b: bird_wing(b, 1),
}


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    to_blender = Matrix.Rotation(math.radians(90), 4, "X")     # Godot (x, y, z) -> Blender (x, -z, y)
    total = 0
    for pid, design in PROPS.items():
        b = Builder()
        design(b)
        tris = b.tri_count()
        total += tris
        if tris > MAX_TRIS:
            raise SystemExit("%s: %d triangles (budget %d)" % (pid, tris, MAX_TRIS))
        b.bm.transform(to_blender)
        bmesh.ops.recalc_face_normals(b.bm, faces=list(b.bm.faces))
        me = bpy.data.meshes.new(pid)
        b.bm.to_mesh(me)
        b.bm.free()
        attr = me.color_attributes.get("Col")
        if attr is not None:
            me.color_attributes.active_color = attr
        ob = bpy.data.objects.new(pid, me)
        bpy.context.scene.collection.objects.link(ob)
        print("%-10s %5d tris" % (pid, tris))
    print("total %d tris, %d props" % (total, len(PROPS)))
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_materials="NONE", export_vertex_color="ACTIVE",
                              export_yup=True, export_apply=False, export_texcoords=False, export_normals=True)
    print("wrote", OUT)


if __name__ == "__main__":
    build()
