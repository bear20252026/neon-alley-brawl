extends Control
## In-game HUD. Listens to Stage.event and draws the player/enemy/boss bars,
## the combo counter with its rating, GO arrow, banners and contextual hints.

const UI = preload("res://scripts/ui/ui_kit.gd")
const L10n = preload("res://scripts/localization/l10n.gd")
const InputSetup = preload("res://scripts/core/input_setup.gd")


class Bar:
	extends Control
	var value := 1.0
	var ghost := 1.0
	var fill := Color("#35f0ff")
	var fill2 := Color("#8cff5a")
	var back := Color(0.08, 0.03, 0.16, 0.9)
	var segments := 12
	var slant := 10.0
	var marker := -1.0

	func _process(delta: float) -> void:
		if ghost > value:
			ghost = maxf(value, ghost - delta * 0.45)
		else:
			ghost = value
		queue_redraw()

	func _para(x0: float, x1: float, h: float) -> PackedVector2Array:
		return PackedVector2Array([Vector2(x0 + slant, 0), Vector2(x1 + slant, 0), Vector2(x1, h), Vector2(x0, h)])

	func _draw() -> void:
		var w := size.x - slant
		var h := size.y
		draw_colored_polygon(_para(-3, w + 3, h + 3) * Transform2D(0, Vector2(0, 1.5)), Color(0, 0, 0, 0.6))
		draw_colored_polygon(_para(0, w, h), back)
		if ghost > value:
			draw_colored_polygon(_para(w * value, w * ghost, h), Color(1, 1, 1, 0.85))
		if value > 0.0:
			var c := fill.lerp(Color("#ff3b3b"), clampf(1.0 - value * 3.0, 0.0, 1.0)) if fill2 != Color.TRANSPARENT else fill
			draw_colored_polygon(_para(0, w * value, h), c)
			draw_colored_polygon(_para(0, w * value, h * 0.35), Color(1, 1, 1, 0.25))
		for i in range(1, segments):
			var x := w * float(i) / segments
			draw_line(Vector2(x + slant, 0), Vector2(x, h), Color(0, 0, 0, 0.45), 2.0)
		if marker > 0.0:
			var mx := w * marker
			draw_line(Vector2(mx + slant, -3), Vector2(mx, h + 3), Color("#ffd23b"), 3.0)
		draw_polyline(_para(0, w, h) + PackedVector2Array([Vector2(slant, 0)]), Color(1, 1, 1, 0.8), 2.0)


var stage: Node
var hp_bar: Bar
var enemy_bar: Bar
var boss_bar: Bar
var score_label: Label
var lives_label: Label
var name_label: Label
var time_label: Label
var enemy_name: Label
var enemy_box: Control
var enemy_t := 0.0
var focus_enemy: Actor
var combo_box: Control
var combo_num: Label
var combo_hits: Label
var combo_tier_label: Label
var combo_timer: ColorRect
var combo_fade := 0.0
var boss_box: Control
var boss_name: Label
var boss_title: Label
var go_box: Control
var banner: Control
var banner_title: Label
var banner_sub: Label
var banner_kicker: Label
var hint_box: PanelContainer
var hint_label: Label
var hint_t := 0.0
var hurt_flash: ColorRect
var letterbox_top: ColorRect
var letterbox_bot: ColorRect
var shown_score := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()


