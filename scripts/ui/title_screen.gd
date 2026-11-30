extends Control
## Title screen: pixel key art, flickering neon logo, main menu and best record.

signal start_pressed
signal settings_pressed
signal controls_pressed

const UI = preload("res://scripts/ui/ui_kit.gd")
const L10n = preload("res://scripts/localization/l10n.gd")

var art: TextureRect
var logo_main: Label
var logo_sub: Label
var logo_cn: Label
var tagline: Label
var best_label: Label
var buttons: Array = []
var lang_btn: Button
var _t := 0.0
var rain: CPUParticles2D


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	art = TextureRect.new()
	art.texture = preload("res://assets/game/ui/keyart.png")
	art.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(art)
	var shade := TextureRect.new()
	var g := GradientTexture2D.new()
	var gr := Gradient.new()
	gr.set_color(0, Color(0.02, 0.0, 0.06, 0.92))
	gr.set_color(1, Color(0.02, 0.0, 0.06, 0.0))
	g.gradient = gr
	g.fill_from = Vector2(0, 0)
	g.fill_to = Vector2(0.62, 0)
	shade.texture = g
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	add_child(shade)
	_build_rain()

	var col := VBoxContainer.new()
	col.position = Vector2(84, 64)
	col.add_theme_constant_override("separation", 0)
	add_child(col)
	logo_cn = UI.label("霓虹街头", 40, UI.CYAN, true, 10)
	col.add_child(logo_cn)
	logo_main = UI.label("NEON ALLEY", 104, UI.MAGENTA, true, 18)
	logo_main.add_theme_color_override("font_shadow_color", Color(1.0, 0.25, 0.65, 0.55))
	logo_main.add_theme_constant_override("shadow_offset_x", 0)
	logo_main.add_theme_constant_override("shadow_offset_y", 0)
	logo_main.add_theme_constant_override("shadow_outline_size", 30)
	col.add_child(logo_main)
	logo_sub = UI.label("B R A W L", 58, UI.YELLOW, true, 14)
	logo_sub.add_theme_constant_override("line_spacing", -20)
	col.add_child(logo_sub)
	tagline = UI.label("", 20, UI.TEXT, false, 6)
	col.add_child(tagline)

	var menu := VBoxContainer.new()
	menu.position = Vector2(96, 400)
	menu.add_theme_constant_override("separation", 14)
	add_child(menu)
	for pair in [["title.start", start_pressed], ["title.controls", controls_pressed], ["title.settings", settings_pressed]]:
		var b := UI.button("", 380.0, UI.MAGENTA if pair[0] == "title.start" else UI.CYAN)
		b.set_meta("key", pair[0])
		var sig: Signal = pair[1]
		b.pressed.connect(func() -> void: sig.emit())
		menu.add_child(b)
		buttons.append(b)
	UI.chain_focus(buttons)

	best_label = UI.label("", 18, UI.DIM, false, 6)
	UI.place(best_label, Control.PRESET_BOTTOM_LEFT, Vector2(96, -60))
	add_child(best_label)

	lang_btn = UI.button("", 170.0, UI.YELLOW)
	lang_btn.add_theme_font_size_override("font_size", 20)
	lang_btn.custom_minimum_size = Vector2(170, 44)
	UI.place(lang_btn, Control.PRESET_TOP_RIGHT, Vector2(-206, 28), Vector2(170, 44))
	lang_btn.focus_mode = Control.FOCUS_NONE
	lang_btn.pressed.connect(func() -> void:
		Game.set_setting("language", "en" if L10n.is_zh() else "zh-CN")
		refresh())
	add_child(lang_btn)
	refresh()
	Game.locale_changed.connect(refresh)
	for i in buttons.size():
		(buttons[i] as Control).modulate.a = 0.0
		var tw := create_tween()
		tw.tween_interval(0.25 + i * 0.08)
		tw.tween_property(buttons[i], "modulate:a", 1.0, 0.2)
	(buttons[0] as Button).grab_focus.call_deferred()


func _build_rain() -> void:
	rain = CPUParticles2D.new()
	var gt := GradientTexture2D.new()
	gt.width = 2
	gt.height = 16
	gt.fill_to = Vector2(0, 1)
	var gr := Gradient.new()
	gr.set_color(0, Color(0.7, 0.8, 1.0, 0.0))
	gr.set_color(1, Color(0.8, 0.9, 1.0, 0.5))
	gt.gradient = gr
	rain.texture = gt
	rain.amount = 140 if Game.fx_high() else 40
	rain.lifetime = 0.8
	rain.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	rain.emission_rect_extents = Vector2(1100, 10)
	rain.position = Vector2(700, -40)
	rain.direction = Vector2(-0.18, 1)
	rain.spread = 2.0
	rain.gravity = Vector2.ZERO
	rain.initial_velocity_min = 1000.0
	rain.initial_velocity_max = 1200.0
	rain.rotation = 0.18
	rain.preprocess = 1.0
	add_child(rain)


func refresh() -> void:
	for b: Button in buttons:
		b.text = L10n.t(String(b.get_meta("key")))
	tagline.text = L10n.t("title.tagline")
	lang_btn.text = "EN / 中文"
	if int(Game.best.score) > 0:
		var key := "title.best_line" if String(Game.best.rank) != "" else "title.best_line_norank"
		best_label.text = L10n.t(key, {"score": "%07d" % int(Game.best.score), "rank": Game.best.rank, "combo": Game.best.combo})
	else:
		best_label.text = L10n.t("title.no_best")


func _process(delta: float) -> void:
	_t += delta
	# neon flicker + slow push-in on the art
	var flick := 1.0
	var ph := fmod(_t, 4.3)
	if ph > 3.9 and ph < 4.05:
		flick = 0.35 if int(_t * 40.0) % 2 == 0 else 1.0
	logo_main.modulate = Color(flick, flick, flick, 1)
	art.pivot_offset = art.size * Vector2(0.7, 0.5)
	art.scale = Vector2.ONE * (1.02 + sin(_t * 0.25) * 0.02)
	logo_sub.modulate.a = 0.85 + sin(_t * 3.0) * 0.15
