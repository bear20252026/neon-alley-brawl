extends Node
## Combat outcome check (run by the Manus game verifier, see game-verification.json):
##   godot --headless --path . res://selftest/combat_check.tscn
## Drives NOVA through scripted inputs against frozen enemies and asserts the
## core verbs: light/heavy chain, knockdown, shield block + guard break, grab,
## weapon pickup, sign swing. Prints NEON_COMBAT_OK on success.

var stage: Node
var p: Actor
var queue: Array = []      # [{"at": frame, "press": [..], "move": Vector2}]
var frame := 0
var failures: Array = []
var step := 0
var step_frame := 0
var target: Actor


func _ready() -> void:
	_setup.call_deferred()


func _setup() -> void:
	var data: Dictionary = (Game.stages[0] as Dictionary).duplicate(true)
	data.zones = []
	data.props = []
	stage = load("res://scripts/world/stage.gd").new()
	stage.call("setup", data, 0, {"lives": 3, "score": 0})
	add_child(stage)
	p = stage.get("player")
	p.auto_input = _bot
	get_tree().physics_frame.connect(_tick)


func _bot(_a: Actor) -> Dictionary:
	var press: Array = []
	var move := Vector2.ZERO
	for q: Dictionary in queue:
		if int(q.at) == frame:
			press.append_array(q.get("press", []))
		if q.has("move") and frame >= int(q.at) and frame < int(q.at) + int(q.get("hold", 1)):
			move = q.move
	return {"move": move, "press": press}


func _spawn(kind: String, dx: float, frozen: bool = true) -> Actor:
	var e: Actor = stage.call("spawn_enemy", {"type": kind, "lane": 0.5})
	e.pos = p.pos + Vector2(dx, 0)
	e.entered = true
	e.facing = -1 if dx > 0 else 1
	e.state = "idle"
	if frozen:
		e.set_physics_process(false)
	return e


func _press(offset: int, actions: Array) -> void:
	queue.append({"at": frame + offset, "press": actions})


func _check(cond: bool, label: String) -> void:
	print(("PASS " if cond else "FAIL ") + label)
	if not cond:
		failures.append(label)


func _tick() -> void:
	frame += 1
	if frame < 30:
		return
	p.hp = p.max_hp
	var local := frame - step_frame
	match step:
		0:
			# light, light -> heavy: jab, cross, uppercut launcher (knockdown)
			p.facing = 1
			target = _spawn("grunt", 26.0)
			target.hp = 400.0
			target.max_hp = 400.0
			for i in 3:
				_press(4 + i * 16, ["heavy" if i == 2 else "light"])
			_next()
		1:
			if local == 110:
				_check(int(stage.get("stats").hits) >= 3, "light/light/heavy chain lands 3 hits (got %d)" % int(stage.get("stats").hits))
				_check(int(stage.get("stats").max_combo) >= 3 or int(stage.get("combo")) >= 3, "combo counter reaches 3")
				_check(target.state in ["air", "down", "getup"], "uppercut finisher knocks the thug down (state=%s)" % target.state)
				_check(target.hp < 400.0, "damage applied")
				_clear()
				_next()
		2:
			# shield: light is blocked from the front, heavy breaks the guard
			p.pos = Vector2(p.pos.x, p.pos.y)
			p.state = "idle"
			p.facing = 1
			target = _spawn("shield", 28.0)
			_press(6, ["light"])
			_next()
		3:
			if local == 40:
				_check(int(stage.get("block_count")) >= 1, "shield blocks a frontal light hit")
				_check(bool(target.get("guard_up")), "guard still up after light")
				_press(4, ["heavy"])
			if local == 90:
				_check(not bool(target.get("guard_up")), "heavy attack breaks the guard")
				_clear()
				_next()
		4:
			# grab an idle thug and knee him
			p.state = "idle"
			p.facing = 1
			target = _spawn("grunt", 20.0)
			target.hp = 400.0
			target.max_hp = 400.0
			_press(4, ["grab"])
			_press(24, ["light"])
			_next()
		5:
			if local == 20:
				_check(p.state == "grab", "grab seizes an adjacent thug (state=%s)" % p.state)
			if local == 70:
				_check(target.hp < 400.0, "knee strike from grab deals damage")
				_clear()
				p.state = "idle"
				_next()
		6:
			# pick up a street sign and swing it
			p.state = "idle"
			p.facing = 1
			stage.call("_spawn_prop", "sign", p.pos + Vector2(8, 0))
			_press(4, ["grab"])
			_next()
		7:
			if local == 40:
				_check(String(p.get("holding")) == "sign", "street sign can be picked up (holding=%s)" % String(p.get("holding")))
				target = _spawn("grunt", 34.0)
				_press(2, ["light"])
			if local == 90:
				_check(target.hp < target.max_hp, "sign swing hits")
				_finish()


func _next() -> void:
	step += 1
	step_frame = frame


func _clear() -> void:
	for e: Actor in (stage.get("enemies") as Array).duplicate():
		stage.call("remove_actor", e)
		e.queue_free()
	(stage.get("enemies") as Array).clear()


func _finish() -> void:
	if failures.is_empty():
		print("NEON_COMBAT_OK")
	else:
		print("NEON_COMBAT_FAIL ", failures)
	_clear()
	stage.queue_free()
	preload("res://scripts/world/sprite_anim.gd").clear_cache()
	get_tree().quit(0 if failures.is_empty() else 1)
