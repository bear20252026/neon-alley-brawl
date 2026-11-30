extends Control
## Stage results and the final run summary. Lines count up one by one, then
## the rank letter slams in. Final mode also shows local best records.

signal chosen(id: String)

const UI = preload("res://scripts/ui/ui_kit.gd")
const L10n = preload("res://scripts/localization/l10n.gd")
const RANK_COLORS := {"S": Color("#ff3fa4"), "A": Color("#ffd23b"), "B": Color("#35f0ff"), "C": Color("#8cff5a"), "D": Color("#a996c9")}

var final_mode := false
var result: Dictionary = {}
var news: Dictionary = {}
var stage_title := ""
var buttons: Array = []
var rank_label: Label
var lines: Array = []


func setup(result_: Dictionary, final_: bool, news_: Dictionary = {}, stage_title_: String = "") -> void:
	result = result_
	final_mode = final_
	news = news_
	stage_title = stage_title_


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(UI.dim_backdrop(0.8))
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var p := UI.panel(UI.YELLOW if final_mode else UI.MAGENTA)
	center.add_child(p)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 40)
	p.add_child(h)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	v.custom_minimum_size = Vector2(520, 0)
	h.add_child(v)
	var t := UI.label(L10n.t("res.final_title" if final_mode else "res.title"), 46, UI.YELLOW if final_mode else UI.MAGENTA, true, 12)
	v.add_child(t)
	var sub := UI.label(L10n.t("res.final_sub") if final_mode else stage_title, 18, UI.DIM)
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub.custom_minimum_size = Vector2(520, 0)
	v.add_child(sub)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 10)
	v.add_child(gap)
	var rows: Array = []
	if final_mode:
		rows = [
			["res.total_time", UI.fmt_time(float(result.get("time", 0))), news.has("time")],
			["res.max_combo", str(result.get("max_combo", 0)), news.has("combo")],
			["res.kos", str(result.get("kos", 0)), false],
			["res.score", "%07d" % int(result.get("score", 0)), news.has("score")],
		]
	else:
		rows = [
			["res.time", UI.fmt_time(float(result.get("time", 0))), false],
			["res.max_combo", str(result.get("max_combo", 0)), false],
			["res.damage", str(int(result.get("damage_taken", 0))), false],
			["res.kos", str(result.get("kos", 0)), false],
			["res.time_bonus", "+" + str(result.get("time_bonus", 0)), false],
			["res.clean_bonus", "+" + str(result.get("clean_bonus", 0)), false],
			["res.score", "%07d" % int(result.get("score", 0)), false],
		]
	for r: Array in rows:
		var line := HBoxContainer.new()
		var k := UI.label(L10n.t(String(r[0])), 22, UI.TEXT)
		k.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(k)
		if r[2]:
			line.add_child(UI.label(L10n.t("res.new_best"), 18, UI.LIME, true, 6))
		var val := UI.label(String(r[1]), 26, UI.YELLOW if r[0] == "res.score" else UI.CYAN, true, 6)
		line.add_child(val)
		line.modulate.a = 0.0
		v.add_child(line)
		lines.append(line)
	if final_mode:
		var bests := UI.label("%s %07d   %s %s   %s %s" % [L10n.t("res.best_score"), int(Game.best.score), L10n.t("res.best_rank"), Game.best.rank if Game.best.rank != "" else "-", L10n.t("res.best_time"), UI.fmt_time(float(Game.best.time)) if float(Game.best.time) > 0.0 else "-"], 16, UI.DIM)
		v.add_child(bests)
	var gap2 := Control.new()
	gap2.custom_minimum_size = Vector2(0, 12)
	v.add_child(gap2)
	var items: Array = [["play_again", "res.play_again"], ["title", "res.to_title"]] if final_mode else [["next", "res.next"]]
	for it: Array in items:
		var b := UI.button(L10n.t(String(it[1])), 360.0, UI.MAGENTA if it[0] != "title" else UI.CYAN)
		var id: String = it[0]
		b.pressed.connect(func() -> void:
			for other: Button in buttons:
				other.disabled = true
			chosen.emit(id))
		b.modulate.a = 0.0
		b.disabled = true
		v.add_child(b)
		buttons.append(b)
	UI.chain_focus(buttons)
	# rank column
	var rv := VBoxContainer.new()
	rv.alignment = BoxContainer.ALIGNMENT_CENTER
	rv.custom_minimum_size = Vector2(220, 0)
	h.add_child(rv)
	var rl := UI.label(L10n.t("res.rank"), 24, UI.DIM, true)
	rl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rv.add_child(rl)
	var rank: String = result.get("rank", "C")
	rank_label = UI.label(rank, 190, RANK_COLORS.get(rank, Color.WHITE), true, 22)
	rank_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rank_label.custom_minimum_size = Vector2(220, 220)
	rank_label.pivot_offset = Vector2(110, 110)
	rank_label.modulate.a = 0.0
	rv.add_child(rank_label)
	if final_mode and news.has("rank"):
		var nb := UI.label(L10n.t("res.new_best"), 22, UI.LIME, true, 6)
		nb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		rv.add_child(nb)
	_animate()


func _animate() -> void:
	var tw := create_tween()
	tw.tween_interval(0.25)
	for line: Control in lines:
		tw.tween_callback(func() -> void: Sfx.ui("ui_move"))
		tw.tween_property(line, "modulate:a", 1.0, 0.12)
		tw.tween_interval(0.12)
	tw.tween_interval(0.2)
	tw.tween_callback(func() -> void:
		rank_label.scale = Vector2(3, 3)
		rank_label.rotation = -0.3
		Sfx.play("guard_break", 0.0, 0.0, &"UI"))
	tw.tween_property(rank_label, "modulate:a", 1.0, 0.08)
	tw.parallel().tween_property(rank_label, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(rank_label, "rotation", -0.08, 0.22)
	tw.tween_callback(func() -> void:
		for b: Button in buttons:
			b.disabled = false
			b.modulate.a = 1.0
		(buttons[0] as Button).grab_focus())


func _unhandled_input(event: InputEvent) -> void:
	# let impatient players skip the count-up
	if event.is_action_pressed("ui_accept") and (buttons[0] as Button).disabled:
		get_viewport().set_input_as_handled()
		for l: Control in lines:
			l.modulate.a = 1.0
