extends CanvasLayer

# Race HUD, built in code:
#   top left      race position and lap
#   top centre    F1-style start lights, then the random-event timer and the event in play
#   top right     lap timer (current, best, last)
#   centre        short pop-ups (lap times, events), WRONG WAY, and the results screen
#   bottom left   live minimap plotting the track, bridges and all cars
#   bottom right  power-ups: the selected one, the rest in line, and how many are left
#   under the lap  fuel, with fuel on: the gauge, and a line for warnings and the pit limiter

signal restart_pressed
signal menu_pressed

const LIGHT_PODS: int = 5
const LIGHT_OFF := Color(0.16, 0.05, 0.05)
const LIGHT_ON := Color(1.0, 0.1, 0.06)

var place_label: Label
var total_label: Label
var lap_label: Label
var gantry: PanelContainer
var lights: Array[Panel] = []
var time_label: Label
var best_label: Label
var last_label: Label
var toast: VBoxContainer
var toast_title: Label
var toast_sub: Label
var toast_tween: Tween
var item_badge: ItemBadge
var gantry_holder: CenterContainer
var event_holder: CenterContainer
var event_count: Label
var event_count_bar: Bar
var event_chip: PanelContainer
var event_status: Label
var event_name: Label
var event_bar: Bar
var event_sub: Label
var event_sub_left: float = 0.0
var flash: ColorRect
var event_chip_style: StyleBoxFlat
var wrong_way: Label
var fuel_box: VBoxContainer
var fuel_bar: Bar
var fuel_label: Label
var fuel_status: Label
var has_pits: bool = false
var pit_call: bool = false
var pit_note: String = ""
var limiter: bool = false
var minimap_panel: PanelContainer
var minimap: Minimap
var minimap_title: Label
var minimap_mode_badge: Label
var speed_cluster: SpeedCluster
var speed_lines: SpeedLines
var vignette_rect: ColorRect
var _vignette_mat: ShaderMaterial
var fps_badge: PanelContainer
var fps_label: Label

# High-speed radial motion lines around the viewport perimeter during top speed & boost
class SpeedLines extends Control:
	var intensity: float = 0.0
	var boost_tint: Color = Color(0.28, 0.86, 1.0)
	var _phase: float = 0.0

	func set_state(new_intensity: float, is_nitro: bool) -> void:
		intensity = clampf(new_intensity, 0.0, 1.0)
		boost_tint = Color(0.28, 0.86, 1.0) if is_nitro else Color(1.0, 0.78, 0.22)
		visible = GraphicsSettings.speed_lines and intensity > 0.02

	func _process(delta: float) -> void:
		if not visible:
			return
		_phase += delta * (12.0 + intensity * 18.0)
		queue_redraw()

	func _draw() -> void:
		if intensity <= 0.02 or size.x < 10.0:
			return
		var center := size * 0.5
		var max_r: float = center.length()
		var rays: int = 34
		for i in rays:
			var angle: float = (TAU * float(i) / float(rays)) + sin(float(i) * 1.7 + _phase * 0.35) * 0.025
			var pulse: float = fposmod(float(i) * 0.37 + _phase * 0.42, 1.0)
			var inner_frac: float = lerpf(0.76, 0.56, intensity) + pulse * 0.14
			var outer_frac: float = minf(inner_frac + 0.18 + intensity * 0.12, 1.08)
			var dir := Vector2(cos(angle), sin(angle))
			var p0: Vector2 = center + dir * (max_r * inner_frac)
			var p1: Vector2 = center + dir * (max_r * outer_frac)
			var alpha: float = intensity * (0.28 + 0.35 * sin(pulse * PI))
			var col: Color = Color.WHITE.lerp(boost_tint, 0.55)
			col.a = alpha
			draw_line(p0, p1, col, 1.6 + intensity * 1.8, true)

