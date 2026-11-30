extends "res://scripts/world/enemy.gd"
## BARON VEX, boss of the Neon Serpents. Super armour while attacking, a poise
## meter that finishers break, a ground-slam shockwave you must jump, and a
## bull charge that leaves him dizzy if he hits the arena wall.

signal phase_changed(phase: int)

var phase := 1
var poise_acc := 0.0
var charge_dir := 1
var charge_hit := false
var roared_phase2 := false
var intro_done := false
var pattern_i := 0


func _anims() -> Dictionary:
	return {
		"idle": {"frames": ["idle"], "fps": 1},
		"walk": {"frames": ["walk1", "walk2", "walk3", "walk4", "walk6", "walk7", "walk8"], "fps": 5},
		"hurt": {"frames": ["hurt"], "fps": 1},
		"down": {"frames": ["down"], "fps": 1},
		"getup": {"frames": ["getup"], "fps": 1},
		"dizzy": {"frames": ["dizzy"], "fps": 1},
		"roar": {"frames": ["roar"], "fps": 1},
	}


func _ready() -> void:
	super._ready()
	radius = 24.0
	shadow_size = 30.0
	body_height = 140.0


func speed_mult() -> float:
	return float(def.get("phase2_speed_mult", 1.25)) if phase == 2 else 1.0


func can_be_hit() -> bool:
	return super.can_be_hit() and state not in ["roar", "intro"] and entered


func _tick(delta: float) -> void:
	if entered and not intro_done and state == "idle":
		set_state("intro")
		stage.call("boss_intro", self)
	match state:
		"intro":
			sprite.play("roar")
			if state_t > 1.4:
				intro_done = true
				set_state("idle")
				think_t = 0.6
			return
		"roar":
			sprite.play("roar")
			if state_t > 1.3:
				set_state("idle")
				think_t = 0.4
			return
		"dizzy":
			sprite.play("dizzy")
			if state_t > float(def.get("stun_time", 2.2)):
				set_state("idle")
				think_t = 0.3
			return
		"charge_windup":
			sprite.play("punch_windup")
			flash_color = Color("#ff3fa4")
			flash_t = 0.06 if int(state_t * 14.0) % 2 == 0 else 0.0
			if state_t > float(def.charge.windup) / speed_mult():
				set_state("charging")
				charge_hit = false
				Sfx.play("charge")
			return
		"charging":
			sprite.play("charge")
			var c: Dictionary = def.charge
			pos.x += charge_dir * float(c.speed) * speed_mult() * delta
			if int(state_t * 20.0) % 2 == 0:
				stage.call("dust", pos, 0.8)
				stage.call("afterimage", self)
			stage.call("resolve_attack", self, {"damage": c.damage, "reach": [-10, 40], "knock": 280, "launch": 200, "knockdown": true,
				"hitstop": 8, "shake": 0.5, "sfx": "hit_heavy", "fx": "burst", "depth": 18})
			var view: Rect2 = stage.call("view_rect")
			if (charge_dir > 0 and pos.x > view.end.x - 30.0) or (charge_dir < 0 and pos.x < view.position.x + 30.0):
				_clamp()
				stage.call("shake", 0.7)
				Sfx.play("boss_slam")
				stage.call("dust", pos + Vector2(charge_dir * 20, 0), 2.0)
				set_state("dizzy")
				stage.call("popup_text", pos + Vector2(0, -160), "fx.dizzy", Color("#ffd23b"))
			elif state_t > float(c.time):
				set_state("idle")
				think_t = float(c.recovery)
			return
	super._tick(delta)


