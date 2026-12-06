extends CanvasLayer

# Race HUD, built in code:
#   top left      race position and lap
#   top centre    F1-style start lights
#   top right     lap timer (current, best, last)
#   centre        short pop-ups (lap times, final lap) and the results screen
#   bottom right  grappling hook charges, greyed out when none are left

signal restart_pressed
signal menu_pressed

const LIGHT_PODS: int = 5
const LIGHT_OFF := Color(0.16, 0.05, 0.05)
const LIGHT_ON := Color(1.0, 0.1, 0.06)
const SPENT_GREY := Color(0.42, 0.42, 0.45)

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
var hook_panel: PanelContainer
var hook_icon: ClawIcon
var hook_count: Label
var hook_pips: Array[Panel] = []

# A grappling claw drawn with lines: hub at the bottom, three prongs reaching up
class ClawIcon extends Control:
	var color := Color(1.0, 0.78, 0.15)

	func _draw() -> void:
		var c := size / 2.0
		var dark := Color(0.1, 0.1, 0.12, color.a)
		draw_line(c + Vector2(0, 14), c + Vector2(0, 30), dark, 4.0, true)
		draw_polyline(PackedVector2Array([c + Vector2(0, 8), c + Vector2(0, -22)]), color, 6.0, true)
		draw_polyline(PackedVector2Array([c + Vector2(-4, 8), c + Vector2(-17, -12), c + Vector2(-9, -24)]), color, 6.0, true)
		draw_polyline(PackedVector2Array([c + Vector2(4, 8), c + Vector2(17, -12), c + Vector2(9, -24)]), color, 6.0, true)
		draw_circle(c + Vector2(0, 10), 9.0, dark)
		draw_circle(c + Vector2(0, 10), 5.0, color)

func _ready() -> void:
	build_position()
	build_gantry()
	build_timer()
	build_toast()
	build_hook_panel()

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

func show_toast(title: String, sub: String = "") -> void:
	toast_title.text = title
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
	hook_panel = PanelContainer.new()
	hook_panel.add_theme_stylebox_override("panel", UIStyle.box(UIStyle.PANEL, 14, 12))
	hook_panel.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	hook_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	hook_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	hook_panel.offset_right = -24
	hook_panel.offset_bottom = -24
	add_child(hook_panel)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	hook_panel.add_child(row)

	hook_icon = ClawIcon.new()
	hook_icon.custom_minimum_size = Vector2(64, 72)
	row.add_child(hook_icon)

	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 0)
	row.add_child(column)
	column.add_child(UIStyle.label("GRAPPLE  [E]", 14, false, UIStyle.MUTED))
	hook_count = UIStyle.label("3", 38, true)
	column.add_child(hook_count)
	var pips := HBoxContainer.new()
	pips.add_theme_constant_override("separation", 6)
	column.add_child(pips)
	for i in 3:
		var pip := Panel.new()
		pip.custom_minimum_size = Vector2(16, 16)
		pips.add_child(pip)
		hook_pips.append(pip)

# charges left, the most there can be, and whether one can be fired right now
func set_hooks(charges: int, max_charges: int, can_fire: bool) -> void:
	var empty: bool = charges <= 0
	hook_count.text = str(charges)
	hook_count.add_theme_color_override("font_color", SPENT_GREY if empty else UIStyle.YELLOW)
	hook_icon.color = SPENT_GREY if empty else UIStyle.YELLOW
	hook_icon.color.a = 1.0 if can_fire or empty else 0.45   # dimmed while recharging
	hook_icon.queue_redraw()
	for i in hook_pips.size():
		hook_pips[i].visible = i < max_charges
		hook_pips[i].add_theme_stylebox_override("panel", UIStyle.box(UIStyle.YELLOW if i < charges else Color(0.3, 0.3, 0.33), 8, 0))
	hook_panel.modulate = Color(0.75, 0.75, 0.75, 0.7) if empty else Color(1, 1, 1, 1)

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
