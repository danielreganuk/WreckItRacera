extends Node3D

# Title menu: live 3D background race framed by sleek motorsport glass panels.
# Left: title, track card, car card, difficulty, laps, and primary actions.
# Right: tabbed panel switching between RACE SETUP (mode, AI grid, fuel, power-ups, events)
# and GRAPHICS (live quality presets, FPS overlay, speed lines, camera shake).

const DIFFICULTY_NAMES := ["EASY", "MEDIUM", "HARD"]

var start_button: Button
var select_track_button: Button
var track_swatch: Panel
var track_mini_map: TrackSelect.TrackMapPreview
var track_name_label: Label
var track_theme_label: Label
var track_select: TrackSelect
var _bg_track_index: int = -1
var select_car_button: Button
var car_swatch: Panel
var car_name_label: Label
var car_sub_label: Label
var car_select: CarSelect
var menu_layer_root: Control
var track_blurb: Label
var content: Control
var world: Node3D
var best_badge: PanelContainer
var best_time: Label
var fps_badge: PanelContainer
var fps_label: Label
var lap_buttons: Dictionary = {}   # lap count -> Button
var mode_blurb: Label
var mode_buttons: Dictionary = {}
var ai_count_label: Label
var ai_minus_button: Button
var ai_plus_button: Button
var ai_preset_buttons: Dictionary = {}
var arcade_only_blocks: Array[Control] = []
var arcade_only_buttons: Array[Button] = []
var arcade_note: Label
var powerup_control_items: Array[Control] = []

# Right-panel tabs & graphics controls
var tab_setup_btn: Button
var tab_graphics_btn: Button
var setup_tab_box: VBoxContainer
var graphics_tab_box: VBoxContainer
var quality_hint_label: Label
var quality_buttons: Array[Button] = []

func _ready() -> void:
	GraphicsSettings.ensure_loaded()
	RaceSettings.back_scene = RaceSettings.MENU_SCENE
	build_background()
	build_ui()
	start_button.grab_focus()

func _process(_delta: float) -> void:
	if fps_badge != null:
		fps_badge.visible = GraphicsSettings.show_fps
		if fps_badge.visible:
			fps_label.text = "%d FPS" % Engine.get_frames_per_second()

# The real track with AI cars lapping live behind the menu
func build_background() -> void:
	if world != null:
		world.queue_free()
	_bg_track_index = RaceSettings.track
	world = load(RaceSettings.track_scene()).instantiate()
	world.set_script(null)   # scenery only: no race, lights or HUD
	add_child(world)
	_apply_graphics_to_background()

	var rival: Vehicle = world.get_node("AIVehicle")
	var car: Vehicle = world.get_node("Vehicle")
	car.ai_controlled = true
	if car.waypoints.is_empty():
		car.waypoints = rival.waypoints
	car.ai_max_throttle = 0.86
	car.use_car(RaceSettings.car, RaceSettings.formula_livery)
	car.ai_aim_error = 0.7
	if RaceSettings.is_f1_track() or RaceSettings.car == RaceSettings.FORMULA_CAR_INDEX:
		var rival_livery: int = (RaceSettings.formula_livery + 1) % RaceSettings.FORMULA_LIVERIES.size()
		rival.use_car(RaceSettings.FORMULA_CAR_INDEX, rival_livery)
	rival.ai_max_throttle = 0.82
	for vehicle in [car, rival]:
		for sound in ["EngineSound", "ScreechSound", "ImpactSound"]:
			(vehicle.get_node("Container/" + sound) as AudioStreamPlayer3D).max_db = -22.0

func _apply_graphics_to_background() -> void:
	if world == null:
		return
	var track_node := world.get_node_or_null("Track")
	if track_node is ThemedCircuit:
		var tc := track_node as ThemedCircuit
		GraphicsSettings.apply_to_scene(world, tc.theme_cfg.get("env", {}), tc.theme_id)
	else:
		GraphicsSettings.apply_to_scene(world)

