extends Node2D
## One playable stage built from config/stages.json. Owns the player, enemies,
## props, projectiles, camera and every "game feel" response to a hit.

signal event(type: String, data: Dictionary)
signal stage_cleared(stats: Dictionary)
signal game_over(stats: Dictionary)

const PlayerScript = preload("res://scripts/world/player.gd")
const PropScript = preload("res://scripts/world/prop.gd")
const ProjectileScript = preload("res://scripts/world/projectile.gd")
const FxScript = preload("res://scripts/world/fx.gd")
const CamScript = preload("res://scripts/world/cam.gd")
const ENEMY_SCRIPTS := {
	"grunt": preload("res://scripts/world/enemy.gd"),
	"shield": preload("res://scripts/world/enemy_shield.gd"),
	"knife": preload("res://scripts/world/enemy_knife.gd"),
	"boss": preload("res://scripts/world/boss.gd"),
}
const VIGNETTE := preload("res://shaders/vignette.gdshader")
const HIT_COLORS := [Color("#ffffff"), Color("#35f0ff"), Color("#ff3fa4")]
const HURT_COLORS := [Color("#ffffff"), Color("#ff5a3c"), Color("#ffb13b")]

var data: Dictionary
var index := 0
var player: Actor
var boss: Actor = null
var enemies: Array = []
var props: Array = []
var cam: Camera2D
var fx: Node2D
var world: Node2D
var popup_layer: CanvasLayer
var band := Vector2(252, 350)
var stage_len := 1280.0
var paused_world := false
var finished := false

var zones: Array = []
var zone_i := -1
var zone_active := false
var wave_i := -1
var pending: Array = []        # [{"t": seconds, "spec": {...}}]
var tokens := {"melee": [], "knife": []}
var cleared_all := false

var lives := 3
var score := 0
var combo := 0
var combo_t := 0.0
var combo_tier := -1
var stats := {"time": 0.0, "hits": 0, "max_combo": 0, "damage_taken": 0.0, "kos": 0, "score_start": 0}
var seen_hints := {}
var block_count := 0
var dodge_cd := 0.0
var slowmo_left := 0.0
var go_shown := false
var boss_dead_t := -1.0


func setup(stage_data: Dictionary, stage_index: int, carry: Dictionary) -> void:
	data = stage_data
	index = stage_index
	lives = int(carry.get("lives", Game.T("player.lives", 3)))
	score = int(carry.get("score", 0))
	stats.score_start = score
	var b: Array = data.get("band", [252, 350])
	band = Vector2(b[0], b[1])
	zones = data.get("zones", [])


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_build_background()
	world = Node2D.new()
	world.name = "World"
	world.modulate = Color(data.get("tint", "#ffffff"))
	add_child(world)
	fx = FxScript.new()
	fx.name = "Fx"
	add_child(fx)
	cam = CamScript.new()
	cam.stage_len = stage_len
	cam.ignore_rotation = false
	add_child(cam)
	cam.make_current()
	popup_layer = CanvasLayer.new()
	popup_layer.layer = 5
	add_child(popup_layer)
	fx.popup_layer = popup_layer
	fx.camera = cam
	_build_overlay()
	_build_ambient()
	player = PlayerScript.new()
	player.stage = self
	player.pos = Vector2(float(data.get("player_start", 110)), lerpf(band.x, band.y, 0.55))
	world.add_child(player)
	cam.snap_to(player.pos.x + 160.0)
	for p: Dictionary in data.get("props", []):
		_spawn_prop(String(p.type), Vector2(float(p.x), lerpf(band.x, band.y, float(p.get("lane", 0.5)))), String(p.get("drop", "")))
	Sfx.music(String(data.get("music", "street")))


func _build_background() -> void:
	var x := 0.0
	for seg: String in data.get("segments", []):
		var s := Sprite2D.new()
		s.texture = load("res://assets/game/bg/%s.png" % seg)
		s.centered = false
		s.position = Vector2(x, 0)
		s.z_index = -3000
		add_child(s)
		x += s.texture.get_width()
	stage_len = x


func _build_overlay() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 1
	add_child(layer)
	var rect := ColorRect.new()
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = VIGNETTE
	m.set_shader_parameter("scanlines", 1.0 if Game.fx_high() else 0.0)
	rect.material = m
	layer.add_child(rect)


