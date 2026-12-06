extends Control

# The TRACK BUILDER: lay out a circuit piece by piece, then race it as the CUSTOM track.
#
# The map in the middle shows the whole lap from above. The pieces you lay run on from the start/finish
# straight; whatever they leave open, the AUTO-CLOSE (TrackDesign) joins back to the line, so the lap is
# always whole and always raceable, unless it crosses itself (red rings on the map).
#   - Left: add a piece (a straight, a 45° or 90° corner, a hairpin), after the selected one. It takes the
#     selected piece's terrain and width. The pit lane, on or off. Undo and redo.
#   - Right: the selected piece. Its length, or its angle, direction and radius; its terrain, width and
#     feature (a jump, bumps, a boost pad, a water splash); delete it.
#   - Top: the track's name, NEW, LOAD, SAVE, back to the MENU, and RACE.
# Click a piece on the map to select it. The keys do the same: see KEYS in the left panel.
# The work in progress is kept while the game runs (RaceSettings.builder_draft), and saved, if it can
# be raced, on the way out.

const ANGLE_STEP: float = 15.0
const LENGTH_STEP: float = 5.0
const NEW_STRAIGHT: float = 20.0

const SIDE_WIDTH: float = 248.0
const INSPECTOR_WIDTH: float = 300.0

var design: Dictionary
var traced: Dictionary
var spans: Array = []           # the features, as stretches of the lap (TrackDesign.features)
var selected: int = 0
var undo_stack: Array = []
var redo_stack: Array = []

var map: TrackMap
var name_edit: LineEdit
var stats_label: Label
var status_label: Label
var race_button: Button
var flash_until: float = 0.0

# Inspector
var piece_count_label: Label
var piece_title: Label
var length_box: Control
var length_value: Label
var corner_box: Control
var angle_value: Label
var turn_buttons: Array[Button] = []
var radius_buttons: Array[Button] = []
var terrain_buttons: Array[Button] = []
var width_buttons: Array[Button] = []
var feature_box: Control
var feature_buttons: Array[Button] = []
var delete_button: Button
var pit_buttons: Array[Button] = []
var undo_button: Button
var redo_button: Button
var load_layer: Control

static func map_colour(terrain: int) -> Color:
	var lane: Color = CircuitBuilder.PALETTES[terrain][3]
	match terrain:
		CircuitBuilder.SURF_TARMAC:
			return lane.lightened(0.15)
		CircuitBuilder.SURF_MUD:
			return lane.lightened(0.12)
	return lane

func _ready() -> void:
	var start: Dictionary = RaceSettings.builder_draft if not RaceSettings.builder_draft.is_empty() else RaceSettings.custom_design()
	design = start.duplicate(true)
	selected = design["pieces"].size() - 1
	build_ui()
	rebuild()
	map.snap_view()

# Changes: every one can be undone

func snapshot() -> Dictionary:
	return {"design": design.duplicate(true), "selected": selected}

func change(apply: Callable) -> void:
	undo_stack.append(snapshot())
	if undo_stack.size() > 200:
		undo_stack.pop_front()
	redo_stack.clear()
	apply.call()
	rebuild()

func restore(state: Dictionary) -> void:
	design = state["design"]
	selected = state["selected"]
	rebuild()

func undo() -> void:
	if undo_stack.is_empty():
		return
	redo_stack.append(snapshot())
	restore(undo_stack.pop_back())

func redo() -> void:
	if redo_stack.is_empty():
		return
	undo_stack.append(snapshot())
	restore(redo_stack.pop_back())

func rebuild() -> void:
	selected = clampi(selected, 0, design["pieces"].size() - 1)
	traced = TrackDesign.trace(design)
	spans = TrackDesign.features(design, traced)
	RaceSettings.builder_draft = design
	refresh_ui()
	map.track_changed()

func piece() -> Dictionary:
	return design["pieces"][selected]

# Editing

func add_piece(new_piece: Dictionary) -> void:
	if design["pieces"].size() >= TrackDesign.MAX_PIECES:
		flash("That's the most pieces a track can have (%d)." % TrackDesign.MAX_PIECES, UIStyle.RED)
		return
	var from: Dictionary = piece()
	new_piece["terrain"] = from["terrain"]
	new_piece["width"] = from["width"]
	change(func():
		selected += 1
		design["pieces"].insert(selected, new_piece))

func add_straight() -> void:
	add_piece(TrackDesign.straight(NEW_STRAIGHT, 0))

func add_corner(angle: float, radius: int) -> void:
	add_piece(TrackDesign.corner(angle, radius, 0))

func delete_piece() -> void:
	if selected == 0:
		flash("The start/finish straight stays. Change its terrain instead.", UIStyle.MUTED)
		return
	change(func():
		design["pieces"].remove_at(selected)
		selected -= 1)

func select(index: int) -> void:
	selected = posmod(index, design["pieces"].size())
	refresh_ui()

func set_value(key: String, value) -> void:
	if piece()[key] == value:
		refresh_ui()
		return
	change(func(): piece()[key] = value)

func set_terrain(terrain: int) -> void:
	set_value("terrain", terrain)

func set_feature(feature: int) -> void:
	if piece()["type"] == "start":
		refresh_ui()
		return
	set_value("feature", feature)

func step_length(direction: float) -> void:
	if piece()["type"] != "straight":
		return
	set_value("length", clampf(piece()["length"] + direction * LENGTH_STEP, TrackDesign.MIN_LENGTH, TrackDesign.MAX_LENGTH))

func step_angle(direction: float) -> void:
	if not TrackDesign.is_corner(piece()):
		return
	var angle: float = piece()["angle"]
	var size: float = clampf(absf(angle) + direction * ANGLE_STEP, TrackDesign.MIN_ANGLE, TrackDesign.MAX_ANGLE)
	set_value("angle", size * signf(angle))

func set_turn(turn: float) -> void:
	if TrackDesign.is_corner(piece()):
		set_value("angle", absf(piece()["angle"]) * turn)

func flip() -> void:
	if TrackDesign.is_corner(piece()):
		set_value("angle", -piece()["angle"])

func set_pit(side: int) -> void:
	if design["pit"] == side:
		refresh_ui()
		return
	change(func(): design["pit"] = side)

# Files and leaving

func new_track() -> void:
	change(func():
		design = TrackDesign.new_design()
		selected = 0)
	name_edit.text = design["name"]
	flash("A fresh start: just the start straight, closed into a lap.", UIStyle.MUTED)

