"""Builds assets/fighters/characters.glb: the toon fighters (0.9) that
replace the block people. Every body part and piece of clothing is its own
mesh, skinned to the fighter rig (rigkit.BONES, fingers included), so the
game can put any combination together into one mesh (src/fighter/
character_parts.gd): one draw call per fighter, recoloured per player.

    python tools/blender/build_characters.py      (Blender 5.3 as a module)

Modelled in code, in the rig's rest pose (T-pose, armature space: Z up,
facing -Y, the character's left is +X). Shapes are lofts of rounded
cross-sections (torso, limbs, clothes), ellipsoids (head, eyes) and cones
(spiky hair). Weights come from the distance to each allowed bone.

Vertex colours: RGB is a shade (1 = the slot's colour as is, lower for
seams, pockets, cuffs), alpha picks the colour slot the game paints with
(SLOTS) and whether the outline draws round it.
"""

import math
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import bpy  # noqa: E402  (first: it makes bmesh importable)
import bmesh  # noqa: E402,I001
from mathutils import Matrix, Vector  # noqa: E402

import rigkit  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
OUT = os.path.join(ROOT, "assets", "fighters", "characters.glb")

# Colour slots: vertex alpha = index * 0.1 + 0.025, or + 0.075 for a small
# detail the outline skips (eyes, laces, pockets...). "fixed" keeps the RGB.
SLOTS = ["fixed", "skin", "top", "accent", "bottom", "trim", "shoes", "sole", "hair", "hat"]
WHITE = (0.96, 0.96, 0.94)
INK = (0.07, 0.06, 0.08)
EYE_WHITE = (0.97, 0.97, 0.98)
GOLD = (1.0, 0.78, 0.2)
MOUTH = (0.32, 0.12, 0.12)


class Part:
    """One mesh: vertices, faces, a colour per face corner, allowed bones."""

    def __init__(self, name, bones):
        self.name = name
        self.bones = bones
        self.bm = bmesh.new()
        self.col = self.bm.loops.layers.float_color.new("Col")
        self.detail = False        # True: no outline round what is added

    def _paint(self, faces, shade, slot):
        s = shade if isinstance(shade, tuple) else (shade, shade, shade)
        c = (s[0], s[1], s[2], SLOTS.index(slot) * 0.1 + (0.075 if self.detail else 0.025))
        for f in faces:
            f.smooth = True
            for loop in f.loops:
                loop[self.col] = c

    def face(self, verts):
        try:
            return self.bm.faces.new(verts)
        except ValueError:
            return None

    # -------------------------------------------------------------- shapes

    def loft(self, sections, slot, shade=1.0, segs=14, caps=(True, True), power=2.0):
        """Rings along a path. Each section: (centre, u axis, v axis, ru, rv);
        a ring is a rounded rectangle (power > 2) or ellipse (2)."""
        rings = []
        for c, u, v, ru, rv in sections:
            c, u, v = Vector(c), Vector(u).normalized(), Vector(v).normalized()
            ring = []
            for k in range(segs):
                a = 2 * math.pi * k / segs
                ca, sa = math.cos(a), math.sin(a)
                e = 2.0 / power
                x = math.copysign(abs(ca) ** e, ca) * ru
                y = math.copysign(abs(sa) ** e, sa) * rv
                ring.append(self.bm.verts.new(c + u * x + v * y))
            rings.append(ring)
        faces = []
        for i in range(len(rings) - 1):
            a, b = rings[i], rings[i + 1]
            for k in range(segs):
                f = self.face([a[k], a[(k + 1) % segs], b[(k + 1) % segs], b[k]])
                if f:
                    faces.append(f)
        for end, ring in ((caps[0], rings[0]), (caps[1], rings[-1])):
            if not end:
                continue
            centre = self.bm.verts.new(sum((v.co for v in ring), Vector()) / len(ring))
            for k in range(segs):
                f = self.face([ring[(k + 1) % segs], ring[k], centre] if ring is rings[0] else [ring[k], ring[(k + 1) % segs], centre])
                if f:
                    faces.append(f)
        self._paint(faces, shade, slot)
        return faces

    def ellipsoid(self, centre, radii, slot, shade=1.0, segs=16, rings=10, m=None, squash_below=1.0, z_cut=None):
        """An ellipsoid; `squash_below` narrows the lower half (a chin);
        `z_cut` (-1..1) cuts it flat below that height (a cap)."""
        c = Vector(centre)
        rx, ry, rz = radii
        lo = -1.0 if z_cut is None else z_cut
        grid = []
        for i in range(rings + 1):
            t = lo + (1.0 - lo) * i / rings          # -1 bottom .. 1 top (in z)
            t = max(-1.0, min(1.0, t))
            ang = math.asin(t)
            rr = math.cos(ang)
            narrow = 1.0 if t >= 0 else 1.0 - (1.0 - squash_below) * (-t)
            row = []
            if i == rings:
                row = [self.bm.verts.new(self._xf(c, Vector((0, 0, rz)), m))]
            elif i == 0 and z_cut is None:
                row = [self.bm.verts.new(self._xf(c, Vector((0, 0, -rz)), m))]
            else:
                for k in range(segs):
                    a = 2 * math.pi * k / segs
                    p = Vector((math.cos(a) * rx * rr * narrow, math.sin(a) * ry * rr * narrow, t * rz))
                    row.append(self.bm.verts.new(self._xf(c, p, m)))
            grid.append(row)
        faces = []
        for i in range(rings):
            a, b = grid[i], grid[i + 1]
            for k in range(segs):
                if len(a) == 1:
                    f = self.face([a[0], b[(k + 1) % segs], b[k]])
                elif len(b) == 1:
                    f = self.face([a[k], a[(k + 1) % segs], b[0]])
                else:
                    f = self.face([a[k], a[(k + 1) % segs], b[(k + 1) % segs], b[k]])
                if f:
                    faces.append(f)
        if z_cut is not None:
            ring = grid[0]
            ctr = self.bm.verts.new(sum((v.co for v in ring), Vector()) / len(ring))
            for k in range(segs):
                f = self.face([ring[(k + 1) % segs], ring[k], ctr])
                if f:
                    faces.append(f)
        self._paint(faces, shade, slot)
        return faces

    @staticmethod
    def _xf(c, p, m):
        return c + (m @ p if m is not None else p)

    def tube(self, points, radius, slot, shade=1.0, segs=8, closed=False, squash=1.0):
        """A round tube through `points` (a ring when `closed`); `radius`
        is a number or one per point; `squash` flattens it along Z-ish."""
        pts = [Vector(q) for q in points]
        n = len(pts)
        radii = radius if isinstance(radius, (list, tuple)) else [radius] * n
        rings = []
        for i, c in enumerate(pts):
            if closed:
                t = (pts[(i + 1) % n] - pts[(i - 1) % n]).normalized()
            else:
                t = (pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]).normalized()
            ref = Z if abs(t.dot(Z)) < 0.9 else X
            u = t.cross(ref).normalized()
            v = t.cross(u).normalized()
            ring = []
            for k in range(segs):
                a = 2 * math.pi * k / segs
                ring.append(self.bm.verts.new(c + (u * math.cos(a) + v * math.sin(a) * squash) * radii[i]))
            rings.append(ring)
        faces = []
        last = n if closed else n - 1
        for i in range(last):
            a, b = rings[i], rings[(i + 1) % n]
            for k in range(segs):
                f = self.face([a[k], a[(k + 1) % segs], b[(k + 1) % segs], b[k]])
                if f:
                    faces.append(f)
        if not closed:
            for ring in (rings[0], rings[-1]):
                ctr = self.bm.verts.new(sum((v.co for v in ring), Vector()) / segs)
                for k in range(segs):
                    f = self.face([ring[k], ring[(k + 1) % segs], ctr])
                    if f:
                        faces.append(f)
        self._paint(faces, shade, slot)
        return faces

    def cone(self, base, tip, radius, slot, shade=1.0, segs=6):
        base, tip = Vector(base), Vector(tip)
        d = (tip - base).normalized()
        u = d.orthogonal().normalized()
        v = d.cross(u).normalized()
        ring = [self.bm.verts.new(base + (u * math.cos(2 * math.pi * k / segs) + v * math.sin(2 * math.pi * k / segs)) * radius)
                for k in range(segs)]
        t = self.bm.verts.new(tip)
        faces = [self.face([ring[k], ring[(k + 1) % segs], t]) for k in range(segs)]
        faces.append(self.face(list(reversed(ring))))
        self._paint([f for f in faces if f], shade, slot)

    def box(self, centre, size, slot, shade=1.0, rot=None):
        before = set(self.bm.faces)
        m = Matrix.Translation(Vector(centre))
        if rot is not None:
            m = m @ rot.to_4x4()
        m = m @ Matrix.Diagonal((size[0], size[1], size[2], 1.0))
        bmesh.ops.create_cube(self.bm, size=1.0, matrix=m)
        faces = [f for f in self.bm.faces if f not in before]
        self._paint(faces, shade, slot)
        for f in faces:
            f.smooth = False