func _build_ambient() -> void:
	var kind: String = data.get("ambient", "")
	var p := CPUParticles2D.new()
	p.z_index = 3500
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.local_coords = false
	var hi := Game.fx_high()
	match kind:
		"rain":
			var g := GradientTexture2D.new()
			g.width = 1
			g.height = 7
			g.fill_from = Vector2(0, 0)
			g.fill_to = Vector2(0, 1)
			var gr := Gradient.new()
			gr.set_color(0, Color(0.7, 0.8, 1.0, 0.0))
			gr.set_color(1, Color(0.8, 0.9, 1.0, 0.55))
			g.gradient = gr
			p.texture = g
			p.amount = 160 if hi else 50
			p.lifetime = 0.7
			p.emission_rect_extents = Vector2(520, 10)
			p.position = Vector2(0, -190)
			p.direction = Vector2(-0.18, 1)
			p.spread = 2.0
			p.initial_velocity_min = 520.0
			p.initial_velocity_max = 620.0
			p.gravity = Vector2.ZERO
			p.rotation = 0.18
		"dust":
			p.amount = 50 if hi else 16
			p.lifetime = 6.0
			p.emission_rect_extents = Vector2(520, 170)
			p.position = Vector2(0, 0)
			p.direction = Vector2(0.3, -1)
			p.spread = 60.0
			p.initial_velocity_min = 4.0
			p.initial_velocity_max = 12.0
			p.gravity = Vector2(0, -2)
			p.scale_amount_min = 1.0
			p.scale_amount_max = 1.0
			p.color = Color(0.7, 0.95, 1.0, 0.35)
		"embers":
			p.amount = 60 if hi else 18
			p.lifetime = 4.0
			p.emission_rect_extents = Vector2(520, 20)
			p.position = Vector2(0, 200)
			p.direction = Vector2(-0.6, -1)
			p.spread = 25.0
			p.initial_velocity_min = 30.0
			p.initial_velocity_max = 70.0
			p.gravity = Vector2(-10, -6)
			p.scale_amount_min = 1.0
			p.scale_amount_max = 2.0
			var gr2 := Gradient.new()
			gr2.set_color(0, Color(1.0, 0.4, 0.8, 0.9))
			gr2.set_color(1, Color(0.6, 0.2, 1.0, 0.0))
			p.color_ramp = gr2
		_:
			return
	cam.add_child(p)
	p.preprocess = 2.0
	p.emitting = true


# ------------------------------------------------------------------ main loop
func _physics_process(delta: float) -> void:
	if paused_world:
		return
	var real_dt := delta / maxf(Engine.time_scale, 0.01)
	if slowmo_left > 0.0:
		slowmo_left -= real_dt
		if slowmo_left <= 0.0:
			Engine.time_scale = 1.0
	if not finished:
		stats.time += delta
	dodge_cd = maxf(0.0, dodge_cd - delta)
	cam.update_camera(delta, player.pos.x, player.facing)
	_update_combo(delta)
	_update_zones(delta)
	_update_pickups()
	if boss_dead_t >= 0.0:
		boss_dead_t += real_dt
		if boss_dead_t > 2.6 and not finished:
			_finish_stage()


func _update_combo(delta: float) -> void:
	if combo <= 0:
		return
	combo_t -= delta
	if combo_t <= 0.0:
		_end_combo()


func _end_combo() -> void:
	if combo > 0:
		stats.max_combo = maxi(int(stats.max_combo), combo)
		event.emit("combo_end", {"combo": combo, "tier": combo_tier})
	combo = 0
	combo_tier = -1


func _update_zones(delta: float) -> void:
	if finished:
		return
	if not zone_active:
		if zone_i + 1 < zones.size():
			var z: Dictionary = zones[zone_i + 1]
			if player.pos.x >= float(z.x) - cam.view_w() * 0.18:
				_start_zone(zone_i + 1)
		elif not cleared_all:
			cleared_all = true
		if cleared_all and float(data.get("exit_x", -1)) > 0.0 and player.pos.x >= float(data.exit_x) and player.state in ["idle", "walk"]:
			_finish_stage()
		return
	for p: Dictionary in pending:
		p.t -= delta
	var ready_now := pending.filter(func(p: Dictionary) -> bool: return p.t <= 0.0)
	for p: Dictionary in ready_now:
		pending.erase(p)
		spawn_enemy(p.spec)
	var alive := living_enemies()
	var waves: Array = zones[zone_i].waves
	if pending.is_empty() and wave_i + 1 < waves.size():
		if alive <= int(waves[wave_i + 1].get("next_when_alive", 0)):
			_start_wave(wave_i + 1)
	elif pending.is_empty() and wave_i + 1 >= waves.size() and alive == 0:
		_clear_zone()


func living_enemies() -> int:
	var n := 0
	for e: Actor in enemies:
		if not e.dead:
			n += 1
	return n


func _start_zone(i: int) -> void:
	zone_i = i
	zone_active = true
	wave_i = -1
	cam.locked = true
	cam.lock_x = float(zones[i].x)
	go_shown = false
	event.emit("go_off", {})
	var hint: String = zones[i].get("hint", "")
	if hint != "":
		show_hint(hint)
	_start_wave(0)


