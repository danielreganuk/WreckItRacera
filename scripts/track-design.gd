class_name TrackDesign
extends RefCounted

# A track laid out in the TRACK BUILDER (track-builder.gd), and how it becomes a circuit.
#
# A design is a chain of pieces, driven in order from the start/finish straight:
#   {"type": "start", "length": m}              piece 0, always: the grid, the line and the pit lane
#   {"type": "straight", "length": m}
#   {"type": "corner", "angle": degrees, "radius": 0..2}   positive angles turn right; TIGHT, MEDIUM, WIDE
# Every piece also has a terrain (a Vehicle.Surface), a width (NARROW, NORMAL, WIDE) and a feature (a
# jump, a run of bumps, a boost pad or a water splash). The design as a whole says which side the pit
# lane is on, if it has one.
# Wherever the last piece ends, the shortest smooth road back onto the start line closes the lap: a
# Dubins path, made of arcs and a straight. So every design is a lap, and the builder shows it whole.
# A lap that crosses itself can't be raced (the barriers would run across the road): trace() finds
# where. to_layout() turns a design into the exports of a CircuitBuilder (custom-circuit.gd).
# Designs are saved as JSON in user://tracks/.

const TRACK_DIR := "user://tracks"

const START_LENGTH: float = 72.0
const START_HEADING: float = 0.0     # the start straight runs along +x
const PIT_ENTRY_AT: float = 2.0      # these along the start straight
const GRID_AT: float = 18.0
const FINISH_AT: float = 25.0
const PIT_EXIT_AT: float = 71.0

const RADII: Array[float] = [14.0, 22.0, 34.0]
const RADIUS_NAMES: Array[String] = ["TIGHT", "MEDIUM", "WIDE"]
const WIDTH_SCALES: Array[float] = [0.8, 1.0, 1.25]
const WIDTH_NAMES: Array[String] = ["NARROW", "NORMAL", "WIDE"]
const MIN_ANGLE: float = 15.0
const MAX_ANGLE: float = 180.0
const MIN_LENGTH: float = 5.0
const MAX_LENGTH: float = 120.0
const MAX_PIECES: int = 80

const TERRAINS: Array[int] = [CircuitBuilder.SURF_TARMAC, CircuitBuilder.SURF_GRAVEL, CircuitBuilder.SURF_SAND,
	CircuitBuilder.SURF_SNOW, CircuitBuilder.SURF_MUD]
const TERRAIN_NAMES := {CircuitBuilder.SURF_TARMAC: "TARMAC", CircuitBuilder.SURF_GRAVEL: "GRAVEL",
	CircuitBuilder.SURF_SAND: "SAND", CircuitBuilder.SURF_SNOW: "SNOW", CircuitBuilder.SURF_MUD: "MUD"}
# Road half width for each terrain, at NORMAL width
const TERRAIN_WIDTHS := {CircuitBuilder.SURF_TARMAC: 5.5, CircuitBuilder.SURF_GRAVEL: 4.6,
	CircuitBuilder.SURF_SAND: 5.0, CircuitBuilder.SURF_SNOW: 5.5, CircuitBuilder.SURF_MUD: 4.6}

enum Feature { NONE, JUMP, BUMPS, BOOST, WATER }
const FEATURE_NAMES: Array[String] = ["NONE", "JUMP", "BUMPS", "BOOST", "WATER"]
const JUMP_HEIGHT: float = 1.5
const JUMP_RUN_UP: float = 8.0
const BUMP_HEIGHT: float = 0.42

# The auto-close tries the gentlest of these radii first
const CLOSE_RADII: Array[float] = [26.0, 20.0, 15.0]

# Clash checks: two stretches of road clash when closer than both half widths plus this
const CLEARANCE: float = 3.0
const STAND_EXTRA: float = 10.0   # the grandstand, beside the start straight
const PIT_EXTRA: float = 18.0     # the pit lane and garages, on the pit side of it
const CLASH_STEP: int = 2         # check every this many samples
const CLASH_CELL: float = 16.0

