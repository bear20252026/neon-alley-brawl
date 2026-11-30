extends Node
## Game flow: title -> (first-play guide) -> stage 1 -> results -> stage 2 ->
## results -> boss -> final results. Also owns pause, transitions and saves.

const StageScript = preload("res://scripts/world/stage.gd")
const HudScript = preload("res://scripts/ui/hud.gd")
const TouchScript = preload("res://scripts/ui/touch_controls.gd")
const TitleScript = preload("res://scripts/ui/title_screen.gd")
const MenuScript = preload("res://scripts/ui/menu_screen.gd")
const SettingsScript = preload("res://scripts/ui/settings_menu.gd")
const ControlsScript = preload("res://scripts/ui/controls_panel.gd")
const ResultsScript = preload("res://scripts/ui/results_screen.gd")
const UI = preload("res://scripts/ui/ui_kit.gd")
const L10n = preload("res://scripts/localization/l10n.gd")
## Developer bot (excluded from Web exports); see scripts/dev/autoplay.gd.
const AUTOPLAY_PATH := "res://scripts/dev/autoplay.gd"

var state := "title"      # title | playing | paused | results | gameover
var stage: Node
var stage_i := 0
var run := {}
var stage_carry := {}
var hud: Control
var touch: Control
var hud_layer: CanvasLayer
var menu_layer: CanvasLayer
var title: Control
var modal: Control
var fade: ColorRect
var autoplay: RefCounted = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	RenderingServer.set_default_clear_color(Color("#08050f"))
	hud_layer = CanvasLayer.new()
	hud_layer.layer = 10
	add_child(hud_layer)
	hud = HudScript.new()
	hud.visible = false
	hud_layer.add_child(hud)
	var touch_layer := CanvasLayer.new()
	touch_layer.layer = 20
	add_child(touch_layer)
	touch = TouchScript.new()
	touch_layer.add_child(touch)
	touch.connect("pause_pressed", _toggle_pause)
	menu_layer = CanvasLayer.new()
	menu_layer.layer = 30
	add_child(menu_layer)
	fade = ColorRect.new()
	fade.color = Color("#08050f")
	fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	fade.modulate.a = 0.0  # _fade_in() raises it to 1 before tweening out
	var fade_layer := CanvasLayer.new()
	fade_layer.layer = 50
	add_child(fade_layer)
	fade_layer.add_child(fade)
	Game.locale_changed.connect(func() -> void: hud.call("refresh_texts"))
	get_tree().get_root().focus_exited.connect(func() -> void:
		if state == "playing":
			_toggle_pause())
	var args := OS.get_cmdline_user_args()
	if "--autoplay" in args and ResourceLoader.exists(AUTOPLAY_PATH):
		autoplay = (load(AUTOPLAY_PATH) as GDScript).new(self)
		return
	# Debug builds only (editor / Preview): open with ?stage=2 to jump straight
	# to a stage (0 = Neon Street, 1 = Parking Garage, 2 = boss rooftop).
	if OS.is_debug_build() and OS.has_feature("web"):
		var q := String(JavaScriptBridge.eval("location.search", true))
		if q.contains("touch=1"):  # preview the phone layout on a desktop browser
			Game.touch_seen = true
			Game.last_device = "touch"
			touch.visible = true
		var m := RegEx.create_from_string("stage=(\\d)").search(q)
		if m and int(m.get_string(1)) < Game.stages.size():
			run = {"score": 0, "time": 0.0, "max_combo": 0, "kos": 0, "damage": 0.0, "ranks": []}
			start_stage(int(m.get_string(1)), {"lives": int(Game.T("player.lives", 3)), "score": 0})
			_fade_in()
			return
	show_title()
	_fade_in()


func _exit_tree() -> void:
	preload("res://scripts/world/sprite_anim.gd").clear_cache()
	autoplay = null


