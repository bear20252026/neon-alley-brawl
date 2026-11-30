extends Node
## Data outcome check: stage/wave data shape, enemy coverage, en/zh-CN key
## parity for every key referenced by data, and best-score save round-trip.
## Prints NEON_DATA_OK on success.

const L10n = preload("res://scripts/localization/l10n.gd")

var failures: Array = []


func _check(cond: bool, label: String) -> void:
	print(("PASS " if cond else "FAIL ") + label)
	if not cond:
		failures.append(label)


func _ready() -> void:
	var stages: Array = Game.stages
	var non_boss := stages.filter(func(s: Dictionary) -> bool: return not bool(s.get("boss", false)))
	_check(non_boss.size() == 2, "exactly two regular stages")
	_check(bool((stages.back() as Dictionary).get("boss", false)), "final stage is the boss fight")
	var kinds := {}
	for s: Dictionary in stages:
		for z: Dictionary in s.zones:
			_check(not (z.waves as Array).is_empty(), "%s zone at %s has waves" % [s.id, z.x])
			for w: Dictionary in z.waves:
				for sp: Dictionary in w.spawns:
					kinds[sp.type] = true
					_check(Game.tuning.enemies.has(sp.type), "enemy type %s is tuned" % sp.type)
	for k in ["grunt", "shield", "knife", "boss"]:
		_check(kinds.has(k), "enemy type %s appears in waves" % k)
	# localisation parity
	var en: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://localization/en.json"))
	var zh: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://localization/zh-CN.json"))
	var missing := []
	for k: String in en:
		if not zh.has(k):
			missing.append(k)
	for k: String in zh:
		if not en.has(k):
			missing.append(k)
	_check(missing.is_empty(), "en/zh-CN catalogs have identical keys %s" % str(missing))
	var refs := []
	for s: Dictionary in stages:
		refs.append_array([s.title_key, s.subtitle_key])
		for z: Dictionary in s.zones:
			if z.has("hint"):
				refs.append(z.hint)
	for e: Dictionary in Game.tuning.enemies.values():
		refs.append(e.name_key)
	for t: Dictionary in Game.tuning.combo.tiers:
		refs.append(t.key)
	for k: String in refs:
		_check(en.has(k), "referenced key %s exists" % k)
	# save round-trip
	var before: Dictionary = Game.best.duplicate()
	var news: Dictionary = Game.record_run(int(before.score) + 1234, "A", 12, 200.0, true)
	_check(news.has("score"), "new best score is detected")
	var cfg := ConfigFile.new()
	_check(cfg.load(Game.SAVE_PATH) == OK and int(cfg.get_value("best", "score", 0)) == int(before.score) + 1234, "best score persisted to disk")
	Game.best = before
	Game.save()
	# locale switch
	L10n.set_locale("zh-CN")
	var zh_title := L10n.t("title.start")
	L10n.set_locale("en")
	_check(zh_title != L10n.t("title.start"), "language switch changes strings")
	if failures.is_empty():
		print("NEON_DATA_OK")
	else:
		print("NEON_DATA_FAIL ", failures)
	get_tree().quit(0 if failures.is_empty() else 1)