func save_track() -> void:
	if TrackDesign.save(design) == "":
		flash("Couldn't save the track.", UIStyle.RED)
	else:
		flash("Saved %s." % design["name"], UIStyle.YELLOW)
	if traced["ok"]:
		RaceSettings.custom_track = design.duplicate(true)

func race() -> void:
	if not traced["ok"]:
		flash("The track crosses itself (the red rings). Fix that first.", UIStyle.RED)
		return
	TrackDesign.save(design)
	RaceSettings.custom_track = design.duplicate(true)
	RaceSettings.track = RaceSettings.custom_index()
	RaceSettings.back_scene = RaceSettings.BUILDER_SCENE
	get_tree().change_scene_to_file(RaceSettings.track_scene())

func back_to_menu() -> void:
	if traced["ok"]:
		TrackDesign.save(design)
		RaceSettings.custom_track = design.duplicate(true)
		RaceSettings.track = RaceSettings.custom_index()
	get_tree().change_scene_to_file(RaceSettings.MENU_SCENE)

func load_track(path: String) -> void:
	var loaded: Dictionary = TrackDesign.load_file(path)
	close_load_list()
	if loaded.is_empty():
		flash("Couldn't read that track.", UIStyle.RED)
		return
	change(func():
		design = loaded
		selected = design["pieces"].size() - 1)
	name_edit.text = design["name"]
	map.snap_view()
	flash("Loaded %s." % design["name"], UIStyle.YELLOW)

# Keys. Taken before the GUI sees them (Tab would move the focus), except while typing the name.

func _input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	if get_viewport().gui_get_focus_owner() == name_edit:
		if key.keycode == KEY_ESCAPE or key.keycode == KEY_TAB:
			name_edit.release_focus()
			get_viewport().set_input_as_handled()
		return
	if load_layer != null:
		if key.keycode == KEY_ESCAPE:
			close_load_list()
			get_viewport().set_input_as_handled()
		return
	var handled: bool = true
	match key.keycode:
		KEY_UP, KEY_W:
			add_straight()
		KEY_LEFT, KEY_A:
			add_corner(-90.0 if key.shift_pressed else -45.0, 1)
		KEY_RIGHT, KEY_D:
			add_corner(90.0 if key.shift_pressed else 45.0, 1)
		KEY_H:
			add_corner(180.0 if key.shift_pressed else -180.0, 0)
		KEY_BACKSPACE, KEY_DELETE:
			delete_piece()
		KEY_Z:
			if key.ctrl_pressed and key.shift_pressed:
				redo()
			elif key.ctrl_pressed:
				undo()
		KEY_Y:
			if key.ctrl_pressed:
				redo()
		KEY_S:
			if key.ctrl_pressed:
				save_track()
		KEY_TAB:
			select(selected + (-1 if key.shift_pressed else 1))
		KEY_BRACKETLEFT, KEY_PAGEUP:
			select(selected - 1)
		KEY_BRACKETRIGHT, KEY_PAGEDOWN:
			select(selected + 1)
		KEY_F:
			flip()
		KEY_EQUAL, KEY_KP_ADD:
			step_angle(1.0)
			step_length(1.0)
		KEY_MINUS, KEY_KP_SUBTRACT:
			step_angle(-1.0)
			step_length(-1.0)
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5:
			set_terrain(TrackDesign.TERRAINS[key.keycode - KEY_1])
		KEY_ENTER, KEY_KP_ENTER:
			race()
		KEY_ESCAPE:
			back_to_menu()
		_:
			handled = false
	if handled:
		get_viewport().set_input_as_handled()

# The status line: what the auto-close is doing, or what's wrong. A flash() shows for a moment instead.

func flash(text: String, colour: Color) -> void:
	status_label.text = text
	status_label.add_theme_color_override("font_color", colour)
	flash_until = Time.get_ticks_msec() / 1000.0 + 3.0

func _process(_delta: float) -> void:
	if flash_until > 0.0 and Time.get_ticks_msec() / 1000.0 > flash_until:
		flash_until = 0.0
		update_status()

func update_status() -> void:
	if flash_until > 0.0:
		return
	var text: String
	var colour: Color = UIStyle.MUTED
	if not traced["ok"]:
		text = "The track crosses itself at the red rings, so it can't be raced. Change or delete pieces to clear them."
		colour = Color(1.0, 0.45, 0.4)
	elif traced["close_length"] < 0.5:
		text = "Your pieces close the lap by themselves. Ready to race."
		colour = Color(0.55, 0.95, 0.6)
	else:
		var last: Dictionary = design["pieces"][design["pieces"].size() - 1]
		text = "The AUTO-CLOSE (faded) adds %d m of %s to get back to the line. Ready to race." % [
			int(round(traced["close_length"])), TrackDesign.TERRAIN_NAMES[last["terrain"]]]
	status_label.text = text
	status_label.add_theme_color_override("font_color", colour)

# Keeping the panels in step with the design

func refresh_ui() -> void:
	var p: Dictionary = piece()
	var count: int = design["pieces"].size()
	piece_count_label.text = "PIECE %d OF %d" % [selected + 1, count]
	piece_title.text = TrackDesign.describe(p)
	length_box.visible = p["type"] == "straight"
	corner_box.visible = TrackDesign.is_corner(p)
	if p["type"] == "straight":
		length_value.text = "%d m" % int(p["length"])
	if TrackDesign.is_corner(p):
		angle_value.text = "%d°" % int(absf(p["angle"]))
		turn_buttons[0].set_pressed_no_signal(p["angle"] < 0.0)
		turn_buttons[1].set_pressed_no_signal(p["angle"] > 0.0)
		for r in radius_buttons.size():
			radius_buttons[r].set_pressed_no_signal(r == p["radius"])
	for t in terrain_buttons.size():
		terrain_buttons[t].set_pressed_no_signal(TrackDesign.TERRAINS[t] == p["terrain"])
	for w in width_buttons.size():
		width_buttons[w].set_pressed_no_signal(w == p["width"])
	var is_start: bool = p["type"] == "start"
	feature_box.modulate.a = 0.35 if is_start else 1.0
	for f in feature_buttons.size():
		feature_buttons[f].set_pressed_no_signal(f == p["feature"])
		feature_buttons[f].disabled = is_start
	delete_button.disabled = is_start
	for k in pit_buttons.size():
		pit_buttons[k].set_pressed_no_signal([0, -1, 1][k] == design["pit"])
	undo_button.disabled = undo_stack.is_empty()
	redo_button.disabled = redo_stack.is_empty()
	race_button.disabled = not traced["ok"]
	var terrains: Dictionary = {}
	for piece_data in design["pieces"]:
		terrains[piece_data["terrain"]] = true
	stats_label.text = "%d m  ·  %d PIECES  ·  %d TERRAIN%s" % [int(round(traced["length"])), count, terrains.size(),
		"" if terrains.size() == 1 else "S"]
	update_status()

