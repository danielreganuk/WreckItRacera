class_name TrackSelect
extends Control

# Full-screen track selector overlay opened from the title menu's SELECT TRACK button.
# Shows a live orbiting 3D aerial preview of the chosen track alongside a crisp 2D overhead
# track blueprint (with highlighted bridges and feature tags), flanked by left/right arrow
# buttons and a scrollable strip of clickable mini-map preview cards along the bottom.

signal track_chosen(index: int)
signal closed

class TrackMapPreview extends Control:
	var preview: Dictionary = {}
	var blueprint_mode: bool = false
	var show_bg: bool = true

	func set_preview(data: Dictionary, is_blueprint: bool = false, draw_bg: bool = true) -> void:
		preview = data
		blueprint_mode = is_blueprint
		show_bg = draw_bg
		queue_redraw()

	func _draw() -> void:
		var rect := Rect2(Vector2.ZERO, size)
		if rect.size.x < 4.0 or rect.size.y < 4.0:
			return
		var bg: Color = preview.get("bg", Color(0.06, 0.08, 0.14))
		var accent: Color = preview.get("accent", UIStyle.YELLOW)
		var road_col: Color = preview.get("road_color", Color(0.88, 0.90, 0.94))
		var bridge_col: Color = preview.get("bridge_color", UIStyle.YELLOW)

		if show_bg:
			draw_rect(rect, bg, true)
			if blueprint_mode:
				# Subtle blueprint grid lines
				var grid_col := Color(accent.r, accent.g, accent.b, 0.11)
				var step := 22.0
				var x := step
				while x < rect.size.x:
					draw_line(Vector2(x, 0), Vector2(x, rect.size.y), grid_col, 1.0)
					x += step
				var y := step
				while y < rect.size.y:
					draw_line(Vector2(0, y), Vector2(rect.size.x, y), grid_col, 1.0)
					y += step

		var pts: PackedVector2Array = preview.get("pts", PackedVector2Array())
		if pts.size() < 2:
			return
		var closed: bool = preview.get("closed", true)
		var bridges: Array = preview.get("bridges", [])

		# Compute bounding box and uniform fit transform
		var min_p := pts[0]
		var max_p := pts[0]
		for p in pts:
			min_p.x = minf(min_p.x, p.x)
			min_p.y = minf(min_p.y, p.y)
			max_p.x = maxf(max_p.x, p.x)
			max_p.y = maxf(max_p.y, p.y)
		var span := max_p - min_p
		var pad := 20.0 if blueprint_mode else 10.0
		var avail := Vector2(maxf(rect.size.x - pad * 2.0, 8.0), maxf(rect.size.y - pad * 2.0, 8.0))
		var sc: float = minf(avail.x / maxf(span.x, 12.0), avail.y / maxf(span.y, 12.0))
		var center_world := (min_p + max_p) * 0.5
		var center_ui := rect.size * 0.5

		var mapped := PackedVector2Array()
		mapped.resize(pts.size())
		for i in pts.size():
			mapped[i] = center_ui + (pts[i] - center_world) * sc

		var n := mapped.size()
		var base_w := 7.0 if blueprint_mode else 3.8
		var outline_w := base_w + (4.5 if blueprint_mode else 2.4)
		var shadow_col := Color(0.0, 0.0, 0.0, 0.65)

		# Classify which sample indices belong to bridge decks
		var is_bridge := PackedByteArray()
		is_bridge.resize(n)
		is_bridge.fill(0)
		for b in bridges:
			var s_t: float = float(b["start_t"])
			var e_t: float = float(b["end_t"])
			for i in n:
				var t: float = float(i) / float(n)
				if t >= s_t and t <= e_t:
					is_bridge[i] = 1

		# Pass 1: Draw ground-level road (outline then surface)
		var seg_count := n if closed else n - 1
		for i in seg_count:
			var j := (i + 1) % n
			if is_bridge[i] == 1 and is_bridge[j] == 1:
				continue
			draw_line(mapped[i], mapped[j], shadow_col, outline_w, true)
		for i in seg_count:
			var j := (i + 1) % n
			if is_bridge[i] == 1 and is_bridge[j] == 1:
				continue
			draw_line(mapped[i], mapped[j], road_col, base_w, true)

		# Pass 2: Draw bridge overpass spans on top with a clear drop-shadow separation gap
		if not bridges.is_empty():
			var br_outline_w := outline_w + (3.2 if blueprint_mode else 1.8)
			var br_w := base_w + (1.6 if blueprint_mode else 0.8)
			var drop := Vector2(2.4, 3.0) if blueprint_mode else Vector2(1.2, 1.5)
			for i in seg_count:
				var j := (i + 1) % n
				if is_bridge[i] == 0 and is_bridge[j] == 0:
					continue
				draw_line(mapped[i] + drop, mapped[j] + drop, Color(0, 0, 0, 0.72), br_outline_w + 1.5, true)
			for i in seg_count:
				var j := (i + 1) % n
				if is_bridge[i] == 0 and is_bridge[j] == 0:
					continue
				draw_line(mapped[i], mapped[j], Color(0.03, 0.04, 0.08, 0.95), br_outline_w, true)
			for i in seg_count:
				var j := (i + 1) % n
				if is_bridge[i] == 0 and is_bridge[j] == 0:
					continue
				draw_line(mapped[i], mapped[j], bridge_col, br_w, true)
			# Bright centerline highlight on bridges in blueprint mode
			if blueprint_mode:
				for i in seg_count:
					var j := (i + 1) % n
					if is_bridge[i] == 1 and is_bridge[j] == 1:
						draw_line(mapped[i], mapped[j], Color(1, 1, 1, 0.7), 1.6, true)

		# Start / Finish marker at index 0
		var p0 := mapped[0]
		var p1 := mapped[mini(1, n - 1)]
		var dir := (p1 - p0).normalized()
		if dir.length_squared() < 0.01:
			dir = Vector2.UP
		var perp := Vector2(-dir.y, dir.x)
		var sf_len := 10.0 if blueprint_mode else 5.5
		draw_line(p0 - perp * sf_len, p0 + perp * sf_len, Color(0.02, 0.02, 0.05), 5.0 if blueprint_mode else 3.0, true)
		draw_line(p0 - perp * sf_len, p0 + perp * sf_len, Color.WHITE, 2.6 if blueprint_mode else 1.6, true)
		if blueprint_mode:
			# Direction chevron just ahead of start line
			var tip := p0 + dir * 13.0
			var tail := p0 + dir * 5.0
			draw_line(tail - perp * 4.5, tip, UIStyle.YELLOW, 2.4, true)
			draw_line(tail + perp * 4.5, tip, UIStyle.YELLOW, 2.4, true)
			# Legend badge in bottom-left when the track has bridges
			if not bridges.is_empty():
				var lx := 12.0
				var ly := rect.size.y - 14.0
				draw_line(Vector2(lx, ly), Vector2(lx + 18.0, ly), bridge_col, 4.0, true)
				draw_string(UIStyle.body_font(), Vector2(lx + 24.0, ly + 4.0), "BRIDGE OVERPASS", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 1, 1, 0.78))