# ------------------------------------------------------------ helpers

X, Y, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1))
HEAD_C = Vector((0.0, -0.005, 1.745))
HEAD_R = (0.152, 0.148, 0.172)


def head_front(x, z):
    """A point on the head's face at (x, z), and its outward normal."""
    rx, ry, rz = HEAD_R
    u = x / rx
    w = (z - HEAD_C.z) / rz
    q = max(0.0, 1.0 - u * u - w * w)
    y = HEAD_C.y - ry * math.sqrt(q)
    n = Vector((x / (rx * rx), (y - HEAD_C.y) / (ry * ry), (z - HEAD_C.z) / (rz * rz))).normalized()
    return Vector((x, y, z)), n


def vsec(z, cx, cy, rx, ry):
    """A horizontal section (vertical lofts: torso, legs)."""
    return ((cx, cy, z), X, Y, rx, ry)


def arm_sec(side, x, rz, ry, cz=1.44, cy=0.0):
    """A section across an arm in the T-pose (lofts along X)."""
    return ((side * x, cy, cz), Z, Y, rz, ry)


def sides():
    return ((1.0, "Left"), (-1.0, "Right"))


# ------------------------------------------------------------ body parts

def build_head(p):
    p.ellipsoid(HEAD_C, HEAD_R, "skin", segs=20, rings=14, squash_below=0.82)
    p.detail = True
    for s, _ in sides():
        p.ellipsoid((s * 0.146, 0.005, 1.735), (0.016, 0.026, 0.038), "skin", 0.9, segs=8, rings=5)
    nose, _ = head_front(0.0, 1.71)
    p.ellipsoid(nose + Vector((0, -0.004, 0)), (0.013, 0.012, 0.02), "skin", 0.94, segs=8, rings=5)


def build_neck(p):
    p.loft([vsec(1.46, 0, 0.0, 0.058, 0.055), vsec(1.62, 0, 0.0, 0.056, 0.054)], "skin", 0.93, segs=12, caps=(False, False))