func _start_wave(i: int) -> void:
	wave_i = i
	for s: Dictionary in zones[zone_i].waves[i].spawns:
		pending.append({"t": float(s.get("delay", 0.0)), "spec": s})


func _clear_zone() -> void:
	zone_active = false
	cam.locked = false
	var last := zone_i >= zones.size() - 1
	if bool(data.get("boss", false)):
		return
	add_score(500 * (zone_i + 1), false)
	if last:
		cleared_all = true
	event.emit("go", {"final": last})
	Sfx.play("go")


func _finish_stage() -> void:
	if finished:
		return
	finished = true
	_end_combo()
	player.call("celebrate")
	Engine.time_scale = 1.0
	var par := float(data.get("par_time", 240))
	var time_bonus := int(maxf(0.0, par - float(stats.time)) * 20.0)
	var clean_bonus := 5000 if float(stats.damage_taken) <= 0.0 else 0
	add_score(time_bonus + clean_bonus, false)
	var result := stats.duplicate()
	result["score"] = score
	result["stage_score"] = score - int(stats.score_start)
	result["time_bonus"] = time_bonus
	result["clean_bonus"] = clean_bonus
	result["lives"] = lives
	result["rank"] = compute_rank(result)
	event.emit("stage_clear", result)
	get_tree().create_timer(1.8, false).timeout.connect(func() -> void: stage_cleared.emit(result))


func compute_rank(r: Dictionary) -> String:
	var par := float(data.get("par_time", 240))
	var t_score := clampf(par / maxf(1.0, float(r.time)), 0.0, 1.0)
	var d_score := clampf(1.0 - float(r.damage_taken) / (float(player.max_hp) * 2.0), 0.0, 1.0)
	var c_score := clampf(float(r.max_combo) / 24.0, 0.0, 1.0)
	var idx := (t_score * 0.3 + d_score * 0.4 + c_score * 0.3) * 100.0
	for pair: Array in Game.T("rank.thresholds", []):
		if idx >= float(pair[1]):
			return String(pair[0])
	return "D"


# ------------------------------------------------------------------ spawning
func spawn_enemy(spec: Dictionary) -> Actor:
	var kind: String = spec.get("type", "grunt")
	var e: Actor = ENEMY_SCRIPTS[kind].new()
	e.call("init_enemy", kind)
	e.stage = self
	var view := view_rect()
	var lane := float(spec.get("lane", randf()))
	var y := lerpf(band.x, band.y, lane)
	var left := String(spec.get("side", "right")) == "left"
	e.pos = Vector2(view.position.x - 40.0 if left else view.end.x + 40.0, y)
	e.entered = false
	e.set("enter_target", Vector2(view.position.x + 50.0 if left else view.end.x - 50.0, y))
	e.facing = 1 if left else -1
	world.add_child(e)
	enemies.append(e)
	if kind == "boss":
		boss = e
		e.set("enter_target", Vector2(view.end.x - 110.0, lerpf(band.x, band.y, 0.5)))
	return e


func _spawn_prop(kind: String, at: Vector2, drop: String = "") -> Node2D:
	var p: Node2D = PropScript.new()
	p.stage = self
	p.call("setup", kind, at, drop)
	world.add_child(p)
	props.append(p)
	return p


func remove_actor(a: Actor) -> void:
	if a == boss:
		return
	enemies.erase(a)
	release_token(a)
	a.queue_free()


# ------------------------------------------------------------------ queries
func view_rect() -> Rect2:
	return cam.view_rect()


func clamp_actor(a: Actor) -> void:
	a.pos.y = clampf(a.pos.y, band.x, band.y)
	if a == player or a.entered:
		var v := view_rect()
		var m := float(Game.T("world.edge_margin", 18.0))
		var lo := maxf(v.position.x, 0.0) + m
		var hi := minf(v.end.x, stage_len) - m
		if not zone_active and a == player:
			hi = minf(stage_len - m, v.end.x + 400.0)
		a.pos.x = clampf(a.pos.x, lo, hi)


func opponents(a: Actor) -> Array:
	return enemies if a.team == 0 else [player]


func blocked_ahead(a: Actor, dist: float) -> bool:
	for t: Actor in opponents(a):
		if t.dead or not t.entered or t.state in ["down", "dead"]:
			continue
		var dx := (t.pos.x - a.pos.x) * a.facing
		if absf(t.pos.y - a.pos.y) < 10.0 and dx > 0.0 and dx < dist + t.radius:
			return true
	return false


