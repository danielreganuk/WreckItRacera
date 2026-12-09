class_name CarSelect
extends Control

# Full-screen car showroom overlay opened from the title menu's SELECT CAR button.
# Shows a live rotating 3D turntable of the chosen car flanked by left/right arrow buttons,
# with a strip of clickable 3D preview cards along the bottom.

signal car_chosen(index: int)
signal livery_chosen(index: int)
signal closed

static var _thumb_cache: Dictionary = {}   # car index -> ImageTexture
static var _generating_thumbs: bool = false

var selected: int = 0
var selected_livery: int = 0
var dragging: bool = false
var drag_last_x: float = 0.0
var spin_velocity: float = 0.45

const CAR_SPECS: Array[Dictionary] = [
	{"engine": "TURBO I4", "class": "GROUP B RALLY"},
	{"engine": "NA I4", "class": "80s CLASSIC"},
	{"engine": "TWIN-TURBO V8", "class": "GT3 SUPERCAR"},
	{"engine": "FLAT-6 NA", "class": "TRACK WEAPON"},
	{"engine": "V10 NA", "class": "AERO SUPERCAR"},
	{"engine": "TWIN-TURBO I6", "class": "JDM LEGEND"},
	{"engine": "CROSS-PLANE V8", "class": "MUSCLE ICON"},
	{"engine": "V12 FORMULA", "class": "OPEN-WHEEL GP"},
]

var car_title: Label
var car_counter: Label
var car_subtitle: Label
var spec_engine_label: Label
var spec_redline_label: Label
var spec_class_label: Label
var accent_bar: ColorRect
var confirm_button: Button
var prev_button: Button
var next_button: Button
var stage_viewport: SubViewport
var turntable: Node3D
var car_holder: Node3D
var plinth_ring_mat: StandardMaterial3D
var underglow_light: OmniLight3D
var studio_sky_mat: ShaderMaterial
var stage_cam: Camera3D
var _cam_preset_buttons: Array[Button] = []
var _auto_spin: bool = true
var livery_panel: PanelContainer
var livery_name_label: Label
var livery_buttons: Array[Button] = []
var preview_cards: Array[Button] = []
var preview_thumbs: Array[TextureRect] = []
var preview_stripes: Array[ColorRect] = []
var preview_names: Array[Label] = []
var preview_scroll: ScrollContainer
var _refreshing_formula_thumb: bool = false
var _formula_thumb_dirty: bool = false

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	visible = false
	selected_livery = RaceSettings.formula_livery
	build_ui()
	select_car(RaceSettings.car, false)

func _process(delta: float) -> void:
	if not visible or turntable == null:
		return
	if not dragging and _auto_spin:
		spin_velocity = lerpf(spin_velocity, 0.42, minf(delta * 3.5, 1.0))
		turntable.rotate_y(spin_velocity * delta)

func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_LEFT, KEY_A:
				step_car(-1)
				get_viewport().set_input_as_handled()
			KEY_RIGHT, KEY_D:
				step_car(1)
				get_viewport().set_input_as_handled()
			KEY_UP, KEY_W:
				if selected == RaceSettings.FORMULA_CAR_INDEX:
					step_livery(-1)
					get_viewport().set_input_as_handled()
			KEY_DOWN, KEY_S:
				if selected == RaceSettings.FORMULA_CAR_INDEX:
					step_livery(1)
					get_viewport().set_input_as_handled()
			KEY_ESCAPE, KEY_ENTER, KEY_KP_ENTER:
				close_panel()
				get_viewport().set_input_as_handled()

func open_panel(current_index: int) -> void:
	selected_livery = RaceSettings.formula_livery
	select_car(current_index, false)
	if turntable != null:
		turntable.rotation_degrees.y = 34.0
	visible = true
	if stage_viewport != null:
		stage_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	modulate.a = 0.0
	create_tween().tween_property(self, "modulate:a", 1.0, 0.18)
	confirm_button.grab_focus()
	ensure_thumbnails()

