extends Node3D

# Title menu. The chosen track runs live behind it with both rally cars lapping on their own, and the
# menu sits in a dark panel on the left: title, track, difficulty, lap count, car, race and quit. The
# race rules (power-ups, fuel and random events) are in a panel on the right. The CUSTOM track is the
# one laid out in the TRACK BUILDER (track-builder.gd).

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

func _ready() -> void:
	RaceSettings.back_scene = RaceSettings.MENU_SCENE
	build_background()
	build_ui()
	start_button.grab_focus()

# The real track with both cars driving it, followed by the race camera

func build_background() -> void:
	if world != null:
		world.queue_free()
	_bg_track_index = RaceSettings.track
	world = load(RaceSettings.track_scene()).instantiate()
	world.set_script(null)   # scenery only: no race, lights or HUD
	add_child(world)
	var rival: Vehicle = world.get_node("AIVehicle")
	var car: Vehicle = world.get_node("Vehicle")
	car.ai_controlled = true
	if car.waypoints.is_empty():   # (the GAUNTLET gives the player's car a route of its own)
		car.waypoints = rival.waypoints
	car.ai_max_throttle = 0.85
	car.use_car(RaceSettings.car, RaceSettings.formula_livery)
	car.ai_aim_error = 0.8
	if RaceSettings.is_f1_track() or RaceSettings.car == RaceSettings.FORMULA_CAR_INDEX:
		var rival_livery: int = (RaceSettings.formula_livery + 1) % RaceSettings.FORMULA_LIVERIES.size()
		rival.use_car(RaceSettings.FORMULA_CAR_INDEX, rival_livery)
	rival.ai_max_throttle = 0.8
	for vehicle in [car, rival]:
		for sound in ["EngineSound", "ScreechSound", "ImpactSound"]:
			(vehicle.get_node("Container/" + sound) as AudioStreamPlayer3D).max_db = -20.0

