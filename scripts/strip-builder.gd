class_name StripBuilder
extends Node3D

# Builds a straight, one-lap sprint strip when the scene loads, in the node's own frame: the cars drive
# towards -z with +x on their right, so turn the node to point the strip anywhere.
#   - a straight tarmac road with barriers down both sides, the grid with both cars side by side, and
#     the chequered finish line between two towers
#   - rows of solid obstacles across the road (concrete blocks, tyre stacks, crates) with gaps to
#     thread through
#   - a run-off past the finish line that ends in a tyre wall
#   - boards beside the road counting down the distance to the finish, every DISTANCE_BOARD metres
#   - waypoints for each car from its own grid slot, through the best gap in each row
# The race (race.gd) finds it in the "sprint_track" group and measures each car with progress_at().
# A car that runs on past the finish gives up the controls and coasts to a stop; with no race (the
# menu) it goes back to the grid instead, so the cars keep driving.

const VISUAL_Y: float = CircuitBuilder.VISUAL_Y
const BEHIND: float = 16.0        # road behind the start line
const GRID_BACK: float = 4.0      # the grid slots, this far behind the start line
const GRID_SIDE: float = 2.6      # and this far either side of the centre line
const CAR_CLEAR: float = 2.0      # tyre and steering clearance outside each obstacle
const PAD: float = 0.45           # obstacles collide this far out past their model: the car's body is bigger than its physics ball
const LINE_UP: float = 4.2       # line up before the front bumper reaches the row
const LINE_LEAVE: float = 2.0    # stay in the gap until past the back of the row
const WAYPOINT_GAP: float = 1.5
const STOP_AFTER: float = 16.0    # in a race, a car this far past the finish line coasts to a stop
const MENU_RESET: float = 14.0    # in the menu, a car this far short of the tyre wall goes back to the grid
const OFF_TRACK_TIME: float = 1.2 # a car thrown out of the barriers is put back after this long
const STUCK_TIME: float = 1.5     # an AI car pinned on an obstacle this long is put back
const STUCK_SPEED: float = 1.5
const DISTANCE_BOARD: float = 100.0

enum Obstacle { BLOCKS, TYRES, CRATES }

const RED := CircuitBuilder.KERB_RED
const WHITE := CircuitBuilder.KERB_WHITE
const INK := CircuitBuilder.INK
const YELLOW := CircuitBuilder.YELLOW
const TYRE := CircuitBuilder.TYRE
const CRATE := [Color(0.72, 0.5, 0.3), Color(0.64, 0.43, 0.25), Color(0.8, 0.6, 0.38)]

@export var ai_vehicle: Vehicle
@export var player_vehicle: Vehicle
@export var view: Node3D

@export_group("Layout")
## Start line to finish line, in metres
@export var length: float = 540.0
@export var half_width: float = 8.0
## Road past the finish line, up to the tyre wall
@export var run_off: float = 36.0
## (across, along, width, kind): an obstacle centred `across` from the centre line (positive to the
## right) and `along` past the start line. Kind: 0 concrete blocks, 1 tyre stacks, 2 crates.
@export var obstacles := PackedVector4Array()

@export_group("Scenery")
@export var scenery_seed: int = 5

var waypoints := PackedVector3Array()          # the AI's, from its grid slot
var player_waypoints := PackedVector3Array()   # the same from the player's slot (for the menu, where it drives itself)
var in_race: bool = false
var behind_len: float = BEHIND
var off_track: Dictionary = {}    # Vehicle -> seconds out of the barriers
var stuck_for: Dictionary = {}    # Vehicle -> seconds an AI car has sat pinned

# CircuitBuilder's geometry helpers (trees, rocks, tyres, labels), borrowed while building. It is
# never added to the tree, only used and freed.
var kit: CircuitBuilder

func _enter_tree() -> void:
	add_to_group("sprint_track")