func close_panel() -> void:
	if not visible:
		return
	visible = false
	dragging = false
	if stage_viewport != null:
		stage_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	closed.emit()

func step_car(delta: int) -> void:
	var count := RaceSettings.CARS.size()
	var next := (selected + delta + count) % count
	select_car(next, true)

func step_livery(delta: int) -> void:
	var count := RaceSettings.FORMULA_LIVERIES.size()
	var next := (selected_livery + delta + count) % count
	select_livery(next, true)

func select_livery(index: int, emit_change: bool = true) -> void:
	var count := RaceSettings.FORMULA_LIVERIES.size()
	selected_livery = posmod(index, count)
	RaceSettings.formula_livery = selected_livery
	update_livery_bar()
	if selected == RaceSettings.FORMULA_CAR_INDEX:
		var livery: Dictionary = RaceSettings.formula_livery_info(selected_livery)
		car_subtitle.text = "Open-Wheel Formula · %s" % livery["name"]
		accent_bar.color = livery["primary"]
		_update_plinth_accent(livery["primary"])
		if car_holder != null:
			var car_node := car_holder.get_child(0) if car_holder.get_child_count() > 0 else null
			var model := car_node.get_node_or_null("Model") as Node3D if car_node != null else null
			if model != null:
				Vehicle.apply_formula_livery(model, selected_livery)
			else:
				rebuild_showcase_car(selected)
	if RaceSettings.FORMULA_CAR_INDEX < preview_stripes.size():
		preview_stripes[RaceSettings.FORMULA_CAR_INDEX].color = RaceSettings.formula_livery_info(selected_livery)["primary"]
	_refresh_formula_thumbnail()
	if emit_change:
		livery_chosen.emit(selected_livery)

func select_car(index: int, emit_change: bool = true) -> void:
	var count := RaceSettings.CARS.size()
	selected = clampi(index, 0, count - 1)
	var info: Dictionary = RaceSettings.CARS[selected]
	car_title.text = info["name"]
	car_counter.text = "%d / %d" % [selected + 1, count]
	var is_formula := selected == RaceSettings.FORMULA_CAR_INDEX
	var accent_col: Color = UIStyle.YELLOW
	if is_formula:
		var livery: Dictionary = RaceSettings.formula_livery_info(selected_livery)
		car_subtitle.text = "Open-Wheel Formula · %s" % livery["name"]
		accent_col = livery["primary"]
	else:
		car_subtitle.text = info.get("subtitle", "")
		accent_col = info.get("color", UIStyle.YELLOW)
	accent_bar.color = accent_col
	_update_plinth_accent(accent_col)
	if spec_engine_label != null and selected < CAR_SPECS.size():
		spec_engine_label.text = CAR_SPECS[selected]["engine"]
		spec_class_label.text = CAR_SPECS[selected]["class"]
		var redline: int = int(CarEngineAudio.PROFILES[selected]["redline"]) if selected < CarEngineAudio.PROFILES.size() else 7200
		spec_redline_label.text = "%s RPM" % _format_rpm(redline)
	if livery_panel != null:
		livery_panel.visible = is_formula
		update_livery_bar()
	if turntable != null and emit_change:
		turntable.rotation_degrees.y = 34.0
	rebuild_showcase_car(selected)
	update_preview_cards()
	if emit_change:
		car_chosen.emit(selected)