func separation(e: Actor) -> Vector2:
	var push := Vector2.ZERO
	for o: Actor in enemies:
		if o == e or o.dead:
			continue
		var d := e.pos - o.pos
		if absf(d.x) < 26.0 and absf(d.y) < 12.0:
			push.x += signf(d.x if d.x != 0.0 else randf() - 0.5) * (1.0 - absf(d.x) / 26.0)
			push.y += signf(d.y if d.y != 0.0 else randf() - 0.5) * 0.6
	return push


func request_token(e: Actor, kind: String = "melee") -> bool:
	var list: Array = tokens[kind]
	list = list.filter(func(x: Variant) -> bool: return is_instance_valid(x) and not (x as Actor).dead)
	tokens[kind] = list
	if e in list:
		return true
	var cap := int(Game.T("ai.knife_throwers", 1))
	if kind == "melee":
		# the very first fight of the game is gentler: one attacker at a time
		cap = int(Game.T("ai.melee_attackers_first_zone", 1)) if index == 0 and zone_i == 0 else int(Game.T("ai.melee_attackers", 2))
	if list.size() < cap:
		list.append(e)
		return true
	return false


func release_token(e: Actor) -> void:
	for k: String in tokens:
		(tokens[k] as Array).erase(e)


func find_grab_target(p: Actor) -> Actor:
	var best: Actor = null
	var best_d := 1e9
	for e: Actor in enemies:
		if e.dead or not e.entered or e.kind == "boss" or e.z > 4.0:
			continue
		if e.state not in ["idle", "walk", "hurt", "attack", "broken", "enter"]:
			continue
		if e.state == "attack" and e.atk_phase == "active":
			continue
		var dx := (e.pos.x - p.pos.x) * p.facing
		if dx < -4.0 or dx > float(Game.T("player.grab_range", 30.0)) + e.radius or absf(e.pos.y - p.pos.y) > 12.0:
			continue
		if dx < best_d:
			best_d = dx
			best = e
	return best


func find_pickup(p: Actor) -> Node2D:
	for item: Variant in props:
		if not is_instance_valid(item):
			continue
		var pr := item as Node2D
		if pr.call("liftable") and absf(pr.get("pos").x - p.pos.x) < float(Game.T("player.pickup_range", 28.0)) and absf(pr.get("pos").y - p.pos.y) < 16.0:
			return pr
	return null


func take_prop(pr: Node2D) -> void:
	props.erase(pr)
	pr.queue_free()


func drop_prop(kind: String, at: Vector2) -> void:
	var p := _spawn_prop(kind, Vector2(clampf(at.x, 10, stage_len - 10), clampf(at.y, band.x, band.y)))
	p.set("z", 30.0)
	p.set("vz", 60.0)


# ------------------------------------------------------------------ combat resolution
func resolve_attack(attacker: Actor, mv: Dictionary) -> void:
	if mv.get("no_hitbox", false):
		return
	var reach: Array = mv.get("reach", [0, 40])
	var depth := float(mv.get("depth", Game.T("world.depth_tolerance", 12.0)))
	for t: Actor in opponents(attacker):
		if t == attacker or attacker.hit_set.has(t) or not t.entered:
			continue
		if not t.can_be_hit():
			continue
		var dx := (t.pos.x - attacker.pos.x) * attacker.facing
		if dx < float(reach[0]) - t.radius or dx > float(reach[1]) + t.radius:
			continue
		if absf(t.pos.y - attacker.pos.y) > depth + t.radius * 0.25:
			continue
		if not mv.get("air", false) and t.z > 70.0:
			continue
		var res := t.receive_hit(attacker, mv, attacker.facing)
		if res == "miss":
			continue
		attacker.hit_set[t] = true
		attacker.on_attack_connected(t, res)
		if res == "hit":
			_on_hit(attacker, t, mv)
	if attacker.team == 0:
		for item: Variant in props.duplicate():
			if not is_instance_valid(item):
				continue
			var pr := item as Node2D
			if not pr.call("breakable") or attacker.hit_set.has(pr):
				continue
			var ppos: Vector2 = pr.get("pos")
			var pdx := (ppos.x - attacker.pos.x) * attacker.facing
			if pdx < float(reach[0]) - 12.0 or pdx > float(reach[1]) + 12.0 or absf(ppos.y - attacker.pos.y) > depth + 6.0:
				continue
			attacker.hit_set[pr] = true
			attacker.freeze = maxi(attacker.freeze, 3)
			Sfx.play("hit_light")
			fx.flash_fx("spark", ppos + Vector2(0, -16), int(ppos.y), 0.8)
			if pr.call("take_hit"):
				_break_prop(pr)


func _hit_point(attacker: Actor, t: Actor) -> Vector2:
	return Vector2(t.pos.x - attacker.facing * t.radius * 0.6, t.pos.y - t.z - t.body_height * 0.58)


