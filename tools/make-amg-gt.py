"""
Generates models/vehicle-amg-gt.glb: a stylised Mercedes-AMG GT Black Series.

Built with the same lofted-shell, crease-smoothed pipeline and footprint as models/vehicle-rally.glb
so it sits naturally alongside the existing cars while staying true to the AMG GT Black Series form:
long sculpted bonnet with flush extractor vents, cab-backward teardrop fastback greenhouse, muscular
rear haunches, Panamericana vertical-slat grille with three-pointed star, swept angular LED headlights,
top-of-fender aero louvres, side fender gills with horizontal strakes, slatted carbon skirts with twin
side-exit exhausts, massive twin-pylon rear GT wing with chamfered endplates, segmented horizontal LED
taillights, six-fin carbon rear diffuser and 10-spoke forged black AMG rims.

Node names match the ones vehicle.gd looks for (body, wheel-front-left, ...). The paint material
is the body's first surface, so vehicle.gd can recolour/clearcoat/char it per car.

Run from anywhere:  python3 tools/make-amg-gt.py

Coordinates: +Z is the front of the car, +X is the left side, y = 0 is the ground.
The body node sits at y = BODY_Y, so body vertices are stored relative to that.
Wheels are centred on their hubs and spin around X.
"""
import json
import math
import os
import struct

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.normpath(os.path.join(HERE, "..", "models", "vehicle-amg-gt.glb"))

BODY_Y = 0.2

# Wheel geometry tuned to match CoupeModel (r=0.29) and Rally (r=0.31) while keeping low GT fenders flush
WHEEL_R = 0.285
WHEEL_Y = 0.285
WHEEL_Z_FRONT = 0.94
WHEEL_Z_REAR = -0.86
WHEEL_X_FRONT = 0.71
WHEEL_X_REAR = 0.73
WHEEL_HALF_FRONT = 0.118
WHEEL_HALF_REAR = 0.132

ARCH_HOLE_R = WHEEL_R + 0.044          # inner radius of the visible arch lip and wheel-well liner
ARCH_CUT_R = WHEEL_R + 0.032           # tighter shell cutout radius so the arch lip always hides it cleanly
FLARE_R = ARCH_HOLE_R + 0.046          # flush sculpted GT arch lip (top at y = 0.660, cleanly inside fender!)

CREASE_DEG = 34.0                      # edges sharper than this stay hard, everything else smooth

