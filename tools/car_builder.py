"""
Shared procedural mesh, lofting, wheel, and binary glTF (.glb) builder for vehicle generators.

Coordinates: +Z is front, +X is left, y = 0 is ground.
The body node sits at y = BODY_Y (0.2), so body vertices are stored relative to that.
Wheels are centred on their hubs and spin around X.
"paint" must always be materials[0] so vehicle.gd can recolour/clearcoat/char surface 0.
"""
import json
import math
import struct

BODY_Y = 0.2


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


def lerp_pt(a, b, t):
    return (lerp(a[0], b[0], t), lerp(a[1], b[1], t), lerp(a[2], b[2], t))


def smoothstep(t):
    t = max(0.0, min(1.0, t))
    return t * t * (3.0 - 2.0 * t)


def key_at(keys, z):
    for k0, k1 in zip(keys, keys[1:]):
        if k1[0] <= z <= k0[0]:
            t = (k0[0] - z) / (k0[0] - k1[0])
            return tuple(lerp(a, b, t) for a, b in zip(k0, k1))
    raise ValueError("z out of range: %r" % (z,))


# ---------------------------------------------------------------- mesh

class Mesh:
    """Triangles grouped by material name."""

    def __init__(self, materials):
        self.materials = materials
        self.tris = {m[0]: [] for m in materials}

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
        self.poly(mat, pts, sub(centroid(pts), inside))

    def box(self, mat, lo, hi, xform=None):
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
        mid = centroid(loop_a + loop_b)
        n = len(loop_a)
        for k in range(n):
            k2 = (k + 1) % n
            self.quad_out(mat, [loop_a[k], loop_a[k2], loop_b[k2], loop_b[k]], mid)
        self.poly(mat, loop_a, sub(centroid(loop_a), mid))
        self.poly(mat, loop_b, sub(centroid(loop_b), mid))

    def cylinder(self, mat, cap_mat, base, axis, radius, length, segments=16, cap_front=True, cap_back=True):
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

    def tube(self, mat, p0, p1, radius, segments=10, cap=True):
        """Cylinder connecting world point p0 to p1."""
        d = sub(p1, p0)
        length = math.sqrt(dot(d, d))
        if length < 1e-6:
            return
        self.cylinder(mat, mat, p0, scale(d, 1.0 / length), radius, length, segments=segments, cap_front=cap, cap_back=cap)

    def lathe_x(self, mat, profile, core, segments, x_sign=1.0):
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
        m = Mesh(self.materials)
        for mat, tris in self.tris.items():
            for a, b, c in tris:
                f = lambda p: (-p[0], p[1], p[2])
                m.tris[mat].append((f(a), f(c), f(b)))
        return m

    def translated(self, offset):
        m = Mesh(self.materials)
        m.merge(self, lambda p: add(p, offset))
        return m


# ---------------------------------------------------------------- shared car builders

def build_lofted_shell(m, keys, profile_fn, face_mat_fn, wheel_zs=(), wheel_y=0.29, arch_cut_r=0.32, extra_zs=(), step=0.04, front_mat="paint", rear_mat="paint"):
    """Loft a symmetric body shell from front to back with optional circular wheel-well cut-outs."""
    zs = set(k[0] for k in keys)
    zs.update(extra_zs)
    z = keys[-1][0]
    while z < keys[0][0]:
        zs.add(round(z, 4))
        z += step
    for wz in wheel_zs:
        for k in range(-14, 15):
            zs.add(round(wz + k * 0.026, 4))
    z_list = sorted((z for z in zs if keys[-1][0] <= z <= keys[0][0]), reverse=True)
    rings = [[(x, y, z, label) for x, y, label in profile_fn(z)] for z in z_list]

    def in_hole(p):
        if not wheel_zs or abs(p[0]) <= 0.43:
            return False
        for wz in wheel_zs:
            dz = p[2] - wz
            dy = p[1] - wheel_y
            if dz * dz + dy * dy < arch_cut_r * arch_cut_r:
                return True
        return False

    for i in range(len(rings) - 1):
        r0, r1 = rings[i], rings[i + 1]
        zm = (r0[0][2] + r1[0][2]) / 2
        k = key_at(keys, zm)
        inside_y = (k[1] + k[6]) / 2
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
                if in_hole(c):
                    continue
                m.quad_out(face_mat_fn(label, zm, abs(c[0])), pts, (0.0, inside_y, c[2]))

    for ring, want, mat in ((rings[0], (0, 0, 1), front_mat), (rings[-1], (0, 0, -1), rear_mat)):
        right = [(x, y, z) for x, y, z, _ in ring]
        left = [(-x, y, z) for x, y, z, _ in reversed(ring)]
        loop = right + left[1:-1]
        mid = centroid(loop)
        for k in range(len(loop)):
            m.poly(mat, [mid, loop[k], loop[(k + 1) % len(loop)]], want)