func _build() -> void:
	hurt_flash = ColorRect.new()
	hurt_flash.color = Color(1, 0.1, 0.25, 0)
	hurt_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hurt_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(hurt_flash)
	letterbox_top = _bar_rect(true)
	letterbox_bot = _bar_rect(false)

	# --- player block (top-left)
	var pl := Control.new()
	pl.position = Vector2(28, 20)
	add_child(pl)
	var portrait_bg := Panel.new()
	portrait_bg.add_theme_stylebox_override("panel", UI.box(Color(0.1, 0.04, 0.2, 0.95), UI.CYAN, 3, -0.18, 10.0))
	portrait_bg.size = Vector2(78, 78)
	pl.add_child(portrait_bg)
	var face := TextureRect.new()
	face.texture = _portrait()
	face.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	face.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	face.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	face.size = Vector2(72, 72)
	face.position = Vector2(3, 3)
	pl.add_child(face)
	name_label = UI.label(L10n.t("player.name"), 24, UI.CYAN, true, 8)
	name_label.position = Vector2(92, -4)
	pl.add_child(name_label)
	lives_label = UI.label("x3", 22, UI.YELLOW, true, 8)
	lives_label.position = Vector2(356, -2)
	pl.add_child(lives_label)
	hp_bar = Bar.new()
	hp_bar.position = Vector2(92, 30)
	hp_bar.size = Vector2(330, 22)
	pl.add_child(hp_bar)
	score_label = UI.label("000000", 30, UI.YELLOW, true, 9)
	score_label.position = Vector2(92, 54)
	pl.add_child(score_label)

	# --- enemy target bar
	enemy_box = Control.new()
	enemy_box.position = Vector2(120, 118)
	enemy_box.modulate.a = 0.0
	add_child(enemy_box)
	enemy_name = UI.label("", 18, UI.MAGENTA, true, 7)
	enemy_box.add_child(enemy_name)
	enemy_bar = Bar.new()
	enemy_bar.position = Vector2(0, 26)
	enemy_bar.size = Vector2(250, 12)
	enemy_bar.fill = UI.MAGENTA
	enemy_bar.fill2 = Color.TRANSPARENT
	enemy_bar.segments = 8
	enemy_bar.slant = 6.0
	enemy_box.add_child(enemy_bar)

	# --- time (top-centre)
	time_label = UI.label("0:00", 24, UI.TEXT, true, 8)
	time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UI.place(time_label, Control.PRESET_CENTER_TOP, Vector2(-60, 18), Vector2(120, 30))
	add_child(time_label)

	# --- combo (right)
	combo_box = Control.new()
	UI.place(combo_box, Control.PRESET_TOP_RIGHT, Vector2(-300, 96), Vector2(270, 160))
	combo_box.modulate.a = 0.0
	add_child(combo_box)
	combo_num = UI.label("0", 92, Color.WHITE, true, 14)
	combo_num.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	combo_num.size = Vector2(180, 100)
	combo_num.pivot_offset = Vector2(150, 60)
	combo_box.add_child(combo_num)
	combo_hits = UI.label(L10n.t("hud.hits"), 26, UI.CYAN, true, 8)
	combo_hits.position = Vector2(186, 46)
	combo_box.add_child(combo_hits)
	combo_timer = ColorRect.new()
	combo_timer.color = UI.CYAN
	combo_timer.position = Vector2(40, 104)
	combo_timer.size = Vector2(220, 5)
	combo_box.add_child(combo_timer)
	combo_tier_label = UI.label("", 34, UI.CYAN, true, 10)
	combo_tier_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	combo_tier_label.position = Vector2(-60, 112)
	combo_tier_label.size = Vector2(320, 44)
	combo_tier_label.pivot_offset = Vector2(260, 22)
	combo_box.add_child(combo_tier_label)

	# --- boss bar (bottom-centre)
	boss_box = Control.new()
	UI.place(boss_box, Control.PRESET_CENTER_BOTTOM, Vector2(-380, -96))
	boss_box.visible = false
	add_child(boss_box)
	boss_name = UI.label(L10n.t("enemy.boss"), 28, UI.MAGENTA, true, 9)
	boss_box.add_child(boss_name)
	boss_title = UI.label(L10n.t("enemy.boss_title"), 16, UI.DIM, false, 6)
	boss_title.position = Vector2(0, 34)
	boss_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	boss_title.size = Vector2(760, 20)
	boss_box.add_child(boss_title)
	boss_bar = Bar.new()
	boss_bar.position = Vector2(0, 58)
	boss_bar.size = Vector2(760, 22)
	boss_bar.fill = UI.MAGENTA
	boss_bar.fill2 = Color.TRANSPARENT
	boss_bar.segments = 20
	boss_bar.marker = float(Game.enemy_def("boss").get("phase2_at", 0.5))
	boss_box.add_child(boss_bar)

	# --- GO arrow (right-centre)
	go_box = Control.new()
	UI.place(go_box, Control.PRESET_CENTER_RIGHT, Vector2(-240, -40))
	go_box.visible = false
	add_child(go_box)
	var go := UI.label(L10n.t("hud.go") + " ▶", 56, UI.YELLOW, true, 12)
	go_box.add_child(go)

	# --- banner (centre)
	banner = Control.new()
	UI.place(banner, Control.PRESET_CENTER, Vector2.ZERO)
	banner.modulate.a = 0.0
	add_child(banner)
	var stripe := ColorRect.new()
	stripe.color = Color(0.05, 0.02, 0.12, 0.8)
	stripe.position = Vector2(-2000, -74)
	stripe.size = Vector2(4000, 150)
	banner.add_child(stripe)
	for yy in [-76, 74]:
		var edge := ColorRect.new()
		edge.color = UI.MAGENTA
		edge.position = Vector2(-2000, yy)
		edge.size = Vector2(4000, 3)
		banner.add_child(edge)
	banner_kicker = UI.label("", 22, UI.CYAN, true, 6)
	banner_kicker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_kicker.position = Vector2(-600, -66)
	banner_kicker.size = Vector2(1200, 30)
	banner.add_child(banner_kicker)
	banner_title = UI.label("", 64, Color.WHITE, true, 14)
	banner_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_title.position = Vector2(-600, -40)
	banner_title.size = Vector2(1200, 80)
	banner_title.pivot_offset = Vector2(600, 40)
	banner.add_child(banner_title)
	banner_sub = UI.label("", 20, UI.DIM, false, 6)
	banner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner_sub.position = Vector2(-600, 38)
	banner_sub.size = Vector2(1200, 30)
	banner.add_child(banner_sub)

	# --- hint (bottom-centre)
	hint_box = PanelContainer.new()
	hint_box.add_theme_stylebox_override("panel", UI.box(Color(0.06, 0.02, 0.13, 0.9), UI.CYAN, 2, -0.15, 10.0))
	UI.place(hint_box, Control.PRESET_CENTER_TOP, Vector2(-200, 150))
	hint_box.modulate.a = 0.0
	add_child(hint_box)
	hint_label = UI.label("", 21, UI.TEXT)
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint_box.add_child(hint_label)