# ------------------------------------------------------------------ transitions
func _fade_in(t: float = 0.35) -> void:
	fade.modulate.a = 1.0
	var tw := create_tween()
	tw.tween_property(fade, "modulate:a", 0.0, t)


func _transition(action: Callable, t: float = 0.28) -> void:
	fade.mouse_filter = Control.MOUSE_FILTER_STOP
	var tw := create_tween()
	tw.tween_property(fade, "modulate:a", 1.0, t)
	tw.tween_callback(action)
	tw.tween_property(fade, "modulate:a", 0.0, t)
	tw.tween_callback(func() -> void: fade.mouse_filter = Control.MOUSE_FILTER_IGNORE)


func _clear_modal() -> void:
	if modal and is_instance_valid(modal):
		modal.queue_free()
	modal = null


func _clear_stage() -> void:
	get_tree().paused = false
	Engine.time_scale = 1.0
	if stage and is_instance_valid(stage):
		stage.queue_free()
	stage = null
	hud.visible = false
	touch.call("set_active", false)


# ------------------------------------------------------------------ title
func show_title() -> void:
	_clear_stage()
	_clear_modal()
	state = "title"
	if title == null:
		title = TitleScript.new()
		menu_layer.add_child(title)
		title.connect("start_pressed", func() -> void: _transition(start_run))
		title.connect("settings_pressed", func() -> void: _open_settings(title))
		title.connect("controls_pressed", func() -> void: _open_controls(title, false))
	title.visible = true
	title.call("refresh")
	Sfx.music("title")


func _focus_first(c: Control) -> void:
	if c == null or not is_instance_valid(c):
		return
	var bs: Variant = c.get("buttons")
	if bs is Array and not (bs as Array).is_empty():
		(bs[0] as Button).grab_focus()


func _open_settings(back_to: Control) -> void:
	var s := SettingsScript.new()
	menu_layer.add_child(s)
	s.connect("closed", func() -> void: _focus_first(back_to))


func _open_controls(back_to: Control, tutorial: bool, then: Callable = Callable()) -> void:
	var c := ControlsScript.new()
	c.set("tutorial", tutorial)
	menu_layer.add_child(c)
	c.connect("closed", func() -> void:
		if then.is_valid():
			then.call()
		else:
			_focus_first(back_to))


# ------------------------------------------------------------------ run flow
func start_run() -> void:
	run = {"score": 0, "time": 0.0, "max_combo": 0, "kos": 0, "damage": 0.0, "ranks": []}
	stage_carry = {"lives": int(Game.T("player.lives", 3)), "score": 0}
	if title:
		title.visible = false
	if not Game.tutorial_done:
		state = "tutorial"
		_open_controls(null, true, func() -> void:
			Game.tutorial_done = true
			Game.save()
			_transition(func() -> void: start_stage(0, stage_carry)))
		return
	start_stage(0, stage_carry)


func start_stage(i: int, carry: Dictionary) -> void:
	_clear_stage()
	_clear_modal()
	if title:
		title.visible = false
	stage_i = i
	stage_carry = carry.duplicate()
	stage = StageScript.new()
	stage.process_mode = Node.PROCESS_MODE_PAUSABLE
	stage.call("setup", Game.stages[i], i, carry)
	add_child(stage)
	move_child(stage, 0)
	stage.connect("stage_cleared", _on_stage_cleared)
	stage.connect("game_over", _on_game_over)
	hud.visible = true
	hud.call("bind", stage)
	touch.call("set_active", true)
	state = "playing"
	var sd: Dictionary = Game.stages[i]
	var is_boss := bool(sd.get("boss", false))
	var kicker := L10n.t("stage.final") if is_boss else L10n.t("stage.label", {"n": i + 1})
	hud.call("show_banner", kicker, L10n.t(String(sd.title_key)), L10n.t(String(sd.subtitle_key)), UI.CYAN if not is_boss else UI.MAGENTA, 1.8)
	Sfx.play("go", 0.0, -4.0)


