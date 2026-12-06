class_name PowerUps
extends RefCounted

# The power-ups won on the slot machine before each race. The player goes into the race holding
# one per spin, uses the selected one with E and switches between them with Q.
#
#   GRAPPLE    the claw grabs the car ahead and flings it back (a miss is free)
#   NITRO      a short burst well past top speed
#   OIL SPILL  a slick dropped behind the car that waits there; the first car into it spins out
#   FIREBALL   fired ahead, homing a little; a car it hits is burnt and respawns at its last safe spot

enum Kind { HOOK, NITRO, OIL, FIREBALL }

const INFO: Dictionary = {
	Kind.HOOK: {"name": "GRAPPLE", "sub": "Grab the car ahead and fling it back.", "color": Color(1.0, 0.78, 0.15)},
	Kind.NITRO: {"name": "NITRO", "sub": "A big burst of speed.", "color": Color(0.3, 0.75, 1.0)},
	Kind.OIL: {"name": "OIL SPILL", "sub": "Drop a slick behind you. Hit it and you spin.", "color": Color(0.72, 0.52, 1.0)},
	Kind.FIREBALL: {"name": "FIREBALL", "sub": "Burn a rival back to their last safe spot.", "color": Color(1.0, 0.42, 0.12)},
}

static func item_name(kind: int) -> String:
	return INFO[kind]["name"]

static func color(kind: int) -> Color:
	return INFO[kind]["color"]

static func random_kind() -> int:
	return randi_range(0, Kind.size() - 1)

# Draw a power-up's icon on `canvas` (call from its _draw), centred on `c`. `r` is about the
# icon's radius; the artwork is laid out on a grid about 28 units out from the centre.
static func draw_icon(canvas: CanvasItem, kind: int, c: Vector2, r: float, alpha: float = 1.0) -> void:
	var k: float = r / 28.0
	match kind:
		Kind.HOOK:
			_draw_hook(canvas, c + Vector2(0, -3) * k, k, alpha)
		Kind.NITRO:
			_draw_nitro(canvas, c + Vector2(0, -3) * k, k, alpha)
		Kind.OIL:
			_draw_oil(canvas, c + Vector2(0, 2) * k, k, alpha)
		Kind.FIREBALL:
			_draw_fireball(canvas, c + Vector2(2, 0) * k, k, alpha)

static func _a(colour: Color, alpha: float) -> Color:
	return Color(colour.r, colour.g, colour.b, colour.a * alpha)

static func _pts(o: Vector2, k: float, points: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in points:
		out.append(o + p * k)
	return out

# The claw: hub at the bottom, three prongs reaching up
static func _draw_hook(ci: CanvasItem, o: Vector2, k: float, alpha: float) -> void:
	var claw: Color = _a(INFO[Kind.HOOK]["color"], alpha)
	var dark := Color(0.1, 0.1, 0.12, alpha)
	ci.draw_line(o + Vector2(0, 14) * k, o + Vector2(0, 27) * k, dark, 4.0 * k, true)
	ci.draw_polyline(_pts(o, k, [Vector2(0, 8), Vector2(0, -20)]), claw, 5.0 * k, true)
	ci.draw_polyline(_pts(o, k, [Vector2(-4, 8), Vector2(-15, -10), Vector2(-8, -21)]), claw, 5.0 * k, true)
	ci.draw_polyline(_pts(o, k, [Vector2(4, 8), Vector2(15, -10), Vector2(8, -21)]), claw, 5.0 * k, true)
	ci.draw_circle(o + Vector2(0, 10) * k, 8.0 * k, dark)
	ci.draw_circle(o + Vector2(0, 10) * k, 4.5 * k, claw)

# A nitrous bottle with a flame out of the bottom
static func _draw_nitro(ci: CanvasItem, o: Vector2, k: float, alpha: float) -> void:
	var blue: Color = _a(INFO[Kind.NITRO]["color"], alpha)
	var white := Color(1, 1, 1, alpha)
	ci.draw_colored_polygon(_pts(o, k, [Vector2(-7, 24), Vector2(0, 36), Vector2(7, 24)]), _a(Color(1.0, 0.45, 0.1), alpha))
	ci.draw_colored_polygon(_pts(o, k, [Vector2(-3.5, 24), Vector2(0, 31), Vector2(3.5, 24)]), _a(Color(1.0, 0.9, 0.4), alpha))
	ci.draw_rect(Rect2(o + Vector2(-11, -12) * k, Vector2(22, 37) * k), blue)
	ci.draw_circle(o + Vector2(0, -12) * k, 11.0 * k, blue)
	ci.draw_rect(Rect2(o + Vector2(-4, -27) * k, Vector2(8, 8) * k), _a(Color(0.75, 0.78, 0.82), alpha))
	ci.draw_rect(Rect2(o + Vector2(-8, -31) * k, Vector2(16, 5) * k), white)
	ci.draw_rect(Rect2(o + Vector2(-11, 2) * k, Vector2(22, 8) * k), white)
	ci.draw_rect(Rect2(o + Vector2(-7, -12) * k, Vector2(3, 12) * k), Color(1, 1, 1, 0.4 * alpha))

# A drop of oil with a rainbow sheen
static func _draw_oil(ci: CanvasItem, o: Vector2, k: float, alpha: float) -> void:
	var centre := Vector2(0, 6)
	var radius: float = 15.0
	var outline := [Vector2(0, -26)]
	for i in 21:
		var angle: float = deg_to_rad(lerpf(-28.0, 208.0, i / 20.0))
		outline.append(centre + Vector2.from_angle(angle) * radius)
	var shape: PackedVector2Array = _pts(o, k, outline)
	ci.draw_colored_polygon(shape, _a(Color(0.13, 0.1, 0.18), alpha))
	var closed := shape.duplicate()
	closed.append(shape[0])
	ci.draw_polyline(closed, _a(INFO[Kind.OIL]["color"], alpha), 2.5 * k, true)
	var c: Vector2 = o + centre * k
	ci.draw_arc(c, 9.0 * k, deg_to_rad(195), deg_to_rad(250), 10, _a(Color(0.4, 0.95, 0.85), alpha), 2.5 * k, true)
	ci.draw_arc(c, 6.0 * k, deg_to_rad(190), deg_to_rad(240), 10, _a(Color(1.0, 0.5, 0.85), alpha), 2.0 * k, true)
	ci.draw_circle(o + Vector2(-6, -2) * k, 2.5 * k, Color(1, 1, 1, 0.85 * alpha))

# A ball of fire trailing flame to the lower left
static func _draw_fireball(ci: CanvasItem, o: Vector2, k: float, alpha: float) -> void:
	ci.draw_colored_polygon(_pts(o, k, [Vector2(-28, 18), Vector2(-4, -12), Vector2(8, 6)]), _a(Color(0.95, 0.25, 0.05, 0.55), alpha))
	ci.draw_colored_polygon(_pts(o, k, [Vector2(-20, 22), Vector2(-8, -2), Vector2(4, 12)]), _a(Color(1.0, 0.45, 0.1, 0.7), alpha))
	ci.draw_circle(o + Vector2(-13, 10) * k, 6.0 * k, _a(Color(1.0, 0.45, 0.1, 0.8), alpha))
	ci.draw_circle(o + Vector2(2, -2) * k, 14.0 * k, _a(INFO[Kind.FIREBALL]["color"], alpha))
	ci.draw_circle(o + Vector2(4, -4) * k, 9.5 * k, _a(Color(1.0, 0.72, 0.2), alpha))
	ci.draw_circle(o + Vector2(6, -6) * k, 4.5 * k, _a(Color(1.0, 0.97, 0.8), alpha))
