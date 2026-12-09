class_name CircuitBuilder
extends Node3D

# Builds a whole circuit when the scene loads, from a closed loop of control points:
#   - a road along a smooth curve through the points, in sections of different surface (tarmac,
#     gravel, desert sand, snow and ice, mud), each with its own colours, width, barriers and
#     scenery, blending into each other at the joins
#   - ground under the whole map that takes on the colours of the nearest section
#   - kicker jumps and runs of whoop bumps, all with real collision
#   - boost pads (narrower than the road, so they have to be aimed for) and shallow water fords
#   - a pit lane beside the start/finish straight, behind a pit wall, with a box and crew for each car
#   - the start/finish gantry, the grid, a grandstand, section gates and warning signs
#   - the AI's waypoints, both round the track and through the pit lane
# Cars ask surface_at() each frame (see Vehicle.update_surface). The boost pads and the check for cars
# thrown off the track run here; pit-stop.gd runs the pit stops themselves.

const VISUAL_Y: float = -0.115    # the ground the wheels sit on is this far below the physics floor
const BLEND: float = 5.0          # colours blend over this far either side of a section join
const CELL: float = 12.0          # spatial hash bucket size, for nearest-point lookups

const PIT_LANE_WIDTH: float = 7.0
const PIT_WALL_GAP: float = 0.8   # the pit wall, between the race lane and the pit lane
const PIT_TAPER: float = 12.0     # how far the pit lane takes to open up, and to close again
const FAST_LANE: float = 1.75     # the through lane, this far out from the pit wall
const BOX_LANE: float = 5.25      # the boxes, this far out from the pit wall
const BOX_GAP: float = 10.0       # between the two boxes
const FIRST_BOX: float = 14.0     # the first box, this far past the finish line
const GARAGE_SETBACK: float = 12.0  # the garage fronts, this far out from the pit wall

const PAD_LENGTH: float = 5.0
const PAD_HALF_WIDTH: float = 2.2
const KICKER_DROP: float = 2.2
const WHOOP_GAP: float = 5.5
const WHOOP_LENGTH: float = 4.5
const GRID_GAP: float = 7.0
const GRID_SIDE: float = 2.0
const OFF_TRACK_TIME: float = 1.2  # a car thrown out of the barriers is put back after this long
const STUCK_TIME: float = 3.0      # an AI car pinned on a barrier this long is put back on the road
const STUCK_SPEED: float = 1.5

# The chase camera always looks from this side, so tall scenery there has to stand further back
const CAMERA_DIR := Vector3(0.7071, 0.0, 0.7071)

const SURF_TARMAC := Vehicle.Surface.TARMAC
const SURF_GRAVEL := Vehicle.Surface.GRAVEL
const SURF_SAND := Vehicle.Surface.SAND
const SURF_SNOW := Vehicle.Surface.SNOW
const SURF_MUD := Vehicle.Surface.MUD
const SURF_WATER := Vehicle.Surface.WATER

# Colours (sRGB)
const GRASS := Color(0.196, 0.51, 0.376)
const ASPHALT := Color(0.25, 0.26, 0.29)
const KERB_RED := Color(0.86, 0.13, 0.1)
const KERB_WHITE := Color(0.95, 0.95, 0.94)
const CONCRETE := Color(0.72, 0.72, 0.7)
const WOOD_DARK := Color(0.45, 0.28, 0.18)
const WOOD_LIGHT := Color(0.78, 0.58, 0.40)
const WOOD_BLEACHED := Color(0.86, 0.74, 0.56)
const ROPE := Color(0.95, 0.86, 0.62)
const PINE := [Color(0.216, 0.588, 0.427), Color(0.18, 0.52, 0.38), Color(0.25, 0.63, 0.45)]
const PINE_DARK := [Color(0.13, 0.4, 0.3), Color(0.11, 0.36, 0.28), Color(0.16, 0.44, 0.33)]
const TRUNK := Color(0.69, 0.376, 0.255)
const ROCK := Color(0.64, 0.62, 0.60)
const SANDSTONE := [Color(0.86, 0.47, 0.27), Color(0.78, 0.4, 0.22), Color(0.92, 0.58, 0.36)]
const CACTUS := Color(0.3, 0.6, 0.32)
const SNOW_WHITE := Color(0.96, 0.98, 1.0)
const ICE := Color(0.66, 0.86, 0.97)
const TYRE := Color(0.1, 0.1, 0.11)
const YELLOW := Color(1.0, 0.78, 0.15)
const INK := Color(0.08, 0.09, 0.12)

# Per surface, the road's cross-section colours: ground round it, verge, edge, lane, wheel ruts, crown
const PALETTES := {
	SURF_TARMAC: [GRASS, Color(0.17, 0.45, 0.33), Color(0.33, 0.34, 0.37), ASPHALT, Color(0.2, 0.21, 0.23), Color(0.27, 0.28, 0.31)],
	SURF_GRAVEL: [GRASS, Color(0.42, 0.47, 0.32), Color(0.66, 0.47, 0.34), Color(0.80, 0.58, 0.42), Color(0.62, 0.42, 0.29), Color(0.84, 0.63, 0.47)],
	SURF_SAND: [Color(0.93, 0.77, 0.5), Color(0.89, 0.71, 0.45), Color(0.85, 0.65, 0.41), Color(0.96, 0.82, 0.58), Color(0.83, 0.65, 0.41), Color(0.98, 0.86, 0.63)],
	SURF_SNOW: [Color(0.93, 0.96, 1.0), Color(0.87, 0.92, 0.99), Color(0.8, 0.88, 0.97), Color(0.76, 0.88, 0.97), Color(0.6, 0.78, 0.93), Color(0.86, 0.94, 1.0)],
	SURF_MUD: [Color(0.15, 0.4, 0.26), Color(0.3, 0.33, 0.18), Color(0.42, 0.28, 0.16), Color(0.37, 0.24, 0.13), Color(0.24, 0.15, 0.08), Color(0.44, 0.3, 0.17)],
}
# Which palette colour each point of the cross-section uses, out to the left and back in to the right
const SECTION_COLOURS := [0, 1, 2, 2, 3, 4, 5, 4, 3, 2, 2, 1, 0]

# Section gates
const GATE_NAMES := {SURF_SAND: "DESERT RUN", SURF_SNOW: "ICE FIELD", SURF_MUD: "MUD BATH", SURF_GRAVEL: "GRAVEL PIT"}
const GATE_COLOURS := {SURF_SAND: Color(0.95, 0.45, 0.15), SURF_SNOW: Color(0.3, 0.6, 1.0), SURF_MUD: Color(0.45, 0.3, 0.15), SURF_GRAVEL: YELLOW}

@export var ai_vehicle: Vehicle
@export var player_vehicle: Vehicle
@export var view: Node3D

@export_group("Layout")
## Control points of the closed loop (x, z), in driving order
@export var points := PackedVector2Array()
## (x, z, surface, half width): a section starts at the centre-line point nearest (x, z) and runs to
## the next one. Surface is a Vehicle.Surface value.
@export var sections := PackedVector4Array()
@export var finish_point := Vector2.ZERO
## Pole position; the other car lines up GRID_GAP behind it, on the other side of the road
@export var grid_point := Vector2.ZERO

@export_group("Features")
## (x, z, height, run-up): a ramp that steepens up to a lip, then drops away sharply
@export var kickers := PackedVector4Array()
## (x, z, height, count): a run of bumps, the first at (x, z)
@export var whoops := PackedVector4Array()
@export var boost_pads := PackedVector2Array()
## (x, z, length): a shallow ford right across the road
@export var fords := PackedVector3Array()

@export_group("Pit lane")
## Where the pit lane starts to open up, and where it has closed again. Both zero for no pit lane.
@export var pit_entry := Vector2.ZERO
@export var pit_exit := Vector2.ZERO
## The pit lane's side of the road: -1 on the left of the direction of travel, 1 on the right
@export var pit_side: float = -1.0

@export_group("Scenery")
@export var scenery_seed: int = 11
@export var scenery_reach: float = 34.0

# Optional bridge & theme configuration (used by ThemedCircuit; empty on standard tracks)
var bridge_spans: Array = []          # [{start_t, end_t, height, ramp, label}]
var sections_t: Array = []            # [{t, surface, width}]
var kickers_t: Array = []             # [{t, height, run_up}]
var whoops_t: Array = []              # [{t, height, count}]
var boost_pads_t: Array = []          # [float t]
var fords_t: Array = []               # [{t, length}]
var theme_id: String = ""
var custom_palettes: Dictionary = {}
var gate_names: Dictionary = {}
var gate_colours: Dictionary = {}
var start_banner_text: String = "WRECK IT RACERS"
var build_ground_mesh: bool = true
var build_default_grandstand: bool = true
var bridge_style: Dictionary = {}
var barrier_style: Dictionary = {}
var water_color := Color(0.3, 0.58, 0.82, 0.72)
var auto_floor: bool = false

# The loop, one point a metre or near enough
var path := PackedVector3Array()
var tangents := PackedVector3Array()
var rights := PackedVector3Array()
var count: int = 0
var length: float = 0.0

# Per point
var kinds := PackedInt32Array()       # surface
var base_w := PackedFloat32Array()    # race lane half width
var left_w := PackedFloat32Array()    # centre line to the road edge on the left (with the pit lane)
var right_w := PackedFloat32Array()
var bridge_h := PackedFloat32Array()  # elevated bridge deck height
var heights := PackedFloat32Array()
var water := PackedByteArray()
var pads := PackedByteArray()
var palettes: Array = []              # blended section colours

var section_starts: Array[int] = []
var section_kinds: Array[int] = []
var buckets: Dictionary = {}
var bounds: Rect2
var rng := RandomNumberGenerator.new()

var finish_index: int = 0
var pole_index: int = 0
var pit_entry_index: int = -1
var pit_exit_index: int = -1
var box_indices: Array[int] = []
var decision_index: int = 0           # where a car decides whether to pit this lap

var waypoints := PackedVector3Array()
var ai_centerline := PackedVector3Array()
var ai_racing_line := PackedVector3Array()
var ai_pit_line := PackedVector3Array()

var crews: Array = []                 # per box, the crew members (Node3D)
var pad_material: ShaderMaterial
var _pad_scroll: float = 0.0
var water_material: ShaderMaterial
var on_pad: Dictionary = {}
var off_track: Dictionary = {}
var stuck_for: Dictionary = {}    # Vehicle -> seconds an AI car has sat pinned
var tumbleweeds: Array[Dictionary] = []

func _enter_tree() -> void:
	add_to_group("gravel_stage")   # where cars look up the surface under them
	if has_pit_lane():
		add_to_group("pit_lane")

func has_pit_lane() -> bool:
	return pit_entry != Vector2.ZERO or pit_exit != Vector2.ZERO

func _ready() -> void:
	rng.seed = scenery_seed
	build_path()
	build_hash()
	build_sections()
	build_features()
	build_widths()
	build_road()
	if not bridge_spans.is_empty():
		build_bridges()
	if build_ground_mesh:
		build_ground()
	if auto_floor:
		build_auto_floor()
	build_ramp_collision()
	build_barriers()
	build_pads_and_water()
	build_start()
	if has_pit_lane():
		build_pit()
	if build_default_grandstand:
		build_grandstand()
	build_gates_and_signs()
	build_scenery()
	build_theme_extras()
	build_tumbleweeds()
	make_waypoints()
	place_cars()

func build_theme_extras() -> void:
	pass

func build_auto_floor() -> void:
	var area: Rect2 = bounds.grow(90.0)
	var shape := BoxShape3D.new()
	shape.size = Vector3(area.size.x, 2.0, area.size.y)
	var collider := CollisionShape3D.new()
	collider.shape = shape
	var floor_body := StaticBody3D.new()
	floor_body.name = "Floor"
	floor_body.position = Vector3(area.get_center().x, -1.0, area.get_center().y)
	floor_body.add_child(collider)
	add_child(floor_body)