func build_ui() -> void:
	var ui := CanvasLayer.new()
	add_child(ui)

	menu_layer_root = Control.new()
	menu_layer_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.add_child(menu_layer_root)

	# Sleek asymmetric dark vignette on the left so text reads effortlessly while letting the live race shine
	var shade := TextureRect.new()
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.50, 0.82, 1.0])
	gradient.colors = PackedColorArray([
		Color(0.02, 0.03, 0.065, 0.92),
		Color(0.02, 0.03, 0.065, 0.72),
		Color(0.02, 0.03, 0.065, 0.20),
		Color(0.02, 0.03, 0.065, 0.0),
	])
	var shade_texture := GradientTexture2D.new()
	shade_texture.gradient = gradient
	shade_texture.fill_from = Vector2(0, 0)
	shade_texture.fill_to = Vector2(1, 0)
	shade.texture = shade_texture
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.anchor_right = 0.56
	shade.anchor_bottom = 1.0
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu_layer_root.add_child(shade)

	# Subtle bottom cinema vignette for the controls strip
	var bot_shade := TextureRect.new()
	var bgrad := Gradient.new()
	bgrad.offsets = PackedFloat32Array([0.0, 1.0])
	bgrad.colors = PackedColorArray([Color(0.02, 0.03, 0.06, 0.0), Color(0.02, 0.03, 0.06, 0.52)])
	var btex := GradientTexture2D.new()
	btex.gradient = bgrad
	btex.fill_from = Vector2(0, 0)
	btex.fill_to = Vector2(0, 1)
	bot_shade.texture = btex
	bot_shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bot_shade.stretch_mode = TextureRect.STRETCH_SCALE
	bot_shade.anchor_top = 0.78
	bot_shade.anchor_right = 1.0
	bot_shade.anchor_bottom = 1.0
	bot_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu_layer_root.add_child(bot_shade)

	var margin := MarginContainer.new()
	margin.anchor_bottom = 1.0
	margin.add_theme_constant_override("margin_left", 48)
	margin.add_theme_constant_override("margin_top", 22)
	margin.add_theme_constant_override("margin_bottom", 20)
	menu_layer_root.add_child(margin)
	content = margin

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	margin.add_child(column)

	# Hero Title Block
	var eyebrow_row := HBoxContainer.new()
	eyebrow_row.add_theme_constant_override("separation", 8)
	eyebrow_row.add_child(UIStyle.pill_badge("CHAMPIONSHIP", UIStyle.YELLOW, UIStyle.INK, 11))
	var tag_font := FontVariation.new()
	tag_font.base_font = UIStyle.body_font()
	tag_font.spacing_glyph = 3
	var tag := UIStyle.label("RALLY  ·  F1  ·  ARCADE", 13, false, Color(0.84, 0.88, 0.96))
	tag.add_theme_font_override("font", tag_font)
	tag.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	eyebrow_row.add_child(tag)
	column.add_child(eyebrow_row)
	column.add_child(spacer(2))

	var title := VBoxContainer.new()
	title.add_theme_constant_override("separation", -22)
	title.add_child(title_line("WRECK IT", Color.WHITE))
	title.add_child(title_line("RACERS", UIStyle.YELLOW))
	column.add_child(title)
	column.add_child(spacer(6))
	column.add_child(UIStyle.stripes(456, 4, 3))
	column.add_child(spacer(14))

	# Track selector card
	column.add_child(section_label("CIRCUIT"))
	select_track_button = build_track_button()
	select_track_button.pressed.connect(open_track_select)
	column.add_child(select_track_button)
	update_track_button()
	track_blurb = UIStyle.label(blurb_for(RaceSettings.track), 12, false, UIStyle.MUTED)
	track_blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	track_blurb.custom_minimum_size.x = 456
	column.add_child(spacer(4))
	column.add_child(track_blurb)
	column.add_child(spacer(10))

	# Car selector card
	column.add_child(section_label("VEHICLE"))
	select_car_button = build_car_button()
	select_car_button.pressed.connect(open_car_select)
	column.add_child(select_car_button)
	update_car_button()
	column.add_child(spacer(10))

	# Difficulty
	column.add_child(section_label("DIFFICULTY"))
	var difficulty_row := segment_row()
	column.add_child(difficulty_row)
	var difficulty_group := ButtonGroup.new()
	for i in DIFFICULTY_NAMES.size():
		var button := segment_button(DIFFICULTY_NAMES[i], 146, difficulty_group)
		button.button_pressed = i == RaceSettings.difficulty
		button.pressed.connect(func(): RaceSettings.difficulty = i as RaceSettings.Difficulty)
		difficulty_row.add_child(button)
	column.add_child(spacer(8))

	# Laps
	column.add_child(section_label("LAPS"))
	var lap_row := segment_row()
	column.add_child(lap_row)
	var lap_group := ButtonGroup.new()
	for laps in RaceSettings.LAP_CHOICES:
		var button := segment_button(str(laps), 108, lap_group)
		button.button_pressed = laps == RaceSettings.laps
		button.pressed.connect(func(): RaceSettings.laps = laps)
		button.add_theme_stylebox_override("disabled", UIStyle.box(Color(1, 1, 1, 0.03), 8, 8, Color(1, 1, 1, 0.08), 1))
		button.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.25))
		lap_row.add_child(button)
		lap_buttons[laps] = button
	update_lap_buttons()
	column.add_child(spacer(14))

	# Primary Actions
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	column.add_child(actions)
	start_button = Button.new()
	start_button.text = "START RACE"
	start_button.custom_minimum_size = Vector2(226, 52)
	UIStyle.style_button(start_button, true, 24)
	start_button.pressed.connect(func(): get_tree().change_scene_to_file(RaceSettings.track_scene()))
	actions.add_child(start_button)
	var builder_button := Button.new()
	builder_button.text = "BUILDER"
	builder_button.custom_minimum_size = Vector2(134, 52)
	UIStyle.style_button(builder_button, false, 18)
	builder_button.pressed.connect(func(): get_tree().change_scene_to_file(RaceSettings.BUILDER_SCENE))
	actions.add_child(builder_button)
	var quit_button := Button.new()
	quit_button.text = "QUIT"
	quit_button.custom_minimum_size = Vector2(80, 52)
	UIStyle.style_button(quit_button, false, 18)
	quit_button.pressed.connect(func(): get_tree().quit())
	actions.add_child(quit_button)

	build_right_panel(menu_layer_root)

	# Top-right telemetry strip: FPS pill + Session Best Lap badge
	var top_right := HBoxContainer.new()
	top_right.add_theme_constant_override("separation", 10)
	top_right.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	top_right.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	top_right.offset_right = -28
	top_right.offset_top = 20
	menu_layer_root.add_child(top_right)

	fps_badge = PanelContainer.new()
	fps_badge.add_theme_stylebox_override("panel", UIStyle.glass_panel(10, 10, Color(0.20, 0.86, 1.0, 0.35), 1, 10))
	fps_badge.visible = GraphicsSettings.show_fps
	fps_badge.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	top_right.add_child(fps_badge)
	fps_label = UIStyle.label("60 FPS", 15, true, UIStyle.CYAN)
	fps_badge.add_child(fps_label)

	best_badge = PanelContainer.new()
	best_badge.add_theme_stylebox_override("panel", UIStyle.glass_panel(12, 12, Color(1.0, 0.78, 0.15, 0.32), 1, 12))
	top_right.add_child(best_badge)
	var best := VBoxContainer.new()
	best.add_theme_constant_override("separation", 0)
	best.add_child(UIStyle.label("SESSION BEST LAP", 11, false, UIStyle.MUTED))
	best_time = UIStyle.label("", 26, true, UIStyle.YELLOW)
	best.add_child(best_time)
	best_badge.add_child(best)
	update_best_badge()

	# Bottom-right sleek controls keycap bar
	var controls_panel := PanelContainer.new()
	controls_panel.add_theme_stylebox_override("panel", UIStyle.glass_panel(10, 8, UIStyle.BORDER_GLASS, 1, 10))
	controls_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	controls_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	controls_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	controls_panel.offset_right = -28
	controls_panel.offset_bottom = -20
	menu_layer_root.add_child(controls_panel)
	var controls := HBoxContainer.new()
	controls.add_theme_constant_override("separation", 18)
	controls_panel.add_child(controls)
	for pair in [["WASD / ARROWS", "DRIVE"], ["E", "POWER-UP"], ["Q", "SWITCH"], ["ESC", "MENU"]]:
		var item := HBoxContainer.new()
		item.add_theme_constant_override("separation", 6)
		var key := PanelContainer.new()
		var ksb := UIStyle.box(Color(1, 1, 1, 0.10), 5, 4, Color(1, 1, 1, 0.25), 1)
		ksb.content_margin_left = 7
		ksb.content_margin_right = 7
		key.add_theme_stylebox_override("panel", ksb)
		key.add_child(UIStyle.label(pair[0], 11, true))
		item.add_child(key)
		item.add_child(UIStyle.label(pair[1], 11, false, UIStyle.MUTED))
		controls.add_child(item)
		if pair[0] == "E" or pair[0] == "Q":
			powerup_control_items.append(item)
	update_mode_ui()

	# Full-screen overlays
	track_select = TrackSelect.new()
	track_select.track_chosen.connect(set_track)
	track_select.closed.connect(close_track_select)
	ui.add_child(track_select)

	car_select = CarSelect.new()
	car_select.car_chosen.connect(set_car)
	car_select.livery_chosen.connect(set_formula_livery)
	car_select.closed.connect(close_car_select)
	ui.add_child(car_select)

	# Smooth entrance choreography
	margin.modulate.a = 0.0
	margin.position.x = -32.0
	var tween := create_tween().set_parallel()
	tween.tween_property(margin, "modulate:a", 1.0, 0.45)
	tween.tween_property(margin, "position:x", 0.0, 0.45).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

