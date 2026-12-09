class_name StageBuilder
extends Node3D

# Builds a long track when the scene loads:
#   - lays the tarmac tiles into the GridMap from a route string, one letter per tile
#   - joins the two open ends of the tarmac with a gravel rally stage that follows a smooth curve
#     through the given control points, with a jump, wooden fences, trees, rocks and hay bales
#   - fills the rest of the grid with forest
#   - gives the AI car its waypoints (tarmac tile centres, then points along the gravel)
# Cars ask is_gravel() each frame to know when they are on the loose surface.

const TILE: float = 7.4925             # one grid cell in world units (cell size 9.99, GridMap scale 0.75)
const ROAD_HALF: float = 3.375         # half the tarmac width between the walls
const VISUAL_Y: float = -0.115         # tile ground sits this far below the physics floor

const ITEM_FOREST := 1
const ITEM_TENTS := 2
const ITEM_CORNER := 3
const ITEM_FINISH := 4
const ITEM_STRAIGHT := 6

const DIRS := {"N": Vector2i(0, -1), "S": Vector2i(0, 1), "E": Vector2i(1, 0), "W": Vector2i(-1, 0)}
const OPPOSITE := {"N": "S", "S": "N", "E": "W", "W": "E"}
# GridMap orientation for a corner joining two sides, and for straights along each axis
const CORNER_ROT := {"WS": 0, "SW": 0, "ES": 16, "SE": 16, "WN": 22, "NW": 22, "EN": 10, "NE": 10}

# Palette (sRGB), matched to the tile colour map
const GRASS := Color(0.196, 0.51, 0.376)
const VERGE := Color(0.42, 0.47, 0.32)
const GRAVEL_EDGE := Color(0.66, 0.47, 0.34)
const GRAVEL := Color(0.80, 0.58, 0.42)
const GRAVEL_CROWN := Color(0.84, 0.63, 0.47)
const RUT := Color(0.62, 0.42, 0.29)
const PACKED_EARTH := Color(0.50, 0.31, 0.20)
const WOOD_DARK := Color(0.45, 0.28, 0.18)
const WOOD_LIGHT := Color(0.78, 0.58, 0.40)
const PINE := [Color(0.216, 0.588, 0.427), Color(0.18, 0.52, 0.38), Color(0.25, 0.63, 0.45)]
const TRUNK := Color(0.69, 0.376, 0.255)
const ROCK := Color(0.64, 0.62, 0.60)
const STRAW := Color(0.98, 0.78, 0.36)
const TWINE := Color(0.62, 0.45, 0.22)
const PINE_CROWN: float = 1.35   # radius of a pine's lowest tier at scale 1

@export var grid_map: GridMap
@export var ai_vehicle: Vehicle

@export_group("Tarmac")
@export var start_cell := Vector2i(0, -3)
## One letter per tile (N, S, E or W): the direction the track leaves that tile
@export var route := "SSSSSSWWSWWWNNNNNENWNN"
@export var finish_index: int = 2

@export_group("Gravel")
## Control points between the tarmac exit and the tarmac entry (x, z)
@export var gravel_points := PackedVector2Array()
@export var jump_point := Vector2.ZERO
@export var jump_height: float = 1.1
@export var gravel_half_width: float = 4.3

@export_group("Scenery")
@export var scenery_cells := Rect2i(-10, -11, 17, 19)
@export var scenery_seed: int = 7

var tile_cells: Array[Vector2i] = []
var path: PackedVector3Array = PackedVector3Array()     # gravel centre line, one point per metre
var path_s: PackedFloat32Array = PackedFloat32Array()   # distance along the gravel at each point
var length: float = 0.0
var jump_s: float = -100.0
var bounds: AABB
var rng := RandomNumberGenerator.new()

func _enter_tree() -> void:
	add_to_group("gravel_stage")

func _ready() -> void:
	rng.seed = scenery_seed
	lay_tarmac()
	build_gravel_path()
	fill_scenery()
	build_gravel_surface()
	build_jump_collision()
	build_fences()
	build_trees_and_rocks()
	build_stage_gate()
	build_jump_signs()
	if ai_vehicle != null:
		ai_vehicle.waypoints = make_waypoints()
		build_ai_line()