func build_ui() -> void:
	# Midnight studio backdrop gradient
	var bg := TextureRect.new()
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	grad.colors = PackedColorArray([
		Color(0.03, 0.04, 0.08, 0.90),
		Color(0.05, 0.07, 0.13, 0.84),
		Color(0.02, 0.03, 0.06, 0.94),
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
	margin.add_theme_constant_override("margin_left", 36)
	margin.add_theme_constant_override("margin_right", 36)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_bottom", 20)
	add_child(margin)

	var root_col := VBoxContainer.new()
	root_col.add_theme_constant_override("separation", 12)
	margin.add_child(root_col)

	# Header: current car identity on the left, controls hint and confirm button on the right
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 16)
	root_col.add_child(header)

	var title_col := VBoxContainer.new()
	title_col.add_theme_constant_override("separation", 2)
	header.add_child(title_col)

	var eyebrow_font := FontVariation.new()
	eyebrow_font.base_font = UIStyle.body_font()
	eyebrow_font.spacing_glyph = 4
	var eyebrow := UIStyle.label("GARAGE  ·  SELECT CAR", 13, false, UIStyle.YELLOW)
	eyebrow.add_theme_font_override("font", eyebrow_font)
	title_col.add_child(eyebrow)

	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 16)
	title_col.add_child(name_row)

	car_title = UIStyle.label("", 48, true, Color.WHITE)
	car_title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.55))
	car_title.add_theme_constant_override("shadow_offset_x", 4)
	car_title.add_theme_constant_override("shadow_offset_y", 4)
	name_row.add_child(car_title)

	car_counter = UIStyle.label("", 18, true, UIStyle.MUTED)
	car_counter.size_flags_vertical = Control.SIZE_SHRINK_END
	name_row.add_child(car_counter)

	car_subtitle = UIStyle.label("", 15, false, UIStyle.MUTED)
	title_col.add_child(car_subtitle)

	var spec_row := HBoxContainer.new()
	spec_row.add_theme_constant_override("separation", 8)
	title_col.add_child(spec_row)
	spec_engine_label = _make_spec_pill(spec_row, UIStyle.CYAN)
	spec_redline_label = _make_spec_pill(spec_row, UIStyle.YELLOW)
	spec_class_label = _make_spec_pill(spec_row, Color(0.85, 0.88, 0.94))

	accent_bar = ColorRect.new()
	accent_bar.custom_minimum_size = Vector2(260, 4)
	accent_bar.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	accent_bar.color = UIStyle.YELLOW
	title_col.add_child(accent_bar)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)

	var right_col := VBoxContainer.new()
	right_col.alignment = BoxContainer.ALIGNMENT_CENTER
	right_col.add_theme_constant_override("separation", 6)
	header.add_child(right_col)

	confirm_button = Button.new()
	confirm_button.text = "CONFIRM CAR"
	confirm_button.custom_minimum_size = Vector2(210, 52)
	UIStyle.style_button(confirm_button, true, 22)
	confirm_button.pressed.connect(close_panel)
	right_col.add_child(confirm_button)

	var hint := UIStyle.label("ARROWS TO BROWSE  ·  DRAG TO SPIN", 12, false, UIStyle.MUTED)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	right_col.add_child(hint)

	# Centre showcase row: left arrow, live 3D turntable, right arrow
	var stage_row := HBoxContainer.new()
	stage_row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage_row.add_theme_constant_override("separation", 16)
	root_col.add_child(stage_row)

	prev_button = make_arrow_button("‹")
	prev_button.tooltip_text = "Previous car"
	prev_button.pressed.connect(step_car.bind(-1))
	stage_row.add_child(prev_button)

	var stage_frame := PanelContainer.new()
	stage_frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stage_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stage_frame.add_theme_stylebox_override("panel", UIStyle.glass_panel(16, 4, Color(1, 1, 1, 0.14), 2, 16))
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
	stage_viewport.transparent_bg = false
	stage_viewport.msaa_3d = Viewport.MSAA_4X
	stage_viewport.render_target_update_mode = SubViewport.UPDATE_DISABLED
	vp_container.add_child(stage_viewport)
	build_studio_scene(stage_viewport)

	# Camera angle preset bar floating in the bottom-right corner of the studio stage
	var cam_bar := HBoxContainer.new()
	cam_bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	cam_bar.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	cam_bar.grow_vertical = Control.GROW_DIRECTION_BEGIN
	cam_bar.offset_right = -14
	cam_bar.offset_bottom = -12
	cam_bar.add_theme_constant_override("separation", 6)
	stage_overlay.add_child(cam_bar)
	var cam_group := ButtonGroup.new()
	_cam_preset_buttons.clear()
	var presets: Array = [
		["3/4 HERO", 34.0, true],
		["FRONT", 0.0, false],
		["SIDE", 90.0, false],
		["REAR", 180.0, false],
	]
	for idx in presets.size():
		var p: Array = presets[idx]
		var btn := Button.new()
		btn.text = str(p[0])
		btn.toggle_mode = true
		btn.button_group = cam_group
		btn.button_pressed = idx == 0
		btn.custom_minimum_size = Vector2(72, 28)
		UIStyle.style_segment(btn)
		btn.add_theme_font_size_override("font_size", 11)
		btn.pressed.connect(_set_camera_preset.bind(float(p[1]), bool(p[2])))
		cam_bar.add_child(btn)
		_cam_preset_buttons.append(btn)

	next_button = make_arrow_button("›")
	next_button.tooltip_text = "Next car"
	next_button.pressed.connect(step_car.bind(1))
	stage_row.add_child(next_button)

	# Formula F1 Livery selector bar (visible when FORMULA is selected)
	livery_panel = PanelContainer.new()
	livery_panel.add_theme_stylebox_override("panel", UIStyle.box(UIStyle.PANEL, 12, 8, Color(1, 1, 1, 0.14), 1))
	livery_panel.visible = false
	root_col.add_child(livery_panel)

	var livery_row := HBoxContainer.new()
	livery_row.alignment = BoxContainer.ALIGNMENT_CENTER
	livery_row.add_theme_constant_override("separation", 12)
	livery_panel.add_child(livery_row)

	var livery_tag := UIStyle.label("F1 LIVERY", 13, true, UIStyle.YELLOW)
	livery_row.add_child(livery_tag)

	livery_name_label = UIStyle.label("", 15, true, Color.WHITE)
	livery_name_label.custom_minimum_size = Vector2(158, 0)
	livery_row.add_child(livery_name_label)

	var swatches_row := HBoxContainer.new()
	swatches_row.add_theme_constant_override("separation", 6)
	livery_row.add_child(swatches_row)

	for i in RaceSettings.FORMULA_LIVERIES.size():
		var swatch := build_livery_button(i)
		swatches_row.add_child(swatch)
		livery_buttons.append(swatch)

	var livery_hint := UIStyle.label("↑ / ↓ LIVERY", 11, false, UIStyle.MUTED)
	livery_row.add_child(livery_hint)

	# Bottom strip: clickable preview cards for every car
	var strip_panel := PanelContainer.new()
	strip_panel.add_theme_stylebox_override("panel", UIStyle.box(UIStyle.PANEL, 14, 10, Color(1, 1, 1, 0.12), 1))
	root_col.add_child(strip_panel)

	preview_scroll = ScrollContainer.new()
	preview_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	preview_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	preview_scroll.custom_minimum_size.y = 114
	strip_panel.add_child(preview_scroll)

	var strip_row := HBoxContainer.new()
	strip_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	strip_row.alignment = BoxContainer.ALIGNMENT_CENTER
	strip_row.add_theme_constant_override("separation", 8)
	preview_scroll.add_child(strip_row)

	for i in RaceSettings.CARS.size():
		var card := build_preview_card(i)
		strip_row.add_child(card)
		preview_cards.append(card)