def eye(p, s, look="open", brow=0.0, brow_y=0.0, lid=0.0):
    """One eye on side `s`: a dark rim, the white, the pupil, an upper lid
    (0 open .. 1 shut), a brow tilted by `brow` degrees."""
    x, z = s * 0.056, 1.752
    c, n = head_front(x, z)
    m = Matrix.Rotation(math.atan2(n.x, -n.y), 3, "Z")
    p.ellipsoid(c + n * 0.002, (0.040, 0.01, 0.044), "fixed", INK, segs=14, rings=6, m=m)
    p.ellipsoid(c + n * 0.006, (0.034, 0.01, 0.038), "fixed", EYE_WHITE, segs=14, rings=6, m=m)
    pup = (0.0 if look == "open" else 0.0)
    p.ellipsoid(c + n * 0.012 + Vector((-s * 0.004 * pup, 0, -0.004)), (0.015, 0.006, 0.017), "fixed", INK, segs=10, rings=4, m=m)
    p.ellipsoid(c + n * 0.016 + Vector((s * 0.004, 0, 0.006)), (0.004, 0.003, 0.004), "fixed", WHITE, segs=6, rings=3, m=m)
    if lid > 0.0:
        # The upper lid: skin over the top of the eye, a dark lash line.
        top = 0.044 * (1.0 - 2.0 * lid)
        cz = (0.046 + top) * 0.5
        h = (0.046 - top) * 0.5
        p.ellipsoid(c + n * 0.014 + Vector((0, 0, cz)), (0.040, 0.008, h), "skin", 1.0, segs=12, rings=4, m=m)
        p.ellipsoid(c + n * 0.016 + Vector((0, 0, top + 0.002)), (0.040, 0.006, 0.0045), "fixed", INK, segs=12, rings=3, m=m)
    bc, bn = head_front(s * 0.06, 1.808 + brow_y)
    rot = Matrix.Rotation(math.atan2(bn.x, -bn.y), 3, "Z") @ Matrix.Rotation(math.radians(brow * s), 3, "Y")
    p.ellipsoid(bc + bn * 0.006, (0.04, 0.009, 0.0095), "hair", 0.55, segs=10, rings=4, m=rot)


def mouth(p, kind):
    c, n = head_front(0.0, 1.655)
    if kind == "flat":
        p.ellipsoid(c + n * 0.004, (0.03, 0.006, 0.004), "fixed", INK, segs=10, rings=3)
    elif kind == "smile":
        for k in range(7):
            t = (k - 3) / 3.0
            q, qn = head_front(t * 0.034, 1.655 + 0.012 * t * t)
            p.ellipsoid(q + qn * 0.004, (0.008, 0.005, 0.0045), "fixed", INK, segs=6, rings=3)
    elif kind == "grin":
        p.ellipsoid(c + n * 0.004 + Vector((0, 0, -0.002)), (0.042, 0.007, 0.016), "fixed", MOUTH, segs=12, rings=4)
        p.ellipsoid(c + n * 0.008 + Vector((0, 0, 0.004)), (0.036, 0.006, 0.0075), "fixed", WHITE, segs=12, rings=3)
    elif kind == "o":
        p.ellipsoid(c + n * 0.004 + Vector((0, 0, -0.004)), (0.013, 0.006, 0.016), "fixed", MOUTH, segs=10, rings=4)
    elif kind == "frown":
        for k in range(7):
            t = (k - 3) / 3.0
            q, qn = head_front(t * 0.03, 1.66 - 0.01 * t * t)
            p.ellipsoid(q + qn * 0.004, (0.008, 0.005, 0.0045), "fixed", INK, segs=6, rings=3)


FACES = {
    "fierce": dict(brow=-18.0, brow_y=-0.008, lid=0.12, mouth="flat"),
    "calm": dict(brow=6.0, brow_y=0.0, lid=0.42, mouth="flat"),       # the cool, half-lidded look
    "happy": dict(brow=10.0, brow_y=0.012, lid=0.0, mouth="smile"),
    "grin": dict(brow=-8.0, brow_y=0.0, lid=0.1, mouth="grin"),
    "surprised": dict(brow=8.0, brow_y=0.02, lid=0.0, mouth="o"),
    "shades": dict(shades=True, mouth="smile"),
}


def build_face(p, spec):
    if spec.get("shades"):
        for s, _ in sides():
            c, n = head_front(s * 0.058, 1.752)
            m = Matrix.Rotation(math.atan2(n.x, -n.y), 3, "Z")
            p.ellipsoid(c + n * 0.012, (0.048, 0.01, 0.034), "fixed", (0.05, 0.05, 0.08), segs=12, rings=5, m=m)
            p.ellipsoid(c + n * 0.018 + Vector((s * 0.012, 0, 0.012)), (0.012, 0.004, 0.006), "fixed", (0.6, 0.7, 0.9), segs=6, rings=3, m=m)
        bridge, bn = head_front(0.0, 1.765)
        p.box(bridge + bn * 0.012, (0.04, 0.012, 0.01), "fixed", (0.05, 0.05, 0.08))
        for s, _ in sides():
            p.box((s * 0.147, -0.04, 1.765), (0.012, 0.11, 0.01), "fixed", (0.05, 0.05, 0.08))
    else:
        for s, _ in sides():
            eye(p, s, brow=spec["brow"], brow_y=spec["brow_y"], lid=spec["lid"])
    mouth(p, spec["mouth"])


def build_hands(p):
    """Palms and fingers, along the finger bones (the game curls them)."""
    rest = {b[0]: (Vector(b[2]), Vector(b[3])) for b in rigkit.BONES}
    for s, side in sides():
        sgn = 1.0 if side == "Right" else -1.0
        hand_h, hand_t = rest[side + "Hand"]
        # Palm: a rounded slab from the wrist to the knuckles, behind the grip.
        palm = []
        for k, (y, w, t) in enumerate([(0.0, 0.034, 0.018), (0.03, 0.044, 0.02), (0.07, 0.048, 0.019), (0.092, 0.046, 0.016)]):
            c = Vector(rigkit._hand_point(side, 0.0, y, -0.03 * sgn))
            palm.append((c, Z, Y, w, t))
        p.loft(palm, "skin", 1.0, segs=12, power=2.6)
        for name, x, y0, l1, l2 in rigkit.FINGER_SPECS:
            pr = side + name + "Proximal"
            it = side + name + "Intermediate"
            a, b = rest[pr]
            _, e = rest[it]
            r = 0.0105 if name != "Little" else 0.009
            d = (b - a).normalized()
            secs = [(a - d * 0.01, Z, Y, r, r), (b, Z, Y, r * 0.95, r * 0.95), (e - d * 0.006, Z, Y, r * 0.85, r * 0.85)]
            p.loft(secs, "skin", 1.0, segs=8)
        ta, tb = rest[side + "ThumbMetacarpal"]
        _, tc = rest[side + "ThumbProximal"]
        p.loft([(ta, Z, Y, 0.014, 0.012), (tb, Z, Y, 0.012, 0.011), (tc, Z, Y, 0.0105, 0.01)], "skin", 1.0, segs=8)