# Tarmac

func cell_centre(cell: Vector2i) -> Vector3:
	return Vector3((cell.x + 0.5) * TILE, 0.0, (cell.y + 0.5) * TILE)

func dir3(letter: String) -> Vector3:
	var d: Vector2i = DIRS[letter]
	return Vector3(d.x, 0, d.y)

func lay_tarmac() -> void:
	var cell := start_cell
	for i in route.length():
		var out_dir: String = route[i]
		var in_dir: String = route[i - 1] if i > 0 else route[0]
		var item: int = ITEM_STRAIGHT
		var rot: int = 0 if out_dir in ["N", "S"] else 22
		if in_dir != out_dir:
			item = ITEM_CORNER
			rot = CORNER_ROT[OPPOSITE[in_dir] + out_dir]
		elif i == finish_index:
			item = ITEM_FINISH
		grid_map.set_cell_item(Vector3i(cell.x, 0, cell.y), item, rot)
		tile_cells.append(cell)
		cell += DIRS[out_dir]

func finish_position() -> Vector3:
	return cell_centre(tile_cells[finish_index])

# Gravel centre line: a Catmull-Rom curve from the tarmac exit, through the control points, to the
# tarmac entry, resampled to one point per metre

func build_gravel_path() -> void:
	var last: Vector2i = tile_cells[tile_cells.size() - 1]
	var exit_dir: Vector3 = dir3(route[route.length() - 1])
	var entry_dir: Vector3 = dir3(route[0])
	var start: Vector3 = cell_centre(last) + exit_dir * TILE * 0.5
	var finish: Vector3 = cell_centre(tile_cells[0]) - entry_dir * TILE * 0.5

	var pts: Array[Vector3] = [start - exit_dir * 6.0, start]
	for p in gravel_points:
		pts.append(Vector3(p.x, 0, p.y))
	pts.append(finish)
	pts.append(finish + entry_dir * 6.0)

	var dense: Array[Vector3] = []
	for j in range(1, pts.size() - 2):
		for k in 40:
			dense.append(catmull_rom(pts[j - 1], pts[j], pts[j + 1], pts[j + 2], k / 40.0))
	dense.append(finish)

	# Resample by arc length
	path.append(dense[0])
	path_s.append(0.0)
	var travelled: float = 0.0
	var next_mark: float = 1.0
	for i in range(1, dense.size()):
		var a: Vector3 = dense[i - 1]
		var seg: float = a.distance_to(dense[i])
		while travelled + seg >= next_mark:
			path.append(a.lerp(dense[i], (next_mark - travelled) / seg))
			path_s.append(next_mark)
			next_mark += 1.0
		travelled += seg
	length = travelled
	if path[path.size() - 1].distance_to(finish) > 0.05:
		path.append(finish)
		path_s.append(length)

	var jump := Vector3(jump_point.x, 0, jump_point.y)
	if jump_point != Vector2.ZERO:
		jump_s = path_s[nearest_index(jump)]

	bounds = AABB(path[0], Vector3.ZERO)
	for p in path:
		bounds = bounds.expand(p)
	bounds = bounds.grow(gravel_half_width + 4.0)

func catmull_rom(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: float) -> Vector3:
	var t2: float = t * t
	var t3: float = t2 * t
	return 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3)

func tangent_at(i: int) -> Vector3:
	var a: Vector3 = path[maxi(i - 1, 0)]
	var b: Vector3 = path[mini(i + 1, path.size() - 1)]
	return (b - a).normalized()

func nearest_index(p: Vector3) -> int:
	var best: int = 0
	var best_d: float = INF
	for i in path.size():
		var d: float = Vector2(path[i].x - p.x, path[i].z - p.z).length_squared()
		if d < best_d:
			best_d = d
			best = i
	return best

func distance_to_path(p: Vector3) -> float:
	var best_d: float = INF
	for q in path:
		best_d = minf(best_d, Vector2(q.x - p.x, q.z - p.z).length_squared())
	return sqrt(best_d)

