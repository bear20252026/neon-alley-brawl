extends RefCounted
## Headless play-through bot used by selftests:
##   godot --headless --fixed-fps 60 -- --autoplay [--god] [--stage=N]
## With a real renderer (e.g. xvfb-run godot ...) add --capture=/abs/dir to save
## a PNG every 4 s of play and one per results screen, for visual review.
## Plays every stage with a simple brawler brain, auto-advances menus, prints
## per-stage stats and "AUTOPLAY COMPLETE" or "AUTOPLAY FAILED".

var main: Node
var god := false
var t := 0.0
var press_cd := 0.0
var jump_cd := 0.0
var chain := 0
var log_t := 0.0
var start_stage := 0
var deaths := 0
var total_frames := 0
var capture_dir := ""
var capture_t := 0.0
var shots := 0


func _init(m: Node) -> void:
	main = m
	var args := OS.get_cmdline_user_args()
	god = "--god" in args
	for a in args:
		if a.begins_with("--stage="):
			start_stage = int(a.substr(8))
		if a.begins_with("--capture="):
			capture_dir = a.substr(10)
			DirAccess.make_dir_recursive_absolute(capture_dir)
	Game.tutorial_done = true
	main.get_tree().physics_frame.connect(_frame)
	main.call_deferred("start_run")
	if start_stage > 0:
		main.get_tree().create_timer(0.2).timeout.connect(func() -> void: main.call("start_stage", start_stage, {"lives": 3, "score": 0}))


func _frame() -> void:
	total_frames += 1
	var dt := 1.0 / 60.0
	t += dt
	if total_frames > 60 * 60 * 25:
		print("AUTOPLAY FAILED: timeout")
		main.get_tree().quit(1)
		return
	var state: String = main.get("state")
	if capture_dir != "":
		capture_t += dt
		if capture_t >= 4.0:
			capture_t = 0.0
			_shot(state)
	if state == "results":
		var modal: Control = main.get("modal")
		if modal and is_instance_valid(modal):
			var bs: Array = modal.get("buttons")
			if not bs.is_empty() and not (bs[0] as Button).disabled and not modal.has_meta("bot_done"):
				modal.set_meta("bot_done", true)
				if capture_dir != "":
					_shot("results")
				var r: Dictionary = modal.get("result")
				print("RESULT ", JSON.stringify(r))
				if bool(modal.get("final_mode")):
					print("AUTOPLAY COMPLETE score=%d deaths=%d frames=%d" % [int(r.score), deaths, total_frames])
					main.get_tree().quit(0)
					return
				(bs[0] as Button).pressed.emit()
		return
	if state == "gameover":
		print("AUTOPLAY FAILED: game over at stage %d" % int(main.get("stage_i")))
		main.get_tree().quit(2)
		return
	var stage: Node = main.get("stage")
	if stage == null or not is_instance_valid(stage):
		return
	var p: Actor = stage.get("player")
	if p == null:
		return
	if not p.auto_input.is_valid():
		p.auto_input = _brain
	if god:
		p.hp = maxf(p.hp, p.max_hp * 0.5)
	log_t += dt
	if log_t > 5.0:
		log_t = 0.0
		print("t=%.0f stage=%d y=%.1f st=%s x=%.0f hp=%.0f enemies=%d zone=%d score=%d combo_max=%d" % [t, int(main.get("stage_i")), p.pos.y, p.state, p.pos.x, p.hp, int(stage.call("living_enemies")), int(stage.get("zone_i")), int(stage.get("score")), int(stage.get("stats").max_combo)])
		for e: Actor in stage.get("enemies"):
			if not e.dead:
				print("   enemy %s state=%s entered=%s pos=%s z=%.0f hp=%.0f" % [e.kind, e.state, e.entered, e.pos, e.z, e.hp])


func _brain(p: Actor) -> Dictionary:
	var stage: Node = p.stage
	press_cd -= 1.0 / 60.0
	jump_cd -= 1.0 / 60.0
	var press: Array = []
	var target: Actor = null
	var best := 1e9
	for e: Actor in stage.get("enemies"):
		if e.dead or not e.entered:
			continue
		var d := absf(e.pos.x - p.pos.x) + absf(e.pos.y - p.pos.y) * 2.0
		if d < best:
			best = d
			target = e
	# jump boss shockwaves
	for c in stage.get("world").get_children():
		if c.get("kind") == "wave" and absf(float(c.get("pos").x) - p.pos.x) < 60.0 and absf(float(c.get("pos").y) - p.pos.y) < 18.0 and jump_cd <= 0.0:
			jump_cd = 0.8
			return {"move": Vector2.ZERO, "press": ["jump"]}
	if target == null:
		return {"move": Vector2(1, 0), "press": []}
	var dx := target.pos.x - p.pos.x
	var dy := target.pos.y - p.pos.y
	var side := -1.0 if dx > 0.0 else 1.0
	if absf(dx) < 6.0:  # stacked on the target: step toward open space
		side = -1.0 if p.pos.x > float(stage.call("view_rect").get_center().x) else 1.0
	var want := Vector2(target.pos.x + side * 34.0, target.pos.y)
	var mv := (want - p.pos)
	var move := Vector2(clampf(mv.x / 10.0, -1, 1), clampf(mv.y / 6.0, -1, 1))
	if absf(mv.x) < 8.0:
		move.x = 0.0
	if absf(mv.y) < 3.0:
		move.y = 0.0
	if absf(dx) < 70.0 and absf(dy) < 9.0:
		if (dx > 0.0) != (p.facing > 0):
			move.x = signf(dx)
		elif press_cd <= 0.0:
			press_cd = 0.14
			chain += 1
			var shield_front: bool = target.kind == "shield" and target.get("guard_up") and target.facing != p.facing
			if shield_front or chain % 3 == 0:
				press.append("heavy")
			else:
				press.append("light")
	# dodge boss charges
	if target.kind == "boss" and target.state == "charge_windup" and jump_cd <= 0.0:
		jump_cd = 0.6
		press = ["roll"]
		move = Vector2(0, 1 if p.pos.y < 300 else -1)
	return {"move": move, "press": press}


func _shot(tag: String) -> void:
	var img := main.get_viewport().get_texture().get_image()
	if img == null:
		return
	shots += 1
	img.save_png("%s/%03d_%s_s%d.png" % [capture_dir, shots, tag, int(main.get("stage_i"))])