func build_ui() -> void:
	var ui := CanvasLayer.new()
	add_child(ui)

	menu_layer_root = Control.new()
	menu_layer_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.add_child(menu_layer_root)

	# Dark gradient on the left so the text reads over the track
	var shade := TextureRect.new()
	var gradient := Gradient.new()
	gradient.offsets = PackedFloat32Array([0.0, 0.55, 1.0])
	gradient.colors = PackedColorArray([Color(0.02, 0.03, 0.06, 0.94), Color(0.02, 0.03, 0.06, 0.78), Color(0.02, 0.03, 0.06, 0.0)])
	var shade_texture := GradientTexture2D.new()
	shade_texture.gradient = gradient
	shade_texture.fill_from = Vector2(0, 0)
	shade_texture.fill_to = Vector2(1, 0)
	shade.texture = shade_texture
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade.stretch_mode = TextureRect.STRETCH_SCALE
	shade.anchor_right = 0.68
	shade.anchor_bottom = 1.0
	menu_layer_root.add_child(shade)

	var margin := MarginContainer.new()
	margin.anchor_bottom = 1.0
	margin.add_theme_constant_override("margin_left", 64)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 14)
	menu_layer_root.add_child(margin)
	content = margin

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	margin.add_child(column)

	# Title block
	var tag_font := FontVariation.new()
	tag_font.base_font = UIStyle.body_font()
	tag_font.spacing_glyph = 4
	var tag := UIStyle.label("RALLY  ·  GRAPPLE  ·  WRECK", 14, false, UIStyle.YELLOW)
	tag.add_theme_font_override("font", tag_font)
	column.add_child(tag)
	var title := VBoxContainer.new()
	title.add_theme_constant_override("separation", -24)
	title.add_child(title_line("WRECK IT", Color.WHITE))
	title.add_child(title_line("RACERS", UIStyle.YELLOW))
	column.add_child(title)
	column.add_child(spacer(6))
	column.add_child(UIStyle.stripes(388, 5, 3))
	column.add_child(spacer(10))

	# Track: opens the full-screen track selector with live 3D preview & overhead track map
	column.add_child(section_label("TRACK"))
	select_track_button = build_track_button()
	select_track_button.pressed.connect(open_track_select)
	column.add_child(select_track_button)
	update_track_button()
	track_blurb = UIStyle.label(blurb_for(RaceSettings.track), 13, false, UIStyle.MUTED)
	track_blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	track_blurb.custom_minimum_size.x = 468
	column.add_child(spacer(4))
	column.add_child(track_blurb)
	column.add_child(spacer(8))

	# Difficulty
	column.add_child(section_label("DIFFICULTY"))
	var difficulty_row := segment_row()
	column.add_child(difficulty_row)
	var difficulty_group := ButtonGroup.new()
	for i in DIFFICULTY_NAMES.size():
		var button := segment_button(DIFFICULTY_NAMES[i], 124, difficulty_group)
		button.button_pressed = i == RaceSettings.difficulty
		button.pressed.connect(func(): RaceSettings.difficulty = i as RaceSettings.Difficulty)
		difficulty_row.add_child(button)
	column.add_child(spacer(6))

	# Laps
	column.add_child(section_label("LAPS"))
	var lap_row := segment_row()
	column.add_child(lap_row)
	var lap_group := ButtonGroup.new()
	for laps in RaceSettings.LAP_CHOICES:
		var button := segment_button(str(laps), 88, lap_group)
		button.button_pressed = laps == RaceSettings.laps
		button.pressed.connect(func(): RaceSettings.laps = laps)
		button.add_theme_stylebox_override("disabled", UIStyle.box(Color(1, 1, 1, 0.03), 8, 10, Color(1, 1, 1, 0.08), 2))
		button.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.25))
		lap_row.add_child(button)
		lap_buttons[laps] = button
	update_lap_buttons()
	column.add_child(spacer(6))

	# Car: opens the full-screen 3D showroom with arrow browsing and clickable previews
	column.add_child(section_label("CAR"))
	select_car_button = build_car_button()
	select_car_button.pressed.connect(open_car_select)
	column.add_child(select_car_button)
	update_car_button()
	column.add_child(spacer(10))

	# Actions: race, with quit alongside
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	column.add_child(actions)
	start_button = Button.new()
	start_button.text = "START RACE"
	start_button.custom_minimum_size = Vector2(260, 54)
	UIStyle.style_button(start_button, true, 26)
	start_button.pressed.connect(func(): get_tree().change_scene_to_file(RaceSettings.track_scene()))
	actions.add_child(start_button)
	var builder_button := Button.new()
	builder_button.text = "TRACK BUILDER"
	builder_button.custom_minimum_size = Vector2(180, 54)
	UIStyle.style_button(builder_button, false, 19)
	builder_button.pressed.connect(func(): get_tree().change_scene_to_file(RaceSettings.BUILDER_SCENE))
	actions.add_child(builder_button)
	var quit_button := Button.new()
	quit_button.text = "QUIT"
	quit_button.custom_minimum_size = Vector2(92, 54)
	UIStyle.style_button(quit_button, false, 19)
	quit_button.pressed.connect(func(): get_tree().quit())
	actions.add_child(quit_button)

	build_rules(menu_layer_root)

	# Session best lap on the chosen track, as a badge in the top right
	best_badge = PanelContainer.new()
	best_badge.add_theme_stylebox_override("panel", UIStyle.box(UIStyle.PANEL, 12, 14))
	best_badge.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	best_badge.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	best_badge.offset_right = -32
	best_badge.offset_top = 32
	menu_layer_root.add_child(best_badge)
	var best := VBoxContainer.new()
	best.add_theme_constant_override("separation", 0)
	best.add_child(UIStyle.label("SESSION BEST LAP", 13, false, UIStyle.MUTED))
	best_time = UIStyle.label("", 30, true, UIStyle.YELLOW)
	best.add_child(best_time)
	best_badge.add_child(best)
	update_best_badge()

	# Controls, in a panel in the bottom right
	var controls_panel := PanelContainer.new()
	controls_panel.add_theme_stylebox_override("panel", UIStyle.box(UIStyle.PANEL, 12, 10))
	controls_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	controls_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	controls_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	controls_panel.offset_right = -32
	controls_panel.offset_bottom = -24
	menu_layer_root.add_child(controls_panel)
	var controls := HBoxContainer.new()
	controls.add_theme_constant_override("separation", 26)
	controls_panel.add_child(controls)
	for pair in [["WASD / ARROWS", "DRIVE"], ["E", "POWER-UP"], ["Q", "SWITCH"], ["ESC", "MENU"]]:
		var item := HBoxContainer.new()
		item.add_theme_constant_override("separation", 8)
		var key := PanelContainer.new()
		key.add_theme_stylebox_override("panel", UIStyle.box(Color(1, 1, 1, 0.1), 6, 6, Color(1, 1, 1, 0.25), 1))
		key.add_child(UIStyle.label(pair[0], 13, true))
		item.add_child(key)
		item.add_child(UIStyle.label(pair[1], 13, false, UIStyle.MUTED))
		controls.add_child(item)
		if pair[0] == "E" or pair[0] == "Q":
			powerup_control_items.append(item)
	update_mode_ui()

	# Track selector overlay (opened by clicking SELECT TRACK)
	track_select = TrackSelect.new()
	track_select.track_chosen.connect(set_track)
	track_select.closed.connect(close_track_select)
	ui.add_child(track_select)

	# Car showroom overlay (opened by clicking SELECT CAR)
	car_select = CarSelect.new()
	car_select.car_chosen.connect(set_car)
	car_select.livery_chosen.connect(set_formula_livery)
	car_select.closed.connect(close_car_select)
	ui.add_child(car_select)

	# Slide and fade in
	margin.modulate.a = 0.0
	margin.position.x = -40.0
	var tween := create_tween().set_parallel()
	tween.tween_property(margin, "modulate:a", 1.0, 0.6)
	tween.tween_property(margin, "position:x", 0.0, 0.6).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