# Sleek motorsport digital tachometer, gear badge, km/h speedometer, and boost gauge
class SpeedCluster extends Control:
	var speed_kmh: float = 0.0
	var gear: int = 1
	var rpm_ratio: float = 0.0
	var boost_ratio: float = 0.0
	var boosting: bool = false
	var is_nitro: bool = false

	func set_telemetry(kmh: float, g: int, rpm: float, boost: float, is_boost: bool, nitro: bool) -> void:
		speed_kmh = kmh
		gear = g
		rpm_ratio = clampf(rpm, 0.0, 1.0)
		boost_ratio = clampf(boost, 0.0, 1.0)
		boosting = is_boost
		is_nitro = nitro
		queue_redraw()

	func _draw() -> void:
		var rect := Rect2(Vector2.ZERO, size)
		var border_col: Color = (Color(0.28, 0.86, 1.0, 0.72) if is_nitro else Color(1.0, 0.78, 0.15, 0.72)) if boosting else UIStyle.BORDER_GLASS
		draw_style_box(UIStyle.glass_panel(14, 0, border_col, 2 if boosting else 1, 14), rect)

		# 18-segment LED RPM shift-light bar along the top
		var segs: int = 18
		var pad_x: float = 14.0
		var bar_w: float = size.x - pad_x * 2.0
		var gap: float = 3.0
		var seg_w: float = (bar_w - gap * float(segs - 1)) / float(segs)
		var lit_count: int = int(round(rpm_ratio * float(segs)))
		var redline_blink: bool = rpm_ratio > 0.92 and fmod(Time.get_ticks_msec() / 1000.0, 0.14) < 0.07
		for i in segs:
			var frac: float = float(i) / float(segs - 1)
			var sx: float = pad_x + float(i) * (seg_w + gap)
			var lit: bool = i < lit_count
			var col: Color
			if not lit:
				col = Color(1, 1, 1, 0.10)
			elif redline_blink and frac > 0.78:
				col = UIStyle.CYAN
			elif frac > 0.82:
				col = UIStyle.RED
			elif frac > 0.58:
				col = UIStyle.YELLOW
			else:
				col = Color(0.92, 0.96, 1.0)
			draw_rect(Rect2(sx, 10.0, seg_w, 8.0), col, true)

		var disp: Font = UIStyle.display_font()
		var body: Font = UIStyle.body_font()

		# Gear badge on the left
		var gear_rect := Rect2(14.0, 26.0, 44.0, 44.0)
		var gear_bg := Color(1.0, 0.78, 0.15, 0.18) if rpm_ratio > 0.85 else Color(1, 1, 1, 0.08)
		var gear_edge := UIStyle.RED if rpm_ratio > 0.90 else UIStyle.YELLOW
		draw_style_box(UIStyle.box(gear_bg, 9, 0, gear_edge, 2), gear_rect)
		var g_text: String = "R" if gear < 0 else str(clampi(gear, 1, 6))
		var g_size: Vector2 = disp.get_string_size(g_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 28)
		var g_base: float = gear_rect.position.y + gear_rect.size.y * 0.5 + (disp.get_ascent(28) - disp.get_descent(28)) * 0.5
		draw_string(disp, Vector2(gear_rect.position.x + (gear_rect.size.x - g_size.x) * 0.5 - 1.0, g_base), g_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 28, UIStyle.YELLOW if gear > 0 else UIStyle.RED)

		# Digital KM/H readout
		var spd_str: String = "%03d" % clampi(int(round(speed_kmh)), 0, 999)
		var spd_col: Color = UIStyle.CYAN if (boosting and is_nitro) else (UIStyle.YELLOW if boosting else Color.WHITE)
		draw_string(disp, Vector2(72.0, 62.0), spd_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 40, spd_col)
		var spd_w: float = disp.get_string_size(spd_str, HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x
		draw_string(body, Vector2(72.0 + spd_w + 12.0, 59.0), "KM/H", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, UIStyle.MUTED)

		# Integrated boost progress strip along the bottom edge
		if boosting or boost_ratio > 0.01:
			var bx: float = 14.0
			var by: float = size.y - 10.0
			var bw: float = size.x - 28.0
			draw_rect(Rect2(bx, by, bw, 4.0), Color(1, 1, 1, 0.12), true)
			var bcol: Color = UIStyle.CYAN if is_nitro else UIStyle.YELLOW
			draw_rect(Rect2(bx, by, bw * clampf(boost_ratio, 0.08, 1.0), 4.0), bcol, true)

# A thin rounded progress bar
class Bar extends Control:
	var value: float = 1.0
	var color := Color(1.0, 0.78, 0.15)

	func set_value(v: float, c: Color) -> void:
		if v != value or c != color:
			value = v
			color = c
			queue_redraw()

	func _draw() -> void:
		var r: float = size.y / 2.0
		draw_style_box(UIStyle.box(Color(1, 1, 1, 0.14), int(r), 0), Rect2(Vector2.ZERO, size))
		var w: float = maxf(size.x * clampf(value, 0.0, 1.0), 0.0)
		if w > 1.0:
			draw_style_box(UIStyle.box(color, int(r), 0), Rect2(Vector2.ZERO, Vector2(maxf(w, size.y), size.y)))

# Power-ups: the selected one in a big round button with its name above, the ones after it in line
# as small buttons to its left, and how many are left in a small circle on the big button's edge.
# The icon dims while the power-up can't be used, and it all goes grey when none are left.
class ItemBadge extends Control:
	const RADIUS: float = 44.0
	const SMALL_RADIUS: float = 24.0
	const COUNT_RADIUS: float = 17.0
	const GREY := Color(0.42, 0.42, 0.45)
	const INK := Color(0.04, 0.05, 0.07)
	const BACK := Color(0.04, 0.05, 0.08, 0.78)
	var items: Array[int] = []
	var index: int = 0
	var can_use: bool = true
	var pop: float = 0.0   # a bounce when the selection changes

	func set_state(new_items: Array[int], new_index: int, new_can_use: bool) -> void:
		var changed_pick: bool = new_items.size() != items.size() or new_index != index
		if changed_pick or new_can_use != can_use or new_items != items:
			if changed_pick:
				pop = 1.0
			items = new_items.duplicate()
			index = new_index
			can_use = new_can_use
			queue_redraw()

	func _process(delta: float) -> void:
		if pop > 0.0:
			pop = move_toward(pop, 0.0, delta * 4.0)
			queue_redraw()

	func _draw() -> void:
		var empty: bool = items.is_empty()
		var kind: int = -1 if empty else items[index]
		var accent: Color = GREY if empty else PowerUps.color(kind)
		var c := Vector2(size.x - RADIUS - 4.0, size.y - RADIUS - 4.0)
		var radius: float = RADIUS + sin(pop * PI) * 6.0
		var font: Font = UIStyle.display_font()

		# Next in line, nearest first
		for i in range(1, mini(items.size(), 4)):
			var next_kind: int = items[(index + i) % items.size()]
			var p := Vector2(c.x - RADIUS - 14.0 - SMALL_RADIUS - (i - 1) * (SMALL_RADIUS * 2.0 + 8.0), size.y - SMALL_RADIUS - 6.0)
			draw_circle(p, SMALL_RADIUS, BACK)
			draw_arc(p, SMALL_RADIUS - 1.0, 0.0, TAU, 40, Color(PowerUps.color(next_kind), 0.55), 2.0, true)
			PowerUps.draw_icon(self, next_kind, p, SMALL_RADIUS * 0.62, 0.7)
		if items.size() > 1:
			draw_key(font, "Q", Vector2(c.x - RADIUS - 14.0 - SMALL_RADIUS, size.y - SMALL_RADIUS * 2.0 - 22.0))

		# The selected one
		draw_circle(c, radius, BACK)
		draw_arc(c, radius - 1.5, 0.0, TAU, 64, accent, 3.0, true)
		if empty:
			draw_line(c + Vector2(-14, 0), c + Vector2(14, 0), GREY, 4.0, true)
		else:
			PowerUps.draw_icon(self, kind, c, radius * 0.64, 1.0 if can_use else 0.4)
		draw_key(font, "E", c + Vector2.from_angle(PI * 0.75) * radius)

		# Name above it
		var title: String = "NO POWER-UPS" if empty else PowerUps.item_name(kind)
		var title_size: int = 20
		var width: float = font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size).x
		var at := Vector2(minf(c.x - width / 2.0, size.x - width - 4.0), c.y - RADIUS - 14.0)
		draw_string_outline(font, at, title, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size, 8, Color(0, 0, 0, 0.85))
		draw_string(font, at, title, HORIZONTAL_ALIGNMENT_LEFT, -1, title_size, accent)

		# How many are left, in its own circle sitting on the edge
		var b: Vector2 = c + Vector2.from_angle(-PI / 4.0) * radius
		draw_circle(b, COUNT_RADIUS + 3.0, INK)
		draw_circle(b, COUNT_RADIUS, accent)
		draw_centred(font, str(items.size()), b, 22, INK)

	func draw_key(font: Font, key: String, at: Vector2) -> void:
		draw_style_box(UIStyle.box(Color(0.12, 0.13, 0.16, 0.95), 5, 0, Color(1, 1, 1, 0.35), 1), Rect2(at - Vector2(11, 11), Vector2(22, 22)))
		draw_centred(font, key, at, 14, Color.WHITE)

	func draw_centred(font: Font, text: String, at: Vector2, font_size: int, colour: Color) -> void:
		var text_size: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
		var baseline: float = at.y + (font.get_ascent(font_size) - font.get_descent(font_size)) / 2.0
		draw_string(font, Vector2(at.x - text_size.x / 2.0 - 1.0, baseline), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, colour)