# Road half width: the tarmac width where the gravel joins it, widening out on the stage
func half_width_at(s: float) -> float:
	var ramp: float = smoothstep(0.0, 10.0, s) * smoothstep(0.0, 10.0, length - s)
	return lerpf(ROAD_HALF, gravel_half_width, ramp)

# The jump: a crest with a gentle run-up and a steeper drop-off
const JUMP_UP: float = 5.0
const JUMP_DOWN: float = 3.0

func height_at(s: float) -> float:
	var d: float = s - jump_s
	var t: float = -d / JUMP_UP if d < 0.0 else d / JUMP_DOWN
	if t >= 1.0:
		return 0.0
	return jump_height * pow(1.0 - t * t, 2.0)

# The crest covers the road and fences, then slopes back down to the grass outside them
func lateral_factor(offset: float, w: float) -> float:
	return 1.0 - smoothstep(w + 0.8, w + 3.0, absf(offset))

# For cars: true when this point is on the gravel
func is_gravel(p: Vector3) -> bool:
	if not bounds.has_point(Vector3(p.x, bounds.position.y + 0.01, p.z)):
		return false
	var i: int = nearest_index(p)
	return Vector2(path[i].x - p.x, path[i].z - p.z).length() < half_width_at(path_s[i]) + 0.5

# AI route: tarmac tiles after the finish, then the gravel, then the tiles up to the finish

func make_waypoints() -> PackedVector3Array:
	var wps := PackedVector3Array()
	for i in range(finish_index + 1, tile_cells.size()):
		wps.append(cell_centre(tile_cells[i]))
	var count: int = maxi(int(round(length / 7.0)), 2)
	for k in range(1, count):
		wps.append(path[nearest_index_s(length * k / count)])
	for i in range(0, finish_index + 1):
		wps.append(cell_centre(tile_cells[i]))
	return wps

func build_ai_line() -> void:
	var route := PackedVector3Array()
	for cell in tile_cells:
		route.append(cell_centre(cell))
	for i in range(0, path.size(), 2):
		route.append(path[i] + Vector3.UP * height_at(path_s[i]))
	var rounded := DrivingLine.new(DrivingLine.round_tile_corners(route), true)
	var samples := maxi(roundi(rounded.length / 2.4), 8)
	var spacing := rounded.length / samples
	var centres := PackedVector3Array()
	var directions := PackedVector3Array()
	var limits := PackedVector2Array()
	for i in samples:
		var s := i * spacing
		var point := rounded.point_at(s)
		var tangent := rounded.point_at(s + spacing) - rounded.point_at(s - spacing)
		centres.append(point)
		directions.append(tangent.cross(Vector3.UP).normalized())
		var limit := 0.0
		if is_gravel(point):
			var along := path_s[nearest_index(point)]
			var join_clearance := smoothstep(0.0, 8.0, minf(along, length - along))
			limit = maxf(half_width_at(along) - 1.4, 0.0) * join_clearance
		limits.append(Vector2(-limit, limit))
	ai_vehicle.set_ai_line(centres, DrivingLine.smooth_loop(centres, directions, limits))

func nearest_index_s(s: float) -> int:
	return clampi(int(round(s)), 0, path.size() - 1)

# Scenery: forest on every free cell that the gravel does not pass through

func fill_scenery() -> void:
	var taken := {}
	for c in tile_cells:
		taken[c] = true
	for x in range(scenery_cells.position.x, scenery_cells.end.x):
		for z in range(scenery_cells.position.y, scenery_cells.end.y):
			var cell := Vector2i(x, z)
			if taken.has(cell) or cell_near_gravel(cell):
				continue
			var item: int = ITEM_FOREST
			var roll: float = rng.randf()
			if roll < 0.06 and next_to_tarmac(cell, taken):
				item = ITEM_TENTS
			var rot: int = [0, 10, 16, 22][rng.randi() % 4]
			grid_map.set_cell_item(Vector3i(x, 0, z), item, rot)

