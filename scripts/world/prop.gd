extends Node2D
## Ground props. crate: breakable or liftable; sign: a weapon; trashcan/tires:
## breakable containers; noodle/can: healing pickups collected by walking over.

const TEX := {
	"crate": "props_crate", "sign": "props_sign", "trashcan": "props_trashcan", "tires": "props_tires",
	"noodle": "props_noodle", "can": "props_can", "crate_broken": "props_crate_broken",
}
const HP := {"crate": 1, "trashcan": 2, "tires": 2, "sign": 999}

var stage: Node
var kind := "crate"
var pos := Vector2.ZERO
var z := 0.0
var vz := 0.0
var hp := 1
var drop := ""
var sprite: Sprite2D
var bob_t := 0.0
var shake_t := 0.0
var life := -1.0


func setup(kind_: String, at: Vector2, drop_: String = "") -> void:
	kind = kind_
	pos = at
	drop = drop_
	hp = int(HP.get(kind, 1))
	sprite = Sprite2D.new()
	sprite.texture = load("res://assets/game/sprites/%s.png" % TEX[kind])
	sprite.centered = false
	sprite.offset = Vector2(-sprite.texture.get_width() / 2.0, -sprite.texture.get_height())
	if kind == "sign":
		# lying on the ground, tilted
		sprite.rotation = deg_to_rad(-72)
		sprite.offset = Vector2(-sprite.texture.get_width() / 2.0, -sprite.texture.get_height() + 6)
	add_child(sprite)
	if is_pickup():
		life = 14.0


func is_pickup() -> bool:
	return kind == "noodle" or kind == "can"


func liftable() -> bool:
	return kind == "crate" or kind == "sign"


func breakable() -> bool:
	return kind in ["crate", "trashcan", "tires"]


func _physics_process(delta: float) -> void:
	if stage == null or stage.get("paused_world"):
		return
	if vz != 0.0 or z > 0.0:
		z += vz * delta
		vz -= 900.0 * delta
		if z <= 0.0:
			z = 0.0
			vz = 0.0 if absf(vz) < 80.0 else absf(vz) * 0.3
	if is_pickup():
		bob_t += delta
		sprite.position.y = -absf(sin(bob_t * 4.0)) * 3.0
		life -= delta
		if life < 3.0:
			visible = int(life * 8.0) % 2 == 0
		if life <= 0.0:
			queue_free()
	if shake_t > 0.0:
		shake_t -= delta
		sprite.position.x = sin(shake_t * 90.0) * 2.0
	position = Vector2(roundf(pos.x), roundf(pos.y - z))
	z_index = int(pos.y)
	queue_redraw()


func _draw() -> void:
	var w := 12.0 if is_pickup() else 16.0
	draw_set_transform(Vector2(0, z), 0.0, Vector2(1.0, 0.3))
	draw_circle(Vector2.ZERO, w, Color(0.02, 0.0, 0.06, 0.45))
	draw_set_transform(Vector2.ZERO)


## Returns true if the prop broke.
func take_hit() -> bool:
	hp -= 1
	shake_t = 0.2
	if hp <= 0:
		return true
	return false