def build_arms_skin(p):
    for s, _ in sides():
        p.loft([arm_sec(s, 0.16, 0.06, 0.058), arm_sec(s, 0.3, 0.052, 0.05), arm_sec(s, 0.46, 0.042, 0.04),
                arm_sec(s, 0.6, 0.038, 0.036), arm_sec(s, 0.735, 0.032, 0.03)], "skin", 0.97, segs=12, caps=(False, False))


def build_legs_skin(p):
    for s, _ in sides():
        x = s * 0.11
        p.loft([vsec(0.62, x, 0.0, 0.06, 0.06), vsec(0.52, x, 0.0, 0.055, 0.056), vsec(0.3, x, 0.005, 0.05, 0.052),
                vsec(0.12, x, 0.0, 0.036, 0.04)], "skin", 0.97, segs=12, caps=(False, False))


# ------------------------------------------------------------ tops

def torso(p, slot, baggy=1.0, top=1.5, bottom=0.88, neck=0.075):
    """The trunk of a top: hips to the base of the neck."""
    b = baggy
    secs = [vsec(bottom, 0, 0.0, 0.19 * b, 0.125 * b), vsec(1.0, 0, 0.0, 0.185 * b, 0.122 * b),
            vsec(1.12, 0, 0.0, 0.18 * b, 0.12 * b), vsec(1.26, 0, -0.005, 0.2 * b, 0.13 * b),
            vsec(1.38, 0, 0.0, 0.215 * b, 0.13 * b), vsec(1.46, 0, 0.005, 0.2, 0.12),
            vsec(top, 0, 0.005, neck + 0.04, neck + 0.02), vsec(top + 0.015, 0, 0.005, neck, neck * 0.9)]
    p.loft(secs, slot, 1.0, segs=18, power=2.4, caps=(True, False))


def sleeves(p, slot, end=0.71, baggy=1.0, cuff=None, short=False):
    for s, _ in sides():
        b = baggy
        if short:
            secs = [arm_sec(s, 0.12, 0.085, 0.075), arm_sec(s, 0.22, 0.08 * b, 0.072 * b), arm_sec(s, 0.32, 0.068 * b, 0.062 * b)]
        else:
            secs = [arm_sec(s, 0.12, 0.085, 0.075), arm_sec(s, 0.22, 0.08 * b, 0.072 * b), arm_sec(s, 0.4, 0.066 * b, 0.062 * b),
                    arm_sec(s, 0.55, 0.06 * b, 0.058 * b), arm_sec(s, end, 0.054 * b, 0.05 * b)]
        p.loft(secs, slot, 1.0, segs=14, caps=(False, False))
        if cuff:
            p.detail = True
            x0 = 0.32 if short else end
            p.loft([arm_sec(s, x0 - 0.035, 0.058 * b + 0.004, 0.054 * b + 0.004), arm_sec(s, x0 + 0.004, 0.058 * b + 0.004, 0.054 * b + 0.004)],
                   cuff[0], cuff[1], segs=14, caps=(False, True))
            p.detail = False


def emblem(p, z=1.31):
    """An original chest emblem: a ring with a four-point star."""
    c, n = Vector((0.0, -0.135, z)), Vector((0, -1, 0))
    p.detail = True
    ring = [c + Vector((math.cos(a) * 0.068, 0, math.sin(a) * 0.036)) for a in [2 * math.pi * k / 20 for k in range(20)]]
    p.tube(ring, 0.008, "accent", 1.0, segs=5, closed=True)
    for a in (0, 90, 180, 270):
        r = math.radians(a)
        p.cone(c + Vector((0, -0.004, 0)), c + Vector((math.cos(r) * 0.05, -0.006, math.sin(r) * 0.05)), 0.012, "accent", 1.0, segs=4)


def top_hoodie(p):
    torso(p, "top", baggy=1.08)
    sleeves(p, "top", baggy=1.12, cuff=("top", 0.82))
    p.detail = True
    p.loft([vsec(0.86, 0, 0.0, 0.21, 0.142), vsec(0.92, 0, 0.0, 0.212, 0.142)], "top", 0.82, segs=18, power=2.4, caps=(False, False))
    # The hood lying round the neck, open at the front, and its drawstrings.
    p.detail = False
    hood = []
    for k in range(13):
        t = k / 12.0
        a = math.pi * (-0.38 + 1.76 * t)          # from the front-left, round the back, to the front-right
        hood.append(Vector((math.cos(a) * 0.125, math.sin(a) * 0.105 + 0.025, 1.5 + 0.035 * math.sin(math.pi * t))))
    p.tube(hood, [0.03 + 0.022 * math.sin(math.pi * k / 12.0) for k in range(13)], "top", 0.9, segs=10)
    p.detail = True
    for s in (0.035, -0.035):
        p.loft([((s, -0.128, 1.47), X, Y, 0.006, 0.006), ((s * 1.2, -0.14, 1.36), X, Y, 0.006, 0.006)], "fixed", WHITE, segs=6)
    # Kangaroo pocket.
    p.loft([((0.0, -0.13, 1.02), X, Z, 0.13, 0.006), ((0.0, -0.135, 1.1), X, Z, 0.12, 0.006), ((0.0, -0.132, 1.16), X, Z, 0.1, 0.006)],
           "top", 0.86, segs=10, power=4.0)
    emblem(p)