# Right-hand frosted glass panel with RACE SETUP & GRAPHICS tabs
func build_right_panel(parent: Node) -> void:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(418, 496)
	panel.add_theme_stylebox_override("panel", UIStyle.glass_panel(16, 18, UIStyle.BORDER_GLASS, 1, 18))
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.offset_right = -28
	panel.offset_top = -12
	parent.add_child(panel)

	var root_col := VBoxContainer.new()
	root_col.add_theme_constant_override("separation", 0)
	panel.add_child(root_col)

	# Tab switcher bar
	var tab_row := HBoxContainer.new()
	tab_row.add_theme_constant_override("separation", 6)
	root_col.add_child(tab_row)
	var tab_group := ButtonGroup.new()
	tab_setup_btn = segment_button("RACE SETUP", 188, tab_group)
	tab_setup_btn.custom_minimum_size.y = 38
	tab_setup_btn.button_pressed = true
	tab_setup_btn.pressed.connect(func(): _show_right_tab(0))
	tab_row.add_child(tab_setup_btn)
	tab_graphics_btn = segment_button("GRAPHICS", 188, tab_group)
	tab_graphics_btn.custom_minimum_size.y = 38
	tab_graphics_btn.pressed.connect(func(): _show_right_tab(1))
	tab_row.add_child(tab_graphics_btn)

	root_col.add_child(spacer(10))
	root_col.add_child(UIStyle.stripes(382, 3, 2))
	root_col.add_child(spacer(10))

	# --- TAB 0: RACE SETUP ---
	setup_tab_box = VBoxContainer.new()
	setup_tab_box.add_theme_constant_override("separation", 0)
	root_col.add_child(setup_tab_box)

	setup_tab_box.add_child(section_label("GAME MODE"))
	var mode_row := segment_row()
	setup_tab_box.add_child(mode_row)
	var mode_group := ButtonGroup.new()
	for pair in [[RaceSettings.Mode.ARCADE, "ARCADE MODE"], [RaceSettings.Mode.RACE, "RACE MODE"]]:
		var btn := segment_button(pair[1], 187, mode_group)
		btn.add_theme_font_size_override("font_size", 15)
		btn.button_pressed = RaceSettings.mode == pair[0]
		btn.pressed.connect(set_mode.bind(pair[0]))
		mode_row.add_child(btn)
		mode_buttons[pair[0]] = btn
	setup_tab_box.add_child(spacer(4))
	mode_blurb = UIStyle.label("", 12, false, UIStyle.MUTED)
	mode_blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mode_blurb.custom_minimum_size.x = 382
	setup_tab_box.add_child(mode_blurb)
	setup_tab_box.add_child(spacer(10))

	setup_tab_box.add_child(section_label("AI OPPONENTS"))
	var ai_row := HBoxContainer.new()
	ai_row.add_theme_constant_override("separation", 5)
	setup_tab_box.add_child(ai_row)

	ai_minus_button = make_stepper_button("−")
	ai_minus_button.pressed.connect(func(): set_ai_count(RaceSettings.ai_count - 1))
	ai_row.add_child(ai_minus_button)

	var ai_readout := PanelContainer.new()
	ai_readout.custom_minimum_size = Vector2(124, 38)
	ai_readout.add_theme_stylebox_override("panel", UIStyle.box(Color(1, 1, 1, 0.07), 8, 4, UIStyle.YELLOW, 1))
	ai_row.add_child(ai_readout)
	ai_count_label = UIStyle.label("", 15, true, UIStyle.YELLOW)
	ai_count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ai_count_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ai_readout.add_child(ai_count_label)

	ai_plus_button = make_stepper_button("+")
	ai_plus_button.pressed.connect(func(): set_ai_count(RaceSettings.ai_count + 1))
	ai_row.add_child(ai_plus_button)

	var ai_gap := Control.new()
	ai_gap.custom_minimum_size.x = 4
	ai_row.add_child(ai_gap)

	for preset in [0, 1, 5, 11]:
		var btn := Button.new()
		btn.text = str(preset)
		btn.custom_minimum_size = Vector2(36, 38)
		btn.toggle_mode = true
		UIStyle.style_segment(btn)
		btn.add_theme_font_size_override("font_size", 14)
		btn.pressed.connect(set_ai_count.bind(preset))
		ai_row.add_child(btn)
		ai_preset_buttons[preset] = btn
	update_ai_controls()
	setup_tab_box.add_child(spacer(10))

	setup_tab_box.add_child(section_label("FUEL & PIT STOPS"))
	setup_tab_box.add_child(on_off_row(RaceSettings.fuel, func(on: bool): RaceSettings.fuel = on))
	setup_tab_box.add_child(spacer(3))
	setup_tab_box.add_child(UIStyle.label("Pit lane where available, fuel cans elsewhere.", 12, false, UIStyle.MUTED))
	setup_tab_box.add_child(spacer(10))

	var pu_block := VBoxContainer.new()
	pu_block.add_theme_constant_override("separation", 0)
	pu_block.add_child(section_label("POWER-UPS & SLOT MACHINE"))
	var pu_row := on_off_row(RaceSettings.power_ups, func(on: bool): RaceSettings.power_ups = on)
	for child in pu_row.get_children():
		if child is Button:
			_style_disabled_segment(child as Button)
			arcade_only_buttons.append(child as Button)
	pu_block.add_child(pu_row)
	setup_tab_box.add_child(pu_block)
	arcade_only_blocks.append(pu_block)
	setup_tab_box.add_child(spacer(10))

	var ev_block := VBoxContainer.new()
	ev_block.add_theme_constant_override("separation", 0)
	ev_block.add_child(section_label("RANDOM EVENTS"))
	var events_row := segment_row()
	events_row.add_theme_constant_override("separation", 5)
	ev_block.add_child(events_row)
	var events_group := ButtonGroup.new()
	for i in RaceSettings.EVENT_RATES.size():
		var button := segment_button(RaceSettings.EVENT_RATES[i]["name"], 72, events_group)
		button.add_theme_font_size_override("font_size", 13)
		button.button_pressed = i == RaceSettings.event_rate
		button.pressed.connect(func(): RaceSettings.event_rate = i)
		_style_disabled_segment(button)
		events_row.add_child(button)
		arcade_only_buttons.append(button)
	setup_tab_box.add_child(ev_block)
	arcade_only_blocks.append(ev_block)

	setup_tab_box.add_child(spacer(6))
	arcade_note = UIStyle.label("Power-ups & random events are off in Race Mode.", 12, true, UIStyle.SKY)
	setup_tab_box.add_child(arcade_note)

	# --- TAB 1: GRAPHICS & PERFORMANCE ---
	graphics_tab_box = VBoxContainer.new()
	graphics_tab_box.add_theme_constant_override("separation", 0)
	graphics_tab_box.visible = false
	root_col.add_child(graphics_tab_box)

	graphics_tab_box.add_child(section_label("QUALITY PRESET  (LIVE PREVIEW)"))
	var q_row := segment_row()
	q_row.add_theme_constant_override("separation", 6)
	graphics_tab_box.add_child(q_row)
	var q_group := ButtonGroup.new()
	quality_buttons.clear()
	for i in GraphicsSettings.QUALITY_NAMES.size():
		var btn := segment_button(GraphicsSettings.QUALITY_NAMES[i], 91, q_group)
		btn.add_theme_font_size_override("font_size", 14)
		btn.button_pressed = int(GraphicsSettings.quality) == i
		btn.pressed.connect(_on_quality_selected.bind(i))
		q_row.add_child(btn)
		quality_buttons.append(btn)
	graphics_tab_box.add_child(spacer(5))
	quality_hint_label = UIStyle.label(GraphicsSettings.QUALITY_HINTS[int(GraphicsSettings.quality)], 12, false, UIStyle.CYAN)
	quality_hint_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	quality_hint_label.custom_minimum_size.x = 382
	graphics_tab_box.add_child(quality_hint_label)
	graphics_tab_box.add_child(spacer(10))

	graphics_tab_box.add_child(section_label("RENDER SCALE  (UPSCALING / SSAA)"))
	var rs_row := segment_row()
	rs_row.add_theme_constant_override("separation", 6)
	graphics_tab_box.add_child(rs_row)
	var rs_group := ButtonGroup.new()
	var cur_rs_idx: int = GraphicsSettings.render_scale_index()
	for i in GraphicsSettings.RENDER_SCALE_NAMES.size():
		var btn := segment_button(GraphicsSettings.RENDER_SCALE_NAMES[i], 91, rs_group)
		btn.add_theme_font_size_override("font_size", 13)
		btn.button_pressed = cur_rs_idx == i
		btn.pressed.connect(_on_render_scale_selected.bind(i))
		rs_row.add_child(btn)
	graphics_tab_box.add_child(spacer(10))

	graphics_tab_box.add_child(section_label("FPS COUNTER OVERLAY"))
	graphics_tab_box.add_child(on_off_row(GraphicsSettings.show_fps, func(on: bool):
		GraphicsSettings.set_show_fps(on)))
	graphics_tab_box.add_child(spacer(9))

	graphics_tab_box.add_child(section_label("HIGH-SPEED LINES EFFECT"))
	graphics_tab_box.add_child(on_off_row(GraphicsSettings.speed_lines, func(on: bool):
		GraphicsSettings.set_speed_lines(on)))
	graphics_tab_box.add_child(spacer(9))

	graphics_tab_box.add_child(section_label("CAMERA IMPACT SHAKE"))
	graphics_tab_box.add_child(on_off_row(GraphicsSettings.camera_shake, func(on: bool):
		GraphicsSettings.set_camera_shake(on)))
	graphics_tab_box.add_child(spacer(10))

	var info_box := PanelContainer.new()
	info_box.add_theme_stylebox_override("panel", UIStyle.box(Color(1, 1, 1, 0.04), 8, 9, Color(1, 1, 1, 0.10), 1))
	graphics_tab_box.add_child(info_box)
	var info_lbl := UIStyle.label("Volumetric skies, SSR reflections, 4K shadows, FSR2/SSAA scaling, biome weather & PBR shaders are active.", 11, false, UIStyle.MUTED)
	info_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info_lbl.custom_minimum_size.x = 360
	info_box.add_child(info_lbl)

	panel.modulate.a = 0.0
	create_tween().tween_property(panel, "modulate:a", 1.0, 0.45).set_delay(0.10)