func _ready() -> void:
	in_race = get_parent().has_method("finish_race")
	var rows: int = maxi(1, (grid_slot_count() + 1) / 2)
	behind_len = maxf(BEHIND, GRID_BACK + float(rows - 1) * 4.8 + 10.0)
	kit = CircuitBuilder.new()
	kit.rng.seed = scenery_seed
	build_ground()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var body := StaticBody3D.new()
	body.name = "Collision"
	add_child(body)
	build_lines(st)
	build_barriers(st, body)
	build_obstacles(st, body)
	build_start_and_finish(st)
	build_grandstands(st)
	build_distance_boards(st)
	st.generate_normals()
	add_mesh("Strip", st, kit.flat_material())
	build_scenery()
	kit.free()
	make_waypoints()
	place_cars()

# A point on the strip, in the node's frame: `across` right of the centre line, `along` past the start line
func at(across: float, along: float, y: float = 0.0) -> Vector3:
	return Vector3(across, y, -along)

func forward() -> Vector3:
	return -global_basis.z

## For the race: how far a point is down the strip, as a share of the way from the start line (0) to
## the finish line (1)
func progress_at(p: Vector3) -> float:
	return -to_local(p).z / length

func add_mesh(mesh_name: String, st: SurfaceTool, material: Material) -> MeshInstance3D:
	st.index()
	var mesh_instance := MeshInstance3D.new()
	mesh_instance.name = mesh_name
	mesh_instance.mesh = st.commit()
	mesh_instance.material_override = material
	if mesh_name == "Road" or mesh_name == "Ground":
		mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mesh_instance)
	return mesh_instance

