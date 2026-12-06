"""
Generates models/vehicle-mustang.glb: a stylised 1969 Mustang Boss Fastback muscle car (Grabber Orange).
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import car_builder as cb

OUT = os.path.normpath(os.path.join(HERE, "..", "models", "vehicle-mustang.glb"))

WHEEL_R = 0.298
WHEEL_Y = 0.298
WHEEL_Z_FRONT = 0.90
WHEEL_Z_REAR = -0.84
WHEEL_X_FRONT = 0.70
WHEEL_X_REAR = 0.72
WHEEL_HALF_FRONT = 0.118
WHEEL_HALF_REAR = 0.136

ARCH_HOLE_R = WHEEL_R + 0.044
ARCH_CUT_R = WHEEL_R + 0.032
FLARE_R = ARCH_HOLE_R + 0.040

MATERIALS = [
    ("paint", (0.92, 0.34, 0.04, 1.0), 0.14, 0.26, None),               # Grabber / Burnt Orange
    ("stripe_black", (0.022, 0.022, 0.025, 1.0), 0.0, 0.58, None),      # Boss matte black hood stripe & louvres
    ("trim", (0.014, 0.016, 0.020, 1.0), 0.0, 0.56, None),              # recessed grille, chin spoiler, liners
    ("glass", (0.020, 0.030, 0.046, 1.0), 0.25, 0.06, None),            # tinted muscle fastback glass
    ("chrome", (0.92, 0.94, 0.96, 1.0), 0.88, 0.16, None),              # chrome bumpers, Torq-Thrust rims, exhaust
    ("gunmetal", (0.36, 0.38, 0.42, 1.0), 0.70, 0.28, None),            # rim spokes
    ("decal_white", (0.96, 0.96, 0.95, 1.0), 0.0, 0.42, None),          # race number roundel
    ("light_head", (1.0, 0.96, 0.86, 1.0), 0.0, 0.08, (1.0, 0.94, 0.80)), # warm classic quad round headlamps
    ("light_tail", (0.98, 0.05, 0.03, 1.0), 0.0, 0.18, (1.0, 0.07, 0.03)), # triple vertical Mustang tail bars!
    ("tyre", (0.028, 0.030, 0.034, 1.0), 0.0, 0.90, None),
    ("rim", (0.82, 0.84, 0.88, 1.0), 0.82, 0.22, None),                 # bright alloy 5-spoke muscle rims
    ("brake", (0.34, 0.36, 0.40, 1.0), 0.78, 0.36, None),
]

# Classic 1969 Mustang Fastback: long muscular flat hood, bold upright recessed nose,
# kick-up rear hip, sweeping fastback roofline with black rear window louvres & Kamm tail!
#   z, yb, wl, belt_y, belt_w, sh_w, top_y, roof_w
KEYS = [
    (1.56,  0.175, 0.68, 0.59, 0.74, 0.68, 0.635, 0.62),   # bold muscular nose
    (1.48,  0.155, 0.74, 0.63, 0.79, 0.73, 0.678, 0.67),   # front fender tips
    (1.24,  0.150, 0.74, 0.67, 0.805, 0.745, 0.705, 0.685),
    (0.90,  0.150, 0.73, 0.685, 0.810, 0.750, 0.720, 0.690), # front axle
    (0.36,  0.150, 0.73, 0.690, 0.795, 0.735, 0.738, 0.665), # long-hood cowl!
    (0.08,  0.150, 0.73, 0.695, 0.795, 0.720, 0.945, 0.575), # windscreen
    (-0.10, 0.150, 0.73, 0.700, 0.800, 0.720, 1.068, 0.525), # roof front
    (-0.48, 0.150, 0.735, 0.715, 0.818, 0.740, 1.055, 0.520),# roof rear -> fastback sweep!
    (-0.84, 0.150, 0.740, 0.735, 0.832, 0.755, 0.925, 0.570),# rear hip kick-up + fastback slope
    (-1.20, 0.155, 0.735, 0.725, 0.812, 0.740, 0.785, 0.620),# fastback base
    (-1.42, 0.170, 0.715, 0.705, 0.775, 0.705, 0.755, 0.620),# Kamm tail edge
    (-1.48, 0.200, 0.660, 0.670, 0.710, 0.650, 0.720, 0.575),# rear panel
]

Z_COWL = 0.36
Z_ROOF_FRONT = -0.10
Z_ROOF_REAR = -0.48
Z_FASTBACK_END = -1.24


def side_x(y, yb, wl, belt, wbt):
    t = min(max((y - yb) / max(belt - yb, 1e-4), 0.0), 1.0)
    return wl + (wbt - wl) * (t ** 0.72) + math.sin(t * math.pi) * 0.015


def greenhouse_pt(z, v):
    _, yb, wl, belt, wbt, wsh, top, wt = cb.key_at(KEYS, z)
    y_sh = min(belt + 0.022, top - 0.018)
    x_sh = min(wsh, wbt - 0.028)
    y_wb = min(y_sh + 0.012, top - 0.018)
    y_wt = max(top - 0.030, y_wb + 0.004)
    x_wb = x_sh - 0.012
    x_wt = min(wt + 0.018, x_wb - 0.006)
    return (cb.lerp(x_wb, x_wt, v) + math.sin(v * math.pi) * 0.008, cb.lerp(y_wb, y_wt, v))


def profile(z):
    _, yb, wl, belt, wbt, wsh, top, wt = cb.key_at(KEYS, z)
    rows = [
        (0.0, yb, "under"),
        (wl - 0.08, yb, "under"),
        (wl - 0.008, yb + 0.032, "sill"),
    ]
    y_low = yb + 0.095
    rows.append((side_x(y_low, yb, wl, belt, wbt), y_low, "lower"))
    rows.append((side_x(cb.lerp(y_low, belt, 0.48), yb, wl, belt, wbt), cb.lerp(y_low, belt, 0.48), "door_lo"))
    rows.append((side_x(cb.lerp(y_low, belt, 0.84), yb, wl, belt, wbt), cb.lerp(y_low, belt, 0.84), "door_hi"))
    rows.append((wbt, belt, "shoulder"))
    y_sh = min(belt + 0.022, top - 0.018)
    x_sh = min(wsh, wbt - 0.028)
    rows.append((x_sh, y_sh, "haunch"))
    for k, v in enumerate((0.0, 0.35, 0.70, 1.0)):
        gx, gy = greenhouse_pt(z, v)
        rows.append((gx, gy, "greenhouse" if k < 3 else "rail"))
    rows.append((wt, top - 0.010, "roofedge"))
    inner = max(wt - 0.068, 0.05)
    stripe_w = min(0.24, inner * 0.62)
    rows.append((inner, top + 0.012, "top_outer"))
    rows.append((stripe_w, top + 0.018, "top_stripe"))
    rows.append((0.0, top + 0.022, "end"))
    return rows


def face_mat(label, zm, x_abs):
    if label in ("under", "sill"):
        return "trim"
    if label in ("top_outer", "top_stripe"):
        # Boss 302 matte-black hood center blackout stripe!
        if label == "top_stripe" and Z_COWL + 0.06 < zm < 1.48:
            return "stripe_black"
        if Z_ROOF_FRONT + 0.012 < zm < Z_COWL - 0.012:
            return "glass"
        if Z_FASTBACK_END + 0.03 < zm < Z_ROOF_REAR - 0.012:
            return "glass"
    return "paint"


ROUNDEL_Y = 0.525
ROUNDEL_Z = 0.02


def roundel_centre(side):
    _, yb, wl, belt, wbt, _, _, _ = cb.key_at(KEYS, ROUNDEL_Z)
    x = side_x(ROUNDEL_Y, yb, wl, belt, wbt)
    return (side * (x + 0.010), ROUNDEL_Y, ROUNDEL_Z)


def build_details(m):
    zf = KEYS[0][0]
    zr = KEYS[-1][0]

    # Front: gleaming chrome wrap-around bumper, Boss chin spoiler, recessed black grille & quad round lamps!
    m.box("trim", (-0.68, 0.125, 1.42), (0.68, 0.175, 1.59))  # Boss chin spoiler
    m.box("chrome", (-0.78, 0.255, 1.48), (0.78, 0.345, 1.615)) # chrome front bumper
    m.poly("trim", [(-0.68, 0.385, zf + 0.005), (0.68, 0.385, zf + 0.005),
                    (0.65, 0.565, zf + 0.005), (-0.65, 0.565, zf + 0.005)], (0, 0, 1))
    # Chrome grille corral surround + central horizontal pony bar
    m.box("chrome", (-0.28, 0.468, zf + 0.004), (0.28, 0.486, zf + 0.020))
    m.box("chrome", (-0.055, 0.440, zf + 0.006), (0.055, 0.515, zf + 0.024))
    # Classic quad round headlamps (outer larger + inner slightly smaller)
    for x, r in ((-0.54, 0.068), (-0.37, 0.052), (0.37, 0.052), (0.54, 0.068)):
        m.cylinder("chrome", "light_head", (x, 0.478, zf - 0.004), (0, 0, 1), r, 0.028, segments=18)

    # Raised Boss shaker hood scoop with dark front air intake!
    sc_l = [(-0.18, 0.725, 1.10), (-0.18, 0.735, 0.54), (-0.18, 0.805, 0.58), (-0.18, 0.812, 1.06)]
    m.prism("stripe_black", sc_l, [(0.18, y, z) for (_, y, z) in sc_l])
    m.box("chrome", (-0.155, 0.750, 1.05), (0.155, 0.798, 1.095))
    m.box("trim", (-0.138, 0.758, 1.06), (0.138, 0.790, 1.102))

    # Iconic matte-black slatted REAR FASTBACK WINDOW LOUVRES!
    for k in range(6):
        zk = cb.lerp(-0.56, -1.16, k / 5.0)
        _, _, _, _, _, _, top_k, wt_k = cb.key_at(KEYS, zk)
        w_l = wt_k - 0.075
        louv_l = [(-w_l, top_k + 0.010, zk + 0.032), (-w_l, top_k + 0.042, zk - 0.022),
                  (-w_l, top_k + 0.054, zk - 0.022), (-w_l, top_k + 0.022, zk + 0.032)]
        m.prism("stripe_black", louv_l, [(w_l, y, z) for (_, y, z) in louv_l])

    # Sides: Boss black hockey side stripe, rear quarter scoop, chrome mirrors & door roundels
    for side in (1, -1):
        # Matte-black rocker trim
        x0, x1 = sorted([side * 0.60, side * 0.77])
        m.box("trim", (x0, 0.138, -0.45), (x1, 0.185, 0.51))
        # Classic 1969 Mustang rear-quarter side scoop ahead of rear wheel
        _, yb_q, wl_q, bt_q, wbt_q, _, _, _ = cb.key_at(KEYS, -0.42)
        xq = side_x(0.44, yb_q, wl_q, bt_q, wbt_q)
        m.box("trim", (min(side * 0.74, side * (xq + 0.018)), 0.34, -0.52),
              (max(side * 0.74, side * (xq + 0.018)), 0.54, -0.34))
        # Subtle chrome bullet mirrors
        xs0, xs1 = sorted([side * 0.68, side * 0.76])
        m.box("chrome", (xs0, 0.700, 0.28), (xs1, 0.728, 0.33))
        m.cylinder("chrome", "chrome", (side * 0.80, 0.735, 0.25), (0, 0, 1), 0.042, 0.10, segments=14)
        cb.add_roundel(m, roundel_centre(side), radius=0.070, aspect=1.25, side=side)

    # Rear: matte-black tail panel, ICONIC TRIPLE VERTICAL MUSTANG TAIL-LIGHT BARS, chrome bumper, ducktail & dual exhaust!
    z_f = zr - 0.004
    m.poly("stripe_black", [(-0.66, 0.44, z_f), (0.66, 0.44, z_f),
                            (0.64, 0.64, z_f), (-0.64, 0.64, z_f)], (0, 0, -1))
    # Triple vertical glowing red tail-light bars on each side!
    for side in (1, -1):
        for cx in (0.34, 0.455, 0.57):
            x0, x1 = sorted([side * (cx - 0.032), side * (cx + 0.032)])
            m.box("chrome", (x0 - 0.008, 0.468, z_f - 0.010), (x1 + 0.008, 0.612, z_f + 0.006))
            m.box("light_tail", (x0, 0.476, z_f - 0.018), (x1, 0.604, z_f + 0.002))

    # Central chrome Mustang gas-cap medallion
    m.cylinder("chrome", "chrome", (0.0, 0.540, z_f + 0.004), (0, 0, -1), 0.056, 0.020, segments=18)
    # Wrap-around polished chrome rear bumper
    m.box("chrome", (-0.77, 0.275, -1.54), (0.77, 0.365, -1.41))
    # Dual chrome muscle exhaust pipes under the chrome bumper
    for ex in (-0.42, 0.42):
        m.cylinder("chrome", "trim", (ex, 0.195, -1.38), (0, 0, -1), 0.044, 0.15, segments=16)
        m.cylinder("trim", "trim", (ex, 0.195, -1.49), (0, 0, -1), 0.034, 0.045, segments=14)
    # Subtle matte-black Boss pedestal/ducktail wing on the Kamm tail
    for side in (1, -1):
        px0, px1 = sorted([side * 0.46, side * 0.52])
        m.box("stripe_black", (px0, 0.745, -1.42), (px1, 0.855, -1.28))
    m.box("stripe_black", (-0.68, 0.850, -1.44), (0.68, 0.885, -1.26))


def main():
    m = cb.Mesh(MATERIALS)
    cb.build_lofted_shell(m, KEYS, profile, face_mat, wheel_zs=(WHEEL_Z_FRONT, WHEEL_Z_REAR),
                          wheel_y=WHEEL_Y, arch_cut_r=ARCH_CUT_R,
                          extra_zs=(Z_COWL, Z_ROOF_FRONT, Z_ROOF_REAR, Z_FASTBACK_END))
    cb.build_smooth_side_windows(
        m, greenhouse_pt,
        lambda v: (cb.lerp(0.28, -0.14, v), cb.lerp(-0.92, -0.48, v ** 0.72)),
        b_pillar_range=(0.62, 0.68), arch_dip=0.10,
    )
    cb.build_arches(m, [
        (WHEEL_Z_FRONT, WHEEL_X_FRONT, WHEEL_HALF_FRONT, 0.015),
        (WHEEL_Z_REAR, WHEEL_X_REAR, WHEEL_HALF_REAR, 0.018),
    ], WHEEL_Y, ARCH_HOLE_R, FLARE_R)
    build_details(m)
    body = m.translated((0.0, -cb.BODY_Y, 0.0))

    # Chunkier muscle sidewall (bead_ratio=0.64) + deep-dish 5-spoke chrome/alloy Torq-Thrust rims!
    wheel_fl = cb.build_spoked_wheel(MATERIALS, WHEEL_R, WHEEL_HALF_FRONT, bead_ratio=0.64, spokes=5, twin=False, spoke_width=0.025, dish=0.034, rim_mat="gunmetal", lip_mat="chrome", hub_mat="chrome")
    wheel_bl = cb.build_spoked_wheel(MATERIALS, WHEEL_R, WHEEL_HALF_REAR, bead_ratio=0.64, spokes=5, twin=False, spoke_width=0.025, dish=0.038, rim_mat="gunmetal", lip_mat="chrome", hub_mat="chrome")
    nodes = [
        ("body", (0.0, cb.BODY_Y, 0.0), body),
        ("wheel-back-left", (WHEEL_X_REAR, WHEEL_Y, WHEEL_Z_REAR), wheel_bl),
        ("wheel-back-right", (-WHEEL_X_REAR, WHEEL_Y, WHEEL_Z_REAR), wheel_bl.mirrored_x()),
        ("wheel-front-left", (WHEEL_X_FRONT, WHEEL_Y, WHEEL_Z_FRONT), wheel_fl),
        ("wheel-front-right", (-WHEEL_X_FRONT, WHEEL_Y, WHEEL_Z_FRONT), wheel_fl.mirrored_x()),
    ]
    size = cb.write_glb(OUT, MATERIALS, nodes, "tools/make-mustang.py", crease_deg=32.0)
    c = roundel_centre(1)
    print("Mustang roundel (%.3f, %.3f, %.3f) | wrote %s (%d bytes)" % (c[0], c[1], c[2], OUT, size))


if __name__ == "__main__":
    main()
