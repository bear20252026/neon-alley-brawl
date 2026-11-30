extends Control
## Controls reference. With tutorial=true it doubles as the first-play guide
## shown before Stage 1 (title "HOW TO BRAWL", confirm to start).

signal closed

const UI = preload("res://scripts/ui/ui_kit.gd")
const L10n = preload("res://scripts/localization/l10n.gd")
const InputSetup = preload("res://scripts/core/input_setup.gd")
const SpriteAnim = preload("res://scripts/world/sprite_anim.gd")

## [action, text key, nova frame used as the icon]
const ROWS := [
	["move", "controls.move", "walk2"],
	["light", "controls.light", "jab"],
	["heavy", "controls.heavy", "sidekick"],
	["jump", "controls.jump", "jumpkick"],
	["roll", "controls.roll", "roll"],
	["grab", "controls.grab", "grab"],
	["pause", "controls.pause", "idle1"],
]

var tutorial := false
var ok: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(UI.dim_backdrop(0.8))
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var p := UI.panel(UI.YELLOW if tutorial else UI.CYAN)
	center.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	p.add_child(v)
	var t := UI.label(L10n.t("tut.title" if tutorial else "controls.title"), 46, UI.YELLOW if tutorial else UI.CYAN, true, 12)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var grid := GridContainer.new()
	grid.columns = 4
	grid.add_theme_constant_override("h_separation", 22)
	grid.add_theme_constant_override("v_separation", 2)
	v.add_child(grid)
	grid.add_child(Control.new())
	grid.add_child(Control.new())
	grid.add_child(_head(L10n.t("controls.keyboard")))
	grid.add_child(_head(L10n.t("controls.gamepad")))
	var sheet := SpriteAnim.load_sheet("nova")
	for r: Array in ROWS:
		grid.add_child(_icon(sheet, String(r[2])))
		grid.add_child(UI.label(L10n.t(String(r[1])), 20, UI.TEXT))
		var mouse := ""
		if r[0] == "light":
			mouse = " / " + ("鼠标左键" if L10n.is_zh() else "LMB")
		elif r[0] == "heavy":
			mouse = " / " + ("鼠标右键" if L10n.is_zh() else "RMB")
		grid.add_child(_key(InputSetup.label(String(r[0]), "keyboard") + mouse))
		grid.add_child(_key(InputSetup.label(String(r[0]), "gamepad")))
	var sep := ColorRect.new()
	sep.color = Color(UI.MAGENTA, 0.6)
	sep.custom_minimum_size = Vector2(0, 2)
	v.add_child(sep)
	for k in ["controls.tip1", "controls.tip2", "controls.tip3"]:
		var l := UI.label("• " + L10n.t(k), 17, UI.DIM)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(760, 0)
		v.add_child(l)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(0, 6)
	v.add_child(gap)
	var dev := "gamepad" if Game.last_device == "gamepad" else "keyboard"
	var confirm_key := "A" if dev == "gamepad" else "Enter"
	ok = UI.button(L10n.t("tut.start", {"key": confirm_key}) if tutorial else L10n.t("settings.back"), 360.0, UI.MAGENTA)
	ok.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	ok.pressed.connect(_close)
	v.add_child(ok)
	ok.grab_focus.call_deferred()


func _head(text: String) -> Label:
	return UI.label(text, 16, UI.MAGENTA, true)


func _key(text: String) -> Label:
	var l := UI.label(text, 19, UI.YELLOW, true)
	return l


var _sheet_image: Image


func _icon(sheet: Dictionary, frame: String) -> TextureRect:
	var at := AtlasTexture.new()
	at.atlas = sheet.texture
	var k: int = sheet.frames.get(frame, 0)
	var cw: int = sheet.cell[0]
	var ch: int = sheet.cell[1]
	var cols: int = sheet.cols
	var region := Rect2i((k % cols) * cw, (k / cols) * ch, cw, ch)
	# trim the empty cell padding so the pose fills the icon
	if _sheet_image == null:
		_sheet_image = (sheet.texture as Texture2D).get_image()
	if _sheet_image:
		var used := _sheet_image.get_region(region).get_used_rect()
		if used.size.x > 4 and used.size.y > 4:
			region = Rect2i(region.position + used.position, used.size)
	at.region = Rect2(region)
	var tr := TextureRect.new()
	tr.texture = at
	tr.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.custom_minimum_size = Vector2(48, 50)
	return tr


func _close() -> void:
	closed.emit()
	queue_free()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		Sfx.ui("ui_back")
		_close()
