extends CanvasLayer

# Race HUD, built in code:
#   top left      race position and lap
#   top centre    F1-style start lights, then the random-event timer and the event in play
#   top right     lap timer (current, best, last)
#   centre        short pop-ups (lap times, events), WRONG WAY, and the results screen
#   bottom right  grappling hook charges, greyed out when none are left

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
var hook_badge: HookBadge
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

# Grappling hook: a round button with the claw in it, and the charges left in a small circle on its
# top-right edge. Grey when out of charges, the claw dimmed while it recharges.
class HookBadge extends Control:
	const RADIUS: float = 44.0
	const COUNT_RADIUS: float = 17.0
	const YELLOW := Color(1.0, 0.78, 0.15)
	const GREY := Color(0.42, 0.42, 0.45)
	const INK := Color(0.04, 0.05, 0.07)
	var charges: int = 3
	var can_fire: bool = true

	func set_state(new_charges: int, new_can_fire: bool) -> void:
		if new_charges != charges or new_can_fire != can_fire:
			charges = new_charges
			can_fire = new_can_fire
			queue_redraw()

	func _draw() -> void:
		var empty: bool = charges <= 0
		var accent: Color = GREY if empty else YELLOW
		var c := Vector2(RADIUS + 4.0, size.y - RADIUS - 4.0)

		# The button
		draw_circle(c, RADIUS, Color(0.04, 0.05, 0.08, 0.78))
		draw_arc(c, RADIUS - 1.5, 0.0, TAU, 64, accent, 3.0, true)

		# The claw: hub at the bottom, three prongs reaching up
		var claw: Color = accent
		claw.a = 1.0 if can_fire or empty else 0.4
		var dark := Color(0.1, 0.1, 0.12, claw.a)
		var o: Vector2 = c + Vector2(0, -3)
		draw_line(o + Vector2(0, 14), o + Vector2(0, 27), dark, 4.0, true)
		draw_polyline(PackedVector2Array([o + Vector2(0, 8), o + Vector2(0, -20)]), claw, 5.0, true)
		draw_polyline(PackedVector2Array([o + Vector2(-4, 8), o + Vector2(-15, -10), o + Vector2(-8, -21)]), claw, 5.0, true)
		draw_polyline(PackedVector2Array([o + Vector2(4, 8), o + Vector2(15, -10), o + Vector2(8, -21)]), claw, 5.0, true)
		draw_circle(o + Vector2(0, 10), 8.0, dark)
		draw_circle(o + Vector2(0, 10), 4.5, claw)

		# The count, in its own circle sitting on the edge
		var b: Vector2 = c + Vector2.from_angle(-PI / 4.0) * RADIUS
		draw_circle(b, COUNT_RADIUS + 3.0, INK)
		draw_circle(b, COUNT_RADIUS, accent)
		var font: Font = UIStyle.display_font()
		var font_size: int = 22
		var text: String = str(charges)
		var text_size: Vector2 = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
		var baseline: float = b.y + (font.get_ascent(font_size) - font.get_descent(font_size)) / 2.0
		draw_string(font, Vector2(b.x - text_size.x / 2.0 - 1.0, baseline), text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, INK)

func _ready() -> void:
	build_position()
	build_gantry()
	build_timer()
	build_toast()
	build_hook_panel()
	build_event_panel()
	build_wrong_way()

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

# Start lights: five pods of two lights on a black gantry

func build_gantry() -> void:
	var holder := CenterContainer.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	holder.offset_top = 24
	add_child(holder)
	gantry = PanelContainer.new()
	gantry.add_theme_stylebox_override("panel", UIStyle.box(Color(0.05, 0.05, 0.06, 0.95), 16, 14))
	holder.add_child(gantry)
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

func hide_gantry() -> void:
	var tween := create_tween()
	tween.tween_interval(0.8)
	tween.tween_property(gantry, "modulate:a", 0.0, 0.5)
	tween.tween_callback(gantry.hide)

# Lap timer, top right

func build_timer() -> void:
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", UIStyle.box(UIStyle.PANEL, 14, 14))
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
	toast.scale = Vector2.ONE
	toast_tween = create_tween()
	toast_tween.tween_interval(1.6)
	toast_tween.tween_property(toast, "modulate:a", 0.0, 0.5)

# Grappling hook charges, bottom right

func build_hook_panel() -> void:
	hook_badge = HookBadge.new()
	hook_badge.custom_minimum_size = Vector2(110, 110)
	hook_badge.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	hook_badge.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	hook_badge.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hook_badge.offset_right = -24
	hook_badge.offset_bottom = -20
	hook_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hook_badge)

# charges left, the most there can be, and whether one can be fired right now
func set_hooks(charges: int, _max_charges: int, can_fire: bool) -> void:
	hook_badge.set_state(charges, can_fire)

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
	panel.add_theme_stylebox_override("panel", UIStyle.box(Color(0.05, 0.06, 0.09, 0.96), 20, 36))
	holder.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	column.custom_minimum_size.x = 420
	panel.add_child(column)

	column.add_child(UIStyle.label("FINISHED", 22, true, UIStyle.MUTED))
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
	menu.text = "MENU"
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