# Game mode & race rules, in a panel on the right: choose ARCADE MODE (slot machine, power-ups &
# random events) or RACE MODE (pure serious racing), plus fuel & rule toggles.
func build_rules(parent: Node) -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIStyle.box(UIStyle.PANEL, 12, 18))
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	panel.offset_right = -32
	parent.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	panel.add_child(column)

	column.add_child(UIStyle.label("GAME MODE", 26, true, UIStyle.YELLOW))
	column.add_child(spacer(6))
	var mode_row := segment_row()
	column.add_child(mode_row)
	var mode_group := ButtonGroup.new()
	for pair in [[RaceSettings.Mode.ARCADE, "ARCADE MODE"], [RaceSettings.Mode.RACE, "RACE MODE"]]:
		var btn := segment_button(pair[1], 198, mode_group)
		btn.add_theme_font_size_override("font_size", 17)
		btn.button_pressed = RaceSettings.mode == pair[0]
		btn.pressed.connect(set_mode.bind(pair[0]))
		mode_row.add_child(btn)
		mode_buttons[pair[0]] = btn
	column.add_child(spacer(6))
	mode_blurb = UIStyle.label("", 13, false, UIStyle.MUTED)
	mode_blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	mode_blurb.custom_minimum_size.x = 404
	column.add_child(mode_blurb)
	column.add_child(spacer(8))
	column.add_child(UIStyle.stripes(404, 3, 2))
	column.add_child(spacer(8))

	column.add_child(section_label("AI OPPONENTS"))
	var ai_row := HBoxContainer.new()
	ai_row.add_theme_constant_override("separation", 6)
	column.add_child(ai_row)

	ai_minus_button = make_stepper_button("−")
	ai_minus_button.pressed.connect(func(): set_ai_count(RaceSettings.ai_count - 1))
	ai_row.add_child(ai_minus_button)

	var ai_readout := PanelContainer.new()
	ai_readout.custom_minimum_size = Vector2(126, 40)
	ai_readout.add_theme_stylebox_override("panel", UIStyle.box(Color(1, 1, 1, 0.08), 8, 4, UIStyle.YELLOW, 2))
	ai_row.add_child(ai_readout)
	ai_count_label = UIStyle.label("", 16, true, UIStyle.YELLOW)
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
		btn.custom_minimum_size = Vector2(39, 40)
		btn.toggle_mode = true
		btn.add_theme_font_override("font", UIStyle.display_font())
		btn.add_theme_font_size_override("font_size", 16)
		btn.add_theme_stylebox_override("normal", UIStyle.box(Color(1, 1, 1, 0.06), 8, 4, Color(1, 1, 1, 0.18), 2))
		btn.add_theme_stylebox_override("hover", UIStyle.box(Color(1, 1, 1, 0.14), 8, 4, Color(1, 1, 1, 0.35), 2))
		btn.add_theme_stylebox_override("pressed", UIStyle.box(UIStyle.YELLOW, 8, 4))
		btn.add_theme_stylebox_override("focus", UIStyle.box(Color(1, 1, 1, 0.06), 8, 4, Color.WHITE, 3))
		btn.add_theme_color_override("font_color", Color.WHITE)
		btn.add_theme_color_override("font_hover_color", Color.WHITE)
		btn.add_theme_color_override("font_pressed_color", UIStyle.INK)
		btn.pressed.connect(set_ai_count.bind(preset))
		ai_row.add_child(btn)
		ai_preset_buttons[preset] = btn
	update_ai_controls()
	column.add_child(spacer(8))

	column.add_child(section_label("FUEL & PIT STOPS"))
	column.add_child(on_off_row(RaceSettings.fuel, func(on: bool): RaceSettings.fuel = on))
	column.add_child(spacer(4))
	column.add_child(UIStyle.label("Pit lane where a track has one, fuel cans elsewhere.", 13, false, UIStyle.MUTED))
	column.add_child(spacer(10))

	var pu_block := VBoxContainer.new()
	pu_block.add_theme_constant_override("separation", 0)
	pu_block.add_child(section_label("POWER-UPS & SLOT MACHINE"))
	var pu_row := on_off_row(RaceSettings.power_ups, func(on: bool): RaceSettings.power_ups = on)
	for child in pu_row.get_children():
		if child is Button:
			_style_disabled_segment(child as Button)
			arcade_only_buttons.append(child as Button)
	pu_block.add_child(pu_row)
	column.add_child(pu_block)
	arcade_only_blocks.append(pu_block)
	column.add_child(spacer(10))

	var ev_block := VBoxContainer.new()
	ev_block.add_theme_constant_override("separation", 0)
	ev_block.add_child(section_label("RANDOM EVENTS"))
	var events_row := segment_row()
	ev_block.add_child(events_row)
	var events_group := ButtonGroup.new()
	for i in RaceSettings.EVENT_RATES.size():
		var button := segment_button(RaceSettings.EVENT_RATES[i]["name"], 74, events_group)
		button.add_theme_font_size_override("font_size", 15)
		button.button_pressed = i == RaceSettings.event_rate
		button.pressed.connect(func(): RaceSettings.event_rate = i)
		_style_disabled_segment(button)
		events_row.add_child(button)
		arcade_only_buttons.append(button)
	column.add_child(ev_block)
	arcade_only_blocks.append(ev_block)

	column.add_child(spacer(6))
	arcade_note = UIStyle.label("Power-ups, slot machine & events are disabled in Race Mode.", 12, true, UIStyle.SKY)
	column.add_child(arcade_note)

	panel.modulate.a = 0.0
	create_tween().tween_property(panel, "modulate:a", 1.0, 0.6).set_delay(0.15)