# Live overhead minimap plotting the track (with bridge overpass highlight) and every car
class Minimap extends Control:
	var track_pts: PackedVector2Array = PackedVector2Array()
	var is_closed: bool = true
	var bridge_flags: PackedByteArray = PackedByteArray()
	var finish_pt: Vector2 = Vector2.ZERO
	var has_finish: bool = false
	var accent: Color = Color(1.0, 0.78, 0.15)
	var cars: Array = []   # [{pos: Vector2, dir: Vector2, is_player: bool, color: Color, on_bridge: bool}]

	var _min_p: Vector2 = Vector2.ZERO
	var _max_p: Vector2 = Vector2.ONE
	var _center_world: Vector2 = Vector2.ZERO
	var _span: Vector2 = Vector2.ONE

	func setup(pts: PackedVector2Array, closed: bool, bridges: Array, finish_world: Vector3, track_accent: Color) -> void:
		track_pts = pts
		is_closed = closed
		accent = track_accent
		finish_pt = Vector2(finish_world.x, finish_world.z)
		has_finish = true
		bridge_flags.resize(pts.size())
		bridge_flags.fill(0)
		var n := pts.size()
		if n > 0:
			for br in bridges:
				var s_t: float = float(br.get("start_t", 0.0))
				var e_t: float = float(br.get("end_t", 0.0))
				for i in n:
					var t: float = float(i) / float(n)
					if t >= s_t and t <= e_t:
						bridge_flags[i] = 1
			_min_p = pts[0]
			_max_p = pts[0]
			for p in pts:
				_min_p.x = minf(_min_p.x, p.x)
				_min_p.y = minf(_min_p.y, p.y)
				_max_p.x = maxf(_max_p.x, p.x)
				_max_p.y = maxf(_max_p.y, p.y)
			_center_world = (_min_p + _max_p) * 0.5
			_span = Vector2(maxf(_max_p.x - _min_p.x, 12.0), maxf(_max_p.y - _min_p.y, 12.0))
		queue_redraw()

	func set_cars(new_cars: Array) -> void:
		cars = new_cars
		queue_redraw()

	func _map_point(world_xz: Vector2) -> Vector2:
		var pad: float = 16.0
		var avail := Vector2(maxf(size.x - pad * 2.0, 10.0), maxf(size.y - pad * 2.0, 10.0))
		var sc: float = minf(avail.x / _span.x, avail.y / _span.y)
		return size * 0.5 + (world_xz - _center_world) * sc

	func _draw() -> void:
		var n := track_pts.size()
		if n < 2 or size.x < 10.0 or size.y < 10.0:
			return
		var mapped := PackedVector2Array()
		mapped.resize(n)
		for i in n:
			mapped[i] = _map_point(track_pts[i])

		var seg_count := n if is_closed else n - 1
		var road_w: float = 4.6
		var casing_w: float = 7.4
		var road_col := Color(0.76, 0.80, 0.86, 0.92)
		var bridge_col := accent.lightened(0.22)
		var has_bridge := false
		for f in bridge_flags:
			if f == 1:
				has_bridge = true
				break

		# Pass 1: Ground-level road outline & ribbon
		for i in seg_count:
			var j := (i + 1) % n
			if bridge_flags[i] == 1 and bridge_flags[j] == 1:
				continue
			draw_line(mapped[i], mapped[j], Color(0.0, 0.0, 0.0, 0.72), casing_w, true)
		for i in seg_count:
			var j := (i + 1) % n
			if bridge_flags[i] == 1 and bridge_flags[j] == 1:
				continue
			draw_line(mapped[i], mapped[j], road_col, road_w, true)

		# Pass 2: Bridge overpass spans on top with shadow gap
		if has_bridge:
			var drop := Vector2(1.8, 2.2)
			for i in seg_count:
				var j := (i + 1) % n
				if bridge_flags[i] == 0 and bridge_flags[j] == 0:
					continue
				draw_line(mapped[i] + drop, mapped[j] + drop, Color(0.0, 0.0, 0.0, 0.78), casing_w + 2.4, true)
			for i in seg_count:
				var j := (i + 1) % n
				if bridge_flags[i] == 0 and bridge_flags[j] == 0:
					continue
				draw_line(mapped[i], mapped[j], Color(0.03, 0.04, 0.08, 0.95), casing_w + 1.4, true)
			for i in seg_count:
				var j := (i + 1) % n
				if bridge_flags[i] == 0 and bridge_flags[j] == 0:
					continue
				draw_line(mapped[i], mapped[j], bridge_col, road_w + 1.0, true)

		# Start / Finish bar
		if has_finish:
			var best_i: int = 0
			var best_d: float = INF
			for i in n:
				var d := track_pts[i].distance_squared_to(finish_pt)
				if d < best_d:
					best_d = d
					best_i = i
			var sf_p := mapped[best_i]
			var sf_next := mapped[(best_i + 1) % n]
			var sf_dir := (sf_next - sf_p).normalized()
			if sf_dir.length_squared() < 0.01:
				sf_dir = Vector2.UP
			var sf_perp := Vector2(-sf_dir.y, sf_dir.x)
			draw_line(sf_p - sf_perp * 6.5, sf_p + sf_perp * 6.5, Color(0.02, 0.02, 0.05), 4.6, true)
			draw_line(sf_p - sf_perp * 6.5, sf_p + sf_perp * 6.5, Color.WHITE, 2.4, true)

		# Plot rival cars first, then player car on top so the player arrow is always clear
		for pass_idx in 2:
			var want_player := pass_idx == 1
			for entry in cars:
				var is_p: bool = bool(entry.get("is_player", false))
				if is_p != want_player:
					continue
				var pos: Vector2 = _map_point(entry["pos"])
				var dir: Vector2 = entry.get("dir", Vector2.UP)
				if dir.length_squared() < 0.001:
					dir = Vector2.UP
				else:
					dir = dir.normalized()
				var on_bridge: bool = bool(entry.get("on_bridge", false))
				if is_p:
					# High-visibility directional chevron for the player
					var perp := Vector2(-dir.y, dir.x)
					var tip := pos + dir * 9.0
					var tail_l := pos - dir * 6.0 + perp * 6.2
					var tail_r := pos - dir * 6.0 - perp * 6.2
					var notch := pos - dir * 2.8
					if on_bridge:
						var sh := Vector2(2.2, 2.8)
						draw_colored_polygon(PackedVector2Array([tip + sh, tail_l + sh, notch + sh, tail_r + sh]), Color(0, 0, 0, 0.55))
					draw_circle(pos, 8.8, Color(0.03, 0.04, 0.07, 0.72))
					draw_colored_polygon(PackedVector2Array([tip, tail_l, notch, tail_r]), UIStyle.YELLOW)
					draw_polyline(PackedVector2Array([tip, tail_l, notch, tail_r, tip]), Color(0.04, 0.05, 0.08), 1.6, true)
				else:
					# Rival car dot with crisp border and heading tick
					var col: Color = entry.get("color", UIStyle.SKY)
					if col.get_luminance() > 0.78:
						col = UIStyle.SKY
					if on_bridge:
						draw_circle(pos + Vector2(2.0, 2.4), 6.2, Color(0, 0, 0, 0.55))
					draw_circle(pos, 6.4, Color(0.03, 0.04, 0.07, 0.92))
					draw_circle(pos, 4.6, col)
					draw_arc(pos, 4.8, 0.0, TAU, 24, Color.WHITE, 1.3, true)
					draw_line(pos + dir * 2.0, pos + dir * 7.0, Color.WHITE, 1.8, true)