def top_tee(p):
    torso(p, "top", baggy=1.0, neck=0.07)
    sleeves(p, "top", short=True, cuff=("top", 0.86))


def top_jacket(p):
    torso(p, "top", baggy=1.05)
    sleeves(p, "top", baggy=1.06, cuff=("accent", 1.0))
    p.loft([vsec(1.48, 0, 0.005, 0.13, 0.11), vsec(1.55, 0, 0.005, 0.1, 0.09)], "accent", 1.0, segs=16, caps=(False, False))
    p.detail = True
    p.loft([vsec(0.86, 0, 0.0, 0.205, 0.138), vsec(0.93, 0, 0.0, 0.207, 0.138)], "accent", 1.0, segs=18, power=2.4, caps=(False, False))
    p.box((0.0, -0.14, 1.18), (0.012, 0.012, 0.56), "fixed", (0.75, 0.75, 0.78))
    for s, _ in sides():
        p.box((s * 0.09, -0.135, 1.02), (0.08, 0.01, 0.05), "top", 0.8)


def top_tank(p):
    secs = [vsec(0.88, 0, 0.0, 0.19, 0.125), vsec(1.12, 0, 0.0, 0.18, 0.12), vsec(1.28, 0, -0.005, 0.195, 0.128),
            vsec(1.4, 0, 0.0, 0.19, 0.12), vsec(1.5, 0, 0.005, 0.1, 0.09)]
    p.loft(secs, "top", 1.0, segs=18, power=2.4, caps=(True, False))
    p.detail = True
    for s, _ in sides():
        p.loft([((s * 0.08, -0.03, 1.5), Y, Z, 0.025, 0.01), ((s * 0.12, 0.0, 1.46), Y, Z, 0.028, 0.012)], "accent", 1.0, segs=8)


def top_jersey(p):
    torso(p, "top", baggy=1.04, neck=0.075)
    sleeves(p, "top", short=True, baggy=1.1, cuff=("accent", 1.0))
    p.detail = True
    for z in (1.0, 1.06):
        p.loft([vsec(z, 0, 0.0, 0.19 * 1.04 + 0.004, 0.123 * 1.04 + 0.004), vsec(z + 0.03, 0, 0.0, 0.188 * 1.04 + 0.004, 0.122 * 1.04 + 0.004)],
               "accent", 1.0, segs=18, power=2.4, caps=(False, False))
    p.box((0.0, -0.138, 1.3), (0.07, 0.01, 0.12), "accent", 1.0)


TOPS = {"hoodie": (top_hoodie, False), "tee": (top_tee, True), "jacket": (top_jacket, False), "tank": (top_tank, True),
        "jersey": (top_jersey, True)}


# ------------------------------------------------------------ bottoms

def pelvis(p, slot):
    """Hips to the crotch. Above the hem (0.88) it stays inside the top."""
    p.loft([vsec(1.1, 0, 0.0, 0.165, 0.108), vsec(1.0, 0, 0.0, 0.172, 0.114), vsec(0.92, 0, 0.0, 0.18, 0.12),
            vsec(0.86, 0, 0.0, 0.192, 0.128), vsec(0.78, 0, 0.0, 0.17, 0.12)], slot, 1.0, segs=18, power=2.4, caps=(False, True))


def legs(p, slot, widths, bottom=0.08, cuff=None):
    for s, _ in sides():
        x = s * 0.105
        # The top of the leg tucks in under the hem of the top.
        zs = [0.9, 0.82, 0.72, 0.52, 0.32, bottom + 0.06, bottom]
        ws = [widths[0] * 0.8] + list(widths)
        secs = [vsec(z, x, 0.0, w, w * 1.02) for z, w in zip(zs, ws)]
        p.loft(secs, slot, 1.0, segs=14, caps=(False, False))
        if cuff:
            p.detail = True
            w = widths[-1] + 0.006
            p.loft([vsec(bottom + 0.05, x, 0.0, w, w), vsec(bottom - 0.005, x, 0.0, w, w)], cuff[0], cuff[1], segs=14, caps=(False, False))
            p.detail = False


def bottom_cargo(p):
    pelvis(p, "bottom")
    legs(p, "bottom", [0.105, 0.1, 0.095, 0.095, 0.092, 0.09], bottom=0.09)
    p.detail = True
    for s, _ in sides():
        p.loft([((s * 0.2, 0.0, 0.66), Y, Z, 0.05, 0.065), ((s * 0.215, 0.0, 0.66), Y, Z, 0.048, 0.062)], "bottom", 0.86, segs=10, power=4.0)
        p.box((s * 0.212, 0.0, 0.715), (0.02, 0.1, 0.02), "bottom", 0.8)


def bottom_joggers(p):
    pelvis(p, "bottom")
    legs(p, "bottom", [0.095, 0.085, 0.075, 0.068, 0.058, 0.055], bottom=0.11, cuff=("bottom", 0.8))
    p.detail = True
    for s, _ in sides():
        p.box((s * (0.105 + 0.094), 0.0, 0.62), (0.008, 0.02, 0.6), "accent", 1.0)


def bottom_jeans(p):
    pelvis(p, "bottom")
    legs(p, "bottom", [0.092, 0.082, 0.074, 0.07, 0.068, 0.066], bottom=0.1, cuff=("bottom", 0.82))
    p.detail = True
    for s, _ in sides():
        p.box((s * 0.12, -0.13, 1.0), (0.08, 0.01, 0.06), "bottom", 0.85)


def bottom_shorts(p):
    pelvis(p, "bottom")
    for s, _ in sides():
        x = s * 0.105
        p.loft([vsec(0.92, x, 0.0, 0.1, 0.1), vsec(0.75, x, 0.0, 0.098, 0.098), vsec(0.6, x, 0.0, 0.094, 0.094)], "bottom", 1.0,
               segs=14, caps=(False, False))
        p.detail = True
        p.loft([vsec(0.62, x, 0.0, 0.1, 0.1), vsec(0.59, x, 0.0, 0.1, 0.1)], "accent", 1.0, segs=14, caps=(False, False))
        p.detail = False


