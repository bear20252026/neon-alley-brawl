class_name Actor
extends Node2D
## Shared fighter body: ground position + height (z), hit reactions, juggles,
## knockdowns, hitstop freeze and the generic startup/active/recovery attack runner.

const SpriteAnim = preload("res://scripts/world/sprite_anim.gd")

var stage: Node                 # scripts/world/stage.gd
var team := 0                   # 0 = player, 1 = enemies
var kind := ""
var pos := Vector2.ZERO         # x along the street, y = depth (feet on screen)
var z := 0.0                    # height above ground
var vz := 0.0
var vel := Vector2.ZERO
var facing := 1
var hp := 100.0
var max_hp := 100.0
var radius := 14.0
var body_height := 92.0
var state := "idle"
var state_t := 0.0
var freeze := 0                 # hitstop frames left
var invuln := 0.0
var stun_t := 0.0
var juggle := 0
var bounced := false
var dead := false
var thrown := false             # flying body that damages other enemies
var grabbed_by: Actor = null
var sprite: SpriteAnim
var squash := Vector2.ONE
var flash_t := 0.0
var flash_color := Color.WHITE
var shake_px := 0.0
var shadow_size := 18.0
var entered := true

# attack runner
var atk: Dictionary = {}
var atk_id := ""
var atk_phase := ""
var hit_set := {}
var atk_connected := false


func _ready() -> void:
	sprite = SpriteAnim.new()
	add_child(sprite)


func setup_sprite(sheet_id: String, animations: Dictionary) -> void:
	sprite.setup(sheet_id, animations)
	sprite.play("idle")


func gravity() -> float:
	return float(Game.T("world.gravity", 900.0))


# ------------------------------------------------------------------ loop
func _physics_process(delta: float) -> void:
	if stage == null or stage.get("paused_world"):
		return
	_always(delta)
	if freeze > 0:
		freeze -= 1
		shake_px = 2.0 if freeze % 2 == 0 else -2.0
		_update_visual(delta)
		return
	shake_px = 0.0
	state_t += delta
	invuln = maxf(0.0, invuln - delta)
	flash_t = maxf(0.0, flash_t - delta)
	if not _tick_reaction(delta):
		_tick(delta)
	sprite.tick(delta)
	_update_visual(delta)


## Subclasses implement their own control / AI here.
func _tick(_delta: float) -> void:
	pass


## Runs every frame, even during hitstop (used for input buffering).
func _always(_delta: float) -> void:
	pass


func set_state(s: String) -> void:
	state = s
	state_t = 0.0


func _update_visual(delta: float) -> void:
	squash = squash.lerp(Vector2.ONE, minf(1.0, delta * 12.0))
	position = Vector2(roundf(pos.x), roundf(pos.y - z))
	z_index = int(pos.y)
	sprite.scale = Vector2(facing * squash.x, squash.y)
	sprite.position.x = shake_px
	var blink := invuln > 0.0 and state != "roll" and int(invuln * 20.0) % 2 == 0 and not dead
	sprite.modulate.a = 0.35 if blink else 1.0
	sprite.set_flash(clampf(flash_t / 0.1, 0.0, 1.0) * 0.85, flash_color)
	queue_redraw()


func _draw() -> void:
	# ground shadow, shrinking with height
	var s := shadow_size * clampf(1.0 - z / 220.0, 0.45, 1.0)
	draw_set_transform(Vector2(0, z), 0.0, Vector2(1.0, 0.32))
	draw_circle(Vector2.ZERO, s, Color(0.02, 0.0, 0.06, 0.5))
	draw_set_transform(Vector2.ZERO)


# ------------------------------------------------------------------ reactions
func in_reaction() -> bool:
	return state in ["hurt", "air", "down", "getup", "dead", "grabbed"]


func can_be_hit() -> bool:
	return not dead and invuln <= 0.0 and state not in ["down", "getup", "dead"]


## Called by the stage when an attack overlaps us. Returns "hit", "block" or "miss".
func receive_hit(attacker: Actor, mv: Dictionary, dir: int) -> String:
	if not can_be_hit():
		return "miss"
	apply_hit(mv, dir, attacker)
	return "hit"


func apply_hit(mv: Dictionary, dir: int, _attacker: Actor = null) -> void:
	hp -= float(mv.get("damage", 5))
	flash_t = 0.1
	flash_color = Color.WHITE
	freeze = int(mv.get("hitstop", 3))
	atk = {}
	var knock := float(mv.get("knock", 60))
	var launch := float(mv.get("launch", 0))
	if state != "grabbed" and state != "air":
		facing = -dir
	if hp <= 0.0:
		hp = 0.0
		dead = true
		_release_grab()
		_launch(maxf(launch, 230.0), dir * maxf(knock, 170.0))
	elif state == "grabbed":
		stun_t = maxf(stun_t, 0.3)
	elif state == "air" or z > 2.0:
		juggle += 1
		var lift := maxf(110.0, launch * 0.7) / (1.0 + juggle * 0.45)
		vz = maxf(vz, lift)
		vel.x = dir * maxf(50.0, knock * 0.4)
	elif bool(mv.get("knockdown", false)) or launch > 0.0:
		_launch(launch if launch > 0.0 else 150.0, dir * knock)
	else:
		set_state("hurt")
		stun_t = float(mv.get("stun", 0.3))
		vel.x = dir * knock
		squash = Vector2(0.9, 1.08)
	_on_hurt()


