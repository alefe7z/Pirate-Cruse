class_name Player
extends CharacterBody3D
## Player controller: movement, sprint, jump, dodge roll, swim, combo combat,
## spin attack, lock-on and interaction.

const WALK_SPEED := 6.5
const SPRINT_SPEED := 10.0
const SWIM_SPEED := 3.8
const JUMP_VELOCITY := 8.0
const GRAVITY := 24.0
const WATER_LEVEL := 0.0
const SWIM_DEPTH := -1.15

const ATTACKS := {
	"slash1": {"len": 0.42, "hit": 0.17, "range": 2.6, "arc": 75.0, "mult": 1.0, "stamina": 8.0, "lunge": 5.0, "knock": 4.0},
	"slash2": {"len": 0.42, "hit": 0.17, "range": 2.6, "arc": 75.0, "mult": 1.1, "stamina": 8.0, "lunge": 5.0, "knock": 4.0},
	"slash3": {"len": 0.62, "hit": 0.32, "range": 3.0, "arc": 50.0, "mult": 1.8, "stamina": 12.0, "lunge": 8.0, "knock": 9.0},
	"spin": {"len": 0.8, "hit": 0.4, "range": 3.4, "arc": 180.0, "mult": 2.2, "stamina": 30.0, "lunge": 2.0, "knock": 11.0},
}
const COMBO := ["slash1", "slash2", "slash3"]

var state := "move"     # move, attack, dodge, hit, dead, boat
var visual: Node3D
var pivot: Node3D
var model: Node3D
var rig: AnimRig
var cam: CameraRig
var facing := 0.0       # yaw of the visual (model faces +Z)
var spawn_point := Vector3.ZERO

var _coyote := 0.0
var _jump_buffer := 0.0
var _state_t := 0.0
var _attack := ""
var _attack_hit_done := false
var _combo_index := 0
var _combo_timer := 0.0
var _queued_attack := ""
var _dodge_dir := Vector3.ZERO
var _invuln := 0.0
var _stamina_delay := 0.0
var _swimming := false
var _flash_t := 0.0
var _knockback := Vector3.ZERO
var lock_target: Node3D = null
var lock_marker: Label3D
var boat: Node3D = null
var interact_target: Node = null


func _ready() -> void:
	add_to_group("player")
	GameState.player = self
	collision_layer = 2
	collision_mask = 1 | 16
	floor_snap_length = 0.6
	floor_max_angle = deg_to_rad(50)

	var shape := CapsuleShape3D.new()
	shape.radius = 0.4
	shape.height = 1.8
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position.y = 0.9
	add_child(cs)

	visual = Node3D.new()
	visual.name = "Visual"
	add_child(visual)
	pivot = Node3D.new()
	pivot.position.y = 0.9
	visual.add_child(pivot)
	model = ModelLib.instance("pirate")
	model.position.y = -0.9
	pivot.add_child(model)
	rig = AnimRig.new(model)

	cam = CameraRig.new()
	cam.target = self
	add_child(cam)
	cam.global_position = global_position

	lock_marker = Label3D.new()
	lock_marker.text = "◆"
	lock_marker.modulate = Color(1, 0.3, 0.25)
	lock_marker.outline_modulate = Color(0, 0, 0)
	lock_marker.font_size = 64
	lock_marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lock_marker.no_depth_test = true
	lock_marker.top_level = true
	lock_marker.visible = false
	add_child(lock_marker)

	GameState.hp = GameState.max_hp()
	GameState.stamina = GameState.max_stamina()


func teleport(p: Vector3) -> void:
	if GameState.world and GameState.world.terrain:
		p.y = maxf(p.y, GameState.world.terrain.height_at(p.x, p.z) + 0.3)
	global_position = p
	velocity = Vector3.ZERO
	reset_physics_interpolation()
	if cam:
		cam.global_position = p + Vector3.UP * cam.height


func is_invulnerable() -> bool:
	return _invuln > 0.0 or state == "dead" or state == "boat"


func can_act() -> bool:
	return not get_tree().paused


