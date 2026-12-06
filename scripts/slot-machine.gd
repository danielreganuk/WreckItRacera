class_name SlotMachine
extends Control

# The power-up slot machine that comes up before the start lights. The player gets SPINS pulls of
# the lever (Space, E, Enter, the SPIN button or a click on the lever). Each pull spins the next
# reel, and wherever it lands is a power-up the player takes into the race. When the last reel has
# landed it shows the loadout for a moment, fades away and emits `finished` with the power-ups won,
# in the order they came up.
#
# It is drawn as a one-armed bandit in the rally livery: a domed navy cabinet with gold trim and
# chasing bulbs, a lit sign, cream reels behind glass, a little display, an arcade button, a coin
# tray, and the lever on the side.

signal finished(loadout: Array)

const SPINS: int = 3
const SPIN_TIME: float = 1.6
const REEL_SIZE := Vector2(136, 168)
const REEL_GAP: float = 10.0
const WINDOW_PAD: float = 14.0

# Palette
const BODY_TOP := Color(0.13, 0.27, 0.66)
const BODY_BOTTOM := Color(0.03, 0.07, 0.24)
const GOLD := Color(1.0, 0.78, 0.15)
const GOLD_DARK := Color(0.6, 0.38, 0.04)
const GOLD_LIGHT := Color(1.0, 0.93, 0.6)
const CREAM := Color(0.99, 0.96, 0.88)
const CREAM_EDGE := Color(0.5, 0.45, 0.37)
const CHIP := Color(0.07, 0.08, 0.13)
const SCREEN := Color(0.015, 0.02, 0.04)
const CHROME_LIGHT := Color(0.93, 0.94, 0.97)
const CHROME_DARK := Color(0.36, 0.38, 0.44)

var reels: Array[Reel] = []
var plaques: Array[PanelContainer] = []
var name_labels: Array[Label] = []
var pips: Array[Panel] = []
var results: Array = []
var spinning: bool = false
var done: bool = false

var row: HBoxContainer
var cabinet: Cabinet
var lever: Lever
var spin_button: Button
var info_name: Label
var info_sub: Label
var tick_player: AudioStreamPlayer
var ding_player: AudioStreamPlayer
var flash: ColorRect

# Drawing helpers shared by the parts below

# A rectangle shaded from `top` to `bottom`
static func gradient_rect(ci: CanvasItem, rect: Rect2, top: Color, bottom: Color) -> void:
	ci.draw_polygon(PackedVector2Array([rect.position, Vector2(rect.end.x, rect.position.y), rect.end, Vector2(rect.position.x, rect.end.y)]),
		PackedColorArray([top, top, bottom, bottom]))

static func ellipse(centre: Vector2, radii: Vector2, steps: int = 24) -> PackedVector2Array:
	var points := PackedVector2Array()
	for i in steps:
		points.append(centre + Vector2(cos(TAU * i / steps) * radii.x, sin(TAU * i / steps) * radii.y))
	return points

static func closed(points: PackedVector2Array) -> PackedVector2Array:
	var out := points.duplicate()
	out.append(points[0])
	return out

# A glossy ball: dark rim, body, lighter core and a highlight
static func draw_ball(ci: CanvasItem, centre: Vector2, radius: float, colour: Color) -> void:
	ci.draw_circle(centre + Vector2(radius * 0.15, radius * 0.25), radius * 1.05, Color(0, 0, 0, 0.3))
	ci.draw_circle(centre, radius, colour.darkened(0.45))
	ci.draw_circle(centre + Vector2(-radius * 0.06, -radius * 0.08), radius * 0.86, colour)
	ci.draw_circle(centre + Vector2(-radius * 0.18, -radius * 0.2), radius * 0.55, colour.lightened(0.22))
	ci.draw_circle(centre + Vector2(-radius * 0.36, -radius * 0.4), radius * 0.22, Color(1, 1, 1, 0.85))
	ci.draw_arc(centre, radius * 0.8, 0.3, 1.3, 12, Color(1, 1, 1, 0.25), radius * 0.12, true)