func _on_hit(attacker: Actor, t: Actor, mv: Dictionary) -> void:
	var hs := int(mv.get("hitstop", 3))
	if t.dead:
		hs += 4
	attacker.freeze = maxi(attacker.freeze, hs)
	var at := _hit_point(attacker, t)
	var heavy := float(mv.get("shake", 0.1)) >= 0.3
	var colors := HIT_COLORS if attacker.team == 0 else HURT_COLORS
	fx.flash_fx(String(mv.get("fx", "spark")), at, t.z_index, 0.9 if heavy else 0.7, attacker.facing, Color(1, 1, 1, 1), 0.2 if heavy else 0.14, randf_range(-0.4, 0.4))
	fx.burst(at, t.z_index, colors, 16 if heavy else 8, 220.0 if heavy else 150.0, attacker.facing)
	if mv.get("slash", false):
		fx.flash_fx("slash", at + Vector2(-attacker.facing * 6, 4), t.z_index, 1.0, attacker.facing, Color(1, 1, 1, 0.9), 0.22)
	if mv.get("shockwave", false):
		fx.flash_fx("shockwave", Vector2(t.pos.x, t.pos.y), t.z_index - 4, 1.1, 1, Color(1, 1, 1, 0.9), 0.35)
	Sfx.play(String(mv.get("sfx", "hit_light")), 0.08)
	shake(float(mv.get("shake", 0.1)))
	if heavy:
		cam.kick_zoom(float(Game.T("camera.zoom_punch", 0.06)) * (1.5 if t.dead else 1.0))
	if attacker.team == 0:
		_register_player_hit(t, float(mv.get("damage", 5)))
	if t.dead and t.team == 1:
		_on_enemy_killed(t)


func _register_player_hit(t: Actor, dmg: float) -> void:
	combo += 1
	combo_t = float(Game.T("combo.window", 2.2))
	stats.hits += 1
	var mult := 1.0 + floorf(combo / 10.0) * float(Game.T("combo.multiplier_per_10_hits", 0.5))
	add_score(int(dmg * float(Game.T("combo.score_per_damage", 10)) * mult), false)
	var tiers: Array = Game.T("combo.tiers", [])
	var tier := -1
	for i in tiers.size():
		if combo >= int(tiers[i].hits):
			tier = i
	if tier > combo_tier:
		combo_tier = tier
		Sfx.play("combo_rank", 0.0)
		event.emit("combo_tier", {"tier": tier, "combo": combo})
	stats.max_combo = maxi(int(stats.max_combo), combo)
	event.emit("combo", {"combo": combo, "tier": combo_tier})
	if t != null:
		event.emit("enemy_focus", {"actor": t})


func add_score(v: int, _popup: bool = true) -> void:
	score += v
	event.emit("score", {"score": score})


func _on_enemy_killed(e: Actor) -> void:
	stats.kos += 1
	add_score(int(e.get("def").get("score", 300)), false)
	release_token(e)
	Sfx.play("body_fall", 0.05, -4.0)
	if e == boss:
		Sfx.play("ko")
		slowmo(0.22, 1.3)
		shake(0.9)
		cam.kick_zoom(0.18)
		fx.popup(Vector2(e.pos.x, e.pos.y - 170), "fx.ko", Color("#ff3fa4"), 64, 10)
		boss_dead_t = 0.0
		for o: Actor in enemies:
			if o != boss and not o.dead:
				o.apply_hit({"damage": 999, "knock": 200, "launch": 200, "hitstop": 2}, 1 if o.pos.x > e.pos.x else -1)
		event.emit("boss_dead", {})
		return
	if zone_active and pending.is_empty() and wave_i + 1 >= (zones[zone_i].waves as Array).size() and living_enemies() == 0:
		slowmo(0.3, 0.55)
		cam.kick_zoom(0.1)
		Sfx.play("ko", 0.05, -6.0)


func slowmo(scale_: float, real_seconds: float) -> void:
	if not Game.fx_high() and scale_ < 0.4:
		scale_ = 0.4
	Engine.time_scale = scale_
	slowmo_left = real_seconds


func shake(v: float) -> void:
	cam.add_trauma(v)


# ------------------------------------------------------------------ special hits
func hit_held(p: Actor, e: Actor, mv: Dictionary) -> void:
	e.apply_hit(mv, p.facing, p)
	_on_hit(p, e, mv)


func throw_body(p: Actor, e: Actor, dir: int, mv: Dictionary) -> void:
	e.hp -= float(mv.get("damage", 20))
	if e.hp <= 0.0:
		e.hp = 0.0
		e.dead = true
	e.thrown = true
	e.hit_set = {}
	e.facing = -dir
	e.pos.x = p.pos.x + dir * 18.0
	e.z = 34.0
	e._launch(170.0, dir * float(mv.get("thrown_speed", 300)))
	e.z = 34.0
	e.flash_t = 0.1
	shake(0.3)
	Sfx.play("grab", 0.05)
	_register_player_hit(e, float(mv.get("damage", 20)))
	if e.dead:
		_on_enemy_killed(e)


