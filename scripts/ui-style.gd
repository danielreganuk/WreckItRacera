class_name UIStyle
extends RefCounted

# Shared look for the menu and the race HUD: rally-livery colours, a heavy italic display font and
# rounded panels. Fonts are system fonts, so nothing extra ships with the game.

const YELLOW := Color(1.0, 0.78, 0.15)
const NAVY := Color(0.05, 0.13, 0.42)
const SKY := Color(0.16, 0.52, 0.90)
const RED := Color(0.88, 0.1, 0.08)
const INK := Color(0.04, 0.05, 0.07)
const PANEL := Color(0.04, 0.05, 0.08, 0.78)
const MUTED := Color(0.70, 0.73, 0.80)

static var _display: FontVariation
static var _body: SystemFont

# Heavy and slanted forward, for titles, numbers and buttons
static func display_font() -> Font:
	if _display == null:
		var heavy := SystemFont.new()
		# Family names plus weight: "Arial" at 900 is Arial Black, "Segoe UI" at 900 is Segoe UI Black
		heavy.font_names = PackedStringArray(["Arial", "Segoe UI", "Helvetica Neue", "sans-serif"])
		heavy.font_weight = 900
		_display = FontVariation.new()
		_display.base_font = heavy
		_display.variation_transform = Transform2D(Vector2(1, 0.22), Vector2(0, 1), Vector2.ZERO)   # forward slant
	return _display

static func body_font() -> Font:
	if _body == null:
		_body = SystemFont.new()
		_body.font_names = PackedStringArray(["Segoe UI", "Helvetica Neue", "sans-serif"])
		_body.font_weight = 600
	return _body

static func box(colour: Color, radius: int = 12, padding: int = 12, border_colour: Color = Color(0, 0, 0, 0), border: int = 0) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = colour
	b.set_corner_radius_all(radius)
	b.set_content_margin_all(padding)
	b.border_color = border_colour
	b.set_border_width_all(border)
	b.anti_aliasing = true
	return b

static func label(text: String, size: int, display: bool = false, colour: Color = Color.WHITE, outline: int = 0) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", display_font() if display else body_font())
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", colour)
	if outline > 0:
		l.add_theme_constant_override("outline_size", outline)
		l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	return l

# The livery's three stripes as a thin horizontal bar
static func stripes(width: float, height: float = 5.0, gap: float = 3.0) -> Control:
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", int(gap))
	for colour in [NAVY, SKY, RED]:
		var bar := ColorRect.new()
		bar.color = colour
		bar.custom_minimum_size = Vector2(width, height)
		bar.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		column.add_child(bar)
	return column

# Main buttons: solid yellow (primary) or outlined (secondary)
static func style_button(button: Button, primary: bool, font_size: int = 26) -> void:
	button.add_theme_font_override("font", display_font())
	button.add_theme_font_size_override("font_size", font_size)
	var base: Color = YELLOW if primary else Color(1, 1, 1, 0.06)
	var hover: Color = YELLOW.lightened(0.25) if primary else Color(1, 1, 1, 0.16)
	var edge: Color = Color(0, 0, 0, 0) if primary else Color(1, 1, 1, 0.35)
	button.add_theme_stylebox_override("normal", box(base, 10, 14, edge, 0 if primary else 2))
	button.add_theme_stylebox_override("hover", box(hover, 10, 14, edge, 0 if primary else 2))
	button.add_theme_stylebox_override("pressed", box(base.darkened(0.2), 10, 14, edge, 0 if primary else 2))
	button.add_theme_stylebox_override("focus", box(Color(0, 0, 0, 0), 12, 14, Color.WHITE, 3))
	var text_colour: Color = INK if primary else Color.WHITE
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(key, text_colour)

# A segment in a row of toggle buttons (difficulty, laps): yellow when chosen
static func style_segment(button: Button) -> void:
	button.toggle_mode = true
	button.add_theme_font_override("font", display_font())
	button.add_theme_font_size_override("font_size", 18)
	button.add_theme_stylebox_override("normal", box(Color(1, 1, 1, 0.07), 8, 10, Color(1, 1, 1, 0.18), 2))
	button.add_theme_stylebox_override("hover", box(Color(1, 1, 1, 0.16), 8, 10, Color(1, 1, 1, 0.35), 2))
	button.add_theme_stylebox_override("pressed", box(YELLOW, 8, 10, YELLOW, 2))
	button.add_theme_stylebox_override("hover_pressed", box(YELLOW.lightened(0.2), 8, 10, YELLOW, 2))
	button.add_theme_stylebox_override("focus", box(Color(0, 0, 0, 0), 9, 10, Color.WHITE, 2))
	button.add_theme_color_override("font_color", Color.WHITE)
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.add_theme_color_override("font_pressed_color", INK)
	button.add_theme_color_override("font_hover_pressed_color", INK)
	button.add_theme_color_override("font_focus_color", Color.WHITE)
