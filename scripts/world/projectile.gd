extends Node2D
## Projectiles travelling along a depth lane: enemy knives (can be batted back),
## thrown crates and the boss ground shockwave.

var stage: Node
var kind := "knife"
var team := 1
var pos := Vector2.ZERO
var z := 40.0
var vx := 0.0
var damage := 10.0
var life := 3.0
var sprite: Sprite2D
var hit_set := {}
var spin := 0.0
var reflected := false


func setup(kind_: String, at: Vector2, height: float, speed: float, dmg: float, team_: int) -> void:
	kind = kind_
	pos = at
	z = height
	vx = speed
	damage = dmg
	team = team_
	sprite = Sprite2D.new()
	match kind:
		"knife":
			sprite.texture = load("res://assets/game/sprites/props_knife.png")
			sprite.rotation = PI / 2.0 if vx > 0.0 else -PI / 2.0
			life = 2.4
		"crate":
			sprite.texture = load("res://assets/game/sprites/props_crate.png")
			life = 1.4
		"wave":
			sprite.texture = load("res://assets/game/sprites/fx_shockwave.png")
			sprite.offset = Vector2(0, -8)
			sprite.scale = Vector2(0.7, 1.0)
			sprite.modulate = Color(1.4, 1.0, 1.4, 0.95)
			life = 2.2
	add_child(sprite)


func _physics_process(delta: float) -> void:
	if stage == null or stage.get("paused_world"):
		return
	pos.x += vx * delta
	life -= delta
	match kind:
		"crate":
			z = maxf(10.0, z - 20.0 * delta)
			sprite.rotation += signf(vx) * 12.0 * delta
		"wave":
			sprite.scale = Vector2(0.7 + sin(life * 30.0) * 0.08, 1.0 + sin(life * 22.0) * 0.15)
			if Engine.get_physics_frames() % 4 == 0:
				stage.call("dust", pos, 0.6)
	stage.call("projectile_step", self)
	var view: Rect2 = stage.call("view_rect")
	if life <= 0.0 or pos.x < view.position.x - 60.0 or pos.x > view.end.x + 60.0:
		if kind == "crate":
			stage.call("break_fx", pos, z, "crate")
		queue_free()
		return
	position = Vector2(roundf(pos.x), roundf(pos.y - z))
	z_index = int(pos.y)
	queue_redraw()


func _draw() -> void:
	if kind == "wave":
		return
	draw_set_transform(Vector2(0, z), 0.0, Vector2(1.0, 0.3))
	draw_circle(Vector2.ZERO, 7.0 if kind == "knife" else 14.0, Color(0.02, 0.0, 0.06, 0.4))
	draw_set_transform(Vector2.ZERO)


func reflect() -> void:
	reflected = true
	team = 0
	vx = -vx * 1.35
	damage *= 1.5
	hit_set = {}
	life = 1.6
	sprite.rotation = PI / 2.0 if vx > 0.0 else -PI / 2.0
	sprite.modulate = Color(0.6, 1.6, 1.8)