def build_smooth_side_windows(m, greenhouse_pt_fn, win_bounds_fn, b_pillar_range=(0.58, 0.64), nu=16, nv=6, trim_mat="trim", glass_mat="glass", arch_dip=0.12):
    """Smooth flush curved coupe side windows conforming directly to the lofted greenhouse."""
    def surface_pt(side, u, v, lift):
        v_top = 0.04 + 0.90 * (1.0 - (2.0 * u - 1.0) ** 4 * arch_dip)
        vv = lerp(0.04, v_top, v)
        zf, zr = win_bounds_fn(vv)
        z = lerp(zf, zr, u)
        gx, gy = greenhouse_pt_fn(z, vv)
        gx2, gy2 = greenhouse_pt_fn(z, min(vv + 0.05, 1.0))
        dx, dy = gx2 - gx, gy2 - gy
        n = norm((side * dy, -dx, 0.0))
        return add((side * gx, gy, z), scale(n, lift)), n

    for side in (1, -1):
        grid_p, grid_n = [], []
        for iu in range(nu + 1):
            row_p, row_n = [], []
            u = iu / float(nu)
            for iv in range(nv + 1):
                p, n = surface_pt(side, u, iv / float(nv), 0.008)
                row_p.append(p)
                row_n.append(n)
            grid_p.append(row_p)
            grid_n.append(row_n)

        for iu in range(nu):
            um = (iu + 0.5) / float(nu)
            mat = trim_mat if (b_pillar_range and b_pillar_range[0] < um < b_pillar_range[1]) else glass_mat
            for iv in range(nv):
                pts = [grid_p[iu][iv], grid_p[iu + 1][iv], grid_p[iu + 1][iv + 1], grid_p[iu][iv + 1]]
                n_avg = norm(add(add(grid_n[iu][iv], grid_n[iu + 1][iv]), add(grid_n[iu + 1][iv + 1], grid_n[iu][iv + 1])))
                m.poly(mat, pts, n_avg)

        for iu in range(nu):
            p0, n0 = surface_pt(side, iu / float(nu), 0.0, 0.010)
            p1, n1 = surface_pt(side, (iu + 1) / float(nu), 0.0, 0.010)
            m.poly(trim_mat, [(p0[0], p0[1] - 0.014, p0[2]), (p1[0], p1[1] - 0.014, p1[2]), p1, p0], norm(add(n0, n1)))