func _show_right_tab(index: int) -> void:
	setup_tab_box.visible = index == 0
	graphics_tab_box.visible = index == 1
	tab_setup_btn.set_pressed_no_signal(index == 0)
	tab_graphics_btn.set_pressed_no_signal(index == 1)

func _on_quality_selected(index: int) -> void:
	GraphicsSettings.set_quality(index as GraphicsSettings.Quality)
	if quality_hint_label != null:
		quality_hint_label.text = GraphicsSettings.QUALITY_HINTS[index]
	_apply_graphics_to_background()

func _on_render_scale_selected(index: int) -> void:
	if index >= 0 and index < GraphicsSettings.RENDER_SCALES.size():
		GraphicsSettings.set_render_scale(GraphicsSettings.RENDER_SCALES[index])
		_apply_graphics_to_background()

func _style_disabled_segment(button: Button) -> void:
	button.add_theme_stylebox_override("disabled", UIStyle.box(Color(1, 1, 1, 0.03), 8, 8, Color(1, 1, 1, 0.08), 1))
	button.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.25))

func make_stepper_button(glyph: String) -> Button:
	var btn := Button.new()
	btn.text = glyph
	btn.custom_minimum_size = Vector2(38, 38)
	btn.add_theme_font_override("font", UIStyle.display_font())
	btn.add_theme_font_size_override("font_size", 20)
	btn.add_theme_stylebox_override("normal", UIStyle.box(Color(1, 1, 1, 0.08), 8, 4, Color(1, 1, 1, 0.22), 1))
	btn.add_theme_stylebox_override("hover", UIStyle.box(UIStyle.YELLOW, 8, 4))
	btn.add_theme_stylebox_override("pressed", UIStyle.box(UIStyle.YELLOW.darkened(0.15), 8, 4))
	btn.add_theme_stylebox_override("focus", UIStyle.box(Color(1, 1, 1, 0.08), 8, 4, Color.WHITE, 2))
	btn.add_theme_stylebox_override("disabled", UIStyle.box(Color(1, 1, 1, 0.03), 8, 4, Color(1, 1, 1, 0.08), 1))
	btn.add_theme_color_override("font_color", Color.WHITE)
	btn.add_theme_color_override("font_hover_color", UIStyle.INK)
	btn.add_theme_color_override("font_pressed_color", UIStyle.INK)
	btn.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.25))
	UIStyle.wire_button_fx(btn)
	return btn

