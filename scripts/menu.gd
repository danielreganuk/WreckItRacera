extends Node3D

# Title menu. The race track runs live behind it with both rally cars lapping on their own, and the
# menu sits in a dark panel on the left: title, difficulty, lap count, race and quit.

const DIFFICULTY_NAMES := ["EASY", "MEDIUM", "HARD"]
const DIFFICULTY_BLURBS := [
	"Relaxed rival. Learn the track.",
	"A fair fight to the line.",
	"Fast and precise. Save your grapples.",
]

var start_button: Button
var blurb: Label
var content: Control

func _ready() -> void:
	build_background()
	build_ui()
	start_button.grab_focus()

# The real track with both cars driving it, followed by the race camera

func build_background() -> void:
	var world: Node3D = preload("res://scenes/main.tscn").instantiate()
	world.set_script(null)   # scenery only: no race, lights or HUD
	add_child(world)
	var rival: Vehicle = world.get_node("AIVehicle")
	var car: Vehicle = world.get_node("Vehicle")
	car.ai_controlled = true
	car.waypoints = rival.waypoints
	car.ai_max_throttle = 0.85
	car.ai_aim_error = 0.8
	rival.ai_max_throttle = 0.8
	for vehicle in [car, rival]:
		for sound in ["EngineSound", "ScreechSound", "ImpactSound"]:
			(vehicle.get_node("Container/" + sound) as AudioStreamPlayer3D).max_db = -20.0

func build_ui() -> void:
	var ui := CanvasLayer.new()
	add_child(ui)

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
	ui.add_child(shade)

	var margin := MarginContainer.new()
	margin.anchor_bottom = 1.0
	margin.add_theme_constant_override("margin_left", 72)
	margin.add_theme_constant_override("margin_top", 34)
	margin.add_theme_constant_override("margin_bottom", 26)
	ui.add_child(margin)
	content = margin

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	margin.add_child(column)

	# Title block
	var tag_font := FontVariation.new()
	tag_font.base_font = UIStyle.body_font()
	tag_font.spacing_glyph = 4
	var tag := UIStyle.label("RALLY  ·  GRAPPLE  ·  WRECK", 15, false, UIStyle.YELLOW)
	tag.add_theme_font_override("font", tag_font)
	column.add_child(tag)
	var title := VBoxContainer.new()
	title.add_theme_constant_override("separation", -30)
	title.add_child(title_line("WRECK IT", Color.WHITE))
	title.add_child(title_line("RACERS", UIStyle.YELLOW))
	column.add_child(title)
	column.add_child(spacer(10))
	column.add_child(UIStyle.stripes(388, 6, 4))
	column.add_child(spacer(22))

	# Difficulty
	column.add_child(section_label("DIFFICULTY"))
	var difficulty_row := segment_row()
	column.add_child(difficulty_row)
	var difficulty_group := ButtonGroup.new()
	for i in DIFFICULTY_NAMES.size():
		var button := segment_button(DIFFICULTY_NAMES[i], 124, difficulty_group)
		button.button_pressed = i == RaceSettings.difficulty
		button.pressed.connect(set_difficulty.bind(i))
		difficulty_row.add_child(button)
	blurb = UIStyle.label("", 15, false, UIStyle.MUTED)
	column.add_child(spacer(8))
	column.add_child(blurb)
	set_difficulty(RaceSettings.difficulty)
	column.add_child(spacer(14))

	# Laps
	column.add_child(section_label("LAPS"))
	var lap_row := segment_row()
	column.add_child(lap_row)
	var lap_group := ButtonGroup.new()
	for laps in RaceSettings.LAP_CHOICES:
		var button := segment_button(str(laps), 88, lap_group)
		button.button_pressed = laps == RaceSettings.laps
		button.pressed.connect(func(): RaceSettings.laps = laps)
		lap_row.add_child(button)
	column.add_child(spacer(28))

	# Actions
	start_button = Button.new()
	start_button.text = "START RACE"
	start_button.custom_minimum_size = Vector2(388, 70)
	start_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	UIStyle.style_button(start_button, true, 30)
	start_button.pressed.connect(func(): get_tree().change_scene_to_file("res://scenes/main.tscn"))
	column.add_child(start_button)
	column.add_child(spacer(10))
	var quit_button := Button.new()
	quit_button.text = "QUIT"
	quit_button.custom_minimum_size = Vector2(388, 52)
	quit_button.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	UIStyle.style_button(quit_button, false, 20)
	quit_button.pressed.connect(func(): get_tree().quit())
	column.add_child(quit_button)

	# Session best lap, as a badge in the top right
	if RaceSettings.best_lap > 0.0:
		var badge := PanelContainer.new()
		badge.add_theme_stylebox_override("panel", UIStyle.box(UIStyle.PANEL, 12, 14))
		badge.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		badge.grow_horizontal = Control.GROW_DIRECTION_BEGIN
		badge.offset_right = -32
		badge.offset_top = 32
		ui.add_child(badge)
		var best := VBoxContainer.new()
		best.add_theme_constant_override("separation", 0)
		best.add_child(UIStyle.label("SESSION BEST LAP", 13, false, UIStyle.MUTED))
		best.add_child(UIStyle.label(RaceSettings.format_time(RaceSettings.best_lap), 30, true, UIStyle.YELLOW))
		badge.add_child(best)

	# Controls along the bottom
	var push := Control.new()
	push.size_flags_vertical = Control.SIZE_EXPAND_FILL
	push.custom_minimum_size.y = 12
	column.add_child(push)
	var controls := HBoxContainer.new()
	controls.add_theme_constant_override("separation", 26)
	column.add_child(controls)
	for pair in [["WASD / ARROWS", "DRIVE"], ["E", "GRAPPLE"], ["ESC", "MENU"]]:
		var item := HBoxContainer.new()
		item.add_theme_constant_override("separation", 8)
		var key := PanelContainer.new()
		key.add_theme_stylebox_override("panel", UIStyle.box(Color(1, 1, 1, 0.1), 6, 6, Color(1, 1, 1, 0.25), 1))
		key.add_child(UIStyle.label(pair[0], 13, true))
		item.add_child(key)
		item.add_child(UIStyle.label(pair[1], 13, false, UIStyle.MUTED))
		controls.add_child(item)

	# Slide and fade in
	margin.modulate.a = 0.0
	margin.position.x = -40.0
	var tween := create_tween().set_parallel()
	tween.tween_property(margin, "modulate:a", 1.0, 0.6)
	tween.tween_property(margin, "position:x", 0.0, 0.6).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

func set_difficulty(index: int) -> void:
	RaceSettings.difficulty = index as RaceSettings.Difficulty
	blurb.text = DIFFICULTY_BLURBS[index]

func title_line(text: String, colour: Color) -> Label:
	var line := UIStyle.label(text, 84, true, colour)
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
	l.custom_minimum_size.y = 26
	return l

func segment_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	return row

func segment_button(text: String, width: float, group: ButtonGroup) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(width, 48)
	button.button_group = group
	UIStyle.style_segment(button)
	return button

func spacer(height: float) -> Control:
	var s := Control.new()
	s.custom_minimum_size.y = height
	return s