const SAMPLE: float = 1.0         # trace() puts a point about this often

# Designs

static func start_piece(terrain: int = CircuitBuilder.SURF_TARMAC) -> Dictionary:
	return {"type": "start", "length": START_LENGTH, "terrain": terrain, "width": 1, "feature": Feature.NONE}

static func straight(length: float, terrain: int, width: int = 1, feature: int = Feature.NONE) -> Dictionary:
	return {"type": "straight", "length": length, "terrain": terrain, "width": width, "feature": feature}

static func corner(angle: float, radius: int, terrain: int, width: int = 1, feature: int = Feature.NONE) -> Dictionary:
	return {"type": "corner", "angle": angle, "radius": radius, "terrain": terrain, "width": width, "feature": feature}

static func new_design(track_name: String = "MY TRACK") -> Dictionary:
	return {"name": track_name, "pit": 0, "pieces": [start_piece()]}

# The track you start with: every terrain, every feature, and room to change it all
static func default_design() -> Dictionary:
	const T := CircuitBuilder.SURF_TARMAC
	const G := CircuitBuilder.SURF_GRAVEL
	const S := CircuitBuilder.SURF_SAND
	const I := CircuitBuilder.SURF_SNOW
	const M := CircuitBuilder.SURF_MUD
	return {"name": "FIRST LAP", "pit": -1, "pieces": [
		start_piece(T),
		corner(90, 1, T),
		straight(30, G, 1, Feature.JUMP),
		corner(90, 1, G),
		straight(25, S, 2, Feature.BOOST),
		corner(-45, 0, S, 2),
		straight(20, S, 1, Feature.BUMPS),
		corner(45, 0, I),
		straight(30, I),
		corner(90, 2, I),
		straight(25, M, 1, Feature.WATER),
		corner(60, 1, M),
	]}

static func is_corner(piece: Dictionary) -> bool:
	return piece["type"] == "corner"

static func radius_of(piece: Dictionary) -> float:
	return piece.get("r", RADII[clampi(int(piece.get("radius", 1)), 0, RADII.size() - 1)])

static func piece_length(piece: Dictionary) -> float:
	if is_corner(piece):
		return radius_of(piece) * deg_to_rad(absf(piece["angle"]))
	return piece["length"]

static func half_width(piece: Dictionary) -> float:
	return TERRAIN_WIDTHS[piece["terrain"]] * WIDTH_SCALES[piece["width"]]

static func describe(piece: Dictionary) -> String:
	match piece["type"]:
		"start":
			return "START / FINISH STRAIGHT"
		"straight":
			return "%d M STRAIGHT" % int(piece["length"])
	var angle: float = piece["angle"]
	var turn: String = "HAIRPIN" if absf(angle) >= 180.0 else "%d° %s" % [int(absf(angle)), RADIUS_NAMES[piece["radius"]]]
	return "%s %s" % [turn, "RIGHT" if angle > 0.0 else "LEFT"]

# The pose (position, heading) `t` of the way along a piece that starts at pose (p, h). Headings are
# angles in the x-z plane, from +x towards +z; seen from above, a bigger heading is a turn to the right.
static func along_piece(piece: Dictionary, p: Vector2, h: float, t: float) -> Array:
	if is_corner(piece):
		var a: float = deg_to_rad(piece["angle"])
		var r: float = radius_of(piece)
		var turn: float = signf(a)
		var centre: Vector2 = p + Vector2.from_angle(h + turn * PI / 2.0) * r
		var heading: float = h + a * t
		return [centre + Vector2.from_angle(heading - turn * PI / 2.0) * r, heading]
	return [p + Vector2.from_angle(h) * piece["length"] * t, h]