func set_ai_count(count: int) -> void:
	RaceSettings.ai_count = clampi(count, RaceSettings.MIN_AI, RaceSettings.MAX_AI)
	update_ai_controls()

func update_ai_controls() -> void:
	if ai_count_label == null:
		return
	var n: int = RaceSettings.ai_count
	ai_count_label.text = "SOLO (0 AI)" if n == 0 else "%d AI · %d CARS" % [n, n + 1]
	ai_minus_button.disabled = n <= RaceSettings.MIN_AI
	ai_plus_button.disabled = n >= RaceSettings.MAX_AI
	for preset in ai_preset_buttons:
		(ai_preset_buttons[preset] as Button).set_pressed_no_signal(n == preset)

func set_mode(new_mode: RaceSettings.Mode) -> void:
	RaceSettings.mode = new_mode
	update_mode_ui()

func update_mode_ui() -> void:
	var arcade := RaceSettings.is_arcade()
	for m in mode_buttons:
		(mode_buttons[m] as Button).set_pressed_no_signal(RaceSettings.mode == m)
	if mode_blurb != null:
		mode_blurb.text = (
			"Arcade chaos: slot machine loadout, power-ups & wild random events."
			if arcade else
			"Serious racing: clean starts, sharper AI, no power-ups or random events."
		)
	for block in arcade_only_blocks:
		block.modulate.a = 1.0 if arcade else 0.42
	for btn in arcade_only_buttons:
		btn.disabled = not arcade
	if arcade_note != null:
		arcade_note.visible = not arcade
	for item in powerup_control_items:
		item.visible = arcade