func _bar_rect(top: bool) -> ColorRect:
	var r := ColorRect.new()
	r.color = Color(0, 0, 0, 1)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.anchor_left = 0.0
	r.anchor_right = 1.0
	r.anchor_top = 0.0 if top else 1.0
	r.anchor_bottom = 0.0 if top else 1.0
	r.offset_left = 0.0
	r.offset_right = 0.0
	r.offset_top = 0.0
	r.offset_bottom = 0.0
	add_child(r)
	return r


func _portrait() -> Texture2D:
	var sheet := preload("res://scripts/world/sprite_anim.gd").load_sheet("nova")
	var k: int = sheet.frames["idle1"]
	var cw: int = sheet.cell[0]
	var ch: int = sheet.cell[1]
	var cols: int = sheet.cols
	var at := AtlasTexture.new()
	at.atlas = sheet.texture
	var ax: float = sheet.anchor[0]
	var head_top: float = float(sheet.anchor[1]) - float(Game.T("player.portrait_height", 108))
	at.region = Rect2((k % cols) * cw + ax - 24, (k / cols) * ch + maxf(0.0, head_top), 48, 48)
	return at


# ------------------------------------------------------------------ binding
func bind(s: Node) -> void:
	stage = s
	stage.connect("event", _on_event)
	boss_box.visible = false
	go_box.visible = false
	combo_box.modulate.a = 0.0
	enemy_box.modulate.a = 0.0
	shown_score = float(stage.get("score"))
	lives_label.text = L10n.t("hud.lives", {"n": stage.get("lives")})
	hp_bar.value = 1.0
	hp_bar.ghost = 1.0
	_set_letterbox(0.0, 0.0)


func refresh_texts() -> void:
	name_label.text = L10n.t("player.name")
	combo_hits.text = L10n.t("hud.hits")
	boss_name.text = L10n.t("enemy.boss")
	boss_title.text = L10n.t("enemy.boss_title")
	(go_box.get_child(0) as Label).text = L10n.t("hud.go") + " ▶"