# The whole lap, as points about a metre apart. Returns:
#   pos, heading, half (half width), terrain, piece (index, or -1 on the auto-close), s (distance along)
#   starts: per piece, its first point; length; closing (the auto-close pieces); close_length
#   clashes: where the lap crosses itself; ok: true when it doesn't
static func trace(design: Dictionary) -> Dictionary:
	var out := {"pos": PackedVector2Array(), "heading": PackedFloat32Array(), "half": PackedFloat32Array(),
		"terrain": PackedInt32Array(), "piece": PackedInt32Array(), "s": PackedFloat32Array(), "starts": [],
		"length": 0.0}
	var pieces: Array = design["pieces"]
	var p := Vector2.ZERO
	var h: float = START_HEADING
	for k in pieces.size():
		out["starts"].append(out["pos"].size())
		var end: Array = add_samples(out, pieces[k], k, p, h)
		p = end[0]
		h = end[1]
	var style: Dictionary = pieces[pieces.size() - 1]
	var closing: Array = find_closing(out, design, p, h, style)
	out["close_from"] = out["pos"].size()
	var close_length: float = 0.0
	for piece in closing:
		close_length += piece_length(piece)
		var end: Array = add_samples(out, piece, -1, p, h)
		p = end[0]
		h = end[1]
	out["closing"] = closing
	out["close_length"] = close_length
	out["clashes"] = find_clashes(out, design)
	out["ok"] = out["clashes"].is_empty()
	return out

static func add_samples(out: Dictionary, piece: Dictionary, index: int, p: Vector2, h: float) -> Array:
	var length: float = piece_length(piece)
	var end: Array = along_piece(piece, p, h, 1.0)
	if length < 0.01:
		return end
	var n: int = maxi(1, int(ceil(length / SAMPLE)))
	var half: float = half_width(piece)
	for i in n:
		var pose: Array = along_piece(piece, p, h, float(i) / n)
		out["pos"].append(pose[0])
		out["heading"].append(pose[1])
		out["half"].append(half)
		out["terrain"].append(piece["terrain"])
		out["piece"].append(index)
		out["s"].append(out["length"] + length * i / n)
	out["length"] += length
	return end

# The pose at distance s round the lap
static func pose_at(traced: Dictionary, s: float) -> Array:
	var pos: PackedVector2Array = traced["pos"]
	var along: PackedFloat32Array = traced["s"]
	var total: float = traced["length"]
	s = fposmod(s, total)
	var lo: int = 0
	var hi: int = pos.size() - 1
	while lo < hi:
		var mid: int = (lo + hi + 1) / 2
		if along[mid] <= s:
			lo = mid
		else:
			hi = mid - 1
	var j: int = (lo + 1) % pos.size()
	var next_s: float = along[j] if j > 0 else total
	var t: float = (s - along[lo]) / maxf(next_s - along[lo], 0.0001)
	var heading: float = lerp_angle(traced["heading"][lo], traced["heading"][j], t)
	return [pos[lo].lerp(pos[j], t), heading]

# Auto-close

# The shortest smooth road from the end pose back onto the start line that keeps clear of the rest of
# the lap, gentlest radius first. If every way back clashes, the shortest of them.
static func find_closing(traced: Dictionary, design: Dictionary, p: Vector2, h: float, style: Dictionary) -> Array:
	if p.length() < 0.05 and absf(angle_difference(h, START_HEADING)) < 0.002:
		return []
	var cells: Dictionary = clash_cells(traced, 0, traced["pos"].size())
	var fallback: Array = []
	var fallback_length: float = INF
	for r in CLOSE_RADII:
		var options: Array = dubins(p, h, Vector2.ZERO, START_HEADING, r)
		options.sort_custom(func(a, b): return a[0] < b[0])
		for option in options:
			var pieces: Array = []
			for raw in option[1]:
				var piece: Dictionary = raw.duplicate()
				piece["terrain"] = style["terrain"]
				piece["width"] = style["width"]
				piece["feature"] = Feature.NONE
				pieces.append(piece)
			if option[0] < fallback_length:
				fallback = pieces
				fallback_length = option[0]
			if not closing_clashes(traced, design, cells, pieces, p, h):
				return pieces
	return fallback