# Layout

func build_ui() -> void:
	var back := ColorRect.new()
	back.color = UIStyle.INK
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(back)

	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 0)
	add_child(root)

	# Top bar
	var top_margin := margin(14, 12, 14, 10)
	root.add_child(top_margin)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	top_margin.add_child(top)
	var title := UIStyle.label("TRACK BUILDER", 30, true, UIStyle.YELLOW)
	top.add_child(title)
	name_edit = LineEdit.new()
	name_edit.text = design["name"]
	name_edit.max_length = 20
	name_edit.placeholder_text = "TRACK NAME"
	name_edit.custom_minimum_size = Vector2(230, 0)
	name_edit.add_theme_font_override("font", UIStyle.display_font())
	name_edit.add_theme_font_size_override("font_size", 18)
	name_edit.add_theme_stylebox_override("normal", UIStyle.box(Color(1, 1, 1, 0.07), 8, 10, Color(1, 1, 1, 0.18), 2))
	name_edit.add_theme_stylebox_override("focus", UIStyle.box(Color(1, 1, 1, 0.1), 8, 10, UIStyle.YELLOW, 2))
	name_edit.text_changed.connect(on_name_changed)
	name_edit.text_submitted.connect(func(_text: String): name_edit.release_focus())
	top.add_child(name_edit)
	stats_label = UIStyle.label("", 15, false, UIStyle.MUTED)
	stats_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stats_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	top.add_child(stats_label)
	for entry in [["NEW", new_track], ["LOAD", open_load_list], ["SAVE", save_track], ["MENU", back_to_menu]]:
		top.add_child(action_button(entry[0], false, entry[1]))
	race_button = action_button("RACE IT", true, race)
	race_button.custom_minimum_size.x = 150
	top.add_child(race_button)

	# Palette, map and inspector
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 0)
	root.add_child(body)
	body.add_child(build_palette())
	var map_margin := margin(10, 0, 10, 0)
	map_margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(map_margin)
	map = TrackMap.new()
	map.builder = self
	map_margin.add_child(map)
	body.add_child(build_inspector())

	# Status line
	var bottom := margin(16, 6, 16, 8)
	root.add_child(bottom)
	status_label = UIStyle.label("", 15, false, UIStyle.MUTED)
	bottom.add_child(status_label)

func build_palette() -> Control:
	var panel := side_panel(SIDE_WIDTH)
	var column: VBoxContainer = panel.get_child(0)
	column.add_child(heading("ADD PIECE"))
	column.add_child(small_note("Goes after the selected piece, in its terrain."))
	column.add_child(gap(4))
	var straight := palette_button("STRAIGHT", add_straight)
	straight.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	column.add_child(straight)
	for row in [["◀ 45°", -45.0, 1, "45° ▶", 45.0, 1], ["◀ 90°", -90.0, 1, "90° ▶", 90.0, 1],
			["◀ HAIRPIN", -180.0, 0, "HAIRPIN ▶", 180.0, 0]]:
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 6)
		for k in 2:
			var b := palette_button(row[k * 3], add_corner.bind(row[k * 3 + 1], row[k * 3 + 2]))
			b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			line.add_child(b)
		column.add_child(line)
	column.add_child(gap(6))

	column.add_child(heading("PIT LANE"))
	var pit_row := HBoxContainer.new()
	pit_row.add_theme_constant_override("separation", 6)
	for entry in [["OFF", 0], ["LEFT", -1], ["RIGHT", 1]]:
		var b := segment(entry[0], 0, set_pit.bind(entry[1]))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pit_row.add_child(b)
		pit_buttons.append(b)
	column.add_child(pit_row)
	column.add_child(gap(6))

	var history := HBoxContainer.new()
	history.add_theme_constant_override("separation", 6)
	undo_button = palette_button("UNDO", undo)
	redo_button = palette_button("REDO", redo)
	for b in [undo_button, redo_button]:
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		history.add_child(b)
	column.add_child(history)

	var fill := Control.new()
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(fill)
	column.add_child(heading("KEYS"))
	var keys := GridContainer.new()
	keys.columns = 2
	keys.add_theme_constant_override("h_separation", 10)
	keys.add_theme_constant_override("v_separation", -1)
	for pair in [["↑  ←  →", "straight, 45° corner"], ["SHIFT ← →", "90° corner"], ["H", "hairpin"],
			["TAB", "next piece"], ["+  −", "angle or length"], ["1 – 5", "terrain"], ["F  ·  DEL", "flip, delete"],
			["CTRL Z / Y", "undo, redo"]]:
		keys.add_child(UIStyle.label(pair[0], 12, true, Color.WHITE))
		keys.add_child(UIStyle.label(pair[1], 12, false, UIStyle.MUTED))
	column.add_child(keys)
	return panel