func thrown_body_hits(body: Actor) -> void:
	var mv := {"damage": Game.move("throw").get("thrown_damage", 14), "knock": 200, "launch": 170, "knockdown": true, "hitstop": 6, "shake": 0.35, "sfx": "hit_heavy", "fx": "burst"}
	var dir := 1 if body.vel.x > 0.0 else -1
	for o: Actor in enemies:
		if o == body or o.dead or body.hit_set.has(o) or not o.can_be_hit() or not o.entered:
			continue
		if absf(o.pos.x - body.pos.x) < o.radius + body.radius and absf(o.pos.y - body.pos.y) < 16.0:
			body.hit_set[o] = true
			o.apply_hit(mv, dir, player)
			_on_hit(player, o, mv)
			fx.popup(Vector2(o.pos.x, o.pos.y - 110), "fx.strike", Color("#8cff5a"), 26)


func on_body_land(a: Actor, bounce: bool) -> void:
	fx.dust(a.pos, 1.4 if bounce else 1.0)
	if bounce:
		Sfx.play("body_fall", 0.08)
		shake(0.22 if a.kind != "boss" else 0.5)
		if a.thrown:
			fx.burst(a.pos, int(a.pos.y), [Color("#ffffff"), Color("#8a7aa8")], 10, 120.0)


func on_block(shield: Actor, attacker: Actor, _mv: Dictionary) -> void:
	block_count += 1
	attacker.freeze = maxi(attacker.freeze, 4)
	shield.freeze = 3
	attacker.pos.x -= attacker.facing * 10.0
	clamp_actor(attacker)
	var at := Vector2(shield.pos.x + shield.facing * 22.0, shield.pos.y - 52.0)
	fx.flash_fx("block", at, shield.z_index, 0.9, shield.facing)
	fx.burst(at, shield.z_index, [Color("#fff6a8"), Color("#ffb13b")], 8, 140.0, shield.facing)
	Sfx.play("block", 0.08)
	shake(0.08)
	if block_count == 2 or block_count % 6 == 0:
		fx.popup(Vector2(shield.pos.x, shield.pos.y - 120), "fx.block", Color("#fff6a8"), 24)
	if block_count >= 2:
		show_hint("hint.shield")


func on_guard_break(e: Actor) -> void:
	Sfx.play("guard_break")
	shake(0.45)
	cam.kick_zoom(0.08)
	var at := Vector2(e.pos.x, e.pos.y - 56.0)
	fx.flash_fx("burst", at, e.z_index, 1.2, 1, Color("#ffd23b"))
	fx.burst(at, e.z_index, [Color("#ffffff"), Color("#ffd23b")], 22, 240.0)
	fx.popup(Vector2(e.pos.x, e.pos.y - 124), "fx.guard_break", Color("#ffd23b"), 34)
	player.freeze = maxi(player.freeze, 8)
	add_score(200, false)
	_register_player_hit(e, 0.0)


func on_perfect_dodge(p: Actor) -> void:
	if dodge_cd > 0.0:
		return
	dodge_cd = 0.8
	fx.popup(Vector2(p.pos.x, p.pos.y - 110), "fx.dodge", Color("#35f0ff"), 22)
	add_score(100, false)


func on_player_grab(_e: Actor) -> void:
	pass


func on_player_hurt(dmg: float) -> void:
	stats.damage_taken += dmg
	_end_combo()
	shake(0.3)
	event.emit("player_hurt", {"hp": player.hp, "max": player.max_hp})


func on_player_dead() -> void:
	lives -= 1
	event.emit("lives", {"lives": lives})
	if lives > 0:
		get_tree().create_timer(0.5, false).timeout.connect(func() -> void:
			var v := view_rect()
			player.call("respawn", Vector2(v.position.x + v.size.x * 0.35, lerpf(band.x, band.y, 0.5)))
			event.emit("player_hurt", {"hp": player.hp, "max": player.max_hp}))
	else:
		finished = true
		_end_combo()
		var result := stats.duplicate()
		result["score"] = score
		get_tree().create_timer(1.0, false).timeout.connect(func() -> void: game_over.emit(result))


func respawn_shockwave(p: Actor) -> void:
	shake(0.45)
	Sfx.play("boss_slam", 0.05, -6.0)
	fx.flash_fx("shockwave", p.pos, p.z_index - 2, 1.6, 1, Color(0.6, 1.0, 1.0, 0.9), 0.4)
	for e: Actor in enemies:
		if e.dead or not e.can_be_hit() or e.kind == "boss":
			continue
		if absf(e.pos.x - p.pos.x) < 110.0 and absf(e.pos.y - p.pos.y) < 50.0:
			e.apply_hit({"damage": 0, "knock": 220, "launch": 160, "knockdown": true, "hitstop": 2}, 1 if e.pos.x > p.pos.x else -1)