func _ready() -> void:
	build_vignette()
	build_speed_lines()
	build_position()
	build_gantry()
	build_timer()
	build_fps_badge()
	build_toast()
	build_minimap()
	build_speed_cluster()
	build_item_panel()
	build_event_panel()
	build_wrong_way()
	build_fuel()

func build_vignette() -> void:
	var sh := Shader.new()
	sh.code = """shader_type canvas_item;
uniform float vignette_strength = 0.30;
uniform float boost_amount = 0.0;
uniform vec3 boost_color : source_color = vec3(0.24, 0.85, 1.0);
void fragment() {
	vec2 uv = UV - vec2(0.5);
	float dist = length(uv * vec2(1.15, 1.0));
	float vig = smoothstep(0.46, 0.92, dist);
	vec3 col = mix(vec3(0.01, 0.015, 0.03), boost_color, boost_amount * 0.42);
	float alpha = clamp(vig * (vignette_strength + boost_amount * 0.16), 0.0, 0.55);
	COLOR = vec4(col, alpha);
}
"""
	_vignette_mat = ShaderMaterial.new()
	_vignette_mat.shader = sh
	vignette_rect = ColorRect.new()
	vignette_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vignette_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vignette_rect.material = _vignette_mat
	add_child(vignette_rect)

func build_speed_lines() -> void:
	speed_lines = SpeedLines.new()
	speed_lines.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	speed_lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	speed_lines.visible = false
	add_child(speed_lines)