func build_inspector() -> Control:
	var panel := side_panel(INSPECTOR_WIDTH)
	var column: VBoxContainer = panel.get_child(0)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 6)
	piece_count_label = UIStyle.label("", 13, false, UIStyle.MUTED)
	piece_count_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	piece_count_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.add_child(piece_count_label)
	header.add_child(small_button("◀", func(): select(selected - 1)))
	header.add_child(small_button("▶", func(): select(selected + 1)))
	column.add_child(header)
	piece_title = UIStyle.label("", 21, true, Color.WHITE)
	piece_title.autowrap_mode = TextServer.AUTOWRAP_WORD
	column.add_child(piece_title)
	column.add_child(gap(4))

	# A straight's length
	var length_column := VBoxContainer.new()
	length_column.add_theme_constant_override("separation", 4)
	length_column.add_child(heading("LENGTH"))
	var length_stepper := stepper(func(d: float): step_length(d))
	length_value = length_stepper.get_child(1)
	length_column.add_child(length_stepper)
	length_box = length_column
	column.add_child(length_column)

	# A corner's angle, direction and radius
	var corner_column := VBoxContainer.new()
	corner_column.add_theme_constant_override("separation", 4)
	corner_column.add_child(heading("ANGLE"))
	var angle_line := HBoxContainer.new()
	angle_line.add_theme_constant_override("separation", 8)
	var angle_stepper := stepper(func(d: float): step_angle(d))
	angle_value = angle_stepper.get_child(1)
	angle_line.add_child(angle_stepper)
	for entry in [["LEFT", -1.0], ["RIGHT", 1.0]]:
		var b := segment(entry[0], 0, set_turn.bind(entry[1]))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		angle_line.add_child(b)
		turn_buttons.append(b)
	corner_column.add_child(angle_line)
	corner_column.add_child(heading("RADIUS"))
	var radius_line := HBoxContainer.new()
	radius_line.add_theme_constant_override("separation", 6)
	for r in TrackDesign.RADIUS_NAMES.size():
		var b := segment(TrackDesign.RADIUS_NAMES[r], 0, set_value.bind("radius", r))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		radius_line.add_child(b)
		radius_buttons.append(b)
	corner_column.add_child(radius_line)
	corner_box = corner_column
	column.add_child(corner_column)
	column.add_child(gap(4))

	column.add_child(heading("TERRAIN"))
	var terrain_grid := GridContainer.new()
	terrain_grid.columns = 3
	terrain_grid.add_theme_constant_override("h_separation", 6)
	terrain_grid.add_theme_constant_override("v_separation", 6)
	for terrain in TrackDesign.TERRAINS:
		var b := segment(TrackDesign.TERRAIN_NAMES[terrain], 0, set_terrain.bind(terrain))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		paint_terrain_button(b, map_colour(terrain))
		terrain_grid.add_child(b)
		terrain_buttons.append(b)
	column.add_child(terrain_grid)
	column.add_child(gap(4))

	column.add_child(heading("WIDTH"))
	var width_line := HBoxContainer.new()
	width_line.add_theme_constant_override("separation", 6)
	for w in TrackDesign.WIDTH_NAMES.size():
		var b := segment(TrackDesign.WIDTH_NAMES[w], 0, set_value.bind("width", w))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		width_line.add_child(b)
		width_buttons.append(b)
	column.add_child(width_line)
	column.add_child(gap(4))

	var feature_column := VBoxContainer.new()
	feature_column.add_theme_constant_override("separation", 4)
	feature_column.add_child(heading("FEATURE"))
	var feature_grid := GridContainer.new()
	feature_grid.columns = 3
	feature_grid.add_theme_constant_override("h_separation", 6)
	feature_grid.add_theme_constant_override("v_separation", 6)
	for f in TrackDesign.FEATURE_NAMES.size():
		var b := segment(TrackDesign.FEATURE_NAMES[f], 0, set_feature.bind(f))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		feature_grid.add_child(b)
		feature_buttons.append(b)
	feature_column.add_child(feature_grid)
	feature_box = feature_column
	column.add_child(feature_column)

	var fill := Control.new()
	fill.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(fill)
	delete_button = palette_button("DELETE PIECE", delete_piece)
	delete_button.add_theme_stylebox_override("normal", UIStyle.box(Color(UIStyle.RED, 0.18), 8, 10, Color(UIStyle.RED, 0.6), 2))
	delete_button.add_theme_stylebox_override("hover", UIStyle.box(Color(UIStyle.RED, 0.35), 8, 10, UIStyle.RED, 2))
	column.add_child(delete_button)
	return panel

func on_name_changed(text: String) -> void:
	var caret: int = name_edit.caret_column
	var upper: String = text.to_upper()
	if upper != text:
		name_edit.text = upper
		name_edit.caret_column = caret
	design["name"] = upper.strip_edges() if upper.strip_edges() != "" else "MY TRACK"

# Saved tracks: a list over the builder, to load one or delete it

func open_load_list() -> void:
	close_load_list()
	var saved: Array = TrackDesign.list_saved()
	load_layer = ColorRect.new()
	(load_layer as ColorRect).color = Color(0, 0, 0, 0.6)
	load_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	load_layer.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.pressed:
			close_load_list())
	add_child(load_layer)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIStyle.box(Color(0.06, 0.07, 0.11, 0.98), 14, 20, Color(1, 1, 1, 0.12), 1))
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	load_layer.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	column.custom_minimum_size.x = 460
	panel.add_child(column)
	column.add_child(UIStyle.label("SAVED TRACKS", 26, true, UIStyle.YELLOW))
	if saved.is_empty():
		column.add_child(UIStyle.label("Nothing saved yet. SAVE keeps the track you're building.", 15, false, UIStyle.MUTED))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = mini(saved.size(), 7) * 50
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 6)
	scroll.add_child(rows)
	for entry in saved:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var open := Button.new()
		open.text = "%s   ·   %d m" % [entry["name"], int(entry["length"])]
		open.alignment = HORIZONTAL_ALIGNMENT_LEFT
		open.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		open.custom_minimum_size.y = 44
		open.focus_mode = Control.FOCUS_NONE
		UIStyle.style_button(open, false, 17)
		open.pressed.connect(load_track.bind(entry["path"]))
		row.add_child(open)
		var remove := Button.new()
		remove.text = "DELETE"
		remove.custom_minimum_size = Vector2(96, 44)
		remove.focus_mode = Control.FOCUS_NONE
		UIStyle.style_button(remove, false, 14)
		# First click asks, second click deletes
		remove.pressed.connect(func():
			if remove.text == "SURE?":
				TrackDesign.delete_file(entry["path"])
				open_load_list()
			else:
				remove.text = "SURE?")
		row.add_child(remove)
		rows.add_child(row)
	column.add_child(action_button("CLOSE", false, close_load_list))

func close_load_list() -> void:
	if load_layer != null:
		load_layer.queue_free()
		load_layer = null

# Widgets

func margin(left: int, top: int, right: int, bottom: int) -> MarginContainer:
	var m := MarginContainer.new()
	m.add_theme_constant_override("margin_left", left)
	m.add_theme_constant_override("margin_top", top)
	m.add_theme_constant_override("margin_right", right)
	m.add_theme_constant_override("margin_bottom", bottom)
	return m

func side_panel(width: float) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = width
	panel.add_theme_stylebox_override("panel", UIStyle.box(UIStyle.PANEL, 0, 16))
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 6)
	panel.add_child(column)
	return panel

