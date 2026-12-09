class_name CoupeModel
extends RefCounted

# A boxy eighties rally coupé, built from code: red paint, a white roof and bumpers, round headlights
# set in a black front band, two big spot lamps on the bumper and gold wheels.
# It is laid out like the rally car model (front towards +Z, wheels in the same places, same node
# names), so the vehicle script drives it the same way: "body" pitches, leans and bounces, and the
# four "wheel-*" nodes spin and steer. Surface 0 of the body is the paint, which the livery recolours.
# To sit alongside the rally car every edge is bevelled and smooth shaded, the corners of the body
# are rounded off, and the wheel arches have rounded lips.

const PAINT := Color(0.86, 0.15, 0.19)
const NUMBER_POSITION := Vector3(0.795, 0.55, 0.13)   # race numbers, on roundels on the front doors

const BODY_Y: float = 0.2          # the body node sits this high, as on the rally car
const HALF_WIDTH: float = 0.78
const BELT_Y: float = 0.82
const WHEEL_RADIUS: float = 0.29
const WHEEL_X: float = 0.7
const WHEEL_Z: float = 0.86
const ARCH_RADIUS: float = 0.37
const SILL_Y: float = 0.27

static var materials: Dictionary = {}

static func build() -> Node3D:
	var root := Node3D.new()
	root.name = "Model"

	var body := MeshInstance3D.new()
	body.name = "body"
	body.position = Vector3(0, BODY_Y, 0)
	body.mesh = build_body()
	root.add_child(body)

	var wheel := build_wheel()
	for spot in [["wheel-front-left", 1, 1], ["wheel-front-right", -1, 1], ["wheel-back-left", 1, -1], ["wheel-back-right", -1, -1]]:
		var w := MeshInstance3D.new()
		w.name = spot[0]
		w.mesh = wheel
		w.position = Vector3(WHEEL_X * spot[1], WHEEL_RADIUS, WHEEL_Z * spot[2])
		root.add_child(w)
	return root

# Body