func build_speed_cluster() -> void:
	speed_cluster = SpeedCluster.new()
	speed_cluster.custom_minimum_size = Vector2(258, 84)
	speed_cluster.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	speed_cluster.grow_horizontal = Control.GROW_DIRECTION_BOTH
	speed_cluster.grow_vertical = Control.GROW_DIRECTION_BEGIN
	speed_cluster.offset_bottom = -18
	speed_cluster.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(speed_cluster)

func set_telemetry(speed_kmh: float, gear: int, rpm_ratio: float, boost_ratio: float, boosting: bool, is_nitro: bool) -> void:
	if speed_cluster != null:
		speed_cluster.set_telemetry(speed_kmh, gear, rpm_ratio, boost_ratio, boosting, is_nitro)
	if speed_lines != null:
		var line_amt: float = clampf((speed_kmh - 195.0) / 145.0, 0.0, 0.45)
		if boosting:
			line_amt = maxf(line_amt, 0.85 if is_nitro else 0.65)
		speed_lines.set_state(line_amt, is_nitro)
	if _vignette_mat != null:
		var b_amt: float = (0.85 if is_nitro else 0.55) if boosting else clampf((speed_kmh - 210.0) / 160.0, 0.0, 0.25)
		_vignette_mat.set_shader_parameter("boost_amount", b_amt)
		_vignette_mat.set_shader_parameter("boost_color", Color(0.24, 0.86, 1.0) if is_nitro else Color(1.0, 0.72, 0.18))

func build_fps_badge() -> void:
	fps_badge = PanelContainer.new()
	fps_badge.add_theme_stylebox_override("panel", UIStyle.glass_panel(8, 6, Color(0.20, 0.86, 1.0, 0.35), 1, 8))
	fps_badge.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	fps_badge.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	fps_badge.offset_right = -24
	fps_badge.offset_top = 158
	fps_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fps_badge.visible = GraphicsSettings.show_fps
	add_child(fps_badge)
	fps_label = UIStyle.label("60 FPS", 13, true, UIStyle.CYAN)
	fps_badge.add_child(fps_label)

# Position and lap, top left

func build_position() -> void:
	var column := VBoxContainer.new()
	column.position = Vector2(28, 12)
	column.add_theme_constant_override("separation", -6)
	add_child(column)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	column.add_child(row)
	place_label = UIStyle.label("1st", 72, true, Color.WHITE, 12)
	row.add_child(place_label)
	total_label = UIStyle.label("/ 2", 30, true, Color.WHITE, 8)
	total_label.size_flags_vertical = Control.SIZE_SHRINK_END
	row.add_child(total_label)
	lap_label = UIStyle.label("LAP 1 / 3", 26, true, Color.WHITE, 8)
	column.add_child(lap_label)

func set_place(place: int, total: int) -> void:
	place_label.text = ordinal(place)
	place_label.add_theme_color_override("font_color", UIStyle.YELLOW if place == 1 else Color.WHITE)
	total_label.text = "/ %d" % total

func set_lap(lap: int, laps: int) -> void:
	lap_label.text = "LAP %d / %d" % [lap, laps]

static func ordinal(n: int) -> String:
	var suffix := "th"
	if n % 100 < 11 or n % 100 > 13:
		match n % 10:
			1: suffix = "st"
			2: suffix = "nd"
			3: suffix = "rd"
	return "%d%s" % [n, suffix]

# Fuel, under the lap counter

func build_fuel() -> void:
	fuel_box = VBoxContainer.new()
	fuel_box.position = Vector2(30, 140)
	fuel_box.add_theme_constant_override("separation", 2)
	fuel_box.visible = false
	add_child(fuel_box)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	fuel_box.add_child(row)
	row.add_child(UIStyle.label("FUEL", 18, true, Color.WHITE, 8))
	fuel_bar = Bar.new()
	fuel_bar.custom_minimum_size = Vector2(170, 12)
	fuel_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(fuel_bar)
	fuel_label = UIStyle.label("100%", 18, true, Color.WHITE, 8)
	fuel_label.custom_minimum_size.x = 56
	row.add_child(fuel_label)
	fuel_status = UIStyle.label("", 20, true, UIStyle.YELLOW, 8)
	fuel_box.add_child(fuel_status)

# with_pits: the track has a pit lane (otherwise fuel comes from cans)
func show_fuel(with_pits: bool) -> void:
	has_pits = with_pits
	fuel_box.visible = true

# Told as the player comes down to the pit entry: the fuel won't last the race
func set_pit_call(on: bool) -> void:
	pit_call = on

# A note about the pits, such as the rival stopping; empty for none
func set_pit_note(text: String) -> void:
	pit_note = text

func set_limiter(on: bool) -> void:
	limiter = on