func heading(text: String) -> Label:
	var font := FontVariation.new()
	font.base_font = UIStyle.body_font()
	font.spacing_glyph = 3
	var l := UIStyle.label(text, 13, false, UIStyle.MUTED)
	l.add_theme_font_override("font", font)
	return l

func small_note(text: String) -> Label:
	var l := UIStyle.label(text, 12, false, Color(UIStyle.MUTED, 0.75))
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	return l

func gap(height: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size.y = height
	return c

func action_button(text: String, primary: bool, pressed: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 44)
	UIStyle.style_button(b, primary, 18 if primary else 15)
	b.add_theme_stylebox_override("disabled", UIStyle.box(Color(1, 1, 1, 0.05), 10, 14, Color(1, 1, 1, 0.1), 2))
	b.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.3))
	b.pressed.connect(pressed)
	return b

func palette_button(text: String, pressed: Callable) -> Button:
	var b := action_button(text, false, pressed)
	b.custom_minimum_size.y = 38
	for state in ["normal", "hover", "pressed", "disabled"]:
		var box: StyleBoxFlat = b.get_theme_stylebox(state).duplicate()
		box.content_margin_top = 6
		box.content_margin_bottom = 6
		b.add_theme_stylebox_override(state, box)
	b.add_theme_font_size_override("font_size", 15)
	return b

func small_button(text: String, pressed: Callable) -> Button:
	var b := palette_button(text, pressed)
	b.custom_minimum_size = Vector2(38, 32)
	for state in ["normal", "hover", "pressed"]:
		var box: StyleBoxFlat = b.get_theme_stylebox(state).duplicate()
		box.set_content_margin_all(4)
		b.add_theme_stylebox_override(state, box)
	return b