static func closing_clashes(traced: Dictionary, design: Dictionary, cells: Dictionary, pieces: Array, p: Vector2, h: float) -> bool:
	var trial := {"pos": PackedVector2Array(), "heading": PackedFloat32Array(), "half": PackedFloat32Array(),
		"terrain": PackedInt32Array(), "piece": PackedInt32Array(), "s": PackedFloat32Array(), "starts": [],
		"length": traced["length"]}
	for piece in pieces:
		var end: Array = add_samples(trial, piece, -1, p, h)
		p = end[0]
		h = end[1]
	var total: float = trial["length"]
	var i: int = 0
	while i < trial["pos"].size():
		if not clashes_at(traced, design, cells, trial, i, total).is_empty():
			return true
		i += CLASH_STEP
	return false

# Dubins paths from pose (p0, h0) to (p1, h1) with turns of radius r: every one of the six kinds that
# exists, as [length, pieces]. Each is checked by driving it, so only true paths come back.
static func dubins(p0: Vector2, h0: float, p1: Vector2, h1: float, r: float) -> Array:
	var delta: Vector2 = p1 - p0
	var d: float = delta.length() / r
	var theta: float = fposmod(atan2(delta.y, delta.x), TAU) if delta.length() > 0.0001 else 0.0
	var a: float = fposmod(h0 - theta, TAU)
	var b: float = fposmod(h1 - theta, TAU)
	var sa: float = sin(a)
	var sb: float = sin(b)
	var ca: float = cos(a)
	var cb: float = cos(b)
	var cab: float = cos(a - b)
	var dd: float = d * d
	var words: Array = []   # [kind, t, p, q], in units of r
	var p_sq: float = 2.0 + dd - 2.0 * cab + 2.0 * d * (sa - sb)
	if p_sq >= 0.0:
		var tmp: float = atan2(cb - ca, d + sa - sb)
		words.append(["LSL", fposmod(tmp - a, TAU), sqrt(p_sq), fposmod(b - tmp, TAU)])
	p_sq = 2.0 + dd - 2.0 * cab + 2.0 * d * (sb - sa)
	if p_sq >= 0.0:
		var tmp: float = atan2(ca - cb, d - sa + sb)
		words.append(["RSR", fposmod(a - tmp, TAU), sqrt(p_sq), fposmod(tmp - b, TAU)])
	p_sq = -2.0 + dd + 2.0 * cab + 2.0 * d * (sa + sb)
	if p_sq >= 0.0:
		var pp: float = sqrt(p_sq)
		var tmp: float = atan2(-ca - cb, d + sa + sb) - atan2(-2.0, pp)
		words.append(["LSR", fposmod(tmp - a, TAU), pp, fposmod(tmp - b, TAU)])
	p_sq = -2.0 + dd + 2.0 * cab - 2.0 * d * (sa + sb)
	if p_sq >= 0.0:
		var pp: float = sqrt(p_sq)
		var tmp: float = atan2(ca + cb, d - sa - sb) - atan2(2.0, pp)
		words.append(["RSL", fposmod(a - tmp, TAU), pp, fposmod(b - tmp, TAU)])
	var c: float = (6.0 - dd + 2.0 * cab + 2.0 * d * (sa - sb)) / 8.0
	if absf(c) <= 1.0:
		var phi: float = atan2(ca - cb, d - sa + sb)
		var pp: float = fposmod(TAU - acos(c), TAU)
		var t: float = fposmod(a - phi + pp / 2.0, TAU)
		words.append(["RLR", t, pp, fposmod(a - b - t + pp, TAU)])
	c = (6.0 - dd + 2.0 * cab + 2.0 * d * (sb - sa)) / 8.0
	if absf(c) <= 1.0:
		var phi: float = atan2(ca - cb, d + sa - sb)
		var pp: float = fposmod(TAU - acos(c), TAU)
		var t: float = fposmod(-a - phi + pp / 2.0, TAU)
		words.append(["LRL", t, pp, fposmod(b - a - t + pp, TAU)])

	var out: Array = []
	for word in words:
		var pieces: Array = []
		var total: float = 0.0
		for k in 3:
			var amount: float = word[k + 1]
			if amount < 0.0001:
				continue
			var letter: String = word[0][k]
			total += amount * r
			if letter == "S":
				pieces.append({"type": "straight", "length": amount * r})
			else:
				# Dubins' L turns towards bigger headings, which here is to the right
				var degrees: float = rad_to_deg(amount) * (1.0 if letter == "L" else -1.0)
				pieces.append({"type": "corner", "angle": degrees, "r": r})
		# Drive it, to be sure it gets there
		var p: Vector2 = p0
		var h: float = h0
		for piece in pieces:
			var end: Array = along_piece(piece, p, h, 1.0)
			p = end[0]
			h = end[1]
		if p.distance_to(p1) < 0.05 and absf(angle_difference(h, h1)) < 0.002:
			out.append([total, pieces])
	return out