# The loop

func loop_index(i: int) -> int:
	return posmod(i, count)

func flat(v: Vector2) -> Vector3:
	return Vector3(v.x, 0.0, v.y)

# A Catmull-Rom curve through the control points, closed, resampled to points evenly spaced about a
# metre apart
func build_path() -> void:
	var pts: Array[Vector3] = []
	for p in points:
		pts.append(flat(p))
	var n: int = pts.size()
	var dense: Array[Vector3] = []
	for j in n:
		for k in 40:
			dense.append(catmull_rom(pts[(j - 1 + n) % n], pts[j], pts[(j + 1) % n], pts[(j + 2) % n], k / 40.0))
	dense.append(dense[0])
	var lengths := PackedFloat32Array([0.0])
	for i in range(1, dense.size()):
		lengths.append(lengths[i - 1] + dense[i - 1].distance_to(dense[i]))
	length = lengths[lengths.size() - 1]
	count = int(round(length))
	var step: float = length / count
	var j: int = 0
	for k in count:
		var s: float = k * step
		while lengths[j + 1] < s:
			j += 1
		var t: float = (s - lengths[j]) / maxf(lengths[j + 1] - lengths[j], 0.0001)
		path.append(dense[j].lerp(dense[j + 1], t))
	for i in count:
		var t: Vector3 = (path[loop_index(i + 1)] - path[loop_index(i - 1)]).normalized()
		tangents.append(t)
		rights.append(t.cross(Vector3.UP).normalized())
	bounds = Rect2(Vector2(path[0].x, path[0].z), Vector2.ZERO)
	for p in path:
		bounds = bounds.expand(Vector2(p.x, p.z))

func catmull_rom(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: float) -> Vector3:
	var t2: float = t * t
	var t3: float = t2 * t
	return 0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2 + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3)

# Nearest centre-line point, through a spatial hash. `reach` is how many buckets out to look; a point
# further away than that gives -1.

func bucket_of(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.z / CELL))

func build_hash() -> void:
	for i in count:
		var b: Vector2i = bucket_of(path[i])
		if not buckets.has(b):
			buckets[b] = PackedInt32Array()
		buckets[b].append(i)

func nearest_index(p: Vector3, reach: int = 1, match_y: bool = true) -> int:
	var centre: Vector2i = bucket_of(p)
	var best: int = -1
	var best_d: float = INF
	var check_y: bool = match_y and heights.size() == count
	for dx in range(-reach, reach + 1):
		for dz in range(-reach, reach + 1):
			var list = buckets.get(centre + Vector2i(dx, dz))
			if list == null:
				continue
			for i in list:
				var dx2: float = path[i].x - p.x
				var dz2: float = path[i].z - p.z
				var d: float = dx2 * dx2 + dz2 * dz2
				if check_y:
					var dy: float = (p.y - 0.5) - heights[i]
					d += (dy * 3.5) * (dy * 3.5)
				if d < best_d:
					best_d = d
					best = i
	return best

# Minimum 2D clearance to ANY road segment (both upper bridge and lower underpass),
# used so scenery and bridge pillars never encroach on either level
func min_clearance_2d(p: Vector3, reach: int = 2) -> float:
	var centre: Vector2i = bucket_of(p)
	var min_clear: float = INF
	for dx in range(-reach, reach + 1):
		for dz in range(-reach, reach + 1):
			var list = buckets.get(centre + Vector2i(dx, dz))
			if list == null:
				continue
			for i in list:
				var dx2: float = path[i].x - p.x
				var dz2: float = path[i].z - p.z
				var dist: float = sqrt(dx2 * dx2 + dz2 * dz2)
				var w: float = maxf(left_w[i], right_w[i])
				min_clear = minf(min_clear, dist - w)
	return min_clear

# Anywhere on the map
func track_index(p: Vector3, match_y: bool = true) -> int:
	var i: int = nearest_index(p, 1, match_y)
	if i < 0:
		i = nearest_index(p, 4, match_y)
	if i < 0:
		i = 0
		var best_d: float = INF
		var check_y: bool = match_y and heights.size() == count
		for k in count:
			var dx2: float = path[k].x - p.x
			var dz2: float = path[k].z - p.z
			var d: float = dx2 * dx2 + dz2 * dz2
			if check_y:
				var dy: float = (p.y - 0.5) - heights[k]
				d += (dy * 3.5) * (dy * 3.5)
			if d < best_d:
				best_d = d
				i = k
	return i

func index_of(v: Vector2) -> int:
	return track_index(flat(v), false)

func index_at_t(t: float) -> int:
	return loop_index(int(round(t * float(count))))

# Signed distance across the road from the centre line at point i (positive to the right)
func lateral(i: int, p: Vector3) -> float:
	return (p - path[i]).dot(rights[i])

func half_width(i: int, side: float) -> float:
	return right_w[i] if side > 0.0 else left_w[i]

# How far a point is outside the road edge (negative on the road)
func clearance(i: int, p: Vector3) -> float:
	var off: float = lateral(i, p)
	return absf(off) - half_width(i, off)

# Sections

func palette_for(surface: int) -> Array:
	if custom_palettes.has(surface):
		return custom_palettes[surface]
	return PALETTES[surface]

func build_sections() -> void:
	var list: Array = []
	if not sections_t.is_empty():
		for s in sections_t:
			list.append([index_at_t(float(s["t"])), int(s["surface"]), float(s["width"])])
	else:
		for v in sections:
			list.append([index_of(Vector2(v.x, v.y)), int(v.z), v.w])
	list.sort_custom(func(a, b): return a[0] < b[0])
	var widths: Array[float] = []
	for entry in list:
		section_starts.append(entry[0])
		section_kinds.append(entry[1])
		widths.append(entry[2])
	var raw := PackedFloat32Array()
	for i in count:
		var k: int = section_of(i)
		kinds.append(section_kinds[k])
		raw.append(widths[k])
		palettes.append(blended_palette(i, k))
	# Widths ease from one section to the next
	base_w = raw
	for pass_number in 2:
		var smoothed := PackedFloat32Array()
		for i in count:
			var total: float = 0.0
			for d in range(-8, 9):
				total += base_w[loop_index(i + d)]
			smoothed.append(total / 17.0)
		base_w = smoothed

func section_of(i: int) -> int:
	var k: int = section_starts.size() - 1
	for j in section_starts.size():
		if section_starts[j] <= i:
			k = j
	return k

func blended_palette(i: int, k: int) -> Array:
	var n: int = section_starts.size()
	var current: Array = palette_for(section_kinds[k])
	var since: int = posmod(i - section_starts[k], count)
	var until: int = posmod(section_starts[(k + 1) % n] - i, count)
	if since < BLEND:
		return mix_palettes(palette_for(section_kinds[(k - 1 + n) % n]), current, 0.5 + 0.5 * since / BLEND)
	if until <= BLEND:
		return mix_palettes(palette_for(section_kinds[(k + 1) % n]), current, 0.5 + 0.5 * until / BLEND)
	return current

func mix_palettes(a: Array, b: Array, t: float) -> Array:
	var out: Array = []
	for c in a.size():
		out.append((a[c] as Color).lerp(b[c], t))
	return out

# Features: bridges, heights of the jumps and bumps, and where the boost pads and water are

func build_features() -> void:
	bridge_h.resize(count)
	bridge_h.fill(0.0)
	heights.resize(count)
	heights.fill(0.0)
	water.resize(count)
	water.fill(0)
	pads.resize(count)
	pads.fill(0)
	for br in bridge_spans:
		var a: int = index_at_t(float(br["start_t"]))
		var b: int = index_at_t(float(br["end_t"]))
		var span: int = posmod(b - a, count)
		var ramp: float = float(br.get("ramp", 34.0))
		var h_max: float = float(br.get("height", 5.8))
		for d in range(span + 1):
			var idx: int = loop_index(a + d)
			var h: float = h_max
			if d < ramp:
				var u: float = float(d) / ramp
				h = h_max * (0.5 - 0.5 * cos(u * PI))
			elif d > span - ramp:
				var u: float = float(span - d) / ramp
				h = h_max * (0.5 - 0.5 * cos(u * PI))
			bridge_h[idx] = maxf(bridge_h[idx], h)
	for i in count:
		heights[i] = bridge_h[i]
	for v in kickers:
		var at: int = index_of(Vector2(v.x, v.y))
		for d in range(-int(v.w) - 1, int(KICKER_DROP) + 2):
			raise(at + d, kicker_height(d, v.z, v.w))
	for k in kickers_t:
		var at: int = index_at_t(float(k["t"]))
		var run_up: float = float(k["run_up"])
		var kh: float = float(k["height"])
		for d in range(-int(run_up) - 1, int(KICKER_DROP) + 2):
			raise(at + d, kicker_height(d, kh, run_up))
	for v in whoops:
		var at: int = index_of(Vector2(v.x, v.y))
		for bump in int(v.w):
			var middle: float = bump * WHOOP_GAP
			for d in range(int(middle - WHOOP_LENGTH), int(middle + WHOOP_LENGTH) + 1):
				var u: float = (d - middle) / WHOOP_LENGTH * 2.0
				if absf(u) < 1.0:
					raise(at + d, v.z * pow(cos(u * PI / 2.0), 2.0))
	for w in whoops_t:
		var at: int = index_at_t(float(w["t"]))
		var wh: float = float(w["height"])
		for bump in int(w["count"]):
			var middle: float = bump * WHOOP_GAP
			for d in range(int(middle - WHOOP_LENGTH), int(middle + WHOOP_LENGTH) + 1):
				var u: float = (d - middle) / WHOOP_LENGTH * 2.0
				if absf(u) < 1.0:
					raise(at + d, wh * pow(cos(u * PI / 2.0), 2.0))
	for v in fords:
		var at: int = index_of(Vector2(v.x, v.y))
		for d in range(-int(v.z / 2.0), int(v.z / 2.0) + 1):
			water[loop_index(at + d)] = 1
	for f in fords_t:
		var at: int = index_at_t(float(f["t"]))
		var flen: float = float(f["length"])
		for d in range(-int(flen / 2.0), int(flen / 2.0) + 1):
			water[loop_index(at + d)] = 1
	for v in boost_pads:
		var at: int = index_of(v)
		for d in range(-int(PAD_LENGTH / 2.0), int(PAD_LENGTH / 2.0) + 1):
			pads[loop_index(at + d)] = 1
	for pt in boost_pads_t:
		var at: int = index_at_t(float(pt))
		for d in range(-int(PAD_LENGTH / 2.0), int(PAD_LENGTH / 2.0) + 1):
			pads[loop_index(at + d)] = 1

func raise(i: int, h: float) -> void:
	var idx: int = loop_index(i)
	heights[idx] = maxf(heights[idx], bridge_h[idx] + h)

# Steepening up to the lip, then a short sharp drop
func kicker_height(d: float, h: float, run_up: float) -> float:
	if d <= 0.0:
		return h * pow(clampf(1.0 + d / run_up, 0.0, 1.0), 1.6)
	return h * (1.0 - smoothstep(0.0, KICKER_DROP, d))

# A raised stretch covers the road and barriers, then slopes back down to the ground outside them
func lateral_factor(offset: float, w: float) -> float:
	return 1.0 - smoothstep(w + 0.8, w + 3.0, absf(offset))

# Widths, with the pit lane opening out beside the start/finish straight