func on_off_row(on: bool, changed: Callable) -> HBoxContainer:
	var row := segment_row()
	var group := ButtonGroup.new()
	for value in [true, false]:
		var button := segment_button("ON" if value else "OFF", 94, group)
		button.button_pressed = value == on
		button.pressed.connect(func(): changed.call(value))
		row.add_child(button)
	return row

func set_track(index: int) -> void:
	if index == RaceSettings.track:
		return
	RaceSettings.track = index
	track_blurb.text = blurb_for(index)
	update_track_button()
	update_best_badge()
	update_lap_buttons()
	if track_select == null or not track_select.visible:
		build_background()

func open_track_select() -> void:
	menu_layer_root.visible = false
	if world != null:
		world.process_mode = Node.PROCESS_MODE_DISABLED
	TrackMaterials.set_occlusion_enabled(false)
	track_select.open_panel(RaceSettings.track)

func close_track_select() -> void:
	menu_layer_root.visible = true
	if _bg_track_index != RaceSettings.track:
		build_background()
	elif world != null:
		world.process_mode = Node.PROCESS_MODE_INHERIT
	select_track_button.grab_focus()

func build_track_button() -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(456, 66)
	btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	btn.add_theme_stylebox_override("normal", UIStyle.box(Color(0.06, 0.08, 0.14, 0.78), 11, 0, Color(1, 1, 1, 0.20), 1, 10, Color(0, 0, 0, 0.36), Vector2(0, 4)))
	btn.add_theme_stylebox_override("hover", UIStyle.box(Color(0.10, 0.13, 0.22, 0.90), 11, 0, UIStyle.YELLOW, 2, 12, Color(1.0, 0.78, 0.15, 0.20), Vector2(0, 4)))
	btn.add_theme_stylebox_override("pressed", UIStyle.box(Color(0.08, 0.10, 0.16, 0.90), 11, 0, UIStyle.YELLOW, 2))
	btn.add_theme_stylebox_override("focus", UIStyle.box(Color(0.08, 0.11, 0.18, 0.85), 11, 0, Color.WHITE, 2))
	UIStyle.wire_button_fx(btn)

	var inner := MarginContainer.new()
	inner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	inner.add_theme_constant_override("margin_left", 9)
	inner.add_theme_constant_override("margin_right", 10)
	inner.add_theme_constant_override("margin_top", 6)
	inner.add_theme_constant_override("margin_bottom", 6)
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(inner)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_child(row)

	var map_box := PanelContainer.new()
	map_box.custom_minimum_size = Vector2(68, 50)
	map_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	map_box.add_theme_stylebox_override("panel", UIStyle.box(Color(0.03, 0.05, 0.09, 0.94), 7, 2, Color(1, 1, 1, 0.2), 1))
	map_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(map_box)

	track_mini_map = TrackSelect.TrackMapPreview.new()
	track_mini_map.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	track_mini_map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	track_mini_map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_box.add_child(track_mini_map)

	track_swatch = Panel.new()
	track_swatch.custom_minimum_size = Vector2(5, 42)
	track_swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	track_swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(track_swatch)

	var info_col := VBoxContainer.new()
	info_col.alignment = BoxContainer.ALIGNMENT_CENTER
	info_col.add_theme_constant_override("separation", -1)
	info_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(info_col)

	track_name_label = UIStyle.label("", 19, true, Color.WHITE)
	track_name_label.clip_text = true
	track_name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	track_name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_col.add_child(track_name_label)

	track_theme_label = UIStyle.label("", 12, false, UIStyle.MUTED)
	track_theme_label.clip_text = true
	track_theme_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	track_theme_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_col.add_child(track_theme_label)

	var pill := PanelContainer.new()
	var psb := UIStyle.box(UIStyle.YELLOW, 8, 7)
	psb.content_margin_left = 10
	psb.content_margin_right = 10
	pill.add_theme_stylebox_override("panel", psb)
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(pill)

	var pill_label := UIStyle.label("TRACKS  ›", 13, true, UIStyle.INK)
	pill_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.add_child(pill_label)

	return btn

