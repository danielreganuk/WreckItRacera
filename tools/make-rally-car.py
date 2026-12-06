"""
Generates models/vehicle-rally.glb: a stylised Group B rally hatchback.

The body is lofted from rounded cross-sections (belt crease, tumblehome on the glass, boxed arch
flares over real wheel wells) and shaded smooth with crisp creases. Details: twin-stripe livery,
roof spoiler, bonnet light pod, quad headlights, mud flaps, door number plates and spoked rims.

Node names match the ones vehicle.gd looks for (body, wheel-front-left, ...). The paint material
is the body's first surface, so vehicle.gd can recolour it per car.

Run from anywhere:  python tools/make-rally-car.py

Coordinates: +Z is the front of the car, +X is the left side, y = 0 is the ground.
The body node sits at y = BODY_Y, so body vertices are stored relative to that.
Wheels are centred on their hubs and spin around X.
"""
import json
import math
import os
import struct

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.normpath(os.path.join(HERE, "..", "models", "vehicle-rally.glb"))

BODY_Y = 0.2

WHEEL_R = 0.31
WHEEL_HALF = 0.125
WHEEL_X = 0.70
WHEEL_Z = 0.86
WHEEL_Y = 0.31

ARCH_HOLE_R = WHEEL_R + 0.06       # body side is cut away inside this radius around each hub
FLARE_R = ARCH_HOLE_R + 0.085      # top of the boxed arch flare
FLARE_X = WHEEL_X + WHEEL_HALF + 0.02   # outer face of the flare, just outside the tyre wall

CREASE_DEG = 38.0       # edges sharper than this stay hard, everything else is shaded smooth

# Materials: name -> (base colour, metallic, roughness, emissive)
# "paint" must stay first: vehicle.gd recolours the body's surface 0.
MATERIALS = [
    ("paint", (0.96, 0.96, 0.95, 1.0), 0.0, 0.32, None),
    ("trim", (0.035, 0.035, 0.04, 1.0), 0.0, 0.55, None),
    ("glass", (0.025, 0.035, 0.05, 1.0), 0.2, 0.06, None),
    ("stripe_navy", (0.03, 0.09, 0.30, 1.0), 0.0, 0.32, None),
    ("stripe_sky", (0.16, 0.52, 0.90, 1.0), 0.0, 0.32, None),
    ("stripe_red", (0.86, 0.07, 0.06, 1.0), 0.0, 0.32, None),
    ("decal_white", (0.97, 0.97, 0.95, 1.0), 0.0, 0.45, None),
    ("light_head", (1.0, 0.97, 0.88, 1.0), 0.0, 0.1, (1.0, 0.95, 0.82)),
    ("light_tail", (0.9, 0.05, 0.04, 1.0), 0.0, 0.25, (0.85, 0.05, 0.03)),
    ("chrome", (0.92, 0.92, 0.94, 1.0), 0.55, 0.22, None),
    ("tyre", (0.035, 0.035, 0.04, 1.0), 0.0, 0.92, None),
    ("rim", (0.96, 0.80, 0.45, 1.0), 0.55, 0.3, None),
    ("brake", (0.12, 0.12, 0.13, 1.0), 0.6, 0.5, None),
    ("mudflap", (0.80, 0.07, 0.06, 1.0), 0.0, 0.7, None),
]
MAT_INDEX = {m[0]: i for i, m in enumerate(MATERIALS)}


# ---------------------------------------------------------------- vector helpers

def add(a, b):
    return (a[0] + b[0], a[1] + b[1], a[2] + b[2])


def sub(a, b):
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def scale(a, s):
    return (a[0] * s, a[1] * s, a[2] * s)