func build_widths() -> void:
	left_w = base_w.duplicate()
	right_w = base_w.duplicate()
	finish_index = index_of(finish_point)
	pole_index = index_of(grid_point)
	if not has_pit_lane():
		return
	pit_entry_index = index_of(pit_entry)
	pit_exit_index = index_of(pit_exit)
	decision_index = loop_index(pit_entry_index - 14)
	var desired_boxes: int = clampi(1 + RaceSettings.ai_count, 2, 6)
	var box_step: float = BOX_GAP if desired_boxes <= 2 else 8.2
	var finish_along: int = pit_along(finish_index)
	var max_along: int = pit_span() - int(PIT_TAPER) - 3
	for k in desired_boxes:
		var offset_from_finish: int = int(FIRST_BOX + box_step * k)
		if k >= 2 and finish_along + offset_from_finish > max_along:
			break
		box_indices.append(loop_index(finish_index + offset_from_finish))
	for i in count:
		var extra: float = pit_extra(i)
		if pit_side < 0.0:
			left_w[i] += extra
		else:
			right_w[i] += extra

func pit_span() -> int:
	return posmod(pit_exit_index - pit_entry_index, count)

# How far into the pit zone point i is (bigger than pit_span() when it is outside it)
func pit_along(i: int) -> int:
	return posmod(i - pit_entry_index, count)

# How much wider the road is on the pit side at point i
func pit_extra(i: int) -> float:
	if pit_entry_index < 0:
		return 0.0
	var along: int = pit_along(i)
	var span: int = pit_span()
	if along > span:
		return 0.0
	return smoothstep(0.0, PIT_TAPER, along) * smoothstep(0.0, PIT_TAPER, span - along) * (PIT_WALL_GAP + PIT_LANE_WIDTH)

func pit_wall_at(i: int) -> bool:
	var along: int = pit_along(i)
	return pit_entry_index >= 0 and along >= PIT_TAPER and along <= pit_span() - PIT_TAPER

# A point out on the pit lane, `from_wall` metres out from the pit wall
func pit_point(i: int, from_wall: float) -> Vector3:
	return path[i] + rights[i] * pit_side * (base_w[i] + PIT_WALL_GAP + from_wall)

# For the pit stops: true when a point is in the pit lane, past the pit wall line
func in_pit_lane(p: Vector3) -> bool:
	if pit_entry_index < 0:
		return false
	var i: int = nearest_index(p, 2)
	if i < 0 or pit_extra(i) < 1.5:
		return false
	return lateral(i, p) * pit_side > base_w[i] + 0.3

# Where a car parks in box k, facing down the lane
func box_transform(k: int) -> Transform3D:
	var i: int = box_indices[k]
	return Transform3D(Basis.looking_at(-tangents[i], Vector3.UP), pit_point(i, BOX_LANE))

# For cars: what they are driving on

func surface_at(p: Vector3) -> int:
	var i: int = nearest_index(p, 1)
	if i < 0:
		return SURF_TARMAC
	if water[i] == 1:
		return SURF_WATER
	return kinds[i]

func is_gravel(p: Vector3) -> bool:
	return surface_at(p) != SURF_TARMAC

# The road: a ribbon of cross-sections, one a metre, in vertex colours. Tarmac corners get red and
# white kerbs.

func offsets(i: int) -> PackedFloat32Array:
	var l: float = left_w[i]
	var r: float = right_w[i]
	return PackedFloat32Array([-(l + 5.0), -(l + 1.6), -(l + 0.15), -(l - 0.85), -l * 0.55, -1.0, 0.0,
		1.0, r * 0.55, r - 0.85, r + 0.15, r + 1.6, r + 5.0])

func cross_section(i: int, visual: bool) -> PackedVector3Array:
	var out := PackedVector3Array()
	var on_bridge: bool = bridge_h.size() == count and bridge_h[i] > 0.05
	for off in offsets(i):
		var p: Vector3 = path[i] + rights[i] * off
		if on_bridge:
			p.y = heights[i] + (VISUAL_Y if visual else 0.0)
		else:
			p.y = heights[i] * lateral_factor(off, half_width(i, off)) + (VISUAL_Y if visual else 0.0)
		out.append(p)
	return out

func bridge_collision_section(i: int) -> PackedVector3Array:
	var l: float = left_w[i] + 0.65
	var r: float = right_w[i] + 0.65
	var y: float = heights[i] if heights[i] > 0.005 else -0.02
	var out := PackedVector3Array()
	for off in [-l, -l * 0.5, 0.0, r * 0.5, r]:
		var p: Vector3 = path[i] + rights[i] * off
		p.y = y
		out.append(p)
	return out

func curvy(i: int) -> bool:
	return absf(tangents[loop_index(i - 4)].signed_angle_to(tangents[loop_index(i + 4)], Vector3.UP)) > 0.14

func _surface_uv_code(surf: int) -> float:
	match surf:
		SURF_GRAVEL: return 0.25
		SURF_SAND: return 0.50
		SURF_SNOW: return 0.75
		SURF_MUD: return 1.0
	return 0.0

func _theme_accent() -> Color:
	return bridge_style.get("accent", YELLOW)

func build_road() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var prev: PackedVector3Array = cross_section(count - 1, true)
	var prev_off: PackedFloat32Array = offsets(count - 1)
	for n in count:
		var i0: int = loop_index(n - 1)
		var cur: PackedVector3Array = cross_section(n, true)
		var cur_off: PackedFloat32Array = offsets(n)
		var on_bridge: bool = (bridge_h.size() == count and (bridge_h[i0] > 0.05 or bridge_h[n] > 0.05)) or not build_ground_mesh
		var kerb: bool = kinds[n] == SURF_TARMAC and curvy(n)
		var stripe: Color = KERB_RED if (n / 2) % 2 == 0 else KERB_WHITE
		var k_start: int = 2 if on_bridge else 0
		var k_end: int = 10 if on_bridge else prev.size() - 1
		var w0: float = maxf(base_w[i0], 1.0)
		var w1: float = maxf(base_w[n], 1.0)
		var v0: float = float(n)
		var v1: float = float(n + 1)
		var meta0 := Vector2(_surface_uv_code(kinds[i0]), 1.0 if (bridge_h.size() == count and bridge_h[i0] > 0.1) else 0.0)
		var meta1 := Vector2(_surface_uv_code(kinds[n]), 1.0 if (bridge_h.size() == count and bridge_h[n] > 0.1) else 0.0)
		for k in range(k_start, k_end):
			var quad := [prev[k], prev[k + 1], cur[k + 1], cur[k]]
			var uvs := [
				Vector2(prev_off[k] / w0, v0),
				Vector2(prev_off[k + 1] / w0, v0),
				Vector2(cur_off[k + 1] / w1, v1),
				Vector2(cur_off[k] / w1, v1),
			]
			var metas := [meta0, meta0, meta1, meta1]
			var colours := [palettes[i0][SECTION_COLOURS[k]], palettes[i0][SECTION_COLOURS[k + 1]],
				palettes[n][SECTION_COLOURS[k + 1]], palettes[n][SECTION_COLOURS[k]]]
			if kerb and (k == 2 or k == 9):
				colours = [stripe, stripe, stripe, stripe]
			for idx in [0, 2, 1, 0, 3, 2]:
				# Ramps and bumps (excluding smooth bridges) are packed down darker so they stand out
				var local_bump: float = maxf(heights[n] - (bridge_h[n] if bridge_h.size() == count else 0.0), 0.0)
				var raised: float = clampf(local_bump / 1.7, 0.0, 1.0)
				st.set_color((colours[idx] as Color).darkened(0.4 * sqrt(raised)))
				st.set_uv(uvs[idx])
				st.set_uv2(metas[idx])
				st.add_vertex(quad[idx])
		prev = cur
		prev_off = cur_off
	st.generate_normals()
	var road_mesh := add_mesh("Road", st, road_material())
	road_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# Elevated bridge architecture: solid girder underside, side parapet walls with accent stripes,
# smart underpass-safe support piers, and themed overhead arches/gantries
func build_bridges() -> void:
	var deck_col: Color = bridge_style.get("deck", Color(0.42, 0.44, 0.48))
	var rail_col: Color = bridge_style.get("rail", Color(0.76, 0.78, 0.82))
	var accent_col: Color = bridge_style.get("accent", YELLOW)
	var pillar_col: Color = bridge_style.get("pillar", Color(0.55, 0.56, 0.6))
	var arch_col: Color = bridge_style.get("arch", rail_col)
	var glow_accent: bool = bridge_style.get("glow", false)
	var pillar_floor_y: float = float(bridge_style.get("pillar_floor_y", VISUAL_Y - 0.3))

	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var glow_st := SurfaceTool.new()
	glow_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var has_glow: bool = false

	for br in bridge_spans:
		var a: int = index_at_t(float(br["start_t"]))
		var b: int = index_at_t(float(br["end_t"]))
		var span: int = posmod(b - a, count)
		var ramp: float = float(br.get("ramp", 34.0))
		var label_text: String = str(br.get("label", ""))

		for d in span:
			var i0: int = loop_index(a + d)
			var i1: int = loop_index(i0 + 1)
			if maxf(bridge_h[i0], bridge_h[i1]) <= 0.08:
				continue
			# Match the next segment's cross-section exactly so crowns and colour strips never overlap.
			var cap_start := d == 0 or maxf(bridge_h[loop_index(i0 - 1)], bridge_h[i0]) <= 0.08
			var cap_end := d == span - 1 or maxf(bridge_h[i1], bridge_h[loop_index(i1 + 1)]) <= 0.08
			var caps := Vector2i(int(cap_start), int(cap_end))
			var deck_start := Vector2(-left_w[i0] - 0.65, right_w[i0] + 0.65)
			var deck_end := Vector2(-left_w[i1] - 0.65, right_w[i1] + 0.65)
			add_bridge_strip(st, i0, i1, deck_start, deck_end, -0.81, -0.03, deck_col, caps)
			for side in [-1.0, 1.0]:
				var left: bool = side < 0.0
				var offset0: float = deck_start.x + 0.17 if left else deck_start.y - 0.17
				var offset1: float = deck_end.x + 0.17 if left else deck_end.y - 0.17
				var half_rail := Vector2(-0.21, 0.21)
				var half_trim := Vector2(-0.24, 0.24)
				add_bridge_strip(st, i0, i1, Vector2.ONE * offset0 + half_rail, Vector2.ONE * offset1 + half_rail, -0.055, 1.005, rail_col, caps)
				var trim_surface := glow_st if glow_accent else st
				var stripe_col := accent_col if glow_accent or (d / 4) % 2 == 0 else rail_col.lightened(0.15)
				add_bridge_strip(trim_surface, i0, i1, Vector2.ONE * offset0 + half_trim, Vector2.ONE * offset1 + half_trim, 0.985, 1.12, stripe_col, caps)
				has_glow = has_glow or glow_accent

		# Support piers every ~14m where deck is elevated enough, skipping any pier near the lower road
		var pd: int = 12
		while pd < span - 10:
			var i: int = loop_index(a + pd)
			if bridge_h[i] > 1.8:
				var top_y: float = bridge_h[i] + VISUAL_Y - 0.78
				var col_h: float = top_y - pillar_floor_y
				var basis := Basis.looking_at(tangents[i], Vector3.UP)
				for side in [-1.0, 1.0]:
					var off: float = (right_w[i] if side > 0.0 else left_w[i]) + 0.2
					var base_p: Vector3 = path[i] + rights[i] * side * off
					if pillar_clear_of_underpass(base_p):
						add_box(st, Transform3D(basis, Vector3(base_p.x, pillar_floor_y + col_h * 0.5, base_p.z)),
							Vector3(0.95, col_h, 1.15), pillar_col)
						# Capital flange under the girder
						add_box(st, Transform3D(basis, Vector3(base_p.x, top_y - 0.25, base_p.z)),
							Vector3(1.35, 0.5, 1.5), deck_col.lightened(0.1))
			pd += 14

		# Iconic overhead bridge portal arches at ramp crest, middle, and exit crest
		var arch_offsets: Array[int] = [int(ramp), span / 2, span - int(ramp)]
		for idx_k in arch_offsets.size():
			var ad: int = clampi(arch_offsets[idx_k], 6, span - 6)
			var i: int = loop_index(a + ad)
			var forward: Vector3 = tangents[i]
			var basis := Basis.looking_at(forward, Vector3.UP)
			var deck_y: float = bridge_h[i] + VISUAL_Y
			var lp: Vector3 = path[i] - rights[i] * (left_w[i] + 0.55) + Vector3(0, deck_y, 0)
			var rp: Vector3 = path[i] + rights[i] * (right_w[i] + 0.55) + Vector3(0, deck_y, 0)
			var arch_h: float = 5.0
			for post in [lp, rp]:
				add_box(st, Transform3D(basis, post + Vector3(0, arch_h * 0.5, 0)), Vector3(0.55, arch_h, 0.55), arch_col)
			var top_mid: Vector3 = (lp + rp) * 0.5 + Vector3(0, arch_h, 0)
			var beam_w: float = lp.distance_to(rp) + 0.7
			add_box(st, Transform3D(basis, top_mid), Vector3(beam_w, 0.75, 0.55), arch_col)
			if glow_accent:
				add_box(glow_st, Transform3D(basis, top_mid - Vector3(0, 0.44, 0)), Vector3(beam_w - 0.4, 0.16, 0.6), accent_col)
				has_glow = true
			else:
				add_box(st, Transform3D(basis, top_mid - Vector3(0, 0.44, 0)), Vector3(beam_w - 0.4, 0.16, 0.6), accent_col)
			if idx_k == 0 and label_text != "":
				for facing in [-1.0, 1.0]:
					var lbl := make_label(label_text, 76, 0.009, accent_col.lightened(0.2))
					var look: Vector3 = -forward * facing
					lbl.transform = Transform3D(Basis.looking_at(look, Vector3.UP), top_mid - look * 0.32)
					add_child(lbl)

	st.generate_normals()
	add_mesh("Bridges", st, flat_material())
	if has_glow:
		glow_st.generate_normals()
		var br_glow := add_mesh("BridgeGlow", glow_st, TrackMaterials.glow_material())
		br_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

