extends "res://scripts/world/enemy.gd"
## Knife Dancer: keeps his distance, lines up on your depth lane and throws.
## Counterplay: step off his lane, jump or roll through the knife, or time an
## attack to bat the knife back at him. Close in fast - he is fragile but flees.

var flee_cd := 0.0
var throw_cd := 0.0


func _anims() -> Dictionary:
	return {
		"idle": {"frames": ["idle"], "fps": 1},
		"walk": {"frames": ["walk1", "walk2", "walk3", "walk4", "walk5", "walk6", "walk7", "walk8"], "fps": 9},
		"hurt": {"frames": ["hurt"], "fps": 1},
		"down": {"frames": ["down"], "fps": 1},
		"getup": {"frames": ["hurt"], "fps": 1},
		"flip": {"frames": ["backflip"], "fps": 1},
	}


func _ready() -> void:
	super._ready()
	radius = 12.0
	throw_cd = randf_range(0.6, 1.4)


func _tick(delta: float) -> void:
	flee_cd = maxf(0.0, flee_cd - delta)
	throw_cd = maxf(0.0, throw_cd - delta)
	if state == "flip":
		sprite.play("flip")
		z += vz * delta
		vz -= gravity() * delta
		pos.x += vel.x * delta
		_clamp()
		sprite.rotation = -facing * clampf(state_t / 0.5, 0.0, 1.0) * TAU
		if z <= 0.0 and vz < 0.0:
			z = 0.0
			sprite.rotation = 0.0
			squash = Vector2(1.2, 0.85)
			stage.call("dust", pos, 0.7)
			set_state("idle")
		return
	super._tick(delta)


func _brain(delta: float, p: Actor) -> void:
	var dx := p.pos.x - pos.x
	var adx := absf(dx)
	_face(p)
	var keep: Array = def.get("keep_distance", [130, 210])
	if adx < float(def.get("flee_distance", 70)) and flee_cd <= 0.0 and p.state not in ["down", "dead"]:
		_backflip(-signf(dx))
		return
	side = -1 if dx > 0.0 else 1
	var desired_x := p.pos.x + side * lerpf(float(keep[0]), float(keep[1]), 0.5)
	var view: Rect2 = stage.call("view_rect")
	desired_x = clampf(desired_x, view.position.x + 24.0, view.end.x - 24.0)
	if absf(desired_x - p.pos.x) < float(keep[0]) * 0.7:
		desired_x = p.pos.x - side * float(keep[0])   # cornered: switch sides
	var target := Vector2(desired_x, p.pos.y)
	var aligned := absf(p.pos.y - pos.y) < 6.0
	if aligned and adx > 90.0 and adx < 300.0 and throw_cd <= 0.0 and think_t <= 0.0 and stage.call("request_token", self, "knife"):
		has_token = true
		_begin_attack()
		return
	var to := target - pos
	if to.length() > 5.0:
		var v := Vector2(clampf(to.x / 20.0, -1, 1) * float(def.get("speed", 88.0)), clampf(to.y / 8.0, -1, 1) * float(def.get("depth_speed", 70.0)))
		v += stage.call("separation", self) * 50.0
		pos += v * delta
		_clamp()
		sprite.play("walk")
	else:
		sprite.play("idle")


func _backflip(dir: float) -> void:
	flee_cd = float(def.get("flee_cooldown", 2.4))
	set_state("flip")
	vz = 250.0
	vel.x = dir * 170.0
	Sfx.play("jump", 0.1, -4.0)


func _begin_attack() -> void:
	var a: Dictionary = def.get("attack", {})
	combo_left = 0
	var mv := {
		"frame": "throw", "windup_frame": "windup", "startup": a.get("windup", 0.55), "active": a.get("active", 0.08),
		"recovery": a.get("recovery", 0.55), "damage": 0, "reach": [0, 0], "no_hitbox": true,
	}
	start_attack("throw", mv)
	Sfx.play("charge_up", 0.1, -10.0)


func _on_active_start() -> void:
	var a: Dictionary = def.get("attack", {})
	stage.call("spawn_knife", self, float(a.get("damage", 10)), float(a.get("knife_speed", 250.0)))
	throw_cd = randf_range(1.6, 2.6)


func _on_attack_done(id: String) -> void:
	super._on_attack_done(id)
	throw_cd = maxf(throw_cd, 1.2)