def cross(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def dot(a, b):
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


def norm(a):
    length = math.sqrt(dot(a, a))
    return (a[0] / length, a[1] / length, a[2] / length) if length > 1e-12 else (0.0, 1.0, 0.0)


def centroid(pts):
    n = float(len(pts))
    return (sum(p[0] for p in pts) / n, sum(p[1] for p in pts) / n, sum(p[2] for p in pts) / n)


def lerp(a, b, t):
    return a + (b - a) * t


# ---------------------------------------------------------------- mesh

class Mesh:
    """Triangles grouped by material name."""

    def __init__(self):
        self.tris = {m[0]: [] for m in MATERIALS}

    def poly(self, mat, pts, want):
        """Add a convex polygon as a fan. The winding is chosen so the normal points along `want`."""
        for i in range(1, len(pts) - 1):
            a, b, c = pts[0], pts[i], pts[i + 1]
            n = cross(sub(b, a), sub(c, a))
            if dot(n, n) < 1e-14:
                continue
            if dot(n, want) < 0:
                b, c = c, b
            self.tris[mat].append((a, b, c))

    def quad_out(self, mat, pts, inside):
        """Quad whose normal points away from the point `inside`."""
        self.poly(mat, pts, sub(centroid(pts), inside))

    def box(self, mat, lo, hi, xform=None):
        """Axis-aligned box in local space, optionally mapped through xform(point)."""
        x0, y0, z0 = lo
        x1, y1, z1 = hi
        c = [
            (x0, y0, z0), (x1, y0, z0), (x1, y1, z0), (x0, y1, z0),
            (x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1),
        ]
        if xform:
            c = [xform(p) for p in c]
        mid = centroid(c)
        for idx in ([0, 3, 2, 1], [4, 5, 6, 7], [0, 4, 7, 3], [1, 2, 6, 5], [0, 1, 5, 4], [3, 7, 6, 2]):
            self.quad_out(mat, [c[i] for i in idx], mid)

    def cylinder(self, mat, cap_mat, base, axis, radius, length, segments=16, cap_front=True, cap_back=True):
        """Cylinder from `base` along unit `axis`."""
        axis = norm(axis)
        helper = (0.0, 1.0, 0.0) if abs(axis[1]) < 0.9 else (1.0, 0.0, 0.0)
        u = norm(cross(axis, helper))
        v = cross(axis, u)
        top = add(base, scale(axis, length))
        ring0, ring1 = [], []
        for k in range(segments):
            a = 2 * math.pi * k / segments
            offset = add(scale(u, math.cos(a) * radius), scale(v, math.sin(a) * radius))
            ring0.append(add(base, offset))
            ring1.append(add(top, offset))
        for k in range(segments):
            k2 = (k + 1) % segments
            pts = [ring0[k], ring0[k2], ring1[k2], ring1[k]]
            mid_axis = add(base, scale(axis, length / 2))
            self.quad_out(mat, pts, mid_axis)
        if cap_back:
            self.poly(mat, ring0, scale(axis, -1))
        if cap_front:
            self.poly(cap_mat, ring1, axis)

    def lathe_x(self, mat, profile, core, segments, x_sign=1.0):
        """Revolve a (x, r) profile around the X axis. Normals point away from `core` (x, r)."""
        rings = []
        for x, r in profile:
            ring = []
            for k in range(segments):
                a = 2 * math.pi * k / segments
                ring.append((x * x_sign, r * math.cos(a), r * math.sin(a)))
            rings.append(ring)
        for i in range(len(profile) - 1):
            (xa, ra), (xb, rb) = profile[i], profile[i + 1]
            mx, mr = (xa + xb) / 2, (ra + rb) / 2
            for k in range(segments):
                k2 = (k + 1) % segments
                am = 2 * math.pi * (k + 0.5) / segments
                want_profile = (mx - core[0], mr - core[1])
                want = (want_profile[0] * x_sign, want_profile[1] * math.cos(am), want_profile[1] * math.sin(am))
                self.poly(mat, [rings[i][k], rings[i][k2], rings[i + 1][k2], rings[i + 1][k]], want)

    def merge(self, other, xform=None):
        for mat, tris in other.tris.items():
            for a, b, c in tris:
                if xform:
                    a, b, c = xform(a), xform(b), xform(c)
                self.tris[mat].append((a, b, c))

    def mirrored_x(self):
        m = Mesh()
        for mat, tris in self.tris.items():
            for a, b, c in tris:
                f = lambda p: (-p[0], p[1], p[2])
                m.tris[mat].append((f(a), f(c), f(b)))  # mirroring flips winding, so swap
        return m

    def translated(self, offset):
        m = Mesh()
        m.merge(self, lambda p: add(p, offset))
        return m


# ---------------------------------------------------------------- body shape

# Key cross-sections, front to back. Heights are from the ground.
#   z, bottom y, lower half width, belt y, belt half width, top y, top half width
KEYS = [
    (1.42, 0.17, 0.70, 0.50, 0.70, 0.565, 0.62),     # front face
    (1.38, 0.13, 0.78, 0.55, 0.76, 0.625, 0.655),
    (1.30, 0.13, 0.79, 0.58, 0.77, 0.665, 0.66),    # full-width bumper
    (1.18, 0.14, 0.70, 0.60, 0.765, 0.695, 0.665),
    (1.00, 0.15, 0.60, 0.605, 0.755, 0.715, 0.66),
    (0.75, 0.15, 0.60, 0.61, 0.75, 0.735, 0.655),
    (0.48, 0.15, 0.60, 0.615, 0.75, 0.75, 0.655),   # cowl: windscreen base
    (0.10, 0.15, 0.60, 0.62, 0.75, 1.09, 0.57),     # windscreen top
    (-0.05, 0.15, 0.60, 0.62, 0.75, 1.12, 0.58),
    (-0.60, 0.15, 0.60, 0.62, 0.75, 1.12, 0.58),
    (-0.82, 0.15, 0.60, 0.62, 0.745, 1.085, 0.57),  # roof rear: hatch glass top
    (-1.08, 0.15, 0.60, 0.615, 0.745, 0.84, 0.60),  # hatch glass bottom
    (-1.20, 0.14, 0.70, 0.605, 0.76, 0.78, 0.625),
    (-1.32, 0.14, 0.77, 0.585, 0.76, 0.72, 0.62),   # full-width rear bumper
    (-1.40, 0.17, 0.72, 0.55, 0.70, 0.66, 0.58),    # tail
]

Z_COWL = 0.48
Z_ROOF_FRONT = 0.10
Z_ROOF_REAR = -0.82
Z_HATCH_BOTTOM = -1.08
TOP_STRIPES = (0.10, 0.15, 0.20, 0.25)   # red, sky blue, navy over the top, out from the centre line
Z_B_PILLAR = (-0.30, -0.37)

STRIPE_YS = (0.30, 0.345, 0.39, 0.435)   # navy, sky blue, red bands between these heights


def key_at(z):
    for k0, k1 in zip(KEYS, KEYS[1:]):
        if k1[0] <= z <= k0[0]:
            t = (k0[0] - z) / (k0[0] - k1[0])
            return tuple(lerp(a, b, t) for a, b in zip(k0, k1))
    raise ValueError(z)


def side_x(y, yb, wl, belt, wbt):
    """Half width of the lower body side at height y: swells out from the sill to the belt crease."""
    t = min(max((y - yb) / (belt - yb), 0.0), 1.0)
    return wl + (wbt - wl) * (t ** 0.65)


def profile(z):
    """Half cross-section at z, from the bottom centre round to the top centre: list of (x, y, label).
    The label names the strip between this row and the next one."""
    _, yb, wl, belt, wbt, top, wt = key_at(z)
    rows = []
    rows.append((0.0, yb, "under"))
    rows.append((wl - 0.09, yb, "under"))
    rows.append((wl - 0.012, yb + 0.035, "sill"))

    # Lower side: sill line, then the three stripe bands, then the door up to the crease
    limit = belt - 0.028
    side_ys = [yb + 0.10] + list(STRIPE_YS)
    labels = ["lower", "navy", "sky", "red", "door"]
    prev = yb + 0.035
    for i, y in enumerate(side_ys):
        y = max(y, prev + 0.002)
        y = min(y, limit - 0.002 * (len(side_ys) - i))
        rows.append((side_x(y, yb, wl, belt, wbt), y, labels[i]))
        prev = y
    rows.append((side_x(limit, yb, wl, belt, wbt), limit, "crease"))
    rows.append((wbt, belt, "shoulder"))
    rows.append((wbt - 0.028, belt + 0.022, "seal"))

    # Glass band, roof rail, roof
    y_wb = min(belt + 0.05, top - 0.045)
    y_wt = max(top - 0.05, y_wb + 0.002)
    x_wb = wbt - 0.05
    x_wt = min(wt + 0.025, x_wb - 0.004)
    rows.append((x_wb, y_wb, "window"))
    rows.append((x_wt, y_wt, "rail"))
    rows.append((wt, top - 0.012, "roofedge"))
    inner = wt - 0.085

    def crown(x):
        return top + 0.016 * (1.0 - (x / inner) ** 2)

    rows.append((inner, top, "roof"))
    r0, r1, r2, r3 = TOP_STRIPES
    rows.append((r3, crown(r3), "top_navy"))
    rows.append((r2, crown(r2), "top_sky"))
    rows.append((r1, crown(r1), "top_red"))
    rows.append((r0, crown(r0), "roof"))
    rows.append((0.0, crown(0.0), "end"))
    return rows


def body_samples():
    zs = set(k[0] for k in KEYS)
    zs.update([Z_B_PILLAR[0], Z_B_PILLAR[1]])
    z = KEYS[-1][0]
    while z < KEYS[0][0]:
        zs.add(round(z, 4))
        z += 0.045
    # Extra rings around the wheel wells so the cut-outs follow the arch closely
    for wz in (WHEEL_Z, -WHEEL_Z):
        for k in range(-12, 13):
            zs.add(round(wz + k * 0.035, 4))
    return sorted((z for z in zs if KEYS[-1][0] <= z <= KEYS[0][0]), reverse=True)


def face_material(label, zm, x_abs):
    in_cabin = Z_HATCH_BOTTOM + 0.02 < zm < Z_COWL - 0.02
    if label in ("under", "sill"):
        return "trim"
    if label in ("navy", "sky", "red"):
        if -1.30 < zm < 1.30:
            return {"navy": "stripe_navy", "sky": "stripe_sky", "red": "stripe_red"}[label]
        return "paint"
    if label == "seal":
        return "trim" if in_cabin else "paint"
    if label == "window":
        if in_cabin:
            if Z_B_PILLAR[1] < zm < Z_B_PILLAR[0]:
                return "trim"
            return "glass"
        return "paint"
    if label in ("roof", "top_navy", "top_sky", "top_red"):
        if Z_ROOF_FRONT < zm < Z_COWL or Z_HATCH_BOTTOM < zm < Z_ROOF_REAR:
            return "glass"
        if label == "roof":
            return "paint"
        return {"top_navy": "stripe_navy", "top_sky": "stripe_sky", "top_red": "stripe_red"}[label]
    return "paint"


def in_wheel_hole(p):
    for wz in (WHEEL_Z, -WHEEL_Z):
        dz = p[2] - wz
        dy = p[1] - WHEEL_Y
        if dz * dz + dy * dy < ARCH_HOLE_R * ARCH_HOLE_R and abs(p[0]) > 0.45:
            return True
    return False


def build_shell(m):
    zs = body_samples()
    rings = []   # each ring: list of (x, y, z, label) for the right half (x >= 0)
    for z in zs:
        rings.append([(x, y, z, label) for x, y, label in profile(z)])

    for i in range(len(rings) - 1):
        r0, r1 = rings[i], rings[i + 1]
        zm = (r0[0][2] + r1[0][2]) / 2
        _, yb, _, _, _, top, _ = key_at(zm)
        inside = (0.0, (yb + top) / 2, zm)
        for j in range(len(r0) - 1):
            label = r0[j][3]
            for sgn in (1, -1):
                pts = [
                    (sgn * r0[j][0], r0[j][1], r0[j][2]),
                    (sgn * r0[j + 1][0], r0[j + 1][1], r0[j + 1][2]),
                    (sgn * r1[j + 1][0], r1[j + 1][1], r1[j + 1][2]),
                    (sgn * r1[j][0], r1[j][1], r1[j][2]),
                ]
                c = centroid(pts)
                if in_wheel_hole(c):
                    continue
                inside_pt = (0.0, inside[1], c[2])
                m.quad_out(face_material(label, zm, abs(c[0])), pts, inside_pt)

    # End caps: fill the first and last rings
    for ring, want, mat in ((rings[0], (0, 0, 1), "paint"), (rings[-1], (0, 0, -1), "paint")):
        right = [(x, y, z) for x, y, z, _ in ring]
        left = [(-x, y, z) for x, y, z, _ in reversed(ring)]
        loop = right + left[1:-1]
        mid = centroid(loop)
        for k in range(len(loop)):
            m.poly(mat, [mid, loop[k], loop[(k + 1) % len(loop)]], want)


# ---------------------------------------------------------------- arches

ARCH_A0 = math.radians(-24)
ARCH_A1 = math.radians(204)


def arch_point(wz, side, x, r, a):
    """Point on an arch around a hub: angle 0 points to the front, 90 straight up."""
    return (side * x, WHEEL_Y + r * math.sin(a), wz + r * math.cos(a))


def build_arches(m):
    steps = 26
    # Flare cross-section (x, r) from inside the body, over the top, down the outer face to the lip
    hole = ARCH_HOLE_R
    flare = [(0.54, FLARE_R), (FLARE_X - 0.10, FLARE_R), (FLARE_X - 0.035, FLARE_R - 0.012), (FLARE_X, FLARE_R - 0.045),
             (FLARE_X, hole + 0.02), (FLARE_X - 0.03, hole), (0.58, hole)]
    core = (FLARE_X - 0.15, (hole + FLARE_R) / 2)
    for wz in (WHEEL_Z, -WHEEL_Z):
        for side in (1, -1):
            angles = [lerp(ARCH_A0, ARCH_A1, s / steps) for s in range(steps + 1)]
            for s in range(steps):
                a0, a1 = angles[s], angles[s + 1]
                am = (a0 + a1) / 2
                for j in range(len(flare) - 1):
                    (xa, ra), (xb, rb) = flare[j], flare[j + 1]
                    pts = [arch_point(wz, side, xa, ra, a0), arch_point(wz, side, xb, rb, a0),
                           arch_point(wz, side, xb, rb, a1), arch_point(wz, side, xa, ra, a1)]
                    inside = arch_point(wz, side, core[0], core[1], am)
                    m.quad_out("paint", pts, inside)
                # Dark wheel-well liner, facing the tyre
                liner = [arch_point(wz, side, 0.45, ARCH_HOLE_R + 0.005, a0), arch_point(wz, side, 0.60, ARCH_HOLE_R + 0.005, a0),
                         arch_point(wz, side, 0.60, ARCH_HOLE_R + 0.005, a1), arch_point(wz, side, 0.45, ARCH_HOLE_R + 0.005, a1)]
                hub = (side * 0.55, WHEEL_Y, wz)
                m.poly("trim", liner, sub(hub, centroid(liner)))
                # Inner wall closing the well
                wall = [(side * 0.45, WHEEL_Y, wz), arch_point(wz, side, 0.45, ARCH_HOLE_R + 0.005, a0),
                        arch_point(wz, side, 0.45, ARCH_HOLE_R + 0.005, a1)]
                m.poly("trim", wall, (side, 0, 0))
            # Close both ends of the flare
            for a, tangent_sign in ((ARCH_A0, -1), (ARCH_A1, 1)):
                pts = [arch_point(wz, side, x, r, a) for x, r in flare]
                tangent = (0.0, math.cos(a) * tangent_sign, -math.sin(a) * tangent_sign)
                m.poly("paint", pts, tangent)


# ---------------------------------------------------------------- details

def build_details(m):
    # Side skirts between the arches
    skirt_z = WHEEL_Z - FLARE_R + 0.03
    for side in (1, -1):
        x0, x1 = sorted([side * 0.56, side * (WHEEL_X + 0.03)])
        m.box("trim", (x0, 0.10, -skirt_z), (x1, 0.19, skirt_z))

    # Front: splitter, lower intake, black grille with four round headlights
    zf = KEYS[0][0]
    m.box("trim", (-0.70, 0.10, 1.30), (0.70, 0.135, 1.46))
    m.poly("trim", [(-0.48, 0.19, zf + 0.003), (0.48, 0.19, zf + 0.003), (0.48, 0.255, zf + 0.003), (-0.48, 0.255, zf + 0.003)], (0, 0, 1))
    m.poly("trim", [(-0.50, 0.30, zf + 0.003), (0.50, 0.30, zf + 0.003), (0.50, 0.45, zf + 0.003), (-0.50, 0.45, zf + 0.003)], (0, 0, 1))
    for x in (-0.36, -0.15, 0.15, 0.36):
        m.cylinder("chrome", "light_head", (x, 0.375, zf), (0, 0, 1), 0.062, 0.022, segments=20)
    for side in (1, -1):
        m.cylinder("chrome", "light_head", (side * 0.58, 0.225, zf - 0.02), (0, 0, 1), 0.035, 0.03, segments=14)

    # Rear: bumper, light bar, twin exhaust
    zr = KEYS[-1][0]
    m.box("trim", (-0.76, 0.13, zr - 0.04), (0.76, 0.27, zr + 0.14))
    m.poly("trim", [(-0.56, 0.43, zr - 0.003), (0.56, 0.43, zr - 0.003), (0.56, 0.55, zr - 0.003), (-0.56, 0.55, zr - 0.003)], (0, 0, -1))
    for side in (1, -1):
        x0, x1 = sorted([side * 0.30, side * 0.54])
        m.poly("light_tail", [(x0, 0.45, zr - 0.006), (x1, 0.45, zr - 0.006), (x1, 0.53, zr - 0.006), (x0, 0.53, zr - 0.006)], (0, 0, -1))
    for x in (0.30, 0.40):
        m.cylinder("chrome", "trim", (x, 0.19, zr - 0.02), (0, 0, -1), 0.038, 0.06, segments=14)

    # Roof spoiler: body-colour wing with the top stripes, on slim black end plates
    wing_y = 1.135
    m.box("paint", (-0.60, wing_y, -1.00), (0.60, wing_y + 0.024, -0.78))
    for (xa, xb), mat in zip(((TOP_STRIPES[0], TOP_STRIPES[1]), (TOP_STRIPES[1], TOP_STRIPES[2]), (TOP_STRIPES[2], TOP_STRIPES[3])),
                             ("stripe_red", "stripe_sky", "stripe_navy")):
        for side in (1, -1):
            x0, x1 = sorted([side * xa, side * xb])
            m.box(mat, (x0, wing_y + 0.024, -1.00), (x1, wing_y + 0.027, -0.78))
    for side in (1, -1):
        x0, x1 = sorted([side * 0.585, side * 0.605])
        m.box("trim", (x0, 1.075, -1.01), (x1, wing_y + 0.03, -0.81))

    # Mirrors
    for side in (1, -1):
        x0, x1 = sorted([side * 0.71, side * 0.83])
        m.box("paint", (x0, 0.68, 0.36), (x1, 0.75, 0.43))
        xs0, xs1 = sorted([side * 0.69, side * 0.73])
        m.box("trim", (xs0, 0.665, 0.38), (xs1, 0.69, 0.41))

    # Mud flaps behind every wheel
    for wz in (WHEEL_Z, -WHEEL_Z):
        for side in (1, -1):
            x0, x1 = sorted([side * (WHEEL_X - 0.11), side * (WHEEL_X + 0.12)])
            z = wz - ARCH_HOLE_R - 0.04
            m.box("mudflap", (x0, 0.03, z - 0.01), (x1, 0.25, z + 0.01))

    # Door number plates: white roundels with a thin black ring, tilted to match the door
    for side in (1, -1):
        add_roundel(m, side)


ROUNDEL_Y = 0.505
ROUNDEL_Z = 0.08
ROUNDEL_R = 0.066


def roundel_frame(side):
    """Centre and outward normal of the door roundel on one side."""
    _, yb, wl, belt, wbt, _, _ = key_at(ROUNDEL_Z)
    x = side_x(ROUNDEL_Y, yb, wl, belt, wbt)
    dy = 0.01
    slope = (side_x(ROUNDEL_Y + dy, yb, wl, belt, wbt) - side_x(ROUNDEL_Y - dy, yb, wl, belt, wbt)) / (2 * dy)
    normal = norm((side * 1.0, -slope, 0.0))
    up = norm((side * slope, 1.0, 0.0))
    centre = add((side * x, ROUNDEL_Y, ROUNDEL_Z), scale(normal, 0.012))
    return centre, normal, up


def add_roundel(m, side):
    centre, normal, up = roundel_frame(side)
    fwd = (0.0, 0.0, 1.0)
    for mat, radius, lift in (("trim", ROUNDEL_R + 0.008, -0.003), ("decal_white", ROUNDEL_R, 0.0)):
        c = add(centre, scale(normal, lift))
        pts = []
        for k in range(28):
            a = 2 * math.pi * k / 28
            pts.append(add(c, add(scale(up, math.cos(a) * radius), scale(fwd, math.sin(a) * radius * 1.3))))
        m.poly(mat, pts, normal)


def build_body():
    m = Mesh()
    build_shell(m)
    build_arches(m)
    build_details(m)
    # Store relative to the body node
    return m.translated((0.0, -BODY_Y, 0.0))


# ---------------------------------------------------------------- wheels

def build_wheel():
    """Left wheel: the outer face points to +X. The right wheel is its mirror image."""
    m = Mesh()
    h = WHEEL_HALF
    k = WHEEL_R / 0.34
    bead = 0.228 * k
    tyre = [(h - 0.005, bead), (h, 0.26 * k), (h - 0.004, 0.300 * k), (h - 0.022, 0.330 * k), (h - 0.06, WHEEL_R),
            (-h + 0.06, WHEEL_R), (-h + 0.022, 0.330 * k), (-h + 0.004, 0.300 * k), (-h, 0.26 * k), (-h + 0.005, bead)]
    m.lathe_x("tyre", tyre, (0.0, 0.285 * k), 32)

    # Outer rim lip and barrel
    lip = [(h - 0.004, bead + 0.002), (h - 0.012, bead + 0.008), (h - 0.03, bead - 0.006), (h - 0.05, bead - 0.016)]
    m.lathe_x("rim", lip, (0.0, bead - 0.03), 32)
    # Brake disc behind the spokes, and the inner face of the wheel
    disc_x = h - 0.085
    disc_r = bead - 0.016
    m.poly("brake", [(disc_x, disc_r * math.cos(2 * math.pi * i / 24), disc_r * math.sin(2 * math.pi * i / 24)) for i in range(24)], (1, 0, 0))
    m.poly("trim", [(-h + 0.004, (bead + 0.001) * math.cos(2 * math.pi * i / 24), (bead + 0.001) * math.sin(2 * math.pi * i / 24)) for i in range(24)], (-1, 0, 0))

    # Eight spokes and a centre hub
    for i in range(8):
        a = 2 * math.pi * i / 8
        ca, sa = math.cos(a), math.sin(a)

        def xf(p, ca=ca, sa=sa):
            x, u, v = p
            return (x, ca * u - sa * v, sa * u + ca * v)

        m.box("rim", (h - 0.075, 0.04, -0.016), (h - 0.048, bead - 0.012, 0.016), xf)
    m.cylinder("rim", "chrome", (h - 0.08, 0.0, 0.0), (1, 0, 0), 0.05, 0.045, segments=16)
    return m


# ---------------------------------------------------------------- normals and export

def smooth_normals(all_tris):
    """Corner normals: average of neighbouring faces within the crease angle (auto-smooth)."""
    limit = math.cos(math.radians(CREASE_DEG))
    face_n = []
    face_area_n = []
    for a, b, c in all_tris:
        n = cross(sub(b, a), sub(c, a))
        face_area_n.append(n)
        face_n.append(norm(n))
    corner_map = {}

    def key(p):
        return (round(p[0], 5), round(p[1], 5), round(p[2], 5))

    for ti, tri in enumerate(all_tris):
        for p in tri:
            corner_map.setdefault(key(p), []).append(ti)
    normals = []
    for ti, tri in enumerate(all_tris):
        corner_normals = []
        for p in tri:
            total = (0.0, 0.0, 0.0)
            for other in corner_map[key(p)]:
                if dot(face_n[other], face_n[ti]) >= limit:
                    total = add(total, face_area_n[other])
            corner_normals.append(norm(total) if dot(total, total) > 1e-20 else face_n[ti])
        normals.append(corner_normals)
    return normals


def build_glb(nodes_spec):
    """nodes_spec: list of (node_name, translation, Mesh)."""
    buf = bytearray()
    buffer_views = []
    accessors = []
    meshes = []
    nodes = []

    def add_view(data, target):
        nonlocal buf
        while len(buf) % 4:
            buf.append(0)
        offset = len(buf)
        buf += data
        buffer_views.append({"buffer": 0, "byteOffset": offset, "byteLength": len(data), "target": target})
        return len(buffer_views) - 1

    mesh_cache = {}
    for node_name, translation, mesh in nodes_spec:
        key = id(mesh)
        if key not in mesh_cache:
            # Normals are smoothed across the whole mesh, then split by material
            flat = []
            for name, tris in mesh.tris.items():
                for t in tris:
                    flat.append((name, t))
            normals = smooth_normals([t for _, t in flat])
            primitives = []
            for name, _, _, _, _ in MATERIALS:
                positions, nors = [], []
                for (mat, tri), ns in zip(flat, normals):
                    if mat != name:
                        continue
                    for p, n in zip(tri, ns):
                        positions.extend(p)
                        nors.extend(n)
                if not positions:
                    continue
                count = len(positions) // 3
                xs, ys, zs = positions[0::3], positions[1::3], positions[2::3]
                pos_view = add_view(struct.pack("<%df" % len(positions), *positions), 34962)
                accessors.append({
                    "bufferView": pos_view, "componentType": 5126, "count": count, "type": "VEC3",
                    "min": [min(xs), min(ys), min(zs)], "max": [max(xs), max(ys), max(zs)],
                })
                pos_acc = len(accessors) - 1
                nor_view = add_view(struct.pack("<%df" % len(nors), *nors), 34962)
                accessors.append({"bufferView": nor_view, "componentType": 5126, "count": count, "type": "VEC3"})
                nor_acc = len(accessors) - 1
                primitives.append({"attributes": {"POSITION": pos_acc, "NORMAL": nor_acc}, "material": MAT_INDEX[name]})
            meshes.append({"name": node_name, "primitives": primitives})
            mesh_cache[key] = len(meshes) - 1
        nodes.append({"name": node_name, "mesh": mesh_cache[key], "translation": list(translation)})

    materials = []
    for name, colour, metallic, roughness, emissive in MATERIALS:
        mat = {
            "name": name,
            "pbrMetallicRoughness": {
                "baseColorFactor": list(colour),
                "metallicFactor": metallic,
                "roughnessFactor": roughness,
            },
        }
        if emissive is not None:
            mat["emissiveFactor"] = list(emissive)
        materials.append(mat)

    gltf = {
        "asset": {"version": "2.0", "generator": "tools/make-rally-car.py"},
        "scene": 0,
        "scenes": [{"nodes": list(range(len(nodes)))}],
        "nodes": nodes,
        "meshes": meshes,
        "accessors": accessors,
        "bufferViews": buffer_views,
        "buffers": [{"byteLength": len(buf)}],
        "materials": materials,
    }

    json_bytes = json.dumps(gltf, separators=(",", ":")).encode("utf-8")
    while len(json_bytes) % 4:
        json_bytes += b" "
    while len(buf) % 4:
        buf.append(0)
    total = 12 + 8 + len(json_bytes) + 8 + len(buf)
    out = bytearray()
    out += struct.pack("<4sII", b"glTF", 2, total)
    out += struct.pack("<I4s", len(json_bytes), b"JSON") + json_bytes
    out += struct.pack("<I4s", len(buf), b"BIN\x00") + bytes(buf)
    return bytes(out)


def main():
    body = build_body()
    wheel_left = build_wheel()
    wheel_right = wheel_left.mirrored_x()
    nodes = [
        ("body", (0.0, BODY_Y, 0.0), body),
        ("wheel-back-left", (WHEEL_X, WHEEL_Y, -WHEEL_Z), wheel_left),
        ("wheel-back-right", (-WHEEL_X, WHEEL_Y, -WHEEL_Z), wheel_right),
        ("wheel-front-left", (WHEEL_X, WHEEL_Y, WHEEL_Z), wheel_left),
        ("wheel-front-right", (-WHEEL_X, WHEEL_Y, WHEEL_Z), wheel_right),
    ]
    data = build_glb(nodes)
    with open(OUT, "wb") as f:
        f.write(data)
    tri_count = sum(len(t) for t in body.tris.values())
    for side in (1, -1):
        centre, normal, _ = roundel_frame(side)
        print("roundel side %+d centre (%.3f, %.3f, %.3f)" % (side, centre[0], centre[1], centre[2]))
    print("wrote %s (%d bytes, %d body triangles)" % (OUT, len(data), tri_count))


if __name__ == "__main__":
    main()