func add_bridge_strip(st: SurfaceTool, i0: int, i1: int, edges0: Vector2, edges1: Vector2,
		bottom: float, top: float, colour: Color, caps: Vector2i) -> void:
	var start := path[i0] + Vector3.UP * (bridge_h[i0] + VISUAL_Y + bottom)
	var end := path[i1] + Vector3.UP * (bridge_h[i1] + VISUAL_Y + bottom)
	var a := start + rights[i0] * edges0.x
	var b := start + rights[i0] * edges0.y
	var c := end + rights[i1] * edges1.x
	var d := end + rights[i1] * edges1.y
	var h := Vector3.UP * (top - bottom)
	st.set_color(colour)
	add_quad(st, a + h, c + h, d + h, b + h)
	add_quad(st, a, b, d, c)
	add_quad(st, a, c, c + h, a + h)
	add_quad(st, b, b + h, d + h, d)
	if caps.x:
		add_quad(st, a, a + h, b + h, b)
	if caps.y:
		add_quad(st, c, d, d + h, c + h)

# True when a ground-level bridge pillar at `p` keeps well clear of any lower-level road segment
func pillar_clear_of_underpass(p: Vector3) -> bool:
	var centre: Vector2i = bucket_of(p)
	for dx in range(-2, 3):
		for dz in range(-2, 3):
			var list = buckets.get(centre + Vector2i(dx, dz))
			if list == null:
				continue
			for j in list:
				if bridge_h[j] >= 1.2:
					continue
				var dist: float = Vector2(path[j].x - p.x, path[j].z - p.z).length()
				if dist < maxf(left_w[j], right_w[j]) + 2.4:
					return false
	return true

func road_material() -> Material:
	return TrackMaterials.road_material(theme_id, _theme_accent())

func ground_material() -> Material:
	return TrackMaterials.terrain_material(theme_id, _theme_accent())

func flat_material() -> Material:
	return TrackMaterials.structure_material(theme_id, _theme_accent())

func add_mesh(mesh_name: String, st: SurfaceTool, material: Material) -> MeshInstance3D:
	st.index()
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = mesh_name
	mesh_instance.mesh = st.commit()
	mesh_instance.material_override = material
	add_child(mesh_instance)
	return mesh_instance

# The ground over the whole map, in the colours of the nearest section, with the boundaries between
# them warped by noise so they wander naturally

func build_ground() -> void:
	var warp := FastNoiseLite.new()
	warp.seed = scenery_seed
	warp.frequency = 0.03
	var speckle := FastNoiseLite.new()
	speckle.seed = scenery_seed + 1
	speckle.frequency = 0.15
	var area: Rect2 = bounds.grow(scenery_reach + 12.0)
	var spacing: float = 4.0
	var nx: int = int(ceil(area.size.x / spacing))
	var nz: int = int(ceil(area.size.y / spacing))
	var grid: Array = []
	for z in nz + 1:
		var row: Array = []
		for x in nx + 1:
			var p := Vector3(area.position.x + x * spacing, VISUAL_Y - 0.03, area.position.y + z * spacing)
			var bent: Vector3 = p + Vector3(warp.get_noise_2d(p.x, p.z), 0, warp.get_noise_2d(p.z + 100.0, p.x)) * 9.0
			var i: int = nearest_index(bent, 3, false)
			var colour: Color = palette_for(SURF_TARMAC)[0] if i < 0 else palettes[i][0]
			colour = colour.darkened(0.06 * (speckle.get_noise_2d(p.x, p.z) + 1.0) * 0.5)
			row.append([p, colour])
		grid.append(row)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for z in nz:
		for x in nx:
			var quad := [grid[z][x], grid[z][x + 1], grid[z + 1][x + 1], grid[z + 1][x]]
			for idx in [0, 1, 2, 0, 2, 3]:
				st.set_color(quad[idx][1])
				st.set_uv(Vector2(quad[idx][0].x, quad[idx][0].z) * 0.09)
				st.set_normal(Vector3.UP)
				st.add_vertex(quad[idx][0])
	var ground_mesh := add_mesh("Ground", st, ground_material())
	ground_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# Jumps, bumps and bridges need real collision; everywhere else the flat floor carries the cars

func build_ramp_collision() -> void:
	var raised: Array[int] = []
	for i in count:
		if heights[i] > 0.0:
			raised.append(i)
	if raised.is_empty():
		return
	var body := StaticBody3D.new()
	body.name = "RampCollision"
	body.add_to_group("ramp_surface")
	add_child(body)
	var done := {}
	for i in raised:
		for d in range(-2, 3):
			done[loop_index(i + d)] = true
	var ground_faces := PackedVector3Array()
	var bridge_faces := PackedVector3Array()
	for i in done.keys():
		var nxt: int = loop_index(i + 1)
		if not done.has(nxt):
			continue
		var is_bridge: bool = bridge_h.size() == count and (bridge_h[i] > 0.01 or bridge_h[nxt] > 0.01)
		if is_bridge:
			var a: PackedVector3Array = bridge_collision_section(i)
			var b: PackedVector3Array = bridge_collision_section(nxt)
			for k in range(0, a.size() - 1):
				bridge_faces.append_array([a[k], b[k + 1], a[k + 1]])
				bridge_faces.append_array([a[k], b[k], b[k + 1]])
		else:
			var a: PackedVector3Array = cross_section(i, false)
			var b: PackedVector3Array = cross_section(nxt, false)
			for k in range(1, a.size() - 2):
				ground_faces.append_array([a[k], b[k + 1], a[k + 1]])
				ground_faces.append_array([a[k], b[k], b[k + 1]])
	if not ground_faces.is_empty():
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(ground_faces)
		shape.backface_collision = true
		var collider := CollisionShape3D.new()
		collider.shape = shape
		body.add_child(collider)
	if not bridge_faces.is_empty():
		var bshape := ConcavePolygonShape3D.new()
		bshape.set_faces(bridge_faces)
		bshape.backface_collision = false
		var bcollider := CollisionShape3D.new()
		bcollider.shape = bshape
		body.add_child(bcollider)

# Barriers down both sides, with solid collision: concrete blocks in red and white on the tarmac, rope
# and posts in the desert, snow banks on the ice, wooden fences in the forest. And the pit wall.

func build_barriers() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var body := StaticBody3D.new()
	body.name = "Barriers"
	add_child(body)
	var col_faces := PackedVector3Array()
	for side in [-1.0, 1.0]:
		var posts: Array = []   # [position, index]
		var s: float = 0.0
		while s < count:
			var i: int = loop_index(int(s))
			var p: Vector3 = path[i] + rights[i] * side * (half_width(i, side) + 0.5)
			p.y = heights[i]
			posts.append([p, i])
			s += 2.4
		posts.append(posts[0])
		for k in range(1, posts.size()):
			add_barrier(st, col_faces, posts[k - 1][0], posts[k][0], posts[k][1], k)
	if has_pit_lane():
		var prev = null
		var s: int = 0
		while s <= pit_span():
			var i: int = loop_index(pit_entry_index + s)
			if pit_wall_at(i):
				var p: Vector3 = path[i] + rights[i] * pit_side * (base_w[i] + PIT_WALL_GAP * 0.5)
				if prev != null:
					add_pit_wall(st, col_faces, prev, p)
				prev = p
			s += 2
	if not col_faces.is_empty():
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(col_faces)
		shape.backface_collision = true
		var collider := CollisionShape3D.new()
		collider.name = "BarrierCollision"
		collider.shape = shape
		body.add_child(collider)
	st.generate_normals()
	add_mesh("BarrierMesh", st, flat_material())

func _append_box_faces(faces: PackedVector3Array, xform: Transform3D, size: Vector3) -> void:
	var h: Vector3 = size * 0.5
	var c0: Vector3 = xform * Vector3(-h.x, -h.y, -h.z)
	var c1: Vector3 = xform * Vector3(h.x, -h.y, -h.z)
	var c2: Vector3 = xform * Vector3(h.x, h.y, -h.z)
	var c3: Vector3 = xform * Vector3(-h.x, h.y, -h.z)
	var c4: Vector3 = xform * Vector3(-h.x, -h.y, h.z)
	var c5: Vector3 = xform * Vector3(h.x, -h.y, h.z)
	var c6: Vector3 = xform * Vector3(h.x, h.y, h.z)
	var c7: Vector3 = xform * Vector3(-h.x, h.y, h.z)
	# 4 vertical faces + top cap (all faces a car can collide against)
	faces.append_array([
		c0, c2, c3, c0, c1, c2,
		c4, c6, c5, c4, c7, c6,
		c0, c7, c4, c0, c3, c7,
		c1, c6, c2, c1, c5, c6,
		c3, c6, c7, c3, c2, c6,
	])