func next_to_tarmac(cell: Vector2i, taken: Dictionary) -> bool:
	for d in DIRS.values():
		if taken.has(cell + d):
			return true
	return false

# True when a point is within `margin` of any tarmac tile
func near_tarmac(p: Vector3, margin: float, taken: Dictionary) -> bool:
	var cell := Vector2i(floori(p.x / TILE), floori(p.z / TILE))
	var q := Vector2(p.x, p.z)
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var c := cell + Vector2i(dx, dz)
			if not taken.has(c):
				continue
			var lo := Vector2(c.x * TILE, c.y * TILE)
			if q.distance_to(q.clamp(lo, lo + Vector2(TILE, TILE))) < margin:
				return true
	return false

func cell_near_gravel(cell: Vector2i) -> bool:
	var lo := Vector2(cell.x * TILE, cell.y * TILE)
	var hi := lo + Vector2(TILE, TILE)
	for i in path.size():
		var q := Vector2(path[i].x, path[i].z)
		var nearest := q.clamp(lo, hi)
		if q.distance_to(nearest) < half_width_at(path_s[i]) + 3.2:
			return true
	return false

# Gravel surface: a ribbon along the path, with darker wheel ruts, a pale crown, loose edges and a
# grassy verge, all in vertex colours so it blends into the grass

func gravel_material() -> Material:
	return TrackMaterials.road_material("", Color(1.0, 0.78, 0.15))

func flat_material() -> Material:
	return TrackMaterials.structure_material("", Color(1.0, 0.78, 0.15))

# Cross-section across the road: offset from the centre line and colour
func cross_section(w: float) -> Array:
	return [
		[-(w + 3.0), GRASS], [-(w + 1.4), VERGE], [-(w + 0.4), GRAVEL_EDGE], [-w * 0.6, GRAVEL],
		[-1.1, GRAVEL], [-0.72, RUT], [-0.35, GRAVEL], [0.0, GRAVEL_CROWN], [0.35, GRAVEL], [0.72, RUT],
		[1.1, GRAVEL], [w * 0.6, GRAVEL], [w + 0.4, GRAVEL_EDGE], [w + 1.4, VERGE], [w + 3.0, GRASS],
	]

func section_points(i: int, visual: bool) -> Array:
	var s: float = path_s[i]
	var w: float = half_width_at(s)
	var right: Vector3 = tangent_at(i).cross(Vector3.UP).normalized()
	var h: float = height_at(s)
	var out: Array = []
	for entry in cross_section(w):
		var offset: float = entry[0]
		var p: Vector3 = path[i] + right * offset
		p.y = h * lateral_factor(offset, w) + (VISUAL_Y if visual else 0.0)
		# The crest is packed darker earth, so the jump stands out
		var colour: Color = entry[1]
		if h > 0.0 and colour != GRASS:
			colour = colour.lerp(PACKED_EARTH, 0.8 * sqrt(h / jump_height))
		out.append([p, colour])
	return out