func make_arrow_button(glyph: String) -> Button:
	var btn := Button.new()
	btn.text = glyph
	btn.custom_minimum_size = Vector2(68, 128)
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

func _make_spec_pill(parent: HBoxContainer, accent: Color) -> Label:
	var p := PanelContainer.new()
	var sb := UIStyle.box(Color(accent.r, accent.g, accent.b, 0.14), 6, 4, Color(accent.r, accent.g, accent.b, 0.42), 1)
	sb.content_margin_left = 9
	sb.content_margin_right = 9
	sb.content_margin_top = 2
	sb.content_margin_bottom = 2
	p.add_theme_stylebox_override("panel", sb)
	var lbl := UIStyle.label("", 11, true, accent.lightened(0.25))
	p.add_child(lbl)
	parent.add_child(p)
	return lbl

static func _format_rpm(rpm: int) -> String:
	var thousands: int = rpm / 1000
	var rem: int = rpm % 1000
	return "%d,%03d" % [thousands, rem]

func _update_plinth_accent(col: Color) -> void:
	var bright: Color = col.lightened(0.25) if col.get_luminance() < 0.25 else col
	if plinth_ring_mat != null:
		plinth_ring_mat.albedo_color = bright
		plinth_ring_mat.emission = bright
	if underglow_light != null:
		underglow_light.light_color = bright
	if studio_sky_mat != null:
		studio_sky_mat.set_shader_parameter("accent_color", bright)

