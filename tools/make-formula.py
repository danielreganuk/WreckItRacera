"""
Generates models/vehicle-formula.glb: a stylised open-wheel Formula / F1 racer (Petronas Teal + Carbon).

Completely open-wheeled with exposed wide racing slicks, double-wishbone carbon suspension arms,
pointed nose cone with multi-element front wing, sculpted sidepods with radiator inlets, open cockpit
with carbon Halo & driver helmet, tall airbox + shark fin, high F1 rear wing and central rain light.
"""
import math
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import car_builder as cb

OUT = os.path.normpath(os.path.join(HERE, "..", "models", "vehicle-formula.glb"))

WHEEL_R = 0.295
WHEEL_Y = 0.295
WHEEL_Z_FRONT = 0.96
WHEEL_Z_REAR = -0.88
WHEEL_X_FRONT = 0.72
WHEEL_X_REAR = 0.72
WHEEL_HALF_FRONT = 0.145
WHEEL_HALF_REAR = 0.170

MATERIALS = [
    ("paint", (0.06, 0.68, 0.66, 1.0), 0.34, 0.25, None),               # Primary livery body paint (surface 0)
    ("accent", (0.86, 0.89, 0.92, 1.0), 0.30, 0.24, None),              # Secondary livery wings, stripes & shark fin
    ("carbon", (0.018, 0.020, 0.024, 1.0), 0.08, 0.38, None),           # carbon floor, wings, halo, suspension
    ("trim", (0.012, 0.014, 0.018, 1.0), 0.0, 0.56, None),              # radiator ducts, cockpit tub, visor
    ("glass", (0.025, 0.035, 0.055, 1.0), 0.35, 0.05, None),            # helmet visor
    ("chrome", (0.88, 0.90, 0.94, 1.0), 0.85, 0.18, None),              # central exhaust & hub nuts
    ("gunmetal", (0.24, 0.26, 0.30, 1.0), 0.72, 0.28, None),            # rim accent
    ("decal_white", (0.96, 0.96, 0.95, 1.0), 0.0, 0.42, None),          # sidepod number roundel
    ("helmet", (0.98, 0.82, 0.10, 1.0), 0.15, 0.18, None),              # racing driver helmet
    ("tyre_ring", (0.95, 0.78, 0.10, 1.0), 0.0, 0.45, None),            # Pirelli-style sidewall compound ring
    ("light_tail", (1.0, 0.05, 0.03, 1.0), 0.0, 0.12, (1.0, 0.08, 0.03)), # glowing F1 rear rain light
    ("tyre", (0.022, 0.024, 0.028, 1.0), 0.0, 0.88, None),              # fat F1 racing slicks
    ("rim", (0.030, 0.032, 0.038, 1.0), 0.38, 0.30, None),              # black F1 wheels
    ("brake", (0.34, 0.36, 0.40, 1.0), 0.78, 0.36, None),
]

# Slender central F1 monocoque fuselage + overhead airbox tapering cleanly front to back!
#   z, yb, wl, mid_y, mid_w, sh_w, top_y, top_w
MONO_KEYS = [
    (1.56,  0.175, 0.09, 0.23, 0.11, 0.09, 0.265, 0.075),  # slender pointed nose cone tip
    (1.30,  0.175, 0.14, 0.28, 0.16, 0.14, 0.345, 0.115),  # nose mid
    (0.96,  0.170, 0.18, 0.34, 0.21, 0.19, 0.455, 0.160),  # front bulkhead / suspension mount
    (0.54,  0.155, 0.23, 0.40, 0.26, 0.24, 0.560, 0.210),  # cockpit front / halo stem
    (0.16,  0.145, 0.25, 0.42, 0.28, 0.26, 0.575, 0.235),  # cockpit sides
    (-0.22, 0.145, 0.24, 0.44, 0.27, 0.25, 0.625, 0.215),  # cockpit rear / roll hoop base
    (-0.44, 0.150, 0.22, 0.46, 0.25, 0.21, 0.855, 0.125),  # tall airbox engine cover!
    (-0.82, 0.165, 0.17, 0.44, 0.20, 0.15, 0.730, 0.085),  # coke-bottle tapered engine cover
    (-1.26, 0.195, 0.11, 0.38, 0.13, 0.10, 0.495, 0.065),  # gearbox tail taper
    (-1.42, 0.230, 0.08, 0.36, 0.09, 0.07, 0.420, 0.055),  # crash-structure tail end
]