func build_gravel_surface() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var prev: Array = section_points(0, true)
	for i in range(1, path.size()):
		var cur: Array = section_points(i, true)
		for k in prev.size() - 1:
			var quad := [prev[k], prev[k + 1], cur[k + 1], cur[k]]
			var u0: float = absf(cross_section(half_width_at(path_s[i - 1]))[k][0]) / maxf(half_width_at(path_s[i - 1]), 1.0)
			var u1: float = absf(cross_section(half_width_at(path_s[i - 1]))[k + 1][0]) / maxf(half_width_at(path_s[i - 1]), 1.0)
			var uvs := [Vector2(u0, path_s[i - 1]), Vector2(u1, path_s[i - 1]), Vector2(u1, path_s[i]), Vector2(u0, path_s[i])]
			for idx in [0, 2, 1, 0, 3, 2]:
				var v: Array = quad[idx]
				st.set_color(v[1])
				st.set_uv(uvs[idx])
				st.set_uv2(Vector2(0.25, 0.0))   # gravel surface
				st.add_vertex(v[0])
		prev = cur
	st.generate_normals()
	st.index()
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = "GravelSurface"
	mesh_instance.mesh = st.commit()
	mesh_instance.material_override = gravel_material()
	mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mesh_instance)

	# Textured grass floor under the whole stage, for the cells that have no tile
	var floor_size := Vector2(scenery_cells.size.x + 8, scenery_cells.size.y + 8) * TILE
	var fst := SurfaceTool.new()
	fst.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hx: float = floor_size.x * 0.5
	var hz: float = floor_size.y * 0.5
	var fpts := [Vector3(-hx, 0, -hz), Vector3(hx, 0, -hz), Vector3(hx, 0, hz), Vector3(-hx, 0, hz)]
	for idx in [0, 1, 2, 0, 2, 3]:
		fst.set_color(GRASS)
		fst.set_normal(Vector3.UP)
		fst.add_vertex(fpts[idx])
	var floor := MeshInstance3D.new()
	floor.name = "GrassFloor"
	floor.mesh = fst.commit()
	floor.material_override = TrackMaterials.terrain_material("", Color(1.0, 0.78, 0.15))
	floor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var centre: Vector2 = (Vector2(scenery_cells.position) + Vector2(scenery_cells.size) * 0.5) * TILE
	floor.position = Vector3(centre.x, VISUAL_Y - 0.02, centre.y)
	add_child(floor)

# The jump needs real collision; everywhere else the flat floor carries the cars
func build_jump_collision() -> void:
	if jump_s < 0.0:
		return
	var faces := PackedVector3Array()
	var first: int = maxi(nearest_index_s(jump_s - JUMP_UP - 1.0), 0)
	var last: int = mini(nearest_index_s(jump_s + JUMP_DOWN + 1.0), path.size() - 1)
	var prev: Array = section_points(first, false)
	for i in range(first + 1, last + 1):
		var cur: Array = section_points(i, false)
		for k in prev.size() - 1:
			faces.append_array([prev[k][0], cur[k + 1][0], prev[k + 1][0]])
			faces.append_array([prev[k][0], cur[k][0], cur[k + 1][0]])
		prev = cur
	var shape := ConcavePolygonShape3D.new()
	shape.set_faces(faces)
	shape.backface_collision = true
	var body := StaticBody3D.new()
	body.name = "JumpCollision"
	body.add_to_group("ramp_surface")
	var collider := CollisionShape3D.new()
	collider.shape = shape
	body.add_child(collider)
	add_child(body)

# Wooden post-and-rail fences on both sides of the gravel, with solid collision

func build_fences() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var body := StaticBody3D.new()
	body.name = "Fences"
	add_child(body)
	for side in [-1.0, 1.0]:
		var posts: Array[Vector3] = []
		var s: float = 0.0
		while s <= length:
			var i: int = nearest_index_s(s)
			var w: float = half_width_at(path_s[i])
			var right: Vector3 = tangent_at(i).cross(Vector3.UP).normalized()
			var p: Vector3 = path[i] + right * side * (w + 0.35)
			p.y = height_at(path_s[i])
			posts.append(p)
			s += 2.4
		for k in posts.size():
			var p: Vector3 = posts[k]
			add_box(st, Transform3D(Basis(), p + Vector3(0, VISUAL_Y + 0.5, 0)), Vector3(0.16, 1.1, 0.16), WOOD_DARK)
			if k == 0:
				continue
			var a: Vector3 = posts[k - 1]
			var span: Vector3 = p - a
			var flat := Vector3(span.x, 0, span.z)
			var basis := Basis.looking_at(span.normalized(), Vector3.UP)
			for rail_y in [0.42, 0.82]:
				var mid: Vector3 = (a + p) * 0.5 + Vector3(0, VISUAL_Y + rail_y, 0)
				add_box(st, Transform3D(basis, mid), Vector3(0.07, 0.12, span.length() + 0.1), WOOD_LIGHT)
			var shape := BoxShape3D.new()
			shape.size = Vector3(0.3, 2.6, flat.length() + 0.3)
			var collider := CollisionShape3D.new()
			collider.shape = shape
			collider.transform = Transform3D(Basis.looking_at(flat.normalized(), Vector3.UP), (a + p) * 0.5 + Vector3(0, 1.0, 0))
			body.add_child(collider)
	st.generate_normals()
	st.index()
	var fences := MeshInstance3D.new()
	fences.name = "FenceMesh"
	fences.mesh = st.commit()
	fences.material_override = flat_material()
	add_child(fences)

