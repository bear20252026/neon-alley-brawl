extends RefCounted
## Shared look for every screen: slanted neon buttons, dark glass panels and
## display-font titles. Change colours here to reskin the whole shell.

const DISPLAY := preload("res://assets/template/fonts/display/display_heading.tres")
const DISPLAY_SMALL := preload("res://assets/template/fonts/display/display_heading_small.tres")
const BOLD := preload("res://assets/template/fonts/ui_bold.tres")
const MEDIUM := preload("res://assets/template/fonts/ui_medium.tres")

const CYAN := Color("#35f0ff")
const MAGENTA := Color("#ff3fa4")
const YELLOW := Color("#ffd23b")
const LIME := Color("#8cff5a")
const INK := Color("#0b0616")
const PANEL := Color(0.07, 0.035, 0.14, 0.92)
const TEXT := Color("#f3ecff")
const DIM := Color("#a996c9")


static func box(bg: Color, border: Color, width: int = 2, skew: float = 0.0, glow: float = 0.0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(width)
	s.skew = Vector2(skew, 0)
	s.content_margin_left = 18
	s.content_margin_right = 18
	s.content_margin_top = 8
	s.content_margin_bottom = 8
	s.anti_aliasing = true
	if glow > 0.0:
		s.shadow_color = Color(border, 0.45)
		s.shadow_size = int(glow)
	return s


static func panel(border: Color = CYAN) -> PanelContainer:
	var p := PanelContainer.new()
	var s := box(PANEL, border, 2, 0.0, 14.0)
	s.content_margin_left = 34
	s.content_margin_right = 34
	s.content_margin_top = 26
	s.content_margin_bottom = 26
	p.add_theme_stylebox_override("panel", s)
	return p


static func label(text: String, size: int = 22, color: Color = TEXT, display: bool = false, outline: int = 0) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", DISPLAY if display else BOLD)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if outline > 0:
		l.add_theme_color_override("font_outline_color", INK)
		l.add_theme_constant_override("outline_size", outline)
	return l


static func button(text: String, width: float = 380.0, accent: Color = MAGENTA) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(width, 54)
	b.focus_mode = Control.FOCUS_ALL
	b.add_theme_font_override("font", DISPLAY)
	b.add_theme_font_size_override("font_size", 26)
	b.add_theme_color_override("font_color", TEXT)
	b.add_theme_color_override("font_hover_color", INK)
	b.add_theme_color_override("font_focus_color", INK)
	b.add_theme_color_override("font_pressed_color", INK)
	b.add_theme_color_override("font_hover_pressed_color", INK)
	b.add_theme_stylebox_override("normal", box(Color(0.1, 0.05, 0.2, 0.9), Color("#5a3f8a"), 2, -0.28))
	b.add_theme_stylebox_override("hover", box(accent, Color.WHITE, 2, -0.28, 12.0))
	b.add_theme_stylebox_override("focus", box(accent, Color.WHITE, 3, -0.28, 16.0))
	b.add_theme_stylebox_override("pressed", box(accent.lightened(0.3), Color.WHITE, 3, -0.28, 18.0))
	b.mouse_entered.connect(func() -> void:
		if not b.has_focus():
			b.grab_focus())
	b.focus_entered.connect(func() -> void:
		Sfx.ui("ui_move")
		var tw := b.create_tween()
		b.pivot_offset = b.size / 2.0
		tw.tween_property(b, "scale", Vector2(1.05, 1.05), 0.06)
		tw.tween_property(b, "scale", Vector2.ONE, 0.1))
	b.pressed.connect(func() -> void: Sfx.ui("ui_confirm"))
	return b


## Wire up/down focus for a vertical list and focus the first entry.
static func chain_focus(buttons: Array) -> void:
	for i in buttons.size():
		var b: Control = buttons[i]
		b.focus_neighbor_top = b.get_path_to(buttons[(i - 1 + buttons.size()) % buttons.size()])
		b.focus_neighbor_bottom = b.get_path_to(buttons[(i + 1) % buttons.size()])
		b.focus_neighbor_left = b.get_path()
		b.focus_neighbor_right = b.get_path()


## Anchor a control to a preset point of its parent and offset it from there.
static func place(c: Control, preset: int, offset: Vector2, size: Vector2 = Vector2.ZERO) -> void:
	c.set_anchors_preset(preset as Control.LayoutPreset)
	c.offset_left = offset.x
	c.offset_top = offset.y
	c.offset_right = offset.x + size.x
	c.offset_bottom = offset.y + size.y


static func dim_backdrop(alpha: float = 0.72) -> ColorRect:
	var c := ColorRect.new()
	c.color = Color(0.03, 0.01, 0.07, alpha)
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	c.mouse_filter = Control.MOUSE_FILTER_STOP
	return c


## Slide + fade a control in.
static func pop_in(c: Control, delay: float = 0.0, from: Vector2 = Vector2(0, 24)) -> void:
	c.modulate.a = 0.0
	var target := c.position
	c.position += from
	var tw := c.create_tween()
	tw.tween_interval(delay)
	tw.tween_property(c, "modulate:a", 1.0, 0.18)
	tw.parallel().tween_property(c, "position", target, 0.26).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


static func key_hint(action: String) -> String:
	return preload("res://scripts/core/input_setup.gd").label(action, "gamepad" if Game.last_device == "gamepad" else "keyboard")


static func fmt_time(s: float) -> String:
	var t := int(s)
	return "%d:%02d" % [t / 60, t % 60]
