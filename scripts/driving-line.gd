class_name DrivingLine
extends RefCounted

var points: PackedVector3Array
var closed: bool
var length: float
var _distances := PackedFloat32Array()
var _curvatures := PackedFloat32Array()

func _init(route: PackedVector3Array, looped: bool) -> void:
	closed = looped
	for point in route:
		if points.is_empty() or points[-1].distance_squared_to(point) > 0.01:
			points.append(point)
	if closed and points.size() > 2 and points[0].distance_squared_to(points[-1]) < 0.01:
		points.remove_at(points.size() - 1)
	var segments := points.size() if closed else points.size() - 1
	_distances.append(0.0)
	for i in segments:
		var span := points[(i + 1) % points.size()] - points[i]
		length += maxf(Vector2(span.x, span.z).length(), 0.01)
		_distances.append(length)
	if points.size() < 2:
		return
	for i in _distances.size():
		var distance := _distances[i]
		var centre := point_at(distance)
		var back := centre - point_at(distance - 2.5)
		var ahead := point_at(distance + 2.5) - centre
		var incoming := Vector2(back.x, back.z)
		var outgoing := Vector2(ahead.x, ahead.z)
		var curvature := 0.0
		if incoming.length_squared() > 0.05 and outgoing.length_squared() > 0.05:
			curvature = absf(incoming.angle_to(outgoing)) / ((incoming.length() + outgoing.length()) * 0.5)
		_curvatures.append(curvature)

func point_at(distance: float) -> Vector3:
	var s := _bounded_distance(distance)
	var i := _segment_at(s)
	var t := inverse_lerp(_distances[i], _distances[i + 1], s)
	return points[i].lerp(points[(i + 1) % points.size()], t)

func curvature_at(distance: float) -> float:
	var s := _bounded_distance(distance)
	var i := _segment_at(s)
	var t := inverse_lerp(_distances[i], _distances[i + 1], s)
	return lerpf(_curvatures[i], _curvatures[i + 1], t)

func _bounded_distance(distance: float) -> float:
	return fposmod(distance, length) if closed else clampf(distance, 0.0, length)

func _segment_at(distance: float) -> int:
	return clampi(_distances.bsearch(distance, false) - 1, 0, _distances.size() - 2)

# Track progress locally so an underpass or a neighbouring lane can't steal the target.
# Return both the segment hint and distance along it. Search the whole route after a reset.
func project(pos: Vector3, heading: Vector3, hint: int) -> Vector2:
	var segments := _distances.size() - 1
	var best := Vector2.ZERO
	var best_score := INF
	var first := 0 if hint < 0 else hint - 4
	var last := segments if hint < 0 else hint + 9
	if not closed:
		first = maxi(first, 0)
		last = mini(last, segments)
	for j in range(first, last):
		var i := posmod(j, segments)
		var a := points[i]
		var span := points[(i + 1) % points.size()] - a
		var delta := pos - a
		var flat_span := Vector2(span.x, span.z)
		var t := clampf(Vector2(delta.x, delta.z).dot(flat_span) / maxf(flat_span.length_squared(), 0.0001), 0.0, 1.0)
		var error := delta - span * t
		var score := error.x * error.x + error.z * error.z + error.y * error.y * 4.0
		if hint < 0:
			score += 1.5 * (1.0 - Vector2(heading.x, heading.z).dot(flat_span.normalized()))
		else:
			score += absf(j - hint) * 0.035
		if score < best_score:
			best_score = score
			best = Vector2(i, lerpf(_distances[i], _distances[i + 1], t))
	if hint >= 0 and best_score > 144.0:
		return project(pos, heading, -1)
	return best

# Smooth the centerline inside the allowed corridor. Reducing the change in heading
# between consecutive segments naturally opens the entry and exit of a bend.
static func smooth_loop(centres: PackedVector3Array, lateral: PackedVector3Array, limits: PackedVector2Array) -> PackedVector3Array:
	var route := centres.duplicate()
	var count := centres.size()
	for _pass in 140:
		for i in count:
			var bend_gradient := route[posmod(i - 2, count)] - 4.0 * route[posmod(i - 1, count)] + 6.0 * route[i] +				- 4.0 * route[(i + 1) % count] + route[(i + 2) % count]
			var offset := (route[i] - centres[i]).dot(lateral[i])
			var next_offset := offset - (bend_gradient.dot(lateral[i]) + offset * 0.016) * 0.13
			route[i] = centres[i] + lateral[i] * clampf(next_offset, limits[i].x, limits[i].y)
	return route

# The tile courses have sparse authored points and no width samples to optimise.
# Give each corner a small fillet well inside the neighbouring tiles.
static func round_tile_corners(route: PackedVector3Array, trim: float = 3.6) -> PackedVector3Array:
	if route.size() < 3:
		return route
	var rounded := PackedVector3Array()
	for i in route.size():
		var point := route[i]
		var before := route[posmod(i - 1, route.size())] - point
		var after := route[(i + 1) % route.size()] - point
		var distance := minf(trim, minf(before.length(), after.length()) * 0.47)
		var entry := point + before.normalized() * distance
		var exit := point + after.normalized() * distance
		var incoming := Vector3(-before.x, 0, -before.z).normalized()
		var outgoing := Vector3(after.x, 0, after.z).normalized()
		var angle := incoming.signed_angle_to(outgoing, Vector3.UP)
		if absf(angle) < 0.05 or absf(angle) > PI - 0.1:
			rounded.append(point)
			continue
		var radius := Vector2(point.x - entry.x, point.z - entry.z).length() / tan(absf(angle) * 0.5)
		var centre := entry + incoming.rotated(Vector3.UP, signf(angle) * PI * 0.5) * radius
		for step in 5:
			var t := step / 4.0
			var arc := centre + (entry - centre).rotated(Vector3.UP, angle * t)
			arc.y = lerpf(entry.y, exit.y, t)
			rounded.append(arc)
	return rounded
