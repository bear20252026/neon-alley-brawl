extends Actor
## NOVA - the player. Reads actions (keyboard, gamepad or touch buttons all map
## onto the same InputMap actions) and drives the move set from tuning.json.

const ANIMS := {
	"idle": {"frames": ["idle1"], "fps": 1},
	# 8-phase cycle cut from a video (walk3/walk7 = passing poses); 12 fps matches walk_speed
	"walk": {"frames": ["walk1", "walk2", "walk3", "walk4", "walk5", "walk6", "walk7", "walk8"], "fps": 12},
	"crate_idle": {"frames": ["crate_hold"], "fps": 1},
	"crate_walk": {"frames": ["crate_hold", "crate_walk"], "fps": 5},
	"sign_idle": {"frames": ["sign_idle"], "fps": 1},
	"sign_walk": {"frames": ["sign_idle", "sign_walk"], "fps": 5},
	"hurt": {"frames": ["hurt"], "fps": 1},
	"down": {"frames": ["down"], "fps": 1},
	"getup": {"frames": ["getup"], "fps": 1},
	"victory": {"frames": ["victory"], "fps": 1},
}

signal hp_changed

var holding := ""          # "", "crate", "sign"
var sign_uses := 0
var chain_step := "idle"
var chain_t := 0.0
var buffer := {}           # action -> seconds since pressed (only while < buffer window)
var grab_target: Actor = null
var grab_t := 0.0
var knees := 0
var air_vx := 0.0
var air_attacked := false
var roll_dir := 1
var roll_cd := 0.0
var respawning := false
var control_enabled := true
var auto_input: Callable    # selftest bot hook: returns {"move": Vector2, "press": [...]}
var _bot_press: Array = []
var _bot_move := Vector2.ZERO
var ghost_t := 0.0
var breathe_t := 0.0
var knee_t := 0.0
var move_input := Vector2.ZERO


func _ready() -> void:
	super._ready()
	team = 0
	kind = "player"
	max_hp = float(Game.T("player.max_hp", 120))
	hp = max_hp
	radius = 13.0
	shadow_size = 17.0
	setup_sprite("nova", ANIMS)


# ------------------------------------------------------------------ input
func _read_input(delta: float) -> Vector2:
	var window := float(Game.T("player.input_buffer", 0.18))
	for k: String in buffer.keys():
		buffer[k] += delta
		if buffer[k] > window:
			buffer.erase(k)
	var mv := Vector2.ZERO
	if auto_input.is_valid():
		var cmd: Dictionary = auto_input.call(self)
		_bot_move = cmd.get("move", Vector2.ZERO)
		_bot_press = cmd.get("press", [])
		for a: String in _bot_press:
			buffer[a] = 0.0
		return _bot_move
	if not control_enabled:
		return Vector2.ZERO
	for a in ["light", "heavy", "jump", "roll", "grab"]:
		if Input.is_action_just_pressed(a):
			buffer[a] = 0.0
	mv = Input.get_vector("move_left", "move_right", "move_up", "move_down")
	return mv


func pressed(a: String) -> bool:
	if buffer.has(a):
		buffer.erase(a)
		return true
	return false


func peek(a: String) -> bool:
	return buffer.has(a)


# ------------------------------------------------------------------ main tick
func _always(delta: float) -> void:
	move_input = _read_input(delta)


func _tick(delta: float) -> void:
	var mv := move_input
	roll_cd = maxf(0.0, roll_cd - delta)
	chain_t += delta
	if chain_t > float(Game.T("player.combo_reset", 0.55)) and state != "attack":
		chain_step = "idle"
	match state:
		"idle", "walk":
			_ground_control(mv, delta)
		"attack":
			_attack_state(delta)
		"jump":
			_jump_state(delta)
		"roll":
			_roll_state(delta)
		"grab":
			_grab_state(mv, delta)
		"throw":
			if state_t > 0.32:
				set_state("idle")
		"pickup":
			if state_t > 0.16:
				set_state("idle")
		"victory":
			sprite.play("victory")
		"spawn":
			_spawn_state(delta)


func _ground_control(mv: Vector2, delta: float) -> void:
	var speed := float(Game.T("player.walk_speed", 118.0))
	var dspeed := float(Game.T("player.depth_speed", 78.0))
	if holding == "crate":
		speed = float(Game.T("player.crate_walk_speed", 82.0))
		dspeed *= 0.8
	pos.x += mv.x * speed * delta
	pos.y += mv.y * dspeed * delta
	if absf(mv.x) > 0.2:
		facing = 1 if mv.x > 0.0 else -1
	_clamp()
	var moving := mv.length() > 0.15
	state = "walk" if moving else "idle"
	var prefix := "" if holding == "" else holding + "_"
	sprite.play(prefix + ("walk" if moving else "idle"))
	if not moving and holding == "":
		breathe_t += delta
		squash.y = 1.0 + sin(breathe_t * 3.2) * 0.012
	# actions, in priority order
	if pressed("roll") and roll_cd <= 0.0:
		_start_roll(mv)
	elif pressed("jump"):
		if holding == "crate":
			_drop_held()
		_start_jump(mv)
	elif pressed("grab"):
		_try_grab_or_pickup()
	elif pressed("light"):
		_attack_input("light")
	elif pressed("heavy"):
		_attack_input("heavy")