BOTTOMS = {"cargo": (bottom_cargo, False), "joggers": (bottom_joggers, False), "jeans": (bottom_jeans, False),
           "shorts": (bottom_shorts, True)}


# ------------------------------------------------------------ shoes

def shoe(p, s, high=0.0, sole_h=0.05, sole_slot="sole", chunky=1.0, upper_slot="shoes", toe_round=1.0):
    x = s * 0.11
    w = 0.062 * chunky
    # Sole: a rounded slab under the whole foot.
    p.loft([((x, 0.07, sole_h * 0.5), X, Z, w * 0.95, sole_h * 0.5), ((x, -0.04, sole_h * 0.5), X, Z, w * 1.05, sole_h * 0.5),
            ((x, -0.2, sole_h * 0.5), X, Z, w * 0.9, sole_h * 0.5), ((x, -0.235, sole_h * 0.5), X, Z, w * 0.55, sole_h * 0.48)],
           sole_slot, 1.0, segs=12, power=3.0)
    # Upper: heel to toe, then the collar round the ankle.
    top = 0.13 + high
    p.loft([((x, 0.06, sole_h + 0.04), X, Z, w * 0.85, 0.045), ((x, -0.02, sole_h + 0.05), X, Z, w * 0.95, 0.055),
            ((x, -0.12, sole_h + 0.035), X, Z, w * 0.92, 0.04), ((x, -0.205, sole_h + 0.02), X, Z, w * 0.75 * toe_round, 0.028),
            ((x, -0.225, sole_h + 0.012), X, Z, w * 0.45, 0.016)], upper_slot, 1.0, segs=12, power=2.4)
    p.loft([vsec(sole_h + 0.03, x, 0.03, w * 0.82, 0.06), vsec(top, x, 0.02, w * 0.78, 0.062)], upper_slot, 0.95, segs=12, caps=(False, False))
    p.detail = True
    p.loft([vsec(top - 0.012, x, 0.02, w * 0.8, 0.064), vsec(top + 0.006, x, 0.02, w * 0.8, 0.064)], upper_slot, 0.8, segs=12, caps=(False, False))
    # Laces across the tongue.
    for k in range(3):
        p.box((x, -0.07 + k * 0.035, sole_h + 0.09 - k * 0.012), (w * 1.1, 0.012, 0.008), "fixed", WHITE)
    p.detail = False


def shoes_sneakers(p):
    for s, _ in sides():
        shoe(p, s, chunky=1.12, sole_h=0.06)


def shoes_hightops(p):
    for s, _ in sides():
        shoe(p, s, high=0.08, chunky=1.05, sole_h=0.05)


def shoes_boots(p):
    for s, _ in sides():
        shoe(p, s, high=0.1, chunky=1.1, sole_h=0.045, toe_round=1.15)


SHOES = {"sneakers": shoes_sneakers, "hightops": shoes_hightops, "boots": shoes_boots}


# ------------------------------------------------------------ hair and hats

def hair_cap(p, lift=0.012, low=-0.15, back_low=-0.55, shade=1.0):
    """Hair hugging the skull: top, sides and back, the face left clear."""
    rx, ry, rz = HEAD_R
    segs, rings = 18, 8
    verts = []
    for i in range(rings + 1):
        t = i / rings                     # 0 at the hairline .. 1 at the crown
        row = []
        for k in range(segs):
            a = 2 * math.pi * k / segs   # 0 = +x, pi/2 = +y (back), 3pi/2 = front
            front = max(0.0, -math.sin(a))
            w_low = low + (back_low - low) * (1.0 - front) if t == 0 else None
            elev = (low * front + back_low * (1.0 - front)) * (1.0 - t) + 0.98 * t
            elev = max(-0.95, min(0.995, elev))
            ce = math.cos(math.asin(elev))
            r = 1.0 + lift / min(rx, ry)
            row.append(p.bm.verts.new(HEAD_C + Vector((math.cos(a) * rx * ce * r, math.sin(a) * ry * ce * r, elev * rz * (1.0 + lift / rz)))))
        verts.append(row)
    faces = []
    for i in range(rings):
        for k in range(segs):
            f = p.face([verts[i][k], verts[i][(k + 1) % segs], verts[i + 1][(k + 1) % segs], verts[i + 1][k]])
            if f:
                faces.append(f)
    top = p.bm.verts.new(HEAD_C + Vector((0, 0, rz + lift)))
    for k in range(segs):
        f = p.face([verts[-1][k], verts[-1][(k + 1) % segs], top])
        if f:
            faces.append(f)
    p._paint(faces, shade, "hair")


def hair_spiky(p):
    hair_cap(p, lift=0.014, low=0.42, back_low=-0.55)
    rnd = random.Random(4)
    rx, ry, rz = HEAD_R
    spots = []
    for ring_t, count, length in ((0.95, 3, 0.09), (0.78, 7, 0.1), (0.55, 10, 0.085), (0.32, 9, 0.07)):
        for k in range(count):
            a = 2 * math.pi * k / count + rnd.uniform(-0.2, 0.2) + ring_t
            if ring_t < 0.6 and math.sin(a) < -0.6:
                continue                  # keep the face clear
            spots.append((a, ring_t, length * rnd.uniform(0.85, 1.15)))
    for a, el, length in spots:
        ce = math.cos(math.asin(el))
        base = HEAD_C + Vector((math.cos(a) * rx * ce, math.sin(a) * ry * ce, el * rz)) * 1.02
        out = (base - HEAD_C).normalized()
        tip = base + (out + Vector((0, 0.25, 0.35))).normalized() * length
        p.cone(base - out * 0.02, tip, 0.04, "hair", 1.0, segs=5)
    # The fringe: a few spikes over the forehead.
    for x in (-0.07, -0.02, 0.035, 0.08):
        base = HEAD_C + Vector((x, -0.105, 0.115))
        p.cone(base, base + Vector((x * 0.25, -0.06, -0.03)), 0.03, "hair", 1.0, segs=5)