func update_track_button() -> void:
	if track_name_label == null:
		return
	var info: Dictionary = RaceSettings.TRACKS[RaceSettings.track]
	var prev: Dictionary = TrackCatalog.preview_for(info)
	track_name_label.text = info["name"]
	var suffix := " · F1 GP" if bool(info.get("f1", false)) else (" · BRIDGE" if prev.get("has_bridges", false) else "")
	track_theme_label.text = "%s · %d M%s" % [str(prev.get("theme", "CIRCUIT")), int(prev.get("length_m", 0)), suffix]
	select_track_button.tooltip_text = "%s\n%s" % [track_name_label.text, track_theme_label.text]
	var accent: Color = prev.get("accent", UIStyle.YELLOW)
	track_swatch.add_theme_stylebox_override("panel", UIStyle.box(accent, 3, 0, Color(1, 1, 1, 0.35), 1))
	track_mini_map.set_preview(prev, false, true)

func blurb_for(index: int) -> String:
	if not RaceSettings.TRACKS[index].get("custom", false):
		return RaceSettings.TRACKS[index]["blurb"]
	var design: Dictionary = RaceSettings.custom_design()
	var length: float = TrackDesign.trace(design)["length"]
	return "%s: %d m of your own. Change it in the TRACK BUILDER." % [design["name"], int(round(length))]

func set_car(index: int) -> void:
	RaceSettings.car = index
	if world != null:
		var car := world.get_node_or_null("Vehicle") as Vehicle
		if car != null:
			car.use_car(index, RaceSettings.formula_livery)
	update_car_button()

func set_formula_livery(livery_index: int) -> void:
	RaceSettings.formula_livery = posmod(livery_index, RaceSettings.FORMULA_LIVERIES.size())
	if world != null and RaceSettings.car == RaceSettings.FORMULA_CAR_INDEX:
		var car := world.get_node_or_null("Vehicle") as Vehicle
		if car != null:
			car.set_formula_livery(RaceSettings.formula_livery)
	update_car_button()