func _process(delta: float) -> void:
	if stage == null or not is_instance_valid(stage):
		return
	var p: Actor = stage.get("player")
	if p:
		hp_bar.value = clampf(p.hp / p.max_hp, 0.0, 1.0)
	shown_score = move_toward(shown_score, float(stage.get("score")), maxf(40.0, absf(float(stage.get("score")) - shown_score) * 8.0) * delta)
	score_label.text = "%07d" % int(shown_score)
	time_label.text = UI.fmt_time(float(stage.get("stats").time))
	# enemy bar
	enemy_t -= delta
	if focus_enemy != null and is_instance_valid(focus_enemy) and focus_enemy.kind != "boss":
		enemy_bar.value = clampf(focus_enemy.hp / focus_enemy.max_hp, 0.0, 1.0)
	enemy_box.modulate.a = move_toward(enemy_box.modulate.a, 1.0 if enemy_t > 0.0 else 0.0, delta * 5.0)
	# combo
	var combo: int = stage.get("combo")
	if combo >= 2:
		combo_fade = 1.0
		combo_timer.size.x = 220.0 * clampf(float(stage.get("combo_t")) / float(Game.T("combo.window", 2.2)), 0.0, 1.0)
	else:
		combo_fade = move_toward(combo_fade, 0.0, delta * 1.2)
		combo_timer.size.x = 0.0
	combo_box.modulate.a = clampf(combo_fade * 2.0, 0.0, 1.0)
	# boss
	var b: Actor = stage.get("boss")
	if b != null and is_instance_valid(b) and boss_box.visible:
		boss_bar.value = clampf(b.hp / b.max_hp, 0.0, 1.0)
	# go arrow bob
	if go_box.visible:
		go_box.modulate.a = 0.55 + 0.45 * absf(sin(Time.get_ticks_msec() / 220.0))
		var gx := -240.0 + sin(Time.get_ticks_msec() / 160.0) * 10.0
		go_box.offset_left = gx
		go_box.offset_right = gx
	# hint
	if hint_t > 0.0:
		hint_t -= delta
		hint_box.modulate.a = move_toward(hint_box.modulate.a, 1.0, delta * 6.0)
	else:
		hint_box.modulate.a = move_toward(hint_box.modulate.a, 0.0, delta * 3.0)
	hurt_flash.color.a = move_toward(hurt_flash.color.a, 0.0, delta * 0.9)