# ------------------------------------------------------------------ main loop
func _physics_process(delta: float) -> void:
	_state_t += delta
	_invuln = maxf(0.0, _invuln - delta)
	_combo_timer = maxf(0.0, _combo_timer - delta)
	_update_flash(delta)

	if state == "boat":
		# the boat drives our transform (see boat.gd)
		if can_act() and Input.is_action_just_pressed("interact") and boat:
			boat.interact(self)
		rig.update(delta, 0.0, "row")
		pivot.position.y = 0.9 + rig.bob
		_update_interact()
		return

	var input := Vector2.ZERO
	if can_act():
		input = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var move_dir := cam.forward_yaw_basis() * Vector3(input.x, 0, input.y)
	if move_dir.length() > 1.0:
		move_dir = move_dir.normalized()

	var ground_h: float = GameState.world.terrain.height_at(global_position.x, global_position.z) if GameState.world else -100.0
	_swimming = global_position.y < SWIM_DEPTH + 0.05 and ground_h < SWIM_DEPTH - 0.3 and state != "dead"

	_handle_actions(move_dir)
	_update_lock()

	var hvel := Vector3(velocity.x, 0, velocity.z)
	var sprinting := false
	match state:
		"move":
			var speed := WALK_SPEED
			if _swimming:
				speed = SWIM_SPEED
			elif Input.is_action_pressed("sprint") and move_dir.length() > 0.1 and GameState.stamina > 1.0 and can_act():
				speed = SPRINT_SPEED
				sprinting = true
				_use_stamina(22.0 * delta)
			var accel := 45.0 if is_on_floor() or _swimming else 12.0
			hvel = hvel.move_toward(move_dir * speed, accel * delta)
			if lock_target and is_instance_valid(lock_target):
				var to := lock_target.global_position - global_position
				_face(atan2(to.x, to.z), delta, 16.0)
			elif move_dir.length() > 0.1:
				_face(atan2(move_dir.x, move_dir.z), delta, 12.0)
		"attack":
			var a: Dictionary = ATTACKS[_attack]
			var lunge := 0.0
			if _state_t > float(a.hit) * 0.6 and _state_t < float(a.hit) + 0.08:
				lunge = float(a.lunge)
			var fwd := Vector3(sin(facing), 0, cos(facing))
			hvel = hvel.move_toward(fwd * lunge, 60.0 * delta)
			if _state_t < float(a.hit) * 0.7:
				if lock_target and is_instance_valid(lock_target):
					var to := lock_target.global_position - global_position
					_face(atan2(to.x, to.z), delta, 25.0)
				elif move_dir.length() > 0.1:
					_face(atan2(move_dir.x, move_dir.z), delta, 20.0)
			if not _attack_hit_done and _state_t >= float(a.hit):
				_attack_hit_done = true
				_do_hit(a)
			if _queued_attack != "" and _state_t >= float(a.len) * 0.6:
				_start_attack(_queued_attack)
			elif _state_t >= float(a.len):
				state = "move"
				rig.stop_action()
		"dodge":
			var t := _state_t / 0.5
			hvel = _dodge_dir * lerpf(13.0, 3.0, t)
			pivot.rotation.x = lerpf(0.0, TAU, clampf(t * 1.1, 0.0, 1.0))
			if _state_t >= 0.5:
				state = "move"
				pivot.rotation.x = 0.0
		"hit":
			hvel = hvel.move_toward(Vector3.ZERO, 30.0 * delta)
			if _state_t >= 0.35:
				state = "move"
		"dead":
			hvel = hvel.move_toward(Vector3.ZERO, 20.0 * delta)

	hvel += _knockback
	_knockback = _knockback.move_toward(Vector3.ZERO, 40.0 * delta)
	velocity.x = hvel.x
	velocity.z = hvel.z

	# vertical
	if _swimming:
		velocity.y = lerpf(velocity.y, (SWIM_DEPTH - global_position.y) * 4.0, 1.0 - exp(-6.0 * delta))
		_coyote = 0.0
	else:
		if is_on_floor():
			_coyote = 0.12
		else:
			_coyote -= delta
			velocity.y -= GRAVITY * delta
		if _jump_buffer > 0.0 and _coyote > 0.0 and state == "move":
			velocity.y = JUMP_VELOCITY
			_coyote = 0.0
			_jump_buffer = 0.0
	_jump_buffer -= delta

	move_and_slide()

	if global_position.y < -60.0:
		teleport(spawn_point)

	# stamina regen
	_stamina_delay -= delta
	if _stamina_delay <= 0.0 and GameState.stamina < GameState.max_stamina():
		GameState.stamina = minf(GameState.max_stamina(), GameState.stamina + 32.0 * delta)
		GameState.stats_changed.emit()

	# visuals
	visual.rotation.y = facing + rig.twist
	var mode := "ground"
	if state == "dodge":
		mode = "roll"
	elif _swimming:
		mode = "swim"
	elif not is_on_floor() and _coyote < 0.0:
		mode = "air"
	var hspeed := Vector2(velocity.x, velocity.z).length()
	rig.update(delta, hspeed, mode)
	pivot.position.y = 0.9 + rig.bob
	if state != "dodge":
		pivot.rotation.x = lerpf(pivot.rotation.x, rig.lean, 1.0 - exp(-12.0 * delta))
	cam.fov_boost = 8.0 if sprinting else 0.0
	_update_interact()