func set_fuel(amount: float) -> void:
	var low: bool = amount < 0.2
	var blink: bool = fmod(Time.get_ticks_msec() / 1000.0, 0.6) < 0.4
	var colour: Color = UIStyle.RED if low else (UIStyle.YELLOW if amount < 0.4 else Color(0.35, 0.9, 0.45))
	fuel_bar.set_value(amount, colour)
	fuel_label.text = "%d%%" % int(ceil(amount * 100.0))
	fuel_label.add_theme_color_override("font_color", UIStyle.RED if low else Color.WHITE)
	var status: String = ""
	var status_colour: Color = UIStyle.YELLOW
	var flashing: bool = false
	if amount <= 0.0:
		status = "OUT OF FUEL!"
		status_colour = UIStyle.RED
		flashing = true
	elif limiter:
		status = "PIT LIMITER"
		status_colour = UIStyle.SKY
	elif pit_call:
		status = "BOX THIS LAP!"
		flashing = true
	elif low:
		status = "LOW FUEL - " + ("PIT SOON" if has_pits else "GRAB A CAN")
		status_colour = UIStyle.RED
	elif pit_note != "":
		status = pit_note
		status_colour = UIStyle.MUTED
	fuel_status.text = status
	fuel_status.add_theme_color_override("font_color", status_colour)
	fuel_status.modulate.a = 0.25 if flashing and not blink else 1.0

# With power-ups off there is nothing to show in the corner
func hide_items() -> void:
	item_badge.visible = false

# Start lights: five pods of two lights on a black gantry

func build_gantry() -> void:
	gantry_holder = CenterContainer.new()
	gantry_holder.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	gantry_holder.offset_top = 24
	add_child(gantry_holder)
	gantry = PanelContainer.new()
	gantry.add_theme_stylebox_override("panel", UIStyle.glass_panel(16, 14, Color(1, 1, 1, 0.18), 1, 18))
	gantry_holder.add_child(gantry)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	gantry.add_child(row)
	for i in LIGHT_PODS:
		var pod := PanelContainer.new()
		pod.add_theme_stylebox_override("panel", UIStyle.box(Color(0.13, 0.13, 0.15), 12, 8))
		row.add_child(pod)
		var column := VBoxContainer.new()
		column.add_theme_constant_override("separation", 8)
		pod.add_child(column)
		for j in 2:
			var bulb := Panel.new()
			bulb.custom_minimum_size = Vector2(46, 46)
			column.add_child(bulb)
			lights.append(bulb)
	set_lights(0)

# Light the first `count` pods (both bulbs in each)
func set_lights(count: int) -> void:
	for i in lights.size():
		var on: bool = int(i / 2.0) < count
		var bulb_box := UIStyle.box(LIGHT_ON if on else LIGHT_OFF, 23, 0)
		if on:
			bulb_box.shadow_color = Color(1.0, 0.1, 0.05, 0.6)
			bulb_box.shadow_size = 12
		lights[i].add_theme_stylebox_override("panel", bulb_box)

# Hidden while the slot machine is up, then faded in for the start lights
func show_gantry(shown: bool) -> void:
	gantry_holder.visible = shown
	if shown:
		gantry_holder.modulate.a = 0.0
		create_tween().tween_property(gantry_holder, "modulate:a", 1.0, 0.3)

func hide_gantry() -> void:
	var tween := create_tween()
	tween.tween_interval(0.8)
	tween.tween_property(gantry, "modulate:a", 0.0, 0.5)
	tween.tween_callback(gantry.hide)

# Lap timer, top right

func build_timer() -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIStyle.glass_panel(14, 14, UIStyle.BORDER_GLASS, 1, 14))
	panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.offset_right = -24
	panel.offset_top = 24
	add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	panel.add_child(column)
	column.add_child(UIStyle.label("LAP TIME", 14, false, UIStyle.MUTED))
	time_label = UIStyle.label("0:00.000", 40, true)
	time_label.custom_minimum_size.x = 210
	column.add_child(time_label)
	column.add_child(UIStyle.stripes(210, 3, 2))
	best_label = UIStyle.label("BEST   --:--.---", 16, false, UIStyle.YELLOW)
	column.add_child(best_label)
	last_label = UIStyle.label("LAST   --:--.---", 16, false, UIStyle.MUTED)
	column.add_child(last_label)

# Times in seconds; 0 means not set yet
func set_times(current: float, best: float, last: float) -> void:
	time_label.text = RaceSettings.format_time(current)
	best_label.text = "BEST   " + (RaceSettings.format_time(best) if best > 0.0 else "--:--.---")
	last_label.text = "LAST   " + (RaceSettings.format_time(last) if last > 0.0 else "--:--.---")

# Pop-ups in the middle of the screen

func build_toast() -> void:
	var holder := CenterContainer.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.offset_top = -160
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(holder)
	toast = VBoxContainer.new()
	toast.alignment = BoxContainer.ALIGNMENT_CENTER
	toast.modulate.a = 0.0
	holder.add_child(toast)
	toast_title = UIStyle.label("", 56, true, Color.WHITE, 14)
	toast_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast.add_child(toast_title)
	toast_sub = UIStyle.label("", 28, true, UIStyle.YELLOW, 8)
	toast_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast.add_child(toast_sub)

