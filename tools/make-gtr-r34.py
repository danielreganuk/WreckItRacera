"""
Generates models/vehicle-gtr-r34.glb: a stylised Nissan Skyline GT-R R34 (Bayside Blue + bronze TE37 rims).
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import car_builder as cb

OUT = os.path.normpath(os.path.join(HERE, "..", "models", "vehicle-gtr-r34.glb"))

WHEEL_R = 0.292
WHEEL_Y = 0.292
WHEEL_Z_FRONT = 0.88
WHEEL_Z_REAR = -0.86
WHEEL_X_FRONT = 0.705
WHEEL_X_REAR = 0.715
WHEEL_HALF_FRONT = 0.120
WHEEL_HALF_REAR = 0.126

ARCH_HOLE_R = WHEEL_R + 0.045
ARCH_CUT_R = WHEEL_R + 0.032
FLARE_R = ARCH_HOLE_R + 0.044

MATERIALS = [
    ("paint", (0.06, 0.42, 0.88, 1.0), 0.32, 0.26, None),               # Bayside Blue metallic
    ("carbon", (0.020, 0.022, 0.028, 1.0), 0.08, 0.40, None),           # Nismo carbon front lip, wing blade, diffuser
    ("trim", (0.014, 0.016, 0.020, 1.0), 0.0, 0.56, None),              # black grille, window trim, liners
    ("glass", (0.020, 0.030, 0.048, 1.0), 0.25, 0.06, None),            # dark tinted JDM glass
    ("chrome", (0.86, 0.89, 0.94, 1.0), 0.82, 0.20, None),              # front-mount intercooler & titanium exhaust
    ("gunmetal", (0.28, 0.22, 0.14, 1.0), 0.55, 0.30, None),            # bronze rim lip
    ("decal_white", (0.96, 0.96, 0.95, 1.0), 0.0, 0.42, None),          # race number roundel & JDM plate
    ("badge_red", (0.92, 0.08, 0.06, 1.0), 0.1, 0.30, None),            # iconic red GT-R grille badge
    ("light_head", (0.97, 0.99, 1.0, 1.0), 0.0, 0.08, (1.0, 1.0, 1.0)), # rectangular R34 xenon headlamps
    ("light_amber", (0.98, 0.55, 0.06, 1.0), 0.0, 0.18, (0.95, 0.50, 0.05)), # JDM corner turn signals
    ("light_tail", (0.98, 0.04, 0.03, 1.0), 0.0, 0.16, (1.0, 0.06, 0.02)),   # 4 iconic round R34 tail rings!
    ("tyre", (0.026, 0.028, 0.032, 1.0), 0.0, 0.90, None),
    ("rim", (0.52, 0.39, 0.21, 1.0), 0.58, 0.32, None),                 # bronze 6-spoke TE37 wheels!
    ("brake", (0.36, 0.38, 0.42, 1.0), 0.78, 0.36, None),
]

# Crisp muscular 3-box 90s JDM coupé: long flat sculpted bonnet, balanced upright sporty greenhouse,
# clean flat boot deck with rear wing, subtly blistered fenders!
#   z, yb, wl, belt_y, belt_w, sh_w, top_y, roof_w
KEYS = [
    (1.52,  0.145, 0.66, 0.53, 0.71, 0.65, 0.585, 0.58),   # crisp R34 nose face
    (1.44,  0.130, 0.74, 0.58, 0.77, 0.71, 0.638, 0.64),   # front bumper corners
    (1.24,  0.128, 0.74, 0.64, 0.79, 0.73, 0.688, 0.665),  # front fender lead
    (0.88,  0.128, 0.73, 0.675, 0.80, 0.74, 0.718, 0.675), # front axle
    (0.50,  0.128, 0.73, 0.680, 0.785, 0.725, 0.735, 0.655), # cowl: windscreen base
    (0.20,  0.128, 0.73, 0.685, 0.785, 0.715, 0.945, 0.585), # windscreen mid
    (0.02,  0.128, 0.73, 0.690, 0.785, 0.715, 1.085, 0.540), # roof front
    (-0.52, 0.128, 0.735, 0.695, 0.795, 0.725, 1.082, 0.535),# roof rear
    (-0.88, 0.128, 0.740, 0.700, 0.810, 0.740, 0.835, 0.615),# rear glass bottom / rear axle blister
    (-1.02, 0.130, 0.740, 0.700, 0.808, 0.740, 0.768, 0.655),# crisp 3-box trunk deck!
    (-1.36, 0.142, 0.735, 0.685, 0.785, 0.720, 0.748, 0.645),# rear trunk end
    (-1.46, 0.175, 0.680, 0.655, 0.720, 0.660, 0.715, 0.590),# rear face bevel
]

Z_COWL = 0.50
Z_ROOF_FRONT = 0.02
Z_ROOF_REAR = -0.52
Z_TRUNK_START = -0.96


def side_x(y, yb, wl, belt, wbt):
    t = min(max((y - yb) / max(belt - yb, 1e-4), 0.0), 1.0)
    return wl + (wbt - wl) * (t ** 0.68) + math.sin(t * math.pi) * 0.012


def greenhouse_pt(z, v):
    _, yb, wl, belt, wbt, wsh, top, wt = cb.key_at(KEYS, z)
    y_sh = min(belt + 0.020, top - 0.018)
    x_sh = min(wsh, wbt - 0.025)
    y_wb = min(y_sh + 0.014, top - 0.018)
    y_wt = max(top - 0.032, y_wb + 0.004)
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
    y_sh = min(belt + 0.020, top - 0.018)
    x_sh = min(wsh, wbt - 0.025)
    rows.append((x_sh, y_sh, "haunch"))
    for k, v in enumerate((0.0, 0.35, 0.70, 1.0)):
        gx, gy = greenhouse_pt(z, v)
        rows.append((gx, gy, "greenhouse" if k < 3 else "rail"))
    rows.append((wt, top - 0.010, "roofedge"))
    inner = max(wt - 0.068, 0.05)
    mid_top = inner * 0.55
    rows.append((inner, top + 0.012, "top_outer"))
    rows.append((mid_top, top + 0.018, "top_mid"))
    rows.append((0.0, top + 0.020, "end"))
    return rows


def face_mat(label, zm, x_abs):
    if label in ("under", "sill"):
        return "trim"
    if label in ("top_outer", "top_mid"):
        if Z_ROOF_FRONT + 0.012 < zm < Z_COWL - 0.012:
            return "glass"
        if Z_TRUNK_START + 0.02 < zm < Z_ROOF_REAR - 0.012:
            return "glass"
    return "paint"


ROUNDEL_Y = 0.515
ROUNDEL_Z = 0.04


def roundel_centre(side):
    _, yb, wl, belt, wbt, _, _, _ = cb.key_at(KEYS, ROUNDEL_Z)
    x = side_x(ROUNDEL_Y, yb, wl, belt, wbt)
    return (side * (x + 0.010), ROUNDEL_Y, ROUNDEL_Z)


def build_details(m):
    zf = KEYS[0][0]
    zr = KEYS[-1][0]

    # Nismo carbon front splitter lip
    m.box("carbon", (-0.72, 0.105, 1.34), (0.72, 0.145, 1.565))

    # Wide front intercooler opening + gleaming silver Front-Mount Intercooler (FMIC) core!
    m.poly("trim", [(-0.46, 0.175, zf + 0.005), (0.46, 0.175, zf + 0.005),
                    (0.42, 0.365, zf + 0.005), (-0.42, 0.365, zf + 0.005)], (0, 0, 1))
    # Intercooler silver metallic core + horizontal fins
    m.box("chrome", (-0.38, 0.195, zf - 0.004), (0.38, 0.340, zf + 0.010))
    for y in (0.225, 0.260, 0.295, 0.325):
        m.box("trim", (-0.38, y, zf + 0.008), (0.38, y + 0.009, zf + 0.014))

    # Iconic R34 slim black upper grille + red GT-R badge!
    m.box("trim", (-0.32, 0.435, zf - 0.005), (0.32, 0.515, zf + 0.014))
    m.box("paint", (-0.31, 0.468, zf + 0.006), (0.31, 0.484, zf + 0.018))
    m.box("badge_red", (0.12, 0.452, zf + 0.008), (0.20, 0.500, zf + 0.022))

    # Flanking bumper corner ducts & crisp rectangular R34 headlamps with amber corner signals!
    for side in (1, -1):
        # Corner bumper vents
        x0, x1 = sorted([side * 0.49, side * 0.65])
        m.box("trim", (x0, 0.200, zf - 0.015), (x1, 0.335, zf + 0.012))
        # Crisp rectangular dark headlight housing
        hx0, hx1 = sorted([side * 0.33, side * 0.66])
        m.box("trim", (hx0, 0.430, zf - 0.040), (hx1, 0.535, zf + 0.018))
        # Bright xenon dual-projector lens + amber outer indicator corner
        lx0, lx1 = sorted([side * 0.35, side * 0.57])
        m.box("light_head", (lx0, 0.445, zf + 0.006), (lx1, 0.520, zf + 0.024))
        ax0, ax1 = sorted([side * 0.58, side * 0.655])
        m.box("light_amber", (ax0, 0.445, zf - 0.015), (ax1, 0.520, zf + 0.022))

    # Subtle hood NACA duct on the bonnet
    m.box("trim", (-0.28, 0.720, 0.88), (-0.10, 0.734, 1.06))

    # Sides: painted skirts, mirrors, and door race-number roundels
    for side in (1, -1):
        x0, x1 = sorted([side * 0.58, side * 0.79])
        m.box("paint", (x0, 0.108, -0.47), (x1, 0.175, 0.49))
        m.box("carbon", (x0, 0.100, -0.47), (x1, 0.120, 0.49))
        # Painted JDM wing mirrors
        xs0, xs1 = sorted([side * 0.68, side * 0.76])
        m.box("trim", (xs0, 0.690, 0.38), (xs1, 0.718, 0.43))
        xm0, xm1 = sorted([side * 0.74, side * 0.87])
        m.box("paint", (xm0, 0.705, 0.33), (xm1, 0.772, 0.43))
        cb.add_roundel(m, roundel_centre(side), radius=0.070, aspect=1.25, side=side)

    # Rear: THE ICONIC FOUR ROUND R34 "STOVE-BURNER" TAILLIGHTS!
    z_f = zr - 0.004
    m.poly("trim", [(-0.62, 0.505, z_f), (0.62, 0.505, z_f),
                    (0.60, 0.655, z_f), (-0.60, 0.655, z_f)], (0, 0, -1))
    for side in (1, -1):
        # Outer larger glowing red circle + inner slightly smaller glowing red circle (true R34 signature!)
        for cx, rad in ((side * 0.49, 0.068), (side * 0.31, 0.056)):
            m.cylinder("trim", "trim", (cx, 0.580, z_f + 0.010), (0, 0, -1), rad + 0.012, 0.022, segments=22)
            m.cylinder("light_tail", "light_tail", (cx, 0.580, z_f + 0.006), (0, 0, -1), rad, 0.024, segments=22)
            m.cylinder("trim", "trim", (cx, 0.580, z_f - 0.012), (0, 0, -1), rad * 0.42, 0.009, segments=16)

    # Japanese rear license plate recess + carbon V-Spec rear diffuser + big titanium cannon exhaust!
    m.box("decal_white", (-0.15, 0.365, z_f - 0.010), (0.15, 0.460, z_f + 0.004))
    m.box("carbon", (-0.64, 0.125, -1.48), (0.64, 0.260, -1.28))
    for x in (-0.42, -0.18, 0.18, 0.42):
        m.box("carbon", (x - 0.012, 0.120, -1.50), (x + 0.012, 0.255, -1.32))
    # Big angled JDM titanium cannon exhaust on the passenger (-X) side!
    m.cylinder("chrome", "trim", (-0.36, 0.215, -1.36), (0.08, 0.05, -1.0), 0.062, 0.18, segments=20)
    m.cylinder("trim", "trim", (-0.35, 0.218, -1.46), (0.08, 0.05, -1.0), 0.048, 0.09, segments=16)

    # Iconic R34 high-pedestal rear wing (Bayside Blue uprights & endplates + carbon airfoil blade!)
    for side in (1, -1):
        px0, px1 = sorted([side * 0.52, side * 0.575])
        m.box("paint", (px0, 0.740, -1.39), (px1, 0.945, -1.20))
        # Tall body-coloured endplates
        ex0, ex1 = sorted([side * 0.67, side * 0.70])
        m.box("paint", (ex0, 0.910, -1.44), (ex1, 1.025, -1.16))
    m.box("carbon", (-0.68, 0.945, -1.42), (0.68, 0.982, -1.19))


def main():
    m = cb.Mesh(MATERIALS)
    cb.build_lofted_shell(m, KEYS, profile, face_mat, wheel_zs=(WHEEL_Z_FRONT, WHEEL_Z_REAR),
                          wheel_y=WHEEL_Y, arch_cut_r=ARCH_CUT_R,
                          extra_zs=(Z_COWL, Z_ROOF_FRONT, Z_ROOF_REAR, Z_TRUNK_START))
    cb.build_smooth_side_windows(
        m, greenhouse_pt,
        lambda v: (cb.lerp(0.42, 0.00, v), cb.lerp(-0.82, -0.50, v ** 0.80)),
        b_pillar_range=(0.56, 0.63), arch_dip=0.06,
    )
    cb.build_arches(m, [
        (WHEEL_Z_FRONT, WHEEL_X_FRONT, WHEEL_HALF_FRONT, 0.016),
        (WHEEL_Z_REAR, WHEEL_X_REAR, WHEEL_HALF_REAR, 0.018),
    ], WHEEL_Y, ARCH_HOLE_R, FLARE_R)
    build_details(m)
    body = m.translated((0.0, -cb.BODY_Y, 0.0))

    # Classic bronze 6-spoke TE37 wheels!
    wheel_fl = cb.build_spoked_wheel(MATERIALS, WHEEL_R, WHEEL_HALF_FRONT, bead_ratio=0.70, spokes=6, twin=False, spoke_width=0.022, rim_mat="rim", lip_mat="rim", hub_mat="gunmetal")
    wheel_bl = cb.build_spoked_wheel(MATERIALS, WHEEL_R, WHEEL_HALF_REAR, bead_ratio=0.70, spokes=6, twin=False, spoke_width=0.022, rim_mat="rim", lip_mat="rim", hub_mat="gunmetal")
    nodes = [
        ("body", (0.0, cb.BODY_Y, 0.0), body),
        ("wheel-back-left", (WHEEL_X_REAR, WHEEL_Y, WHEEL_Z_REAR), wheel_bl),
        ("wheel-back-right", (-WHEEL_X_REAR, WHEEL_Y, WHEEL_Z_REAR), wheel_bl.mirrored_x()),
        ("wheel-front-left", (WHEEL_X_FRONT, WHEEL_Y, WHEEL_Z_FRONT), wheel_fl),
        ("wheel-front-right", (-WHEEL_X_FRONT, WHEEL_Y, WHEEL_Z_FRONT), wheel_fl.mirrored_x()),
    ]
    size = cb.write_glb(OUT, MATERIALS, nodes, "tools/make-gtr-r34.py", crease_deg=32.0)
    c = roundel_centre(1)
    print("GTR R34 roundel (%.3f, %.3f, %.3f) | wrote %s (%d bytes)" % (c[0], c[1], c[2], OUT, size))


if __name__ == "__main__":
    main()