func _style_disabled_segment(button: Button) -> void:
	button.add_theme_stylebox_override("disabled", UIStyle.box(Color(1, 1, 1, 0.03), 8, 10, Color(1, 1, 1, 0.08), 2))
	button.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.25))

func make_stepper_button(glyph: String) -> Button:
	var btn := Button.new()
	btn.text = glyph
	btn.custom_minimum_size = Vector2(42, 40)
	btn.add_theme_font_override("font", UIStyle.display_font())
	btn.add_theme_font_size_override("font_size", 22)
	btn.add_theme_stylebox_override("normal", UIStyle.box(Color(1, 1, 1, 0.08), 8, 4, Color(1, 1, 1, 0.22), 2))
	btn.add_theme_stylebox_override("hover", UIStyle.box(UIStyle.YELLOW, 8, 4))
	btn.add_theme_stylebox_override("pressed", UIStyle.box(UIStyle.YELLOW.darkened(0.15), 8, 4))
	btn.add_theme_stylebox_override("focus", UIStyle.box(Color(1, 1, 1, 0.08), 8, 4, Color.WHITE, 3))
	btn.add_theme_stylebox_override("disabled", UIStyle.box(Color(1, 1, 1, 0.03), 8, 4, Color(1, 1, 1, 0.08), 2))
	btn.add_theme_color_override("font_color", Color.WHITE)
	btn.add_theme_color_override("font_hover_color", UIStyle.INK)
	btn.add_theme_color_override("font_pressed_color", UIStyle.INK)
	btn.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.25))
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
		block.modulate.a = 1.0 if arcade else 0.45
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
		var button := segment_button("ON" if value else "OFF", 100, group)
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
	btn.custom_minimum_size = Vector2(468, 66)
	btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	btn.add_theme_stylebox_override("normal", UIStyle.box(Color(1, 1, 1, 0.07), 10, 0, Color(1, 1, 1, 0.24), 2))
	btn.add_theme_stylebox_override("hover", UIStyle.box(Color(1, 1, 1, 0.15), 10, 0, UIStyle.YELLOW, 2))
	btn.add_theme_stylebox_override("pressed", UIStyle.box(Color(1, 1, 1, 0.10), 10, 0, UIStyle.YELLOW, 2))
	btn.add_theme_stylebox_override("focus", UIStyle.box(Color(1, 1, 1, 0.09), 10, 0, Color.WHITE, 3))

	var inner := MarginContainer.new()
	inner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	inner.add_theme_constant_override("margin_left", 10)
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
	map_box.add_theme_stylebox_override("panel", UIStyle.box(Color(0.03, 0.05, 0.09, 0.9), 6, 2, Color(1, 1, 1, 0.2), 1))
	map_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(map_box)

	track_mini_map = TrackSelect.TrackMapPreview.new()
	track_mini_map.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	track_mini_map.size_flags_vertical = Control.SIZE_EXPAND_FILL
	track_mini_map.mouse_filter = Control.MOUSE_FILTER_IGNORE
	map_box.add_child(track_mini_map)

	track_swatch = Panel.new()
	track_swatch.custom_minimum_size = Vector2(6, 40)
	track_swatch.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	track_swatch.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(track_swatch)

	var info_col := VBoxContainer.new()
	info_col.alignment = BoxContainer.ALIGNMENT_CENTER
	info_col.add_theme_constant_override("separation", -2)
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
	pill.add_theme_stylebox_override("panel", UIStyle.box(UIStyle.YELLOW, 8, 8))
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(pill)

	var pill_label := UIStyle.label("SELECT TRACK  ›", 14, true, UIStyle.INK)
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