# One reel: a cream drum with a loop of every power-up on it, rolling downwards. `offset` is how
# far it has rolled, in symbols; the symbol in the middle of the window is the one at round(offset).
class Reel extends Control:
	signal ticked

	const CELL: float = 102.0
	const CHIP_RADIUS: float = 41.0
	const ICON_RADIUS: float = 29.0

	enum State { WAITING, SPINNING, LANDED }

	var strip: Array = []
	var offset: float = 0.0
	var state: State = State.WAITING
	var result: int = -1
	var is_next: bool = false     # the reel the next pull will spin
	var glow: float = 0.0
	var speed: float = 0.0        # symbols per second, for the motion blur
	var last_offset: float = 0.0
	var last_cell: int = 0
	var clock: float = 0.0

	func _init() -> void:
		clip_contents = true
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		strip = PowerUps.Kind.values()
		strip.shuffle()
		offset = randi_range(0, strip.size() - 1)
		last_offset = offset
		last_cell = int(round(offset))

	func kind_at(i: int) -> int:
		return strip[posmod(i, strip.size())]

	# Roll at least five times round and stop on `kind`, with a little overshoot and settle
	func spin(kind: int, duration: float) -> Tween:
		state = State.SPINNING
		is_next = false
		result = kind
		var target: int = int(ceil(offset)) + strip.size() * 5
		while kind_at(target) != kind:
			target += 1
		var tween := create_tween()
		tween.tween_property(self, "offset", float(target), duration).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		return tween

	func land() -> void:
		state = State.LANDED
		glow = 1.0

	func _process(delta: float) -> void:
		clock += delta
		var cell: int = int(round(offset))
		if cell != last_cell:
			last_cell = cell
			ticked.emit()
		speed = lerpf(speed, absf(offset - last_offset) / maxf(delta, 0.001), minf(delta * 20.0, 1.0))
		last_offset = offset
		glow = move_toward(glow, 0.0, delta * 1.2)
		queue_redraw()

	func _draw() -> void:
		var mid := size / 2.0
		var bands: int = 18

		# The drum: cream in the middle, darker as it curves away top and bottom
		for b in bands:
			var t0: float = float(b) / bands
			var t1: float = float(b + 1) / bands
			SlotMachine.gradient_rect(self, Rect2(0, size.y * t0, size.x, size.y / bands + 0.5),
				SlotMachine.CREAM_EDGE.lerp(SlotMachine.CREAM, pow(sin(PI * t0), 0.7)),
				SlotMachine.CREAM_EDGE.lerp(SlotMachine.CREAM, pow(sin(PI * t1), 0.7)))

		if state == State.WAITING:
			var pulse: float = 0.5 + 0.5 * sin(clock * 5.0) if is_next else 0.0
			var font: Font = UIStyle.display_font()
			var font_size: int = 76
			var text_size: Vector2 = font.get_string_size("?", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
			var baseline: float = mid.y + (font.get_ascent(font_size) - font.get_descent(font_size)) / 2.0
			var colour: Color = Color(0.55, 0.5, 0.42).lerp(UIStyle.RED, pulse)
			draw_string(font, Vector2(mid.x - text_size.x / 2.0, baseline), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, colour)
		else:
			var first: int = int(floor(offset)) - 2
			var smear: float = clampf(speed / 30.0, 0.0, 1.0)
			for i in range(first, first + 5):
				var y: float = mid.y + (offset - i) * CELL
				if absf(y - mid.y) > size.y / 2.0 + CHIP_RADIUS:
					continue
				var kind: int = kind_at(i)
				var centre := Vector2(mid.x, y)
				var landed: bool = state == State.LANDED and i == int(round(offset))
				# Fast symbols smear along the direction of travel
				if smear > 0.05:
					for j in 3:
						draw_chip(kind, centre - Vector2(0, (j + 1) * smear * 16.0), 0.18, false)
				draw_chip(kind, centre, 1.0 - smear * 0.35, landed)

		# Curvature: the faces darken as they roll over the top and bottom of the drum
		for b in bands:
			var t: float = (b + 0.5) / bands
			var shade: float = pow(1.0 - sin(PI * t), 2.2) * 0.75
			draw_rect(Rect2(0, size.y * b / bands, size.x, size.y / bands + 0.5), Color(0.05, 0.03, 0.0, shade))
		# A little shadow down each side where the drum sits in the window
		draw_rect(Rect2(0, 0, 5, size.y), Color(0, 0, 0, 0.18))
		draw_rect(Rect2(size.x - 5, 0, 5, size.y), Color(0, 0, 0, 0.18))

	# A power-up on its chip: a dark disc ringed in its colour
	func draw_chip(kind: int, centre: Vector2, alpha: float, landed: bool) -> void:
		var c: Color = PowerUps.color(kind)
		if landed:
			var halo: float = CHIP_RADIUS + 4.0 + glow * 10.0
			draw_circle(centre, halo, Color(c, 0.3 + glow * 0.4))
		draw_circle(centre + Vector2(0, 3), CHIP_RADIUS, Color(0, 0, 0, 0.25 * alpha))
		draw_circle(centre, CHIP_RADIUS, Color(SlotMachine.CHIP, alpha))
		draw_arc(centre, CHIP_RADIUS - 2.5, 0.0, TAU, 48, Color(c, alpha), 4.0, true)
		draw_arc(centre, CHIP_RADIUS - 7.0, 0.0, TAU, 48, Color(1, 1, 1, 0.1 * alpha), 1.5, true)
		PowerUps.draw_icon(self, kind, centre, ICON_RADIUS, alpha)

# The window the reels sit in: a gold bezel round a dark recess. The reels are its children, and
# the glass (pay line, arrows and glare) is drawn over them by the last child.
class ReelWindow extends Control:
	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_style_box(UIStyle.box(Color(0, 0, 0, 0.35), 18, 0), Rect2(r.position + Vector2(0, 4), r.size))
		draw_style_box(UIStyle.box(SlotMachine.GOLD_DARK, 16, 0), r)
		draw_style_box(UIStyle.box(SlotMachine.GOLD, 14, 0), r.grow(-2))
		draw_style_box(UIStyle.box(SlotMachine.GOLD_LIGHT, 13, 0), Rect2(r.position + Vector2(4, 3), Vector2(r.size.x - 8, 6)))
		draw_style_box(UIStyle.box(Color(0.02, 0.02, 0.04), 10, 0), r.grow(-7))

class Glass extends Control:
	func _draw() -> void:
		var pad: float = SlotMachine.WINDOW_PAD
		var inner := Rect2(Vector2(pad, pad), size - Vector2(pad, pad) * 2.0)
		var mid: float = size.y / 2.0
		# Glare: a soft gloss along the top and two diagonal streaks
		SlotMachine.gradient_rect(self, Rect2(inner.position, Vector2(inner.size.x, inner.size.y * 0.3)), Color(1, 1, 1, 0.16), Color(1, 1, 1, 0.0))
		var w: float = inner.size.x
		var h: float = inner.size.y
		var o: Vector2 = inner.position
		draw_colored_polygon(PackedVector2Array([o + Vector2(w * 0.16, 0), o + Vector2(w * 0.3, 0), o + Vector2(w * 0.12, h), o + Vector2(w * -0.02, h)]), Color(1, 1, 1, 0.07))
		draw_colored_polygon(PackedVector2Array([o + Vector2(w * 0.34, 0), o + Vector2(w * 0.37, 0), o + Vector2(w * 0.19, h), o + Vector2(w * 0.16, h)]), Color(1, 1, 1, 0.06))
		# The pay line across all three reels, with an arrow in the bezel at each end
		draw_line(Vector2(pad - 2, mid), Vector2(size.x - pad + 2, mid), Color(0.9, 0.08, 0.06, 0.6), 2.0, true)
		for side in [-1.0, 1.0]:
			var x: float = 1.0 if side < 0.0 else size.x - 1.0
			var tip: float = pad + 2.0 if side < 0.0 else size.x - pad - 2.0
			var arrow := PackedVector2Array([Vector2(x, mid - 10), Vector2(tip, mid), Vector2(x, mid + 10)])
			draw_colored_polygon(arrow, UIStyle.RED)
			draw_polyline(SlotMachine.closed(arrow), SlotMachine.GOLD_DARK, 1.5, true)

# The cabinet: a domed navy body with gold trim and a ring of bulbs round the dome that chase,
# faster while a reel spins and all flashing together on a jackpot. Its children are laid out in
# the body; the dome, stripes and coin tray are drawn round them.
class Cabinet extends PanelContainer:
	const DOME: float = 96.0       # height of the domed top
	const CORNER: float = 26.0
	const BULBS: int = 17
	var clock: float = 0.0
	var rate: float = 6.0
	var jackpot: bool = false
	var window: Control            # set by the slot machine, to put the stripes above it

	func _init() -> void:
		var margins := StyleBoxEmpty.new()
		margins.content_margin_left = 40
		margins.content_margin_right = 40
		margins.content_margin_top = 44
		margins.content_margin_bottom = 82
		add_theme_stylebox_override("panel", margins)

	func _process(delta: float) -> void:
		clock += delta * rate
		queue_redraw()

	# The cabinet's outline, `inset` pixels in from its edge: dome over the top, rounded corners below
	func outline(inset: float) -> PackedVector2Array:
		var points := PackedVector2Array()
		var centre := Vector2(size.x / 2.0, DOME)
		var radii := Vector2(size.x / 2.0 - inset, DOME - inset)
		for i in 33:
			var t: float = PI + PI * i / 32.0
			points.append(centre + Vector2(cos(t) * radii.x, sin(t) * radii.y))
		var r: float = maxf(CORNER - inset, 2.0)
		for corner in [[Vector2(size.x - inset - r, size.y - inset - r), 0.0], [Vector2(inset + r, size.y - inset - r), PI / 2.0]]:
			for i in 9:
				var t: float = corner[1] + PI / 2.0 * i / 8.0
				points.append(corner[0] + Vector2(cos(t), sin(t)) * r)
		return points

	func local_rect(node: Control) -> Rect2:
		var at := Vector2.ZERO
		var n: Control = node
		while n != null and n != self:
			at += n.position
			n = n.get_parent() as Control
		return Rect2(at, node.size)

	func _draw() -> void:
		# Shadow, body and trim
		var shape: PackedVector2Array = outline(0.0)
		var shadow := PackedVector2Array()
		for p in shape:
			shadow.append(p + Vector2(0, 14))
		draw_colored_polygon(shadow, Color(0, 0, 0, 0.35))
		var shades := PackedColorArray()
		for p in shape:
			shades.append(SlotMachine.BODY_TOP.lerp(SlotMachine.BODY_BOTTOM, clampf(p.y / size.y, 0.0, 1.0)))
		draw_polygon(shape, shades)
		draw_polyline(SlotMachine.closed(shape), UIStyle.INK, 3.0, true)
		draw_polyline(SlotMachine.closed(outline(6.0)), SlotMachine.GOLD, 4.0, true)
		draw_polyline(SlotMachine.closed(outline(10.0)), Color(SlotMachine.GOLD_DARK, 0.7), 1.5, true)
		# A sheen down the left of the body
		draw_colored_polygon(PackedVector2Array([Vector2(18, DOME + 10), Vector2(34, DOME + 2), Vector2(34, size.y - 40), Vector2(18, size.y - 32)]), Color(1, 1, 1, 0.05))

		# Bulbs round the dome
		var centre := Vector2(size.x / 2.0, DOME)
		var radii := Vector2(size.x / 2.0 - 20.0, DOME - 19.0)
		var all_on: bool = jackpot and fmod(clock, 2.0) < 1.0
		for i in BULBS:
			var t: float = PI + 0.1 + (PI - 0.2) * i / (BULBS - 1)
			var p: Vector2 = centre + Vector2(cos(t) * radii.x, sin(t) * radii.y)
			var lit: bool = all_on or (not jackpot and (i + int(clock)) % 3 == 0)
			draw_circle(p, 7.0, UIStyle.INK)
			if lit:
				draw_circle(p, 12.0, Color(1.0, 0.8, 0.25, 0.22))
				draw_circle(p, 5.0, SlotMachine.GOLD_LIGHT)
			else:
				draw_circle(p, 5.0, Color(0.45, 0.32, 0.1))
		# Rivets in the lower corners
		for p in [Vector2(24, size.y - 24), Vector2(size.x - 24, size.y - 24)]:
			draw_circle(p, 4.5, SlotMachine.GOLD_DARK)
			draw_circle(p - Vector2(1, 1), 2.5, SlotMachine.GOLD_LIGHT)

		# Rally stripes across the body, above the reels
		if window != null:
			var y: float = local_rect(window).position.y - 17.0
			var stripe := 0
			for colour in [UIStyle.SKY, Color.WHITE, UIStyle.RED]:
				draw_rect(Rect2(12, y + stripe * 5.0, size.x - 24, 3), colour)
				stripe += 1

		# Coin tray along the bottom, with a few coins in it
		var tray := Rect2(size.x * 0.2, size.y - 64, size.x * 0.6, 40)
		draw_style_box(UIStyle.box(SlotMachine.GOLD_DARK, 12, 0), tray.grow(3))
		draw_style_box(UIStyle.box(SlotMachine.GOLD, 11, 0), tray.grow(1))
		draw_style_box(UIStyle.box(Color(0.02, 0.03, 0.06), 9, 0), tray.grow(-4))
		# The back wall of the tray in shadow, the floor catching a little light
		SlotMachine.gradient_rect(self, Rect2(tray.position + Vector2(6, 4), Vector2(tray.size.x - 12, tray.size.y * 0.45)), Color(0, 0, 0, 0.6), Color(0.06, 0.08, 0.16))
		SlotMachine.gradient_rect(self, Rect2(tray.position + Vector2(6, 4 + tray.size.y * 0.45), Vector2(tray.size.x - 12, tray.size.y * 0.55 - 8)), Color(0.06, 0.08, 0.16), Color(0.1, 0.13, 0.24))
		# A little pile of coins, back row first so the front row overlaps it
		for coin in [Vector2(0.3, 0.55), Vector2(0.45, 0.5), Vector2(0.58, 0.56), Vector2(0.7, 0.52),
				Vector2(0.24, 0.74), Vector2(0.37, 0.7), Vector2(0.5, 0.76), Vector2(0.52, 0.66), Vector2(0.64, 0.72), Vector2(0.78, 0.74)]:
			var p: Vector2 = tray.position + tray.size * coin
			draw_colored_polygon(SlotMachine.ellipse(p + Vector2(0, 3), Vector2(12, 5)), SlotMachine.GOLD_DARK)
			draw_colored_polygon(SlotMachine.ellipse(p, Vector2(12, 5)), SlotMachine.GOLD)
			draw_polyline(SlotMachine.closed(SlotMachine.ellipse(p, Vector2(8, 3))), SlotMachine.GOLD_DARK, 1.0, true)
			draw_line(p + Vector2(-7, -2), p + Vector2(-2, -3.5), Color(1, 1, 1, 0.7), 1.5, true)

# The lever on the side: a chrome rod on a hub bolted to the cabinet, with a red ball on top. When
# pulled it swings down towards you.
class Lever extends Control:
	signal pulled

	var pull: float = 0.0:
		set(value):
			pull = value
			queue_redraw()
	var enabled: bool = true

	func yank() -> void:
		var tween := create_tween()
		tween.tween_property(self, "pull", 1.0, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tween.tween_property(self, "pull", 0.0, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	func _gui_input(event: InputEvent) -> void:
		var click := event as InputEventMouseButton
		if click != null and click.pressed and click.button_index == MOUSE_BUTTON_LEFT and enabled:
			pulled.emit()
			accept_event()

	func _draw() -> void:
		var hub := Vector2(30, size.y * 0.66)
		var length: float = hub.y - 26.0
		var swing: float = pull * PI * 0.8
		var tip: Vector2 = hub + Vector2(0, -length * cos(swing))
		var ball: float = 22.0 * (1.0 + 0.3 * sin(swing))   # closer to you halfway down, so bigger

		# Mounting plate on the side of the cabinet
		var plate := Rect2(Vector2(0, hub.y - 50), Vector2(44, 100))
		draw_style_box(UIStyle.box(UIStyle.INK, 10, 0), plate.grow(2))
		draw_style_box(UIStyle.box(SlotMachine.CHROME_DARK, 9, 0), plate)
		SlotMachine.gradient_rect(self, Rect2(plate.position + Vector2(4, 4), plate.size - Vector2(8, 8)), SlotMachine.CHROME_LIGHT, SlotMachine.CHROME_DARK)
		for y in [plate.position.y + 10, plate.end.y - 10]:
			draw_circle(Vector2(plate.position.x + 10, y), 3.0, SlotMachine.CHROME_DARK)

		# The rod: dark edge, chrome, and a highlight down one side
		draw_line(hub, tip, UIStyle.INK, 12.0, true)
		draw_line(hub, tip, Color(0.7, 0.72, 0.77), 8.0, true)
		draw_line(hub + Vector2(-2, 0), tip + Vector2(-2, 0), Color(1, 1, 1, 0.75), 2.5, true)
		# Collar under the ball
		var collar: Vector2 = hub.lerp(tip, 0.9)
		draw_line(collar + Vector2(-8, 0), collar + Vector2(8, 0), UIStyle.INK, 7.0, true)
		draw_line(collar + Vector2(-7, -1), collar + Vector2(7, -1), SlotMachine.CHROME_LIGHT, 3.0, true)

		# Hub
		SlotMachine.draw_ball(self, hub, 15.0, Color(0.6, 0.62, 0.68))
		draw_circle(hub, 5.0, SlotMachine.CHROME_DARK)

		SlotMachine.draw_ball(self, tip, ball, UIStyle.RED if enabled else Color(0.45, 0.22, 0.22))

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 0.6)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)

	flash = ColorRect.new()
	flash.color = Color(1, 0.8, 0.2, 0.0)
	flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(flash)

	tick_player = AudioStreamPlayer.new()
	tick_player.stream = Synth.tick()
	tick_player.volume_db = -16.0
	tick_player.max_polyphony = 4
	add_child(tick_player)
	ding_player = AudioStreamPlayer.new()
	ding_player.stream = Synth.ding()
	ding_player.volume_db = -8.0
	ding_player.max_polyphony = 2
	add_child(ding_player)

	build()

	row.modulate.a = 0.0
	row.scale = Vector2(0.9, 0.9)
	var tween := create_tween().set_parallel()
	tween.tween_property(row, "modulate:a", 1.0, 0.35)
	tween.tween_property(row, "scale", Vector2.ONE, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func build() -> void:
	var holder := CenterContainer.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(holder)
	row = HBoxContainer.new()
	row.add_theme_constant_override("separation", -3)
	row.resized.connect(func(): row.pivot_offset = row.size / 2.0)
	holder.add_child(row)

	cabinet = Cabinet.new()
	row.add_child(cabinet)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	cabinet.add_child(column)

	# The lit sign in the dome
	var sign := PanelContainer.new()
	var sign_box := UIStyle.box(Color(0.03, 0.03, 0.07), 14, 0, UIStyle.RED, 3)
	sign_box.content_margin_left = 26
	sign_box.content_margin_right = 26
	sign_box.content_margin_top = 4
	sign_box.content_margin_bottom = 6
	sign_box.shadow_color = Color(1.0, 0.15, 0.1, 0.35)
	sign_box.shadow_size = 10
	sign.add_theme_stylebox_override("panel", sign_box)
	sign.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(sign)
	var sign_text := VBoxContainer.new()
	sign_text.add_theme_constant_override("separation", -12)
	sign.add_child(sign_text)
	var top_line := UIStyle.label("POWER-UP", 18, true, Color.WHITE, 6)
	top_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sign_text.add_child(top_line)
	var big_line := UIStyle.label("SLOTS", 50, true, UIStyle.YELLOW, 10)
	big_line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	big_line.add_theme_color_override("font_outline_color", Color(0.55, 0.08, 0.02, 1.0))
	sign_text.add_child(big_line)

	var stripe_gap := Control.new()
	stripe_gap.custom_minimum_size.y = 14
	column.add_child(stripe_gap)

	# The reels behind glass
	var window := ReelWindow.new()
	window.custom_minimum_size = Vector2(REEL_SIZE.x * SPINS + REEL_GAP * (SPINS - 1), REEL_SIZE.y) + Vector2(WINDOW_PAD, WINDOW_PAD) * 2.0
	window.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	window.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_child(window)
	cabinet.window = window
	for i in SPINS:
		var reel := Reel.new()
		reel.position = Vector2(WINDOW_PAD + i * (REEL_SIZE.x + REEL_GAP), WINDOW_PAD)
		reel.size = REEL_SIZE
		reel.ticked.connect(on_tick)
		window.add_child(reel)
		reels.append(reel)
	reels[0].is_next = true
	var glass := Glass.new()
	glass.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	glass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	window.add_child(glass)

	# A plaque under each reel for what it landed on
	var plaque_row := HBoxContainer.new()
	plaque_row.add_theme_constant_override("separation", int(REEL_GAP))
	plaque_row.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(plaque_row)
	for i in SPINS:
		var plaque := PanelContainer.new()
		plaque.custom_minimum_size.x = REEL_SIZE.x
		plaque.add_theme_stylebox_override("panel", plaque_style(Color(1, 1, 1, 0.14)))
		plaque_row.add_child(plaque)
		plaques.append(plaque)
		var plaque_name := UIStyle.label("SPIN %d" % (i + 1), 16, true, Color(1, 1, 1, 0.3), 4)
		plaque_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		plaque.add_child(plaque_name)
		name_labels.append(plaque_name)

	# The display: what just came up and what it does
	var screen := PanelContainer.new()
	var screen_box := UIStyle.box(SCREEN, 10, 10, Color(0.35, 0.55, 1.0, 0.35), 2)
	screen_box.shadow_color = Color(0, 0, 0, 0.5)
	screen_box.shadow_size = 3
	screen_box.shadow_offset = Vector2(0, -2)
	screen.add_theme_stylebox_override("panel", screen_box)
	screen.custom_minimum_size.x = window.custom_minimum_size.x
	screen.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	column.add_child(screen)
	var screen_text := VBoxContainer.new()
	screen_text.add_theme_constant_override("separation", 0)
	screen.add_child(screen_text)
	info_name = UIStyle.label("PULL THE LEVER!", 26, true, Color.WHITE, 8)
	info_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	screen_text.add_child(info_name)
	info_sub = UIStyle.label("%d spins, one power-up each." % SPINS, 15, false, UIStyle.MUTED)
	info_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	screen_text.add_child(info_sub)

	# Spins left, the spin button and the keys
	var deck := HBoxContainer.new()
	deck.add_theme_constant_override("separation", 10)
	deck.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_child(deck)
	deck.add_child(UIStyle.label("SPINS", 14, true, UIStyle.MUTED))
	for i in SPINS:
		var pip := Panel.new()
		pip.custom_minimum_size = Vector2(18, 18)
		pip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		deck.add_child(pip)
		pips.append(pip)
	update_pips()
	var gap := Control.new()
	gap.custom_minimum_size.x = 14
	deck.add_child(gap)
	spin_button = Button.new()
	spin_button.text = "SPIN!"
	spin_button.custom_minimum_size.x = 150
	spin_button.focus_mode = Control.FOCUS_NONE   # Space and Enter are handled below, so no double pulls
	spin_button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	style_arcade_button(spin_button)
	spin_button.pressed.connect(pull)
	deck.add_child(spin_button)
	var keys := UIStyle.label("SPACE / E / ENTER", 13, true, UIStyle.MUTED)
	keys.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	deck.add_child(keys)

	lever = Lever.new()
	lever.custom_minimum_size = Vector2(70, 320)
	lever.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	lever.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	lever.pulled.connect(pull)
	row.add_child(lever)

func plaque_style(border: Color) -> StyleBoxFlat:
	var box := UIStyle.box(Color(0.02, 0.03, 0.08, 0.9), 8, 4, border, 2)
	return box

# A chunky yellow arcade button with a lip along the bottom that it sinks into when pressed
func style_arcade_button(button: Button) -> void:
	button.add_theme_font_override("font", UIStyle.display_font())
	button.add_theme_font_size_override("font_size", 26)
	var make := func(face: Color, lip: Color, sunk: bool) -> StyleBoxFlat:
		var box := UIStyle.box(face, 14, 0, lip, 0)
		box.border_width_bottom = 2 if sunk else 7
		box.content_margin_left = 24
		box.content_margin_right = 24
		box.content_margin_top = 11 if sunk else 6
		box.content_margin_bottom = 6
		box.shadow_color = Color(0, 0, 0, 0.4)
		box.shadow_size = 4
		box.shadow_offset = Vector2(0, 3)
		return box
	var lip := Color(0.72, 0.42, 0.02)
	button.add_theme_stylebox_override("normal", make.call(UIStyle.YELLOW, lip, false))
	button.add_theme_stylebox_override("hover", make.call(UIStyle.YELLOW.lightened(0.2), lip, false))
	button.add_theme_stylebox_override("pressed", make.call(UIStyle.YELLOW.darkened(0.08), lip, true))
	button.add_theme_stylebox_override("disabled", make.call(Color(0.32, 0.33, 0.38), Color(0.18, 0.19, 0.22), true))
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(key, UIStyle.INK)
	button.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.45))