var selected: int = 0
var dragging: bool = false
var drag_last: Vector2 = Vector2.ZERO
var orbit_angle: float = 0.65
var orbit_pitch: float = 0.56
var orbit_center: Vector3 = Vector3.ZERO
var orbit_distance: float = 95.0

var track_title: Label
var track_counter: Label
var track_theme_label: Label
var track_blurb_label: Label
var accent_bar: ColorRect
var confirm_button: Button
var prev_button: Button
var next_button: Button

var stage_viewport: SubViewport
var preview_holder: Node3D
var preview_world: Node3D
var orbit_cam: Camera3D

var blueprint_map: TrackMapPreview
var stat_length_label: Label
var stat_best_label: Label
var stat_laps_label: Label
var tags_box: HFlowContainer

var preview_cards: Array[Button] = []
var preview_maps: Array[TrackMapPreview] = []
var preview_names: Array[Label] = []
var preview_scroll: ScrollContainer
var _preview_cache: Array[Dictionary] = []

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	_rebuild_preview_cache()
	build_ui()
	select_track(RaceSettings.track, false)

func _rebuild_preview_cache() -> void:
	_preview_cache.clear()
	for entry in RaceSettings.TRACKS:
		_preview_cache.append(TrackCatalog.preview_for(entry))

func _process(delta: float) -> void:
	if not visible or orbit_cam == null:
		return
	if not dragging:
		orbit_angle += delta * 0.24
	_update_orbit_camera()

func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_LEFT, KEY_A:
				step_track(-1)
				get_viewport().set_input_as_handled()
			KEY_RIGHT, KEY_D:
				step_track(1)
				get_viewport().set_input_as_handled()
			KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER:
				close_panel()
				get_viewport().set_input_as_handled()