# The CUSTOM track's blurb is about the design it will race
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
	btn.custom_minimum_size = Vector2(468, 56)
	btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	btn.add_theme_stylebox_override("normal", UIStyle.box(Color(1, 1, 1, 0.07), 10, 0, Color(1, 1, 1, 0.24), 2))
	btn.add_theme_stylebox_override("hover", UIStyle.box(Color(1, 1, 1, 0.15), 10, 0, UIStyle.YELLOW, 2))
	btn.add_theme_stylebox_override("pressed", UIStyle.box(Color(1, 1, 1, 0.10), 10, 0, UIStyle.YELLOW, 2))
	btn.add_theme_stylebox_override("focus", UIStyle.box(Color(1, 1, 1, 0.09), 10, 0, Color.WHITE, 3))

	var inner := MarginContainer.new()
	inner.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	inner.add_theme_constant_override("margin_left", 14)
	inner.add_theme_constant_override("margin_right", 10)
	inner.add_theme_constant_override("margin_top", 7)
	inner.add_theme_constant_override("margin_bottom", 7)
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
	info_col.add_theme_constant_override("separation", -2)
	info_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(info_col)

	car_name_label = UIStyle.label("", 20, true, Color.WHITE)
	car_name_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_col.add_child(car_name_label)

	car_sub_label = UIStyle.label("", 12, false, UIStyle.MUTED)
	car_sub_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	info_col.add_child(car_sub_label)

	var pill := PanelContainer.new()
	pill.add_theme_stylebox_override("panel", UIStyle.box(UIStyle.YELLOW, 8, 8))
	pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(pill)

	var pill_label := UIStyle.label("SELECT CAR  ›", 15, true, UIStyle.INK)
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

# A track with a fixed lap count (the GAUNTLET) shows only that count and greys out the rest. The
# player's own choice is kept for the other tracks.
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
	var line := UIStyle.label(text, 74, true, colour)
	line.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.55))
	line.add_theme_constant_override("shadow_offset_x", 5)
	line.add_theme_constant_override("shadow_offset_y", 5)
	return line

func section_label(text: String) -> Label:
	var tag_font := FontVariation.new()
	tag_font.base_font = UIStyle.body_font()
	tag_font.spacing_glyph = 3
	var l := UIStyle.label(text, 14, false, UIStyle.MUTED)
	l.add_theme_font_override("font", tag_font)
	l.custom_minimum_size.y = 22
	return l

func segment_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	return row

func segment_button(text: String, width: float, group: ButtonGroup) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(width, 42)
	button.button_group = group
	UIStyle.style_segment(button)
	return button

func spacer(height: float) -> Control:
	var s := Control.new()
	s.custom_minimum_size.y = height
	return s
