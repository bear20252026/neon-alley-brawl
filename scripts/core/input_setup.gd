extends RefCounted
## Every input binding in one table. Keys use physical keycodes (layout-proof).
## Gamepad buttons use the SDL/Xbox layout: A=0 B=1 X=2 Y=3 LB=9 RB=10 Start=6.

const BINDINGS := {
	"move_left":  {"keys": [KEY_A, KEY_LEFT],  "buttons": [JOY_BUTTON_DPAD_LEFT],  "axis": [JOY_AXIS_LEFT_X, -1.0]},
	"move_right": {"keys": [KEY_D, KEY_RIGHT], "buttons": [JOY_BUTTON_DPAD_RIGHT], "axis": [JOY_AXIS_LEFT_X, 1.0]},
	"move_up":    {"keys": [KEY_W, KEY_UP],    "buttons": [JOY_BUTTON_DPAD_UP],    "axis": [JOY_AXIS_LEFT_Y, -1.0]},
	"move_down":  {"keys": [KEY_S, KEY_DOWN],  "buttons": [JOY_BUTTON_DPAD_DOWN],  "axis": [JOY_AXIS_LEFT_Y, 1.0]},
	"light":  {"keys": [KEY_J], "buttons": [JOY_BUTTON_X], "mouse": [MOUSE_BUTTON_LEFT]},
	"heavy":  {"keys": [KEY_K], "buttons": [JOY_BUTTON_Y], "mouse": [MOUSE_BUTTON_RIGHT]},
	"jump":   {"keys": [KEY_SPACE], "buttons": [JOY_BUTTON_A]},
	"roll":   {"keys": [KEY_L, KEY_SHIFT], "buttons": [JOY_BUTTON_B], "axis_trigger": [JOY_AXIS_TRIGGER_RIGHT]},
	"grab":   {"keys": [KEY_I, KEY_E], "buttons": [JOY_BUTTON_RIGHT_SHOULDER, JOY_BUTTON_LEFT_SHOULDER]},
	"pause":  {"keys": [KEY_ESCAPE, KEY_P], "buttons": [JOY_BUTTON_START]},
	"ui_accept": {"keys": [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE, KEY_J], "buttons": [JOY_BUTTON_A]},
	"ui_cancel": {"keys": [KEY_ESCAPE, KEY_BACKSPACE], "buttons": [JOY_BUTTON_B]},
	"ui_left":  {"keys": [KEY_LEFT, KEY_A], "buttons": [JOY_BUTTON_DPAD_LEFT], "axis": [JOY_AXIS_LEFT_X, -1.0]},
	"ui_right": {"keys": [KEY_RIGHT, KEY_D], "buttons": [JOY_BUTTON_DPAD_RIGHT], "axis": [JOY_AXIS_LEFT_X, 1.0]},
	"ui_up":    {"keys": [KEY_UP, KEY_W], "buttons": [JOY_BUTTON_DPAD_UP], "axis": [JOY_AXIS_LEFT_Y, -1.0]},
	"ui_down":  {"keys": [KEY_DOWN, KEY_S], "buttons": [JOY_BUTTON_DPAD_DOWN], "axis": [JOY_AXIS_LEFT_Y, 1.0]},
}

## Short labels used by on-screen prompts: action -> [keyboard, gamepad].
const LABELS := {
	"move": ["WASD", "L-Stick"], "light": ["J", "X"], "heavy": ["K", "Y"], "jump": ["Space", "A"],
	"roll": ["L / Shift", "B"], "grab": ["I / E", "RB"], "pause": ["Esc", "Start"],
}


static func install() -> void:
	for action: String in BINDINGS:
		if InputMap.has_action(action):
			InputMap.action_erase_events(action)
		else:
			InputMap.add_action(action, 0.35)
		InputMap.action_set_deadzone(action, 0.35)
		var spec: Dictionary = BINDINGS[action]
		for key: int in spec.get("keys", []):
			var ev := InputEventKey.new()
			ev.physical_keycode = key as Key
			InputMap.action_add_event(action, ev)
		for b: int in spec.get("buttons", []):
			var jb := InputEventJoypadButton.new()
			jb.button_index = b as JoyButton
			jb.device = -1
			InputMap.action_add_event(action, jb)
		if spec.has("axis"):
			var jm := InputEventJoypadMotion.new()
			jm.axis = spec.axis[0] as JoyAxis
			jm.axis_value = spec.axis[1]
			jm.device = -1
			InputMap.action_add_event(action, jm)
		if spec.has("axis_trigger"):
			var jt := InputEventJoypadMotion.new()
			jt.axis = spec.axis_trigger[0] as JoyAxis
			jt.axis_value = 1.0
			jt.device = -1
			InputMap.action_add_event(action, jt)
		for m: int in spec.get("mouse", []):
			var mb := InputEventMouseButton.new()
			mb.button_index = m as MouseButton
			InputMap.action_add_event(action, mb)


static func label(action: String, device: String) -> String:
	var pair: Array = LABELS.get(action, ["?", "?"])
	return pair[1] if device == "gamepad" else pair[0]
