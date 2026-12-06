"""
Generates models/vehicle-911-gt3.glb: a stylised Porsche 911 GT3 RS (Acid Green + Weissach carbon).
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import car_builder as cb

OUT = os.path.normpath(os.path.join(HERE, "..", "models", "vehicle-911-gt3.glb"))

WHEEL_R = 0.288
WHEEL_Y = 0.288
WHEEL_Z_FRONT = 0.90
WHEEL_Z_REAR = -0.84
WHEEL_X_FRONT = 0.705
WHEEL_X_REAR = 0.735
WHEEL_HALF_FRONT = 0.118
WHEEL_HALF_REAR = 0.136

ARCH_HOLE_R = WHEEL_R + 0.044
ARCH_CUT_R = WHEEL_R + 0.032
FLARE_R = ARCH_HOLE_R + 0.044

MATERIALS = [
    ("paint", (0.24, 0.76, 0.14, 1.0), 0.12, 0.26, None),               # Acid / Lizard Green
    ("carbon", (0.018, 0.020, 0.024, 1.0), 0.06, 0.40, None),           # Weissach carbon hood/roof/wing
    ("trim", (0.012, 0.014, 0.018, 1.0), 0.0, 0.56, None),              # matte black vents, grilles, liners
    ("glass", (0.018, 0.028, 0.045, 1.0), 0.25, 0.06, None),            # dark tinted Porsche glass
    ("chrome", (0.90, 0.92, 0.95, 1.0), 0.85, 0.18, None),              # center exhaust tips
    ("gunmetal", (0.22, 0.24, 0.27, 1.0), 0.70, 0.28, None),            # rim lip
    ("decal_white", (0.96, 0.96, 0.95, 1.0), 0.0, 0.42, None),          # race number roundel
    ("accent_red", (0.88, 0.08, 0.06, 1.0), 0.2, 0.32, None),           # center-lock nut
    ("light_head", (0.97, 0.99, 1.0, 1.0), 0.0, 0.08, (1.0, 1.0, 1.0)), # oval Porsche LED headlamps
    ("light_tail", (0.98, 0.04, 0.03, 1.0), 0.0, 0.16, (1.0, 0.06, 0.02)), # full-width LED light bar
    ("tyre", (0.024, 0.026, 0.030, 1.0), 0.0, 0.90, None),
    ("rim", (0.028, 0.030, 0.036, 1.0), 0.35, 0.32, None),
    ("brake", (0.36, 0.38, 0.42, 1.0), 0.78, 0.36, None),
]

# Classic 911 silhouette: low rounded nose, proud front fender crests, continuous teardrop roofline
# sweeping smoothly all the way to the wide muscular rear hips!
#   z, yb, wl, belt_y, belt_w, sh_w, top_y, roof_w
KEYS = [
    (1.52,  0.145, 0.50, 0.38, 0.53, 0.47, 0.415, 0.41),
    (1.44,  0.125, 0.65, 0.47, 0.69, 0.62, 0.510, 0.54),
    (1.28,  0.120, 0.73, 0.57, 0.78, 0.71, 0.605, 0.63),
    (1.06,  0.122, 0.73, 0.635, 0.815, 0.745, 0.660, 0.665),
    (0.90,  0.122, 0.72, 0.648, 0.822, 0.750, 0.676, 0.670),  # front axle
    (0.66,  0.122, 0.71, 0.640, 0.798, 0.725, 0.680, 0.645),
    (0.46,  0.122, 0.71, 0.638, 0.788, 0.705, 0.690, 0.620),  # cowl (further forward than AMG GT!)
    (0.24,  0.122, 0.71, 0.645, 0.792, 0.695, 0.855, 0.535),  # windscreen mid
    (0.02,  0.122, 0.715, 0.655, 0.805, 0.695, 1.005, 0.455), # roof header
    (-0.22, 0.122, 0.720, 0.672, 0.828, 0.710, 1.032, 0.445), # classic arched 911 roof dome
    (-0.48, 0.122, 0.730, 0.695, 0.855, 0.735, 0.990, 0.450), # sweeping teardrop roof down
    (-0.76, 0.122, 0.740, 0.712, 0.875, 0.758, 0.895, 0.495), # iconic wide 911 rear hips!
    (-0.98, 0.126, 0.735, 0.705, 0.862, 0.750, 0.802, 0.540), # rear engine deck slope
    (-1.18, 0.138, 0.720, 0.682, 0.818, 0.715, 0.728, 0.565), # rear deck
    (-1.33, 0.158, 0.675, 0.652, 0.748, 0.658, 0.682, 0.545), # rounded 911 tail corner
    (-1.42, 0.195, 0.585, 0.615, 0.645, 0.575, 0.645, 0.490), # tail face
]

Z_COWL = 0.46
Z_ROOF_FRONT = 0.02
Z_ROOF_REAR = -0.48
Z_GLASS_REAR = -1.04


def side_x(y, yb, wl, belt, wbt):
    t = min(max((y - yb) / max(belt - yb, 1e-4), 0.0), 1.0)
    return wl + (wbt - wl) * (t ** 0.70) + math.sin(t * math.pi) * 0.018


def top_y_at(x, inner, top, z):
    u = min(abs(x) / max(inner, 1e-4), 1.0)
    # Classic 911: front fenders sit slightly proud while the center frunk dips smoothly between them!
    if z > Z_COWL:
        frunk_fade = cb.smoothstep((z - Z_COWL) / 0.18) * cb.smoothstep((1.44 - z) / 0.20)
        fender_crest = 0.024 * (u ** 2.2) * frunk_fade
        return top + 0.014 * (1.0 - u * u) + fender_crest
    return top + 0.026 * (1.0 - u * u)


def greenhouse_pt(z, v):
    _, yb, wl, belt, wbt, wsh, top, wt = cb.key_at(KEYS, z)
    y_sh = min(belt + 0.028, top - 0.020)
    x_sh = min(wsh, wbt - 0.032)
    y_wb = min(y_sh + 0.014, top - 0.018)
    y_wt = max(top - 0.032, y_wb + 0.004)
    x_wb = x_sh - 0.014
    x_wt = min(wt + 0.018, x_wb - 0.006)
    bow = math.sin(v * math.pi) * 0.014
    return (cb.lerp(x_wb, x_wt, v) + bow, cb.lerp(y_wb, y_wt, v))


def profile(z):
    _, yb, wl, belt, wbt, wsh, top, wt = cb.key_at(KEYS, z)
    rows = [
        (0.0, yb, "under"),
        (wl - 0.08, yb, "under"),
        (wl - 0.008, yb + 0.032, "sill"),
    ]
    y_low = yb + 0.095
    rows.append((side_x(y_low, yb, wl, belt, wbt), y_low, "lower"))
    rows.append((side_x(cb.lerp(y_low, belt, 0.45), yb, wl, belt, wbt), cb.lerp(y_low, belt, 0.45), "door_lo"))
    rows.append((side_x(cb.lerp(y_low, belt, 0.80), yb, wl, belt, wbt), cb.lerp(y_low, belt, 0.80), "door_hi"))
    rows.append((wbt, belt, "shoulder"))
    y_sh = min(belt + 0.028, top - 0.020)
    x_sh = min(wsh, wbt - 0.032)
    rows.append((cb.lerp(wbt, x_sh, 0.42) + 0.012, cb.lerp(belt, y_sh, 0.55), "shoulder_roll"))
    rows.append((x_sh, y_sh, "haunch"))
    for k, v in enumerate((0.0, 0.35, 0.70, 1.0)):
        gx, gy = greenhouse_pt(z, v)
        rows.append((gx, gy, "greenhouse" if k < 3 else "rail"))
    rows.append((wt, top - 0.010, "roofedge"))
    inner = max(wt - 0.062, 0.05)
    mid_top = inner * 0.56
    rows.append((inner, top_y_at(inner, inner, top, z), "top_outer"))
    rows.append((mid_top, top_y_at(mid_top, inner, top, z), "top_mid"))
    rows.append((0.0, top_y_at(0.0, inner, top, z), "end"))
    return rows


def face_mat(label, zm, x_abs):
    if label in ("under", "sill"):
        return "carbon"
    if label in ("top_outer", "top_mid"):
        # Exposed Weissach carbon center bonnet panel
        if label == "top_mid" and Z_COWL + 0.06 < zm < 1.32:
            return "carbon"
        if Z_ROOF_FRONT + 0.012 < zm < Z_COWL - 0.012:
            return "glass"
        if Z_ROOF_REAR + 0.010 <= zm <= Z_ROOF_FRONT + 0.012:
            return "carbon"
        if Z_GLASS_REAR + 0.02 < zm < Z_ROOF_REAR + 0.010:
            return "glass"
        # Slatted dark engine deck grille behind rear window
        if -1.28 < zm <= Z_GLASS_REAR + 0.02 and label == "top_mid":
            return "trim"
    return "paint"


ROUNDEL_Y = 0.495
ROUNDEL_Z = 0.14


def roundel_centre(side):
    _, yb, wl, belt, wbt, _, _, _ = cb.key_at(KEYS, ROUNDEL_Z)
    x = side_x(ROUNDEL_Y, yb, wl, belt, wbt)
    return (side * (x + 0.010), ROUNDEL_Y, ROUNDEL_Z)


def build_details(m):
    zf = KEYS[0][0]
    zr = KEYS[-1][0]

    # Front carbon splitter & wide 3-part GT3 RS bumper intakes
    sp_lo = [
        (-0.72, 0.095, 1.28), (0.72, 0.095, 1.28),
        (0.65, 0.095, 1.50), (0.44, 0.095, 1.59),
        (-0.44, 0.095, 1.59), (-0.65, 0.095, 1.50),
    ]
    m.prism("carbon", sp_lo, [(x, 0.128, z) for (x, _, z) in sp_lo])
    for side in (1, -1):
        x0, x1 = sorted([side * 0.70, side * 0.745])
        m.box("carbon", (x0, 0.095, 1.28), (x1, 0.215, 1.46))

    # Wide black front radiator mouth + flush flanking brake ducts
    m.poly("trim", [(-0.45, 0.155, zf + 0.005), (0.45, 0.155, zf + 0.005),
                    (0.41, 0.335, zf + 0.005), (-0.41, 0.335, zf + 0.005)], (0, 0, 1))
    m.box("carbon", (-0.44, 0.235, zf - 0.005), (0.44, 0.258, zf + 0.015))
    for side in (1, -1):
        n_d = cb.norm((side * 0.52, 0.0, 0.85))
        m.poly("trim", [
            (side * 0.47, 0.165, 1.505),
            (side * 0.64, 0.165, 1.445),
            (side * 0.63, 0.305, 1.445),
            (side * 0.47, 0.300, 1.505),
        ], n_d)

    # Iconic tilted oval Porsche frog-eye headlights nestled proudly in the raised front fenders!
    for side in (1, -1):
        hz = 1.29
        _, _, _, belt, wbt, wsh, top, _ = cb.key_at(KEYS, hz)
        hx = side * (wsh - 0.04)
        hy = top - 0.010
        axis = cb.norm((side * 0.24, 0.72, 0.65))
        # Dark oval/round recessed housing + bright white glowing LED lens
        m.cylinder("trim", "trim", cb.sub((hx, hy, hz), cb.scale(axis, 0.035)), axis, 0.105, 0.058, segments=22)
        m.cylinder("light_head", "light_head", cb.sub((hx, hy, hz), cb.scale(axis, 0.015)), axis, 0.084, 0.044, segments=22)

    # Raised GT3 RS black carbon front fender aero louvres
    for side in (1, -1):
        px0, px1 = sorted([side * 0.56, side * 0.73])
        m.box("carbon", (px0, 0.650, 0.74), (px1, 0.680, 1.04))
        for k in range(5):
            zk = cb.lerp(1.00, 0.78, k / 4.0)
            bl = [(px0 + 0.01, 0.676, zk + 0.018), (px1 - 0.01, 0.668, zk + 0.018),
                  (px1 - 0.01, 0.668, zk - 0.008), (px0 + 0.01, 0.676, zk - 0.008)]
            m.prism("carbon", bl, [(x, y + 0.030, z - 0.015) for (x, y, z) in bl])

    # Side skirts, behind-front-wheel aero blades & deep rear-quarter GT3 RS side intakes!
    for side in (1, -1):
        x0, x1 = sorted([side * 0.58, side * 0.80])
        m.box("carbon", (x0, 0.098, -0.47), (x1, 0.145, 0.53))
        # Vertical aero blade behind front arch (signature 992 GT3 RS side winglet!)
        bx0, bx1 = sorted([side * 0.75, side * 0.82])
        m.box("carbon", (bx0, 0.145, 0.42), (bx1, 0.495, 0.49))
        # Deep rear-quarter side air intake ahead of rear wheel!
        z_f, z_b = -0.26, -0.52
        _, yb_f, wl_f, bt_f, wbt_f, _, _, _ = cb.key_at(KEYS, z_f)
        _, yb_b, wl_b, bt_b, wbt_b, _, _, _ = cb.key_at(KEYS, z_b)
        xf = side_x(0.38, yb_f, wl_f, bt_f, wbt_f)
        xb = side_x(0.38, yb_b, wl_b, bt_b, wbt_b)
        m.poly("trim", [
            (side * (xf + 0.012), 0.24, z_f),
            (side * (xb + 0.012), 0.22, z_b),
            (side * (xb + 0.012), 0.52, z_b),
            (side * (xf + 0.012), 0.48, z_f),
        ], (side, 0, 0))
        # Swept black mirrors
        xs0, xs1 = sorted([side * 0.67, side * 0.76])
        m.box("carbon", (xs0, 0.655, 0.34), (xs1, 0.684, 0.39))
        m_in = [(side * 0.74, 0.672, 0.39), (side * 0.74, 0.672, 0.30),
                (side * 0.74, 0.738, 0.30), (side * 0.74, 0.734, 0.38)]
        m_out = [(side * 0.875, 0.682, 0.355), (side * 0.875, 0.682, 0.285),
                 (side * 0.875, 0.732, 0.285), (side * 0.875, 0.728, 0.340)]
        m.prism("carbon", m_in, m_out)
        # Door race-number roundel
        cb.add_roundel(m, roundel_centre(side), radius=0.070, aspect=1.25, side=side)

    # Rear: iconic full-width glowing red Porsche LED light bar, 6-fin diffuser & dual CENTER exhausts!
    z_f = zr - 0.004
    m.poly("trim", [(-0.56, 0.495, z_f), (0.56, 0.495, z_f),
                    (0.54, 0.595, z_f), (-0.54, 0.595, z_f)], (0, 0, -1))
    # Continuous crisp full-width glowing red LED light bar across the whole tail!
    m.box("light_tail", (-0.54, 0.532, z_f - 0.014), (0.54, 0.566, z_f + 0.005))
    # Rear bumper lower mesh vents
    m.poly("trim", [(-0.54, 0.335, z_f), (0.54, 0.335, z_f),
                    (0.55, 0.475, z_f), (-0.55, 0.475, z_f)], (0, 0, -1))
    # Rear carbon diffuser with vertical strakes
    diff_lo = [(-0.55, 0.11, -1.24), (0.55, 0.11, -1.24), (0.50, 0.13, -1.48), (-0.50, 0.13, -1.48)]
    diff_hi = [(-0.55, 0.28, -1.24), (0.55, 0.28, -1.24), (0.50, 0.32, -1.46), (-0.50, 0.32, -1.46)]
    m.prism("carbon", diff_lo, diff_hi)
    for x in (-0.44, -0.26, 0.26, 0.44):
        fl = [(x - 0.011, 0.108, -1.30), (x - 0.011, 0.120, -1.50),
              (x - 0.011, 0.315, -1.47), (x - 0.011, 0.320, -1.30)]
        m.prism("carbon", fl, [(x + 0.011, y, z) for (_, y, z) in fl])
    # Signature Porsche GT3 dual CENTER exhaust pipes!
    for ex in (-0.075, 0.075):
        m.cylinder("chrome", "trim", (ex, 0.215, -1.42), (0, 0, -1), 0.044, 0.095, segments=18)
        m.cylinder("trim", "trim", (ex, 0.215, -1.47), (0, 0, -1), 0.032, 0.050, segments=14)

    # Towering 992 GT3 RS swan-neck rear wing (taller than the roof!)
    for side in (1, -1):
        px = side * 0.28
        pyl = [(px - side * 0.014, 0.725, -1.04), (px - side * 0.014, 0.700, -1.24),
               (px - side * 0.014, 1.075, -1.38), (px - side * 0.014, 1.090, -1.22)]
        m.prism("carbon", pyl, [(px + side * 0.014, y, z) for (_, y, z) in pyl])
    wing_w = 0.76
    wl = [(-wing_w, 1.035, -1.16), (-wing_w, 1.072, -1.46), (-wing_w, 1.100, -1.46), (-wing_w, 1.062, -1.16)]
    m.prism("carbon", wl, [(wing_w, y, z) for (_, y, z) in wl])
    for side in (1, -1):
        ex0, ex1 = side * wing_w, side * (wing_w + 0.016)
        ep = [(ex0, 0.965, -1.14), (ex0, 0.985, -1.49), (ex0, 1.125, -1.51),
              (ex0, 1.155, -1.39), (ex0, 1.105, -1.13)]
        m.prism("carbon", ep, [(ex1, y, z) for (_, y, z) in ep])


def main():
    m = cb.Mesh(MATERIALS)
    cb.build_lofted_shell(m, KEYS, profile, face_mat, wheel_zs=(WHEEL_Z_FRONT, WHEEL_Z_REAR),
                          wheel_y=WHEEL_Y, arch_cut_r=ARCH_CUT_R,
                          extra_zs=(Z_COWL, Z_ROOF_FRONT, Z_ROOF_REAR, Z_GLASS_REAR))
    cb.build_smooth_side_windows(
        m, greenhouse_pt,
        lambda v: (cb.lerp(0.36, -0.02, v), cb.lerp(-0.92, -0.48, v ** 0.72)),
        b_pillar_range=(0.56, 0.62), arch_dip=0.18,
    )
    cb.build_arches(m, [
        (WHEEL_Z_FRONT, WHEEL_X_FRONT, WHEEL_HALF_FRONT, 0.016),
        (WHEEL_Z_REAR, WHEEL_X_REAR, WHEEL_HALF_REAR, 0.018),
    ], WHEEL_Y, ARCH_HOLE_R, FLARE_R)
    build_details(m)
    body = m.translated((0.0, -cb.BODY_Y, 0.0))

    wheel_fl = cb.build_spoked_wheel(MATERIALS, WHEEL_R, WHEEL_HALF_FRONT, bead_ratio=0.72, spokes=5, twin=True, hub_mat="accent_red")
    wheel_bl = cb.build_spoked_wheel(MATERIALS, WHEEL_R, WHEEL_HALF_REAR, bead_ratio=0.72, spokes=5, twin=True, hub_mat="accent_red")
    nodes = [
        ("body", (0.0, cb.BODY_Y, 0.0), body),
        ("wheel-back-left", (WHEEL_X_REAR, WHEEL_Y, WHEEL_Z_REAR), wheel_bl),
        ("wheel-back-right", (-WHEEL_X_REAR, WHEEL_Y, WHEEL_Z_REAR), wheel_bl.mirrored_x()),
        ("wheel-front-left", (WHEEL_X_FRONT, WHEEL_Y, WHEEL_Z_FRONT), wheel_fl),
        ("wheel-front-right", (-WHEEL_X_FRONT, WHEEL_Y, WHEEL_Z_FRONT), wheel_fl.mirrored_x()),
    ]
    size = cb.write_glb(OUT, MATERIALS, nodes, "tools/make-911-gt3.py")
    c = roundel_centre(1)
    print("911 GT3 roundel (%.3f, %.3f, %.3f) | wrote %s (%d bytes)" % (c[0], c[1], c[2], OUT, size))


if __name__ == "__main__":
    main()
