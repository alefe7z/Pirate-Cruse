class_name CameraRig
extends Node3D
## Third person orbit camera: mouse/stick orbit, collision via SpringArm3D,
## smooth follow, lock-on framing, FOV kick and trauma-based shake.

var target: Node3D
var yaw := 0.0
var pitch := -0.28
var distance := 5.5
var target_distance := 5.5
var height := 1.6
var mouse_sensitivity := 0.0025
var stick_sensitivity := 2.6
var lock_target: Node3D = null
var base_fov := 70.0
var fov_boost := 0.0
var trauma := 0.0

var pitch_node: Node3D
var arm: SpringArm3D
var camera: Camera3D
var _noise := FastNoiseLite.new()
var _t := 0.0
var _idle_look := 0.0   # time since the player last moved the camera


func _ready() -> void:
	top_level = true
	# we interpolate manually in _process
	physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	pitch_node = Node3D.new()
	add_child(pitch_node)
	arm = SpringArm3D.new()
	arm.collision_mask = 1
	arm.margin = 0.3
	var sphere := SphereShape3D.new()
	sphere.radius = 0.25
	arm.shape = sphere
	pitch_node.add_child(arm)
	camera = Camera3D.new()
	camera.fov = base_fov
	camera.far = 1500.0
	camera.near = 0.08
	arm.add_child(camera)
	camera.make_current()
	_noise.frequency = 2.0


func _unhandled_input(event: InputEvent) -> void:
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if event is InputEventMouseMotion:
		var m := event as InputEventMouseMotion
		yaw -= m.relative.x * mouse_sensitivity
		pitch = clampf(pitch - m.relative.y * mouse_sensitivity, -1.25, 0.6)
		_idle_look = 0.0
	elif event is InputEventMouseButton and event.pressed:
		var b := event as InputEventMouseButton
		if b.button_index == MOUSE_BUTTON_WHEEL_UP:
			target_distance = maxf(2.5, target_distance - 0.6)
		elif b.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			target_distance = minf(14.0, target_distance + 0.6)


func add_trauma(amount: float) -> void:
	trauma = minf(1.0, trauma + amount)


func forward_yaw_basis() -> Basis:
	return Basis(Vector3.UP, yaw)


func _process(delta: float) -> void:
	if target == null:
		return
	_t += delta
	var stick := Vector2(Input.get_joy_axis(0, JOY_AXIS_RIGHT_X), Input.get_joy_axis(0, JOY_AXIS_RIGHT_Y))
	_idle_look += delta
	if stick.length() > 0.15:
		_idle_look = 0.0
		yaw -= stick.x * stick_sensitivity * delta
		pitch = clampf(pitch - stick.y * stick_sensitivity * 0.7 * delta, -1.25, 0.6)

	var tpos := target.get_global_transform_interpolated().origin + Vector3.UP * height
	if is_instance_valid(lock_target):
		var to := lock_target.global_position - tpos
		var want_yaw := atan2(-to.x, -to.z)
		yaw = lerp_angle(yaw, want_yaw, 1.0 - exp(-6.0 * delta))
		pitch = lerpf(pitch, -0.32, 1.0 - exp(-3.0 * delta))
	global_position = global_position.lerp(tpos, 1.0 - exp(-14.0 * delta)) if global_position.distance_to(tpos) < 20.0 else tpos
	distance = lerpf(distance, target_distance, 1.0 - exp(-6.0 * delta))
	# when a slope or wall blocks the view, rise up and look down at the player
	if _idle_look > 0.6 and arm.get_hit_length() < distance * 0.55:
		pitch = lerpf(pitch, -0.85, 1.0 - exp(-2.5 * delta))
	arm.spring_length = distance

	trauma = maxf(0.0, trauma - delta * 1.6)
	var shake := trauma * trauma
	rotation = Vector3(0, yaw, 0)
	pitch_node.rotation = Vector3(pitch + _noise.get_noise_2d(_t * 40.0, 0) * 0.06 * shake,
		_noise.get_noise_2d(0, _t * 40.0) * 0.06 * shake, _noise.get_noise_2d(_t * 40.0, 50) * 0.05 * shake)
	camera.fov = lerpf(camera.fov, base_fov + fov_boost, 1.0 - exp(-5.0 * delta))