func _attack_input(kind_: String) -> void:
	if holding == "crate":
		_throw_crate()
		return
	if holding == "sign":
		var id := "sign_swing" if kind_ == "light" else "sign_smash"
		start_attack(id, Game.move(id))
		return
	var chain: Dictionary = Game.T("combo_chain", {})
	var step: Dictionary = chain.get(chain_step, chain.idle)
	var id: String = step.get(kind_, chain.idle[kind_])
	start_attack(id, Game.move(id))


func _attack_state(delta: float) -> void:
	# cancels: roll at any time after startup, next chain step during recovery
	if atk_phase != "startup" and peek("roll") and roll_cd <= 0.0:
		pressed("roll")
		atk = {}
		_start_roll(move_input)
		return
	var chainable: bool = holding == "" and Game.T("combo_chain", {}).has(atk_id)
	if atk_phase == "recovery" and chainable and state_t >= float(atk.get("recovery", 0.2)) * 0.3:
		if peek("light") or peek("heavy"):
			var k := "light" if peek("light") else "heavy"
			pressed(k)
			chain_step = atk_id
			chain_t = 0.0
			_attack_input(k)
			return
	if not tick_attack(delta):
		pass


func _on_attack_done(id: String) -> void:
	chain_step = id if Game.T("combo_chain", {}).has(id) else "idle"
	chain_t = 0.0
	set_state("idle")


func on_attack_connected(target: Actor, result: String) -> void:
	super.on_attack_connected(target, result)
	if holding == "sign" and result != "miss" and atk_id.begins_with("sign"):
		sign_uses -= 1
		if sign_uses <= 0:
			holding = ""
			stage.call("break_fx", pos + Vector2(facing * 40, 0), 40.0, "sign")
			stage.call("popup_text", pos + Vector2(0, -110), "fx.sign_broke", Color("#ffb13b"))


# ------------------------------------------------------------------ jump
func _start_jump(mv: Vector2) -> void:
	set_state("jump")
	vz = float(Game.T("player.jump_velocity", 330.0))
	air_vx = mv.x * float(Game.T("player.jump_air_speed", 128.0))
	air_attacked = false
	squash = Vector2(0.8, 1.2)
	sprite.play("jump")
	Sfx.play("jump")
	stage.call("dust", pos, 0.8)


func _jump_state(delta: float) -> void:
	z += vz * delta
	vz -= gravity() * delta
	pos.x += air_vx * delta
	_clamp()
	if not air_attacked and z > 6.0 and (pressed("light") or pressed("heavy")):
		air_attacked = true
		atk = Game.move("jumpkick")
		atk_id = "jumpkick"
		atk_phase = "active"
		hit_set = {}
		sprite.play("jumpkick")
		squash = Vector2(1.15, 0.9)
		Sfx.play("whoosh_heavy")
	if air_attacked and not atk.is_empty():
		stage.call("resolve_attack", self, atk)
	if z <= 0.0 and vz < 0.0:
		z = 0.0
		atk = {}
		squash = Vector2(1.25, 0.8)
		Sfx.play("land")
		stage.call("dust", pos, 1.0)
		set_state("idle")


# ------------------------------------------------------------------ roll
func _start_roll(mv: Vector2) -> void:
	if holding == "crate":
		_drop_held()
	roll_dir = (1 if mv.x > 0.0 else -1) if absf(mv.x) > 0.2 else facing
	facing = roll_dir
	set_state("roll")
	sprite.play("roll")
	Sfx.play("roll")
	stage.call("dust", pos, 0.9)
	vel.y = mv.y * 60.0


func _roll_state(delta: float) -> void:
	var t := float(Game.T("player.roll_time", 0.36))
	var iv: Array = Game.T("player.roll_invuln", [0.02, 0.3])
	var k := state_t / t
	var speed := float(Game.T("player.roll_speed", 250.0)) * (1.0 - k * 0.55)
	pos.x += roll_dir * speed * delta
	pos.y += vel.y * delta
	_clamp()
	invuln = 0.05 if state_t >= float(iv[0]) and state_t <= float(iv[1]) else invuln
	sprite.rotation = roll_dir * k * TAU
	sprite.position.y = -18.0
	sprite.offset = -Vector2(sprite.sheet.anchor[0], sprite.sheet.anchor[1]) + Vector2(0, 18)
	ghost_t -= delta
	if ghost_t <= 0.0:
		ghost_t = 0.045
		stage.call("afterimage", self)
	if state_t >= t:
		sprite.rotation = 0.0
		sprite.position.y = 0.0
		sprite.offset = -Vector2(sprite.sheet.anchor[0], sprite.sheet.anchor[1])
		roll_cd = float(Game.T("player.roll_cooldown", 0.12))
		vel = Vector2.ZERO
		set_state("idle")