def build_arches(m, wheel_specs, wheel_y, arch_hole_r, flare_r, arch_a0_deg=-26, arch_a1_deg=206, flare_mat="paint", inner_mat="trim"):
    """Curved flush/widebody arch lips with dark wheel-well liners and inner walls."""
    a0_rad = math.radians(arch_a0_deg)
    a1_rad = math.radians(arch_a1_deg)
    steps = 28

    def arch_pt(wz, side, x, r, a):
        return (side * x, wheel_y + r * math.sin(a), wz + r * math.cos(a))

    for wz, wx, wh, extra_out in wheel_specs:
        flare_x = wx + wh + extra_out
        flare = [
            (0.60, flare_r),
            (flare_x - 0.055, flare_r - 0.004),
            (flare_x - 0.018, flare_r - 0.014),
            (flare_x, flare_r - 0.032),
            (flare_x, arch_hole_r + 0.012),
            (flare_x - 0.018, arch_hole_r),
            (0.55, arch_hole_r),
        ]
        core = (flare_x - 0.14, (arch_hole_r + flare_r) / 2)
        for side in (1, -1):
            angles = [lerp(a0_rad, a1_rad, s / steps) for s in range(steps + 1)]
            for s in range(steps):
                a0, a1 = angles[s], angles[s + 1]
                am = (a0 + a1) / 2
                for j in range(len(flare) - 1):
                    (xa, ra), (xb, rb) = flare[j], flare[j + 1]
                    pts = [
                        arch_pt(wz, side, xa, ra, a0),
                        arch_pt(wz, side, xb, rb, a0),
                        arch_pt(wz, side, xb, rb, a1),
                        arch_pt(wz, side, xa, ra, a1),
                    ]
                    inside = arch_pt(wz, side, core[0], core[1], am)
                    mat = inner_mat if j >= len(flare) - 2 else flare_mat
                    m.quad_out(mat, pts, inside)
                liner = [
                    arch_pt(wz, side, 0.43, arch_hole_r + 0.004, a0),
                    arch_pt(wz, side, 0.60, arch_hole_r + 0.004, a0),
                    arch_pt(wz, side, 0.60, arch_hole_r + 0.004, a1),
                    arch_pt(wz, side, 0.43, arch_hole_r + 0.004, a1),
                ]
                hub = (side * 0.54, wheel_y, wz)
                m.poly(inner_mat, liner, sub(hub, centroid(liner)))
                wall = [
                    (side * 0.43, wheel_y, wz),
                    arch_pt(wz, side, 0.43, arch_hole_r + 0.004, a0),
                    arch_pt(wz, side, 0.43, arch_hole_r + 0.004, a1),
                ]
                m.poly(inner_mat, wall, (side, 0, 0))
            for a, t_sgn in ((a0_rad, -1), (a1_rad, 1)):
                pts = [arch_pt(wz, side, x, r, a) for x, r in flare]
                tangent = (0.0, math.cos(a) * t_sgn, -math.sin(a) * t_sgn)
                m.poly(flare_mat, pts, tangent)


def add_roundel(m, centre, radius=0.070, aspect=1.25, side=1, ring_mat="trim", fill_mat="decal_white"):
    normal = (side * 1.0, 0.0, 0.0)
    up = (0.0, 1.0, 0.0)
    fwd = (0.0, 0.0, 1.0)
    for mat, r, lift in ((ring_mat, radius + 0.008, -0.003), (fill_mat, radius, 0.0)):
        c = add(centre, scale(normal, lift))
        pts = [
            add(c, add(scale(up, math.cos(2 * math.pi * k / 28) * r),
                       scale(fwd, math.sin(2 * math.pi * k / 28) * r * aspect)))
            for k in range(28)
        ]
        m.poly(mat, pts, normal)


