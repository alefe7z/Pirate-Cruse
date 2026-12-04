class_name Enemy
extends CharacterBody3D
## Enemy AI: wander -> notice -> chase -> telegraphed attack -> recover.
## Staggers when hit (except bosses), drops loot, respawns at its camp.

const GRAVITY := 24.0

const TYPES := {
	"skeleton": {"model": "skeleton", "hp": 45.0, "dmg": 12.0, "speed": 3.8, "range": 2.2, "windup": 0.55,
		"recover": 0.6, "xp": 25, "gold": [6, 14], "radius": 0.45, "height": 1.9, "sight": 16.0,
		"attacks": ["chop"], "name": "Esqueleto"},
	"crab": {"model": "crab", "hp": 26.0, "dmg": 7.0, "speed": 5.2, "range": 1.9, "windup": 0.38,
		"recover": 0.45, "xp": 12, "gold": [3, 8], "radius": 0.75, "height": 1.0, "sight": 13.0,
		"attacks": ["pinch"], "name": "Caranguejo"},
	"captain": {"model": "captain", "hp": 600.0, "dmg": 26.0, "speed": 3.6, "range": 3.6, "windup": 0.8,
		"recover": 0.9, "xp": 0, "gold": [150, 220], "radius": 0.85, "height": 2.8, "sight": 26.0,
		"attacks": ["slam", "spin", "slam"], "name": "Capitão Ossudo", "boss": true},
}

var kind := "skeleton"
var cfg: Dictionary
var hp := 1.0
var max_hp := 1.0
var radius := 0.5
var height := 1.8
var home := Vector3.ZERO
var state := "idle"     # idle, chase, windup, recover, stagger, dead
var boss := false

var visual: Node3D
var pivot: Node3D
var model: Node3D
var rig: AnimRig
var facing := 0.0
var _t := 0.0
var _wander_target := Vector3.ZERO
var _wander_wait := 0.0
var _attack := ""
var _hit_done := false
var _knock := Vector3.ZERO
var _flash := 0.0
var _cooldown := 0.0
var _bar_bg: Sprite3D
var _bar_fg: Sprite3D
var _alert: Label3D
var _bar_show := 0.0

static var _bar_tex_bg: ImageTexture
static var _bar_tex_fg: ImageTexture


func setup(p_kind: String, p_home: Vector3) -> Enemy:
	kind = p_kind
	home = p_home
	return self


func _ready() -> void:
	cfg = TYPES[kind]
	boss = cfg.get("boss", false)
	add_to_group("enemies")
	collision_layer = 4
	collision_mask = 1 | 4 | 16
	max_hp = float(cfg.hp)
	hp = max_hp
	radius = float(cfg.radius)
	height = float(cfg.height)
	floor_snap_length = 0.6

	var shape := CapsuleShape3D.new()
	shape.radius = radius
	shape.height = maxf(height, radius * 2.0 + 0.01)
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position.y = height * 0.5
	add_child(cs)

	visual = Node3D.new()
	add_child(visual)
	pivot = Node3D.new()
	pivot.position.y = height * 0.5
	visual.add_child(pivot)
	model = ModelLib.instance(cfg.model)
	model.position.y = -height * 0.5
	pivot.add_child(model)
	rig = AnimRig.new(model)
	facing = randf() * TAU
	_wander_target = home

	_make_bar()
	_alert = Label3D.new()
	_alert.text = "!"
	_alert.font_size = 96
	_alert.outline_size = 18
	_alert.modulate = Color(1, 0.85, 0.2)
	_alert.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_alert.position.y = height + 0.9
	_alert.visible = false
	add_child(_alert)


func is_dead() -> bool:
	return state == "dead"


func _player() -> Player:
	return GameState.player as Player