func boss_intro(b: Actor) -> void:
	Sfx.play("boss_roar")
	shake(0.5)
	event.emit("boss_intro", {"actor": b})


func boss_phase2(b: Actor) -> void:
	fx.flash_fx("shockwave", b.pos, b.z_index - 2, 2.0, 1, Color(1.0, 0.4, 0.9, 0.9), 0.5)
	event.emit("message", {"key": "msg.boss_phase2", "color": "#ff3fa4"})
	var side := "left"
	for kind: String in b.get("def").get("summon", []):
		pending.append({"t": 0.6, "spec": {"type": kind, "side": side, "lane": randf_range(0.1, 0.9)}})
		side = "right" if side == "left" else "left"
	# push the player away
	if absf(player.pos.x - b.pos.x) < 120.0 and player.can_be_hit():
		player.receive_hit(b, {"damage": 0, "knock": 220, "launch": 120, "knockdown": true, "hitstop": 2}, 1 if player.pos.x > b.pos.x else -1)


func boss_slam(b: Actor, dmg: float, speed: float) -> void:
	shake(0.7)
	cam.kick_zoom(0.05)
	Sfx.play("boss_slam")
	var at := Vector2(b.pos.x + b.facing * 40.0, b.pos.y)
	fx.flash_fx("shockwave", at, b.z_index - 2, 1.6, 1, Color(1, 0.6, 1, 1), 0.4)
	fx.burst(at + Vector2(0, -6), b.z_index, [Color("#ffffff"), Color("#ff3fa4")], 24, 200.0)
	for dir in [-1, 1]:
		var pr: Node2D = ProjectileScript.new()
		pr.stage = self
		pr.call("setup", "wave", at + Vector2(dir * 10, 0), 0.0, dir * speed, dmg, 1)
		world.add_child(pr)


# ------------------------------------------------------------------ projectiles
func spawn_knife(e: Actor, dmg: float, speed: float) -> void:
	var pr: Node2D = ProjectileScript.new()
	pr.stage = self
	pr.call("setup", "knife", Vector2(e.pos.x + e.facing * 22.0, e.pos.y), 50.0, e.facing * speed, dmg, 1)
	world.add_child(pr)
	Sfx.play("knife_throw", 0.08)


func spawn_crate_projectile(p: Actor, mv: Dictionary) -> void:
	var pr: Node2D = ProjectileScript.new()
	pr.stage = self
	pr.call("setup", "crate", Vector2(p.pos.x + p.facing * 20.0, p.pos.y), 48.0, p.facing * float(mv.get("projectile_speed", 330)), float(mv.get("damage", 28)), 0)
	world.add_child(pr)


func projectile_step(pr: Node2D) -> void:
	var kind: String = pr.get("kind")
	var ppos: Vector2 = pr.get("pos")
	var pz: float = pr.get("z")
	var team: int = pr.get("team")
	var hs: Dictionary = pr.get("hit_set")
	var dir := 1 if float(pr.get("vx")) > 0.0 else -1
	# the player can bat knives back with any active attack
	if kind == "knife" and team == 1 and player.atk_phase == "active" and not player.atk.is_empty():
		var front := player.pos.x + player.facing * 30.0
		if absf(ppos.x - front) < 34.0 and absf(ppos.y - player.pos.y) < 16.0 and dir != player.facing:
			pr.call("reflect")
			player.freeze = maxi(player.freeze, 5)
			Sfx.play("block", 0.05, 2.0)
			fx.flash_fx("spark", Vector2(ppos.x, ppos.y - pz), int(ppos.y), 1.1, 1, Color("#8cf6ff"))
			fx.popup(Vector2(ppos.x, ppos.y - 100), "fx.reflect", Color("#35f0ff"), 26)
			add_score(300, false)
			return
	var targets: Array = [player] if team == 1 else enemies
	for t: Actor in targets:
		if hs.has(t) or not t.can_be_hit() or not t.entered:
			continue
		var reach := t.radius + (10.0 if kind == "crate" else 5.0)
		if absf(t.pos.x - ppos.x) > reach or absf(t.pos.y - ppos.y) > (15.0 if kind == "wave" else 11.0):
			continue
		if kind == "wave" and t.z > 14.0:
			continue
		if kind != "wave" and (t.z > pz + 20.0 or t.z + t.body_height * 0.9 < pz):
			continue
		var mv := {"damage": pr.get("damage"), "knock": 150 if kind != "knife" else 70, "stun": 0.4, "hitstop": 5, "shake": 0.3,
			"sfx": "hit_heavy" if kind != "knife" else "hit_light", "fx": "burst" if kind != "knife" else "spark",
			"knockdown": kind != "knife", "launch": 160 if kind != "knife" else 0, "guard_break": kind == "crate"}
		var res := t.receive_hit(player, mv, dir)
		if res == "miss":
			continue
		hs[t] = true
		if res == "hit":
			var fake: Actor = player
			fx.flash_fx(String(mv.fx), Vector2(t.pos.x, t.pos.y - t.z - t.body_height * 0.55), t.z_index, 0.8, dir)
			fx.burst(Vector2(t.pos.x, t.pos.y - t.z - 50), t.z_index, HIT_COLORS if team == 0 else HURT_COLORS, 12, 180.0, dir)
			Sfx.play(String(mv.sfx))
			shake(0.25)
			if team == 0:
				_register_player_hit(t, float(mv.damage))
				if t.dead:
					_on_enemy_killed(t)
			if fake == null:
				pass
		if kind == "crate":
			break_fx(ppos, pz, "crate")
			pr.queue_free()
			return
		if kind == "knife":
			pr.queue_free()
			return