def mono_profile(z):
    _, yb, wl, my, mw, sw, top, tw = cb.key_at(MONO_KEYS, z)
    return [
        (0.0, yb, "carbon"),
        (wl, yb + 0.015, "carbon"),
        (mw, my, "paint"),
        (sw, cb.lerp(my, top, 0.65), "paint"),
        (tw, top - 0.012, "stripe"),
        (0.0, top + 0.012, "end"),
    ]


def mono_mat(label, zm, x_abs):
    if label == "carbon":
        return "carbon"
    # Dark open cockpit tub cutout visually on top between z = 0.34 and -0.22
    if label in ("paint", "stripe") and -0.22 < zm < 0.36 and x_abs < 0.19:
        return "trim"
    if label == "stripe" and (0.36 <= zm <= 1.48 or -1.15 < zm < -0.24):
        return "accent"
    return "paint"


ROUNDEL_POS = (0.618, 0.375, -0.04)


def build_sidepods(m):
    """Sculpted aerodynamic F1 sidepods sweeping smoothly inward into a coke-bottle waist."""
    # Sidepod cross-sections (z, x_in, x_out, y_bot, y_top)
    sp_keys = [
        (0.36,  0.22, 0.60, 0.140, 0.505),  # wide front radiator inlet face
        (0.16,  0.24, 0.61, 0.138, 0.515),  # full width mid-sidepod (number roundel sits here!)
        (-0.18, 0.22, 0.59, 0.140, 0.495),  # sidepod mid
        (-0.48, 0.18, 0.47, 0.145, 0.445),  # dramatic coke-bottle undercut tapering inward!
        (-0.82, 0.14, 0.31, 0.155, 0.370),  # narrow rear sidepod exit
        (-1.08, 0.10, 0.20, 0.175, 0.320),  # blended into rear gearbox
    ]
    for side in (1, -1):
        rings = []
        for z, xi, xo, yb, yt in sp_keys:
            ym = cb.lerp(yb, yt, 0.52)
            # Rounded sidepod loop on one side
            ring = [
                (side * xi, yb, z),
                (side * (xo - 0.06), yb, z),
                (side * xo, yb + 0.045, z),
                (side * (xo + 0.006), ym, z),
                (side * (xo - 0.02), yt - 0.04, z),
                (side * (xo - 0.10), yt, z),
                (side * xi, yt - 0.015, z),
            ]
            rings.append(ring)
        for i in range(len(rings) - 1):
            r0, r1 = rings[i], rings[i + 1]
            mid = cb.centroid(r0 + r1)
            n = len(r0)
            for k in range(n):
                k2 = (k + 1) % n
                mat = "carbon" if k == 0 else ("accent" if k == 4 else "paint")
                m.quad_out(mat, [r0[k], r0[k2], r1[k2], r1[k]], mid)
        # Front dark radiator intake mouth + rear cooling exit
        m.poly("trim", rings[0], (0, 0, 1))
        m.poly("trim", rings[-1], (0, 0, -1))
        # Crisp black carbon floor plank sticking out beneath the sidepods!
        fl_lo = [
            (side * 0.16, 0.102, 0.44),
            (side * 0.65, 0.102, 0.38),
            (side * 0.65, 0.102, -0.52),
            (side * 0.50, 0.102, -1.06),
            (side * 0.16, 0.102, -1.10),
        ]
        m.prism("carbon", fl_lo, [(x, 0.132, z) for (x, _, z) in fl_lo])
        # Door/sidepod race-number roundel
        cb.add_roundel(m, (side * ROUNDEL_POS[0], ROUNDEL_POS[1], ROUNDEL_POS[2]),
                       radius=0.072, aspect=1.25, side=side)


