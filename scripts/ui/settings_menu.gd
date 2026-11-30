extends Control
## Settings: volumes, effects quality, screen shake and language. Values are
## saved immediately through Game.set_setting (ConfigFile in user://).

signal closed

const UI = preload("res://scripts/ui/ui_kit.gd")
const L10n = preload("res://scripts/localization/l10n.gd")

const ROWS := [
	["master", "settings.master", "volume"],
	["music", "settings.music", "volume"],
	["sfx", "settings.sfx", "volume"],
	["fx_quality", "settings.fx", "choice", ["high", "low"]],
	["shake", "settings.shake", "bool"],
	["language", "settings.language", "choice", ["auto", "en", "zh-CN"]],
]

var rows: Array = []
var title: Label
var back: Button
var hint: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(UI.dim_backdrop(0.78))
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var p := UI.panel(UI.CYAN)
	center.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	title = UI.label("", 52, UI.CYAN, true, 12)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(title)
	for r: Array in ROWS:
		var b := UI.button("", 620.0, UI.CYAN)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.add_theme_font_size_override("font_size", 22)
		var val := UI.label("", 22, UI.YELLOW, true)
		val.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
		val.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		val.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		val.offset_left = -300
		val.offset_right = -26
		val.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(val)
		b.set_meta("row", r)
		b.set_meta("value_label", val)
		b.pressed.connect(func() -> void: _change(b, 1))
		b.gui_input.connect(func(e: InputEvent) -> void:
			if e.is_action_pressed("ui_left"):
				_change(b, -1)
				b.accept_event()
			elif e.is_action_pressed("ui_right"):
				_change(b, 1)
				b.accept_event())
		v.add_child(b)
		rows.append(b)
	hint = UI.label("", 16, UI.DIM)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(hint)
	back = UI.button("", 620.0, UI.MAGENTA)
	back.pressed.connect(_close)
	v.add_child(back)
	var all := rows.duplicate()
	all.append(back)
	UI.chain_focus(all)
	refresh()
	(rows[0] as Button).grab_focus.call_deferred()


func _value_text(r: Array) -> String:
	var v: Variant = Game.settings[r[0]]
	match String(r[2]):
		"volume":
			var n := int(roundf(float(v) * 10.0))
			return "◀  %d%%  ▶" % (n * 10)
		"bool":
			return "◀ " + L10n.t("settings.on" if v else "settings.off") + " ▶"
		"choice":
			if r[0] == "fx_quality":
				return "◀ " + L10n.t("settings.fx_" + String(v)) + " ▶"
			if r[0] == "language":
				var names := {"auto": L10n.t("settings.lang_auto"), "en": "ENGLISH", "zh-CN": "简体中文"}
				return "◀ " + String(names.get(v, v)) + " ▶"
	return str(v)


func _change(b: Button, dir: int) -> void:
	var r: Array = b.get_meta("row")
	var key: String = r[0]
	match String(r[2]):
		"volume":
			var n := int(roundf(float(Game.settings[key]) * 10.0)) + dir
			if n > 10:
				n = 0
			elif n < 0:
				n = 10
			Game.set_setting(key, n / 10.0)
		"bool":
			Game.set_setting(key, not bool(Game.settings[key]))
		"choice":
			var opts: Array = r[3]
			var i := opts.find(Game.settings[key])
			Game.set_setting(key, opts[(i + dir + opts.size()) % opts.size()])
	Sfx.ui("ui_move")
	refresh()


func refresh() -> void:
	title.text = L10n.t("settings.title")
	for b: Button in rows:
		var r: Array = b.get_meta("row")
		b.text = L10n.t(String(r[1]))
		(b.get_meta("value_label") as Label).text = _value_text(r)
	back.text = L10n.t("settings.back")
	hint.text = L10n.t("settings.hint")


func _close() -> void:
	closed.emit()
	queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		Sfx.ui("ui_back")
		_close()