func open_panel(current_index: int) -> void:
	_rebuild_preview_cache()
	for i in preview_maps.size():
		if i < _preview_cache.size():
			preview_maps[i].set_preview(_preview_cache[i], false, true)
	orbit_angle = 0.65
	orbit_pitch = 0.56
	visible = true
	select_track(current_index, false)
	if stage_viewport != null:
		stage_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.18)
	confirm_button.grab_focus()
	call_deferred("_scroll_to_selected")

func close_panel() -> void:
	if not visible:
		return
	visible = false
	dragging = false
	if stage_viewport != null:
		stage_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_clear_3d_preview()
	closed.emit()

func step_track(delta: int) -> void:
	var count := RaceSettings.TRACKS.size()
	var next := (selected + delta + count) % count
	select_track(next, true)

func select_track(index: int, emit_change: bool = true) -> void:
	var count := RaceSettings.TRACKS.size()
	selected = clampi(index, 0, count - 1)
	var info: Dictionary = RaceSettings.TRACKS[selected]
	var prev: Dictionary = _preview_cache[selected] if selected < _preview_cache.size() else TrackCatalog.preview_for(info)
	var accent: Color = prev.get("accent", UIStyle.YELLOW)

	track_title.text = info["name"]
	track_counter.text = "%d / %d" % [selected + 1, count]
	track_theme_label.text = str(prev.get("theme", "CIRCUIT"))
	track_theme_label.add_theme_color_override("font_color", accent)
	track_blurb_label.text = _blurb_for(selected)
	accent_bar.color = accent

	if blueprint_map != null:
		blueprint_map.set_preview(prev, true, true)
	stat_length_label.text = "%d M" % int(prev.get("length_m", 0))
	var best_lap: float = RaceSettings.best_lap_for(info["scene"])
	stat_best_label.text = RaceSettings.format_time(best_lap) if best_lap > 0.0 else "--:--.---"
	var fixed_laps: int = info.get("laps", 0)
	stat_laps_label.text = "%d LAP" % fixed_laps if fixed_laps > 0 else "%d LAPS" % RaceSettings.laps

	_rebuild_tags(prev.get("tags", []), accent)
	update_preview_cards()
	_scroll_to_selected()

	if visible:
		_load_3d_preview(selected, prev)
	if emit_change:
		track_chosen.emit(selected)

func _blurb_for(index: int) -> String:
	var info: Dictionary = RaceSettings.TRACKS[index]
	if not info.get("custom", false):
		return info.get("blurb", "")
	var design: Dictionary = RaceSettings.custom_design()
	var length: float = TrackDesign.trace(design)["length"]
	return "%s: %d m of your own. Change it in the TRACK BUILDER." % [design["name"], int(round(length))]

func _rebuild_tags(tags: Array, accent: Color) -> void:
	for child in tags_box.get_children():
		tags_box.remove_child(child)
		child.queue_free()
	for tag in tags:
		var badge := PanelContainer.new()
		var is_highlight: bool = str(tag).contains("BRIDGE") or str(tag) == "F1 GP"
		var bg := Color(accent.r, accent.g, accent.b, 0.24) if is_highlight else Color(1, 1, 1, 0.08)
		var border := accent if is_highlight else Color(1, 1, 1, 0.22)
		badge.add_theme_stylebox_override("panel", UIStyle.box(bg, 6, 5, border, 1))
		var lbl := UIStyle.label(str(tag), 12, true, Color.WHITE if is_highlight else UIStyle.MUTED)
		badge.add_child(lbl)
		tags_box.add_child(badge)