func segment(text: String, width: float, pressed: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(width, 34)
	b.focus_mode = Control.FOCUS_NONE
	UIStyle.style_segment(b)
	b.add_theme_font_size_override("font_size", 14)
	for state in ["normal", "hover", "pressed", "hover_pressed"]:
		var box: StyleBoxFlat = b.get_theme_stylebox(state).duplicate()
		box.content_margin_left = 6
		box.content_margin_right = 6
		box.content_margin_top = 4
		box.content_margin_bottom = 4
		b.add_theme_stylebox_override(state, box)
	b.add_theme_stylebox_override("disabled", UIStyle.box(Color(1, 1, 1, 0.03), 8, 6, Color(1, 1, 1, 0.08), 2))
	b.add_theme_color_override("font_disabled_color", Color(1, 1, 1, 0.3))
	b.pressed.connect(pressed)
	return b

# Terrain buttons wear the terrain's colour: a tint, filled in when chosen
func paint_terrain_button(b: Button, colour: Color) -> void:
	var dark_text: bool = colour.get_luminance() > 0.45
	b.add_theme_stylebox_override("normal", UIStyle.box(Color(colour, 0.22), 8, 6, Color(colour, 0.7), 2))
	b.add_theme_stylebox_override("hover", UIStyle.box(Color(colour, 0.4), 8, 6, colour, 2))
	b.add_theme_stylebox_override("pressed", UIStyle.box(colour, 8, 6, UIStyle.YELLOW, 3))
	b.add_theme_stylebox_override("hover_pressed", UIStyle.box(colour.lightened(0.1), 8, 6, UIStyle.YELLOW, 3))
	b.add_theme_color_override("font_pressed_color", UIStyle.INK if dark_text else Color.WHITE)
	b.add_theme_color_override("font_hover_pressed_color", UIStyle.INK if dark_text else Color.WHITE)

# [−] value [+]
func stepper(step: Callable) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	row.add_child(small_button("−", step.bind(-1.0)))
	var value := UIStyle.label("", 20, true, Color.WHITE)
	value.custom_minimum_size.x = 64
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(value)
	row.add_child(small_button("+", step.bind(1.0)))
	return row


# The map: the lap from above, x across and z down the screen, fitted to the panel. The road, its
# features, the start and the pits are one mesh in world units, rebuilt when the track changes; the
# selection, the rings round clashes and the labels are drawn over it each frame.
class TrackMap extends Control:
	const VERGE: float = 2.2
	const BARRIER_OUT: float = 0.5
	const MARGIN: float = 22.0
	const CYAN := Color(0.35, 0.95, 1.0)
	const WATER := Color(0.3, 0.6, 0.9)
	const JUMP := Color(1.0, 0.55, 0.15)
	const BACKDROP := Color(0.075, 0.14, 0.115)

	var builder
	var mesh: ArrayMesh
	var verts := PackedVector2Array()
	var colours := PackedColorArray()
	var zoom: float = 2.0
	var centre := Vector2.ZERO
	var target_zoom: float = 2.0
	var target_centre := Vector2.ZERO
	var hovered: int = -2       # piece under the mouse (-1: the auto-close; -2: nothing)
	var time: float = 0.0

	func _ready() -> void:
		clip_contents = true
		mouse_filter = Control.MOUSE_FILTER_STOP
		size_flags_horizontal = Control.SIZE_EXPAND_FILL
		size_flags_vertical = Control.SIZE_EXPAND_FILL
		resized.connect(func():
			track_changed()
			snap_view())

	func track_changed() -> void:
		fit()
		build_mesh()

	func snap_view() -> void:
		zoom = target_zoom
		centre = target_centre

	# Fit the whole lap, with its pits and grandstand, in the panel
	func fit() -> void:
		var traced: Dictionary = builder.traced
		var pos: PackedVector2Array = traced["pos"]
		if pos.is_empty() or size.x < 10.0:
			return
		var area := Rect2(pos[0], Vector2.ZERO)
		for i in pos.size():
			area = area.expand(pos[i]).expand(pos[i] + Vector2.ONE * (traced["half"][i] + VERGE)).expand(pos[i] - Vector2.ONE * (traced["half"][i] + VERGE))
		area = area.grow(MARGIN)
		target_zoom = clampf(minf(size.x / area.size.x, size.y / area.size.y), 0.25, 7.0)
		target_centre = area.get_center()

	func _process(delta: float) -> void:
		time += delta
		var t: float = 1.0 - exp(-delta * 10.0)
		zoom = lerpf(zoom, target_zoom, t)
		centre = centre.lerp(target_centre, t)
		queue_redraw()

	func to_screen(p: Vector2) -> Vector2:
		return size * 0.5 + (p - centre) * zoom

	func to_world(p: Vector2) -> Vector2:
		return (p - size * 0.5) / zoom + centre

	# Picking: the piece whose road is under the mouse

	func piece_at(screen: Vector2) -> int:
		var traced: Dictionary = builder.traced
		var p: Vector2 = to_world(screen)
		var best: int = -2
		var best_d: float = INF
		for i in traced["pos"].size():
			var d: float = traced["pos"][i].distance_to(p)
			if d < traced["half"][i] + 3.0 and d < best_d:
				best_d = d
				best = traced["piece"][i]
		return best

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseMotion:
			hovered = piece_at(event.position)
			mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if hovered >= 0 else Control.CURSOR_ARROW
		elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			get_viewport().gui_release_focus()
			var hit: int = piece_at(event.position)
			if hit >= 0:
				builder.select(hit)
			elif hit == -1:
				builder.flash("That's the AUTO-CLOSE: it follows your pieces. Add or change pieces to reshape it.", UIStyle.MUTED)

	# The mesh

	func tri(a: Vector2, b: Vector2, c: Vector2, colour: Color) -> void:
		verts.append_array([a, b, c])
		colours.append_array([colour, colour, colour])

	func quad(a: Vector2, b: Vector2, c: Vector2, d: Vector2, colour: Color) -> void:
		tri(a, b, c, colour)
		tri(a, c, d, colour)

	func right_of(heading: float) -> Vector2:
		return Vector2.from_angle(heading + PI / 2.0)

	# A strip from s0 to s1 metres round the lap, between two offsets across it (positive to the right).
	# Offsets are callables of (s, half width) so a strip can follow the road edge.
	func strip(s0: float, s1: float, inner: Callable, outer: Callable, colour: Color, step: float = 1.0) -> void:
		var traced: Dictionary = builder.traced
		var s: float = s0
		var prev: Array = []
		while true:
			var pose: Array = TrackDesign.pose_at(traced, s)
			var half: float = half_at(s)
			var r: Vector2 = right_of(pose[1])
			var edge: Array = [pose[0] + r * inner.call(s, half), pose[0] + r * outer.call(s, half)]
			if not prev.is_empty():
				quad(prev[0], prev[1], edge[1], edge[0], colour)
			prev = edge
			if s >= s1:
				break
			s = minf(s + step, s1)

	func half_at(s: float) -> float:
		var traced: Dictionary = builder.traced
		var i: int = sample_at(s)
		return traced["half"][i]

	func sample_at(s: float) -> int:
		var traced: Dictionary = builder.traced
		var along: PackedFloat32Array = traced["s"]
		s = fposmod(s, traced["length"])
		var lo: int = 0
		var hi: int = along.size() - 1
		while lo < hi:
			var mid: int = (lo + hi + 1) / 2
			if along[mid] <= s:
				lo = mid
			else:
				hi = mid - 1
		return lo

	func across(a: float) -> Callable:
		return func(_s: float, _half: float) -> float: return a

	func band(s0: float, s1: float, colour: Color, extra: float = 0.0, step: float = 0.5) -> void:
		strip(s0, s1, func(_s, half): return -half - extra, func(_s, half): return half + extra, colour, step)

	func build_mesh() -> void:
		verts = PackedVector2Array()
		colours = PackedColorArray()
		var traced: Dictionary = builder.traced
		var design: Dictionary = builder.design
		var pos: PackedVector2Array = traced["pos"]
		var count: int = pos.size()
		var closing_from: int = traced["close_from"]
		var lines: float = maxf(0.45, 1.4 / target_zoom)   # thin lines, in metres, so they show at any zoom

		# Verges, then the road over them, faded on the auto-close
		for layer in 2:
			for i in count:
				var j: int = (i + 1) % count
				var hi: float = traced["half"][i] + (VERGE if layer == 0 else 0.0)
				var hj: float = traced["half"][j] + (VERGE if layer == 0 else 0.0)
				var ri: Vector2 = right_of(traced["heading"][i])
				var rj: Vector2 = right_of(traced["heading"][j])
				var terrain: int = traced["terrain"][i]
				var colour: Color = CircuitBuilder.PALETTES[terrain][1].darkened(0.25) if layer == 0 else builder.map_colour(terrain)
				if i >= closing_from:
					colour = colour.lerp(BACKDROP, 0.55)
				quad(pos[i] - ri * hi, pos[j] - rj * hj, pos[j] + rj * hj, pos[i] + ri * hi, colour)

		# Pit lane, pit wall and garages; the grandstand across from them
		var pit: int = design["pit"]
		if pit != 0:
			var span: float = TrackDesign.PIT_EXIT_AT - TrackDesign.PIT_ENTRY_AT
			var lane: float = CircuitBuilder.PIT_WALL_GAP + CircuitBuilder.PIT_LANE_WIDTH
			var widen := func(s: float) -> float:
				var along: float = s - TrackDesign.PIT_ENTRY_AT
				return smoothstep(0.0, CircuitBuilder.PIT_TAPER, along) * smoothstep(0.0, CircuitBuilder.PIT_TAPER, span - along) * lane
			strip(TrackDesign.PIT_ENTRY_AT, TrackDesign.PIT_EXIT_AT, func(_s, half): return pit * half,
				func(s, half): return pit * (half + widen.call(s)), Color(0.4, 0.41, 0.45))
			var wall_from: float = TrackDesign.PIT_ENTRY_AT + CircuitBuilder.PIT_TAPER
			var wall_to: float = TrackDesign.PIT_EXIT_AT - CircuitBuilder.PIT_TAPER
			strip(wall_from, wall_to, func(_s, half): return pit * (half + 0.15), func(_s, half): return pit * (half + 0.65),
				CircuitBuilder.CONCRETE)
			strip(wall_from + 4.0, wall_to - 4.0, func(_s, half): return pit * (half + lane + 4.4),
				func(_s, half): return pit * (half + lane + 10.4), Color(0.86, 0.86, 0.9), 2.0)
		var stand: float = -1.0 if pit == 0 else -pit
		strip(TrackDesign.FINISH_AT - 26.0, TrackDesign.FINISH_AT + 22.0, func(_s, half): return stand * (half + 4.0),
			func(_s, half): return stand * (half + 10.6), Color(0.5, 0.52, 0.58), 2.0)

		# Barriers down both sides: red and white kerb blocks on tarmac
		for side in [-1.0, 1.0]:
			for i in count:
				var j: int = (i + 1) % count
				var terrain: int = traced["terrain"][i]
				var colour: Color = barrier_colour(terrain, i)
				if i >= closing_from:
					colour = colour.lerp(BACKDROP, 0.5)
				var ri: Vector2 = right_of(traced["heading"][i])
				var rj: Vector2 = right_of(traced["heading"][j])
				var oi: float = traced["half"][i] + BARRIER_OUT
				var oj: float = traced["half"][j] + BARRIER_OUT
				quad(pos[i] + ri * side * (oi - lines * 0.5), pos[j] + rj * side * (oj - lines * 0.5),
					pos[j] + rj * side * (oj + lines * 0.5), pos[i] + ri * side * (oi + lines * 0.5), colour)

		# Arrows down the middle, the way the race goes
		var s: float = 12.0
		while s < traced["length"] - 6.0:
			var pose: Array = TrackDesign.pose_at(traced, s)
			var f: Vector2 = Vector2.from_angle(pose[1])
			var r: Vector2 = right_of(pose[1])
			var colour: Color = builder.map_colour(traced["terrain"][sample_at(s)]).lerp(Color.WHITE, 0.4)
			var tip: Vector2 = pose[0] + f * 1.4
			for side in [-1.0, 1.0]:
				var back: Vector2 = pose[0] - f * 0.6 + r * side * 1.6
				quad(tip, back, back - f * lines * 1.3, tip - f * lines * 1.3, colour)
			s += 24.0

		# Features
		for feature in builder.spans:
			match feature["kind"]:
				TrackDesign.Feature.JUMP:
					var lip: float = feature["at"]
					var steps: int = 8
					for k in steps:
						var a: float = feature["from"] + (lip - feature["from"]) * k / steps
						var b: float = feature["from"] + (lip - feature["from"]) * (k + 1) / steps
						band(a, b, builder.map_colour(traced["terrain"][sample_at(a)]).lerp(JUMP, float(k + 1) / steps))
					band(lip, lip + 0.6, UIStyle.INK)
					band(lip + 0.6, feature["to"], JUMP.darkened(0.45))
				TrackDesign.Feature.BUMPS:
					for k in feature["count"]:
						var middle: float = feature["at"] + k * CircuitBuilder.WHOOP_GAP
						band(middle - 1.2, middle + 1.2, Color(0.55, 0.34, 0.18))
						band(middle - 0.3, middle + 0.3, Color(0.75, 0.5, 0.28))
				TrackDesign.Feature.BOOST:
					strip(feature["from"], feature["to"], across(-CircuitBuilder.PAD_HALF_WIDTH), across(CircuitBuilder.PAD_HALF_WIDTH),
						Color(0.05, 0.2, 0.35), 0.5)
					var c: float = feature["from"] + 0.8
					while c < feature["to"] - 0.5:
						var pose: Array = TrackDesign.pose_at(traced, c)
						var f: Vector2 = Vector2.from_angle(pose[1])
						var r: Vector2 = right_of(pose[1])
						for side in [-1.0, 1.0]:
							var back: Vector2 = pose[0] - f * 1.0 + r * side * 1.8
							quad(pose[0], back, back - f * 0.5, pose[0] - f * 0.5, CYAN)
						c += 1.5
				TrackDesign.Feature.WATER:
					band(feature["from"], feature["to"], WATER, 0.6)
					band(feature["from"] + 1.0, feature["to"] - 1.0, WATER.lightened(0.15), -1.5)

		# The chequered line, and the two grid slots
		var finish: Array = TrackDesign.pose_at(traced, TrackDesign.FINISH_AT)
		var half: float = half_at(TrackDesign.FINISH_AT)
		var fr: Vector2 = right_of(finish[1])
		var ff: Vector2 = Vector2.from_angle(finish[1])
		var squares: int = int(ceil(half * 2.0 / 0.9))
		for k in squares:
			for row in 2:
				var a: Vector2 = finish[0] + fr * (-half + k * half * 2.0 / squares) + ff * (row - 1) * 0.9
				var colour: Color = UIStyle.INK if (k + row) % 2 == 0 else Color.WHITE
				quad(a, a + fr * half * 2.0 / squares, a + fr * half * 2.0 / squares + ff * 0.9, a + ff * 0.9, colour)
		for k in 2:
			var slot: Array = TrackDesign.pose_at(traced, TrackDesign.GRID_AT - CircuitBuilder.GRID_GAP * k)
			var r: Vector2 = right_of(slot[1])
			var f: Vector2 = Vector2.from_angle(slot[1])
			var middle: Vector2 = slot[0] + r * (CircuitBuilder.GRID_SIDE if k % 2 == 0 else -CircuitBuilder.GRID_SIDE)
			quad(middle - r * 1.1 + f * 1.6, middle + r * 1.1 + f * 1.6, middle + r * 1.1 + f * 1.9, middle - r * 1.1 + f * 1.9, Color.WHITE)
			for x in [-1.1, 1.1]:
				quad(middle + r * (x - 0.12) + f * 1.9, middle + r * (x + 0.12) + f * 1.9, middle + r * (x + 0.12) - f * 0.6,
					middle + r * (x - 0.12) - f * 0.6, Color.WHITE)

		mesh = ArrayMesh.new()
		if verts.is_empty():
			return
		var arrays: Array = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = verts
		arrays[Mesh.ARRAY_COLOR] = colours
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)

	func barrier_colour(terrain: int, i: int) -> Color:
		match terrain:
			CircuitBuilder.SURF_TARMAC:
				return CircuitBuilder.KERB_RED if (i / 3) % 2 == 0 else CircuitBuilder.KERB_WHITE
			CircuitBuilder.SURF_SAND:
				return CircuitBuilder.ROPE.darkened(0.15)
			CircuitBuilder.SURF_SNOW:
				return CircuitBuilder.SNOW_WHITE
		return CircuitBuilder.WOOD_LIGHT

	# Drawing

	func _draw() -> void:
		draw_rect(Rect2(Vector2.ZERO, size), BACKDROP)
		draw_grid()
		if mesh == null:
			return
		draw_set_transform(size * 0.5 - centre * zoom, 0.0, Vector2(zoom, zoom))
		draw_mesh(mesh, null)
		draw_set_transform(Vector2.ZERO)
		var traced: Dictionary = builder.traced
		if hovered >= 0 and hovered != builder.selected:
			outline_piece(hovered, Color(1, 1, 1, 0.55), 2.0)
		var glow: float = 0.75 + 0.25 * sin(time * 5.0)
		outline_piece(builder.selected, Color(UIStyle.INK, 0.8), 7.0)
		outline_piece(builder.selected, Color(UIStyle.YELLOW, glow), 3.0)
		draw_next_marker()
		draw_labels()
		for spot in traced["clashes"]:
			var radius: float = maxf(16.0, 9.0 * zoom) * (1.0 + 0.12 * sin(time * 7.0))
			draw_circle(to_screen(spot), radius, Color(1.0, 0.15, 0.1, 0.25))
			draw_arc(to_screen(spot), radius, 0.0, TAU, 40, Color(1.0, 0.3, 0.2), 3.0, true)
		draw_scale_bar()

	func draw_grid() -> void:
		var step: float = 10.0 if zoom > 1.2 else (50.0 if zoom > 0.35 else 100.0)
		var top_left: Vector2 = to_world(Vector2.ZERO)
		var bottom_right: Vector2 = to_world(size)
		var x: float = floorf(top_left.x / step) * step
		while x <= bottom_right.x:
			var major: bool = is_zero_approx(fposmod(x, step * 5.0))
			draw_line(Vector2(to_screen(Vector2(x, 0)).x, 0), Vector2(to_screen(Vector2(x, 0)).x, size.y),
				Color(1, 1, 1, 0.07 if major else 0.035), 1.0)
			x += step
		var z: float = floorf(top_left.y / step) * step
		while z <= bottom_right.y:
			var major: bool = is_zero_approx(fposmod(z, step * 5.0))
			draw_line(Vector2(0, to_screen(Vector2(0, z)).y), Vector2(size.x, to_screen(Vector2(0, z)).y),
				Color(1, 1, 1, 0.07 if major else 0.035), 1.0)
			z += step

	# Both edges of a piece, and across its ends
	func outline_piece(index: int, colour: Color, width: float) -> void:
		var traced: Dictionary = builder.traced
		var from: int = traced["starts"][index]
		var to: int = traced["starts"][index + 1] if index + 1 < traced["starts"].size() else traced["close_from"]
		if to <= from:
			return
		for side in [-1.0, 1.0]:
			var line := PackedVector2Array()
			for i in range(from, to + 1):
				var k: int = i % traced["pos"].size()
				line.append(to_screen(traced["pos"][k] + right_of(traced["heading"][k]) * side * (traced["half"][k] + BARRIER_OUT)))
			draw_polyline(line, colour, width, true)
		for i in [from, to % traced["pos"].size()]:
			var r: Vector2 = right_of(traced["heading"][i]) * (traced["half"][i] + BARRIER_OUT)
			draw_line(to_screen(traced["pos"][i] - r), to_screen(traced["pos"][i] + r), colour, width, true)

	# Where the next piece will go: a yellow arrow at the end of the selected one
	func draw_next_marker() -> void:
		var traced: Dictionary = builder.traced
		var index: int = builder.selected
		var at: int = traced["starts"][index + 1] if index + 1 < traced["starts"].size() else traced["close_from"]
		at = at % traced["pos"].size()
		var p: Vector2 = to_screen(traced["pos"][at])
		var f: Vector2 = Vector2.from_angle(traced["heading"][at])
		var r: Vector2 = right_of(traced["heading"][at])
		var s: float = 9.0
		draw_circle(p, s + 3.0, UIStyle.INK)
		draw_colored_polygon(PackedVector2Array([p + f * s, p - f * s * 0.6 + r * s * 0.8, p - f * s * 0.6 - r * s * 0.8]), UIStyle.YELLOW)

	func draw_labels() -> void:
		var traced: Dictionary = builder.traced
		var font: Font = UIStyle.display_font()
		var size_px: int = 13
		for feature in builder.spans:
			var text: String = ["", "JUMP", "BUMPS", "BOOST", "SPLASH"][feature["kind"]]
			var colour: Color = [Color.WHITE, JUMP, Color(0.85, 0.6, 0.35), CYAN, WATER.lightened(0.3)][feature["kind"]]
			label_beside(feature["at"], text, colour, font, size_px)
		label_beside(TrackDesign.FINISH_AT, "START", Color.WHITE, font, size_px, -1.0)
		if builder.design["pit"] != 0:
			label_beside((TrackDesign.PIT_ENTRY_AT + TrackDesign.PIT_EXIT_AT) * 0.5, "PITS", Color(0.85, 0.86, 0.9), font, size_px,
				builder.design["pit"], CircuitBuilder.PIT_LANE_WIDTH + 12.0)
		if traced["close_length"] > 8.0:
			var middle: float = traced["s"][traced["close_from"]] + traced["close_length"] * 0.5
			label_beside(middle, "AUTO-CLOSE", Color(1, 1, 1, 0.55), font, size_px)

	# Text just off the road at s metres round, on the outside (side 1: right, -1: left), clear of the
	# barrier by `out` metres
	func label_beside(s: float, text: String, colour: Color, font: Font, size_px: int, side: float = 1.0, out: float = 0.0) -> void:
		var pose: Array = TrackDesign.pose_at(builder.traced, s)
		var r: Vector2 = right_of(pose[1])
		var anchor: Vector2 = to_screen(pose[0] + r * side * (half_at(s) + VERGE + out)) + r * side * 6.0
		var width: float = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
		# Grow away from the road
		var offset := Vector2(-width * 0.5 + r.x * side * width * 0.5, size_px * 0.35 + r.y * side * size_px * 0.6)
		draw_string_outline(font, anchor + offset, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, 4, Color(0, 0, 0, 0.7))
		draw_string(font, anchor + offset, text, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, colour)

	func draw_scale_bar() -> void:
		var metres: float = 10.0
		for option in [10.0, 20.0, 50.0, 100.0, 200.0]:
			if option * zoom <= 140.0:
				metres = option
		var length: float = metres * zoom
		var origin := Vector2(16, size.y - 18)
		draw_line(origin, origin + Vector2(length, 0), Color(1, 1, 1, 0.7), 2.0)
		for x in [0.0, length]:
			draw_line(origin + Vector2(x, -5), origin + Vector2(x, 5), Color(1, 1, 1, 0.7), 2.0)
		draw_string(UIStyle.body_font(), origin + Vector2(length + 8, 5), "%d m" % int(metres), HORIZONTAL_ALIGNMENT_LEFT, -1, 13,
			Color(1, 1, 1, 0.7))