func _physics_process(delta: float) -> void:
	_t += delta
	_cooldown -= delta
	_update_flash(delta)
	if state == "dead":
		return
	var p := _player()
	var to_p := Vector3.ZERO
	var dist := INF
	var p_valid := p != null and p.state != "dead" and p.state != "boat"
	if p_valid:
		to_p = p.global_position - global_position
		to_p.y = 0
		dist = to_p.length()

	var hvel := Vector3.ZERO
	var speed := float(cfg.speed)
	match state:
		"idle":
			if p_valid and dist < float(cfg.sight) and absf(p.global_position.y - global_position.y) < 6.0:
				_set_state("chase")
				_pop_alert()
				if boss:
					GameState.world.hud.show_boss(self)
			else:
				_wander_wait -= delta
				var to_w := _wander_target - global_position
				to_w.y = 0
				if _wander_wait > 0.0:
					pass
				elif to_w.length() < 1.0 or _wander_wait < -8.0:
					var a := randf() * TAU
					_wander_target = home + Vector3(cos(a), 0, sin(a)) * randf_range(2.0, 9.0)
					_wander_wait = randf_range(1.5, 4.0)
				else:
					hvel = to_w.normalized() * speed * 0.35
					_face(atan2(to_w.x, to_w.z), delta, 5.0)
		"chase":
			var leash := global_position.distance_to(home)
			if not p_valid or dist > float(cfg.sight) * 1.8 or leash > 45.0:
				_set_state("idle")
				_wander_target = home
				if boss:
					hp = max_hp
					GameState.world.hud.hide_boss()
			elif dist <= float(cfg.range) + radius * 0.5 and _cooldown <= 0.0:
				_start_attack()
			else:
				var dir := to_p.normalized()
				# keep a small distance from other enemies
				for e in get_tree().get_nodes_in_group("enemies"):
					if e != self and not e.is_dead():
						var away: Vector3 = global_position - e.global_position
						away.y = 0
						var d := away.length()
						if d < 2.0 and d > 0.01:
							dir += away / d * (2.0 - d) * 0.6
				if dist < float(cfg.range) * 0.8:
					dir = dir.rotated(Vector3.UP, PI / 2.0) * 0.5  # circle when on cooldown
				hvel = dir.normalized() * speed
				_face(atan2(to_p.x, to_p.z), delta, 8.0)
		"windup":
			var wind := float(cfg.windup) * (0.8 if _attack == "spin" else 1.0)
			if _t < wind * 0.75 and p_valid:
				_face(atan2(to_p.x, to_p.z), delta, 6.0)
			if not _hit_done and _t >= wind:
				_hit_done = true
				_strike(p, p_valid)
			if _t >= wind + 0.15:
				_set_state("recover")
		"recover":
			if _t >= float(cfg.recover):
				_set_state("chase")
		"stagger":
			if _t >= 0.4:
				_set_state("chase")

	if state == "windup" and _attack in ["slam", "chop"] and _t > float(cfg.windup) * 0.7 and _t < float(cfg.windup) + 0.05:
		hvel = Vector3(sin(facing), 0, cos(facing)) * 4.0
	hvel += _knock
	_knock = _knock.move_toward(Vector3.ZERO, 30.0 * delta)
	velocity.x = hvel.x
	velocity.z = hvel.z
	if not is_on_floor():
		velocity.y -= GRAVITY * delta
	else:
		velocity.y = -1.0
	# stay out of deep water
	var gh: float = GameState.world.terrain.height_at(global_position.x + velocity.x * 0.3, global_position.z + velocity.z * 0.3)
	if gh < -0.6:
		velocity.x = 0
		velocity.z = 0
	move_and_slide()
	if global_position.y < -20.0:
		global_position = home + Vector3.UP
		reset_physics_interpolation()

	visual.rotation.y = facing + rig.twist
	var mode := "ground" if is_on_floor() else "air"
	rig.update(delta, Vector2(velocity.x, velocity.z).length(), mode)
	pivot.position.y = height * 0.5 + rig.bob
	pivot.rotation.x = lerpf(pivot.rotation.x, rig.lean, 1.0 - exp(-12.0 * delta))
	_update_bar(delta)


func _set_state(s: String) -> void:
	state = s
	_t = 0.0


func _start_attack() -> void:
	var list: Array = cfg.attacks
	_attack = list[randi() % list.size()]
	_set_state("windup")
	_hit_done = false
	var wind := float(cfg.windup) * (0.8 if _attack == "spin" else 1.0)
	rig.play_action(_attack, wind / (0.75 if _attack == "spin" else 0.5))
	_flash = -wind  # negative = telegraph glow
	_cooldown = float(cfg.recover) + randf_range(0.2, 0.9)


func _strike(p: Player, p_valid: bool) -> void:
	var reach := float(cfg.range) + 0.6
	var arc := 70.0
	if _attack == "spin":
		reach += 0.6
		arc = 180.0
	if _attack == "slam":
		GameState.world.spawn_shockwave(global_position + Vector3(sin(facing), 0, cos(facing)) * 2.2)
		if p:
			p.cam.add_trauma(0.3)
	if not p_valid:
		return
	var to := p.global_position - global_position
	to.y = 0
	var fwd := Vector3(sin(facing), 0, cos(facing))
	if to.length() <= reach + 0.4 and (to.length() < 0.5 or rad_to_deg(fwd.angle_to(to)) <= arc):
		p.take_damage(float(cfg.dmg) * randf_range(0.9, 1.1), global_position, 7.0 if boss else 5.0)