func open_car_select() -> void:
	menu_layer_root.visible = false
	car_select.open_panel(RaceSettings.car)

func close_car_select() -> void:
	menu_layer_root.visible = true
	select_car_button.grab_focus()

func build_car_button() -> Button:
	var btn := Button.new()
	btn.custom_minimum_size = Vector2(456, 56)
	btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	btn.add_theme_stylebox_override("normal", UIStyle.box(Color(0.06, 0.08, 0.14, 0.78), 11, 0, Color(1, 1, 1, 0.20), 1, 10, Color(0, 0, 0, 0.36), Vector2(0, 4)))
	btn.add_theme_stylebox_override("hover", UIStyle.box(Color(0.10, 0.13, 0.22, 0.90), 11, 0, UIStyle.YELLOW, 2, 12, Color(1.0, 0.78, 0.15, 0.20), Vector2(0, 4)))
	btn.add_theme_stylebox_override("pressed", UIStyle.box(Color(0.08, 0.10, 0.16, 0.90), 11, 0, UIStyle.YELLOW, 2))
	btn.add_theme_stylebox_override("focus", UIStyle.box(Color(0.08, 0.11, 0.18, 0.85), 11, 0, Color.WHITE, 2))
	UIStyle.wire_button_fx(btn)

	var inner := MarginContainer.new()
	inner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	inner.add_theme_constant_override("margin_left", 12)
	inner.add_theme_constant_override("margin_right", 10)
	inner.add_theme_constant_override("margin_top", 6)
	inner.add_theme_constant_override("margin_bottom", 6)
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	btn.add_child(inner)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_child(row)

	car_swatch = Panel.new()
	car_swatch.custom_minimum_size = Vector2(10, 34)
	car_swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	car_swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(car_swatch)

	var info_col := VBoxContainer.new()
	info_col.alignment = BoxContainer.ALIGNMENT_CENTER
	info_col.add_theme_constant_override("separation", -1)
	info_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(info_col)

	car_name_label = UIStyle.label("", 19, true, Color.WHITE)
	car_name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_col.add_child(car_name_label)

	car_sub_label = UIStyle.label("", 12, false, UIStyle.MUTED)
	car_sub_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_col.add_child(car_sub_label)

	var pill := PanelContainer.new()
	var psb := UIStyle.box(UIStyle.YELLOW, 8, 7)
	psb.content_margin_left = 10
	psb.content_margin_right = 10
	pill.add_theme_stylebox_override("panel", psb)
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(pill)

	var pill_label := UIStyle.label("GARAGE  ›", 13, true, UIStyle.INK)
	pill_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pill.add_child(pill_label)

	return btn

func update_car_button() -> void:
	if car_name_label == null:
		return
	var info: Dictionary = RaceSettings.CARS[RaceSettings.car]
	car_name_label.text = info["name"]
	if RaceSettings.car == RaceSettings.FORMULA_CAR_INDEX:
		var livery: Dictionary = RaceSettings.formula_livery_info()
		car_sub_label.text = "F1 Livery · %s" % livery["name"]
		car_swatch.add_theme_stylebox_override("panel", UIStyle.box(livery["primary"], 5, 0, livery["accent"], 2))
	else:
		car_sub_label.text = info.get("subtitle", "")
		var paint: Color = info.get("color", UIStyle.YELLOW)
		car_swatch.add_theme_stylebox_override("panel", UIStyle.box(paint, 5, 0, Color(1, 1, 1, 0.35), 1))

func update_lap_buttons() -> void:
	var fixed: int = RaceSettings.TRACKS[RaceSettings.track].get("laps", 0)
	for laps in lap_buttons:
		var button: Button = lap_buttons[laps]
		button.disabled = fixed > 0 and laps != fixed
		button.set_pressed_no_signal(laps == fixed if fixed > 0 else laps == RaceSettings.laps)

func update_best_badge() -> void:
	var best_lap: float = RaceSettings.best_lap_for(RaceSettings.track_scene())
	best_badge.visible = best_lap > 0.0
	best_time.text = RaceSettings.format_time(best_lap)

func title_line(text: String, colour: Color) -> Label:
	var line := UIStyle.label(text, 64, true, colour)
	line.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.65))
	line.add_theme_constant_override("shadow_offset_x", 4)
	line.add_theme_constant_override("shadow_offset_y", 4)
	return line

func section_label(text: String) -> Label:
	var tag_font := FontVariation.new()
	tag_font.base_font = UIStyle.body_font()
	tag_font.spacing_glyph = 3
	var l := UIStyle.label(text, 12, false, Color(0.76, 0.80, 0.88))
	l.add_theme_font_override("font", tag_font)
	l.custom_minimum_size.y = 20
	return l

func segment_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	return row

func segment_button(text: String, width: float, group: ButtonGroup) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(width, 38)
	button.button_group = group
	UIStyle.style_segment(button)
	return button

func spacer(height: float) -> Control:
	var s := Control.new()
	s.custom_minimum_size.y = height
	return s