func _handle_actions(move_dir: Vector3) -> void:
	if not can_act() or state == "dead":
		return
	if Input.is_action_just_pressed("jump"):
		_jump_buffer = 0.15
	if Input.is_action_just_pressed("lock_on"):
		_toggle_lock()
	if Input.is_action_just_pressed("use_potion"):
		GameState.use_item("potion")
	if Input.is_action_just_pressed("use_rum"):
		GameState.use_item("rum")
	if Input.is_action_just_pressed("interact") and interact_target and is_instance_valid(interact_target):
		interact_target.interact(self)
		return
	if _swimming:
		return
	if Input.is_action_just_pressed("dodge") and state in ["move", "attack"] and GameState.stamina >= 15.0:
		if state == "attack" and _state_t < float(ATTACKS[_attack].hit):
			pass  # committed to the swing until the hit frame
		else:
			_start_dodge(move_dir)
			return
	if Input.is_action_just_pressed("attack"):
		var next: String = COMBO[_combo_index % COMBO.size()] if _combo_timer > 0.0 else COMBO[0]
		if state == "move":
			_start_attack(next)
		elif state == "attack":
			_queued_attack = next
	if Input.is_action_just_pressed("heavy"):
		if state == "move" and GameState.stamina >= 20.0:
			_start_attack("spin")
		elif state == "attack":
			_queued_attack = "spin"


func _start_attack(kind: String) -> void:
	var a: Dictionary = ATTACKS[kind]
	if GameState.stamina < 4.0 and kind != "slash1":
		_queued_attack = ""
		return
	_use_stamina(float(a.stamina))
	state = "attack"
	_state_t = 0.0
	_attack = kind
	_attack_hit_done = false
	_queued_attack = ""
	if kind in COMBO:
		_combo_index = COMBO.find(kind) + 1
		_combo_timer = float(a.len) + 0.45
	else:
		_combo_index = 0
	rig.play_action(kind, float(a.len))


func _start_dodge(move_dir: Vector3) -> void:
	_use_stamina(18.0)
	state = "dodge"
	_state_t = 0.0
	_invuln = 0.42
	rig.stop_action()
	_queued_attack = ""
	_dodge_dir = move_dir.normalized() if move_dir.length() > 0.1 else Vector3(sin(facing), 0, cos(facing))
	facing = atan2(_dodge_dir.x, _dodge_dir.z)


func _do_hit(a: Dictionary) -> void:
	var fwd := Vector3(sin(facing), 0, cos(facing))
	var hit_any := false
	for e in get_tree().get_nodes_in_group("enemies"):
		if not is_instance_valid(e) or e.is_dead():
			continue
		var to: Vector3 = e.global_position - global_position
		to.y = 0.0
		var dist := to.length()
		if dist > float(a.range) + e.radius or absf(e.global_position.y - global_position.y) > 3.0:
			continue
		if dist > 0.3 and rad_to_deg(fwd.angle_to(to)) > float(a.arc):
			continue
		var crit := randf() < 0.12
		var dmg := GameState.attack_power() * float(a.mult) * randf_range(0.9, 1.1) * (1.6 if crit else 1.0)
		e.take_damage(dmg, global_position, float(a.knock), crit)
		hit_any = true
	if hit_any:
		cam.add_trauma(0.35 if _attack in ["slash3", "spin"] else 0.22)
		GameState.world.hitstop(0.07 if _attack in ["slash3", "spin"] else 0.045)
	if GameState.world:
		GameState.world.spawn_slash(global_position + Vector3.UP * 1.1, facing, _attack == "spin")