func add_collider(body: StaticBody3D, centre: Vector3, size: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var collider := CollisionShape3D.new()
	collider.shape = shape
	collider.position = centre
	body.add_child(collider)

func add_flat_box(st: SurfaceTool, centre: Vector3, size: Vector3, colour: Color) -> void:
	kit.add_box(st, Transform3D(Basis(), centre), size, colour)

# The ground: grass all round, a darker verge either side and the tarmac, in the noisy ground material

func build_ground() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var end: float = length + run_off
	var palette: Array = CircuitBuilder.PALETTES[CircuitBuilder.SURF_TARMAC]
	add_quad(st, -70.0, 70.0, -behind_len - 50.0, end + 50.0, VISUAL_Y - 0.03, palette[0])
	add_quad(st, -half_width - 2.0, half_width + 2.0, -behind_len, end, VISUAL_Y - 0.015, palette[1])
	add_quad(st, -half_width - 0.3, half_width + 0.3, -behind_len, end, VISUAL_Y, palette[3])
	add_mesh("Ground", st, kit.ground_material())

func add_quad(st: SurfaceTool, left: float, right: float, near: float, far: float, y: float, colour: Color) -> void:
	var corners := [at(left, near, y), at(right, near, y), at(right, far, y), at(left, far, y)]
	for idx in [0, 2, 1, 0, 3, 2]:
		st.set_color(colour)
		st.set_uv(Vector2(corners[idx].x, corners[idx].z) * 0.09)
		st.set_normal(Vector3.UP)
		st.add_vertex(corners[idx])

# White edge lines, and a dashed centre line up to the finish

func build_lines(st: SurfaceTool) -> void:
	var end: float = length + run_off
	for side in [-1.0, 1.0]:
		add_flat_box(st, at(side * (half_width - 0.5), (end - behind_len) * 0.5, VISUAL_Y + 0.006), Vector3(0.25, 0.02, end + behind_len), WHITE)
	var s: float = 2.0
	while s < length - 3.0:
		add_flat_box(st, at(0.0, s + 1.5, VISUAL_Y + 0.006), Vector3(0.2, 0.02, 3.0), WHITE)
		s += 7.0

# Red and white concrete barriers down both sides, a wall behind the grid and a tyre wall at the end

func build_barriers(st: SurfaceTool, body: StaticBody3D) -> void:
	var end: float = length + run_off
	var s: float = -behind_len
	var k: int = 0
	while s < end:
		var e: float = minf(s + 2.4, end)
		for side in [-1.0, 1.0]:
			add_flat_box(st, at(side * (half_width + 0.5), (s + e) * 0.5, VISUAL_Y + 0.4), Vector3(0.5, 0.8, e - s + 0.02),
				RED if k % 2 == 0 else WHITE)
		s = e
		k += 1
	for side in [-1.0, 1.0]:
		add_collider(body, at(side * (half_width + 0.65), (end - behind_len) * 0.5, 1.0), Vector3(0.6, 2.6, end + behind_len + 2.0))
	# Behind the grid
	var wall: float = half_width * 2.0 + 2.0
	add_flat_box(st, at(0.0, -behind_len - 0.3, VISUAL_Y + 0.45), Vector3(wall, 0.9, 0.6), CircuitBuilder.CONCRETE)
	add_flat_box(st, at(0.0, -behind_len - 0.3, VISUAL_Y + 0.93), Vector3(wall, 0.08, 0.62), YELLOW)
	add_collider(body, at(0.0, -behind_len - 0.3, 1.0), Vector3(wall, 2.6, 0.6 + PAD * 2.0))
	# Tyre wall: two staggered rows of stacks right across, with a red and white band
	for row in 2:
		var x: float = -half_width - 0.4 + row * 0.45
		while x < half_width + 0.5:
			tyre_stack(st, at(x, end - 0.5 + row * 0.85, VISUAL_Y), 4, RED if int((x + half_width) / 0.9) % 2 == 0 else WHITE)
			x += 0.9
	add_collider(body, at(0.0, end, 1.0), Vector3(wall, 2.6, 1.8 + PAD * 2.0))

# A stack of tyres, the top one painted
func tyre_stack(st: SurfaceTool, base: Vector3, levels: int, band: Color) -> void:
	for level in levels:
		var colour: Color = band if level == levels - 1 else TYRE
		kit.add_cone(st, base + Vector3(0, level * 0.3, 0), 0.42, 0.42, 0.28, 10, colour)
	kit.add_cone(st, base + Vector3(0, levels * 0.3 - 0.019, 0), 0.2, 0.2, 0.001, 8, Color(0.04, 0.04, 0.05))

# The obstacles, each one solid box of collision round its model

func build_obstacles(st: SurfaceTool, body: StaticBody3D) -> void:
	for v in obstacles:
		var across: float = v.x
		var along: float = v.y
		var width: float = v.z
		var depth: float = 1.0
		match int(v.w):
			Obstacle.BLOCKS:
				# Concrete blocks, red and white, with a yellow stripe along the top
				var n: int = maxi(1, int(round(width / 2.0)))
				var w: float = width / n
				for b in n:
					var x: float = across - width * 0.5 + w * (b + 0.5)
					add_flat_box(st, at(x, along, VISUAL_Y + 0.5), Vector3(w - 0.06, 1.0, depth), RED if b % 2 == 0 else WHITE)
					add_flat_box(st, at(x, along, VISUAL_Y + 1.02), Vector3(w - 0.06, 0.06, depth * 0.5), YELLOW)
			Obstacle.TYRES:
				# Two staggered rows of stacks
				depth = 1.7
				var bands: Array[Color] = [RED, YELLOW, WHITE, UIStyle.SKY]
				for row in 2:
					var x: float = across - width * 0.5 + 0.45 + row * 0.45
					while x <= across + width * 0.5 - 0.4:
						tyre_stack(st, at(x, along - 0.42 + row * 0.85, VISUAL_Y), 3 + kit.rng.randi() % 2, bands[kit.rng.randi() % bands.size()])
						x += 0.9
			Obstacle.CRATES:
				# Wooden crates, some stacked two high
				depth = 1.3
				var n: int = maxi(1, int(round(width / 1.35)))
				var w: float = width / n
				for b in n:
					var x: float = across - width * 0.5 + w * (b + 0.5)
					var high: int = 2 if kit.rng.randf() < 0.45 else 1
					for level in high:
						var size: float = minf(w, depth) - 0.06 - level * 0.12
						var spin := Basis(Vector3.UP, kit.rng.randf_range(-0.12, 0.12))
						var centre: Vector3 = at(x, along, VISUAL_Y + size * 0.5 + level * (depth - 0.06))
						var colour: Color = CRATE[kit.rng.randi() % CRATE.size()]
						kit.add_box(st, Transform3D(spin, centre), Vector3(size, size, size), colour)
						# Slats across the front and back
						for face in [-1.0, 1.0]:
							kit.add_box(st, Transform3D(spin, centre + spin * Vector3(0, 0, face * size * 0.5)), Vector3(size * 0.9, size * 0.14, 0.04), colour.darkened(0.3))
		add_collider(body, at(across, along, 1.0), Vector3(width + PAD * 2.0, 2.6, depth + PAD * 2.0))

# The start line and grid, and the chequered finish line between two towers. (Nothing over the start:
# the camera looks through it at the grid, and in the menu a sign there would cover the title.)

func build_start_and_finish(st: SurfaceTool) -> void:
	add_flat_box(st, at(0.0, 0.0, VISUAL_Y + 0.006), Vector3(half_width * 2.0, 0.02, 0.4), WHITE)
	for k in grid_slot_count():
		var o: Vector3 = to_local(grid_transform(k).origin) + Vector3(0, VISUAL_Y + 0.008, 0)
		add_flat_box(st, o + at(0.0, 1.6), Vector3(2.2, 0.02, 0.2), WHITE)
		for x in [-1.1, 1.1]:
			add_flat_box(st, o + at(x, 1.0), Vector3(0.2, 0.02, 1.4), WHITE)
	var square: float = 0.7
	var column: int = 0
	var across: float = -half_width
	while across < half_width:
		for row in 2:
			add_flat_box(st, at(across + square * 0.5, length + (row - 0.5) * square, VISUAL_Y + 0.006),
				Vector3(square, 0.02, square), INK if (column + row) % 2 == 0 else WHITE)
		across += square
		column += 1
	add_finish_towers(st, length)

# A chequered tower either side of the line, with a board on top facing the cars. Nothing spans the
# road: from the chase camera, a beam overhead would hide the car just as it crosses the line.
func add_finish_towers(st: SurfaceTool, along: float) -> void:
	for side in [-1.0, 1.0]:
		var x: float = side * (half_width + 1.6)
		for level in 8:
			for half in 2:
				add_flat_box(st, at(x + (half - 0.5) * 0.5, along, VISUAL_Y + 0.25 + level * 0.5), Vector3(0.5, 0.5, 1.0),
					INK if (level + half) % 2 == 0 else WHITE)
		var board: Vector3 = at(x - side * 1.0, along, VISUAL_Y + 4.6)
		add_flat_box(st, board, Vector3(3.8, 1.2, 0.5), INK)
		add_flat_box(st, board - Vector3(0, 0.66, 0), Vector3(3.8, 0.12, 0.52), YELLOW)
		var label: Label3D = kit.make_label("FINISH", 96, 0.008, YELLOW)
		label.position = board + Vector3(0, 0.02, 0.27)
		add_child(label)

# Boards on both sides counting down the metres to the finish, facing the cars
func build_distance_boards(st: SurfaceTool) -> void:
	var to_go: float = DISTANCE_BOARD
	while to_go < length - 20.0:
		for side in [-1.0, 1.0]:
			var post: Vector3 = at(side * (half_width + 1.8), length - to_go, VISUAL_Y)
			add_flat_box(st, post + Vector3(0, 1.0, 0), Vector3(0.18, 2.0, 0.18), CircuitBuilder.WOOD_DARK)
			add_flat_box(st, post + Vector3(0, 2.3, 0), Vector3(2.0, 1.0, 0.1), WHITE)
			add_flat_box(st, post + Vector3(0, 1.77, 0), Vector3(2.0, 0.08, 0.12), RED)
			var label: Label3D = kit.make_label("%d" % int(to_go), 96, 0.009, INK)
			label.position = post + Vector3(0, 2.32, 0.06)
			add_child(label)
		to_go += DISTANCE_BOARD

# A grandstand full of fans either side of the finish, behind the barriers

func build_grandstands(st: SurfaceTool) -> void:
	var fan_colours: Array[Color] = [UIStyle.RED, UIStyle.SKY, YELLOW, WHITE, Color(0.3, 0.8, 0.4), Color(0.9, 0.4, 0.8)]
	for side in [-1.0, 1.0]:
		var s: float = length - 24.0
		while s < length + 10.0:
			for step in 6:
				var x: float = side * (half_width + 4.0 + step * 1.1 + 0.55)
				var c: Vector3 = at(x, s + 1.0, VISUAL_Y + step * 0.55 + 0.3)
				add_flat_box(st, c, Vector3(1.1, 0.6, 2.02), Color(0.55, 0.57, 0.62) if step % 2 == 0 else Color(0.6, 0.62, 0.67))
				for f in 3:
					if kit.rng.randf() < 0.75:
						var fan: Vector3 = c + at(-side * 0.1, (f - 1) * 0.65, 0.45 + kit.rng.randf() * 0.1)
						add_flat_box(st, fan, Vector3(0.36, 0.4, 0.36), fan_colours[kit.rng.randi() % fan_colours.size()])
			# Roof on posts at the back
			var back: float = side * (half_width + 4.0 + 6.8)
			if int(s - length + 24.0) % 8 == 0:
				add_flat_box(st, at(back, s + 1.0, VISUAL_Y + 2.6), Vector3(0.25, 5.2, 0.25), Color(0.3, 0.32, 0.36))
			add_flat_box(st, at(back - side * 2.6, s + 1.0, VISUAL_Y + 5.3), Vector3(6.2, 0.2, 2.02), UIStyle.NAVY)
			s += 2.0

# Trees and rocks on the grass, clear of the road and the grandstands

func build_scenery() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rng: RandomNumberGenerator = kit.rng
	var along: float = -behind_len - 30.0
	while along < length + run_off + 30.0:
		var across: float = -50.0
		while across < 50.0:
			var x: float = across + rng.randf_range(-1.3, 1.3)
			var z: float = along + rng.randf_range(-1.3, 1.3)
			across += 3.6
			var clear: float = absf(x) - half_width
			if clear < 3.0:
				continue
			if clear < 13.0 and z > length - 26.0 and z < length + 12.0:
				continue   # the grandstands
			var ground: Vector3 = at(x, z, VISUAL_Y)
			var roll: float = rng.randf()
			if roll < 0.14 and clear > 5.0:
				kit.add_pine(st, ground, rng.randf_range(0.9, 1.35), false)
			elif roll < 0.2 and clear > 5.0:
				kit.add_round_tree(st, ground, rng.randf_range(0.9, 1.25))
			elif roll < 0.25:
				kit.add_rock(st, ground, Vector3(0.7, 0.5, 0.7) * rng.randf_range(0.6, 1.2), CircuitBuilder.ROCK.darkened(rng.randf() * 0.2))
		along += 3.6
	st.generate_normals()
	add_mesh("Scenery", st, kit.flat_material())

# Waypoints: a line through the best gap in each row of obstacles, held straight through each row
# and easing across between them, then down the middle of the run-off. They are close together, so
# the AI always aims a few metres ahead along the line and turns in good time.

func make_waypoints() -> void:
	waypoints = route_from(GRID_SIDE)
	player_waypoints = route_from(-GRID_SIDE)
	if ai_vehicle != null:
		ai_vehicle.waypoints = waypoints
		ai_vehicle.set_ai_line(waypoints, PackedVector3Array(), false)
	if player_vehicle != null:
		player_vehicle.waypoints = player_waypoints
		player_vehicle.set_ai_line(player_waypoints, PackedVector3Array(), false)

func route_from(lane: float, start_along: float = -GRID_BACK) -> PackedVector3Array:
	var rows: Dictionary = {}   # along -> [Vector2(left edge, right edge)]
	for v in obstacles:
		if not rows.has(v.y):
			rows[v.y] = []
		rows[v.y].append(Vector2(v.x - v.z * 0.5, v.x + v.z * 0.5))
	var alongs: Array = rows.keys()
	alongs.sort()
	var keys := plan_obstacle_gaps(rows, alongs, lane, start_along)
	var route := PackedVector3Array()
	var k: int = 0
	var s: float = start_along + WAYPOINT_GAP
	while s < length + run_off - 4.0:
		while k < keys.size() - 2 and s > keys[k + 1].x:
			k += 1
		var a: Vector2 = keys[k]
		var b: Vector2 = keys[k + 1]
		var across: float = b.y if s >= b.x else lerpf(a.y, b.y, smoothstep(a.x, b.x, s))
		route.append(to_global(at(across, s)))
		s += WAYPOINT_GAP
	return route

# Pick gaps as a sequence. Entering the closest gap at each row can leave a large
# swerve on the way to the next one.
func plan_obstacle_gaps(rows: Dictionary, alongs: Array, grid_lane: float, start_along: float = -GRID_BACK) -> Array[Vector2]:
	var row_positions: Array[float] = [start_along]
	var lanes: Array[PackedFloat32Array] = [PackedFloat32Array([grid_lane])]
	for along in alongs:
		row_positions.append(along)
		lanes.append(safe_lanes(rows[along]))
	row_positions.append(maxf(length, row_positions.back() + LINE_LEAVE + 4.0))
	lanes.append(PackedFloat32Array([0.0]))
	var parents: Array[PackedInt32Array] = [PackedInt32Array()]
	var costs := PackedFloat32Array([0.0])
	for row in range(1, lanes.size()):
		var room := maxf(row_positions[row] - row_positions[row - 1] - LINE_UP - LINE_LEAVE, 1.0)
		var costs_here := PackedFloat32Array()
		var previous_choices := PackedInt32Array()
		for across in lanes[row]:
			var best := INF
			var best_index := 0
			for i in lanes[row - 1].size():
				var move := across - lanes[row - 1][i]
				var cost := costs[i] + move * move / room
				if cost < best:
					best = cost
					best_index = i
			costs_here.append(best + across * across * 0.002)
			previous_choices.append(best_index)
		costs = costs_here
		parents.append(previous_choices)
	var chosen := PackedFloat32Array()
	chosen.resize(lanes.size())
	var choice := 0
	for row in range(lanes.size() - 1, 0, -1):
		chosen[row] = lanes[row][choice]
		choice = parents[row][choice]
	var keys: Array[Vector2] = [Vector2(start_along, grid_lane)]
	for row in range(1, lanes.size() - 1):
		keys.append(Vector2(row_positions[row] - LINE_UP, chosen[row]))
		keys.append(Vector2(row_positions[row] + LINE_LEAVE, chosen[row]))
	keys.append(Vector2(row_positions.back(), 0.0))
	return keys

func safe_lanes(spans: Array) -> PackedFloat32Array:
	spans.sort_custom(func(a: Vector2, b: Vector2): return a.x < b.x)
	var gaps: Array[Vector2] = []
	var left: float = -half_width
	for span: Vector2 in spans:
		if span.x > left:
			gaps.append(Vector2(left, span.x))
		left = maxf(left, span.y)
	if left < half_width:
		gaps.append(Vector2(left, half_width))
	var candidates := PackedFloat32Array()
	var widest := Vector2.ZERO
	for gap in gaps:
		# The road edge has a barrier too, but the car can run closer to that
		var lo: float = gap.x + (CAR_CLEAR if gap.x > -half_width else CAR_CLEAR * 0.7)
		var hi: float = gap.y - (CAR_CLEAR if gap.y < half_width else CAR_CLEAR * 0.7)
		if gap.y - gap.x > widest.y - widest.x:
			widest = gap
		if lo <= hi:
			var steps := maxi(ceili((hi - lo) / 0.75), 1)
			for step in steps + 1:
				candidates.append(lerpf(lo, hi, float(step) / steps))
	if candidates.is_empty():
		candidates.append((widest.x + widest.y) * 0.5)
	return candidates

func grid_slot_count() -> int:
	return maxi(1, 1 + RaceSettings.ai_count) if in_race else 2

# Grid slot k: 2-wide rows behind the start line (side-by-side for 2 cars, staggered rows for larger grids).
# Facing +z in the transform's own axes means facing down the strip.
func grid_transform(k: int) -> Transform3D:
	var row: int = k / 2
	var side: float = GRID_SIDE if k % 2 == 0 else -GRID_SIDE
	var stagger: float = (1.2 if k % 2 == 1 and grid_slot_count() > 2 else 0.0)
	var along: float = -GRID_BACK - float(row) * 4.8 - stagger
	var spot: Vector3 = to_global(at(side, along))
	return Transform3D(Basis.looking_at(-forward(), Vector3.UP), spot)

func place_cars() -> void:
	var cars: Array = [ai_vehicle, player_vehicle]
	for k in cars.size():
		var car: Vehicle = cars[k]
		if car == null:
			continue
		var slot: Transform3D = grid_transform(k)
		car.global_position = slot.origin
		var f: Vector3 = slot.basis.z
		car.get_node("Container").rotation.y = atan2(f.x, f.z)
	if view != null and player_vehicle != null:
		view.global_position = player_vehicle.global_position
	get_parent().set("finish_line", to_global(at(0.0, length)))

# Cars thrown out of the barriers, AI cars pinned on an obstacle, and cars past the finish

func _physics_process(delta: float) -> void:
	for node in get_tree().get_nodes_in_group("vehicles"):
		var car := node as Vehicle
		if car == null or car.owner != owner:
			continue
		var p: Vector3 = to_local(car.sphere.global_position)
		var along: float = -p.z
		var outside: bool = absf(p.x) > half_width + 2.5 or p.y < -4.0 or along < -behind_len - 2.0 or along > length + run_off + 2.0
		if outside and car.burn_time <= 0.0:
			off_track[car] = off_track.get(car, 0.0) + delta
			if off_track[car] > OFF_TRACK_TIME:
				off_track[car] = 0.0
				put_back(car)
		else:
			off_track[car] = 0.0
		# The AI can't reverse off an obstacle it has nosed into, so free it
		var pinned: bool = car.ai_controlled and not car.controls_locked and car.burn_time <= 0.0 \
			and car.spin_time <= 0.0 and car.sphere.linear_velocity.length() < STUCK_SPEED and along < length
		stuck_for[car] = stuck_for.get(car, 0.0) + delta if pinned else 0.0
		if stuck_for[car] > STUCK_TIME:
			stuck_for[car] = 0.0
			put_back(car)
		if along > length + STOP_AFTER:
			if in_race:
				car.controls_locked = true
			elif along > length + run_off - MENU_RESET:
				send_to_grid(car)

# Back on the road where it was, but in line with the next gap on its route, facing down the strip
# and aiming for that gap
func put_back(car: Vehicle) -> void:
	var route: PackedVector3Array = car.waypoints if not car.waypoints.is_empty() else waypoints
	var along: float = maxf(-to_local(car.sphere.global_position).z - 1.0, -GRID_BACK)
	var next: int = route.size() - 1
	for i in route.size():
		if -to_local(route[i]).z > along + 1.0:
			next = i
			break
	var spot: Vector3 = to_global(at(to_local(route[next]).x, along, 0.5))
	place(car, spot)

# Menu only: start the run again from the grid
func send_to_grid(car: Vehicle) -> void:
	var slot: Transform3D = grid_transform(0 if car == ai_vehicle else 1)
	place(car, slot.origin + Vector3(0, 0.5, 0))
	if view != null and view.get("target") == car:
		view.global_position = car.get_vehicle_position()

# Respawn the car (stopped, and briefly a ghost) at a spot of our choosing, facing down the strip:
# respawn() goes back to the newest safe spot old enough, so hand it just this one
func place(car: Vehicle, spot: Vector3) -> void:
	var saved: Array[Dictionary] = car.safe_spots.duplicate()
	car.safe_spots.clear()
	car.safe_spots.append({"position": spot, "basis": Basis.looking_at(-forward(), Vector3.UP), "time": car.clock - 100.0})
	car.respawn()
	car.safe_spots = saved
