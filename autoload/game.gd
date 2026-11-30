extends Node
## Global state: settings, persistent save (best scores, tutorial flag),
## language choice, tuning/stage data and the last-used input device.

signal settings_changed
signal locale_changed
signal device_changed(device: String)

const L10n = preload("res://scripts/localization/l10n.gd")
const SAVE_PATH := "user://neon_alley_save.cfg"
const WEB_LOCALE_KEY := "neon-alley.locale"

var tuning: Dictionary = {}
var stages: Array = []
var settings := {
	"master": 0.9, "music": 0.7, "sfx": 0.9,
	"fx_quality": "high", "shake": true, "language": "auto",
}
var best := {"score": 0, "rank": "", "combo": 0, "time": 0.0, "cleared": false}
var tutorial_done := false
var last_device := "keyboard"  # keyboard | gamepad | touch
var touch_seen := false


func _enter_tree() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	tuning = _read_json("res://config/tuning.json")
	stages = _read_json("res://config/stages.json").get("stages", [])
	preload("res://scripts/core/input_setup.gd").install()
	_load()
	apply_locale()
	apply_audio()


func _read_json(path: String) -> Dictionary:
	var text := FileAccess.get_file_as_string(path)
	var data: Variant = JSON.parse_string(text)
	assert(data is Dictionary, "Invalid JSON: " + path)
	return data


## Dotted lookup into tuning.json, e.g. T("player.walk_speed").
func T(path: String, fallback: Variant = null) -> Variant:
	var node: Variant = tuning
	for part in path.split("."):
		if node is Dictionary and (node as Dictionary).has(part):
			node = (node as Dictionary)[part]
		else:
			return fallback
	return node


func move(id: String) -> Dictionary:
	return tuning["moves"].get(id, {})


func enemy_def(kind: String) -> Dictionary:
	return tuning["enemies"].get(kind, {})


# ---------------------------------------------------------------- settings
func set_setting(key: String, value: Variant) -> void:
	settings[key] = value
	if key == "language":
		apply_locale()
		if OS.has_feature("web"):
			var js := "window.protoScrollerSetLocale && window.protoScrollerSetLocale(%s, %s)" % [JSON.stringify(L10n.locale), "true" if value == "auto" else "false"]
			JavaScriptBridge.eval(js, true)
	apply_audio()
	save()
	settings_changed.emit()


func apply_audio() -> void:
	_set_bus("Master", float(settings.master))
	_set_bus("Music", float(settings.music))
	_set_bus("SFX", float(settings.sfx))
	_set_bus("UI", float(settings.sfx))


func _set_bus(bus_name: String, linear: float) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx >= 0:
		AudioServer.set_bus_volume_db(idx, linear_to_db(maxf(linear, 0.0001)))
		AudioServer.set_bus_mute(idx, linear <= 0.001)


func apply_locale() -> void:
	var lang: String = settings.language
	if lang == "auto":
		lang = detect_locale()
	L10n.set_locale(lang)
	locale_changed.emit()


func detect_locale() -> String:
	var source := OS.get_locale()
	if OS.has_feature("web"):
		var saved: Variant = JavaScriptBridge.eval("(()=>{try{return localStorage.getItem('%s')||''}catch(e){return ''}})()" % WEB_LOCALE_KEY, true)
		if saved is String and not (saved as String).is_empty():
			source = saved
		else:
			var nav: Variant = JavaScriptBridge.eval("(navigator.languages&&navigator.languages[0])||navigator.language||''", true)
			if nav is String and not (nav as String).is_empty():
				source = nav
	var env := OS.get_environment("PROTO_SCROLLER_LOCALE")
	if not env.is_empty():
		source = env
	return "zh-CN" if source.to_lower().begins_with("zh") else "en"


func fx_high() -> bool:
	return settings.fx_quality == "high"


# ---------------------------------------------------------------- save
func record_run(score: int, rank: String, combo: int, time_s: float, cleared: bool) -> Dictionary:
	var news := {}
	if score > int(best.score):
		best.score = score
		news["score"] = true
	if cleared and (best.rank == "" or _rank_value(rank) > _rank_value(best.rank)):
		best.rank = rank
		news["rank"] = true
	if combo > int(best.combo):
		best.combo = combo
		news["combo"] = true
	if cleared and (float(best.time) <= 0.0 or time_s < float(best.time)):
		best.time = time_s
		news["time"] = true
	if cleared:
		best.cleared = true
	save()
	return news


func _rank_value(r: String) -> int:
	return "DCBAS".find(r)


func save() -> void:
	var cfg := ConfigFile.new()
	for k: String in settings:
		cfg.set_value("settings", k, settings[k])
	for k: String in best:
		cfg.set_value("best", k, best[k])
	cfg.set_value("progress", "tutorial_done", tutorial_done)
	cfg.save(SAVE_PATH)


func _load() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(SAVE_PATH) != OK:
		return
	for k: String in settings:
		settings[k] = cfg.get_value("settings", k, settings[k])
	for k: String in best:
		best[k] = cfg.get_value("best", k, best[k])
	tutorial_done = bool(cfg.get_value("progress", "tutorial_done", false))


# ---------------------------------------------------------------- devices
func _input(event: InputEvent) -> void:
	var dev := last_device
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		dev = "touch"
		touch_seen = true
	elif event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf((event as InputEventJoypadMotion).axis_value) > 0.5):
		dev = "gamepad"
	elif event is InputEventKey or event is InputEventMouseButton:
		dev = "keyboard"
	if dev != last_device:
		last_device = dev
		device_changed.emit(dev)


func is_touch_device() -> bool:
	return touch_seen or DisplayServer.is_touchscreen_available()