# ------------------------------------------------------------------ props & pickups
func break_fx(at: Vector2, z: float, kind: String) -> void:
	var p := Vector2(at.x, at.y - z)
	if kind == "sign":
		Sfx.play("sign_hit")
		fx.burst(p, int(at.y), [Color("#fff6a8"), Color("#ffb13b")], 18, 200.0)
		return
	Sfx.play("crate_break")
	shake(0.15)
	var s := Sprite2D.new()
	s.texture = load("res://assets/game/sprites/props_crate_broken.png")
	s.position = Vector2(at.x, at.y - 8)
	s.z_index = int(at.y)
	world.add_child(s)
	var tw := s.create_tween()
	tw.tween_interval(0.5)
	tw.tween_property(s, "modulate:a", 0.0, 0.4)
	tw.tween_callback(s.queue_free)
	fx.burst(p, int(at.y), [Color("#e0a060"), Color("#6a3a1a")], 20, 190.0, 0, 500.0, 2.5, 0.6)


func _break_prop(pr: Node2D) -> void:
	var ppos: Vector2 = pr.get("pos")
	var kind: String = pr.get("kind")
	if kind == "crate":
		break_fx(ppos, 10.0, "crate")
	else:
		Sfx.play("crate_break", 0.1, -3.0)
		fx.burst(ppos + Vector2(0, -16), int(ppos.y), [Color("#b0b8c8"), Color("#404858")], 16, 170.0, 0, 500.0)
		shake(0.12)
	var drop: String = pr.get("drop")
	props.erase(pr)
	pr.queue_free()
	if drop != "":
		var item := _spawn_prop(drop, ppos)
		item.set("z", 12.0)
		item.set("vz", 160.0)


func _update_pickups() -> void:
	for item: Variant in props.duplicate():
		if not is_instance_valid(item):
			props.erase(item)
			continue
		var pr := item as Node2D
		if not pr.call("is_pickup") or player.dead:
			continue
		var ppos: Vector2 = pr.get("pos")
		if absf(ppos.x - player.pos.x) < 18.0 and absf(ppos.y - player.pos.y) < 12.0 and float(pr.get("z")) < 6.0:
			var heal := float(Game.T("items.%s.heal" % String(pr.get("kind")), 20))
			player.call("heal", heal)
			Sfx.play("heal")
			fx.popup(Vector2(player.pos.x, player.pos.y - 110), "fx.heal", Color("#8cff5a"), 24)
			fx.burst(Vector2(ppos.x, ppos.y - 10), int(ppos.y), [Color("#ffffff"), Color("#8cff5a")], 12, 120.0)
			props.erase(pr)
			pr.queue_free()


# ------------------------------------------------------------------ small helpers used by actors
func dust(at: Vector2, strength: float = 1.0) -> void:
	fx.dust(at, strength)


func afterimage(a: Node2D) -> void:
	if Game.fx_high() or Engine.get_physics_frames() % 2 == 0:
		fx.afterimage(a, Color(0.2, 0.95, 1.0, 0.55) if a == player else Color(1.0, 0.25, 0.8, 0.5))


func popup_text(at: Vector2, key: String, color: Color) -> void:
	fx.popup(at, key, color, 26)


func show_hint(key: String) -> void:
	if seen_hints.has(key):
		return
	seen_hints[key] = true
	event.emit("hint", {"key": key})


func set_paused(v: bool) -> void:
	paused_world = v
	if v:
		Engine.time_scale = 1.0
		slowmo_left = 0.0
