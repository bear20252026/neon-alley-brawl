extends Node2D
## World-space juice: hit sparks, pixel particles, dust, afterimages and
## screen-space popup words. Quality "low" trims particle counts.

const L10n = preload("res://scripts/localization/l10n.gd")
const DISPLAY_FONT := preload("res://assets/template/fonts/display/display_heading.tres")
var textures := {}
var popup_layer: CanvasLayer
var camera: Camera2D


func tex(n: String) -> Texture2D:
	if not textures.has(n):
		textures[n] = load("res://assets/game/sprites/fx_%s.png" % n)
	return textures[n]


func q(n: int) -> int:
	return n if Game.fx_high() else maxi(1, n / 3)


## Pop a sprite effect: quick scale-in, hold, fade.
func flash_fx(n: String, at: Vector2, z_idx: int, scale_: float = 1.0, flip: int = 1, color: Color = Color(1, 1, 1, 1), dur: float = 0.22, rot: float = 0.0) -> void:
	var s := Sprite2D.new()
	s.texture = tex(n)
	s.position = at
	s.z_index = z_idx + 2
	s.rotation = rot
	s.modulate = color
	s.scale = Vector2(0.4 * scale_ * flip, 0.4 * scale_)
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	if n != "dust":
		s.material = mat
	add_child(s)
	var tw := s.create_tween()
	tw.tween_property(s, "scale", Vector2(scale_ * flip, scale_), dur * 0.3).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(s, "rotation", rot + randf_range(-0.3, 0.3), dur)
	tw.tween_property(s, "modulate:a", 0.0, dur * 0.7)
	tw.tween_callback(s.queue_free)


## Square pixel particles flying out of a point.
func burst(at: Vector2, z_idx: int, colors: Array, amount: int = 14, speed: float = 160.0, dir: int = 0, gravity_y: float = 380.0, size: float = 2.0, life: float = 0.45) -> void:
	var p := CPUParticles2D.new()
	p.position = at
	p.z_index = z_idx + 3
	p.one_shot = true
	p.explosiveness = 0.95
	p.amount = q(amount)
	p.lifetime = life
	p.direction = Vector2(dir, -0.6) if dir != 0 else Vector2(0, -1)
	p.spread = 70.0 if dir != 0 else 180.0
	p.initial_velocity_min = speed * 0.4
	p.initial_velocity_max = speed
	p.gravity = Vector2(0, gravity_y)
	p.scale_amount_min = size
	p.scale_amount_max = size * 1.6
	p.damping_min = 40.0
	p.damping_max = 90.0
	var g := Gradient.new()
	g.set_color(0, colors[0])
	g.set_color(1, Color(colors[-1], 0.0))
	p.color_ramp = g
	add_child(p)
	p.emitting = true
	get_tree().create_timer(life + 0.2, false).timeout.connect(p.queue_free)


func dust(at: Vector2, strength: float = 1.0) -> void:
	for i in (2 if Game.fx_high() else 1):
		flash_fx("dust", at + Vector2(randf_range(-10, 10), -4), int(at.y), 0.45 * strength + randf() * 0.2, 1, Color(0.8, 0.75, 0.95, 0.75), 0.35)
	if Game.fx_high():
		burst(at, int(at.y), [Color(0.75, 0.7, 0.9, 0.8), Color(0.4, 0.35, 0.55)], int(6 * strength), 70.0, 0, 120.0, 2.0, 0.4)


func afterimage(a: Node2D, color: Color = Color(0.2, 0.95, 1.0, 0.55)) -> void:
	var src: Sprite2D = a.get("sprite")
	if src == null:
		return
	var g := Sprite2D.new()
	g.texture = src.texture
	g.region_enabled = true
	g.region_rect = src.region_rect
	g.centered = false
	g.offset = src.offset
	g.global_position = src.global_position
	g.rotation = src.rotation
	g.scale = src.scale
	g.z_index = a.z_index - 1
	g.modulate = color
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	g.material = mat
	add_child(g)
	var tw := g.create_tween()
	tw.tween_property(g, "modulate:a", 0.0, 0.28)
	tw.tween_callback(g.queue_free)


## Big readable words ("GUARD BREAK!") drawn in the UI layer above a world point.
func popup(world_at: Vector2, text_key: String, color: Color, size: int = 30, rise: float = 40.0) -> void:
	if popup_layer == null or camera == null:
		return
	var l := Label.new()
	l.text = L10n.t(text_key)
	l.add_theme_font_override("font", DISPLAY_FONT)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color(0.05, 0.0, 0.1))
	l.add_theme_constant_override("outline_size", 10)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var screen := world_to_screen(world_at)
	l.size = Vector2(360, 60)
	l.pivot_offset = l.size / 2.0
	l.position = screen - l.size / 2.0
	l.scale = Vector2(0.3, 0.3)
	popup_layer.add_child(l)
	var tw := l.create_tween()
	tw.tween_property(l, "scale", Vector2(1.15, 1.15), 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "scale", Vector2.ONE, 0.08)
	tw.tween_property(l, "position:y", l.position.y - rise, 0.55).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 0.55).set_delay(0.25)
	tw.tween_callback(l.queue_free)


func world_to_screen(p: Vector2) -> Vector2:
	return get_viewport().get_canvas_transform() * p