def build_aero_and_cockpit(m):
    # 1. Wide multi-element F1 FRONT WING with sculpted teal/carbon flaps & curved endplates!
    fw_w = 0.80
    # Lower carbon mainplane
    mp = [(-fw_w, 0.108, 1.30), (-fw_w, 0.108, 1.56), (-fw_w, 0.135, 1.56), (-fw_w, 0.145, 1.30)]
    m.prism("carbon", mp, [(fw_w, y, z) for (_, y, z) in mp])
    # Upper livery accent aero flaps flanking the nose cone
    for side in (1, -1):
        fx0, fx1 = sorted([side * 0.14, side * fw_w])
        fl = [(fx0, 0.142, 1.24), (fx0, 0.125, 1.46), (fx0, 0.150, 1.46), (fx0, 0.205, 1.24)]
        m.prism("accent", fl, [(fx1, y, z) for (_, y, z) in fl])
        # Front wing endplates
        ex0, ex1 = side * fw_w, side * (fw_w + 0.018)
        ep = [(ex0, 0.105, 1.22), (ex0, 0.105, 1.57), (ex0, 0.215, 1.52), (ex0, 0.265, 1.22)]
        m.prism("carbon", ep, [(ex1, y, z) for (_, y, z) in ep])
        # Wing support pylons under the nose cone
        px0, px1 = sorted([side * 0.055, side * 0.085])
        m.box("carbon", (px0, 0.130, 1.34), (px1, 0.210, 1.52))

    # 2. Exposed double-wishbone CARBON SUSPENSION ARMS connecting monocoque to all 4 open wheels!
    for wz, wx in ((WHEEL_Z_FRONT, WHEEL_X_FRONT), (WHEEL_Z_REAR, WHEEL_X_REAR)):
        hub_x = wx - 0.12
        chassis_x = 0.17 if wz > 0 else 0.13
        for side in (1, -1):
            # Lower A-arm (front & rear legs)
            m.tube("carbon", (side * chassis_x, 0.20, wz + 0.18), (side * hub_x, 0.22, wz), 0.015, segments=8)
            m.tube("carbon", (side * chassis_x, 0.20, wz - 0.18), (side * hub_x, 0.22, wz), 0.015, segments=8)
            # Upper A-arm (front & rear legs)
            m.tube("carbon", (side * chassis_x, 0.37, wz + 0.16), (side * hub_x, 0.36, wz), 0.015, segments=8)
            m.tube("carbon", (side * chassis_x, 0.37, wz - 0.16), (side * hub_x, 0.36, wz), 0.015, segments=8)
            # Diagonal pushrod
            m.tube("carbon", (side * (chassis_x + 0.01), 0.42, wz + (0.04 if wz > 0 else -0.04)),
                   (side * hub_x, 0.23, wz), 0.011, segments=8)

    # 3. Open cockpit: glossy yellow DRIVER HELMET + dark visor + CARBON HALO safety hoop!
    # Driver helmet dome (octagonal/16-seg sphere approximation via lathe around Y)
    hc = (0.0, 0.615, -0.08)
    hr = 0.118
    rings = []
    lat_n, lon_n = 7, 16
    for i in range(lat_n + 1):
        phi = -0.35 + (math.pi / 2.0 + 0.35) * i / lat_n
        r = hr * math.cos(phi)
        y = hc[1] + hr * math.sin(phi)
        ring = [(r * math.sin(2 * math.pi * k / lon_n), y, hc[2] + r * math.cos(2 * math.pi * k / lon_n)) for k in range(lon_n)]
        rings.append((phi, ring))
    for i in range(lat_n):
        phi_m = (rings[i][0] + rings[i + 1][0]) / 2
        r0, r1 = rings[i][1], rings[i + 1][1]
        for k in range(lon_n):
            k2 = (k + 1) % lon_n
            am = 2 * math.pi * (k + 0.5) / lon_n
            # Glossy dark visor across the front of the helmet!
            is_visor = (-0.05 < phi_m < 0.42) and (math.cos(am) > 0.35)
            m.quad_out("glass" if is_visor else "helmet", [r0[k], r0[k2], r1[k2], r1[k]], hc)

    # Iconic F1 Carbon HALO safety frame curving around the cockpit!
    m.tube("carbon", (0.0, 0.56, 0.36), (0.0, 0.72, 0.25), 0.022, segments=10)  # front central pillar
    halo_pts = [
        (0.0, 0.72, 0.25), (0.14, 0.735, 0.18), (0.21, 0.735, 0.02), (0.22, 0.715, -0.14), (0.19, 0.64, -0.26)
    ]
    for side in (1, -1):
        pts = [(side * x, y, z) for (x, y, z) in halo_pts]
        for a, b in zip(pts, pts[1:]):
            m.tube("carbon", a, b, 0.022, segments=10)

    # 4. Overhead intake scoop opening + tall F1 SHARK FIN + wing mirrors
    m.poly("trim", [(-0.085, 0.74, -0.43), (0.085, 0.74, -0.43),
                    (0.065, 0.84, -0.43), (-0.065, 0.84, -0.43)], (0, 0, 1))
    # Shark fin engine cover spine
    sf_l = [(-0.012, 0.66, -0.46), (-0.012, 0.855, -0.48), (-0.012, 0.785, -1.16), (-0.012, 0.52, -1.18)]
    m.prism("accent", sf_l, [(0.012, y, z) for (_, y, z) in sf_l])
    # Top T-cam above the airbox!
    m.box("carbon", (-0.012, 0.855, -0.46), (0.012, 0.935, -0.41))
    m.box("helmet", (-0.11, 0.920, -0.455), (0.11, 0.950, -0.415))
    # Wing mirrors on sleek stalks
    for side in (1, -1):
        m.tube("carbon", (side * 0.26, 0.54, 0.30), (side * 0.52, 0.59, 0.26), 0.011, segments=8)
        m.box("accent", (min(side * 0.48, side * 0.60), 0.575, 0.22),
              (max(side * 0.48, side * 0.60), 0.625, 0.29))

    # 5. Tall high-downforce F1 REAR WING + rear diffuser + central exhaust + glowing red F1 RAIN LIGHT!
    rw_w = 0.54
    # Central swan-neck pylon
    pyl = [(-0.018, 0.42, -1.24), (-0.018, 0.40, -1.38), (-0.018, 0.89, -1.44), (-0.018, 0.89, -1.32)]
    m.prism("carbon", pyl, [(0.018, y, z) for (_, y, z) in pyl])
    # Main lower carbon rear wing plane + upper livery-accent DRS flap!
    rw1 = [(-rw_w, 0.825, -1.24), (-rw_w, 0.855, -1.48), (-rw_w, 0.880, -1.48), (-rw_w, 0.848, -1.24)]
    m.prism("carbon", rw1, [(rw_w, y, z) for (_, y, z) in rw1])
    rw2 = [(-rw_w, 0.905, -1.34), (-rw_w, 0.975, -1.52), (-rw_w, 0.996, -1.52), (-rw_w, 0.928, -1.34)]
    m.prism("accent", rw2, [(rw_w, y, z) for (_, y, z) in rw2])
    # Tall sleek tapered carbon rear wing endplates
    for side in (1, -1):
        ex0, ex1 = side * rw_w, side * (rw_w + 0.016)
        ep = [(ex0, 0.680, -1.22), (ex0, 0.560, -1.50), (ex0, 1.010, -1.53), (ex0, 1.010, -1.21)]
        m.prism("carbon", ep, [(ex1, y, z) for (_, y, z) in ep])

    # Sleek tapered rear diffuser, central exhaust & bright glowing F1 rain light!
    df_lo = [(-0.34, 0.105, -1.16), (0.34, 0.105, -1.16), (0.30, 0.120, -1.48), (-0.30, 0.120, -1.48)]
    df_hi = [(-0.34, 0.215, -1.16), (0.34, 0.215, -1.16), (0.30, 0.245, -1.46), (-0.30, 0.245, -1.46)]
    m.prism("carbon", df_lo, df_hi)
    for x in (-0.26, -0.13, 0.13, 0.26):
        fl = [(x - 0.009, 0.102, -1.22), (x - 0.009, 0.116, -1.50),
              (x - 0.009, 0.242, -1.47), (x - 0.009, 0.220, -1.22)]
        m.prism("carbon", fl, [(x + 0.009, y, z) for (_, y, z) in fl])
    m.cylinder("chrome", "trim", (0.0, 0.385, -1.36), (0, 0, -1), 0.044, 0.11, segments=16)
    m.box("trim", (-0.042, 0.258, -1.46), (0.042, 0.352, -1.38))
    m.box("light_tail", (-0.028, 0.270, -1.475), (0.028, 0.340, -1.445))