func add_barrier(st: SurfaceTool, col_faces: PackedVector3Array, a: Vector3, b: Vector3, i: int, k: int) -> void:
	var span: Vector3 = b - a
	var flat_span := Vector3(span.x, 0, span.z)
	if flat_span.length() < 0.05:
		return
	var mid: Vector3 = (a + b) * 0.5
	var basis := Basis.looking_at(flat_span.normalized(), Vector3.UP)
	var tilted := Basis.looking_at(span.normalized(), Vector3.UP)
	var on_bridge: bool = bridge_h.size() == count and bridge_h[i] > 0.12
	if not on_bridge:
		if not barrier_style.is_empty():
			var c_a: Color = barrier_style.get("primary", KERB_RED)
			var c_b: Color = barrier_style.get("secondary", KERB_WHITE)
			var palette_cols: Array = barrier_style.get("colors", [])
			var post_col: Color = barrier_style.get("post", Color(0.25, 0.27, 0.32))
			var kind_style: String = str(barrier_style.get("kind", "blocks"))
			match kind_style:
				"f1_kerb":
					var block_col: Color = palette_cols[k % palette_cols.size()] if not palette_cols.is_empty() else (c_a if k % 2 == 0 else c_b)
					var next_col: Color = palette_cols[(k + 1) % palette_cols.size()] if not palette_cols.is_empty() else (c_b if k % 2 == 0 else c_a)
					# Low FIA Tecpro / concrete safety wall + painted stripe + periodic catch-fence posts
					add_box(st, Transform3D(tilted, mid + Vector3(0, VISUAL_Y + 0.36, 0)), Vector3(0.56, 0.72, span.length() + 0.02), block_col)
					add_box(st, Transform3D(tilted, mid + Vector3(0, VISUAL_Y + 0.78, 0)), Vector3(0.58, 0.12, span.length() + 0.02), next_col)
					if k % 3 == 0:
						add_box(st, Transform3D(Basis(), b + Vector3(0, VISUAL_Y + 1.35, 0)), Vector3(0.08, 1.3, 0.08), post_col)
				"rails":
					add_box(st, Transform3D(Basis(), b + Vector3(0, VISUAL_Y + 0.55, 0)), Vector3(0.22, 1.15, 0.22), post_col)
					add_box(st, Transform3D(tilted, mid + Vector3(0, VISUAL_Y + 0.42, 0)), Vector3(0.18, 0.22, span.length() + 0.08), c_a)
					add_box(st, Transform3D(tilted, mid + Vector3(0, VISUAL_Y + 0.85, 0)), Vector3(0.16, 0.16, span.length() + 0.08), c_b)
				"bollards":
					add_box(st, Transform3D(Basis(), b + Vector3(0, VISUAL_Y + 0.5, 0)), Vector3(0.28, 1.0, 0.28), c_a if k % 2 == 0 else c_b)
					add_box(st, Transform3D(tilted, mid + Vector3(0, VISUAL_Y + 0.22, 0)), Vector3(0.38, 0.44, span.length() + 0.04), post_col)
					add_box(st, Transform3D(tilted, mid + Vector3(0, VISUAL_Y + 0.82, 0)), Vector3(0.1, 0.1, span.length() + 0.08), c_b)
				"candy":
					add_cone(st, b + Vector3(0, VISUAL_Y, 0), 0.24, 0.24, 1.05, 8, c_a if k % 2 == 0 else c_b)
					add_box(st, Transform3D(tilted, mid + Vector3(0, VISUAL_Y + 0.52, 0)), Vector3(0.16, 0.24, span.length() + 0.08), c_b if k % 2 == 0 else c_a)
				_:
					add_box(st, Transform3D(tilted, mid + Vector3(0, VISUAL_Y + 0.42, 0)), Vector3(0.55, 0.84, span.length() + 0.02),
						c_a if k % 2 == 0 else c_b)
		else:
			match kinds[i]:
				SURF_TARMAC:
					add_box(st, Transform3D(tilted, mid + Vector3(0, VISUAL_Y + 0.4, 0)), Vector3(0.5, 0.8, span.length() + 0.02),
						KERB_RED if k % 2 == 0 else KERB_WHITE)
				SURF_SAND:
					add_box(st, Transform3D(Basis(), b + Vector3(0, VISUAL_Y + 0.5, 0)), Vector3(0.14, 1.0, 0.14), WOOD_BLEACHED)
					for rail_y in [0.45, 0.85]:
						add_box(st, Transform3D(tilted, mid + Vector3(0, VISUAL_Y + rail_y - 0.06, 0)), Vector3(0.05, 0.06, span.length() + 0.1), ROPE)
				SURF_SNOW:
					add_box(st, Transform3D(tilted, mid + Vector3(0, VISUAL_Y + 0.3, 0)), Vector3(1.1, 0.6, span.length() + 0.25), SNOW_WHITE)
					add_box(st, Transform3D(tilted, mid + Vector3(0, VISUAL_Y + 0.65, 0)), Vector3(0.7, 0.18, span.length() * 0.8), Color(0.88, 0.93, 1.0))
					if k % 3 == 0:
						add_box(st, Transform3D(Basis(), b + Vector3(0, VISUAL_Y + 0.9, 0)), Vector3(0.07, 1.8, 0.07), Color(1.0, 0.45, 0.1))
				_:
					add_box(st, Transform3D(Basis(), b + Vector3(0, VISUAL_Y + 0.5, 0)), Vector3(0.16, 1.1, 0.16), WOOD_DARK)
					for rail_y in [0.42, 0.82]:
						add_box(st, Transform3D(tilted, mid + Vector3(0, VISUAL_Y + rail_y, 0)), Vector3(0.07, 0.12, span.length() + 0.1), WOOD_LIGHT)
	if on_bridge:
		_append_box_faces(col_faces, Transform3D(tilted, mid + Vector3(0, 1.2, 0)), Vector3(0.4, 2.4, span.length() + 0.35))
	else:
		_append_box_faces(col_faces, Transform3D(basis, mid + Vector3(0, 1.0, 0)), Vector3(0.3, 2.6, flat_span.length() + 0.3))

func add_pit_wall(st: SurfaceTool, col_faces: PackedVector3Array, a: Vector3, b: Vector3) -> void:
	var span: Vector3 = b - a
	var basis := Basis.looking_at(span.normalized(), Vector3.UP)
	var mid: Vector3 = (a + b) * 0.5
	add_box(st, Transform3D(basis, mid + Vector3(0, VISUAL_Y + 0.45, 0)), Vector3(0.6, 0.9, span.length() + 0.02), CONCRETE)
	add_box(st, Transform3D(basis, mid + Vector3(0, VISUAL_Y + 0.93, 0)), Vector3(0.62, 0.08, span.length() + 0.02), YELLOW)
	# Catch fence on top
	add_box(st, Transform3D(Basis(), b + Vector3(0, VISUAL_Y + 1.8, 0)), Vector3(0.06, 1.7, 0.06), Color(0.3, 0.32, 0.36))
	add_box(st, Transform3D(basis, mid + Vector3(0, VISUAL_Y + 2.62, 0)), Vector3(0.05, 0.05, span.length()), Color(0.3, 0.32, 0.36))
	_append_box_faces(col_faces, Transform3D(basis, mid + Vector3(0, 1.0, 0)), Vector3(0.6, 2.6, span.length() + 0.3))

# Boost pads: glowing chevrons that scroll forwards. Water: a shiny rippling sheet across the road.

func build_pads_and_water() -> void:
	pad_material = TrackMaterials.pad_material(chevron_texture())
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var any_pad := false
	var pad_indices: Array[int] = []
	for v in boost_pads:
		pad_indices.append(index_of(v))
	for pt in boost_pads_t:
		pad_indices.append(index_at_t(float(pt)))
	for at in pad_indices:
		any_pad = true
		var half: int = int(PAD_LENGTH / 2.0)
		for d in range(-half, half):
			var i: int = loop_index(at + d)
			var j: int = loop_index(at + d + 1)
			var quad := [
				path[i] - rights[i] * PAD_HALF_WIDTH, path[i] + rights[i] * PAD_HALF_WIDTH,
				path[j] + rights[j] * PAD_HALF_WIDTH, path[j] - rights[j] * PAD_HALF_WIDTH]
			var uvs := [Vector2(0, d + half), Vector2(1, d + half), Vector2(1, d + half + 1), Vector2(0, d + half + 1)]
			var ys := [heights[i], heights[i], heights[j], heights[j]]
			for idx in [0, 2, 1, 0, 3, 2]:
				st.set_uv(uvs[idx] * Vector2(1.0, 0.5))
				st.set_normal(Vector3.UP)
				st.add_vertex(quad[idx] + Vector3(0, ys[idx] + VISUAL_Y + 0.02, 0))
	if any_pad:
		var pads_mesh := add_mesh("BoostPads", st, pad_material)
		pads_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	water_material = TrackMaterials.water_material(water_color)
	var wst := SurfaceTool.new()
	wst.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ford_entries: Array = []
	for v in fords:
		ford_entries.append([index_of(Vector2(v.x, v.y)), v.z])
	for f in fords_t:
		ford_entries.append([index_at_t(float(f["t"])), float(f["length"])])
	for entry in ford_entries:
		var at: int = entry[0]
		var half: int = int(entry[1] / 2.0)
		for d in range(-half, half):
			var i: int = loop_index(at + d)
			var j: int = loop_index(at + d + 1)
			var quad := [
				path[i] - rights[i] * (left_w[i] + 0.6), path[i] + rights[i] * (right_w[i] + 0.6),
				path[j] + rights[j] * (right_w[j] + 0.6), path[j] - rights[j] * (left_w[j] + 0.6)]
			for idx in [0, 2, 1, 0, 3, 2]:
				wst.set_normal(Vector3.UP)
				wst.add_vertex(quad[idx] + Vector3(0, VISUAL_Y + 0.07, 0))
	if not ford_entries.is_empty():
		var water_mesh := add_mesh("Water", wst, water_material)
		water_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

# Bright chevrons pointing forwards (towards +v) on a dark, see-through ground
func chevron_texture() -> ImageTexture:
	var n: int = 64
	var image := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var u: float = (x + 0.5) / n
			var v: float = (y + 0.5) / n
			var shifted: float = fposmod(v + absf(u - 0.5) * 0.9, 1.0)
			var edge: float = minf(u, 1.0 - u)
			var colour := Color(0.05, 0.12, 0.25, 0.55)
			if shifted < 0.42:
				colour = Color(0.35, 0.95, 1.0).lerp(Color(1, 1, 1), 1.0 - shifted / 0.42 * 0.8)
			if edge < 0.06:
				colour = Color(0.3, 0.85, 1.0, 0.95)
			image.set_pixel(x, y, colour)
	return ImageTexture.create_from_image(image)

func _process(delta: float) -> void:
	if pad_material != null:
		_pad_scroll = fposmod(_pad_scroll - delta * 1.6, 1.0)
		pad_material.set_shader_parameter("uv_offset", Vector2(0.0, _pad_scroll))
	update_tumbleweeds(delta)

# Boost pads, and cars thrown out of the barriers (by a bomb, say): put back on the track
func _physics_process(delta: float) -> void:
	for node in get_tree().get_nodes_in_group("vehicles"):
		var car := node as Vehicle
		if car == null or car.owner != owner:
			continue
		var p: Vector3 = car.sphere.global_position
		var i: int = nearest_index(p, 1)
		var lat: float = 0.0 if i < 0 else lateral(i, p)
		var on: bool = i >= 0 and pads[i] == 1 and absf(lat) < PAD_HALF_WIDTH and car.raycast.is_colliding()
		if on and not on_pad.get(car, false):
			car.hit_boost_pad()
		on_pad[car] = on
		var outside: bool = i < 0 or absf(lat) > half_width(i, lat) + 2.5 or p.y < -4.0
		if outside and car.burn_time <= 0.0:
			off_track[car] = off_track.get(car, 0.0) + delta
			if off_track[car] > OFF_TRACK_TIME:
				off_track[car] = 0.0
				car.respawn()
		else:
			off_track[car] = 0.0
		# The AI can't reverse off a wall it has nosed into, so free it
		var pinned: bool = car.ai_controlled and not car.controls_locked and car.burn_time <= 0.0 			and car.spin_time <= 0.0 and not in_pit_lane(p) and car.sphere.linear_velocity.length() < STUCK_SPEED
		stuck_for[car] = stuck_for.get(car, 0.0) + delta if pinned else 0.0
		if stuck_for[car] > STUCK_TIME:
			stuck_for[car] = 0.0
			car.respawn()

# Start/finish: a chequered line across the road and the pit lane, a gantry over it, and the grid

