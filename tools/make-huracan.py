"""
Generates models/vehicle-huracan.glb: a stylised Lamborghini Huracan STO wedge supercar (Giallo Yellow).
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import car_builder as cb

OUT = os.path.normpath(os.path.join(HERE, "..", "models", "vehicle-huracan.glb"))

WHEEL_R = 0.282
WHEEL_Y = 0.282
WHEEL_Z_FRONT = 0.92
WHEEL_Z_REAR = -0.86
WHEEL_X_FRONT = 0.715
WHEEL_X_REAR = 0.74
WHEEL_HALF_FRONT = 0.120
WHEEL_HALF_REAR = 0.138

ARCH_HOLE_R = WHEEL_R + 0.042
ARCH_CUT_R = WHEEL_R + 0.030
FLARE_R = ARCH_HOLE_R + 0.040

MATERIALS = [
    ("paint", (0.96, 0.74, 0.04, 1.0), 0.18, 0.25, None),               # Giallo Orion Yellow
    ("carbon", (0.016, 0.018, 0.022, 1.0), 0.06, 0.42, None),           # stealth matte carbon aero
    ("trim", (0.010, 0.012, 0.016, 1.0), 0.0, 0.56, None),              # black hexagonal grilles & intakes
    ("glass", (0.018, 0.026, 0.042, 1.0), 0.25, 0.06, None),            # sleek tinted wedge canopy
    ("chrome", (0.86, 0.88, 0.92, 1.0), 0.85, 0.18, None),              # high-mount exhaust tips
    ("gunmetal", (0.24, 0.26, 0.29, 1.0), 0.72, 0.26, None),            # rim highlight
    ("decal_white", (0.96, 0.96, 0.95, 1.0), 0.0, 0.42, None),          # race number roundel
    ("light_head", (0.98, 0.99, 1.0, 1.0), 0.0, 0.08, (1.0, 1.0, 1.0)), # sharp Y-LED headlights
    ("light_tail", (0.98, 0.04, 0.03, 1.0), 0.0, 0.16, (1.0, 0.06, 0.02)), # sharp Y-LED taillights
    ("tyre", (0.024, 0.026, 0.030, 1.0), 0.0, 0.90, None),
    ("rim", (0.026, 0.028, 0.034, 1.0), 0.35, 0.32, None),
    ("brake", (0.36, 0.38, 0.42, 1.0), 0.78, 0.36, None),
]

# Dramatic sharp Italian cab-forward wedge: ultra-low pointed nose, raked windscreen starting at +0.62,
# super-low roofline (0.935), broad flat mid-engine rear deck and sharp geometric facets!
#   z, yb, wl, belt_y, belt_w, sh_w, top_y, roof_w
KEYS = [
    (1.58,  0.130, 0.46, 0.34, 0.49, 0.42, 0.370, 0.36),  # sharp low wedge nose tip
    (1.48,  0.118, 0.64, 0.42, 0.67, 0.59, 0.465, 0.52),  # angular nose corners
    (1.30,  0.115, 0.74, 0.52, 0.78, 0.70, 0.558, 0.62),  # low wedge hood
    (1.06,  0.118, 0.74, 0.585, 0.822, 0.745, 0.618, 0.66),
    (0.92,  0.118, 0.73, 0.605, 0.830, 0.755, 0.635, 0.665), # front axle
    (0.62,  0.118, 0.73, 0.615, 0.818, 0.730, 0.655, 0.630), # cab-forward cowl!
    (0.32,  0.118, 0.735, 0.628, 0.818, 0.715, 0.810, 0.535),# steep raked windscreen
    (0.02,  0.118, 0.740, 0.642, 0.830, 0.715, 0.935, 0.455),# ultra-low supercar roof peak
    (-0.32, 0.118, 0.750, 0.662, 0.852, 0.735, 0.932, 0.450),# cabin rear / roof snorkel
    (-0.62, 0.118, 0.755, 0.682, 0.870, 0.755, 0.835, 0.500),# flying buttress engine deck
    (-0.88, 0.118, 0.755, 0.692, 0.875, 0.765, 0.765, 0.555),# rear axle / wide mid-engine deck
    (-1.16, 0.128, 0.750, 0.688, 0.850, 0.745, 0.728, 0.585),# engine louvre deck
    (-1.38, 0.155, 0.710, 0.672, 0.790, 0.700, 0.702, 0.585),# crisp angular tail
    (-1.46, 0.185, 0.650, 0.648, 0.715, 0.640, 0.672, 0.545),# rear fascia bevel
]

Z_COWL = 0.62
Z_ROOF_FRONT = 0.02
Z_ROOF_REAR = -0.32
Z_ENGINE_END = -1.32


def side_x(y, yb, wl, belt, wbt):
    t = min(max((y - yb) / max(belt - yb, 1e-4), 0.0), 1.0)
    # Crisper faceted wedge side
    return wl + (wbt - wl) * (t ** 0.78) + math.sin(t * math.pi) * 0.012


def greenhouse_pt(z, v):
    _, yb, wl, belt, wbt, wsh, top, wt = cb.key_at(KEYS, z)
    y_sh = min(belt + 0.022, top - 0.018)
    x_sh = min(wsh, wbt - 0.032)
    y_wb = min(y_sh + 0.012, top - 0.015)
    y_wt = max(top - 0.028, y_wb + 0.004)
    x_wb = x_sh - 0.012
    x_wt = min(wt + 0.016, x_wb - 0.006)
    return (cb.lerp(x_wb, x_wt, v) + math.sin(v * math.pi) * 0.006, cb.lerp(y_wb, y_wt, v))


def profile(z):
    _, yb, wl, belt, wbt, wsh, top, wt = cb.key_at(KEYS, z)
    rows = [
        (0.0, yb, "under"),
        (wl - 0.08, yb, "under"),
        (wl - 0.008, yb + 0.030, "sill"),
    ]
    y_low = yb + 0.095
    rows.append((side_x(y_low, yb, wl, belt, wbt), y_low, "lower"))
    rows.append((side_x(cb.lerp(y_low, belt, 0.48), yb, wl, belt, wbt), cb.lerp(y_low, belt, 0.48), "door_lo"))
    rows.append((side_x(cb.lerp(y_low, belt, 0.82), yb, wl, belt, wbt), cb.lerp(y_low, belt, 0.82), "door_hi"))
    rows.append((wbt, belt, "shoulder"))
    y_sh = min(belt + 0.022, top - 0.018)
    x_sh = min(wsh, wbt - 0.032)
    rows.append((cb.lerp(wbt, x_sh, 0.45) + 0.008, cb.lerp(belt, y_sh, 0.55), "shoulder_roll"))
    rows.append((x_sh, y_sh, "haunch"))
    for k, v in enumerate((0.0, 0.35, 0.70, 1.0)):
        gx, gy = greenhouse_pt(z, v)
        rows.append((gx, gy, "greenhouse" if k < 3 else "rail"))
    rows.append((wt, top - 0.008, "roofedge"))
    inner = max(wt - 0.068, 0.05)
    mid_top = inner * 0.56
    rows.append((inner, top + 0.008, "top_outer"))
    rows.append((mid_top, top + 0.014, "top_mid"))
    rows.append((0.0, top + 0.016, "end"))
    return rows


def face_mat(label, zm, x_abs):
    if label in ("under", "sill"):
        return "carbon"
    if label in ("top_outer", "top_mid"):
        if Z_ROOF_FRONT + 0.012 < zm < Z_COWL - 0.012:
            return "glass"
        if Z_ROOF_REAR + 0.010 <= zm <= Z_ROOF_FRONT + 0.012:
            return "paint"
        # Jet-black mid-engine bay louvre cover behind the cabin!
        if Z_ENGINE_END < zm < Z_ROOF_REAR + 0.010 and label == "top_mid":
            return "carbon"
    return "paint"


ROUNDEL_Y = 0.465
ROUNDEL_Z = 0.16


def roundel_centre(side):
    _, yb, wl, belt, wbt, _, _, _ = cb.key_at(KEYS, ROUNDEL_Z)
    x = side_x(ROUNDEL_Y, yb, wl, belt, wbt)
    return (side * (x + 0.010), ROUNDEL_Y, ROUNDEL_Z)


def build_details(m):
    zf = KEYS[0][0]
    zr = KEYS[-1][0]

    # Razor-sharp angular front carbon splitter & stealth hexagonal nose intakes
    sp_lo = [
        (-0.74, 0.092, 1.30), (0.74, 0.092, 1.30),
        (0.66, 0.092, 1.54), (0.38, 0.092, 1.65),
        (-0.38, 0.092, 1.65), (-0.66, 0.092, 1.54),
    ]
    m.prism("carbon", sp_lo, [(x, 0.122, z) for (x, _, z) in sp_lo])
    # Wide stealth hexagonal front intake mouth + central splitter pylon
    m.poly("trim", [(-0.46, 0.140, zf + 0.004), (0.46, 0.140, zf + 0.004),
                    (0.40, 0.305, zf + 0.004), (-0.40, 0.305, zf + 0.004)], (0, 0, 1))
    for side in (1, -1):
        # Twin angled nose air-curtain dividers (classic Huracan nose fangs)
        fx = side * 0.19
        m.box("paint", (fx - 0.022, 0.130, zf - 0.01), (fx + 0.022, 0.315, zf + 0.018))
        # Outer intake winglet
        x0, x1 = sorted([side * 0.71, side * 0.76])
        m.box("carbon", (x0, 0.092, 1.31), (x1, 0.220, 1.49))

    # Sharp angular Lamborghini Y-signature LED headlights wrapping the wedge nose!
    def hl_pt(side, z, frac_y, lift):
        _, _, _, belt, wbt, wsh, top, _ = cb.key_at(KEYS, z)
        x = cb.lerp(wbt, wsh - 0.02, frac_y)
        y = cb.lerp(belt - 0.025, top + 0.006, frac_y)
        n = cb.norm((side * 0.42, 0.62, 0.66))
        return cb.add((side * x, y, z), cb.scale(n, lift)), n

    for side in (1, -1):
        z_steps = [1.52, 1.42, 1.31, 1.18]
        lo_in, hi_in, lo_out, hi_out, ns = [], [], [], [], []
        for idx, z in enumerate(z_steps):
            t = idx / 3.0
            f0 = cb.lerp(0.18, 0.56, t)
            f1 = cb.lerp(0.76, 0.94, t)
            if idx == 0:
                f0, f1 = 0.25, 0.62
            p0i, n0 = hl_pt(side, z, f0, -0.015)
            p1i, n1 = hl_pt(side, z, f1, -0.015)
            p0o, _ = hl_pt(side, z, f0, 0.018)
            p1o, _ = hl_pt(side, z, f1, 0.018)
            lo_in.append(p0i); hi_in.append(p1i)
            lo_out.append(p0o); hi_out.append(p1o)
            ns.append(cb.norm(cb.add(n0, n1)))
        for i in range(3):
            m.prism("trim", [lo_in[i], hi_in[i], hi_out[i], lo_out[i]],
                    [lo_in[i + 1], hi_in[i + 1], hi_out[i + 1], lo_out[i + 1]])
            n_off = cb.scale(ns[i], 0.006)
            m.poly("light_head", [
                cb.add(cb.lerp_pt(lo_out[i], hi_out[i], 0.20), n_off),
                cb.add(cb.lerp_pt(lo_out[i + 1], hi_out[i + 1], 0.20), n_off),
                cb.add(cb.lerp_pt(lo_out[i + 1], hi_out[i + 1], 0.45), n_off),
                cb.add(cb.lerp_pt(lo_out[i], hi_out[i], 0.45), n_off),
            ], ns[i])
        # Second angled branch of the Y-LED signature
        n_off = cb.scale(ns[0], 0.007)
        m.poly("light_head", [
            cb.add(cb.lerp_pt(lo_out[0], hi_out[0], 0.48), n_off),
            cb.add(cb.lerp_pt(lo_out[1], hi_out[1], 0.56), n_off),
            cb.add(cb.lerp_pt(lo_out[1], hi_out[1], 0.84), n_off),
            cb.add(cb.lerp_pt(lo_out[0], hi_out[0], 0.78), n_off),
        ], ns[0])

    # Signature Huracan STO roof snorkel scoop + central shark fin + slatted engine bay louvres!
    sn_l = [(-0.095, 0.930, -0.22), (-0.095, 0.998, -0.34), (-0.095, 0.960, -0.58), (-0.095, 0.840, -0.62)]
    m.prism("carbon", sn_l, [(0.095, y, z) for (_, y, z) in sn_l])
    m.poly("trim", [(-0.075, 0.945, -0.215), (0.075, 0.945, -0.215),
                    (0.075, 0.985, -0.215), (-0.075, 0.985, -0.215)], (0, 0, 1))
    # Central STO shark fin running down the spine of the engine bay
    fin_l = [(-0.015, 0.86, -0.52), (-0.015, 0.955, -0.54), (-0.015, 0.845, -1.26), (-0.015, 0.72, -1.26)]
    m.prism("carbon", fin_l, [(0.015, y, z) for (_, y, z) in fin_l])
    # Slatted matte carbon engine louvres flanking the shark fin
    for k in range(5):
        zk = cb.lerp(-0.56, -1.20, k / 4.0)
        _, _, _, _, _, _, top_k, wt_k = cb.key_at(KEYS, zk)
        w_louvre = wt_k * 0.62
        m.box("trim", (-w_louvre, top_k + 0.008, zk - 0.025), (w_louvre, top_k + 0.032, zk + 0.025))

    # Huge geometric side intakes ahead of rear wheels + sharp carbon side skirts + stealth mirrors
    for side in (1, -1):
        x0, x1 = sorted([side * 0.58, side * 0.83])
        m.box("carbon", (x0, 0.095, -0.49), (x1, 0.148, 0.55))
        # Large dramatic angular mid-engine side scoop!
        z_f, z_b = -0.14, -0.52
        _, yb_f, wl_f, bt_f, wbt_f, _, _, _ = cb.key_at(KEYS, z_f)
        _, yb_b, wl_b, bt_b, wbt_b, _, _, _ = cb.key_at(KEYS, z_b)
        xf = side_x(0.40, yb_f, wl_f, bt_f, wbt_f)
        xb = side_x(0.40, yb_b, wl_b, bt_b, wbt_b)
        m.poly("trim", [
            (side * (xf + 0.012), 0.19, z_f),
            (side * (xb + 0.012), 0.17, z_b),
            (side * (xb + 0.012), 0.60, z_b),
            (side * (xf + 0.012), 0.52, z_f),
        ], (side, 0, 0))
        # Angled yellow/carbon intake blade bisecting the side scoop
        m.box("carbon", (min(side * 0.75, side * (xb + 0.03)), 0.36, z_b + 0.02),
              (max(side * 0.75, side * (xb + 0.03)), 0.39, z_f - 0.02))
        # Angular mirrors
        xs0, xs1 = sorted([side * 0.68, side * 0.77])
        m.box("carbon", (xs0, 0.635, 0.44), (xs1, 0.665, 0.49))
        m_in = [(side * 0.75, 0.652, 0.49), (side * 0.75, 0.652, 0.39),
                (side * 0.75, 0.715, 0.39), (side * 0.75, 0.710, 0.48)]
        m_out = [(side * 0.89, 0.662, 0.45), (side * 0.89, 0.662, 0.37),
                 (side * 0.89, 0.708, 0.37), (side * 0.89, 0.705, 0.435)]
        m.prism("carbon", m_in, m_out)
        cb.add_roundel(m, roundel_centre(side), radius=0.068, aspect=1.25, side=side)

    # Rear: wide jet-black hexagonal fascia, Y-signature glowing red LED taillights, twin HIGH central exhausts & huge diffuser!
    z_f = zr - 0.004
    m.poly("trim", [(-0.62, 0.36, z_f), (0.62, 0.36, z_f),
                    (0.58, 0.64, z_f), (-0.58, 0.64, z_f)], (0, 0, -1))
    # Angular Y-LED taillights left & right
    for side in (1, -1):
        # Main horizontal red LED blade
        x0, x1 = sorted([side * 0.25, side * 0.56])
        m.box("light_tail", (x0, 0.565, z_f - 0.016), (x1, 0.598, z_f + 0.004))
        # Upper & lower angled Y-forks on the outer corner
        fx0, fx1 = sorted([side * 0.45, side * 0.57])
        m.box("light_tail", (fx0, 0.598, z_f - 0.015), (fx1, 0.622, z_f + 0.004))
        m.box("light_tail", (fx0, 0.538, z_f - 0.015), (fx1, 0.562, z_f + 0.004))

    # Signature Huracan STO HIGH-MOUNTED twin central exhausts!
    for ex in (-0.11, 0.11):
        m.cylinder("chrome", "trim", (ex, 0.465, -1.42), (0, 0, -1), 0.052, 0.095, segments=18)
        m.cylinder("trim", "trim", (ex, 0.465, -1.47), (0, 0, -1), 0.038, 0.052, segments=14)

    # Massive angular carbon rear diffuser
    diff_lo = [(-0.60, 0.100, -1.26), (0.60, 0.100, -1.26), (0.55, 0.118, -1.53), (-0.55, 0.118, -1.53)]
    diff_hi = [(-0.60, 0.295, -1.26), (0.60, 0.295, -1.26), (0.55, 0.345, -1.51), (-0.55, 0.345, -1.51)]
    m.prism("carbon", diff_lo, diff_hi)
    for x in (-0.50, -0.30, -0.10, 0.10, 0.30, 0.50):
        fl = [(x - 0.012, 0.098, -1.32), (x - 0.012, 0.112, -1.55),
              (x - 0.012, 0.340, -1.52), (x - 0.012, 0.345, -1.32)]
        m.prism("carbon", fl, [(x + 0.012, y, z) for (_, y, z) in fl])

    # Angular STO carbon rear wing
    for side in (1, -1):
        px = side * 0.30
        pyl = [(px - side * 0.015, 0.715, -1.16), (px - side * 0.015, 0.695, -1.36),
               (px - side * 0.015, 0.965, -1.46), (px - side * 0.015, 0.965, -1.30)]
        m.prism("carbon", pyl, [(px + side * 0.015, y, z) for (_, y, z) in pyl])
    wing_w = 0.76
    wl = [(-wing_w, 0.942, -1.24), (-wing_w, 0.975, -1.50), (-wing_w, 1.000, -1.50), (-wing_w, 0.966, -1.24)]
    m.prism("carbon", wl, [(wing_w, y, z) for (_, y, z) in wl])
    for side in (1, -1):
        ex0, ex1 = side * wing_w, side * (wing_w + 0.016)
        ep = [(ex0, 0.890, -1.22), (ex0, 0.910, -1.53), (ex0, 1.020, -1.55),
              (ex0, 1.050, -1.42), (ex0, 1.005, -1.21)]
        m.prism("carbon", ep, [(ex1, y, z) for (_, y, z) in ep])


def main():
    m = cb.Mesh(MATERIALS)
    cb.build_lofted_shell(m, KEYS, profile, face_mat, wheel_zs=(WHEEL_Z_FRONT, WHEEL_Z_REAR),
                          wheel_y=WHEEL_Y, arch_cut_r=ARCH_CUT_R,
                          extra_zs=(Z_COWL, Z_ROOF_FRONT, Z_ROOF_REAR, Z_ENGINE_END))
    cb.build_smooth_side_windows(
        m, greenhouse_pt,
        lambda v: (cb.lerp(0.50, -0.02, v), cb.lerp(-0.56, -0.30, v ** 0.75)),
        b_pillar_range=None, arch_dip=0.10,
    )
    cb.build_arches(m, [
        (WHEEL_Z_FRONT, WHEEL_X_FRONT, WHEEL_HALF_FRONT, 0.016),
        (WHEEL_Z_REAR, WHEEL_X_REAR, WHEEL_HALF_REAR, 0.018),
    ], WHEEL_Y, ARCH_HOLE_R, FLARE_R)
    build_details(m)
    body = m.translated((0.0, -cb.BODY_Y, 0.0))

    wheel_fl = cb.build_spoked_wheel(MATERIALS, WHEEL_R, WHEEL_HALF_FRONT, bead_ratio=0.73, spokes=5, twin=True, spoke_width=0.009)
    wheel_bl = cb.build_spoked_wheel(MATERIALS, WHEEL_R, WHEEL_HALF_REAR, bead_ratio=0.73, spokes=5, twin=True, spoke_width=0.009)
    nodes = [
        ("body", (0.0, cb.BODY_Y, 0.0), body),
        ("wheel-back-left", (WHEEL_X_REAR, WHEEL_Y, WHEEL_Z_REAR), wheel_bl),
        ("wheel-back-right", (-WHEEL_X_REAR, WHEEL_Y, WHEEL_Z_REAR), wheel_bl.mirrored_x()),
        ("wheel-front-left", (WHEEL_X_FRONT, WHEEL_Y, WHEEL_Z_FRONT), wheel_fl),
        ("wheel-front-right", (-WHEEL_X_FRONT, WHEEL_Y, WHEEL_Z_FRONT), wheel_fl.mirrored_x()),
    ]
    size = cb.write_glb(OUT, MATERIALS, nodes, "tools/make-huracan.py", crease_deg=30.0)
    c = roundel_centre(1)
    print("Huracan roundel (%.3f, %.3f, %.3f) | wrote %s (%d bytes)" % (c[0], c[1], c[2], OUT, size))


if __name__ == "__main__":
    main()