# Indicator lamps for the spins left: lit and glowing, or dark
func update_pips() -> void:
	for i in pips.size():
		var left: bool = i < SPINS - results.size() - (1 if spinning else 0)
		var lamp := UIStyle.box(GOLD_LIGHT if left else Color(0.18, 0.15, 0.08), 9, 0, GOLD_DARK if left else Color(0, 0, 0, 0.6), 2)
		if left:
			lamp.shadow_color = Color(1.0, 0.75, 0.15, 0.55)
			lamp.shadow_size = 6
		pips[i].add_theme_stylebox_override("panel", lamp)

func _unhandled_input(event: InputEvent) -> void:
	if event.is_echo():
		return
	if event.is_action_pressed("bounce") or event.is_action_pressed("hook") or event.is_action_pressed("ui_accept"):
		pull()
		get_viewport().set_input_as_handled()

func pull() -> void:
	if spinning or done or results.size() >= SPINS:
		return
	spinning = true
	var index: int = results.size()
	var kind: int = PowerUps.random_kind()
	lever.yank()
	lever.enabled = false
	spin_button.disabled = true
	update_pips()
	cabinet.rate = 18.0
	info_name.text = "SPINNING..."
	info_name.add_theme_color_override("font_color", Color.WHITE)
	info_sub.text = " "
	# The handle's clunk, then the reel
	tick_player.pitch_scale = 0.4
	tick_player.play()
	reels[index].spin(kind, SPIN_TIME).finished.connect(func(): landed(index, kind))