# ------------------------------------------------------------------ grab / throw / pickup
func _try_grab_or_pickup() -> void:
	if holding != "":
		_drop_held()
		return
	var e: Actor = stage.call("find_grab_target", self)
	if e != null:
		grab_target = e
		e.set_state("grabbed")
		e.grabbed_by = self
		e.atk = {}
		e.vel = Vector2.ZERO
		e.facing = -facing
		grab_t = 0.0
		knees = 0
		set_state("grab")
		sprite.play("grab")
		Sfx.play("grab")
		squash = Vector2(1.1, 0.92)
		stage.call("on_player_grab", e)
		return
	var p: Node = stage.call("find_pickup", self)
	if p != null:
		holding = String(p.get("kind"))
		sign_uses = int(Game.T("player.sign_durability", 7))
		stage.call("take_prop", p)
		set_state("pickup")
		sprite.play("pickup")
		Sfx.play("pickup")


func _grab_state(mv: Vector2, delta: float) -> void:
	if grab_target == null or grab_target.dead or grab_target.state != "grabbed":
		grab_target = null
		set_state("idle")
		return
	grab_t += delta
	grab_target.pos = pos + Vector2(facing * 24.0, 1.0)
	grab_target.z = 0.0
	grab_target.facing = -facing
	if knee_t > 0.0:
		knee_t -= delta
		if knee_t <= 0.0:
			sprite.play("grab")
		return
	var back := mv.x * facing < -0.5
	if pressed("heavy") or pressed("grab") or pressed("jump") or (back and pressed("light")) or knees >= int(Game.T("player.grab_knees_before_throw", 3)):
		_throw_held(-facing if back else facing)
	elif pressed("light"):
		knees += 1
		knee_t = 0.24
		grab_t = maxf(0.0, grab_t - 0.35)
		sprite.play("grab_knee")
		squash = Vector2(1.12, 0.92)
		# knees target only the held enemy
		stage.call("hit_held", self, grab_target, Game.move("grab_knee"))
	elif grab_t > float(Game.T("player.grab_hold_time", 1.8)):
		var e := grab_target
		grab_target = null
		e.grabbed_by = null
		e.set_state("hurt")
		e.stun_t = 0.1
		e.vel.x = facing * 140.0
		vel.x = -facing * 80.0
		set_state("idle")


func _throw_held(dir: int) -> void:
	var e := grab_target
	grab_target = null
	facing = dir
	set_state("throw")
	sprite.play("throw")
	squash = Vector2(1.2, 0.88)
	Sfx.play("whoosh_heavy")
	var mv := Game.move("throw")
	e.grabbed_by = null
	stage.call("throw_body", self, e, dir, mv)


func on_grab_broken() -> void:
	grab_target = null
	if state == "grab":
		set_state("idle")


func _throw_crate() -> void:
	holding = ""
	var mv := Game.move("crate_throw")
	set_state("throw")
	sprite.play("crate_throw")
	squash = Vector2(1.2, 0.88)
	Sfx.play("whoosh_heavy")
	stage.call("spawn_crate_projectile", self, mv)


func _drop_held() -> void:
	if holding == "":
		return
	stage.call("drop_prop", holding, pos + Vector2(facing * 22, 2))
	holding = ""


# ------------------------------------------------------------------ damage
func receive_hit(attacker: Actor, mv: Dictionary, dir: int) -> String:
	if state == "roll" and invuln > 0.0:
		stage.call("on_perfect_dodge", self)
		return "miss"
	if state == "spawn":
		return "miss"
	if state == "grab" and grab_target != null:
		var e := grab_target
		grab_target = null
		e.grabbed_by = null
		e.set_state("hurt")
		e.stun_t = 0.2
	if holding != "":
		_drop_held()
	sprite.rotation = 0.0
	sprite.position.y = 0.0
	sprite.offset = -Vector2(sprite.sheet.anchor[0], sprite.sheet.anchor[1])
	var r := super.receive_hit(attacker, mv, dir)
	if r == "hit":
		stage.call("on_player_hurt", float(mv.get("damage", 5)))
		hp_changed.emit()
	return r


func _recover() -> void:
	set_state("idle")


func _on_dead_tick(_delta: float) -> void:
	sprite.modulate.a = 1.0
	if state_t > 1.1 and not respawning:
		respawning = true
		stage.call("on_player_dead")


func respawn(at: Vector2) -> void:
	dead = false
	respawning = false
	hp = max_hp
	pos = at
	z = 240.0
	vz = -60.0
	holding = ""
	set_state("spawn")
	invuln = float(Game.T("player.respawn_invuln", 2.2))
	hp_changed.emit()


func _spawn_state(delta: float) -> void:
	sprite.play("jump")
	z += vz * delta
	vz -= gravity() * delta
	if z <= 0.0:
		z = 0.0
		squash = Vector2(1.3, 0.75)
		stage.call("respawn_shockwave", self)
		set_state("idle")


func heal(amount: float) -> void:
	hp = minf(max_hp, hp + amount)
	hp_changed.emit()


func celebrate() -> void:
	atk = {}
	holding = ""
	set_state("victory")
	sprite.play("victory")
	squash = Vector2(0.85, 1.15)
