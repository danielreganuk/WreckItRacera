class_name UIStyle
extends RefCounted

# Shared motorsport design system for the menu, showroom, track selector and race HUD:
# dark carbon glass panels, rally-livery accents, heavy forward-slanted display typography,
# drop-shadow depth, and crisp synthesized UI sound feedback.

const YELLOW := Color(1.0, 0.78, 0.15)
const NAVY := Color(0.05, 0.15, 0.48)
const SKY := Color(0.18, 0.56, 0.96)
const CYAN := Color(0.20, 0.86, 1.0)
const RED := Color(0.92, 0.13, 0.12)
const EMERALD := Color(0.18, 0.86, 0.48)
const INK := Color(0.04, 0.05, 0.07)
const PANEL := Color(0.04, 0.055, 0.095, 0.84)
const PANEL_ELEVATED := Color(0.06, 0.08, 0.14, 0.92)
const BORDER_GLASS := Color(1.0, 1.0, 1.0, 0.15)
const MUTED := Color(0.68, 0.73, 0.82)

static var _display: FontVariation
static var _body: SystemFont
static var _sfx_player: AudioStreamPlayer

# Heavy and slanted forward, for titles, numbers and buttons
static func display_font() -> Font:
	if _display == null:
		var heavy := SystemFont.new()
		heavy.font_names = PackedStringArray(["Arial", "Segoe UI", "Helvetica Neue", "DejaVu Sans", "sans-serif"])
		heavy.font_weight = 900
		_display = FontVariation.new()
		_display.base_font = heavy
		_display.variation_transform = Transform2D(Vector2(1, 0.20), Vector2(0, 1), Vector2.ZERO)
	return _display

static func body_font() -> Font:
	if _body == null:
		_body = SystemFont.new()
		_body.font_names = PackedStringArray(["Segoe UI", "Helvetica Neue", "DejaVu Sans", "sans-serif"])
		_body.font_weight = 600
	return _body

static func play_sfx(node: Node, stream: AudioStream, volume_db: float = -12.0) -> void:
	if node == null or not node.is_inside_tree() or stream == null:
		return
	var root := node.get_tree().root
	if not is_instance_valid(_sfx_player):
		_sfx_player = AudioStreamPlayer.new()
		_sfx_player.name = "_UISfxPlayer"
		root.add_child(_sfx_player)
	_sfx_player.stream = stream
	_sfx_player.volume_db = volume_db
	_sfx_player.play()

static func wire_button_fx(button: Button, is_confirm: bool = false, is_back: bool = false) -> void:
	if button == null or button.has_meta("_ui_fx_wired"):
		return
	button.set_meta("_ui_fx_wired", true)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.mouse_entered.connect(func():
		if not button.disabled:
			play_sfx(button, Synth.ui_hover(), -18.0))
	button.pressed.connect(func():
		var sfx: AudioStream = Synth.ui_confirm() if is_confirm else (Synth.ui_back() if is_back else Synth.ui_click())
		play_sfx(button, sfx, -11.0 if is_confirm else -13.0))

static func box(colour: Color, radius: int = 12, padding: int = 12, border_colour: Color = Color(0, 0, 0, 0),
		border: int = 0, shadow_size: int = 0, shadow_colour: Color = Color(0, 0, 0, 0.42), shadow_offset: Vector2 = Vector2(0, 4)) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = colour
	b.set_corner_radius_all(radius)
	b.set_content_margin_all(padding)
	b.border_color = border_colour
	b.set_border_width_all(border)
	b.anti_aliasing = true
	if shadow_size > 0:
		b.shadow_size = shadow_size
		b.shadow_color = shadow_colour
		b.shadow_offset = shadow_offset
	return b

static func glass_panel(radius: int = 14, padding: int = 16, border_colour: Color = BORDER_GLASS, border: int = 1, shadow_size: int = 14) -> StyleBoxFlat:
	return box(PANEL, radius, padding, border_colour, border, shadow_size, Color(0.0, 0.0, 0.0, 0.48), Vector2(0, 6))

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

static func pill_badge(text: String, bg: Color, text_col: Color = INK, font_size: int = 11) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := box(bg, 6, 4)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 3
	sb.content_margin_bottom = 3
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lbl := label(text, font_size, true, text_col)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(lbl)
	return p