func on_tick() -> void:
	tick_player.pitch_scale = randf_range(0.95, 1.12)
	tick_player.play()

func landed(index: int, kind: int) -> void:
	spinning = false
	results.append(kind)
	reels[index].land()
	cabinet.rate = 6.0
	var colour: Color = PowerUps.color(kind)
	name_labels[index].text = PowerUps.item_name(kind)
	name_labels[index].add_theme_color_override("font_color", colour)
	plaques[index].add_theme_stylebox_override("panel", plaque_style(colour))
	info_name.text = PowerUps.item_name(kind) + "!"
	info_name.add_theme_color_override("font_color", colour)
	info_sub.text = PowerUps.INFO[kind]["sub"]
	ding_player.pitch_scale = 1.0
	ding_player.play()
	flash.color = Color(colour.r, colour.g, colour.b, 0.18)
	create_tween().tween_property(flash, "color:a", 0.0, 0.4)

	if results.size() < SPINS:
		reels[results.size()].is_next = true
		lever.enabled = true
		spin_button.disabled = false
		update_pips()
	else:
		finish()

# All the reels are in: show the loadout for a moment, then get out of the way of the start lights
func finish() -> void:
	done = true
	spin_button.text = "READY"
	update_pips()
	var jackpot: bool = results.count(results[0]) == SPINS
	if jackpot:
		cabinet.jackpot = true
		cabinet.rate = 8.0
		ding_player.pitch_scale = 1.5
		get_tree().create_timer(0.25).timeout.connect(func(): ding_player.play())
	var tween := create_tween()
	# Leave the last power-up's description up for a moment first
	tween.tween_interval(1.2)
	tween.tween_callback(func():
		info_name.text = "JACKPOT!" if jackpot else "LOADOUT READY"
		info_name.add_theme_color_override("font_color", UIStyle.YELLOW)
		info_sub.text = ("Triple %s!  " % PowerUps.item_name(results[0]) if jackpot else "") + "E to use, Q to switch.")
	tween.tween_interval(1.6 if jackpot else 1.2)
	tween.tween_property(self, "modulate:a", 0.0, 0.4)
	tween.tween_callback(func():
		finished.emit(results.duplicate())
		queue_free())