# Clashes: two points of the lap closer than their widths allow, that aren't just neighbours along it

static func clash_cells(traced: Dictionary, from: int, to: int) -> Dictionary:
	var cells: Dictionary = {}
	var pos: PackedVector2Array = traced["pos"]
	var i: int = from
	while i < to:
		var key := Vector2i(floori(pos[i].x / CLASH_CELL), floori(pos[i].y / CLASH_CELL))
		if not cells.has(key):
			cells[key] = PackedInt32Array()
		cells[key].append(i)
		i += CLASH_STEP
	return cells

# How far past its road edge a point of the start straight needs the next road to stay, towards `to`
static func start_extra(traced: Dictionary, design: Dictionary, i: int, to: Vector2) -> float:
	var right: Vector2 = Vector2.from_angle(traced["heading"][i] + PI / 2.0)
	var side: float = signf((to - traced["pos"][i]).dot(right))
	var pit: int = design.get("pit", 0)
	return PIT_EXTRA if pit != 0 and side == pit else STAND_EXTRA

# The points of `traced` (hashed in `cells`) that clash with point i of `other`, on a lap `total` long
static func clashes_at(traced: Dictionary, design: Dictionary, cells: Dictionary, other: Dictionary, i: int, total: float) -> PackedInt32Array:
	var found := PackedInt32Array()
	var p: Vector2 = other["pos"][i]
	var hi: float = other["half"][i]
	var si: float = other["s"][i]
	var start_i: bool = other["piece"][i] == 0
	var reach: int = int(ceil((hi + 8.0 + CLEARANCE + PIT_EXTRA) / CLASH_CELL))
	var centre := Vector2i(floori(p.x / CLASH_CELL), floori(p.y / CLASH_CELL))
	for dx in range(-reach, reach + 1):
		for dz in range(-reach, reach + 1):
			var list = cells.get(centre + Vector2i(dx, dz))
			if list == null:
				continue
			for j in list:
				var q: Vector2 = traced["pos"][j]
				var limit: float = hi + traced["half"][j] + CLEARANCE
				if start_i:
					limit += start_extra(other, design, i, q)
				if traced["piece"][j] == 0:
					limit += start_extra(traced, design, j, p)
				var gap: float = absf(si - traced["s"][j])
				gap = minf(gap, total - gap)
				if gap > limit * 1.25 + 4.0 and p.distance_squared_to(q) < limit * limit:
					found.append(j)
	return found

static func find_clashes(traced: Dictionary, design: Dictionary) -> PackedVector2Array:
	var spots := PackedVector2Array()
	var count: int = traced["pos"].size()
	var cells: Dictionary = clash_cells(traced, 0, count)
	var i: int = 0
	while i < count:
		var hits: PackedInt32Array = clashes_at(traced, design, cells, traced, i, traced["length"])
		for j in hits:
			var spot: Vector2 = (traced["pos"][i] + traced["pos"][j]) * 0.5
			var known: bool = false
			for other in spots:
				if other.distance_to(spot) < 24.0:
					known = true
					break
			if not known:
				spots.append(spot)
		i += CLASH_STEP
	return spots