func build_ui() -> void:
	# Dark studio backdrop
	var bg := TextureRect.new()
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	grad.colors = PackedColorArray([
		Color(0.03, 0.04, 0.08, 0.92),
		Color(0.05, 0.07, 0.13, 0.88),
		Color(0.02, 0.03, 0.06, 0.95),
	])
	var tex := GradientTexture2D.new()
	tex.gradient = grad
	tex.fill_from = Vector2(0, 0)
	tex.fill_to = Vector2(0, 1)
	bg.texture = tex
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 32)
	margin.add_theme_constant_override("margin_right", 32)
	margin.add_theme_constant_override("margin_top", 18)
	margin.add_theme_constant_override("margin_bottom", 18)
	add_child(margin)

	var root_col := VBoxContainer.new()
	root_col.add_theme_constant_override("separation", 12)
	margin.add_child(root_col)

	# Header
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 16)
	root_col.add_child(header)

	var title_col := VBoxContainer.new()
	title_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_col.add_theme_constant_override("separation", 2)
	header.add_child(title_col)

	var eyebrow_row := HBoxContainer.new()
	eyebrow_row.add_theme_constant_override("separation", 10)
	title_col.add_child(eyebrow_row)

	var eyebrow_font := FontVariation.new()
	eyebrow_font.base_font = UIStyle.body_font()
	eyebrow_font.spacing_glyph = 4
	var eyebrow := UIStyle.label("CIRCUITS  ·  SELECT TRACK", 13, false, UIStyle.MUTED)
	eyebrow.add_theme_font_override("font", eyebrow_font)
	eyebrow_row.add_child(eyebrow)

	track_theme_label = UIStyle.label("", 13, true, UIStyle.YELLOW)
	track_theme_label.add_theme_font_override("font", eyebrow_font)
	eyebrow_row.add_child(track_theme_label)

	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 16)
	title_col.add_child(name_row)

	track_title = UIStyle.label("", 44, true, Color.WHITE)
	track_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	track_title.clip_text = true
	track_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	track_title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.55))
	track_title.add_theme_constant_override("shadow_offset_x", 4)
	track_title.add_theme_constant_override("shadow_offset_y", 4)
	name_row.add_child(track_title)

	track_counter = UIStyle.label("", 18, true, UIStyle.MUTED)
	track_counter.size_flags_vertical = Control.SIZE_SHRINK_END
	name_row.add_child(track_counter)

	track_blurb_label = UIStyle.label("", 15, false, UIStyle.MUTED)
	track_blurb_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	track_blurb_label.max_lines_visible = 2
	title_col.add_child(track_blurb_label)

	accent_bar = ColorRect.new()
	accent_bar.custom_minimum_size = Vector2(260, 4)
	accent_bar.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	accent_bar.color = UIStyle.YELLOW
	title_col.add_child(accent_bar)

	var right_col := VBoxContainer.new()
	right_col.alignment = BoxContainer.ALIGNMENT_CENTER
	right_col.add_theme_constant_override("separation", 6)
	header.add_child(right_col)

	confirm_button = Button.new()
	confirm_button.text = "CONFIRM TRACK"
	confirm_button.custom_minimum_size = Vector2(226, 52)
	UIStyle.style_button(confirm_button, true, 22)
	confirm_button.pressed.connect(close_panel)
	right_col.add_child(confirm_button)

	var hint := UIStyle.label("ARROWS TO BROWSE  ·  DRAG 3D PREVIEW TO ORBIT", 12, false, UIStyle.MUTED)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right_col.add_child(hint)

	# Centre row: left arrow, [3D aerial preview + 2D blueprint & details], right arrow
	var stage_row := HBoxContainer.new()
	stage_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage_row.add_theme_constant_override("separation", 14)
	root_col.add_child(stage_row)

	prev_button = make_arrow_button("‹")
	prev_button.tooltip_text = "Previous track"
	prev_button.pressed.connect(step_track.bind(-1))
	stage_row.add_child(prev_button)

	# Live 3D aerial preview stage
	var stage_frame := PanelContainer.new()
	stage_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stage_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage_frame.size_flags_stretch_ratio = 1.85
	stage_frame.add_theme_stylebox_override("panel", UIStyle.box(Color(0.05, 0.07, 0.12, 0.72), 16, 4, Color(1, 1, 1, 0.14), 2))
	stage_row.add_child(stage_frame)

	var stage_overlay := Control.new()
	stage_overlay.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stage_overlay.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage_frame.add_child(stage_overlay)

	var vp_container := SubViewportContainer.new()
	vp_container.stretch = true
	vp_container.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vp_container.mouse_default_cursor_shape = Control.CURSOR_DRAG
	vp_container.gui_input.connect(_on_stage_input)
	stage_overlay.add_child(vp_container)

	stage_viewport = SubViewport.new()
	stage_viewport.own_world_3d = true
	stage_viewport.msaa_3d = Viewport.MSAA_4X
	stage_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	vp_container.add_child(stage_viewport)

	preview_holder = Node3D.new()
	stage_viewport.add_child(preview_holder)

	orbit_cam = Camera3D.new()
	orbit_cam.fov = 38.0
	orbit_cam.far = 420.0
	stage_viewport.add_child(orbit_cam)

	var live_badge := PanelContainer.new()
	live_badge.add_theme_stylebox_override("panel", UIStyle.glass_panel(8, 6, Color(1, 1, 1, 0.18), 1, 8))
	live_badge.position = Vector2(12, 12)
	live_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var live_lbl := UIStyle.label("LIVE 3D PREVIEW  ·  DRAG TO ORBIT  ·  SCROLL TO ZOOM", 11, true, Color(1, 1, 1, 0.88))
	live_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	live_badge.add_child(live_lbl)
	stage_overlay.add_child(live_badge)

	# Right side: 2D overhead track blueprint + stats + feature tags
	var info_panel := PanelContainer.new()
	info_panel.custom_minimum_size = Vector2(316, 0)
	info_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	info_panel.add_theme_stylebox_override("panel", UIStyle.box(Color(0.05, 0.07, 0.12, 0.78), 16, 14, Color(1, 1, 1, 0.14), 2))
	stage_row.add_child(info_panel)

	var info_col := VBoxContainer.new()
	info_col.add_theme_constant_override("separation", 10)
	info_panel.add_child(info_col)

	var map_header := UIStyle.label("TRACK LAYOUT PREVIEW", 13, true, UIStyle.MUTED)
	info_col.add_child(map_header)

	var map_frame := PanelContainer.new()
	map_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map_frame.add_theme_stylebox_override("panel", UIStyle.box(Color(0.03, 0.04, 0.08, 0.9), 12, 4, Color(1, 1, 1, 0.12), 1))
	info_col.add_child(map_frame)

	blueprint_map = TrackMapPreview.new()
	blueprint_map.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	blueprint_map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	blueprint_map.custom_minimum_size = Vector2(280, 190)
	map_frame.add_child(blueprint_map)

	# Compact stats row
	var stats_row := HBoxContainer.new()
	stats_row.add_theme_constant_override("separation", 8)
	info_col.add_child(stats_row)
	stat_length_label = _add_stat_box(stats_row, "LENGTH")
	stat_laps_label = _add_stat_box(stats_row, "DISTANCE")
	stat_best_label = _add_stat_box(stats_row, "BEST LAP")

	# Feature tags (BRIDGE, PIT LANE, JUMPS, SPLASH, etc.)
	tags_box = HFlowContainer.new()
	tags_box.add_theme_constant_override("h_separation", 6)
	tags_box.add_theme_constant_override("v_separation", 6)
	info_col.add_child(tags_box)

	next_button = make_arrow_button("›")
	next_button.tooltip_text = "Next track"
	next_button.pressed.connect(step_track.bind(1))
	stage_row.add_child(next_button)

	# Bottom strip: scrollable clickable mini-map preview cards for all tracks
	var strip_panel := PanelContainer.new()
	strip_panel.add_theme_stylebox_override("panel", UIStyle.box(UIStyle.PANEL, 14, 10, Color(1, 1, 1, 0.12), 1))
	root_col.add_child(strip_panel)

	preview_scroll = ScrollContainer.new()
	preview_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	preview_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	preview_scroll.custom_minimum_size.y = 122
	strip_panel.add_child(preview_scroll)

	var strip_row := HBoxContainer.new()
	strip_row.add_theme_constant_override("separation", 8)
	preview_scroll.add_child(strip_row)

	for i in RaceSettings.TRACKS.size():
		var card := build_preview_card(i)
		strip_row.add_child(card)
		preview_cards.append(card)