# The helpers below wind every triangle clockwise seen from outside, which is Godot's front face.

# Box with flat faces, transformed, in one colour
func add_box(st: SurfaceTool, xform: Transform3D, size: Vector3, colour: Color) -> void:
	var h: Vector3 = size * 0.5
	var corners: Array[Vector3] = []
	for c in [Vector3(-1, -1, -1), Vector3(1, -1, -1), Vector3(1, 1, -1), Vector3(-1, 1, -1),
			Vector3(-1, -1, 1), Vector3(1, -1, 1), Vector3(1, 1, 1), Vector3(-1, 1, 1)]:
		corners.append(xform * (c * h))
	var faces := [[0, 3, 2, 1], [4, 5, 6, 7], [0, 4, 7, 3], [1, 2, 6, 5], [3, 7, 6, 2], [0, 1, 5, 4]]
	st.set_color(colour)
	for f in faces:
		for idx in [0, 2, 1, 0, 3, 2]:
			st.add_vertex(corners[f[idx]])

# Low-poly cone (or cylinder when top_radius > 0) along +Y
func add_cone(st: SurfaceTool, base: Vector3, radius: float, top_radius: float, height: float, sides: int, colour: Color) -> void:
	st.set_color(colour)
	var top := base + Vector3(0, height, 0)
	for k in sides:
		var a0: float = TAU * k / sides
		var a1: float = TAU * (k + 1) / sides
		var d0 := Vector3(cos(a0), 0, sin(a0))
		var d1 := Vector3(cos(a1), 0, sin(a1))
		var b0: Vector3 = base + d0 * radius
		var b1: Vector3 = base + d1 * radius
		if top_radius <= 0.0:
			st.add_vertex(b0); st.add_vertex(b1); st.add_vertex(top)
		else:
			var t0: Vector3 = top + d0 * top_radius
			var t1: Vector3 = top + d1 * top_radius
			st.add_vertex(b0); st.add_vertex(t1); st.add_vertex(t0)
			st.add_vertex(b0); st.add_vertex(b1); st.add_vertex(t1)
		# underside, so cones read from low camera angles too
		st.add_vertex(b0); st.add_vertex(base); st.add_vertex(b1)

func add_pine(st: SurfaceTool, at: Vector3, scale_by: float) -> void:
	var colour: Color = PINE[rng.randi() % PINE.size()]
	var sides: int = 7
	add_cone(st, at, 0.18 * scale_by, 0.14 * scale_by, 0.9 * scale_by, 6, TRUNK)
	var y: float = 0.6 * scale_by
	var r: float = PINE_CROWN * scale_by
	for tier in 3:
		add_cone(st, at + Vector3(0, y, 0), r, 0.0, 1.5 * scale_by, sides, colour.darkened(0.04 * tier))
		y += 0.85 * scale_by
		r *= 0.74

func add_rock(st: SurfaceTool, at: Vector3, size: Vector3, colour: Color) -> void:
	# A squashed, jittered octahedron-ish lump
	var top := at + Vector3(rng.randf_range(-0.1, 0.1), size.y, rng.randf_range(-0.1, 0.1))
	var ring: Array[Vector3] = []
	var sides: int = 7
	var spin: float = rng.randf() * TAU
	for k in sides:
		var a: float = spin + TAU * k / sides
		var r: float = rng.randf_range(0.75, 1.1)
		ring.append(at + Vector3(cos(a) * size.x * r, size.y * rng.randf_range(0.45, 0.7), sin(a) * size.z * r))
	st.set_color(colour)
	for k in sides:
		var a: Vector3 = ring[k]
		var b: Vector3 = ring[(k + 1) % sides]
		st.add_vertex(a); st.add_vertex(b); st.add_vertex(top)
		var a_low := Vector3(a.x, at.y, a.z)
		var b_low := Vector3(b.x, at.y, b.z)
		st.add_vertex(a_low); st.add_vertex(b); st.add_vertex(a)
		st.add_vertex(a_low); st.add_vertex(b_low); st.add_vertex(b)