func _on_stage_cleared(result: Dictionary) -> void:
	run.score = int(result.score)
	run.time = float(run.time) + float(result.time)
	run.max_combo = maxi(int(run.max_combo), int(result.max_combo))
	run.kos = int(run.kos) + int(result.kos)
	run.damage = float(run.damage) + float(result.damage_taken)
	(run.ranks as Array).append(String(result.rank))
	state = "results"
	touch.call("set_active", false)
	var last := stage_i >= Game.stages.size() - 1
	var r := ResultsScript.new()
	if last:
		var final := {"score": run.score, "time": run.time, "max_combo": run.max_combo, "kos": run.kos, "rank": _final_rank()}
		var news := Game.record_run(int(final.score), String(final.rank), int(final.max_combo), float(final.time), true)
		r.call("setup", final, true, news)
		Sfx.music("title")
	else:
		r.call("setup", result, false, {}, L10n.t(String(Game.stages[stage_i].title_key)))
	menu_layer.add_child(r)
	modal = r
	r.connect("chosen", _on_results_choice.bind(result))


func _on_results_choice(id: String, result: Dictionary) -> void:
	if state != "results":
		return
	state = "transition"
	match id:
		"next":
			_transition(func() -> void: start_stage(stage_i + 1, {"lives": int(result.lives), "score": int(result.score)}))
		"play_again":
			_transition(start_run)
		"title":
			_transition(show_title)


func _final_rank() -> String:
	var order := "DCBAS"
	var total := 0.0
	for r: String in run.ranks:
		total += order.find(r)
	var avg := int(roundf(total / maxf(1.0, float((run.ranks as Array).size()))))
	return order[clampi(avg, 0, 4)]


func _on_game_over(stats: Dictionary) -> void:
	state = "gameover"
	touch.call("set_active", false)
	Game.record_run(int(stats.score), "", int(stats.max_combo), 0.0, false)
	var m := MenuScript.new()
	m.call("setup", "go.title", "go.sub", [["retry", "go.retry", UI.MAGENTA], ["quit", "go.quit", UI.CYAN]], UI.MAGENTA)
	menu_layer.add_child(m)
	modal = m
	Sfx.stop_music(1.2)
	m.connect("chosen", func(id: String) -> void:
		if id == "retry":
			_transition(func() -> void: start_stage(stage_i, {"lives": int(Game.T("player.lives", 3)), "score": int(stage_carry.get("score", 0))}))
		else:
			_transition(show_title))


# ------------------------------------------------------------------ pause
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause") and (state == "playing"):
		get_viewport().set_input_as_handled()
		_toggle_pause()
	elif state == "title" and title and title.visible and event is InputEventKey and event.is_pressed():
		pass


func _toggle_pause() -> void:
	if state == "playing":
		state = "paused"
		get_tree().paused = true
		Engine.time_scale = 1.0
		touch.call("set_active", false)
		Sfx.ui("ui_back")
		_show_pause()
	elif state == "paused":
		_resume()


func _show_pause() -> void:
	var m := MenuScript.new()
	m.call("setup", "pause.title", "", [["resume", "pause.resume"], ["controls", "title.controls", UI.CYAN], ["settings", "title.settings", UI.CYAN], ["restart", "pause.restart", UI.YELLOW], ["quit", "pause.quit", UI.CYAN]], UI.MAGENTA, "resume")
	menu_layer.add_child(m)
	modal = m
	m.connect("chosen", _on_pause_choice.bind(m))


func _on_pause_choice(id: String, m: Control) -> void:
	match id:
		"resume":
			_resume()
		"controls":
			_open_controls(m, false)
		"settings":
			_open_settings(m)
		"restart":
			_clear_modal()
			_transition(func() -> void: start_stage(stage_i, stage_carry))
		"quit":
			_clear_modal()
			_transition(show_title)


func _resume() -> void:
	_clear_modal()
	state = "playing"
	get_tree().paused = false
	touch.call("set_active", true)