func _add_stat_box(parent: HBoxContainer, caption: String) -> Label:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", UIStyle.box(Color(1, 1, 1, 0.05), 8, 6, Color(1, 1, 1, 0.10), 1))
	parent.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	panel.add_child(col)
	col.add_child(UIStyle.label(caption, 10, false, UIStyle.MUTED))
	var val := UIStyle.label("-", 15, true, Color.WHITE)
	col.add_child(val)
	return val

func make_arrow_button(glyph: String) -> Button:
	var btn := Button.new()
	btn.text = glyph
	btn.custom_minimum_size = Vector2(64, 128)
	btn.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	btn.add_theme_font_override("font", UIStyle.display_font())
	btn.add_theme_font_size_override("font_size", 50)
	btn.add_theme_stylebox_override("normal", UIStyle.box(Color(1, 1, 1, 0.08), 14, 8, Color(1, 1, 1, 0.22), 2))
	btn.add_theme_stylebox_override("hover", UIStyle.box(UIStyle.YELLOW, 14, 8, UIStyle.YELLOW, 2))
	btn.add_theme_stylebox_override("pressed", UIStyle.box(UIStyle.YELLOW.darkened(0.2), 14, 8, UIStyle.YELLOW, 2))
	btn.add_theme_stylebox_override("focus", UIStyle.box(Color(1, 1, 1, 0.1), 14, 8, Color.WHITE, 3))
	btn.add_theme_color_override("font_color", Color.WHITE)
	btn.add_theme_color_override("font_hover_color", UIStyle.INK)
	btn.add_theme_color_override("font_pressed_color", UIStyle.INK)
	btn.add_theme_color_override("font_focus_color", Color.WHITE)
	UIStyle.wire_button_fx(btn)
	return btn