# Trees in the clearing around the gravel, rocks and hay bales along its edges, pebbles on it

func build_trees_and_rocks() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var taken := {}
	for c in tile_cells:
		taken[c] = true
	var trees: Array[Vector3] = []
	for x in range(scenery_cells.position.x, scenery_cells.end.x):
		for z in range(scenery_cells.position.y, scenery_cells.end.y):
			var cell := Vector2i(x, z)
			if taken.has(cell) or not cell_near_gravel(cell):
				continue
			for attempt in 9:
				var p := Vector3((x + rng.randf()) * TILE, 0, (z + rng.randf()) * TILE)
				var size: float = rng.randf_range(0.85, 1.3)
				var crown: float = PINE_CROWN * size
				var i: int = nearest_index(p)
				var d: float = Vector2(path[i].x - p.x, path[i].z - p.z).length()
				# Branches stay clear of the fences and of the tarmac walls
				if d < half_width_at(path_s[i]) + 1.0 + crown:
					continue
				if near_tarmac(p, crown + 0.4, taken):
					continue
				var crowded := false
				for t in trees:
					if t.distance_to(p) < 2.6:
						crowded = true
						break
				if crowded:
					continue
				trees.append(p)
				add_pine(st, p + Vector3(0, VISUAL_Y, 0), size)

	# Rocks and hay bales just outside the fences, more of them on the bends
	var bales: Array[Vector3] = []
	var s: float = 4.0
	while s < length - 4.0:
		var i: int = nearest_index_s(s)
		var turn: float = tangent_at(maxi(i - 3, 0)).signed_angle_to(tangent_at(mini(i + 3, path.size() - 1)), Vector3.UP)
		var right: Vector3 = tangent_at(i).cross(Vector3.UP).normalized()
		var w: float = half_width_at(path_s[i])
		if absf(turn) > 0.35:
			# Hay bales on the outside of the bend, sat on the ground, end to end without overlapping
			var outside: float = 1.0 if turn > 0.0 else -1.0
			var offset: float = w + 1.15
			var at: Vector3 = path[i] + right * outside * offset
			at.y = 0.0
			var clear := true
			for b in bales:
				if b.distance_to(at) < 1.75:
					clear = false
					break
			if clear:
				bales.append(at)
				var ground: float = height_at(path_s[i]) * lateral_factor(offset, w) + VISUAL_Y
				var basis := Basis.looking_at(tangent_at(i), Vector3.UP)
				var centre: Vector3 = at + Vector3(0, ground + 0.35, 0)
				add_box(st, Transform3D(basis, centre), Vector3(0.75, 0.7, 1.5), STRAW)
				# Two loops of twine round the bale, standing just proud of the straw
				for along in [-0.42, 0.42]:
					add_box(st, Transform3D(basis, centre + basis.z * along), Vector3(0.79, 0.74, 0.06), TWINE)
			s += 1.0
			continue
		if rng.randf() < 0.35:
			var side: float = -1.0 if rng.randf() < 0.5 else 1.0
			var offset: float = w + rng.randf_range(1.0, 2.6)
			var at: Vector3 = path[i] + right * side * offset
			at.y = height_at(path_s[i]) * lateral_factor(offset, w) + VISUAL_Y
			var size := Vector3(rng.randf_range(0.3, 0.7), rng.randf_range(0.25, 0.6), rng.randf_range(0.3, 0.7))
			add_rock(st, at, size, ROCK.darkened(rng.randf_range(0.0, 0.2)))
		s += 2.2

	# Pebbles scattered on the road
	for k in int(length * 2.2):
		var ps: float = rng.randf_range(2.0, length - 2.0)
		var i: int = nearest_index_s(ps)
		var right: Vector3 = tangent_at(i).cross(Vector3.UP).normalized()
		var w: float = half_width_at(path_s[i])
		var at: Vector3 = path[i] + right * rng.randf_range(-w - 0.3, w + 0.3)
		var size: float = rng.randf_range(0.05, 0.13)
		var offset: float = (at - path[i]).dot(right)
		at.y = height_at(path_s[i]) * lateral_factor(offset, w) + VISUAL_Y
		add_rock(st, at, Vector3(size, size * 0.8, size), GRAVEL.darkened(rng.randf_range(0.1, 0.3)))

	st.generate_normals()
	st.index()
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = "StageScenery"
	mesh_instance.mesh = st.commit()
	mesh_instance.material_override = flat_material()
	add_child(mesh_instance)