func _on_hurt() -> void:
	pass


func _launch(up: float, vx: float) -> void:
	set_state("air")
	juggle = 0
	bounced = false
	vz = up
	z = maxf(z, 1.0)
	vel.x = vx


func _release_grab() -> void:
	if grabbed_by != null:
		grabbed_by.call("on_grab_broken")
		grabbed_by = null


func _tick_reaction(delta: float) -> bool:
	match state:
		"hurt":
			sprite.play("hurt")
			vel.x = move_toward(vel.x, 0.0, 700.0 * delta)
			pos.x += vel.x * delta
			stun_t -= delta
			if stun_t <= 0.0:
				_recover()
			_clamp()
			return true
		"air":
			sprite.play("hurt" if vz > 0.0 else ("down" if dead and z < 20.0 else "hurt"))
			z += vz * delta
			vz -= gravity() * delta
			pos.x += vel.x * delta
			if thrown:
				stage.call("thrown_body_hits", self)
			if z <= 0.0 and vz < 0.0:
				z = 0.0
				if not bounced and (vz < -230.0 or dead or thrown):
					bounced = true
					vz = absf(vz) * 0.32
					vel.x *= 0.45
					z = 0.5
					stage.call("on_body_land", self, true)
				else:
					thrown = false
					vel = Vector2.ZERO
					set_state("down")
					stage.call("on_body_land", self, false)
			_clamp()
			return true
		"down":
			sprite.play("down")
			if dead:
				set_state("dead")
			elif state_t >= float(Game.T("player.down_time", 0.75)) * (1.0 if team == 0 else 1.15):
				set_state("getup")
			return true
		"getup":
			sprite.play("getup" if sprite.has_frame("getup") else "hurt")
			if state_t >= 0.32:
				invuln = maxf(invuln, 0.4 if team == 1 else float(Game.T("player.getup_invuln", 1.0)))
				_recover()
			return true
		"dead":
			sprite.play("down")
			_on_dead_tick(delta)
			return true
		"grabbed":
			sprite.play("hurt")
			return true
	return false


func _recover() -> void:
	set_state("idle")


func _on_dead_tick(_delta: float) -> void:
	sprite.modulate.a = 1.0 if int(state_t * 14.0) % 2 == 0 else 0.25
	if state_t > 0.9:
		stage.call("remove_actor", self)


func _clamp() -> void:
	stage.call("clamp_actor", self)


# ------------------------------------------------------------------ attacks
func start_attack(id: String, mv: Dictionary) -> void:
	atk = mv
	atk_id = id
	atk_phase = "startup"
	hit_set = {}
	atk_connected = false
	set_state("attack")
	var wf: String = mv.get("windup_frame", "")
	sprite.play(wf if wf != "" and sprite.has_frame(wf) else String(mv.get("frame", "idle")))
	if wf == "":
		squash = Vector2(1.08, 0.94)


## Returns true while the attack is still running.
func tick_attack(delta: float) -> bool:
	if atk.is_empty():
		return false
	var startup := float(atk.get("startup", 0.1))
	var active := float(atk.get("active", 0.1))
	var recovery := float(atk.get("recovery", 0.2))
	var lunge := float(atk.get("lunge", 0))
	match atk_phase:
		"startup":
			if lunge > 0.0:
				_lunge_step(lunge * 0.35 / maxf(startup, 0.01) * delta)
			if state_t >= startup:
				atk_phase = "active"
				state_t = 0.0
				sprite.play(String(atk.get("frame", "idle")))
				squash = Vector2(1.14, 0.92)
				Sfx.play(String(atk.get("whoosh", "")))
				_on_active_start()
		"active":
			if lunge > 0.0:
				_lunge_step(lunge * 0.65 / maxf(active, 0.01) * delta)
			stage.call("resolve_attack", self, atk)
			if state_t >= active:
				atk_phase = "recovery"
				state_t = 0.0
		"recovery":
			if state_t >= recovery:
				var done := atk_id
				atk = {}
				atk_phase = ""
				_on_attack_done(done)
				return false
	return true


func _lunge_step(dx: float) -> void:
	if stage.call("blocked_ahead", self, 22.0):
		return
	pos.x += facing * dx
	_clamp()


func _on_active_start() -> void:
	pass


func _on_attack_done(_id: String) -> void:
	set_state("idle")


func on_attack_connected(_target: Actor, _result: String) -> void:
	atk_connected = true


func on_grab_broken() -> void:
	pass