# Materials: name -> (base colour, metallic, roughness, emissive)
# "paint" must stay first: vehicle.gd recolours/clearcoats surface 0 while keeping its metallic factor.
MATERIALS = [
    ("paint", (0.58, 0.62, 0.68, 1.0), 0.56, 0.26, None),               # High-Tech Silver metallic
    ("carbon", (0.015, 0.017, 0.021, 1.0), 0.05, 0.44, None),           # deep jet-black carbon aero
    ("trim", (0.010, 0.012, 0.016, 1.0), 0.0, 0.56, None),              # matte black vents, liners, bezels
    ("glass", (0.018, 0.026, 0.042, 1.0), 0.25, 0.06, None),            # dark tinted coupe glass
    ("chrome", (0.92, 0.94, 0.97, 1.0), 0.85, 0.16, None),              # Panamericana slats, star, exhaust tips
    ("gunmetal", (0.24, 0.26, 0.29, 1.0), 0.72, 0.26, None),            # machined rim highlight & trim
    ("decal_white", (0.96, 0.96, 0.95, 1.0), 0.0, 0.42, None),          # race number roundel & license plate
    ("plate_blue", (0.05, 0.24, 0.72, 1.0), 0.0, 0.40, None),           # EU blue strip on rear plate
    ("light_head", (0.96, 0.99, 1.0, 1.0), 0.0, 0.08, (1.0, 1.0, 1.0)), # crisp white LED DRLs & projectors
    ("light_tail", (0.98, 0.05, 0.04, 1.0), 0.0, 0.16, (1.0, 0.07, 0.03)),  # bright red LED tail segments
    ("tyre", (0.024, 0.026, 0.030, 1.0), 0.0, 0.90, None),              # low-profile performance tyres
    ("rim", (0.028, 0.030, 0.036, 1.0), 0.35, 0.32, None),              # satin black forged AMG spokes
    ("brake", (0.36, 0.38, 0.42, 1.0), 0.78, 0.36, None),               # steel brake rotor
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


def smoothstep(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3.0 - 2.0 * t)


# ---------------------------------------------------------------- mesh

class Mesh:
    """Triangles grouped by material name."""

    def __init__(self):
        self.tris = {m[0]: [] for m in MATERIALS}

    def poly(self, mat, pts, want):
        """Add a convex polygon as a fan, wound so the normal points along `want`."""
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

    def prism(self, mat, loop_a, loop_b):
        """Solid prism joining two matching vertex loops."""
        mid = centroid(loop_a + loop_b)
        n = len(loop_a)
        for k in range(n):
            k2 = (k + 1) % n
            self.quad_out(mat, [loop_a[k], loop_a[k2], loop_b[k2], loop_b[k]], mid)
        self.poly(mat, loop_a, sub(centroid(loop_a), mid))
        self.poly(mat, loop_b, sub(centroid(loop_b), mid))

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
                m.tris[mat].append((f(a), f(c), f(b)))
        return m

    def translated(self, offset):
        m = Mesh()
        m.merge(self, lambda p: add(p, offset))
        return m


# ---------------------------------------------------------------- body shape

# Key cross-sections, front to back. Heights are from the ground.
#   z, bottom_y, lower_w, belt_y, belt_w, shoulder_w, top_y, roof_w
# Sculpted AMG GT Black Series proportions:
#   - Low nose sloping up over flush front fenders (top_y = 0.675 over front arch, cleanly enclosing FLARE_R)
#   - Long cab-backward bonnet ending at Z_COWL = +0.26
#   - Coke-bottle waist tuck along doors (belt_w = 0.785) swelling into muscular rear haunches (0.855)
#   - Low teardrop fastback roofline (peak y = 1.005) smoothly tapering into rounded rear quarters
KEYS = [
    (1.56,  0.145, 0.52, 0.41, 0.55, 0.49, 0.450, 0.43),    # rounded front nose tip
    (1.50,  0.125, 0.65, 0.48, 0.68, 0.61, 0.530, 0.54),    # front corners / headlight lead
    (1.38,  0.120, 0.73, 0.56, 0.77, 0.69, 0.610, 0.62),    # swept headlight / fender rise
    (1.18,  0.122, 0.74, 0.62, 0.815, 0.74, 0.662, 0.665),  # front fender crest forward
    (0.94,  0.122, 0.72, 0.64, 0.825, 0.75, 0.682, 0.675),  # front axle centre (flush over arch!)
    (0.70,  0.122, 0.72, 0.635, 0.805, 0.73, 0.682, 0.665), # behind front arch / side gill
    (0.46,  0.122, 0.72, 0.632, 0.788, 0.71, 0.682, 0.645), # front door lead-in
    (0.26,  0.122, 0.72, 0.638, 0.785, 0.70, 0.688, 0.620), # cowl: windscreen base (cab-backward!)
    (0.06,  0.122, 0.72, 0.648, 0.792, 0.695, 0.848, 0.545),# mid windscreen
    (-0.14, 0.122, 0.725, 0.660, 0.808, 0.700, 0.985, 0.475),# windscreen header / roof front
    (-0.34, 0.122, 0.730, 0.675, 0.830, 0.710, 1.005, 0.465),# sleek low GT roof peak
    (-0.56, 0.122, 0.735, 0.695, 0.850, 0.728, 0.978, 0.455),# roof rear / fastback start
    (-0.78, 0.122, 0.735, 0.712, 0.862, 0.745, 0.890, 0.485),# muscular rear haunch crest
    (-0.98, 0.125, 0.730, 0.712, 0.854, 0.745, 0.800, 0.525),# rear arch aft / sculpted hip
    (-1.16, 0.132, 0.730, 0.695, 0.818, 0.715, 0.735, 0.565),# fastback base / rear deck start
    (-1.29, 0.145, 0.705, 0.672, 0.768, 0.675, 0.705, 0.575),# rear deck rounding inward
    (-1.39, 0.168, 0.655, 0.645, 0.705, 0.625, 0.675, 0.550),# smooth rounded rear quarter corner
    (-1.45, 0.200, 0.580, 0.618, 0.628, 0.565, 0.645, 0.505),# tail face bevel
]

Z_COWL = 0.26
Z_ROOF_FRONT = -0.14
Z_ROOF_REAR = -0.56
Z_FASTBACK_END = -1.16


def key_at(z):
    for k0, k1 in zip(KEYS, KEYS[1:]):
        if k1[0] <= z <= k0[0]:
            t = (k0[0] - z) / (k0[0] - k1[0])
            return tuple(lerp(a, b, t) for a, b in zip(k0, k1))
    raise ValueError(z)


def side_x(y, yb, wl, belt, wbt):
    """Half width of the lower body side at height y: subtle sculpted bulge up to the beltline."""
    t = min(max((y - yb) / max(belt - yb, 1e-4), 0.0), 1.0)
    bulge = math.sin(t * math.pi) * 0.018
    return wl + (wbt - wl) * (t ** 0.72) + bulge


def roof_crown(x, inner, top, z):
    """Gentle lateral dome across the long bonnet, carbon roof and rear deck."""
    u = min(abs(x) / max(inner, 1e-4), 1.0)
    if z > Z_COWL:
        dome = 0.025 * (1.0 - u * u)
        hood_fade = smoothstep((z - Z_COWL) / 0.18) * smoothstep((1.44 - z) / 0.24)
        # Subtle twin AMG bonnet power-dome contours
        ridge = 0.009 * math.exp(-((abs(x) - 0.17) / 0.09) ** 2) * hood_fade
        return top + dome + ridge
    elif z > Z_FASTBACK_END:
        return top + 0.024 * (1.0 - u * u)
    else:
        return top + 0.015 * (1.0 - u * u)


def greenhouse_side_point(z, v):
    """Point (x, y) on the right-hand (+X) upper greenhouse slope at longitudinal z and vertical v in [0, 1]."""
    _, yb, wl, belt, wbt, wsh, top, wt = key_at(z)
    y_sh = min(belt + 0.026, top - 0.022)
    x_sh = min(wsh, wbt - 0.032)
    y_wb = min(y_sh + 0.014, top - 0.018)
    y_wt = max(top - 0.032, y_wb + 0.004)
    x_wb = x_sh - 0.016
    x_wt = min(wt + 0.020, x_wb - 0.006)
    # Gentle outward convex curve on the coupe side glass
    bow = math.sin(v * math.pi) * 0.012
    return (lerp(x_wb, x_wt, v) + bow, lerp(y_wb, y_wt, v))


def profile(z):
    """Half cross-section at z, from bottom centre around the side to top centre: list of (x, y, label)."""
    _, yb, wl, belt, wbt, wsh, top, wt = key_at(z)
    rows = []
    rows.append((0.0, yb, "under"))
    rows.append((wl - 0.08, yb, "under"))
    rows.append((wl - 0.008, yb + 0.032, "sill"))

    # Sculpted body side from sill up to the muscular shoulder/beltline
    y_low = yb + 0.095
    y_mid = lerp(y_low, belt, 0.45)
    y_hi = lerp(y_low, belt, 0.80)
    rows.append((side_x(y_low, yb, wl, belt, wbt), y_low, "lower"))
    rows.append((side_x(y_mid, yb, wl, belt, wbt), y_mid, "door_lo"))
    rows.append((side_x(y_hi, yb, wl, belt, wbt), y_hi, "door_hi"))
    rows.append((wbt, belt, "shoulder"))

    # Smooth rounded upper haunch bevel rolling seamlessly from the body side onto the shoulder deck
    y_sh = min(belt + 0.032, top - 0.020)
    x_sh = min(wsh, wbt - 0.036)
    rows.append((lerp(wbt, x_sh, 0.42) + 0.012, lerp(belt, y_sh, 0.55), "shoulder_roll"))
    rows.append((x_sh, y_sh, "haunch"))

    # Smooth greenhouse slope (painted silver shell; sleek curved glass overlay sits flush over this!)
    for k, v in enumerate((0.0, 0.35, 0.70, 1.0)):
        gx, gy = greenhouse_side_point(z, v)
        rows.append((gx, gy, "greenhouse" if k < 3 else "rail"))

    rows.append((wt, top - 0.010, "roofedge"))

    # Top deck: silver roof rail, then windscreen/carbon roof/fastback panel
    inner = max(wt - 0.064, 0.05)
    mid_top = inner * 0.55
    rows.append((inner, roof_crown(inner, inner, top, z), "top_outer"))
    rows.append((mid_top, roof_crown(mid_top, inner, top, z), "top_mid"))
    rows.append((0.0, roof_crown(0.0, inner, top, z), "end"))
    return rows


def body_samples():
    zs = set(k[0] for k in KEYS)
    zs.update([Z_COWL, Z_ROOF_FRONT, Z_ROOF_REAR, Z_FASTBACK_END])
    z = KEYS[-1][0]
    while z < KEYS[0][0]:
        zs.add(round(z, 4))
        z += 0.04
    for wz in (WHEEL_Z_FRONT, WHEEL_Z_REAR):
        for k in range(-14, 15):
            zs.add(round(wz + k * 0.026, 4))
    return sorted((z for z in zs if KEYS[-1][0] <= z <= KEYS[0][0]), reverse=True)


def face_material(label, zm):
    if label in ("under", "sill"):
        return "carbon"

    # Windscreen, gloss-black carbon roof, and sloping fastback rear window (all cleanly aligned to rings!)
    if label in ("top_outer", "top_mid"):
        if Z_ROOF_FRONT + 0.012 < zm < Z_COWL - 0.012:
            return "glass"
        if Z_ROOF_REAR + 0.008 <= zm <= Z_ROOF_FRONT + 0.012:
            return "carbon"
        if Z_FASTBACK_END + 0.04 < zm < Z_ROOF_REAR + 0.008:
            return "glass"
        return "paint"

    return "paint"


def in_wheel_hole(p):
    for wz in (WHEEL_Z_FRONT, WHEEL_Z_REAR):
        dz = p[2] - wz
        dy = p[1] - WHEEL_Y
        if dz * dz + dy * dy < ARCH_CUT_R * ARCH_CUT_R and abs(p[0]) > 0.44:
            return True
    return False


def build_shell(m):
    zs = body_samples()
    rings = [[(x, y, z, label) for x, y, label in profile(z)] for z in zs]

    for i in range(len(rings) - 1):
        r0, r1 = rings[i], rings[i + 1]
        zm = (r0[0][2] + r1[0][2]) / 2
        _, yb, _, _, _, _, top, _ = key_at(zm)
        inside_y = (yb + top) / 2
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
                m.quad_out(face_material(label, zm), pts, (0.0, inside_y, c[2]))

    # End caps: fill the front and rear rings
    for ring, want, mat in ((rings[0], (0, 0, 1), "paint"), (rings[-1], (0, 0, -1), "paint")):
        right = [(x, y, z) for x, y, z, _ in ring]
        left = [(-x, y, z) for x, y, z, _ in reversed(ring)]
        loop = right + left[1:-1]
        mid = centroid(loop)
        for k in range(len(loop)):
            m.poly(mat, [mid, loop[k], loop[(k + 1) % len(loop)]], want)


def build_side_windows(m):
    """Smooth, razor-crisp teardrop AMG GT coupe side windows conforming directly to the greenhouse."""
    # Parametric grid: u in [0, 1] along Z from front A-pillar edge to tapered rear C-pillar tip;
    # v in [0, 1] from lower window sill up to the curved roof arch.
    nu, nv = 16, 6

    def win_z_bounds(v):
        # Smooth A-pillar rake on front, arched teardrop fastback curve on rear
        zf = lerp(0.16, -0.175, v)
        zr = lerp(-0.96, -0.56, v ** 0.68)
        return zf, zr

    def surface_pt(side, u, v, lift):
        # Trim the very top arch smoothly into a clean curved roof arc
        v_top = 0.04 + 0.90 * (1.0 - (2.0 * u - 1.0) ** 4 * 0.14)
        vv = lerp(0.04, v_top, v)
        zf, zr = win_z_bounds(vv)
        z = lerp(zf, zr, u)
        gx, gy = greenhouse_side_point(z, vv)
        # Approximate outward normal of the greenhouse slope
        gx2, gy2 = greenhouse_side_point(z, min(vv + 0.05, 1.0))
        dx, dy = gx2 - gx, gy2 - gy
        n = norm((side * dy, -dx, 0.0))
        return add((side * gx, gy, z), scale(n, lift)), n

    for side in (1, -1):
        # Subtle dark window seal frame slightly wider & underneath the glass
        # Main sleek curved coupe glass + slim angled B-pillar divider around u = 0.62
        grid_p = []
        grid_n = []
        for iu in range(nu + 1):
            row_p, row_n = [], []
            u = iu / float(nu)
            for iv in range(nv + 1):
                v = iv / float(nv)
                p, n = surface_pt(side, u, v, 0.008)
                row_p.append(p)
                row_n.append(n)
            grid_p.append(row_p)
            grid_n.append(row_n)

        for iu in range(nu):
            um = (iu + 0.5) / float(nu)
            # Slim dark B-pillar dividing main door glass and rear quarter window
            mat = "trim" if 0.60 < um < 0.66 else "glass"
            for iv in range(nv):
                pts = [grid_p[iu][iv], grid_p[iu + 1][iv], grid_p[iu + 1][iv + 1], grid_p[iu][iv + 1]]
                n_avg = norm(add(add(grid_n[iu][iv], grid_n[iu + 1][iv]), add(grid_n[iu + 1][iv + 1], grid_n[iu][iv + 1])))
                m.poly(mat, pts, n_avg)

        # Thin glossy dark window surround edge along bottom sill (beltline trim)
        for iu in range(nu):
            p0, n0 = surface_pt(side, iu / float(nu), 0.0, 0.010)
            p1, n1 = surface_pt(side, (iu + 1) / float(nu), 0.0, 0.010)
            p0b = (p0[0], p0[1] - 0.014, p0[2])
            p1b = (p1[0], p1[1] - 0.014, p1[2])
            m.poly("trim", [p0b, p1b, p1, p0], norm(add(n0, n1)))


# ---------------------------------------------------------------- wheel arches

ARCH_A0 = math.radians(-26)
ARCH_A1 = math.radians(206)


def arch_point(wz, side, x, r, a):
    return (side * x, WHEEL_Y + r * math.sin(a), wz + r * math.cos(a))


def build_arches(m):
    steps = 28
    hole = ARCH_HOLE_R
    # Sleek flush GT widebody arch lips that blend seamlessly into the fenders (no tall dune-buggy hump!)
    for wz, wx, wh in ((WHEEL_Z_FRONT, WHEEL_X_FRONT, WHEEL_HALF_FRONT),
                       (WHEEL_Z_REAR, WHEEL_X_REAR, WHEEL_HALF_REAR)):
        flare_x = wx + wh + 0.016
        flare = [
            (0.62, FLARE_R),
            (flare_x - 0.055, FLARE_R - 0.004),
            (flare_x - 0.018, FLARE_R - 0.014),
            (flare_x, FLARE_R - 0.032),
            (flare_x, hole + 0.012),
            (flare_x - 0.018, hole),
            (0.56, hole),
        ]
        core = (flare_x - 0.14, (hole + FLARE_R) / 2)
        for side in (1, -1):
            angles = [lerp(ARCH_A0, ARCH_A1, s / steps) for s in range(steps + 1)]
            for s in range(steps):
                a0, a1 = angles[s], angles[s + 1]
                am = (a0 + a1) / 2
                for j in range(len(flare) - 1):
                    (xa, ra), (xb, rb) = flare[j], flare[j + 1]
                    pts = [
                        arch_point(wz, side, xa, ra, a0),
                        arch_point(wz, side, xb, rb, a0),
                        arch_point(wz, side, xb, rb, a1),
                        arch_point(wz, side, xa, ra, a1),
                    ]
                    inside = arch_point(wz, side, core[0], core[1], am)
                    mat = "trim" if j >= len(flare) - 2 else "paint"
                    m.quad_out(mat, pts, inside)
                # Dark wheel-well liner
                liner = [
                    arch_point(wz, side, 0.43, hole + 0.004, a0),
                    arch_point(wz, side, 0.60, hole + 0.004, a0),
                    arch_point(wz, side, 0.60, hole + 0.004, a1),
                    arch_point(wz, side, 0.43, hole + 0.004, a1),
                ]
                hub = (side * 0.54, WHEEL_Y, wz)
                m.poly("trim", liner, sub(hub, centroid(liner)))
                # Inner well wall
                wall = [
                    (side * 0.43, WHEEL_Y, wz),
                    arch_point(wz, side, 0.43, hole + 0.004, a0),
                    arch_point(wz, side, 0.43, hole + 0.004, a1),
                ]
                m.poly("trim", wall, (side, 0, 0))
            for a, t_sgn in ((ARCH_A0, -1), (ARCH_A1, 1)):
                pts = [arch_point(wz, side, x, r, a) for x, r in flare]
                tangent = (0.0, math.cos(a) * t_sgn, -math.sin(a) * t_sgn)
                m.poly("paint", pts, tangent)


# ---------------------------------------------------------------- Mercedes star emblem

def add_mercedes_star(m, centre, radius, thickness, facing_z=1.0):
    """Compact 3D Mercedes three-pointed star inside a slim chrome ring."""
    cx, cy, cz = centre
    z0 = cz
    z1 = cz + facing_z * thickness
    want = (0.0, 0.0, facing_z)

    r_out = radius
    r_in = radius * 0.79
    segs = 18
    for k in range(segs):
        a0 = 2 * math.pi * k / segs
        a1 = 2 * math.pi * (k + 1) / segs
        p0o = (cx + r_out * math.sin(a0), cy + r_out * math.cos(a0), z1)
        p1o = (cx + r_out * math.sin(a1), cy + r_out * math.cos(a1), z1)
        p1i = (cx + r_in * math.sin(a1), cy + r_in * math.cos(a1), z1)
        p0i = (cx + r_in * math.sin(a0), cy + r_in * math.cos(a0), z1)
        m.poly("chrome", [p0o, p1o, p1i, p0i], want)
        q0o = (p0o[0], p0o[1], z0)
        q1o = (p1o[0], p1o[1], z0)
        am = (a0 + a1) / 2
        m.poly("chrome", [q0o, q1o, p1o, p0o], (math.sin(am), math.cos(am), 0.0))

    r_hub = radius * 0.22
    r_tip = radius * 0.84
    for i in range(3):
        a_tip = 2 * math.pi * i / 3.0
        a_left = a_tip - math.pi / 3.0
        a_right = a_tip + math.pi / 3.0
        tip = (cx + r_tip * math.sin(a_tip), cy + r_tip * math.cos(a_tip), z1)
        hub_l = (cx + r_hub * math.sin(a_left), cy + r_hub * math.cos(a_left), z1)
        hub_r = (cx + r_hub * math.sin(a_right), cy + r_hub * math.cos(a_right), z1)
        hub_c = (cx, cy, z1 + facing_z * 0.003)
        m.poly("chrome", [hub_c, hub_l, tip], want)
        m.poly("chrome", [hub_c, tip, hub_r], want)


# ---------------------------------------------------------------- aero & GT details

def build_front(m):
    zf = KEYS[0][0]

    # 1. Aggressive carbon front splitter extending forward with corner endplates & dive-plane flics
    splitter_pts_lo = [
        (-0.74, 0.095, 1.32), (0.74, 0.095, 1.32),
        (0.68, 0.095, 1.54), (0.48, 0.095, 1.63),
        (-0.48, 0.095, 1.63), (-0.68, 0.095, 1.54),
    ]
    splitter_pts_hi = [(x, 0.128, z) for (x, _, z) in splitter_pts_lo]
    m.prism("carbon", splitter_pts_lo, splitter_pts_hi)

    for side in (1, -1):
        # Vertical splitter endplate
        x0, x1 = sorted([side * 0.72, side * 0.765])
        m.box("carbon", (x0, 0.095, 1.33), (x1, 0.210, 1.52))
        # Upper front canard / flic
        c0, c1 = sorted([side * 0.70, side * 0.79])
        m.box("carbon", (c0, 0.235, 1.33), (c1, 0.258, 1.46))

    # 2. Wide AMG GT Black Series Panamericana mouth (trapezoidal wide base, 11 chrome vertical slats + star)
    g_z = zf + 0.004
    grille_bg = [
        (-0.48, 0.150, g_z), (0.48, 0.150, g_z),
        (0.39, 0.395, g_z), (-0.39, 0.395, g_z),
    ]
    m.poly("trim", grille_bg, (0, 0, 1))
    m.box("gunmetal", (-0.40, 0.388, g_z - 0.010), (0.40, 0.408, g_z + 0.015))
    m.box("gunmetal", (-0.49, 0.142, g_z - 0.010), (0.49, 0.162, g_z + 0.015))

    for k in range(-5, 6):
        x = k * 0.074
        y_top = 0.388 if abs(x) < 0.35 else 0.345
        m.box("chrome", (x - 0.010, 0.160, g_z - 0.005), (x + 0.010, y_top, g_z + 0.018))

    # Central chrome Mercedes three-pointed star
    m.cylinder("trim", "trim", (0.0, 0.278, g_z), (0, 0, 1), 0.076, 0.018, segments=20)
    add_mercedes_star(m, (0.0, 0.278, g_z + 0.016), 0.068, 0.012, facing_z=1.0)

    # Flanking front brake-duct intakes sitting cleanly proud of the curved bumper corners
    for side in (1, -1):
        # Compute exact bumper outer surface at z = 1.525 (inner) and z = 1.435 (outer)
        _, yb_a, wl_a, bt_a, wbt_a, _, _, _ = key_at(1.525)
        _, yb_b, wl_b, bt_b, wbt_b, _, _, _ = key_at(1.435)
        xa_lo = side_x(0.165, yb_a, wl_a, bt_a, wbt_a)
        xa_hi = side_x(0.320, yb_a, wl_a, bt_a, wbt_a)
        xb_lo = side_x(0.165, yb_b, wl_b, bt_b, wbt_b)
        xb_hi = side_x(0.320, yb_b, wl_b, bt_b, wbt_b)
        n_int = norm((side * 0.62, 0.0, 0.78))
        pts = [
            add((side * (xa_lo - 0.08), 0.165, 1.535), scale(n_int, 0.012)),
            add((side * (xb_lo + 0.005), 0.165, 1.435), scale(n_int, 0.012)),
            add((side * (xb_hi + 0.005), 0.325, 1.435), scale(n_int, 0.012)),
            add((side * (xa_hi - 0.08), 0.315, 1.535), scale(n_int, 0.012)),
        ]
        m.poly("trim", pts, n_int)
        # Horizontal carbon aero strake across each corner intake
        st_lo = [
            (side * (xa_lo - 0.08), 0.232, 1.535),
            (side * (xb_lo + 0.012), 0.232, 1.435),
            (side * (xb_lo - 0.045), 0.232, 1.415),
            (side * (xa_lo - 0.11), 0.232, 1.500),
        ]
        st_hi = [(x, 0.254, z) for (x, _, z) in st_lo]
        m.prism("carbon", st_lo, st_hi)

    # 3. Bold, swept-back sculpted 3D AMG GT LED headlight pods wrapping the front corners!
    def hl_pt(side, z, frac_y, lift):
        _, yb, wl, belt, wbt, wsh, top, wt = key_at(z)
        # Blend across the outer front corner curve (from upper side belt to fender crown)
        if frac_y <= 0.4:
            u = frac_y / 0.4
            x = lerp(wbt, wbt - 0.005, u)
            y = lerp(belt - 0.055, belt + 0.005, u)
        else:
            u = (frac_y - 0.4) / 0.6
            x = lerp(wbt - 0.005, wsh - 0.035, u)
            y = lerp(belt + 0.005, top + 0.008, u)
        n = norm((side * 0.55, 0.50, 0.67))
        return add((side * x, y, z), scale(n, lift)), n

    for side in (1, -1):
        z_steps = [1.515, 1.44, 1.35, 1.24]
        lo_in, hi_in, lo_out, hi_out, ns = [], [], [], [], []
        for idx, z in enumerate(z_steps):
            t = idx / float(len(z_steps) - 1)
            # Almond/swept profile: wider in the middle, tapered sharply at front nose and rear fender tip
            f0 = lerp(0.10, 0.58, t)
            f1 = lerp(0.84, 0.96, t)
            if idx == 0:
                f0, f1 = 0.22, 0.66
            elif idx == 3:
                f0, f1 = 0.72, 0.94
            p0_in, n0 = hl_pt(side, z, f0, -0.015)
            p1_in, n1 = hl_pt(side, z, f1, -0.015)
            p0_out, _ = hl_pt(side, z, f0, 0.020)
            p1_out, _ = hl_pt(side, z, f1, 0.020)
            lo_in.append(p0_in)
            hi_in.append(p1_in)
            lo_out.append(p0_out)
            hi_out.append(p1_out)
            ns.append(norm(add(n0, n1)))

        # Solid 3D jet-black headlight pod bezel (front face + side walls so it never clips or floats!)
        for i in range(len(z_steps) - 1):
            m.prism("trim", [lo_in[i], hi_in[i], hi_out[i], lo_out[i]],
                    [lo_in[i + 1], hi_in[i + 1], hi_out[i + 1], lo_out[i + 1]])

        # Bright sweeping white LED DRL eyebrow running along the outer/upper contour of the headlight
        for i in range(len(z_steps) - 1):
            n_off = scale(ns[i], 0.006)
            a0 = add(lerp_pt(lo_out[i], hi_out[i], 0.14), n_off)
            a1 = add(lerp_pt(lo_out[i + 1], hi_out[i + 1], 0.14), n_off)
            b1 = add(lerp_pt(lo_out[i + 1], hi_out[i + 1], 0.36), n_off)
            b0 = add(lerp_pt(lo_out[i], hi_out[i], 0.36), n_off)
            m.poly("light_head", [a0, a1, b1, b0], ns[i])

        # Twin crisp white LED projector lenses inside the dark housing
        for seg, u0, u1 in ((0, 0.30, 0.90), (1, 0.08, 0.72)):
            n_off = scale(ns[seg], 0.007)
            p_a = add(lerp_pt(lerp_pt(lo_out[seg], lo_out[seg + 1], u0), lerp_pt(hi_out[seg], hi_out[seg + 1], u0), 0.46), n_off)
            p_b = add(lerp_pt(lerp_pt(lo_out[seg], lo_out[seg + 1], u1), lerp_pt(hi_out[seg], hi_out[seg + 1], u1), 0.46), n_off)
            p_c = add(lerp_pt(lerp_pt(lo_out[seg], lo_out[seg + 1], u1), lerp_pt(hi_out[seg], hi_out[seg + 1], u1), 0.80), n_off)
            p_d = add(lerp_pt(lerp_pt(lo_out[seg], lo_out[seg + 1], u0), lerp_pt(hi_out[seg], hi_out[seg + 1], u0), 0.80), n_off)
            m.poly("light_head", [p_a, p_b, p_c, p_d], ns[seg])

    # 4. Sleek flush Black Series bonnet heat-extractor vents (twin low-profile angled carbon vents)
    for side in (1, -1):
        z_a, z_b = 0.98, 0.62
        _, _, _, _, _, _, top_a, wt_a = key_at(z_a)
        _, _, _, _, _, _, top_b, wt_b = key_at(z_b)
        inner_a = max(wt_a - 0.064, 0.05)
        inner_b = max(wt_b - 0.064, 0.05)
        xa0, xa1 = side * 0.16, side * 0.36
        xb0, xb1 = side * 0.21, side * 0.43
        ya0 = roof_crown(0.16, inner_a, top_a, z_a) + 0.006
        ya1 = roof_crown(0.36, inner_a, top_a, z_a) + 0.006
        yb0 = roof_crown(0.21, inner_b, top_b, z_b) + 0.006
        yb1 = roof_crown(0.43, inner_b, top_b, z_b) + 0.006
        m.poly("carbon", [(xa0, ya0, z_a), (xa1, ya1, z_a), (xb1, yb1, z_b), (xb0, yb0, z_b)], (0, 1, 0.05))
        # Subtle thin recessed dark slats
        for k in range(3):
            t = (k + 0.5) / 3.0
            zm = lerp(z_a, z_b, t)
            x0 = lerp(xa0, xb0, t)
            x1 = lerp(xa1, xb1, t)
            y0 = lerp(ya0, yb0, t) + 0.003
            y1 = lerp(ya1, yb1, t) + 0.003
            m.poly("gunmetal", [
                (x0, y0, zm + 0.009), (x1, y1, zm + 0.009),
                (x1, y1, zm - 0.009), (x0, y0, zm - 0.009),
            ], (0, 1, 0.05))


def lerp_pt(a, b, t):
    return (lerp(a[0], b[0], t), lerp(a[1], b[1], t), lerp(a[2], b[2], t))


def build_sides(m):
    # 1. Iconic Black Series raised black front fender aero louvres (proud & visible atop the front fenders!)
    for side in (1, -1):
        pod_x0, pod_x1 = sorted([side * 0.57, side * 0.74])
        # Low-profile curved carbon base sitting cleanly atop the flush front fender (y ≈ 0.665)
        m.box("carbon", (pod_x0, 0.655, 0.78), (pod_x1, 0.688, 1.10))
        # 5 crisp angled aero louvre blades rising proudly like the reference photo!
        for k in range(5):
            zk = lerp(1.06, 0.82, k / 4.0)
            blade_lo = [
                (pod_x0 + 0.010, 0.684, zk + 0.020),
                (pod_x1 - 0.010, 0.674, zk + 0.020),
                (pod_x1 - 0.010, 0.674, zk - 0.008),
                (pod_x0 + 0.010, 0.684, zk - 0.008),
            ]
            blade_hi = [(x, y + 0.036, z - 0.018) for (x, y, z) in blade_lo]
            m.prism("carbon", blade_lo, blade_hi)

    # 2. Deep sculpted side fender gill vent behind each front wheel + sleek horizontal aero strake
    for side in (1, -1):
        z_f, z_b = 0.56, 0.34
        _, yb_f, wl_f, belt_f, wbt_f, _, _, _ = key_at(z_f)
        _, yb_b, wl_b, belt_b, wbt_b, _, _, _ = key_at(z_b)
        xf_lo = side_x(0.24, yb_f, wl_f, belt_f, wbt_f)
        xf_hi = side_x(0.49, yb_f, wl_f, belt_f, wbt_f)
        xb_lo = side_x(0.24, yb_b, wl_b, belt_b, wbt_b)
        xb_hi = side_x(0.49, yb_b, wl_b, belt_b, wbt_b)
        gill = [
            (side * (xf_lo + 0.008), 0.24, z_f),
            (side * (xb_lo + 0.008), 0.265, z_b),
            (side * (xb_hi + 0.008), 0.455, z_b),
            (side * (xf_hi + 0.008), 0.485, z_f),
        ]
        m.poly("trim", gill, (side, 0, 0))
        # Tapered horizontal carbon aero strake cutting cleanly through the gill & sweeping onto the door
        x_in = side * 0.72
        x_out = side * (max(xf_hi, xb_hi) + 0.024)
        s_lo = [
            (x_in, 0.352, 0.56), (x_out, 0.352, 0.55),
            (x_out - side * 0.012, 0.352, 0.22), (x_in, 0.352, 0.20),
        ]
        s_hi = [(x, 0.378, z) for (x, _, z) in s_lo]
        m.prism("carbon", s_lo, s_hi)

    # 3. Carbon aero side skirts with slatted vents + bright twin side-exit exhaust tips (exact photo feature!)
    skirt_z_f = WHEEL_Z_FRONT - FLARE_R + 0.01
    skirt_z_r = WHEEL_Z_REAR + FLARE_R - 0.01
    for side in (1, -1):
        # Main lower carbon rocker blade
        x0, x1 = sorted([side * 0.58, side * 0.81])
        m.box("carbon", (x0, 0.098, skirt_z_r), (x1, 0.148, skirt_z_f))
        # Vertical aero flick ahead of rear wheel
        fx0, fx1 = sorted([side * 0.75, side * 0.83])
        m.box("carbon", (fx0, 0.100, skirt_z_r), (fx1, 0.245, skirt_z_r + 0.050))
        # Slatted carbon aero vents along the rocker
        vx = side * 0.798
        for k in range(6):
            zk = lerp(0.32, -0.17, k / 5.0)
            s_lo = [
                (vx - side * 0.04, 0.142, zk + 0.028),
                (vx + side * 0.015, 0.142, zk + 0.012),
                (vx + side * 0.015, 0.142, zk - 0.016),
                (vx - side * 0.04, 0.142, zk - 0.002),
            ]
            s_hi = [(x, 0.215, z) for (x, _, z) in s_lo]
            m.prism("carbon", s_lo, s_hi)
        # Twin side-exit exhaust pipes ahead of rear wheel (bright chrome rims + dark bores!)
        ex0, ex1 = sorted([side * 0.72, side * 0.805])
        m.box("trim", (ex0, 0.132, -0.47), (ex1, 0.232, -0.22))
        for ez in (-0.285, -0.398):
            m.cylinder("chrome", "chrome", (side * 0.74, 0.182, ez), (side, 0, 0), 0.040, 0.082, segments=18)
            m.cylinder("trim", "trim", (side * 0.775, 0.182, ez), (side, 0, 0), 0.028, 0.052, segments=16)

    # 4. Gloss black aerodynamic swept wing mirrors on slim stalks
    for side in (1, -1):
        xs0, xs1 = sorted([side * 0.67, side * 0.76])
        m.box("carbon", (xs0, 0.655, 0.125), (xs1, 0.684, 0.172))
        m_in = [
            (side * 0.745, 0.674, 0.180),
            (side * 0.745, 0.674, 0.088),
            (side * 0.745, 0.742, 0.082),
            (side * 0.745, 0.738, 0.165),
        ]
        m_out = [
            (side * 0.885, 0.684, 0.140),
            (side * 0.885, 0.684, 0.068),
            (side * 0.885, 0.736, 0.066),
            (side * 0.885, 0.732, 0.126),
        ]
        m.prism("carbon", m_in, m_out)

    # 5. Door race-number roundels (fits cleanly alongside Rally & Classic Coupe)
    for side in (1, -1):
        add_roundel(m, side)


ROUNDEL_Y = 0.495
ROUNDEL_Z = -0.02
ROUNDEL_R = 0.070


def roundel_frame(side):
    """Centre and outward normal of the door roundel on one side."""
    _, yb, wl, belt, wbt, _, _, _ = key_at(ROUNDEL_Z)
    x = side_x(ROUNDEL_Y, yb, wl, belt, wbt)
    centre = (side * (x + 0.010), ROUNDEL_Y, ROUNDEL_Z)
    normal = (side * 1.0, 0.0, 0.0)
    up = (0.0, 1.0, 0.0)
    return centre, normal, up


def add_roundel(m, side):
    centre, normal, up = roundel_frame(side)
    fwd = (0.0, 0.0, 1.0)
    for mat, radius, lift in (("trim", ROUNDEL_R + 0.008, -0.003), ("decal_white", ROUNDEL_R, 0.0)):
        c = add(centre, scale(normal, lift))
        pts = []
        for k in range(28):
            a = 2 * math.pi * k / 28
            pts.append(add(c, add(scale(up, math.cos(a) * radius), scale(fwd, math.sin(a) * radius * 1.25))))
        m.poly(mat, pts, normal)


def build_rear(m):
    zr = KEYS[-1][0]

    # 1. Massive Black Series jet-black carbon rear diffuser with 6 sharp vertical strakes!
    diff_lo = [
        (-0.58, 0.105, -1.26), (0.58, 0.105, -1.26),
        (0.54, 0.122, -1.515), (-0.54, 0.122, -1.515),
    ]
    diff_hi = [
        (-0.58, 0.275, -1.26), (0.58, 0.275, -1.26),
        (0.54, 0.335, -1.495), (-0.54, 0.335, -1.495),
    ]
    m.prism("carbon", diff_lo, diff_hi)
    for x in (-0.50, -0.30, -0.10, 0.10, 0.30, 0.50):
        fin_l = [
            (x - 0.012, 0.102, -1.32),
            (x - 0.012, 0.114, -1.535),
            (x - 0.012, 0.330, -1.505),
            (x - 0.012, 0.340, -1.32),
        ]
        fin_r = [(x + 0.012, y, z) for (_, y, z) in fin_l]
        m.prism("carbon", fin_l, fin_r)

    # Lower rear corner aero spats behind the rear wheels
    for side in (1, -1):
        x0, x1 = sorted([side * 0.54, side * 0.72])
        m.box("carbon", (x0, 0.135, -1.42), (x1, 0.265, -1.24))

    # 2. Wide gloss-black rear fascia band across the tail
    z_f = zr - 0.004
    m.poly("trim", [
        (-0.58, 0.520, z_f), (0.58, 0.520, z_f),
        (0.55, 0.618, z_f), (-0.55, 0.618, z_f),
    ], (0, 0, -1))
    m.poly("trim", [
        (-0.56, 0.365, z_f), (0.56, 0.365, z_f),
        (0.57, 0.508, z_f), (-0.57, 0.508, z_f),
    ], (0, 0, -1))

    # 3. Iconic AMG GT slim segmented horizontal glowing red LED taillights!
    for side in (1, -1):
        bx0, bx1 = sorted([side * 0.22, side * 0.575])
        m.box("trim", (bx0, 0.538, z_f - 0.008), (bx1, 0.608, z_f + 0.018))
        for k in range(3):
            xa = lerp(0.245, 0.480, k / 3.0)
            xb = xa + 0.068
            x0, x1 = sorted([side * xa, side * xb])
            m.box("light_tail", (x0, 0.578, z_f - 0.014), (x1, 0.595, z_f + 0.004))
            m.box("light_tail", (x0 + (0.005 if side > 0 else 0.002), 0.552, z_f - 0.014),
                  (x1 - (0.002 if side > 0 else 0.005), 0.564, z_f + 0.004))

    # 4. Rear Mercedes star badge, European license plate & central F1 rain light
    add_mercedes_star(m, (0.0, 0.576, z_f - 0.006), 0.044, 0.009, facing_z=-1.0)
    m.box("decal_white", (-0.172, 0.422, z_f - 0.010), (0.172, 0.496, z_f + 0.004))
    m.box("plate_blue", (0.138, 0.422, z_f - 0.012), (0.172, 0.496, z_f + 0.004))
    m.box("trim", (-0.052, 0.338, z_f - 0.012), (0.052, 0.394, z_f + 0.006))
    m.box("light_tail", (-0.036, 0.348, z_f - 0.016), (0.036, 0.382, z_f - 0.004))

    # 5. MASSIVE Black Series GT rear wing! (Twin swept pylons + secondary deck + wide main foil + endplates)
    for side in (1, -1):
        px = side * 0.32
        pyl_in = [
            (px - side * 0.015, 0.690, -1.08),
            (px - side * 0.015, 0.672, -1.31),
            (px - side * 0.015, 1.015, -1.43),
            (px - side * 0.015, 1.015, -1.26),
        ]
        pyl_out = [(px + side * 0.015, y, z) for (_, y, z) in pyl_in]
        m.prism("carbon", pyl_in, pyl_out)

    # Lower secondary aero element between pylons
    low_wing_l = [
        (-0.34, 0.835, -1.20),
        (-0.34, 0.858, -1.37),
        (-0.34, 0.874, -1.37),
        (-0.34, 0.852, -1.20),
    ]
    low_wing_r = [(0.34, y, z) for (_, y, z) in low_wing_l]
    m.prism("carbon", low_wing_l, low_wing_r)

    # Main upper carbon wing airfoil (wide & pitched cleanly for downforce)
    wing_w = 0.76
    wing_l = [
        (-wing_w, 0.992, -1.21),
        (-wing_w, 1.028, -1.48),
        (-wing_w, 1.055, -1.48),
        (-wing_w, 1.018, -1.21),
    ]
    wing_r = [(wing_w, y, z) for (_, y, z) in wing_l]
    m.prism("carbon", wing_l, wing_r)

    # Tall crisp chamfered carbon wing endplates
    for side in (1, -1):
        ex0 = side * wing_w
        ex1 = side * (wing_w + 0.014)
        ep_in = [
            (ex0, 0.940, -1.19),
            (ex0, 0.958, -1.52),
            (ex0, 1.070, -1.54),
            (ex0, 1.106, -1.44),
            (ex0, 1.060, -1.18),
        ]
        ep_out = [(ex1, y, z) for (_, y, z) in ep_in]
        m.prism("carbon", ep_in, ep_out)


def build_body():
    m = Mesh()
    build_shell(m)
    build_side_windows(m)
    build_arches(m)
    build_front(m)
    build_sides(m)
    build_rear(m)
    # Store relative to the body node (BODY_Y = 0.2)
    return m.translated((0.0, -BODY_Y, 0.0))


# ---------------------------------------------------------------- wheels

def build_wheel(half_width):
    """Left wheel (+X is the outer face). Right wheel is its mirror image."""
    m = Mesh()
    h = half_width
    k = WHEEL_R / 0.34
    bead = 0.244 * k
    tyre = [
        (h - 0.005, bead),
        (h, 0.270 * k),
        (h - 0.004, 0.305 * k),
        (h - 0.018, 0.330 * k),
        (h - 0.052, WHEEL_R),
        (-h + 0.052, WHEEL_R),
        (-h + 0.018, 0.330 * k),
        (-h + 0.004, 0.305 * k),
        (-h, 0.270 * k),
        (-h + 0.005, bead),
    ]
    m.lathe_x("tyre", tyre, (0.0, 0.285 * k), 32)

    # Forged black rim with subtle machined gunmetal outer ring
    lip_outer = [
        (h - 0.004, bead + 0.002),
        (h - 0.011, bead + 0.006),
        (h - 0.020, bead - 0.004),
    ]
    m.lathe_x("gunmetal", lip_outer, (0.0, bead - 0.025), 32)
    lip_inner = [
        (h - 0.020, bead - 0.004),
        (h - 0.046, bead - 0.014),
        (-h + 0.028, bead - 0.014),
    ]
    m.lathe_x("rim", lip_inner, (0.0, bead - 0.035), 32)

    # Steel brake rotor behind the spokes + dark backing
    disc_x = h - 0.084
    disc_r = bead - 0.020
    m.poly(
        "brake",
        [(disc_x, disc_r * math.cos(2 * math.pi * i / 24), disc_r * math.sin(2 * math.pi * i / 24)) for i in range(24)],
        (1, 0, 0),
    )
    m.cylinder("trim", "gunmetal", (disc_x - 0.002, 0.0, 0.0), (1, 0, 0), 0.070, 0.016, segments=18)
    m.poly(
        "trim",
        [(-h + 0.004, (bead + 0.001) * math.cos(2 * math.pi * i / 24), (bead + 0.001) * math.sin(2 * math.pi * i / 24)) for i in range(24)],
        (-1, 0, 0),
    )

    # 10-spoke AMG forged wheel (5 twin-spoke pairs with slight concave dish)
    for i in range(5):
        base_a = 2 * math.pi * i / 5.0
        for d_ang in (-0.19, 0.19):
            a = base_a + d_ang
            ca, sa = math.cos(a), math.sin(a)

            def xf(p, ca=ca, sa=sa):
                x, u, v = p
                dish = (u / max(bead, 1e-4)) * 0.024
                return (x + dish, ca * u - sa * v, sa * u + ca * v)

            m.box("rim", (h - 0.064, 0.038, -0.010), (h - 0.042, bead - 0.007, 0.010), xf)

    # Satin black centre hub with bright chrome centre star cap
    m.cylinder("rim", "rim", (h - 0.078, 0.0, 0.0), (1, 0, 0), 0.048, 0.040, segments=18)
    m.cylinder("chrome", "chrome", (h - 0.042, 0.0, 0.0), (1, 0, 0), 0.026, 0.010, segments=18)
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
        "asset": {"version": "2.0", "generator": "tools/make-amg-gt.py"},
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
    wheel_fl = build_wheel(WHEEL_HALF_FRONT)
    wheel_fr = wheel_fl.mirrored_x()
    wheel_bl = build_wheel(WHEEL_HALF_REAR)
    wheel_br = wheel_bl.mirrored_x()
    nodes = [
        ("body", (0.0, BODY_Y, 0.0), body),
        ("wheel-back-left", (WHEEL_X_REAR, WHEEL_Y, WHEEL_Z_REAR), wheel_bl),
        ("wheel-back-right", (-WHEEL_X_REAR, WHEEL_Y, WHEEL_Z_REAR), wheel_br),
        ("wheel-front-left", (WHEEL_X_FRONT, WHEEL_Y, WHEEL_Z_FRONT), wheel_fl),
        ("wheel-front-right", (-WHEEL_X_FRONT, WHEEL_Y, WHEEL_Z_FRONT), wheel_fr),
    ]
    data = build_glb(nodes)
    with open(OUT, "wb") as f:
        f.write(data)
    tri_count = sum(len(t) for t in body.tris.values())
    for side in (1, -1):
        centre, _, _ = roundel_frame(side)
        print("roundel side %+d centre (%.3f, %.3f, %.3f)" % (side, centre[0], centre[1], centre[2]))
    print("wrote %s (%d bytes, %d body triangles)" % (OUT, len(data), tri_count))


if __name__ == "__main__":
    main()
