extends Control
## Landscape touch controls: floating stick on the left half, action buttons on
## the right. Presses map onto the same InputMap actions as keyboard/gamepad.

const L10n = preload("res://scripts/localization/l10n.gd")
const UI = preload("res://scripts/ui/ui_kit.gd")
const DISPLAY := preload("res://assets/template/fonts/display/display_heading.tres")

## action -> [offset from bottom-right corner, radius, colour]
const BUTTONS := {
	"light": [Vector2(-160, -130), 64.0, Color("#35f0ff")],
	"heavy": [Vector2(-300, -84), 54.0, Color("#ff3fa4")],
	"jump": [Vector2(-70, -250), 52.0, Color("#8cff5a")],
	"roll": [Vector2(-290, -222), 48.0, Color("#ffd23b")],
	"grab": [Vector2(-180, -312), 46.0, Color("#c49bff")],
}

var stick_touch := -1
var stick_origin := Vector2.ZERO
var stick_pos := Vector2.ZERO
var button_touch := {}   # touch index -> action
var pressed_actions := {}
var active := false
var pause_rect := Rect2()
signal pause_pressed


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = Game.is_touch_device()
	Game.device_changed.connect(func(d: String) -> void:
		if d == "touch":
			visible = true
		elif d == "gamepad":
			visible = false
			_release_all())


func _button_center(action: String) -> Vector2:
	var spec: Array = BUTTONS[action]
	return size + (spec[0] as Vector2)


func _input(event: InputEvent) -> void:
	if not visible or not active:
		return
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			if pause_rect.has_point(t.position):
				pause_pressed.emit()
				get_viewport().set_input_as_handled()
				return
			var hit := _button_at(t.position)
			if hit != "":
				button_touch[t.index] = hit
				_press(hit)
			elif t.position.x < size.x * 0.5 and stick_touch == -1:
				stick_touch = t.index
				stick_origin = t.position
				stick_pos = t.position
				_apply_stick()
		else:
			if button_touch.has(t.index):
				_release(button_touch[t.index])
				button_touch.erase(t.index)
			if t.index == stick_touch:
				stick_touch = -1
				_apply_stick()
		queue_redraw()
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if d.index == stick_touch:
			stick_pos = d.position
			var off := stick_pos - stick_origin
			if off.length() > 90.0:
				stick_origin = stick_pos - off.normalized() * 90.0
			_apply_stick()
			queue_redraw()


func _button_at(p: Vector2) -> String:
	var best := ""
	var best_d := 1e9
	for a: String in BUTTONS:
		var d := p.distance_to(_button_center(a))
		if d < float(BUTTONS[a][1]) * 1.25 and d < best_d:
			best_d = d
			best = a
	return best


func _press(a: String) -> void:
	pressed_actions[a] = true
	Input.action_press(a)


func _release(a: String) -> void:
	pressed_actions.erase(a)
	Input.action_release(a)


func _apply_stick() -> void:
	var v := Vector2.ZERO
	if stick_touch != -1:
		v = (stick_pos - stick_origin) / 70.0
		if v.length() > 1.0:
			v = v.normalized()
		if v.length() < 0.2:
			v = Vector2.ZERO
	_axis("move_right", maxf(v.x, 0.0))
	_axis("move_left", maxf(-v.x, 0.0))
	_axis("move_down", maxf(v.y, 0.0))
	_axis("move_up", maxf(-v.y, 0.0))


func _axis(a: String, s: float) -> void:
	if s > 0.0:
		Input.action_press(a, s)
	else:
		Input.action_release(a)


func _release_all() -> void:
	for a: String in pressed_actions.keys():
		Input.action_release(a)
	pressed_actions.clear()
	button_touch.clear()
	stick_touch = -1
	_apply_stick()


func set_active(v: bool) -> void:
	active = v
	if not v:
		_release_all()
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		queue_redraw()


func _draw() -> void:
	if not active:
		return
	pause_rect = Rect2(Vector2(size.x - 92, 16), Vector2(72, 56))
	draw_rect(pause_rect, Color(0.08, 0.03, 0.16, 0.6))
	draw_rect(pause_rect, Color(1, 1, 1, 0.5), false, 2.0)
	draw_rect(Rect2(pause_rect.position + Vector2(24, 14), Vector2(8, 28)), Color(1, 1, 1, 0.85))
	draw_rect(Rect2(pause_rect.position + Vector2(40, 14), Vector2(8, 28)), Color(1, 1, 1, 0.85))
	# stick
	var base := stick_origin if stick_touch != -1 else Vector2(170, size.y - 150)
	draw_circle(base, 84.0, Color(0.08, 0.03, 0.16, 0.45))
	draw_arc(base, 84.0, 0, TAU, 48, Color(0.2, 0.95, 1.0, 0.55), 3.0)
	var knob := base
	if stick_touch != -1:
		var off := stick_pos - stick_origin
		knob = base + (off.normalized() * minf(off.length(), 70.0) if off.length() > 0.0 else Vector2.ZERO)
	draw_circle(knob, 38.0, Color(0.2, 0.95, 1.0, 0.45))
	# buttons
	for a: String in BUTTONS:
		var c := _button_center(a)
		var r: float = BUTTONS[a][1]
		var col: Color = BUTTONS[a][2]
		var on := pressed_actions.has(a)
		draw_circle(c, r, Color(col, 0.55 if on else 0.22))
		draw_arc(c, r, 0, TAU, 40, Color(col, 0.95), 3.0)
		var txt := L10n.t("touch." + a)
		var fs := 26 if r > 45.0 else 20
		var w := DISPLAY.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string_outline(DISPLAY, c + Vector2(-w / 2.0, fs * 0.36), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 6, Color(0, 0, 0, 0.7))
		draw_string(DISPLAY, c + Vector2(-w / 2.0, fs * 0.36), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
