class_name Pickup
extends Node3D
## Coins / potions that pop out of enemies and chests and fly to the player.

var kind := "coin"
var amount := 1
var vel := Vector3.ZERO
var _t := 0.0
var _grounded := false


func _ready() -> void:
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	var m := ModelLib.instance("coin" if kind == "coin" else "potion")
	m.scale = Vector3.ONE * (0.55 if kind == "coin" else 0.9)
	add_child(m)


func _process(delta: float) -> void:
	_t += delta
	rotation.y += delta * 3.0
	var p: Node3D = GameState.player
	if p and _t > 0.4 and p.state != "dead" and p.state != "boat":
		var to := (p.global_position + Vector3.UP * 0.9) - global_position
		var d := to.length()
		if d < 1.0:
			_collect()
			return
		if d < 5.0:
			global_position += to.normalized() * delta * (8.0 + (5.0 - d) * 4.0)
			return
	if not _grounded:
		vel.y -= 20.0 * delta
		global_position += vel * delta
		var gh: float = maxf(GameState.world.terrain.height_at(global_position.x, global_position.z), -0.2)
		if global_position.y < gh + 0.3:
			global_position.y = gh + 0.3
			vel = Vector3.ZERO
			_grounded = true
	else:
		position.y += sin(_t * 3.0) * 0.004
	if _t > 60.0:
		queue_free()


func _collect() -> void:
	if kind == "coin":
		GameState.add_gold(amount)
		GameState.world.spawn_number(global_position + Vector3.UP * 0.5, "+%d" % amount, Color(1, 0.85, 0.25))
	else:
		GameState.add_item("potion")
	queue_free()