def build_f1_wheel(half_width):
    """Fat open-wheel F1 racing slick with yellow Pirelli-style sidewall ring & center-lock rim."""
    m = cb.build_spoked_wheel(MATERIALS, WHEEL_R, half_width, bead_ratio=0.62, spokes=5, twin=True,
                              spoke_width=0.008, dish=0.020, rim_mat="rim", lip_mat="gunmetal", hub_mat="chrome")
    # Bright yellow racing tyre sidewall stripe ring!
    h = half_width
    r_in = WHEEL_R * 0.72
    r_out = WHEEL_R * 0.79
    segs = 32
    for k in range(segs):
        a0 = 2 * math.pi * k / segs
        a1 = 2 * math.pi * (k + 1) / segs
        x = h + 0.002
        pts = [
            (x, r_in * math.cos(a0), r_in * math.sin(a0)),
            (x, r_out * math.cos(a0), r_out * math.sin(a0)),
            (x, r_out * math.cos(a1), r_out * math.sin(a1)),
            (x, r_in * math.cos(a1), r_in * math.sin(a1)),
        ]
        m.poly("tyre_ring", pts, (1, 0, 0))
    return m


def main():
    m = cb.Mesh(MATERIALS)
    cb.build_lofted_shell(m, MONO_KEYS, mono_profile, mono_mat, wheel_zs=(), step=0.05, front_mat="paint", rear_mat="carbon")
    build_sidepods(m)
    build_aero_and_cockpit(m)
    body = m.translated((0.0, -cb.BODY_Y, 0.0))

    wheel_fl = build_f1_wheel(WHEEL_HALF_FRONT)
    wheel_bl = build_f1_wheel(WHEEL_HALF_REAR)
    nodes = [
        ("body", (0.0, cb.BODY_Y, 0.0), body),
        ("wheel-back-left", (WHEEL_X_REAR, WHEEL_Y, WHEEL_Z_REAR), wheel_bl),
        ("wheel-back-right", (-WHEEL_X_REAR, WHEEL_Y, WHEEL_Z_REAR), wheel_bl.mirrored_x()),
        ("wheel-front-left", (WHEEL_X_FRONT, WHEEL_Y, WHEEL_Z_FRONT), wheel_fl),
        ("wheel-front-right", (-WHEEL_X_FRONT, WHEEL_Y, WHEEL_Z_FRONT), wheel_fl.mirrored_x()),
    ]
    size = cb.write_glb(OUT, MATERIALS, nodes, "tools/make-formula.py", crease_deg=34.0)
    print("Formula roundel (%.3f, %.3f, %.3f) | wrote %s (%d bytes)" % (ROUNDEL_POS[0], ROUNDEL_POS[1], ROUNDEL_POS[2], OUT, size))


if __name__ == "__main__":
    main()