func _brain(_delta: float, p: Actor) -> void:
	if phase == 1 and hp <= max_hp * float(def.get("phase2_at", 0.5)):
		_enter_phase2()
		return
	var dx := p.pos.x - pos.x
	var adx := absf(dx)
	var ady := absf(p.pos.y - pos.y)
	_face(p)
	if think_t <= 0.0 and p.state not in ["down", "getup", "dead", "spawn"]:
		pattern_i += 1
		if adx < 86.0 and ady < 14.0:
			_melee(randf() < 0.55)
			return
		if adx > 170.0 and ady < 22.0 and randf() < (0.55 if phase == 2 else 0.4):
			_start_charge(1 if dx > 0.0 else -1)
			return
		if adx < 240.0 and randf() < (0.4 if phase == 2 else 0.28):
			_melee_slam()
			return
	# approach: line up on the player's lane
	var target := Vector2(p.pos.x - signf(dx) * 60.0, p.pos.y)
	var to := target - pos
	if to.length() > 6.0:
		var v := Vector2(clampf(to.x / 20.0, -1, 1) * float(def.speed) * speed_mult(), clampf(to.y / 8.0, -1, 1) * float(def.depth_speed) * speed_mult())
		pos += v * get_physics_process_delta_time()
		_clamp()
		sprite.play("walk")
	else:
		sprite.play("idle")


func _move_from(key: String, frame: String, windup: String) -> Dictionary:
	var a: Dictionary = def[key]
	return {
		"frame": frame, "windup_frame": windup, "startup": float(a.windup) / speed_mult(), "active": a.active,
		"recovery": float(a.recovery) / speed_mult(), "damage": a.damage, "reach": a.get("reach", [0, 60]), "knock": a.get("knock", 200),
		"launch": 180, "knockdown": true, "hitstop": 8, "shake": 0.5, "sfx": "hit_heavy", "whoosh": "whoosh_heavy", "fx": "burst",
		"lunge": 40, "depth": 16,
	}


func _melee(punch: bool) -> void:
	if punch:
		start_attack("punch", _move_from("punch", "punch", "punch_windup"))
	else:
		start_attack("swipe", _move_from("swipe", "swipe", "grab"))
	Sfx.play("charge_up", 0.05, -6.0)


func _melee_slam() -> void:
	var mv := _move_from("slam", "slam", "slam_windup")
	mv["lunge"] = 0
	start_attack("slam", mv)
	Sfx.play("boss_roar", 0.05, -8.0)


func _start_charge(dir: int) -> void:
	charge_dir = dir
	facing = dir
	hit_set = {}
	set_state("charge_windup")
	Sfx.play("charge_up")


func _on_active_start() -> void:
	if atk_id == "slam":
		var s: Dictionary = def.slam
		stage.call("boss_slam", self, float(s.wave_damage), float(s.wave_speed))


func _telegraph_visual() -> void:
	if atk_phase == "startup":
		flash_color = Color("#ff3fa4")
		flash_t = 0.06 if int(state_t * 14.0) % 2 == 0 else 0.0


func _on_attack_done(_id: String) -> void:
	set_state("idle")
	think_t = randf_range(0.5, 1.0) / speed_mult()


func _enter_phase2() -> void:
	phase = 2
	roared_phase2 = true
	set_state("roar")
	Sfx.play("boss_roar")
	stage.call("shake", 0.6)
	stage.call("boss_phase2", self)
	phase_changed.emit(2)


func apply_hit(mv: Dictionary, dir: int, _attacker: Actor = null) -> void:
	var dmg := float(mv.get("damage", 5))
	hp -= dmg
	flash_t = 0.1
	flash_color = Color.WHITE
	freeze = int(mv.get("hitstop", 3))
	var finisher := bool(mv.get("finisher", false)) or bool(mv.get("knockdown", false))
	poise_acc += dmg * (1.6 if finisher else 1.0)
	if hp <= 0.0:
		hp = 0.0
		dead = true
		atk = {}
		_launch(200.0, dir * 120.0)
		return
	var armored := state in ["attack", "charging", "charge_windup"]
	var poise := float(def.get("poise", 70))
	if state == "dizzy":
		squash = Vector2(0.92, 1.06)
		if finisher and poise_acc >= poise:
			poise_acc = 0.0
			_launch(150.0, dir * 140.0)
		return
	if armored and poise_acc < poise * 1.5:
		squash = Vector2(0.96, 1.03)
		return
	if poise_acc >= poise:
		poise_acc = 0.0
		atk = {}
		_launch(150.0, dir * 150.0)
		return
	if not armored:
		set_state("hurt")
		stun_t = 0.16
		vel.x = dir * 40.0
		facing = -dir


func _recover() -> void:
	set_state("idle")
	think_t = 0.35


func _on_dead_tick(_delta: float) -> void:
	sprite.play("defeated")
	sprite.modulate.a = 1.0