def build_spoked_wheel(materials, wheel_r, half_width, bead_ratio=0.72, spokes=5, twin=True, spoke_width=0.010, dish=0.024, rim_mat="rim", lip_mat="gunmetal", hub_mat="chrome", brake_mat="brake", tyre_mat="tyre", trim_mat="trim"):
    """Left wheel (+X is outer face). Right wheel is its mirror image."""
    m = Mesh(materials)
    h = half_width
    bead = wheel_r * bead_ratio
    sh1 = lerp(bead, wheel_r, 0.32)
    sh2 = lerp(bead, wheel_r, 0.72)
    sh3 = lerp(bead, wheel_r, 0.94)
    tyre = [
        (h - 0.005, bead),
        (h, sh1),
        (h - 0.004, sh2),
        (h - 0.018, sh3),
        (h - 0.050, wheel_r),
        (-h + 0.050, wheel_r),
        (-h + 0.018, sh3),
        (-h + 0.004, sh2),
        (-h, sh1),
        (-h + 0.005, bead),
    ]
    m.lathe_x(tyre_mat, tyre, (0.0, lerp(bead, wheel_r, 0.5)), 32)

    lip_outer = [
        (h - 0.004, bead + 0.002),
        (h - 0.011, bead + 0.006),
        (h - 0.022, bead - 0.005),
    ]
    m.lathe_x(lip_mat, lip_outer, (0.0, bead - 0.025), 32)
    lip_inner = [
        (h - 0.022, bead - 0.005),
        (h - 0.048, bead - 0.015),
        (-h + 0.028, bead - 0.015),
    ]
    m.lathe_x(rim_mat, lip_inner, (0.0, bead - 0.035), 32)

    disc_x = h - 0.084
    disc_r = bead - 0.020
    m.poly(
        brake_mat,
        [(disc_x, disc_r * math.cos(2 * math.pi * i / 24), disc_r * math.sin(2 * math.pi * i / 24)) for i in range(24)],
        (1, 0, 0),
    )
    m.cylinder(trim_mat, lip_mat, (disc_x - 0.002, 0.0, 0.0), (1, 0, 0), 0.068, 0.016, segments=18)
    m.poly(
        trim_mat,
        [(-h + 0.004, (bead + 0.001) * math.cos(2 * math.pi * i / 24), (bead + 0.001) * math.sin(2 * math.pi * i / 24)) for i in range(24)],
        (-1, 0, 0),
    )

    angles = []
    for i in range(spokes):
        base_a = 2 * math.pi * i / float(spokes)
        if twin:
            angles.extend([base_a - 0.19, base_a + 0.19])
        else:
            angles.append(base_a)

    for a in angles:
        ca, sa = math.cos(a), math.sin(a)

        def xf(p, ca=ca, sa=sa):
            x, u, v = p
            d = (u / max(bead, 1e-4)) * dish
            return (x + d, ca * u - sa * v, sa * u + ca * v)

        m.box(rim_mat, (h - 0.066, 0.036, -spoke_width), (h - 0.044, bead - 0.007, spoke_width), xf)

    m.cylinder(rim_mat, rim_mat, (h - 0.078, 0.0, 0.0), (1, 0, 0), 0.048, 0.040, segments=18)
    m.cylinder(hub_mat, hub_mat, (h - 0.042, 0.0, 0.0), (1, 0, 0), 0.026, 0.011, segments=18)
    return m


# ---------------------------------------------------------------- normals and glTF export

def smooth_normals(all_tris, crease_deg=34.0):
    limit = math.cos(math.radians(crease_deg))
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


def write_glb(out_path, materials, nodes_spec, generator_name, crease_deg=34.0):
    mat_index = {m[0]: i for i, m in enumerate(materials)}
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
            normals = smooth_normals([t for _, t in flat], crease_deg=crease_deg)
            primitives = []
            for name, _, _, _, _ in materials:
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
                primitives.append({"attributes": {"POSITION": pos_acc, "NORMAL": nor_acc}, "material": mat_index[name]})
            meshes.append({"name": node_name, "primitives": primitives})
            mesh_cache[key] = len(meshes) - 1
        nodes.append({"name": node_name, "mesh": mesh_cache[key], "translation": list(translation)})

    gltf_materials = []
    for name, colour, metallic, roughness, emissive in materials:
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
        gltf_materials.append(mat)

    gltf = {
        "asset": {"version": "2.0", "generator": generator_name},
        "scene": 0,
        "scenes": [{"nodes": list(range(len(nodes)))}],
        "nodes": nodes,
        "meshes": meshes,
        "accessors": accessors,
        "bufferViews": buffer_views,
        "buffers": [{"byteLength": len(buf)}],
        "materials": gltf_materials,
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
    with open(out_path, "wb") as f:
        f.write(out)
    return len(out)