def hair_short(p):
    hair_cap(p, lift=0.012, low=0.32, back_low=-0.35)
    for x in (-0.08, -0.03, 0.02, 0.07):
        base = HEAD_C + Vector((x, -0.12, 0.1))
        p.cone(base, base + Vector((0.01, -0.03, -0.03)), 0.028, "hair", 1.0, segs=5)


def hair_buzz(p):
    hair_cap(p, lift=0.004, low=0.35, back_low=-0.3, shade=0.9)


def hair_curly(p):
    hair_cap(p, lift=0.01, low=0.3, back_low=-0.35)
    rnd = random.Random(9)
    for k in range(34):
        a = rnd.uniform(0, 2 * math.pi)
        el = rnd.uniform(0.05, 1.0)
        if el < 0.5 and math.sin(a) < -0.5:
            continue
        ce = math.cos(math.asin(el))
        c = HEAD_C + Vector((math.cos(a) * HEAD_R[0] * ce, math.sin(a) * HEAD_R[1] * ce, el * HEAD_R[2])) * 1.12
        r = rnd.uniform(0.045, 0.06)
        p.ellipsoid(c, (r, r, r), "hair", rnd.uniform(0.9, 1.05), segs=7, rings=4)


def hair_bun(p):
    hair_short(p)
    p.ellipsoid(HEAD_C + Vector((0, 0.09, 0.17)), (0.06, 0.06, 0.055), "hair", 0.95, segs=10, rings=6)


def hair_long(p):
    hair_cap(p, lift=0.014, low=0.3, back_low=-0.75)
    p.loft([((0, 0.1, 1.72), X, Y, 0.13, 0.06), ((0, 0.13, 1.6), X, Y, 0.12, 0.05), ((0, 0.14, 1.5), X, Y, 0.1, 0.04),
            ((0, 0.135, 1.42), X, Y, 0.07, 0.03)], "hair", 0.95, segs=12)


def hair_mohawk(p):
    hair_buzz(p)
    for k in range(7):
        t = k / 6.0
        base = HEAD_C + Vector((0, -0.11 + 0.24 * t, 0.15 + 0.04 * math.sin(math.pi * t)))
        p.cone(base - Vector((0, 0, 0.03)), base + Vector((0, 0.02, 0.1)), 0.035, "hair", 1.0, segs=5)


HAIR = {"spiky": hair_spiky, "short": hair_short, "buzz": hair_buzz, "curly": hair_curly, "bun": hair_bun,
        "long": hair_long, "mohawk": hair_mohawk}


def hat_cap(p):
    p.ellipsoid(HEAD_C + Vector((0, 0.0, 0.03)), (0.162, 0.158, 0.16), "hat", 1.0, segs=18, rings=8, z_cut=0.05)
    p.loft([((0, -0.15, 1.8), X, Y, 0.11, 0.004), ((0, -0.25, 1.79), X, Y, 0.1, 0.004)], "hat", 0.8, segs=14, power=3.0)
    p.detail = True
    p.ellipsoid(HEAD_C + Vector((0, 0, 0.19)), (0.012, 0.012, 0.01), "hat", 0.8, segs=6, rings=3)


def hat_beanie(p):
    p.ellipsoid(HEAD_C + Vector((0, 0.0, 0.035)), (0.164, 0.16, 0.175), "hat", 1.0, segs=18, rings=8, z_cut=0.15)
    p.loft([vsec(1.775, 0, -0.005, 0.168, 0.164), vsec(1.83, 0, -0.005, 0.168, 0.164)], "hat", 0.82, segs=18, caps=(False, False))
    p.ellipsoid(HEAD_C + Vector((0, 0, 0.22)), (0.035, 0.035, 0.035), "hat", 1.1, segs=8, rings=5)


def hat_headphones(p):
    pts = [HEAD_C + Vector((math.cos(a) * 0.168, 0.0, math.sin(a) * 0.19)) for a in [math.radians(d) for d in range(0, 181, 18)]]
    for a, b in zip(pts, pts[1:]):
        d = (b - a).normalized()
        p.loft([(a, Y, d.cross(Y), 0.018, 0.012), (b, Y, d.cross(Y), 0.018, 0.012)], "hat", 1.0, segs=8)
    for s, _ in sides():
        p.loft([((s * 0.15, 0.0, 1.735), Y, Z, 0.045, 0.05), ((s * 0.19, 0.0, 1.735), Y, Z, 0.042, 0.047)], "hat", 0.7, segs=14)


def hat_bandana(p):
    p.loft([vsec(1.79, 0, -0.005, 0.158, 0.154), vsec(1.85, 0, -0.005, 0.156, 0.152)], "hat", 1.0, segs=18, caps=(False, False))
    for s in (1, -1):
        p.cone((s * 0.02, 0.16, 1.82), (s * 0.06, 0.24, 1.72), 0.03, "hat", 0.9, segs=5)


def hat_helmet(p):
    p.ellipsoid(HEAD_C + Vector((0, 0.01, 0.02)), (0.175, 0.172, 0.18), "hat", 1.0, segs=18, rings=8, z_cut=0.1)
    p.loft([((0, -0.17, 1.82), X, Z, 0.14, 0.015), ((0, -0.19, 1.81), X, Z, 0.13, 0.012)], "hat", 0.7, segs=12, power=3.0)
    p.loft([((0, 0.0, 1.93), Y, X, 0.15, 0.02), ((0, 0.0, 1.935), Y, X, 0.15, 0.02)], "hat", 1.2, segs=10)