func _on_event(type: String, data: Dictionary) -> void:
	match type:
		"combo":
			var n: int = data.combo
			if n >= 2:
				combo_num.text = str(n)
				var tier: int = data.tier
				var col: Color = Color.WHITE if tier < 0 else Color(String(Game.T("combo.tiers")[tier].color))
				combo_num.add_theme_color_override("font_color", Color.WHITE.lerp(col, 0.5))
				combo_num.scale = Vector2(1.45, 1.45)
				var tw := combo_num.create_tween()
				tw.tween_property(combo_num, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
				combo_num.rotation = randf_range(-0.06, 0.06)
		"combo_tier":
			var tier: int = data.tier
			var td: Dictionary = Game.T("combo.tiers")[tier]
			combo_tier_label.text = L10n.t(String(td.key))
			combo_tier_label.add_theme_color_override("font_color", Color(String(td.color)))
			combo_tier_label.scale = Vector2(2.0, 2.0)
			combo_tier_label.modulate.a = 0.0
			var tw := combo_tier_label.create_tween()
			tw.tween_property(combo_tier_label, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw.parallel().tween_property(combo_tier_label, "modulate:a", 1.0, 0.1)
			combo_timer.color = Color(String(td.color))
		"combo_end":
			var tw := combo_box.create_tween()
			combo_box.scale = Vector2.ONE
			combo_box.pivot_offset = Vector2(200, 60)
			tw.tween_property(combo_box, "scale", Vector2(1.08, 1.08), 0.08)
			tw.tween_property(combo_box, "scale", Vector2.ONE, 0.2)
			get_tree().create_timer(1.3, false).timeout.connect(func() -> void:
				if int(stage.get("combo")) < 2:
					combo_tier_label.text = ""
					combo_timer.color = UI.CYAN)
		"enemy_focus":
			var a: Actor = data.actor
			if a.kind == "boss":
				return
			focus_enemy = a
			enemy_t = 2.4
			enemy_name.text = L10n.t("enemy." + a.kind)
			enemy_bar.value = clampf(a.hp / a.max_hp, 0.0, 1.0)
			if enemy_box.modulate.a < 0.1:
				enemy_bar.ghost = enemy_bar.value
		"player_hurt":
			hurt_flash.color.a = 0.16
			var tw := hp_bar.create_tween()
			hp_bar.position.x = 92
			for i in 4:
				tw.tween_property(hp_bar, "position:x", 92.0 + (6.0 if i % 2 == 0 else -6.0), 0.03)
			tw.tween_property(hp_bar, "position:x", 92.0, 0.03)
		"lives":
			lives_label.text = L10n.t("hud.lives", {"n": maxi(0, int(data.lives))})
			var tw := lives_label.create_tween()
			lives_label.scale = Vector2(1.6, 1.6)
			tw.tween_property(lives_label, "scale", Vector2.ONE, 0.3)
		"go":
			go_box.visible = true
			show_banner("", L10n.t("msg.go") if not data.get("final", false) else L10n.t("msg.area_clear"), "", UI.YELLOW, 1.2)
		"go_off":
			go_box.visible = false
		"hint":
			show_hint(String(data.key))
		"stage_clear":
			go_box.visible = false
			var boss_down := boss_box.visible
			boss_box.visible = false
			show_banner("", L10n.t("fx.ko" if boss_down else "msg.stage_clear"), "", UI.MAGENTA if boss_down else UI.YELLOW, 2.0)
		"boss_intro":
			boss_box.visible = true
			boss_bar.value = 1.0
			boss_bar.ghost = 0.0
			var tw := boss_bar.create_tween()
			tw.tween_property(boss_bar, "ghost", 1.0, 1.0)
			_set_letterbox(64.0, 0.3)
			show_banner(L10n.t("msg.warning"), L10n.t("enemy.boss"), L10n.t("enemy.boss_title"), UI.MAGENTA, 2.2)
			get_tree().create_timer(2.0, false).timeout.connect(func() -> void: _set_letterbox(0.0, 0.4))
		"boss_dead":
			_set_letterbox(64.0, 0.3)
		"message":
			show_banner("", L10n.t(String(data.key)), "", Color(String(data.get("color", "#ffffff"))), 1.6)


func _set_letterbox(h: float, dur: float) -> void:
	for r: ColorRect in [letterbox_top, letterbox_bot]:
		var tw := r.create_tween()
		if r == letterbox_bot:
			tw.tween_property(r, "offset_top", -h, maxf(dur, 0.01))
		else:
			tw.tween_property(r, "offset_bottom", h, maxf(dur, 0.01))


func show_banner(kicker: String, title: String, sub: String, color: Color, hold: float = 1.6) -> void:
	banner_kicker.text = kicker
	banner_title.text = title
	banner_sub.text = sub
	banner_title.add_theme_color_override("font_color", color)
	banner.modulate.a = 0.0
	banner_title.scale = Vector2(1.6, 1.6)
	var tw := banner.create_tween()
	tw.tween_property(banner, "modulate:a", 1.0, 0.12)
	tw.parallel().tween_property(banner_title, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(hold)
	tw.tween_property(banner, "modulate:a", 0.0, 0.3)


func show_hint(key: String) -> void:
	var dev := "gamepad" if Game.last_device == "gamepad" else "keyboard"
	var args := {}
	for a in ["light", "heavy", "jump", "roll", "grab"]:
		args[a] = L10n.t("touch." + a) if Game.last_device == "touch" else InputSetup.label(a, dev)
	hint_label.text = L10n.t(key, args)
	hint_box.reset_size()
	var hs := hint_box.get_combined_minimum_size()
	UI.place(hint_box, Control.PRESET_CENTER_TOP, Vector2(-hs.x / 2.0, 150.0), hs)
	hint_t = 7.0