func build_start() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var i: int = finish_index
	var forward: Vector3 = tangents[i]
	var right: Vector3 = rights[i]
	var basis := Basis.looking_at(forward, Vector3.UP)
	var square: float = 0.7
	var across: float = -left_w[i]
	var column: int = 0
	while across < right_w[i]:
		for row in 2:
			var centre: Vector3 = path[i] + right * (across + square * 0.5) + forward * (row - 0.5) * square
			add_box(st, Transform3D(basis, centre + Vector3(0, VISUAL_Y + 0.005, 0)), Vector3(square, 0.02, square),
				INK if (column + row) % 2 == 0 else KERB_WHITE)
		across += square
		column += 1
	# Gantry, over the race lane and the pit lane
	var left_post: Vector3 = path[i] - right * (left_w[i] + 1.2)
	var right_post: Vector3 = path[i] + right * (right_w[i] + 1.2)
	for post in [left_post, right_post]:
		add_box(st, Transform3D(basis, post + Vector3(0, VISUAL_Y + 2.4, 0)), Vector3(0.6, 4.8, 0.6), Color(0.85, 0.85, 0.88))
	var beam_centre: Vector3 = (left_post + right_post) * 0.5 + Vector3(0, VISUAL_Y + 4.6, 0)
	var beam_length: float = left_post.distance_to(right_post) + 0.6
	add_box(st, Transform3D(basis, beam_centre), Vector3(beam_length, 1.1, 0.5), INK)
	var squares: int = int(beam_length / 0.55)
	for k in squares:
		for row in 2:
			var c: Vector3 = left_post.lerp(right_post, (k + 0.5) / squares) + Vector3(0, VISUAL_Y + 5.3 + row * 0.3, 0)
			add_box(st, Transform3D(basis, c), Vector3(beam_length / squares, 0.3, 0.52), INK if (k + row) % 2 == 0 else KERB_WHITE)
	# Grid slots: white brackets on the road
	for k in grid_slot_count():
		var slot: Transform3D = grid_transform(k)
		var b: Basis = slot.basis
		var o: Vector3 = slot.origin + Vector3(0, VISUAL_Y + 0.008, 0)
		add_box(st, Transform3D(b, o + b.z * 1.6), Vector3(2.2, 0.02, 0.2), KERB_WHITE)
		for x in [-1.1, 1.1]:
			add_box(st, Transform3D(b, o + b.z * 1.0 + b.x * x), Vector3(0.2, 0.02, 1.4), KERB_WHITE)
	st.generate_normals()
	add_mesh("StartFinish", st, flat_material())
	for facing in [-1.0, 1.0]:
		var label := make_label(start_banner_text, 96, 0.012, YELLOW)
		var look: Vector3 = -forward * facing
		label.transform = Transform3D(Basis.looking_at(look, Vector3.UP), beam_centre - Vector3(0, 0.05, 0) - look * 0.27)
		add_child(label)

func grid_slot_count() -> int:
	return maxi(1, 1 + RaceSettings.ai_count)

func grid_gap() -> float:
	return 4.5 if RaceSettings.ai_count > 1 else GRID_GAP

# Grid slot k: 0 is pole; the next is grid_gap() behind, on the other side of the road. Facing +z in
# the transform's own axes means facing down the track.
func grid_transform(k: int) -> Transform3D:
	var i: int = loop_index(pole_index - int(round(grid_gap() * k)))
	var side: float = GRID_SIDE if k % 2 == 0 else -GRID_SIDE
	return Transform3D(Basis.looking_at(-tangents[i], Vector3.UP), path[i] + rights[i] * side)

# The pit lane: lines and boxes painted on it, garages behind it, and a crew and fuel rig at each box

func build_pit() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Dashed line between the through lane and the boxes, and solid lines where the lane starts and ends
	var s: int = int(PIT_TAPER)
	while s <= pit_span() - PIT_TAPER:
		var i: int = loop_index(pit_entry_index + s)
		var basis := Basis.looking_at(tangents[i], Vector3.UP)
		add_box(st, Transform3D(basis, pit_point(i, 3.5) + Vector3(0, VISUAL_Y + 0.006, 0)), Vector3(0.15, 0.02, 1.2), KERB_WHITE)
		s += 3
	for at in [int(PIT_TAPER), pit_span() - int(PIT_TAPER)]:
		var i: int = loop_index(pit_entry_index + at)
		var basis := Basis.looking_at(tangents[i], Vector3.UP)
		add_box(st, Transform3D(basis, pit_point(i, PIT_LANE_WIDTH * 0.5) + Vector3(0, VISUAL_Y + 0.006, 0)), Vector3(PIT_LANE_WIDTH, 0.02, 0.3), KERB_WHITE)

	var team_colours: Array[Color] = [
		YELLOW,
		Color(0.45, 0.68, 1.0),
		Color(0.92, 0.22, 0.20),
		Color(0.18, 0.84, 0.68),
		Color(1.0, 0.50, 0.08),
		Color(0.72, 0.42, 0.96),
	]
	if player_vehicle != null and ai_vehicle != null:
		team_colours[1] = ai_vehicle.paint_color.lerp(Color(0.2, 0.45, 1.0), 0.4)
	for k in box_indices.size():
		var box: Transform3D = box_transform(k)
		var b: Basis = box.basis
		var o: Vector3 = box.origin + Vector3(0, VISUAL_Y + 0.007, 0)
		var colour: Color = team_colours[k % team_colours.size()]
		add_box(st, Transform3D(b, o), Vector3(3.2, 0.015, 5.6), colour.darkened(0.55))
		for x in [-1.6, 1.6]:
			add_box(st, Transform3D(b, o + b.x * x), Vector3(0.14, 0.025, 5.6), colour)
		for z in [-2.8, 2.8]:
			add_box(st, Transform3D(b, o + b.z * z), Vector3(3.3, 0.025, 0.14), colour)
		# Fuel rig, on the garage side of the box
		var rig: Vector3 = box.origin + rights[box_indices[k]] * pit_side * 2.6 + Vector3(0, VISUAL_Y, 0)
		add_box(st, Transform3D(b, rig + Vector3(0, 0.9, 0)), Vector3(0.6, 1.8, 0.6), Color(0.85, 0.15, 0.1))
		add_box(st, Transform3D(b, rig + Vector3(0, 1.55, 0)), Vector3(0.64, 0.12, 0.64), KERB_WHITE)
		crews.append(make_crew(box, colour, k))
		var number := make_label(str(k + 1), 160, 0.012, colour)
		number.transform = Transform3D(Basis.looking_at(Vector3.DOWN, readable_up(b.z)), o + Vector3(0, 0.03, 0) + b.z * 1.6)
		number.billboard = BaseMaterial3D.BILLBOARD_DISABLED
		add_child(number)

	# Garages: one long, low building set well back from the boxes, with a roller door per garage. The
	# camera looks across from this side, so anything taller or closer would hide a car in its box.
	var first: int = int(PIT_TAPER) + 4
	var last: int = pit_span() - int(PIT_TAPER) - 4
	var doors: int = 0
	var g: int = first
	var roof_points: Array[Vector3] = []
	while g < last:
		var i: int = loop_index(pit_entry_index + g)
		var j: int = loop_index(pit_entry_index + mini(g + 6, last))
		var a: Vector3 = pit_point(i, GARAGE_SETBACK)
		var b2: Vector3 = pit_point(j, GARAGE_SETBACK)
		var along: Vector3 = b2 - a
		if along.length() < 1.0:
			break
		var basis := Basis.looking_at(along.normalized(), Vector3.UP)
		var out: Vector3 = rights[i] * pit_side
		var mid: Vector3 = (a + b2) * 0.5 + out * 3.0
		# Concrete apron out to the lane, then the building
		add_box(st, Transform3D(basis, mid - out * 5.5 + Vector3(0, VISUAL_Y + 0.004, 0)), Vector3(5.0, 0.02, along.length() + 0.05), Color(0.56, 0.57, 0.6))
		add_box(st, Transform3D(basis, mid + Vector3(0, VISUAL_Y + 1.5, 0)), Vector3(6.0, 3.0, along.length() + 0.05), Color(0.9, 0.9, 0.92))
		add_box(st, Transform3D(basis, mid - out * 3.0 + Vector3(0, VISUAL_Y + 1.1, 0)), Vector3(0.1, 2.0, along.length() - 1.2),
			[Color(0.2, 0.3, 0.6), Color(0.75, 0.15, 0.12), Color(0.25, 0.27, 0.3)][doors % 3])
		add_box(st, Transform3D(basis, mid + Vector3(0, VISUAL_Y + 3.1, 0)), Vector3(6.4, 0.25, along.length() + 0.1), UIStyle.NAVY)
		var rear := Transform3D(Basis.looking_at(-out, Vector3.UP), mid + out * 3.0 + Vector3.UP * VISUAL_Y)
		add_pit_garage_details(st, rear, along.length())
		roof_points.append(mid)
		doors += 1
		g += 6
	st.generate_normals()
	add_mesh("PitLane", st, flat_material())
	if not roof_points.is_empty():
		var centre: Vector3 = roof_points[roof_points.size() / 2]
		var i: int = track_index(centre)
		var label := make_label("PIT LANE", 120, 0.014, YELLOW)
		var look: Vector3 = rights[i] * pit_side
		label.transform = Transform3D(Basis.looking_at(look, Vector3.UP), centre - look * 3.25 + Vector3(0, VISUAL_Y + 2.55, 0))
		add_child(label)
	for at in [2, pit_span() - int(PIT_TAPER) + 2]:
		var i: int = loop_index(pit_entry_index + at)
		var label := make_label("PIT IN" if at == 2 else "PIT OUT", 110, 0.012, KERB_WHITE)
		label.billboard = BaseMaterial3D.BILLBOARD_DISABLED
		var ground: Vector3 = path[i] + rights[i] * pit_side * (base_w[i] + 2.0) + Vector3(0, VISUAL_Y + 0.03, 0)
		label.transform = Transform3D(Basis.looking_at(Vector3.DOWN, readable_up(tangents[i])), ground)
		add_child(label)

# Four crew in team colours round the box: they jump into action during a stop (pit-stop.gd)
func add_pit_garage_details(_st: SurfaceTool, _rear: Transform3D, _length: float) -> void:
	pass

func make_crew(box: Transform3D, colour: Color, k: int) -> Array:
	var suit := StandardMaterial3D.new()
	suit.albedo_color = colour
	suit.roughness = 0.7
	var helmet := StandardMaterial3D.new()
	helmet.albedo_color = Color(0.95, 0.95, 0.97)
	helmet.roughness = 0.3
	var body_mesh := CapsuleMesh.new()
	body_mesh.radius = 0.22
	body_mesh.height = 1.25
	body_mesh.material = suit
	var head_mesh := SphereMesh.new()
	head_mesh.radius = 0.17
	head_mesh.height = 0.34
	head_mesh.material = helmet
	var out: Array = []
	var b: Basis = box.basis
	var side: Vector3 = rights[box_indices[k]] * pit_side
	for spot in [b.z * 2.0 + side * 1.0, b.z * 2.0 - side * 1.0, -b.z * 2.0 + side * 1.0, side * 2.0 + b.z * 0.4]:
		var member := Node3D.new()
		member.position = box.origin + spot * 1.05 + Vector3(0, VISUAL_Y, 0)
		var body := MeshInstance3D.new()
		body.mesh = body_mesh
		body.position.y = 0.62
		member.add_child(body)
		var head := MeshInstance3D.new()
		head.mesh = head_mesh
		head.position.y = 1.38
		member.add_child(head)
		add_child(member)
		out.append(member)
	return out

# A grandstand full of fans across the straight from the pits