# Features, as stretches of the lap: {kind, from, to, at} in metres round it. `at` is the lip of a
# jump, the first bump of a run, or the middle of a boost pad or a splash.
static func features(design: Dictionary, traced: Dictionary) -> Array:
	var out: Array = []
	var pieces: Array = design["pieces"]
	for k in pieces.size():
		var piece: Dictionary = pieces[k]
		var kind: int = piece["feature"]
		if kind == Feature.NONE or piece["type"] == "start":
			continue
		var start: float = traced["s"][traced["starts"][k]]
		var length: float = piece_length(piece)
		match kind:
			Feature.JUMP:
				var lip: float = start + clampf(length * 0.6, minf(JUMP_RUN_UP, length), maxf(length - 3.0, 0.0))
				out.append({"kind": kind, "from": lip - JUMP_RUN_UP, "to": lip + CircuitBuilder.KICKER_DROP, "at": lip})
			Feature.BUMPS:
				var count: int = bump_count(length)
				var first: float = start + 3.0
				out.append({"kind": kind, "from": first - CircuitBuilder.WHOOP_LENGTH * 0.5,
					"to": first + (count - 1) * CircuitBuilder.WHOOP_GAP + CircuitBuilder.WHOOP_LENGTH * 0.5, "at": first, "count": count})
			Feature.BOOST:
				var mid: float = start + length * 0.5
				out.append({"kind": kind, "from": mid - CircuitBuilder.PAD_LENGTH * 0.5, "to": mid + CircuitBuilder.PAD_LENGTH * 0.5, "at": mid})
			Feature.WATER:
				var mid: float = start + length * 0.5
				var span: float = splash_length(length)
				out.append({"kind": kind, "from": mid - span * 0.5, "to": mid + span * 0.5, "at": mid, "length": span})
	return out

static func bump_count(length: float) -> int:
	return clampi(int((length - 4.0) / CircuitBuilder.WHOOP_GAP) + 1, 1, 6)

static func splash_length(length: float) -> float:
	return clampf(length * 0.7, 6.0, 16.0)

# The design as CircuitBuilder exports

static func to_layout(design: Dictionary) -> Dictionary:
	var traced: Dictionary = trace(design)
	var pos: PackedVector2Array = traced["pos"]
	var along: PackedFloat32Array = traced["s"]
	var total: float = traced["length"]

	# Control points every 4 m or so: the builder's smooth curve through them is the lap again
	var points := PackedVector2Array()
	var n: int = maxi(int(round(total / 4.0)), 12)
	for k in n:
		points.append(pose_at(traced, total * k / n)[0])

	# A section wherever the terrain or the width changes (the auto-close carries on the last piece's)
	var sections := PackedVector4Array()
	var pieces: Array = design["pieces"]
	var last: Dictionary = pieces[pieces.size() - 1]
	for k in pieces.size():
		var piece: Dictionary = pieces[k]
		var before: Dictionary = last if k == 0 else pieces[k - 1]
		if k > 0 and before["terrain"] == piece["terrain"] and before["width"] == piece["width"]:
			continue
		var at: Vector2 = pos[traced["starts"][k]]
		sections.append(Vector4(at.x, at.y, piece["terrain"], half_width(piece)))

	var kickers := PackedVector4Array()
	var whoops := PackedVector4Array()
	var pads := PackedVector2Array()
	var fords := PackedVector3Array()
	for feature in features(design, traced):
		var at: Vector2 = pose_at(traced, feature["at"])[0]
		match feature["kind"]:
			Feature.JUMP:
				kickers.append(Vector4(at.x, at.y, JUMP_HEIGHT, JUMP_RUN_UP))
			Feature.BUMPS:
				whoops.append(Vector4(at.x, at.y, BUMP_HEIGHT, feature["count"]))
			Feature.BOOST:
				pads.append(at)
			Feature.WATER:
				fords.append(Vector3(at.x, at.y, feature["length"]))

	var forward := Vector2.from_angle(START_HEADING)
	var pit: int = design.get("pit", 0)
	return {
		"points": points,
		"sections": sections,
		"finish_point": forward * FINISH_AT,
		"grid_point": forward * GRID_AT,
		"kickers": kickers,
		"whoops": whoops,
		"boost_pads": pads,
		"fords": fords,
		"pit_entry": forward * PIT_ENTRY_AT if pit != 0 else Vector2.ZERO,
		"pit_exit": forward * PIT_EXIT_AT if pit != 0 else Vector2.ZERO,
		"pit_side": float(pit) if pit != 0 else -1.0,
		"scenery_seed": absi(hash(design.get("name", ""))) % 997 + 1,
	}