func take_damage(amount: float, from: Vector3, knock: float, crit := false) -> void:
	if state == "dead":
		return
	hp -= amount
	_bar_show = 4.0
	_flash = 0.12
	var col := Color(1, 0.9, 0.3) if crit else Color(1, 1, 1)
	GameState.world.spawn_number(global_position + Vector3.UP * (height + 0.3), ("%d!" if crit else "%d") % int(amount), col, crit)
	GameState.world.spawn_hit_fx(global_position + Vector3.UP * height * 0.6)
	var away := global_position - from
	away.y = 0
	_knock = away.normalized() * knock * (0.25 if boss else 1.0)
	if state == "idle":
		_pop_alert()
		if boss:
			GameState.world.hud.show_boss(self)
	if hp <= 0.0:
		_die()
		return
	if not boss and state != "windup":
		_set_state("stagger")
		rig.play_action("hit", 0.4)
	elif not boss:
		# interrupt a wind-up: rewards aggressive play
		_set_state("stagger")
		rig.play_action("hit", 0.4)
	elif state == "idle":
		_set_state("chase")
	if boss:
		GameState.world.hud.update_boss(self)


func _die() -> void:
	_set_state("dead")
	rig.stop_action()
	collision_layer = 0
	_bar_bg.visible = false
	_bar_fg.visible = false
	remove_from_group("enemies")
	GameState.register_kill(kind)
	if int(cfg.xp) > 0:
		GameState.add_xp(int(cfg.xp))
	GameState.world.drop_loot(global_position, randi_range(cfg.gold[0], cfg.gold[1]), 0.6 if boss else 0.15)
	if boss:
		GameState.add_xp(800)
		GameState.world.hud.hide_boss()
		GameState.notify("O Capitão Ossudo foi derrotado!", Color(1, 0.8, 0.2))
		GameState.world.hitstop(0.25)
	var tw := create_tween()
	tw.tween_property(pivot, "rotation:x", -PI / 2.0, 0.5).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(pivot, "position:y", radius * 0.6, 0.5)
	tw.tween_interval(1.5)
	tw.tween_property(visual, "position:y", -2.5, 1.5)
	tw.tween_callback(func(): GameState.world.schedule_respawn(kind, home, 150.0 if boss else 45.0); queue_free())


func _face(target_yaw: float, delta: float, rate: float) -> void:
	facing = lerp_angle(facing, target_yaw, 1.0 - exp(-rate * delta))


func _pop_alert() -> void:
	_alert.visible = true
	_alert.scale = Vector3.ONE * 0.2
	var tw := create_tween()
	tw.tween_property(_alert, "scale", Vector3.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(0.8)
	tw.tween_callback(func(): _alert.visible = false)


func _update_flash(delta: float) -> void:
	var mat: Material = null
	if _flash > 0.0:
		_flash -= delta
		mat = GameState.world.flash_material
	elif _flash < 0.0:
		_flash = minf(0.0, _flash + delta)
		if state == "windup":
			mat = GameState.world.telegraph_material
		else:
			_flash = 0.0
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).material_overlay = mat


# ------------------------------------------------------------------ hp bar
func _make_bar() -> void:
	if _bar_tex_bg == null:
		var bg := Image.create(100, 10, false, Image.FORMAT_RGBA8)
		bg.fill(Color(0.08, 0.05, 0.1, 0.85))
		_bar_tex_bg = ImageTexture.create_from_image(bg)
		var fg := Image.create(100, 10, false, Image.FORMAT_RGBA8)
		fg.fill(Color(0.9, 0.2, 0.25))
		for x in 100:
			fg.set_pixel(x, 0, Color(1, 0.55, 0.5))
			fg.set_pixel(x, 1, Color(1, 0.45, 0.45))
		_bar_tex_fg = ImageTexture.create_from_image(fg)
	_bar_bg = _bar_sprite(_bar_tex_bg, 0)
	_bar_fg = _bar_sprite(_bar_tex_fg, 1)
	_bar_fg.region_enabled = true
	_bar_fg.region_rect = Rect2(0, 0, 100, 10)


func _bar_sprite(tex: Texture2D, prio: int) -> Sprite3D:
	var s := Sprite3D.new()
	s.texture = tex
	s.pixel_size = 0.012
	s.centered = false
	s.offset = Vector2(-50, 0)
	s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	s.no_depth_test = true
	s.render_priority = prio
	s.shaded = false
	s.position.y = height + 0.35
	s.visible = false
	add_child(s)
	return s


func _update_bar(delta: float) -> void:
	_bar_show -= delta
	var show := (_bar_show > 0.0 or state in ["chase", "windup", "recover", "stagger"]) and not boss and hp < max_hp
	_bar_bg.visible = show
	_bar_fg.visible = show
	if show:
		_bar_fg.region_rect = Rect2(0, 0, maxf(1.0, 100.0 * hp / max_hp), 10)