func build_grandstand() -> void:
	var side: float = -pit_side
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var fan_colours: Array[Color] = [UIStyle.RED, UIStyle.SKY, YELLOW, KERB_WHITE, Color(0.3, 0.8, 0.4), Color(0.9, 0.4, 0.8)]
	var from: int = finish_index - 26
	var to: int = finish_index + 22
	var s: int = from
	while s < to:
		var i: int = loop_index(s)
		var j: int = loop_index(s + 2)
		var a: Vector3 = path[i] + rights[i] * side * (half_width(i, side) + 4.0)
		var b: Vector3 = path[j] + rights[j] * side * (half_width(j, side) + 4.0)
		var along: Vector3 = b - a
		var basis := Basis.looking_at(along.normalized(), Vector3.UP)
		var out: Vector3 = rights[i] * side
		for step in 6:
			var c: Vector3 = (a + b) * 0.5 + out * (step * 1.1 + 0.55) + Vector3(0, VISUAL_Y + step * 0.55 + 0.3, 0)
			add_box(st, Transform3D(basis, c), Vector3(1.1, 0.6 + step * 0.0, along.length() + 0.02), Color(0.55, 0.57, 0.62) if step % 2 == 0 else Color(0.6, 0.62, 0.67))
			for f in 3:
				if rng.randf() < 0.75:
					var fan: Vector3 = c + basis.z * (f - 1) * 0.65 + Vector3(0, 0.45 + rng.randf() * 0.1, 0) - out * 0.1
					add_box(st, Transform3D(basis, fan), Vector3(0.36, 0.4, 0.36), fan_colours[rng.randi() % fan_colours.size()])
		# Roof on posts at the back
		var back: Vector3 = (a + b) * 0.5 + out * 6.8
		if (s - from) % 8 == 0:
			add_box(st, Transform3D(basis, back + Vector3(0, VISUAL_Y + 2.6, 0)), Vector3(0.25, 5.2, 0.25), Color(0.3, 0.32, 0.36))
		add_box(st, Transform3D(basis, back - out * 2.6 + Vector3(0, VISUAL_Y + 5.3, 0)), Vector3(6.2, 0.2, along.length() + 0.02), UIStyle.NAVY)
		s += 2
	st.generate_normals()
	add_mesh("Grandstand", st, flat_material())

# Gates over the road where each off-road section starts, and warning boards before jumps, bumps
# and water

func build_gates_and_signs() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var names_map: Dictionary = gate_names if not gate_names.is_empty() else GATE_NAMES
	var colours_map: Dictionary = gate_colours if not gate_colours.is_empty() else GATE_COLOURS
	for k in section_starts.size():
		var kind: int = section_kinds[k]
		var before: int = section_kinds[posmod(k - 1, section_kinds.size())]
		if not names_map.has(kind) or (section_kinds.size() > 1 and before == kind):
			continue
		var i: int = loop_index(section_starts[k] + 4)
		var forward: Vector3 = tangents[i]
		var basis := Basis.looking_at(forward, Vector3.UP)
		var colour: Color = colours_map.get(kind, YELLOW)
		var y_base: float = VISUAL_Y + heights[i]
		var lp: Vector3 = path[i] - rights[i] * (left_w[i] + 1.3)
		var rp: Vector3 = path[i] + rights[i] * (right_w[i] + 1.3)
		for post in [lp, rp]:
			add_box(st, Transform3D(basis, post + Vector3(0, y_base + 1.9, 0)), Vector3(0.3, 3.8, 0.3), WOOD_DARK)
		var top: Vector3 = (lp + rp) * 0.5 + Vector3(0, y_base + 3.4, 0)
		var w: float = lp.distance_to(rp) + 0.5
		add_box(st, Transform3D(basis, top), Vector3(w, 1.0, 0.14), INK)
		add_box(st, Transform3D(basis, top - Vector3(0, 0.56, 0)), Vector3(w, 0.12, 0.16), colour)
		for facing in [-1.0, 1.0]:
			var label := make_label(names_map[kind], 72, 0.0085, colour.lightened(0.2))
			var look: Vector3 = -forward * facing
			label.transform = Transform3D(Basis.looking_at(look, Vector3.UP), top + Vector3(0, 0.02, 0) - look * 0.09)
			add_child(label)
	for v in kickers:
		add_sign(st, index_of(Vector2(v.x, v.y)) - int(v.w) - 8, "JUMP")
	for k in kickers_t:
		add_sign(st, index_at_t(float(k["t"])) - int(k["run_up"]) - 8, str(k.get("sign", "JUMP")))
	for v in whoops:
		add_sign(st, index_of(Vector2(v.x, v.y)) - 10, "BUMPS")
	for w in whoops_t:
		add_sign(st, index_at_t(float(w["t"])) - 10, str(w.get("sign", "BUMPS")))
	for v in fords:
		add_sign(st, index_of(Vector2(v.x, v.y)) - int(v.z / 2.0) - 8, "SPLASH")
	for f in fords_t:
		add_sign(st, index_at_t(float(f["t"])) - int(float(f["length"]) / 2.0) - 8, str(f.get("sign", "SPLASH")))
	for br in bridge_spans:
		add_sign(st, index_at_t(float(br["start_t"])) - 8, "BRIDGE")
	st.generate_normals()
	add_mesh("Signs", st, flat_material())

func add_sign(st: SurfaceTool, at: int, text: String) -> void:
	var i: int = loop_index(at)
	var forward: Vector3 = tangents[i]
	var basis := Basis.looking_at(forward, Vector3.UP)
	for side in [-1.0, 1.0]:
		var p: Vector3 = path[i] + rights[i] * side * (half_width(i, side) + 1.2) + Vector3(0, VISUAL_Y + heights[i], 0)
		add_box(st, Transform3D(basis, p + Vector3(0, 0.75, 0)), Vector3(0.14, 1.5, 0.14), WOOD_DARK)
		add_box(st, Transform3D(basis, p + Vector3(0, 1.75, 0)), Vector3(2.1, 0.8, 0.08), YELLOW)
		var label := make_label(text, 64, 0.009, INK)
		label.transform = Transform3D(Basis.looking_at(forward, Vector3.UP), p + Vector3(0, 1.75, 0) - forward * 0.05)
		add_child(label)

# For text lying flat on the ground along `along`: whichever way round reads the right way up from
# the camera
func readable_up(along: Vector3) -> Vector3:
	return along if along.dot(CAMERA_DIR) <= 0.0 else -along

func make_label(text: String, font_size: int, pixel: float, colour: Color) -> Label3D:
	var label := Label3D.new()
	label.text = text
	label.font = UIStyle.display_font()
	label.font_size = font_size
	label.pixel_size = pixel
	label.outline_size = 0
	label.modulate = colour
	label.double_sided = false
	label.shaded = false
	return label

# Scenery: on a jittered grid round the track, each spot gets something that suits the section it
# is nearest to. Tall things on the camera's side of the road stand back, so they never hide the cars.
# The scenery is built in chunks so the parts out of view can be skipped.

const CHUNK: float = 48.0
var chunks: Dictionary = {}

func chunk_tool(p: Vector3) -> SurfaceTool:
	var key := Vector2i(floori(p.x / CHUNK), floori(p.z / CHUNK))
	if not chunks.has(key):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		chunks[key] = st
	return chunks[key]

func build_scenery() -> void:
	var area: Rect2 = bounds.grow(scenery_reach)
	var spacing: float = 3.6
	var x: float = area.position.x
	while x < area.end.x:
		var z: float = area.position.y
		while z < area.end.y:
			var p := Vector3(x + rng.randf_range(-1.3, 1.3), 0.0, z + rng.randf_range(-1.3, 1.3))
			place_scenery(p)
			z += spacing
		x += spacing
	var material := flat_material()
	for key in chunks:
		var st: SurfaceTool = chunks[key]
		st.generate_normals()
		add_mesh("Scenery", st, material)

func place_scenery(p: Vector3) -> void:
	var i: int = nearest_index(p, 3, false)
	if i < 0:
		return
	var off: float = lateral(i, p)
	var clear: float = absf(off) - half_width(i, off)
	if clear < 2.2 or clear > scenery_reach:
		return
	# When a track has bridges, verify clearance against ALL nearby road passes so props never block an underpass or pierce a bridge
	if not bridge_spans.is_empty():
		var min_c: float = min_clearance_2d(p, 2)
		if min_c < 2.4:
			return
		clear = minf(clear, min_c)
	# Keep the pit buildings and the grandstand clear
	if has_pit_lane():
		var along: int = pit_along(i)
		if along <= pit_span() + 8 and off * pit_side > 0.0 and clear < GARAGE_SETBACK + 9.0:
			return
		var to_finish: int = posmod(i - finish_index + 30, count)
		if to_finish < 56 and off * pit_side < 0.0 and clear < 16.0:
			return
	var away: Vector3 = p - path[i]
	away.y = 0.0
	var cam: float = away.normalized().dot(CAMERA_DIR)
	var max_height: float = 99.0 if cam < 0.15 else maxf(clear * 0.6, 0.5)
	var ground: Vector3 = Vector3(p.x, VISUAL_Y, p.z)
	var st: SurfaceTool = chunk_tool(p)
	var roll: float = rng.randf()
	if place_theme_scenery(st, ground, i, clear, max_height, roll):
		return
	match kinds[i]:
		SURF_TARMAC:
			if roll < 0.1 and max_height > 4.5:
				add_round_tree(st, ground, rng.randf_range(0.9, 1.25))
			elif roll < 0.16:
				add_rock(st, ground, Vector3(0.8, 0.7, 0.8) * rng.randf_range(0.7, 1.2), Color(0.2, 0.5, 0.3).darkened(rng.randf() * 0.2))
			elif roll < 0.2 and clear < 4.5 and curvy(i):
				add_tyre_stack(st, ground)
		SURF_SAND:
			if roll < 0.08 and max_height > 3.6:
				add_cactus(st, ground, rng.randf_range(0.8, 1.2))
			elif roll < 0.13:
				add_rock(st, ground, Vector3(1, 0.7, 1) * rng.randf_range(0.4, 1.0), SANDSTONE[rng.randi() % 3])
			elif roll < 0.17 and clear > 9.0:
				add_cone(st, ground, rng.randf_range(4.0, 7.0), 0.0, rng.randf_range(1.0, 2.2), 9, PALETTES[SURF_SAND][0].lightened(0.06))
			elif roll < 0.19 and clear > 13.0 and max_height > 9.0:
				add_mesa(st, ground)
			elif roll < 0.22:
				add_rock(st, ground, Vector3(0.35, 0.25, 0.35), Color(0.55, 0.5, 0.3))
		SURF_SNOW:
			if roll < 0.45 and max_height > 4.5:
				add_pine(st, ground, rng.randf_range(0.85, 1.25), true)
			elif roll < 0.48 and max_height > 1.9:
				add_snowman(st, ground)
			elif roll < 0.55:
				var size := Vector3(rng.randf_range(0.5, 1.2), rng.randf_range(0.4, 0.9), rng.randf_range(0.5, 1.2))
				add_box(st, Transform3D(Basis(Vector3.UP, rng.randf() * TAU), ground + Vector3(0, size.y * 0.5, 0)), size, ICE)
			elif roll < 0.62:
				add_rock(st, ground, Vector3(0.7, 0.5, 0.7) * rng.randf_range(0.6, 1.3), SNOW_WHITE.darkened(0.08))
		SURF_MUD:
			if roll < 0.5 and max_height > 4.5:
				add_pine(st, ground, rng.randf_range(0.9, 1.35), false)
			elif roll < 0.58:
				add_rock(st, ground, Vector3(0.9, 0.6, 0.9) * rng.randf_range(0.6, 1.1), Color(0.18, 0.42, 0.22).darkened(rng.randf() * 0.3))
			elif roll < 0.63:
				add_log(st, ground)
			elif roll < 0.66:
				add_toadstool(st, ground)
		_:
			if roll < 0.45 and max_height > 4.5:
				add_pine(st, ground, rng.randf_range(0.85, 1.3), false)
			elif roll < 0.6:
				add_rock(st, ground, Vector3(0.6, 0.45, 0.6) * rng.randf_range(0.6, 1.2), ROCK.darkened(rng.randf() * 0.2))

func place_theme_scenery(_st: SurfaceTool, _ground: Vector3, _i: int, _clear: float, _max_height: float, _roll: float) -> bool:
	return false

# Tumbleweeds bowling across the desert. Just for show: they pass straight through the cars.