func show_toast(title: String, sub: String = "", colour: Color = Color.WHITE) -> void:
	toast_title.text = title
	toast_title.add_theme_color_override("font_color", colour)
	toast_sub.text = sub
	toast_sub.visible = sub != ""
	if toast_tween != null:
		toast_tween.kill()
	toast.modulate.a = 1.0
	toast.pivot_offset = toast.size * 0.5
	toast.scale = Vector2(1.22, 1.22)
	toast_tween = create_tween()
	toast_tween.tween_property(toast, "scale", Vector2.ONE, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	toast_tween.tween_interval(1.45)
	toast_tween.tween_property(toast, "modulate:a", 0.0, 0.45)

# Power-ups, bottom right

func build_minimap() -> void:
	minimap_panel = PanelContainer.new()
	minimap_panel.add_theme_stylebox_override("panel", UIStyle.glass_panel(14, 10, UIStyle.BORDER_GLASS, 1, 14))
	minimap_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_LEFT)
	minimap_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	minimap_panel.offset_left = 24
	minimap_panel.offset_bottom = -20
	minimap_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(minimap_panel)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	minimap_panel.add_child(col)

	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 8)
	hdr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(hdr)

	minimap_title = UIStyle.label("MAP", 12, true, Color.WHITE)
	minimap_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	minimap_title.clip_text = true
	minimap_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hdr.add_child(minimap_title)

	var is_arcade := RaceSettings.is_arcade()
	minimap_mode_badge = UIStyle.label("ARCADE" if is_arcade else "RACE", 11, true, UIStyle.YELLOW if is_arcade else UIStyle.SKY)
	minimap_mode_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hdr.add_child(minimap_mode_badge)

	minimap = Minimap.new()
	minimap.custom_minimum_size = Vector2(196, 148)
	minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(minimap)

func setup_minimap(track_name: String, pts: PackedVector2Array, closed: bool, bridges: Array, finish_world: Vector3, track_accent: Color) -> void:
	if minimap == null:
		return
	minimap_title.text = track_name
	minimap.setup(pts, closed, bridges, finish_world, track_accent)

func set_minimap_cars(car_markers: Array) -> void:
	if minimap != null:
		minimap.set_cars(car_markers)

func build_item_panel() -> void:
	item_badge = ItemBadge.new()
	item_badge.custom_minimum_size = Vector2(300, 150)
	item_badge.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	item_badge.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	item_badge.grow_vertical = Control.GROW_DIRECTION_BEGIN
	item_badge.offset_right = -24
	item_badge.offset_bottom = -20
	item_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(item_badge)

# The power-ups held, which one is selected, and whether it can be used right now
func set_items(items: Array[int], index: int, can_use: bool) -> void:
	item_badge.set_state(items, index, can_use)

# The slot machine, in front of everything else, until it has handed out the power-ups
func show_slot_machine() -> SlotMachine:
	var machine := SlotMachine.new()
	add_child(machine)
	item_badge.visible = false
	machine.finished.connect(func(_loadout): item_badge.visible = true)
	return machine

# Random events, top centre: the countdown to the next draw, and under it the event in play

func build_event_panel() -> void:
	event_holder = CenterContainer.new()
	event_holder.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	event_holder.offset_top = 20
	event_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	event_holder.visible = false
	add_child(event_holder)
	var stack := VBoxContainer.new()
	stack.add_theme_constant_override("separation", 8)
	event_holder.add_child(stack)

	var timer_panel := PanelContainer.new()
	timer_panel.add_theme_stylebox_override("panel", UIStyle.box(UIStyle.PANEL, 12, 10))
	timer_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	stack.add_child(timer_panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	timer_panel.add_child(row)
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 4)
	left.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_child(left)
	left.add_child(UIStyle.label("NEXT EVENT", 14, false, UIStyle.MUTED))
	event_count_bar = Bar.new()
	event_count_bar.custom_minimum_size = Vector2(112, 7)
	left.add_child(event_count_bar)
	event_count = UIStyle.label("12.0", 34, true)
	event_count.custom_minimum_size.x = 84
	event_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(event_count)

	event_chip = PanelContainer.new()
	event_chip_style = UIStyle.box(UIStyle.PANEL, 12, 10, UIStyle.YELLOW, 2)
	event_chip.add_theme_stylebox_override("panel", event_chip_style)
	event_chip.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	event_chip.visible = false
	stack.add_child(event_chip)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 2)
	column.custom_minimum_size.x = 230
	event_chip.add_child(column)
	event_status = UIStyle.label("", 13, false, UIStyle.MUTED)
	event_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(event_status)
	event_name = UIStyle.label("", 30, true, Color.WHITE, 6)
	event_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(event_name)
	event_sub = UIStyle.label("", 16, false, Color.WHITE)
	event_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	event_sub.visible = false
	column.add_child(event_sub)
	event_bar = Bar.new()
	event_bar.custom_minimum_size = Vector2(230, 6)
	column.add_child(event_bar)

	# A quick wash of the event's colour over the whole screen when it is drawn
	flash = ColorRect.new()
	flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash.color = Color(1, 1, 1, 0)
	add_child(flash)
	move_child(flash, 0)

func _process(delta: float) -> void:
	if event_sub_left > 0.0:
		event_sub_left -= delta
		if event_sub_left <= 0.0:
			event_sub.visible = false
	if fps_badge != null:
		fps_badge.visible = GraphicsSettings.show_fps
		if fps_badge.visible:
			fps_label.text = "%d FPS" % Engine.get_frames_per_second()

func show_event_panel() -> void:
	event_holder.visible = true
	event_holder.modulate.a = 0.0
	var tween := create_tween()
	tween.tween_interval(1.2)   # after the start lights have gone
	tween.tween_property(event_holder, "modulate:a", 1.0, 0.4)

