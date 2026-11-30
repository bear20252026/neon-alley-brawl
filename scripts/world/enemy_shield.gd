extends "res://scripts/world/enemy.gd"
## Riot Brute: blocks everything from the front. Counterplay: roll behind him
## (he turns slowly), grab him, or break the guard with a heavy / uppercut /
## weapon. A broken guard leaves him open for a long combo.

var guard_up := true
var broken_t := 0.0
var turn_t := 0.0


func _anims() -> Dictionary:
	return {
		"idle": {"frames": ["idle"], "fps": 1},
		"walk": {"frames": ["walk1", "walk2", "walk3", "walk4", "walk5", "walk6", "walk7", "walk8"], "fps": 6},
		"hurt": {"frames": ["hurt"], "fps": 1},
		"down": {"frames": ["down"], "fps": 1},
		"getup": {"frames": ["hurt"], "fps": 1},
		"guardbreak": {"frames": ["guardbreak"], "fps": 1},
	}


func _ready() -> void:
	super._ready()
	radius = 17.0
	shadow_size = 21.0


func _face(p: Actor) -> void:
	# slow to turn around: this is the window for rolling behind him
	var want := 1 if p.pos.x > pos.x else -1
	if want != facing:
		turn_t += get_physics_process_delta_time()
		if turn_t > 0.55:
			facing = want
			turn_t = 0.0
	else:
		turn_t = 0.0


func _tick(delta: float) -> void:
	if state == "broken":
		sprite.play("guardbreak")
		vel.x = move_toward(vel.x, 0.0, 500.0 * delta)
		pos.x += vel.x * delta
		_clamp()
		broken_t -= delta
		if broken_t <= 0.0:
			guard_up = true
			set_state("idle")
		return
	super._tick(delta)


func receive_hit(attacker: Actor, mv: Dictionary, dir: int) -> String:
	if not can_be_hit():
		return "miss"
	var from_front := (attacker.pos.x - pos.x) * facing > 0.0
	var guarding := guard_up and state in ["idle", "walk", "attack"] and entered and (state != "attack" or atk_phase != "active")
	if guarding and from_front:
		if bool(mv.get("guard_break", false)):
			_break_guard(mv, dir)
			return "hit"
		# blocked: push both apart a little
		vel.x = dir * 40.0
		pos.x += dir * 4.0
		_clamp()
		stage.call("on_block", self, attacker, mv)
		return "block"
	return super.receive_hit(attacker, mv, dir)


func _break_guard(mv: Dictionary, dir: int) -> void:
	hp -= float(mv.get("damage", 10)) * 0.6
	flash_t = 0.12
	flash_color = Color("#ffd23b")
	freeze = int(mv.get("hitstop", 6)) + 3
	atk = {}
	_release_token()
	guard_up = false
	if hp <= 0.0:
		hp = 0.0
		dead = true
		_launch(220.0, dir * 180.0)
		return
	set_state("broken")
	broken_t = float(def.get("guard_break_time", 1.9))
	vel.x = dir * 150.0
	stage.call("on_guard_break", self)


func _recover() -> void:
	if broken_t > 0.0 and not guard_up:
		# still reeling: the guard stays down until the break timer runs out
		set_state("broken")
		return
	super._recover()
	guard_up = true


func _begin_attack() -> void:
	var a: Dictionary = def.get("attack", {})
	combo_left = 0
	var mv := {
		"frame": "bash", "windup_frame": "windup", "startup": a.get("windup", 0.6), "active": a.get("active", 0.14),
		"recovery": a.get("recovery", 0.7), "damage": a.get("damage", 13), "reach": a.get("reach", [4, 52]),
		"knock": a.get("knock", 240), "hitstop": 7, "shake": 0.35, "sfx": "block",
		"whoosh": "whoosh_heavy", "fx": "burst", "lunge": a.get("lunge", 70), "knockdown": true, "launch": 140,
	}
	start_attack("bash", mv)
	Sfx.play("charge_up", 0.05, -8.0)