func build_preview_card(index: int) -> Button:
	var info: Dictionary = RaceSettings.TRACKS[index]
	var prev: Dictionary = _preview_cache[index] if index < _preview_cache.size() else TrackCatalog.preview_for(info)
	var accent: Color = prev.get("accent", UIStyle.YELLOW)

	var card := Button.new()
	card.custom_minimum_size = Vector2(146, 112)
	card.pressed.connect(select_track.bind(index, true))
	UIStyle.wire_button_fx(card)

	var box := MarginContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.add_theme_constant_override("margin_left", 6)
	box.add_theme_constant_override("margin_right", 6)
	box.add_theme_constant_override("margin_top", 5)
	box.add_theme_constant_override("margin_bottom", 5)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(box)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(col)

	var mini_map := TrackMapPreview.new()
	mini_map.custom_minimum_size = Vector2(132, 70)
	mini_map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	mini_map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mini_map.set_preview(prev, false, true)
	col.add_child(mini_map)
	preview_maps.append(mini_map)

	var stripe := ColorRect.new()
	stripe.custom_minimum_size = Vector2(0, 3)
	stripe.color = accent
	stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(stripe)

	var name_label := UIStyle.label(info["name"], 13, true, Color.WHITE)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(name_label)
	preview_names.append(name_label)

	return card

func update_preview_cards() -> void:
	for i in preview_cards.size():
		var card := preview_cards[i]
		var chosen := i == selected
		var accent: Color = _preview_cache[i].get("accent", UIStyle.YELLOW) if i < _preview_cache.size() else UIStyle.YELLOW
		var fill := Color(accent.r, accent.g, accent.b, 0.22) if chosen else Color(1, 1, 1, 0.05)
		var hover := Color(accent.r, accent.g, accent.b, 0.30) if chosen else Color(1, 1, 1, 0.13)
		var edge := UIStyle.YELLOW if chosen else Color(1, 1, 1, 0.16)
		var hover_edge := UIStyle.YELLOW if chosen else Color(1, 1, 1, 0.45)
		var border := 3 if chosen else 2
		card.add_theme_stylebox_override("normal", UIStyle.box(fill, 10, 0, edge, border))
		card.add_theme_stylebox_override("hover", UIStyle.box(hover, 10, 0, hover_edge, border))
		card.add_theme_stylebox_override("pressed", UIStyle.box(hover, 10, 0, UIStyle.YELLOW, 3))
		card.add_theme_stylebox_override("focus", UIStyle.box(fill, 10, 0, Color.WHITE, 3))
		preview_names[i].add_theme_color_override("font_color", UIStyle.YELLOW if chosen else Color.WHITE)

func _scroll_to_selected() -> void:
	if preview_scroll == null or selected >= preview_cards.size():
		return
	var card := preview_cards[selected]
	var view_w := preview_scroll.size.x
	if view_w <= 10.0:
		return
	var target_x := int(maxf(0.0, card.position.x + card.size.x * 0.5 - view_w * 0.5))
	preview_scroll.scroll_horizontal = target_x

func _on_stage_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			dragging = mb.pressed
			drag_last = mb.position
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			orbit_distance = clampf(orbit_distance * 0.90, 26.0, 240.0)
			_update_orbit_camera()
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			orbit_distance = clampf(orbit_distance * 1.11, 26.0, 240.0)
			_update_orbit_camera()
	elif event is InputEventMouseMotion and dragging:
		var mm := event as InputEventMouseMotion
		var delta: Vector2 = mm.position - drag_last
		drag_last = mm.position
		orbit_angle -= delta.x * 0.008
		orbit_pitch = clampf(orbit_pitch + delta.y * 0.006, 0.26, 1.18)
		_update_orbit_camera()