# A banner over the start of the gravel

func build_stage_gate() -> void:
	var i: int = nearest_index_s(7.0)
	var forward: Vector3 = tangent_at(i)
	var right: Vector3 = forward.cross(Vector3.UP).normalized()
	var w: float = half_width_at(path_s[i]) + 0.9
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var basis := Basis.looking_at(forward, Vector3.UP)
	for side in [-1.0, 1.0]:
		add_box(st, Transform3D(basis, path[i] + right * side * w + Vector3(0, VISUAL_Y + 1.7, 0)), Vector3(0.22, 3.4, 0.22), WOOD_DARK)
	add_box(st, Transform3D(basis, path[i] + Vector3(0, VISUAL_Y + 3.05, 0)), Vector3(w * 2.0 + 0.4, 0.95, 0.12), Color(0.08, 0.09, 0.12))
	add_box(st, Transform3D(basis, path[i] + Vector3(0, VISUAL_Y + 2.52, 0)), Vector3(w * 2.0 + 0.4, 0.12, 0.14), Color(1.0, 0.78, 0.12))
	st.generate_normals()
	var gate := MeshInstance3D.new()
	gate.name = "StageGate"
	gate.mesh = st.commit()
	gate.material_override = flat_material()
	add_child(gate)
	for facing in [-1.0, 1.0]:
		var label := Label3D.new()
		label.text = "GRAVEL STAGE"
		label.font = UIStyle.display_font()
		label.font_size = 72
		label.pixel_size = 0.0085
		label.outline_size = 0
		label.modulate = Color(1.0, 0.78, 0.12)
		label.double_sided = false
		label.shaded = false
		var look: Vector3 = -forward * facing
		label.transform = Transform3D(Basis.looking_at(look, Vector3.UP), path[i] + Vector3(0, VISUAL_Y + 3.07, 0) - look * 0.08)
		add_child(label)

# Yellow and black boards on both sides warning of the jump

func build_jump_signs() -> void:
	if jump_s < 0.0:
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var i: int = nearest_index_s(jump_s - 12.0)
	var forward: Vector3 = tangent_at(i)
	var right: Vector3 = forward.cross(Vector3.UP).normalized()
	var w: float = half_width_at(path_s[i])
	var basis := Basis.looking_at(forward, Vector3.UP)
	for side in [-1.0, 1.0]:
		var at: Vector3 = path[i] + right * side * (w + 1.0) + Vector3(0, VISUAL_Y, 0)
		add_box(st, Transform3D(basis, at + Vector3(0, 0.75, 0)), Vector3(0.14, 1.5, 0.14), WOOD_DARK)
		add_box(st, Transform3D(basis, at + Vector3(0, 1.75, 0.0)), Vector3(1.9, 0.8, 0.08), Color(1.0, 0.78, 0.12))
		var label := Label3D.new()
		label.text = "JUMP"
		label.font = UIStyle.display_font()
		label.font_size = 64
		label.pixel_size = 0.009
		label.outline_size = 0
		label.modulate = Color(0.08, 0.09, 0.12)
		label.shaded = false
		label.double_sided = false
		label.transform = Transform3D(Basis.looking_at(forward, Vector3.UP), at + Vector3(0, 1.75, 0) - forward * 0.05)
		add_child(label)
	st.generate_normals()
	var signs := MeshInstance3D.new()
	signs.name = "JumpSigns"
	signs.mesh = st.commit()
	signs.material_override = flat_material()
	add_child(signs)
