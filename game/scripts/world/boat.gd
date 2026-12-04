class_name Boat
extends Node3D
## Sailboat: [E] to board/leave, W/S throttle, A/D steer. Bounces off land.

const MAX_SPEED := 17.0
const TURN_RATE := 1.1
const SEAT := Vector3(0, 1.15, 1.6)

var interact_radius := 6.0
var speed := 0.0
var yaw := 0.0
var driver: Player = null
var model: Node3D
var sail: Node3D
var _t := 0.0
var _wake: CPUParticles3D


func _ready() -> void:
	add_to_group("interactable")
	model = ModelLib.instance("boat")
	add_child(model)
	sail = model.find_child("Sail", true, false) as Node3D
	yaw = rotation.y
	_wake = CPUParticles3D.new()
	_wake.amount = 60
	_wake.lifetime = 1.6
	_wake.local_coords = false
	_wake.emitting = false
	var sm := SphereMesh.new()
	sm.radius = 0.35
	sm.height = 0.35
	sm.radial_segments = 6
	sm.rings = 3
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.95, 0.98, 1.0)
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.material = mat
	_wake.mesh = sm
	_wake.direction = Vector3(0, 1, -1)
	_wake.spread = 35.0
	_wake.initial_velocity_min = 1.0
	_wake.initial_velocity_max = 3.0
	_wake.gravity = Vector3(0, -4, 0)
	_wake.scale_amount_min = 0.5
	_wake.scale_amount_max = 1.4
	_wake.position = Vector3(0, 0.2, -6.0)
	add_child(_wake)


func can_interact(p) -> bool:
	return driver == null or driver == p


func get_prompt() -> String:
	return "[E] Desembarcar" if driver else "[E] Embarcar no navio"


func interact(p) -> void:
	if driver == null:
		driver = p
		p.enter_boat(self)
		GameState.notify("W/S: velas  A/D: leme  E: desembarcar", Color(0.8, 0.95, 1))
	else:
		_disembark()


func _disembark() -> void:
	var terrain: Terrain = GameState.world.terrain
	var best := Vector3.INF
	# look for land around the boat
	for r in [5.0, 8.0, 11.0, 14.0]:
		for i in 16:
			var a := TAU * i / 16.0
			var p: Vector3 = global_position + Vector3(cos(a), 0, sin(a)) * r
			var h := terrain.height_at(p.x, p.z)
			if h > 0.4 and terrain.normal_at(p.x, p.z).y > 0.7:
				best = Vector3(p.x, h + 0.2, p.z)
				break
		if best != Vector3.INF:
			break
	if best == Vector3.INF:
		var side := global_transform.basis.x * 3.5
		best = global_position + side + Vector3.UP * 0.5
	var d := driver
	driver = null
	speed = 0.0
	d.exit_boat(best)


func _physics_process(delta: float) -> void:
	_t += delta
	var throttle := 0.0
	var steer := 0.0
	if driver and driver.can_act():
		throttle = Input.get_axis("move_back", "move_forward")
		steer = Input.get_axis("move_right", "move_left")
	var target_speed := throttle * MAX_SPEED if throttle >= 0.0 else throttle * MAX_SPEED * 0.3
	speed = move_toward(speed, target_speed, (4.0 if absf(target_speed) > absf(speed) else 6.0) * delta)
	yaw += steer * TURN_RATE * delta * clampf(absf(speed) / 6.0 + 0.25, 0.0, 1.0) * signf(speed + 0.01)

	var fwd := Vector3(sin(yaw), 0, cos(yaw))
	var next := global_position + fwd * speed * delta
	var terrain: Terrain = GameState.world.terrain
	var probe := next + fwd * 6.5 * signf(speed + 0.001)
	if terrain.height_at(probe.x, probe.z) > -0.9 or terrain.height_at(next.x, next.z) > -0.9:
		if absf(speed) > 3.0 and driver:
			driver.cam.add_trauma(0.4)
		speed = -speed * 0.3
		next = global_position
	# waves (matches water.gdshader)
	var wave := _waves(next.x, next.z, _t)
	next.y = wave - 0.1
	global_position = next
	var pitch := (_waves(next.x + fwd.x * 4.0, next.z + fwd.z * 4.0, _t) - _waves(next.x - fwd.x * 4.0, next.z - fwd.z * 4.0, _t)) * -0.12
	var roll := sin(_t * 1.3) * 0.04 - steer * clampf(speed / MAX_SPEED, 0.0, 1.0) * 0.12
	rotation = Vector3(pitch, yaw, roll)
	if sail:
		sail.scale.y = lerpf(sail.scale.y, 0.55 + 0.45 * clampf(absf(speed) / MAX_SPEED + 0.1, 0.0, 1.0), delta * 2.0)
	_wake.emitting = absf(speed) > 3.0
	if driver:
		driver.global_position = to_global(SEAT)
		driver.facing = yaw
		driver.visual.rotation = Vector3(pitch, yaw, roll)


func _waves(x: float, z: float, t: float) -> float:
	var h := sin(x * 0.08 + t * 1.1) * 0.5 + sin(z * 0.06 - t * 0.9) * 0.5
	h += sin((x + z) * 0.15 + t * 1.7) * 0.25
	return h * 0.35
