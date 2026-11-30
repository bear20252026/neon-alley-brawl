extends Sprite2D
## Plays named frames from an atlas built by tools/art/build_sprites.py.
## All frames share one anchor (the feet), so node origin == ground contact.

const FLASH_SHADER := preload("res://shaders/flash.gdshader")
static var _sheets := {}

var sheet: Dictionary
var anims: Dictionary = {}      # name -> {"frames": [...], "fps": 10, "loop": true}
var current := ""
var frame_name := ""
var _t := 0.0
var _idx := 0
var finished := false


static func clear_cache() -> void:
	_sheets.clear()


static func load_sheet(id: String) -> Dictionary:
	if not _sheets.has(id):
		var meta: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/game/sprites/%s.json" % id))
		meta["texture"] = load("res://assets/game/sprites/%s.png" % id)
		_sheets[id] = meta
	return _sheets[id]


func setup(id: String, animations: Dictionary) -> void:
	sheet = load_sheet(id)
	anims = animations
	texture = sheet.texture
	centered = false
	region_enabled = true
	offset = -Vector2(sheet.anchor[0], sheet.anchor[1])
	var mat := ShaderMaterial.new()
	mat.shader = FLASH_SHADER
	material = mat


func has_frame(n: String) -> bool:
	return sheet.frames.has(n)


func show_frame(n: String) -> void:
	if not sheet.frames.has(n):
		return
	frame_name = n
	var k: int = sheet.frames[n]
	var cw: int = sheet.cell[0]
	var ch: int = sheet.cell[1]
	var cols: int = sheet.cols
	region_rect = Rect2((k % cols) * cw, (k / cols) * ch, cw, ch)


func play(anim: String, restart: bool = false) -> void:
	if anim == current and not restart:
		return
	current = anim
	_t = 0.0
	_idx = 0
	finished = false
	if anims.has(anim):
		show_frame(anims[anim].frames[0])
	else:
		show_frame(anim)  # a bare frame name works as a 1-frame animation


func tick(delta: float) -> void:
	if not anims.has(current):
		return
	var a: Dictionary = anims[current]
	var frames: Array = a.frames
	if frames.size() <= 1:
		return
	_t += delta * float(a.get("fps", 10))
	while _t >= 1.0:
		_t -= 1.0
		_idx += 1
		if _idx >= frames.size():
			if a.get("loop", true):
				_idx = 0
			else:
				_idx = frames.size() - 1
				finished = true
	show_frame(frames[_idx])


func set_flash(v: float, c: Color = Color.WHITE) -> void:
	var m := material as ShaderMaterial
	m.set_shader_parameter("flash", v)
	m.set_shader_parameter("flash_color", c)


func set_silhouette(v: float) -> void:
	(material as ShaderMaterial).set_shader_parameter("silhouette", v)