static func build_body() -> ArrayMesh:
	var p := Parts.new()
	p.offset = Vector3(0, BODY_Y, 0)
	p.tool("paint")   # the paint must be surface 0

	# Shell: the side profile (z, y) with both wheel arches cut out and its corners rounded off,
	# pushed out to full width with bevelled edges
	var outline: Array = [[Vector2(1.5, SILL_Y), 0.06]]
	add_arch(outline, WHEEL_Z)
	add_arch(outline, -WHEEL_Z)
	outline.append_array([
		[Vector2(-1.47, SILL_Y), 0.06], [Vector2(-1.5, 0.74), 0.06], [Vector2(-1.45, BELT_Y), 0.06],
		[Vector2(1.36, BELT_Y - 0.01), 0.06], [Vector2(1.5, 0.76), 0.06]])
	p.extrude("paint", round_corners(outline), HALF_WIDTH, 0.04)

	# Rounded lips round the wheel arches
	for z in [WHEEL_Z, -WHEEL_Z]:
		for s in [-1.0, 1.0]:
			p.arch_lip("paint", Vector2(z, SILL_Y), ARCH_RADIUS - 0.01, ARCH_RADIUS + 0.05, HALF_WIDTH - 0.04, HALF_WIDTH + 0.05, s)

	# Cabin: a raked glasshouse with a white roof and dark glass, leaving painted pillars
	var bbl := Vector3(0.72, BELT_Y - 0.02, -1.0)    # bottom back left
	var bfl := Vector3(0.72, BELT_Y - 0.02, 0.56)
	var tbl := Vector3(0.6, 1.19, -0.66)
	var tfl := Vector3(0.6, 1.19, 0.1)
	var bbr := mirror(bbl)
	var bfr := mirror(bfl)
	var tbr := mirror(tbl)
	var tfr := mirror(tfl)
	# Corners in the order hexa() expects: +x, top and front each add 1, 2 and 4 to the index
	p.hexa("paint", [bbr, bbl, tbr, tbl, bfr, bfl, tfr, tfl], 0.05)
	var cabin_centre := Vector3(0, 1.0, -0.25)
	p.panel("white", [tbr, tbl, tfl, tfr], cabin_centre, 0.06, 0.08, 0.94, 0.92)       # roof
	p.panel("glass", [bfr, bfl, tfl, tfr], cabin_centre, 0.07, 0.13, 0.93, 0.89)       # windscreen
	p.panel("glass", [bbl, bbr, tbr, tbl], cabin_centre, 0.07, 0.13, 0.93, 0.89)       # rear window
	for side in [[bbl, bfl, tfl, tbl], [bbr, bfr, tfr, tbr]]:
		p.panel("glass", side, cabin_centre, 0.52, 0.15, 0.93, 0.87)                     # front door window
		p.panel("glass", side, cabin_centre, 0.07, 0.15, 0.47, 0.87)                     # rear door window

	# White skirts and wrap-round bumpers
	p.box("white", Vector3(0, 0.26, 0), Vector3(1.62, 0.12, 0.88), 0.035)
	p.box("white", Vector3(0, 0.3, 1.44), Vector3(1.64, 0.2, 0.28), 0.045)
	p.box("white", Vector3(0, 0.3, -1.44), Vector3(1.64, 0.18, 0.28), 0.045)

	# Front: black band with four round headlights and a split grille, amber indicators below
	p.box("black", Vector3(0, 0.65, 1.505), Vector3(1.46, 0.17, 0.03), 0.012)
	for x in [-0.55, -0.33, 0.33, 0.55]:
		p.cylinder("lamp", Vector3(x, 0.65, 1.52), Parts.ALONG_Z, 0.068, 0.01, 16, 0.012)
	for x in [-0.095, 0.095]:
		p.box("chrome", Vector3(x, 0.65, 1.515), Vector3(0.15, 0.14, 0.02), 0.012)
		p.box("black", Vector3(x, 0.65, 1.525), Vector3(0.11, 0.1, 0.01), 0.004)
	for x in [-0.6, 0.6]:
		p.box("amber", Vector3(x, 0.48, 1.505), Vector3(0.16, 0.05, 0.02), 0.008)

	# Rally spot lamps on the bumper: black pots with domed white covers
	for x in [-0.34, 0.34]:
		p.cylinder("black", Vector3(x, 0.45, 1.595), Parts.ALONG_Z, 0.1, 0.035, 18, 0.015)
		p.cylinder("lamp", Vector3(x, 0.45, 1.635), Parts.ALONG_Z, 0.098, 0.012, 18, 0.03)

	# Rear: tail lights either side of a black panel, and a white wing on the boot
	p.box("black", Vector3(0, 0.67, -1.5), Vector3(0.38, 0.1, 0.03), 0.01)
	for x in [-0.55, 0.55]:
		p.box("tail", Vector3(x, 0.67, -1.5), Vector3(0.36, 0.1, 0.03), 0.012)
		p.box("white", Vector3(x, 0.865, -1.3), Vector3(0.04, 0.09, 0.08), 0.012)
	p.box("white", Vector3(0, 0.92, -1.3), Vector3(1.44, 0.035, 0.22), 0.014)

	# Sides: mirrors, number roundels on the doors, and stripes on the rear quarters
	for s in [-1.0, 1.0]:
		var x: float = HALF_WIDTH * s
		p.box("paint", Vector3(0.8 * s, 0.88, 0.5), Vector3(0.08, 0.065, 0.11), 0.022)
		p.cylinder("black", Vector3(x + 0.003 * s, NUMBER_POSITION.y, NUMBER_POSITION.z), Parts.ALONG_X, 0.115, 0.003, 24, 0.001)
		p.cylinder("white", Vector3(x + 0.006 * s, NUMBER_POSITION.y, NUMBER_POSITION.z), Parts.ALONG_X, 0.1, 0.003, 24, 0.001)
		for y in [0.69, 0.715, 0.74, 0.765]:
			p.box("white", Vector3(x, y, -1.26), Vector3(0.008, 0.012, 0.4), 0.003)

	return p.commit()