# The livery's three motorsport stripes as a crisp horizontal accent bar
static func stripes(width: float, height: float = 4.0, gap: float = 2.0) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", int(gap))
	var fractions := [0.46, 0.30, 0.24]
	var colours := [NAVY.lightened(0.18), SKY, RED]
	for i in 3:
		var bar := ColorRect.new()
		bar.color = colours[i]
		bar.custom_minimum_size = Vector2(maxf(width * fractions[i] - gap, 6.0), height)
		bar.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		row.add_child(bar)
	return row

# Main buttons: glowing gold (primary) or sleek frosted carbon (secondary)
static func style_button(button: Button, primary: bool, font_size: int = 24) -> void:
	button.add_theme_font_override("font", display_font())
	button.add_theme_font_size_override("font_size", font_size)
	if primary:
		var normal := box(YELLOW, 10, 12, Color(1.0, 0.92, 0.55, 0.55), 1, 14, Color(1.0, 0.78, 0.15, 0.32), Vector2(0, 4))
		var hover := box(YELLOW.lightened(0.16), 10, 12, Color(1.0, 0.96, 0.75, 0.85), 1, 18, Color(1.0, 0.82, 0.22, 0.48), Vector2(0, 4))
		var pressed := box(YELLOW.darkened(0.15), 10, 12, Color(1.0, 0.85, 0.3, 0.5), 1, 6, Color(0, 0, 0, 0.4), Vector2(0, 2))
		button.add_theme_stylebox_override("normal", normal)
		button.add_theme_stylebox_override("hover", hover)
		button.add_theme_stylebox_override("pressed", pressed)
		button.add_theme_stylebox_override("focus", box(YELLOW, 10, 12, Color.WHITE, 2, 16, Color(1.0, 0.82, 0.2, 0.42), Vector2(0, 4)))
	else:
		var normal := box(Color(0.08, 0.10, 0.16, 0.72), 10, 12, Color(1, 1, 1, 0.24), 1, 8, Color(0, 0, 0, 0.35), Vector2(0, 3))
		var hover := box(Color(0.14, 0.17, 0.25, 0.88), 10, 12, YELLOW, 2, 10, Color(0, 0, 0, 0.4), Vector2(0, 3))
		var pressed := box(Color(0.06, 0.08, 0.13, 0.90), 10, 12, YELLOW, 2)
		button.add_theme_stylebox_override("normal", normal)
		button.add_theme_stylebox_override("hover", hover)
		button.add_theme_stylebox_override("pressed", pressed)
		button.add_theme_stylebox_override("focus", box(Color(0.12, 0.15, 0.22, 0.82), 10, 12, Color.WHITE, 2))
	var text_colour: Color = INK if primary else Color.WHITE
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		button.add_theme_color_override(key, text_colour)
	wire_button_fx(button, primary)

# A segment in a row of toggle buttons (difficulty, laps, quality): illuminated yellow pill when chosen
static func style_segment(button: Button) -> void:
	button.toggle_mode = true
	button.add_theme_font_override("font", display_font())
	button.add_theme_font_size_override("font_size", 16)
	button.add_theme_stylebox_override("normal", box(Color(1, 1, 1, 0.06), 8, 8, Color(1, 1, 1, 0.16), 1))
	button.add_theme_stylebox_override("hover", box(Color(1, 1, 1, 0.15), 8, 8, Color(1, 1, 1, 0.38), 1))
	button.add_theme_stylebox_override("pressed", box(YELLOW, 8, 8, Color(1, 0.94, 0.65, 0.75), 1, 8, Color(1.0, 0.78, 0.15, 0.28), Vector2(0, 2)))
	button.add_theme_stylebox_override("hover_pressed", box(YELLOW.lightened(0.14), 8, 8, Color(1, 0.96, 0.75, 0.9), 1, 10, Color(1.0, 0.78, 0.15, 0.36), Vector2(0, 2)))
	button.add_theme_stylebox_override("focus", box(Color(1, 1, 1, 0.08), 8, 8, Color.WHITE, 2))
	button.add_theme_color_override("font_color", Color(0.92, 0.94, 0.98))
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.add_theme_color_override("font_pressed_color", INK)
	button.add_theme_color_override("font_hover_pressed_color", INK)
	button.add_theme_color_override("font_focus_color", Color.WHITE)
	wire_button_fx(button)