# Live 3D Track Preview

func _clear_3d_preview() -> void:
	if preview_world != null and is_instance_valid(preview_world):
		if preview_world.get_parent() == preview_holder:
			preview_holder.remove_child(preview_world)
		preview_world.queue_free()
	preview_world = null

func _load_3d_preview(index: int, prev: Dictionary) -> void:
	_clear_3d_preview()
	var info: Dictionary = RaceSettings.TRACKS[index]
	var packed: PackedScene = load(info["scene"])
	if packed == null:
		return
	preview_world = packed.instantiate()
	preview_world.set_script(null)   # scenery only: no race timer, countdown or HUD
	preview_holder.add_child(preview_world)
	var preview_track := preview_world.get_node_or_null("Track")
	if preview_track is ThemedCircuit:
		var tc := preview_track as ThemedCircuit
		GraphicsSettings.apply_to_scene(preview_world, tc.theme_cfg.get("env", {}), tc.theme_id)
	else:
		GraphicsSettings.apply_to_scene(preview_world)

	# Silence audio, freeze vehicles cleanly on the start grid, and deactivate the scene's own camera
	_silence_and_freeze_preview(preview_world)

	# Compute aerial camera framing from track bounds (or preview polyline)
	var track_node := preview_world.get_node_or_null("Track")
	if info["scene"].ends_with("gauntlet.tscn"):
		orbit_center = Vector3(0.0, 1.5, -55.0)
		orbit_distance = 58.0
	elif track_node is CircuitBuilder and (track_node as CircuitBuilder).bounds.size.length() > 1.0:
		var b: Rect2 = (track_node as CircuitBuilder).bounds
		orbit_center = Vector3(b.position.x + b.size.x * 0.5, 2.0, b.position.y + b.size.y * 0.5)
		var diag: float = b.size.length()
		orbit_distance = clampf(diag * 0.72, 42.0, 195.0)
	else:
		var pts: PackedVector2Array = prev.get("pts", PackedVector2Array())
		if pts.size() >= 2:
			var mn := pts[0]
			var mx := pts[0]
			for p in pts:
				mn.x = minf(mn.x, p.x)
				mn.y = minf(mn.y, p.y)
				mx.x = maxf(mx.x, p.x)
				mx.y = maxf(mx.y, p.y)
			var mid := (mn + mx) * 0.5
			orbit_center = Vector3(mid.x, 1.5, mid.y)
			orbit_distance = clampf((mx - mn).length() * 0.76, 36.0, 165.0)
		else:
			orbit_center = Vector3.ZERO
			orbit_distance = 75.0

	orbit_cam.current = true
	_update_orbit_camera()

func _silence_and_freeze_preview(root: Node) -> void:
	for vname in ["Vehicle", "AIVehicle"]:
		var v := root.get_node_or_null(vname)
		if v != null:
			v.set_physics_process(false)
			v.set_process(false)
			var sphere := v.get_node_or_null("Sphere") as RigidBody3D
			if sphere != null:
				sphere.freeze = true
	var view := root.get_node_or_null("View")
	if view != null:
		view.set_process(false)
		view.set_physics_process(false)
		var cam := view.get_node_or_null("Camera") as Camera3D
		if cam != null:
			cam.current = false
	_mute_tree_audio(root)

func _mute_tree_audio(node: Node) -> void:
	if node is AudioStreamPlayer3D:
		var a := node as AudioStreamPlayer3D
		a.volume_db = -80.0
		a.max_db = -80.0
		a.autoplay = false
		a.stop()
	elif node is AudioStreamPlayer:
		var a2 := node as AudioStreamPlayer
		a2.volume_db = -80.0
		a2.autoplay = false
		a2.stop()
	for child in node.get_children():
		_mute_tree_audio(child)

func _update_orbit_camera() -> void:
	if orbit_cam == null:
		return
	var horiz: float = cos(orbit_pitch) * orbit_distance
	var vert: float = sin(orbit_pitch) * orbit_distance
	var cam_pos := orbit_center + Vector3(cos(orbit_angle) * horiz, vert, sin(orbit_angle) * horiz)
	orbit_cam.look_at_from_position(cam_pos, orbit_center, Vector3.UP)
