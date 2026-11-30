extends Camera2D
## Beat 'em up camera: follows the player with a little lead, never scrolls
## back, locks onto fight zones, and adds trauma shake + zoom punches.

var stage_len := 1280.0
var view_h := 360.0
var base_zoom := 2.0
var center_x := 320.0
var min_x := 0.0          # camera never goes back past here (left edge of view)
var locked := false
var lock_x := 0.0
var trauma := 0.0
var zoom_kick := 0.0
var _t := 0.0


func _ready() -> void:
	anchor_mode = Camera2D.ANCHOR_MODE_DRAG_CENTER
	position_smoothing_enabled = false
	get_viewport().size_changed.connect(_fit)
	_fit()


func _fit() -> void:
	var vp := get_viewport_rect().size
	base_zoom = maxf(float(Game.T("world.min_zoom", 2.0)) * 0.5, vp.y / view_h)
	# narrow / portrait-ish windows: zoom out so a fight zone stays readable
	# (the extra height shows as dark letterbox above and below the street)
	base_zoom = minf(base_zoom, vp.x / float(Game.T("world.min_view_width", 560.0)))
	# never show beyond the stage width
	base_zoom = maxf(base_zoom, vp.x / stage_len)


func view_w() -> float:
	return get_viewport_rect().size.x / base_zoom


func view_rect() -> Rect2:
	var w := view_w()
	return Rect2(center_x - w / 2.0, 0.0, w, view_h)


func snap_to(x: float) -> void:
	center_x = _clamp_center(x)
	min_x = center_x - view_w() / 2.0


func _clamp_center(x: float) -> float:
	var w := view_w()
	return clampf(x, w / 2.0, maxf(w / 2.0, stage_len - w / 2.0))


func add_trauma(v: float) -> void:
	if not bool(Game.settings.get("shake", true)):
		v *= 0.25
	trauma = clampf(trauma + v, 0.0, 1.0)


func kick_zoom(v: float) -> void:
	zoom_kick = maxf(zoom_kick, v)


func update_camera(delta: float, player_x: float, facing: int) -> void:
	_t += delta
	var w := view_w()
	if locked:
		var target := _clamp_center(lock_x)
		center_x = lerpf(center_x, target, 1.0 - exp(-float(Game.T("camera.lock_lerp", 3.5)) * delta))
	else:
		var target := _clamp_center(player_x + facing * float(Game.T("camera.lead", 40.0)))
		target = maxf(target, min_x + w / 2.0)
		var k := 1.0 - exp(-float(Game.T("camera.follow_lerp", 5.0)) * delta)
		center_x = lerpf(center_x, target, k)
	min_x = maxf(min_x, center_x - w / 2.0)
	trauma = maxf(0.0, trauma - float(Game.T("camera.shake_decay", 2.2)) * delta)
	zoom_kick = move_toward(zoom_kick, 0.0, delta * 0.5)
	var s := trauma * trauma
	var mo := float(Game.T("camera.shake_max_offset", 9.0))
	var off := Vector2(sin(_t * 71.0) + sin(_t * 23.0) * 0.5, cos(_t * 61.0) + cos(_t * 17.0) * 0.5) * mo * s * 0.66
	zoom = Vector2.ONE * base_zoom * (1.0 + zoom_kick)
	position = Vector2(roundf((center_x + off.x) * base_zoom) / base_zoom, view_h / 2.0 + off.y)
	rotation = sin(_t * 37.0) * 0.012 * s
