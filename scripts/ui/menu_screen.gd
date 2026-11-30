extends Control
## Generic modal menu: title, optional subtitle and a vertical list of buttons.
## Used for Pause and Game Over. Emits chosen(id).

signal chosen(id: String)

const UI = preload("res://scripts/ui/ui_kit.gd")
const L10n = preload("res://scripts/localization/l10n.gd")

var title_key := ""
var sub_key := ""
var items: Array = []        # [[id, text_key, accent]]
var accent := UI.MAGENTA
var buttons: Array = []
var cancel_id := ""


func setup(title_key_: String, sub_key_: String, items_: Array, accent_: Color, cancel: String = "") -> void:
	title_key = title_key_
	sub_key = sub_key_
	items = items_
	accent = accent_
	cancel_id = cancel


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(UI.dim_backdrop(0.7))
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var p := UI.panel(accent)
	center.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	p.add_child(v)
	var t := UI.label(L10n.t(title_key), 58, accent, true, 12)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	if sub_key != "":
		var s := UI.label(L10n.t(sub_key), 20, UI.DIM)
		s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(s)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 8)
	v.add_child(gap)
	for it: Array in items:
		var b := UI.button(L10n.t(String(it[1])), 400.0, it[2] if it.size() > 2 else accent)
		var id: String = it[0]
		b.pressed.connect(func() -> void:
			if not b.disabled:
				chosen.emit(id))
		v.add_child(b)
		buttons.append(b)
	UI.chain_focus(buttons)
	p.pivot_offset = Vector2(260, 200)
	p.scale = Vector2(0.9, 0.9)
	p.modulate.a = 0.0
	var tw := create_tween()
	tw.tween_property(p, "modulate:a", 1.0, 0.12)
	tw.parallel().tween_property(p, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	(buttons[0] as Button).grab_focus.call_deferred()


func _unhandled_input(event: InputEvent) -> void:
	if cancel_id != "" and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause")):
		get_viewport().set_input_as_handled()
		Sfx.ui("ui_back")
		chosen.emit(cancel_id)