func _set_camera_preset(angle_deg: float, auto_spin: bool) -> void:
	_auto_spin = auto_spin
	spin_velocity = 0.42 if auto_spin else 0.0
	if turntable != null:
		var tw := create_tween()
		tw.tween_property(turntable, "rotation_degrees:y", angle_deg, 0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

func build_preview_card(index: int) -> Button:
	var info: Dictionary = RaceSettings.CARS[index]
	var card := Button.new()
	card.custom_minimum_size = Vector2(140, 108)
	card.pressed.connect(select_car.bind(index, true))
	UIStyle.wire_button_fx(card)

	var box := MarginContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.add_theme_constant_override("margin_left", 6)
	box.add_theme_constant_override("margin_right", 6)
	box.add_theme_constant_override("margin_top", 5)
	box.add_theme_constant_override("margin_bottom", 6)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(box)

	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(col)

	var thumb := TextureRect.new()
	thumb.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	thumb.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	thumb.custom_minimum_size = Vector2(126, 68)
	thumb.size_flags_vertical = Control.SIZE_EXPAND_FILL
	thumb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _thumb_cache.has(index):
		thumb.texture = _thumb_cache[index]
	col.add_child(thumb)
	preview_thumbs.append(thumb)

	var stripe := ColorRect.new()
	stripe.custom_minimum_size = Vector2(0, 3)
	stripe.color = RaceSettings.formula_livery_info()["primary"] if index == RaceSettings.FORMULA_CAR_INDEX else info.get("color", UIStyle.YELLOW)
	stripe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(stripe)
	preview_stripes.append(stripe)

	var name_label := UIStyle.label(info["name"], 14, true, Color.WHITE)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_child(name_label)
	preview_names.append(name_label)

	return card

func build_livery_button(index: int) -> Button:
	var livery: Dictionary = RaceSettings.FORMULA_LIVERIES[index]
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(54, 34)
	btn.tooltip_text = livery["name"]
	btn.pressed.connect(select_livery.bind(index, true))
	UIStyle.wire_button_fx(btn)

	var box := MarginContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.add_theme_constant_override("margin_left", 4)
	box.add_theme_constant_override("margin_right", 4)
	box.add_theme_constant_override("margin_top", 4)
	box.add_theme_constant_override("margin_bottom", 4)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(box)

	var split := VBoxContainer.new()
	split.add_theme_constant_override("separation", 0)
	split.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(split)

	var primary := ColorRect.new()
	primary.color = livery["primary"]
	primary.size_flags_vertical = Control.SIZE_EXPAND_FILL
	primary.size_flags_stretch_ratio = 2.2
	primary.mouse_filter = Control.MOUSE_FILTER_IGNORE
	split.add_child(primary)

	var accent := ColorRect.new()
	accent.color = livery["accent"]
	accent.size_flags_vertical = Control.SIZE_EXPAND_FILL
	accent.size_flags_stretch_ratio = 1.0
	accent.mouse_filter = Control.MOUSE_FILTER_IGNORE
	split.add_child(accent)

	return btn

func update_livery_bar() -> void:
	if livery_name_label != null:
		livery_name_label.text = RaceSettings.formula_livery_info(selected_livery)["name"]
	for i in livery_buttons.size():
		var btn := livery_buttons[i]
		var chosen := i == selected_livery
		var edge := UIStyle.YELLOW if chosen else Color(1, 1, 1, 0.22)
		var hover_edge := UIStyle.YELLOW if chosen else Color(1, 1, 1, 0.65)
		var fill := Color(1.0, 0.78, 0.15, 0.22) if chosen else Color(1, 1, 1, 0.06)
		var border := 3 if chosen else 1
		btn.add_theme_stylebox_override("normal", UIStyle.box(fill, 7, 0, edge, border))
		btn.add_theme_stylebox_override("hover", UIStyle.box(Color(1, 1, 1, 0.14), 7, 0, hover_edge, 2))
		btn.add_theme_stylebox_override("pressed", UIStyle.box(fill, 7, 0, UIStyle.YELLOW, 3))
		btn.add_theme_stylebox_override("focus", UIStyle.box(fill, 7, 0, Color.WHITE, 3))

func update_preview_cards() -> void:
	for i in preview_cards.size():
		var card := preview_cards[i]
		var chosen := i == selected
		var fill := Color(1.0, 0.78, 0.15, 0.16) if chosen else Color(1, 1, 1, 0.05)
		var hover := Color(1.0, 0.78, 0.15, 0.24) if chosen else Color(1, 1, 1, 0.13)
		var edge := UIStyle.YELLOW if chosen else Color(1, 1, 1, 0.16)
		var hover_edge := UIStyle.YELLOW if chosen else Color(1, 1, 1, 0.45)
		var border := 3 if chosen else 2
		card.add_theme_stylebox_override("normal", UIStyle.box(fill, 10, 0, edge, border))
		card.add_theme_stylebox_override("hover", UIStyle.box(hover, 10, 0, hover_edge, border))
		card.add_theme_stylebox_override("pressed", UIStyle.box(hover, 10, 0, UIStyle.YELLOW, 3))
		card.add_theme_stylebox_override("focus", UIStyle.box(fill, 10, 0, Color.WHITE, 3))
		preview_names[i].add_theme_color_override("font_color", UIStyle.YELLOW if chosen else Color.WHITE)

func _on_stage_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		dragging = event.pressed
		drag_last_x = event.position.x
	elif event is InputEventMouseMotion and dragging and turntable != null:
		var dx: float = event.position.x - drag_last_x
		drag_last_x = event.position.x
		turntable.rotate_y(dx * 0.012)
		spin_velocity = clampf(dx * 0.16, -5.5, 5.5)

# 3D Studio Showroom

func build_studio_scene(vp: SubViewport) -> void:
	var studio := Node3D.new()
	vp.add_child(studio)
	studio_sky_mat = setup_studio_lighting(studio, true)

	# Reflective dark carbon photography studio floor beneath the turntable
	var studio_floor := MeshInstance3D.new()
	var fplane := PlaneMesh.new()
	fplane.size = Vector2(22.0, 22.0)
	var fmat := StandardMaterial3D.new()
	fmat.albedo_color = Color(0.035, 0.042, 0.068)
	fmat.metallic = 0.42
	fmat.roughness = 0.16
	fmat.clearcoat_enabled = true
	fmat.clearcoat = 0.85
	fmat.clearcoat_roughness = 0.08
	fplane.material = fmat
	studio_floor.mesh = fplane
	studio_floor.position = Vector3(0.0, -0.132, 0.0)
	studio.add_child(studio_floor)

	# Livery-matched neon floor accent pool beneath the plinth
	underglow_light = OmniLight3D.new()
	underglow_light.position = Vector3(0.0, 0.35, 0.0)
	underglow_light.light_color = UIStyle.YELLOW
	underglow_light.light_energy = 1.65
	underglow_light.omni_range = 4.6
	underglow_light.omni_attenuation = 1.5
	studio.add_child(underglow_light)

	# Sleek circular motorsport showroom turntable plinth with dual glowing rim accents
	turntable = Node3D.new()
	turntable.rotation_degrees.y = 32.0
	studio.add_child(turntable)

	var plinth := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 1.66
	cyl.bottom_radius = 1.78
	cyl.height = 0.13
	cyl.radial_segments = 64
	var plinth_mat := StandardMaterial3D.new()
	plinth_mat.albedo_color = Color(0.08, 0.095, 0.135)
	plinth_mat.metallic = 0.55
	plinth_mat.roughness = 0.28
	plinth_mat.clearcoat_enabled = true
	plinth_mat.clearcoat = 0.85
	plinth_mat.clearcoat_roughness = 0.08
	cyl.material = plinth_mat
	plinth.mesh = cyl
	plinth.position = Vector3(0, -0.065, 0)
	turntable.add_child(plinth)

	var ring := MeshInstance3D.new()
	var torus := TorusMesh.new()
	torus.inner_radius = 1.60
	torus.outer_radius = 1.67
	torus.rings = 64
	torus.ring_segments = 16
	plinth_ring_mat = StandardMaterial3D.new()
	plinth_ring_mat.albedo_color = UIStyle.YELLOW
	plinth_ring_mat.emission_enabled = true
	plinth_ring_mat.emission = UIStyle.YELLOW
	plinth_ring_mat.emission_energy_multiplier = 1.65
	torus.material = plinth_ring_mat
	ring.mesh = torus
	ring.position = Vector3(0, -0.002, 0)
	turntable.add_child(ring)

	var inner_ring := MeshInstance3D.new()
	var itorus := TorusMesh.new()
	itorus.inner_radius = 1.18
	itorus.outer_radius = 1.21
	itorus.rings = 48
	itorus.ring_segments = 10
	var inner_mat := StandardMaterial3D.new()
	inner_mat.albedo_color = Color(0.55, 0.62, 0.78)
	inner_mat.metallic = 0.85
	inner_mat.roughness = 0.22
	itorus.material = inner_mat
	inner_ring.mesh = itorus
	inner_ring.position = Vector3(0, 0.001, 0)
	turntable.add_child(inner_ring)

	car_holder = Node3D.new()
	turntable.add_child(car_holder)

	stage_cam = Camera3D.new()
	stage_cam.fov = 30.0
	studio.add_child(stage_cam)
	stage_cam.look_at_from_position(Vector3(0.0, 1.44, 4.65), Vector3(0.0, 0.34, 0.0), Vector3.UP)
	stage_cam.current = true

func rebuild_showcase_car(index: int) -> void:
	if car_holder == null:
		return
	for child in car_holder.get_children():
		car_holder.remove_child(child)
		child.queue_free()
	var livery_idx: int = selected_livery if index == RaceSettings.FORMULA_CAR_INDEX else -1
	var car := Vehicle.build_showcase_car(index, "1", livery_idx)
	car.scale = Vector3.ONE * 0.90
	car_holder.add_child(car)
	create_tween().tween_property(car, "scale", Vector3.ONE, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

static func setup_studio_lighting(parent: Node3D, enable_ssr: bool = false) -> ShaderMaterial:
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := GraphicsSettings.create_studio_sky(UIStyle.YELLOW)
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.95
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.10
	env.adjustment_enabled = true
	env.adjustment_contrast = 1.07
	env.adjustment_saturation = 1.10
	env.glow_enabled = true
	env.glow_intensity = 0.60
	env.glow_strength = 0.90
	env.glow_hdr_threshold = 1.02
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SCREEN
	env.ssr_enabled = enable_ssr
	if enable_ssr:
		env.ssr_max_steps = 48
		env.ssr_fade_in = 0.15
		env.ssr_fade_out = 1.8
		env.ssr_depth_tolerance = 0.25
	var we := WorldEnvironment.new()
	we.environment = env
	parent.add_child(we)

	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-42, 34, 0)
	key.light_color = Color(1.0, 0.97, 0.92)
	key.light_energy = 1.95
	key.shadow_enabled = true
	key.shadow_bias = 0.025
	parent.add_child(key)

	var rim := DirectionalLight3D.new()
	rim.rotation_degrees = Vector3(-22, -142, 0)
	rim.light_color = Color(0.76, 0.90, 1.0)
	rim.light_energy = 1.25
	parent.add_child(rim)

	var fill := DirectionalLight3D.new()
	fill.rotation_degrees = Vector3(-16, -45, 0)
	fill.light_color = Color(1.0, 0.90, 0.78)
	fill.light_energy = 0.58
	parent.add_child(fill)
	return sky.sky_material as ShaderMaterial

# Offscreen 3D thumbnail capture for the bottom preview strip (cached per session)

func ensure_thumbnails() -> void:
	if _thumb_cache.size() >= RaceSettings.CARS.size():
		apply_cached_thumbnails()
		return
	if _generating_thumbs:
		return
	_generating_thumbs = true
	_capture_all_thumbnails()

func apply_cached_thumbnails() -> void:
	for i in preview_thumbs.size():
		if _thumb_cache.has(i) and is_instance_valid(preview_thumbs[i]):
			preview_thumbs[i].texture = _thumb_cache[i]

func _capture_all_thumbnails() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(256, 144)
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_2X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)

	var root3d := Node3D.new()
	vp.add_child(root3d)
	setup_studio_lighting(root3d)

	var cam := Camera3D.new()
	cam.fov = 28.0
	root3d.add_child(cam)
	cam.look_at_from_position(Vector3(2.25, 1.02, 2.55), Vector3(0.0, 0.34, 0.04), Vector3.UP)
	cam.current = true

	var holder := Node3D.new()
	root3d.add_child(holder)

	for i in RaceSettings.CARS.size():
		if not is_inside_tree():
			break
		if _thumb_cache.has(i):
			continue
		for child in holder.get_children():
			holder.remove_child(child)
			child.queue_free()
		var livery_idx: int = selected_livery if i == RaceSettings.FORMULA_CAR_INDEX else -1
		holder.add_child(Vehicle.build_showcase_car(i, str(i + 1), livery_idx))
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		if not is_inside_tree():
			break
		var img := vp.get_texture().get_image()
		if img != null and not img.is_empty():
			var tex := ImageTexture.create_from_image(img)
			_thumb_cache[i] = tex
			if i < preview_thumbs.size() and is_instance_valid(preview_thumbs[i]):
				preview_thumbs[i].texture = tex

	if is_instance_valid(vp):
		vp.queue_free()
	_generating_thumbs = false
	apply_cached_thumbnails()
	if _formula_thumb_dirty:
		_refresh_formula_thumbnail()