func hide_event_panel() -> void:
	create_tween().tween_property(event_holder, "modulate:a", 0.0, 0.4)

func set_event_countdown(left: float, interval: float) -> void:
	event_count.text = "%.1f" % maxf(left, 0.0)
	var soon: bool = left < 3.0
	event_count.add_theme_color_override("font_color", UIStyle.YELLOW if soon else Color.WHITE)
	event_count_bar.set_value(left / interval, UIStyle.YELLOW if soon else Color(1, 1, 1, 0.75))

# The names flicking past just before the draw
func show_event_roll(name: String, colour: Color) -> void:
	set_chip("ROLLING...", name, colour, 0.0)

# The draw has landed on this one: the chip pops, says what it means for a few seconds, and the
# screen flashes the event's colour
func show_event_drawn(name: String, colour: Color, description: String) -> void:
	set_chip("EVENT", name, colour, 1.0)
	event_sub.text = description
	event_sub.visible = true
	event_sub_left = 3.5
	event_chip.reset_size()
	event_chip.pivot_offset = event_chip.get_combined_minimum_size() / 2.0
	event_chip.scale = Vector2(1.4, 1.4)
	create_tween().tween_property(event_chip, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	flash.color = Color(colour.r, colour.g, colour.b, 0.28)
	create_tween().tween_property(flash, "color:a", 0.0, 0.5)

func set_event_active(name: String, colour: Color, fraction: float) -> void:
	set_chip("EVENT", name, colour, fraction)

func clear_event_active() -> void:
	event_chip.visible = false
	event_sub.visible = false
	event_sub_left = 0.0

func set_chip(status: String, name: String, colour: Color, fraction: float) -> void:
	event_chip.visible = true
	event_status.text = status
	event_name.text = name
	event_name.add_theme_color_override("font_color", colour)
	event_chip_style.border_color = colour
	event_bar.set_value(fraction, colour)

# WRONG WAY, flashing in the middle of the screen

func build_wrong_way() -> void:
	var holder := CenterContainer.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.offset_top = 120
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(holder)
	wrong_way = UIStyle.label("WRONG WAY", 52, true, UIStyle.RED, 14)
	wrong_way.visible = false
	holder.add_child(wrong_way)

func set_wrong_way(on: bool) -> void:
	wrong_way.visible = on
	if on:
		wrong_way.modulate.a = 1.0 if fmod(Time.get_ticks_msec() / 1000.0, 0.6) < 0.4 else 0.25

# Results screen, shown when the player crosses the line on the last lap

func show_results(place: int, total: int, race_time: float, best_lap: float, new_record: bool) -> void:
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.05, 0.0)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)
	create_tween().tween_property(dim, "color:a", 0.6, 0.4)

	var holder := CenterContainer.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(holder)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIStyle.glass_panel(20, 34, UIStyle.YELLOW if place == 1 else UIStyle.BORDER_GLASS, 2 if place == 1 else 1, 24))
	holder.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	column.custom_minimum_size.x = 420
	panel.add_child(column)

	var header_text: String = "VICTORY!" if place == 1 else ("PODIUM FINISH" if place <= 3 else "RACE COMPLETE")
	column.add_child(UIStyle.label(header_text, 22, true, UIStyle.YELLOW if place == 1 else UIStyle.MUTED))
	var place_row := HBoxContainer.new()
	place_row.add_theme_constant_override("separation", 8)
	column.add_child(place_row)
	place_row.add_child(UIStyle.label(ordinal(place), 96, true, UIStyle.YELLOW if place == 1 else Color.WHITE))
	var of_label := UIStyle.label("/ %d" % total, 34, true)
	of_label.size_flags_vertical = Control.SIZE_SHRINK_END
	place_row.add_child(of_label)
	column.add_child(UIStyle.stripes(420, 4, 3))

	column.add_child(result_row("RACE TIME", RaceSettings.format_time(race_time), Color.WHITE))
	column.add_child(result_row("BEST LAP", RaceSettings.format_time(best_lap), UIStyle.YELLOW))
	if new_record:
		var record := UIStyle.label("NEW SESSION RECORD", 18, true, UIStyle.YELLOW)
		column.add_child(record)

	var spacer := Control.new()
	spacer.custom_minimum_size.y = 12
	column.add_child(spacer)
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 12)
	column.add_child(buttons)
	var again := Button.new()
	again.text = "RACE AGAIN"
	again.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIStyle.style_button(again, true, 22)
	again.pressed.connect(func(): restart_pressed.emit())
	buttons.add_child(again)
	var menu := Button.new()
	menu.text = "BUILDER" if RaceSettings.back_scene == RaceSettings.BUILDER_SCENE else "MENU"
	menu.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UIStyle.style_button(menu, false, 22)
	menu.pressed.connect(func(): menu_pressed.emit())
	buttons.add_child(menu)
	again.grab_focus()

	panel.modulate.a = 0.0
	panel.scale = Vector2(0.92, 0.92)
	panel.pivot_offset = Vector2(246, 200)
	var tween := create_tween().set_parallel()
	tween.tween_property(panel, "modulate:a", 1.0, 0.35)
	tween.tween_property(panel, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func result_row(name: String, value: String, colour: Color) -> HBoxContainer:
	var row := HBoxContainer.new()
	var key := UIStyle.label(name, 18, false, UIStyle.MUTED)
	key.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(key)
	row.add_child(UIStyle.label(value, 30, true, colour))
	return row