# Points round the top of a wheel arch, front to back. Where the arch meets the sill stays sharp:
# a rounding tighter than the bevel would fold the bevel over, and the arch lip hides it anyway.
static func add_arch(outline: Array, centre_z: float) -> void:
	for k in 13:
		var a: float = PI * k / 12.0
		outline.append([Vector2(centre_z + ARCH_RADIUS * cos(a), SILL_Y + ARCH_RADIUS * sin(a)), 0.0])

# Rounds off each outline point that has a radius, with a short curve
static func round_corners(outline: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	var count := outline.size()
	for i in count:
		var p: Vector2 = outline[i][0]
		var r: float = outline[i][1]
		if r <= 0.0:
			out.append(p)
			continue
		var a: Vector2 = outline[(i - 1 + count) % count][0]
		var c: Vector2 = outline[(i + 1) % count][0]
		var d1 := (a - p).normalized()
		var d2 := (c - p).normalized()
		var angle := acos(clampf(d1.dot(d2), -1.0, 1.0))
		var t := minf(r / tan(angle / 2.0), 0.45 * minf(p.distance_to(a), p.distance_to(c)))
		r = t * tan(angle / 2.0)
		# A circular arc, tangent to both edges (its radius must stay wider than the bevel in extrude())
		var centre := p + (d1 + d2).normalized() * (r / sin(angle / 2.0))
		var from := p + d1 * t - centre
		var sweep := from.angle_to(p + d2 * t - centre)
		for k in 5:
			out.append(centre + from.rotated(sweep * k / 4.0))
	return out

static func mirror(v: Vector3) -> Vector3:
	return Vector3(-v.x, v.y, v.z)

static func centroid(points: Array) -> Vector3:
	var sum := Vector3.ZERO
	for v in points:
		sum += v
	return sum / points.size()

# Wheel: a dark tyre with rounded shoulders, and a gold rim: a lip, a dark dish, eight spokes and a hub

static func build_wheel() -> ArrayMesh:
	var p := Parts.new()
	var tyre: Array = [[Vector2(0.17, 0.11), Vector2(0, 1)]]
	for k in 4:   # shoulder, round from the sidewall to the tread
		var a: float = PI / 2.0 - PI / 2.0 * k / 3.0
		tyre.append([Vector2(0.25 + 0.04 * cos(a), 0.07 + 0.04 * sin(a)), Vector2(cos(a), sin(a))])
	for k in 4:
		var a: float = -PI / 2.0 * k / 3.0
		tyre.append([Vector2(0.25 + 0.04 * cos(a), -0.07 + 0.04 * sin(a)), Vector2(cos(a), sin(a))])
	tyre.append([Vector2(0.17, -0.11), Vector2(0, -1)])
	p.lathe("tyre", Vector3.ZERO, Parts.ALONG_X, tyre, 22)

	p.lathe("gold", Vector3.ZERO, Parts.ALONG_X, [
		[Vector2(0.165, 0.095), Vector2(0, 1)], [Vector2(0.18, 0.095), Vector2(0.5, 0.87)],
		[Vector2(0.19, 0.085), Vector2(1, 0.2)], [Vector2(0.19, -0.085), Vector2(1, -0.2)],
		[Vector2(0.18, -0.095), Vector2(0.5, -0.87)], [Vector2(0.165, -0.095), Vector2(0, -1)]], 22)
	p.cylinder("gold_dark", Vector3.ZERO, Parts.ALONG_X, 0.168, 0.07, 22, 0.005)
	for k in 8:
		var a: float = TAU * k / 8.0
		var out := Vector3(0, cos(a), sin(a))
		var basis := Basis(Vector3.RIGHT, out, Vector3(0, -sin(a), cos(a)))
		for x in [-0.08, 0.08]:
			p.box("gold", Vector3(x, 0, 0) + out * 0.11, Vector3(0.02, 0.12, 0.03), 0.008, basis)
	p.cylinder("gold", Vector3.ZERO, Parts.ALONG_X, 0.05, 0.095, 16, 0.015)
	return p.commit()

static func material(key: String) -> StandardMaterial3D:
	if materials.has(key):
		return materials[key]
	var m := StandardMaterial3D.new()
	m.roughness = 0.6
	match key:
		"paint":
			m.albedo_color = PAINT
			m.metallic = 0.26
			m.roughness = 0.22
			m.metallic_specular = 0.78
			m.clearcoat_enabled = true
			m.clearcoat = 1.0
			m.clearcoat_roughness = 0.05
		"white":
			m.albedo_color = Color(0.96, 0.95, 0.93)
			m.roughness = 0.32
			m.clearcoat_enabled = true
			m.clearcoat = 0.85
			m.clearcoat_roughness = 0.08
		"black":
			m.albedo_color = Color(0.08, 0.08, 0.09)
			m.roughness = 0.45
		"glass":
			m.albedo_color = Color(0.08, 0.11, 0.18)
			m.roughness = 0.05
			m.metallic = 0.28
			m.metallic_specular = 0.92
			m.clearcoat_enabled = true
			m.clearcoat = 1.0
			m.clearcoat_roughness = 0.02
		"lamp":
			m.albedo_color = Color(0.98, 0.97, 0.93)
			m.emission_enabled = true
			m.emission = Color(1.0, 0.97, 0.9)
			m.emission_energy_multiplier = 1.15
		"amber":
			m.albedo_color = Color(1.0, 0.5, 0.1)
			m.emission_enabled = true
			m.emission = Color(1.0, 0.45, 0.05)
			m.emission_energy_multiplier = 0.85
		"tail":
			m.albedo_color = Color(0.95, 0.20, 0.18)
			m.emission_enabled = true
			m.emission = Color(1.0, 0.12, 0.08)
			m.emission_energy_multiplier = 1.25
		"chrome":
			m.albedo_color = Color(0.86, 0.88, 0.92)
			m.metallic = 0.90
			m.roughness = 0.14
		"tyre":
			m.albedo_color = Color(0.11, 0.11, 0.13)
			m.roughness = 0.88
		"gold":
			m.albedo_color = Color(0.88, 0.72, 0.40)
			m.metallic = 0.82
			m.roughness = 0.22
		"gold_dark":
			m.albedo_color = Color(0.32, 0.25, 0.14)
			m.metallic = 0.55
			m.roughness = 0.35
	materials[key] = m
	return m

# Mesh building: one surface per material. Flat faces keep one normal; bevels and curves blend
# between the normals either side, which gives the soft, rounded shading of the rally car.

class Parts:
	const ALONG_X := Basis(Vector3(0, 0, 1), -PI / 2)   # turns a Y-axis shape to run along X
	const ALONG_Z := Basis(Vector3(1, 0, 0), PI / 2)
	# Faces of a six-sided solid; corner i is +x when i & 1, top when i & 2, front when i & 4
	const HEXA_FACES := [[0, 2, 6, 4], [1, 3, 7, 5], [0, 1, 5, 4], [2, 3, 7, 6], [0, 1, 3, 2], [4, 5, 7, 6]]

	var tools: Dictionary = {}
	var order: Array[String] = []
	var offset := Vector3.ZERO   # taken off every vertex (the body node's own height)

	func tool(key: String) -> SurfaceTool:
		if not tools.has(key):
			var st := SurfaceTool.new()
			st.begin(Mesh.PRIMITIVE_TRIANGLES)
			tools[key] = st
			order.append(key)
		return tools[key]

	# A triangle with a normal per corner, wound to face the given outward direction
	func tri_n(key: String, points: Array, normals: Array, outward: Vector3) -> void:
		var a: Vector3 = points[0]
		var b: Vector3 = points[1]
		var c: Vector3 = points[2]
		var nb: Vector3 = normals[1]
		var nc: Vector3 = normals[2]
		var face := (b - a).cross(c - a)
		if face.length_squared() < 1e-12:
			return
		if face.dot(outward) < 0.0:
			var t := b
			b = c
			c = t
			var tn := nb
			nb = nc
			nc = tn
		var st := tool(key)
		# Godot's front faces wind clockwise seen from outside
		st.set_normal(normals[0].normalized())
		st.add_vertex(a - offset)
		st.set_normal(nc.normalized())
		st.add_vertex(c - offset)
		st.set_normal(nb.normalized())
		st.add_vertex(b - offset)

	func quad_n(key: String, points: Array, normals: Array, outward: Vector3) -> void:
		tri_n(key, [points[0], points[1], points[2]], [normals[0], normals[1], normals[2]], outward)
		tri_n(key, [points[0], points[2], points[3]], [normals[0], normals[2], normals[3]], outward)

	func quad(key: String, a: Vector3, b: Vector3, c: Vector3, d: Vector3, outward: Vector3) -> void:
		var n := outward.normalized()
		quad_n(key, [a, b, c, d], [n, n, n, n], outward)

	# A six-sided solid with bevelled edges. Each face is drawn shrunk by the bevel, and strips
	# and corner triangles join the faces, shaded from one face's normal to the next.
	func hexa(key: String, corners: Array, bevel: float) -> void:
		var centre := CoupeModel.centroid(corners)
		var normals: Array[Vector3] = []
		var inset: Array[Dictionary] = []
		for f in HEXA_FACES:
			var face_points: Array = [corners[f[0]], corners[f[1]], corners[f[2]], corners[f[3]]]
			var n: Vector3 = (face_points[1] - face_points[0]).cross(face_points[3] - face_points[0]).normalized()
			if n.dot(CoupeModel.centroid(face_points) - centre) < 0.0:
				n = -n
			normals.append(n)
			var moved := {}
			for k in 4:
				var v: Vector3 = corners[f[k]]
				var prev: Vector3 = corners[f[(k + 3) % 4]]
				var next: Vector3 = corners[f[(k + 1) % 4]]
				moved[f[k]] = v + bevel * ((prev - v).normalized() + (next - v).normalized())
			inset.append(moved)
			quad_n(key, [moved[f[0]], moved[f[1]], moved[f[2]], moved[f[3]]], [n, n, n, n], n)
		for a in 6:
			for b in range(a + 1, 6):
				var shared: Array = []
				for v in HEXA_FACES[a]:
					if v in HEXA_FACES[b]:
						shared.append(v)
				if shared.size() == 2:
					var v: int = shared[0]
					var w: int = shared[1]
					quad_n(key, [inset[a][v], inset[a][w], inset[b][w], inset[b][v]],
						[normals[a], normals[a], normals[b], normals[b]], normals[a] + normals[b])
		for v in 8:
			var points: Array = []
			var ns: Array = []
			for f in 6:
				if v in HEXA_FACES[f]:
					points.append(inset[f][v])
					ns.append(normals[f])
			tri_n(key, points, ns, ns[0] + ns[1] + ns[2])

	func box(key: String, centre: Vector3, size: Vector3, bevel: float, basis := Basis.IDENTITY) -> void:
		var h := size / 2.0
		var corners: Array = []
		for i in 8:
			var corner := Vector3(1 if i & 1 else -1, 1 if i & 2 else -1, 1 if i & 4 else -1)
			corners.append(centre + basis * (corner * h))
		hexa(key, corners, minf(bevel, 0.45 * minf(size.x, minf(size.y, size.z))))

	# A shape turned round the basis' Y axis: each profile point is [Vector2(radius, height),
	# Vector2(normal outwards, normal along the axis)]
	func lathe(key: String, centre: Vector3, basis: Basis, profile: Array, segments: int) -> void:
		var axis := basis.y
		for k in segments:
			var a0: float = TAU * k / segments
			var a1: float = TAU * (k + 1) / segments
			var d0 := basis * Vector3(cos(a0), 0, sin(a0))
			var d1 := basis * Vector3(cos(a1), 0, sin(a1))
			for i in profile.size() - 1:
				var p: Vector2 = profile[i][0]
				var q: Vector2 = profile[i + 1][0]
				var np: Vector2 = profile[i][1]
				var nq: Vector2 = profile[i + 1][1]
				var points: Array = [centre + d0 * p.x + axis * p.y, centre + d1 * p.x + axis * p.y,
					centre + d1 * q.x + axis * q.y, centre + d0 * q.x + axis * q.y]
				var normals: Array = [d0 * np.x + axis * np.y, d1 * np.x + axis * np.y,
					d1 * nq.x + axis * nq.y, d0 * nq.x + axis * nq.y]
				quad_n(key, points, normals, normals[0] + normals[1] + normals[2] + normals[3])

	# A capped cylinder with bevelled rims: its axis is the basis' Y, half_length either side
	func cylinder(key: String, centre: Vector3, basis: Basis, radius: float, half_length: float, segments: int, bevel: float) -> void:
		bevel = clampf(bevel, 0.0005, minf(radius, half_length) * 0.9)
		lathe(key, centre, basis, [
			[Vector2(0, half_length), Vector2(0, 1)], [Vector2(radius - bevel, half_length), Vector2(0, 1)],
			[Vector2(radius, half_length - bevel), Vector2(1, 0)], [Vector2(radius, -half_length + bevel), Vector2(1, 0)],
			[Vector2(radius - bevel, -half_length), Vector2(0, -1)], [Vector2(0, -half_length), Vector2(0, -1)]], segments)

	# A side outline in (z, y), pushed out to +-half_width across the car with bevelled edges
	func extrude(key: String, outline: PackedVector2Array, half_width: float, bevel: float) -> void:
		var count := outline.size()
		var clockwise := Geometry2D.is_polygon_clockwise(outline)
		var edge_normals: Array[Vector2] = []
		for i in count:
			var d := outline[(i + 1) % count] - outline[i]
			edge_normals.append((Vector2(-d.y, d.x) if clockwise else Vector2(d.y, -d.x)).normalized())
		var vertex_normals: Array[Vector3] = []
		var inset := PackedVector2Array()
		for i in count:
			var n1 := edge_normals[(i - 1 + count) % count]
			var n2 := edge_normals[i]
			var n := (n1 + n2).normalized()
			vertex_normals.append(Vector3(0, n.y, n.x))
			inset.append(outline[i] - bevel * (n1 + n2) / (1.0 + n1.dot(n2)))
		var inner := half_width - bevel
		for i in count:
			var j := (i + 1) % count
			var a := outline[i]
			var b := outline[j]
			var na := vertex_normals[i]
			var nb := vertex_normals[j]
			var out := Vector3(0, edge_normals[i].y, edge_normals[i].x)
			quad_n(key, [Vector3(-inner, a.y, a.x), Vector3(-inner, b.y, b.x), Vector3(inner, b.y, b.x), Vector3(inner, a.y, a.x)],
				[na, nb, nb, na], out)
			for s in [-1.0, 1.0]:
				var side := Vector3(s, 0, 0)
				quad_n(key, [Vector3(s * inner, a.y, a.x), Vector3(s * inner, b.y, b.x),
					Vector3(s * half_width, inset[j].y, inset[j].x), Vector3(s * half_width, inset[i].y, inset[i].x)],
					[na, nb, side, side], out + side)
		var indices := Geometry2D.triangulate_polygon(inset)
		if indices.is_empty():
			push_error("CoupeModel: could not fill the side of the body")
		for i in range(0, indices.size(), 3):
			for s in [-1.0, 1.0]:
				var points: Array = []
				for k in 3:
					var q := inset[indices[i + k]]
					points.append(Vector3(s * half_width, q.y, q.x))
				tri_n(key, points, [Vector3(s, 0, 0), Vector3(s, 0, 0), Vector3(s, 0, 0)], Vector3(s, 0, 0))

	# A rounded lip following a wheel arch on one side (side = +-1): it runs from inner_radius to
	# outer_radius round the arch centre (z, y), and from x_in to x_out across the car
	func arch_lip(key: String, centre: Vector2, inner_radius: float, outer_radius: float, x_in: float, x_out: float, side: float) -> void:
		# Cross-section (radial, across), rounded on its outer corners
		var r := 0.022
		var section: Array = [[Vector2(inner_radius, x_in), Vector2(-1, 0)], [Vector2(inner_radius, x_out - r), Vector2(-1, 0)]]
		for k in range(1, 4):
			var a: float = PI - PI / 2.0 * k / 3.0
			section.append([Vector2(inner_radius + r + r * cos(a), x_out - r + r * sin(a)), Vector2(cos(a), sin(a))])
		for k in range(0, 4):
			var a: float = PI / 2.0 - PI / 2.0 * k / 3.0
			section.append([Vector2(outer_radius - r + r * cos(a), x_out - r + r * sin(a)), Vector2(cos(a), sin(a))])
		section.append([Vector2(outer_radius, x_in), Vector2(1, 0)])
		var place := func(q: Vector2, angle: float) -> Vector3:
			return Vector3(side * q.y, centre.y + q.x * sin(angle), centre.x + q.x * cos(angle))
		var turn := func(n: Vector2, angle: float) -> Vector3:
			return Vector3(side * n.y, n.x * sin(angle), n.x * cos(angle))
		var steps := 18
		var start := -0.1
		var end := PI + 0.1
		for k in steps:
			var a0: float = lerpf(start, end, float(k) / steps)
			var a1: float = lerpf(start, end, float(k + 1) / steps)
			for i in section.size() - 1:
				var p: Vector2 = section[i][0]
				var q: Vector2 = section[i + 1][0]
				var np: Vector2 = section[i][1]
				var nq: Vector2 = section[i + 1][1]
				var normals: Array = [turn.call(np, a0), turn.call(np, a1), turn.call(nq, a1), turn.call(nq, a0)]
				quad_n(key, [place.call(p, a0), place.call(p, a1), place.call(q, a1), place.call(q, a0)], normals,
					normals[0] + normals[1] + normals[2] + normals[3])
		# Close the two ends
		for end_angle in [start, end]:
			var tangent := Vector3(0, cos(end_angle), -sin(end_angle)) * (-1.0 if end_angle == start else 1.0)
			var mid: Vector3 = place.call(Vector2((inner_radius + outer_radius) / 2.0, (x_in + x_out) / 2.0), end_angle)
			for i in section.size():
				var p: Vector3 = place.call(section[i][0], end_angle)
				var q: Vector3 = place.call(section[(i + 1) % section.size()][0], end_angle)
				tri_n(key, [mid, p, q], [tangent, tangent, tangent], tangent)

	# An inset panel laid just over a four-cornered face: corners go round the face, the first edge
	# runs along u and the last back down v, and (u0, v0)-(u1, v1) picks out the part to cover
	func panel(key: String, corners: Array, inside: Vector3, u0: float, v0: float, u1: float, v1: float) -> void:
		var spot := func(u: float, v: float) -> Vector3:
			return corners[0].lerp(corners[1], u).lerp(corners[3].lerp(corners[2], u), v)
		var outward: Vector3 = (corners[1] - corners[0]).cross(corners[3] - corners[0]).normalized()
		if outward.dot(CoupeModel.centroid(corners) - inside) < 0.0:
			outward = -outward
		var lift := outward * 0.005
		quad(key, spot.call(u0, v0) + lift, spot.call(u1, v0) + lift, spot.call(u1, v1) + lift, spot.call(u0, v1) + lift, outward)

	func commit() -> ArrayMesh:
		var mesh := ArrayMesh.new()
		for key in order:
			var st: SurfaceTool = tools[key]
			st.set_material(CoupeModel.material(key))
			st.commit(mesh)
		return mesh