func _refresh_formula_thumbnail() -> void:
	if not is_inside_tree():
		return
	_formula_thumb_dirty = true
	if _refreshing_formula_thumb or _generating_thumbs:
		return
	_refreshing_formula_thumb = true
	var vp := SubViewport.new()
	vp.size = Vector2i(256, 144)
	vp.own_world_3d = true
	vp.transparent_bg = true
	vp.msaa_3d = Viewport.MSAA_2X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)

	var root3d := Node3D.new()
	vp.add_child(root3d)
	setup_studio_lighting(root3d)

	var cam := Camera3D.new()
	cam.fov = 28.0
	root3d.add_child(cam)
	cam.look_at_from_position(Vector3(2.25, 1.02, 2.55), Vector3(0.0, 0.34, 0.04), Vector3.UP)
	cam.current = true

	var holder := Node3D.new()
	root3d.add_child(holder)

	while _formula_thumb_dirty and is_inside_tree():
		_formula_thumb_dirty = false
		for child in holder.get_children():
			holder.remove_child(child)
			child.queue_free()
		var idx := RaceSettings.FORMULA_CAR_INDEX
		holder.add_child(Vehicle.build_showcase_car(idx, str(idx + 1), selected_livery))
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		if not is_inside_tree():
			break
		var img := vp.get_texture().get_image()
		if img != null and not img.is_empty():
			var tex := ImageTexture.create_from_image(img)
			_thumb_cache[idx] = tex
			if idx < preview_thumbs.size() and is_instance_valid(preview_thumbs[idx]):
				preview_thumbs[idx].texture = tex

	if is_instance_valid(vp):
		vp.queue_free()
	_refreshing_formula_thumb = false