def hat_crown(p):
    p.loft([vsec(1.87, 0, 0.0, 0.11, 0.105), vsec(1.92, 0, 0.0, 0.112, 0.107)], "fixed", GOLD, segs=16, caps=(False, False))
    for k in range(6):
        a = 2 * math.pi * k / 6
        c = Vector((math.cos(a) * 0.105, math.sin(a) * 0.1, 1.92))
        p.cone(c, c + Vector((0, 0, 0.055)), 0.025, "fixed", GOLD, segs=4)
    p.detail = True
    p.ellipsoid((0.0, -0.11, 1.895), (0.014, 0.006, 0.014), "hat", 1.0, segs=6, rings=3)


HATS = {"cap": hat_cap, "beanie": hat_beanie, "headphones": hat_headphones, "bandana": hat_bandana, "helmet": hat_helmet,
        "crown": hat_crown}


# ------------------------------------------------------------ rig and weights

def build_armature():
    data = bpy.data.armatures.new("FighterRig")
    obj = bpy.data.objects.new("Fighter", data)
    bpy.context.scene.collection.objects.link(obj)
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.mode_set(mode="EDIT")
    for name, parent, head, tail, z_hint in rigkit.BONES:
        eb = data.edit_bones.new(name)
        eb.head = head
        eb.tail = tail
        eb.align_roll(Vector(z_hint))
        if parent:
            eb.parent = data.edit_bones[parent]
            eb.use_connect = False
        eb.use_deform = name not in ("Root", "WeaponR", "WeaponL")
    bpy.ops.object.mode_set(mode="OBJECT")
    return obj


SEGMENTS = {b[0]: (Vector(b[2]), Vector(b[3])) for b in rigkit.BONES}


def seg_dist(p, a, b):
    ab = b - a
    t = max(0.0, min(1.0, (p - a).dot(ab) / max(ab.length_squared, 1e-9)))
    return (a + ab * t - p).length


TRUNK = ["Hips", "Spine", "Chest", "UpperChest"]
ARM = lambda s: [s + "Shoulder", s + "UpperArm", s + "LowerArm", s + "Hand"]
LEG = lambda s: [s + "UpperLeg", s + "LowerLeg", s + "Foot", s + "Toes"]
FINGER_NAMES = sorted(rigkit.FINGERS)

# Which bones may move each kind of part.
BONESETS = {
    "head": ["Head"], "neck": ["Neck", "Head", "UpperChest"],
    "hands": ["LeftLowerArm", "LeftHand", "RightLowerArm", "RightHand"] + FINGER_NAMES,
    "arms": ["UpperChest"] + ARM("Left") + ARM("Right"),
    "top": TRUNK + ["Neck"] + ARM("Left") + ARM("Right"),
    "bottom": ["Hips", "Spine"] + LEG("Left") + LEG("Right"),
    "legs": ["Hips"] + LEG("Left") + LEG("Right"),
    "shoes": LEG("Left") + LEG("Right"),
}


def weigh(obj, bones, power=4.0):
    """Vertex groups from the distance to each allowed bone (two nearest)."""
    groups = {name: obj.vertex_groups.new(name=name) for name in bones}
    for v in obj.data.vertices:
        p = v.co
        ds = sorted(((seg_dist(p, *SEGMENTS[name]), name) for name in bones))[:2]
        ws = [1.0 / (d + 0.012) ** power for d, _ in ds]
        if len(ds) > 1 and ds[1][0] > ds[0][0] * 2.2 + 0.02:
            ws[1] = 0.0                    # far from the second: all on the first
        total = sum(ws)
        for (d, name), w in zip(ds, ws):
            if w > 0.0:
                groups[name].add([v.index], w / total, "REPLACE")


def emit(arm, name, build, bones, detail=False):
    p = Part(name, bones)
    p.detail = detail
    build(p)
    me = bpy.data.meshes.new(name)
    # Lofts run up or down, left or right: turn every piece's faces outward.
    bmesh.ops.recalc_face_normals(p.bm, faces=list(p.bm.faces))
    p.bm.normal_update()
    p.bm.to_mesh(me)
    p.bm.free()
    attr = me.color_attributes.get("Col")
    if attr is not None:
        me.color_attributes.active_color = attr
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    ob.parent = arm
    mod = ob.modifiers.new("Armature", "ARMATURE")
    mod.object = arm
    weigh(ob, bones)
    tris = sum(len(f.vertices) - 2 for f in me.polygons)
    print("%-18s %5d tris" % (name, tris))
    return tris


def build():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    arm = build_armature()
    total = 0
    total += emit(arm, "head", build_head, BONESETS["head"])
    total += emit(arm, "neck", build_neck, BONESETS["neck"])
    total += emit(arm, "hands", build_hands, BONESETS["hands"], detail=True)
    total += emit(arm, "arms_skin", build_arms_skin, BONESETS["arms"])
    total += emit(arm, "legs_skin", build_legs_skin, BONESETS["legs"])
    for fid, spec in FACES.items():
        emit(arm, "face_" + fid, lambda p, s=spec: build_face(p, s), BONESETS["head"], detail=True)
    for tid, (fn, _) in TOPS.items():
        emit(arm, "top_" + tid, fn, BONESETS["top"])
    for bid, (fn, _) in BOTTOMS.items():
        emit(arm, "bottom_" + bid, fn, BONESETS["bottom"])
    for sid, fn in SHOES.items():
        emit(arm, "shoes_" + sid, fn, BONESETS["shoes"])
    for hid, fn in HAIR.items():
        emit(arm, "hair_" + hid, fn, BONESETS["head"])
    for hid, fn in HATS.items():
        emit(arm, "hat_" + hid, fn, BONESETS["head"])
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", export_animations=False, export_materials="NONE",
                              export_vertex_color="ACTIVE", export_yup=True, export_apply=False, export_texcoords=False,
                              export_normals=True, export_skins=True, export_def_bones=False)
    print("wrote", OUT)


if __name__ == "__main__":
    build()
