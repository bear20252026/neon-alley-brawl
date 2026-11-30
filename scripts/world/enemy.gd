extends Actor
## Base enemy (the Hoodie Thug / grunt behaviour). Shield, knife and boss
## extend this and override the hooks below. Stats come from tuning.json.

var def: Dictionary = {}
var think_t := 0.0
var has_token := false
var side := 1                 # which side of the player we try to stand on
var lane_offset := 0.0        # spread enemies over the depth band
var enter_target := Vector2.ZERO
var combo_left := 0
var telegraph_t := 0.0


func init_enemy(kind_: String) -> void:
	kind = kind_
	def = Game.enemy_def(kind_)
	team = 1
	max_hp = float(def.get("hp", 50))
	hp = max_hp
	lane_offset = randf_range(-14.0, 14.0)
	think_t = randf_range(0.3, 0.9)


func _ready() -> void:
	super._ready()
	setup_sprite(String(def.get("sprite", kind)), _anims())


func _anims() -> Dictionary:
	return {
		"idle": {"frames": ["idle"], "fps": 1},
		"walk": {"frames": ["walk1", "walk2", "walk3", "walk4", "walk5", "walk6", "walk7", "walk8"], "fps": 8},
		"hurt": {"frames": ["hurt"], "fps": 1},
		"down": {"frames": ["down"], "fps": 1},
		"getup": {"frames": ["hurt"], "fps": 1},
	}


func player() -> Actor:
	return stage.get("player")


# ------------------------------------------------------------------ loop
func _tick(delta: float) -> void:
	var p := player()
	if not entered:
		_enter(delta)
		return
	if state == "attack":
		if not tick_attack(delta):
			_release_token()
		_telegraph_visual()
		return
	if p == null or p.dead:
		_idle_wander(delta)
		return
	think_t -= delta
	_brain(delta, p)


func _enter(delta: float) -> void:
	sprite.play("walk")
	var d := enter_target - pos
	facing = 1 if d.x > 0.0 else -1
	var step := float(def.get("speed", 70.0)) * 1.25 * delta
	if d.length() <= step:
		pos = enter_target
		entered = true
		set_state("idle")
	else:
		pos += d.normalized() * step


func _idle_wander(_delta: float) -> void:
	sprite.play("idle")


func _face(p: Actor) -> void:
	facing = 1 if p.pos.x > pos.x else -1


## Generic melee brain: get a token, walk into range, wind up and punch.
func _brain(delta: float, p: Actor) -> void:
	var a: Dictionary = def.get("attack", {})
	var reach: Array = a.get("reach", [4, 40])
	var dx := p.pos.x - pos.x
	side = -1 if dx > 0.0 else 1
	var want_close: bool = has_token or stage.call("request_token", self)
	if want_close:
		has_token = true
	var dist := (float(reach[1]) * 0.7 + p.radius) if has_token else randf_range(78.0, 96.0) + absf(lane_offset)
	# the preferred slot is squeezed off-screen (player hugging an edge):
	# take the slot on the other side instead of stacking on top of the player
	var v_rect: Rect2 = stage.call("view_rect")
	var margin := float(Game.T("world.edge_margin", 18.0)) + 6.0
	var slot_x := p.pos.x + side * dist
	if slot_x > v_rect.end.x - margin or slot_x < v_rect.position.x + margin:
		side = -side
	var target := Vector2(p.pos.x + side * dist, p.pos.y + (0.0 if has_token else lane_offset * 2.0))
	var to := target - pos
	_face(p)
	# no minimum distance: an enemy pressed up against the player still swings
	var in_range := absf(dx) <= float(reach[1]) + p.radius and absf(p.pos.y - pos.y) < 8.0
	if has_token and in_range and think_t <= 0.0 and p.state not in ["down", "getup", "dead", "spawn"]:
		_begin_attack()
		return
	if to.length() > 4.0:
		var sp := float(def.get("speed", 70.0))
		var dsp := float(def.get("depth_speed", 50.0))
		var v := Vector2(clampf(to.x, -1, 1) * sp, clampf(to.y / 10.0, -1, 1) * dsp)
		v += stage.call("separation", self) * 60.0
		pos += v * delta
		_clamp()
		sprite.play("walk")
	else:
		sprite.play("idle")


func _begin_attack() -> void:
	var a: Dictionary = def.get("attack", {})
	combo_left = 1 if randf() < 0.3 else 0
	var mv := {
		"frame": "punch", "windup_frame": "windup", "startup": a.get("windup", 0.4), "active": a.get("active", 0.1),
		"recovery": a.get("recovery", 0.5), "damage": a.get("damage", 8), "reach": a.get("reach", [4, 40]),
		"knock": a.get("knock", 80), "stun": 0.35, "hitstop": 5, "shake": 0.2, "sfx": "hit_light",
		"whoosh": "whoosh_light", "fx": "spark", "lunge": a.get("lunge", 30), "knockdown": a.get("knockdown", false),
	}
	start_attack("punch", mv)
	telegraph_t = float(mv.startup)


func _telegraph_visual() -> void:
	if atk_phase == "startup":
		flash_color = Color("#ff4f8b")
		flash_t = 0.05 if int(state_t * 16.0) % 2 == 0 else 0.0


func _on_attack_done(_id: String) -> void:
	if combo_left > 0 and not dead:
		combo_left -= 1
		var mv := atk.duplicate() if not atk.is_empty() else {}
		_begin_attack()
		combo_left = 0
		return
	set_state("idle")
	var th: Array = def.get("think", [0.4, 1.0])
	think_t = randf_range(float(th[0]), float(th[1]))
	_release_token()


func _release_token() -> void:
	if has_token:
		has_token = false
		stage.call("release_token", self)


func _on_hurt() -> void:
	_release_token()
	var th: Array = def.get("think", [0.4, 1.0])
	think_t = maxf(think_t, float(th[0]))


func _recover() -> void:
	set_state("idle")
	think_t = randf_range(0.25, 0.6)