# Saving and loading

static func file_name(track_name: String) -> String:
	var slug: String = ""
	for ch in track_name.strip_edges().to_lower():
		slug += ch if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") else "-"
	while slug.contains("--"):
		slug = slug.replace("--", "-")
	slug = slug.trim_prefix("-").trim_suffix("-")
	return TRACK_DIR + "/" + (slug if slug != "" else "track") + ".json"

static func save(design: Dictionary) -> String:
	DirAccess.make_dir_recursive_absolute(TRACK_DIR)
	var path: String = file_name(design["name"])
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return ""
	file.store_string(JSON.stringify(design, "\t"))
	return path

static func load_file(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not data is Dictionary:
		return {}
	return sanitize(data)

static func delete_file(path: String) -> void:
	DirAccess.remove_absolute(path)

# Every saved design, newest first: [{path, name, length, modified}]
static func list_saved() -> Array:
	var out: Array = []
	var dir := DirAccess.open(TRACK_DIR)
	if dir == null:
		return out
	for file in dir.get_files():
		if not file.ends_with(".json"):
			continue
		var path: String = TRACK_DIR + "/" + file
		var design: Dictionary = load_file(path)
		if design.is_empty():
			continue
		var length: float = 0.0
		for piece in design["pieces"]:
			length += piece_length(piece)
		out.append({"path": path, "name": design["name"], "length": length, "pieces": design["pieces"].size(),
			"modified": FileAccess.get_modified_time(path)})
	out.sort_custom(func(a, b): return a["modified"] > b["modified"])
	return out

static func load_latest() -> Dictionary:
	for entry in list_saved():
		var design: Dictionary = load_file(entry["path"])
		if not design.is_empty():
			return design
	return default_design()

# A design read from a file, made safe to build: known values only, numbers in range
static func sanitize(data: Dictionary) -> Dictionary:
	var raw_pieces = data.get("pieces", [])
	if not raw_pieces is Array:
		return {}
	var pieces: Array = []
	for raw in raw_pieces:
		if not raw is Dictionary:
			continue
		var terrain: int = int(raw.get("terrain", CircuitBuilder.SURF_TARMAC))
		if not TERRAINS.has(terrain):
			terrain = CircuitBuilder.SURF_TARMAC
		var width: int = clampi(int(raw.get("width", 1)), 0, WIDTH_SCALES.size() - 1)
		var feature: int = clampi(int(raw.get("feature", Feature.NONE)), 0, FEATURE_NAMES.size() - 1)
		var kind: String = str(raw.get("type", ""))
		if pieces.is_empty():
			var start := start_piece(terrain)
			start["width"] = width
			pieces.append(start)
			if kind == "start":
				continue
		match kind:
			"straight":
				pieces.append(straight(clampf(float(raw.get("length", 20.0)), MIN_LENGTH, MAX_LENGTH), terrain, width, feature))
			"corner":
				var angle: float = float(raw.get("angle", 90.0))
				var size: float = clampf(absf(angle), MIN_ANGLE, MAX_ANGLE)
				pieces.append(corner(size if angle >= 0.0 else -size, clampi(int(raw.get("radius", 1)), 0, RADII.size() - 1),
					terrain, width, feature))
		if pieces.size() >= MAX_PIECES:
			break
	if pieces.is_empty():
		pieces.append(start_piece())
	var track_name: String = str(data.get("name", "MY TRACK")).strip_edges().to_upper().left(20)
	return {"name": track_name if track_name != "" else "MY TRACK", "pit": clampi(int(data.get("pit", 0)), -1, 1),
		"pieces": pieces}