func take_damage(amount: float, from: Vector3, knock := 6.0) -> void:
	if is_invulnerable():
		return
	var dealt := GameState.damage_player(amount)
	GameState.world.spawn_number(global_position + Vector3.UP * 2.0, str(int(dealt)), Color(1, 0.35, 0.3))
	cam.add_trauma(0.5)
	_flash_t = 0.15
	var away := (global_position - from)
	away.y = 0
	_knockback = away.normalized() * knock
	_invuln = 0.5
	if GameState.hp <= 0.0:
		_die()
		return
	if state != "attack" or _attack != "spin":
		state = "hit"
		_state_t = 0.0
		rig.play_action("hit", 0.35)


func _die() -> void:
	state = "dead"
	rig.stop_action()
	_set_lock(null)
	var tw := create_tween()
	tw.tween_property(pivot, "rotation:x", -PI / 2.0, 0.6).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(pivot, "position:y", 0.35, 0.6)
	GameState.world.hud.show_death()
	await get_tree().create_timer(3.0).timeout
	var lost := int(GameState.gold * 0.1)
	GameState.gold -= lost
	if lost > 0:
		GameState.notify("Você perdeu %d de ouro." % lost, Color(1, 0.5, 0.4))
	GameState.hp = GameState.max_hp()
	GameState.stamina = GameState.max_stamina()
	GameState.stats_changed.emit()
	pivot.rotation.x = 0.0
	pivot.position.y = 0.9
	teleport(spawn_point)
	state = "move"
	_invuln = 2.0
	GameState.world.hud.hide_death()


# ------------------------------------------------------------------ helpers
func _face(target_yaw: float, delta: float, rate: float) -> void:
	facing = lerp_angle(facing, target_yaw, 1.0 - exp(-rate * delta))


func _use_stamina(v: float) -> void:
	GameState.stamina = maxf(0.0, GameState.stamina - v)
	_stamina_delay = 0.7
	GameState.stats_changed.emit()


func _update_flash(delta: float) -> void:
	if _flash_t > 0.0:
		_flash_t -= delta
		var on := _flash_t > 0.0
		for mi in model.find_children("*", "MeshInstance3D", true, false):
			(mi as MeshInstance3D).material_overlay = GameState.world.flash_material if on else null
	# blink while invulnerable after respawn/hit
	if _invuln > 0.0 and state != "dodge":
		visual.visible = int(_invuln * 20.0) % 2 == 0
	else:
		visual.visible = true


func _toggle_lock() -> void:
	if lock_target:
		_set_lock(null)
		return
	var best: Node3D = null
	var best_score := INF
	var cam_fwd := -cam.camera.global_transform.basis.z
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.is_dead():
			continue
		var to: Vector3 = e.global_position - global_position
		var d := to.length()
		if d > 24.0:
			continue
		var score := d * (1.0 + cam_fwd.angle_to(to.normalized()))
		if score < best_score:
			best_score = score
			best = e
	_set_lock(best)


func _set_lock(t: Node3D) -> void:
	lock_target = t
	cam.lock_target = t
	lock_marker.visible = t != null


func _update_lock() -> void:
	if lock_target:
		if not is_instance_valid(lock_target) or lock_target.is_dead() or lock_target.global_position.distance_to(global_position) > 30.0:
			_set_lock(null)
			return
		lock_marker.global_position = lock_target.global_position + Vector3.UP * (lock_target.height + 0.6)


func _update_interact() -> void:
	var best: Node = null
	var best_d := INF
	if state == "boat":
		interact_target = boat
		return
	for n in get_tree().get_nodes_in_group("interactable"):
		if not n.can_interact(self):
			continue
		var d: float = (n as Node3D).global_position.distance_to(global_position)
		var r: float = n.interact_radius if "interact_radius" in n else 3.0
		if d < r and d < best_d:
			best = n
			best_d = d
	interact_target = best


# ------------------------------------------------------------------ boat
func enter_boat(b: Node3D) -> void:
	boat = b
	state = "boat"
	_set_lock(null)
	rig.stop_action()
	collision_layer = 0
	collision_mask = 0
	velocity = Vector3.ZERO
	cam.target = b
	cam.target_distance = 13.0
	cam.height = 3.0


func exit_boat(p: Vector3) -> void:
	boat = null
	state = "move"
	collision_layer = 2
	collision_mask = 1 | 16
	visual.rotation = Vector3.ZERO
	teleport(p)
	cam.target = self
	cam.target_distance = 5.5
	cam.height = 1.6