func build_tumbleweeds() -> void:
	if theme_id != "" and theme_id != "egypt":
		return
	var desert: Array[int] = []
	for i in count:
		if kinds[i] == SURF_SAND and i % 20 == 0:
			desert.append(i)
	if desert.is_empty():
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 40:
		var dir := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized()
		var a: Vector3 = dir * 0.55
		var b: Vector3 = -dir * 0.55 + Vector3(rng.randf_range(-0.2, 0.2), rng.randf_range(-0.2, 0.2), rng.randf_range(-0.2, 0.2))
		add_tube(st, a, b, 0.035, 0.035, 3, Color(0.7, 0.55, 0.3).darkened(rng.randf() * 0.25))
	st.generate_normals()
	var mesh: ArrayMesh = st.commit()
	var material := flat_material()
	for k in 4:
		var weed := MeshInstance3D.new()
		weed.mesh = mesh
		weed.material_override = material
		add_child(weed)
		var i: int = desert[rng.randi() % desert.size()]
		var data := {"node": weed, "centre": path[i], "dir": rights[i].rotated(Vector3.UP, rng.randf_range(-0.4, 0.4)),
			"t": rng.randf_range(-20.0, 20.0), "speed": rng.randf_range(3.0, 5.0), "phase": rng.randf() * TAU}
		tumbleweeds.append(data)

func update_tumbleweeds(delta: float) -> void:
	for data in tumbleweeds:
		data["t"] += data["speed"] * delta
		if data["t"] > 22.0:
			data["t"] = -22.0
		data["phase"] += delta * 6.0
		var node: MeshInstance3D = data["node"]
		var bounce: float = absf(sin(data["phase"])) * 0.6
		node.position = data["centre"] + data["dir"] * data["t"] + Vector3(0, VISUAL_Y + 0.55 + bounce, 0)
		node.rotate(data["dir"].cross(Vector3.UP).normalized(), -data["speed"] * delta / 0.55)

# Coarse waypoints for timing. Steering uses a separate lane-aware line.

func make_waypoints() -> void:
	var total: int = maxi(int(round(length / 7.0)), 8)
	var start: int = pole_index + 6
	for k in total:
		var i: int = loop_index(start + int(round(k * float(count) / total)))
		var wp: Vector3 = path[i] + Vector3(0, heights[i], 0)
		waypoints.append(wp)
	build_ai_lines()
	if ai_vehicle != null:
		ai_vehicle.waypoints = waypoints
		assign_ai_line(ai_vehicle)
	if player_vehicle != null:
		assign_ai_line(player_vehicle)

func build_ai_lines() -> void:
	var samples := maxi(roundi(length / 2.4), 8)
	var directions := PackedVector3Array()
	var limits := PackedVector2Array()
	var indices := PackedInt32Array()
	for sample in samples:
		var i := roundi(sample * float(count) / samples)
		indices.append(i)
		ai_centerline.append(path[i] + Vector3.UP * heights[i])
		directions.append(rights[i])
		var pad_distance := 8.0
		for offset in range(-7, 8):
			if pads[loop_index(i + offset)] == 1:
				pad_distance = minf(pad_distance, absf(offset))
		# Leave room for tyres and steering error, and line up the boost pads ahead of time.
		var limit := maxf(base_w[i] - 1.25, 0.0)
		limit = lerpf(minf(limit, 0.85), limit, smoothstep(0.0, 8.0, pad_distance))
		limits.append(Vector2(-limit, limit))
	ai_racing_line = DrivingLine.smooth_loop(ai_centerline, directions, limits)
	if has_pit_lane():
		for k in indices.size():
			var i := indices[k]
			var along := pit_along(i)
			var span := pit_span()
			var side := rights[i] * pit_side
			var edge := ai_centerline[k] + side * (base_w[i] - 1.0)
			var point := ai_racing_line[k]
			if along <= span:
				# Cross the racing lane before the wall starts, and hold the pit side until it ends.
				var taper := smoothstep(0.0, PIT_TAPER - 3.0, minf(along, span - along))
				var through := ai_centerline[k] + side * (base_w[i] + PIT_WALL_GAP + FAST_LANE)
				point = edge.lerp(through, taper)
			elif count - along < 14:
				point = point.lerp(edge, 1.0 - smoothstep(0.0, 14.0, count - along))
			elif along - span < 14:
				point = edge.lerp(point, smoothstep(0.0, 14.0, along - span))
			ai_pit_line.append(point)

func assign_ai_line(car: Vehicle, through_pits: bool = false) -> void:
	if through_pits and not ai_pit_line.is_empty():
		car.set_ai_line(ai_pit_line)
	else:
		car.set_ai_line(ai_centerline, ai_racing_line)

# The cars on the grid (the AI on pole), the camera on the player, and the race's finish line

func place_cars() -> void:
	var cars: Array = [ai_vehicle, player_vehicle]
	for k in cars.size():
		var car: Vehicle = cars[k]
		if car == null:
			continue
		var slot: Transform3D = grid_transform(k)
		car.global_position = slot.origin
		var forward: Vector3 = slot.basis.z
		car.get_node("Container").rotation.y = atan2(forward.x, forward.z)
	if view != null and player_vehicle != null:
		view.global_position = player_vehicle.global_position
	get_parent().set("finish_line", path[finish_index])

# Geometry. The helpers wind every triangle clockwise seen from outside, which is Godot's front face.

func add_quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3) -> void:
	for vertex in [a, b, c, a, c, d]:
		st.add_vertex(vertex)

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
	add_tube(st, base, base + Vector3(0, height, 0), radius, top_radius, sides, colour)

# A tube (or cone, with rb = 0) from a to b
func add_tube(st: SurfaceTool, a: Vector3, b: Vector3, ra: float, rb: float, sides: int, colour: Color) -> void:
	st.set_color(colour)
	var axis: Vector3 = (b - a).normalized()
	var helper: Vector3 = Vector3.RIGHT if absf(axis.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
	var u: Vector3 = axis.cross(helper).normalized()
	var v: Vector3 = u.cross(axis).normalized()
	for k in sides:
		var a0: float = TAU * k / sides
		var a1: float = TAU * (k + 1) / sides
		var d0: Vector3 = u * cos(a0) + v * sin(a0)
		var d1: Vector3 = u * cos(a1) + v * sin(a1)
		var b0: Vector3 = a + d0 * ra
		var b1: Vector3 = a + d1 * ra
		if rb <= 0.0:
			st.add_vertex(b0); st.add_vertex(b1); st.add_vertex(b)
		else:
			var t0: Vector3 = b + d0 * rb
			var t1: Vector3 = b + d1 * rb
			st.add_vertex(b0); st.add_vertex(t1); st.add_vertex(t0)
			st.add_vertex(b0); st.add_vertex(b1); st.add_vertex(t1)
			st.add_vertex(t0); st.add_vertex(t1); st.add_vertex(b)
		st.add_vertex(b0); st.add_vertex(a); st.add_vertex(b1)

func add_pine(st: SurfaceTool, at: Vector3, scale_by: float, snowy: bool) -> void:
	var colour: Color = (PINE_DARK if snowy else PINE)[rng.randi() % 3]
	add_cone(st, at, 0.18 * scale_by, 0.14 * scale_by, 0.9 * scale_by, 6, TRUNK)
	var y: float = 0.6 * scale_by
	var r: float = 1.35 * scale_by
	for tier in 3:
		add_cone(st, at + Vector3(0, y, 0), r, 0.0, 1.5 * scale_by, 7, colour.darkened(0.04 * tier))
		if snowy:
			# A cap of snow on each tier
			add_cone(st, at + Vector3(0, y + 0.75 * scale_by, 0), r * 0.52, 0.0, 0.78 * scale_by, 7, SNOW_WHITE)
		y += 0.85 * scale_by
		r *= 0.74

func add_round_tree(st: SurfaceTool, at: Vector3, scale_by: float) -> void:
	add_cone(st, at, 0.2 * scale_by, 0.15 * scale_by, 1.6 * scale_by, 6, TRUNK)
	add_rock(st, at + Vector3(0, 1.2 * scale_by, 0), Vector3(1.5, 2.2, 1.5) * scale_by, Color(0.3, 0.62, 0.3).darkened(rng.randf() * 0.15))

func add_rock(st: SurfaceTool, at: Vector3, size: Vector3, colour: Color) -> void:
	# A squashed, jittered lump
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

func add_cactus(st: SurfaceTool, at: Vector3, scale_by: float) -> void:
	var h: float = 3.0 * scale_by
	add_cone(st, at, 0.28 * scale_by, 0.24 * scale_by, h, 7, CACTUS)
	add_cone(st, at + Vector3(0, h, 0), 0.24 * scale_by, 0.0, 0.25 * scale_by, 7, CACTUS.lightened(0.1))
	var spin: float = rng.randf() * TAU
	for arm in 2:
		var dir := Vector3(cos(spin + arm * PI), 0, sin(spin + arm * PI))
		var y: float = h * rng.randf_range(0.35, 0.6)
		var elbow: Vector3 = at + Vector3(0, y, 0) + dir * 0.75 * scale_by
		add_tube(st, at + Vector3(0, y, 0), elbow, 0.17 * scale_by, 0.17 * scale_by, 6, CACTUS)
		add_cone(st, elbow - Vector3(0, 0.17 * scale_by, 0), 0.17 * scale_by, 0.15 * scale_by, h * 0.35, 6, CACTUS)

func add_mesa(st: SurfaceTool, at: Vector3) -> void:
	var size: float = rng.randf_range(4.0, 6.5)
	var y: float = 0.0
	var basis := Basis(Vector3.UP, rng.randf() * TAU)
	for layer in 4:
		var h: float = rng.randf_range(1.2, 2.2)
		var shrink: float = 1.0 - layer * 0.12
		add_box(st, Transform3D(basis, at + Vector3(0, y + h * 0.5, 0)), Vector3(size * shrink * 1.3, h, size * shrink), SANDSTONE[layer % 3])
		y += h

func add_snowman(st: SurfaceTool, at: Vector3) -> void:
	add_rock(st, at, Vector3(0.6, 0.9, 0.6), SNOW_WHITE)
	add_rock(st, at + Vector3(0, 0.75, 0), Vector3(0.42, 0.65, 0.42), SNOW_WHITE)
	add_rock(st, at + Vector3(0, 1.3, 0), Vector3(0.3, 0.48, 0.3), SNOW_WHITE)
	var face := Vector3(CAMERA_DIR.x, 0, CAMERA_DIR.z)
	add_tube(st, at + Vector3(0, 1.52, 0) + face * 0.22, at + Vector3(0, 1.5, 0) + face * 0.55, 0.05, 0.0, 5, Color(1.0, 0.5, 0.1))
	add_cone(st, at + Vector3(0, 1.74, 0), 0.24, 0.2, 0.32, 8, INK)

func add_log(st: SurfaceTool, at: Vector3) -> void:
	var dir := Vector3.FORWARD.rotated(Vector3.UP, rng.randf() * TAU)
	var half: float = rng.randf_range(1.0, 1.8)
	add_tube(st, at - dir * half + Vector3(0, 0.25, 0), at + dir * half + Vector3(0, 0.25, 0), 0.25, 0.25, 7, WOOD_DARK)

func add_toadstool(st: SurfaceTool, at: Vector3) -> void:
	add_cone(st, at, 0.12, 0.1, 0.45, 6, Color(0.95, 0.92, 0.85))
	add_cone(st, at + Vector3(0, 0.42, 0), 0.38, 0.0, 0.3, 8, UIStyle.RED)

func add_tyre_stack(st: SurfaceTool, at: Vector3) -> void:
	for level in 3:
		add_cone(st, at + Vector3(0, level * 0.3, 0), 0.42, 0.42, 0.28, 10, TYRE)
		add_cone(st, at + Vector3(0, level * 0.3 + 0.281, 0), 0.2, 0.2, 0.001, 8, Color(0.04, 0.04, 0.05))
