extends Node3D
## Builds the whole open world at startup and hosts shared effects
## (hit-stop, damage numbers, particles, loot, respawns, day/night).

const DAY_LENGTH := 480.0  # seconds for a full day

var terrain: Terrain
var hud: HUD
var player: Player
var npc: NPC
var boat: Boat
var sun: DirectionalLight3D
var env: Environment
var sky_mat: ProceduralSkyMaterial
var water: MeshInstance3D
var flash_material: StandardMaterial3D
var telegraph_material: StandardMaterial3D
var chests: Array[Chest] = []
var camps := {}            # name -> Vector3
var time_of_day := 0.34    # 0.25 sunrise, 0.5 noon, 0.75 sunset
var rng := RandomNumberGenerator.new()
var _exclusion: Array = []  # [Vector2, radius]
var _hitstop_count := 0
var _slash_mesh: ArrayMesh
var _ring_mesh: ArrayMesh
var _fx_mesh: BoxMesh


func _ready() -> void:
	GameState.world = self
	rng.seed = 20261204
	_make_materials()
	_make_environment()
	terrain = Terrain.new()
	terrain.name = "Terrain"
	add_child(terrain)
	terrain.generate()
	_make_water()
	_build_village()
	_build_chests()
	_build_camps()
	_scatter_props()
	_scatter_grass()
	hud = HUD.new()
	add_child(hud)
	_update_sun(0.0)


func _process(delta: float) -> void:
	_update_sun(delta)


# ------------------------------------------------------------------ setup
func _make_materials() -> void:
	flash_material = StandardMaterial3D.new()
	flash_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flash_material.albedo_color = Color(1, 1, 1, 0.8)
	flash_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	telegraph_material = StandardMaterial3D.new()
	telegraph_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	telegraph_material.albedo_color = Color(1, 0.35, 0.1, 0.45)
	telegraph_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_fx_mesh = BoxMesh.new()
	_fx_mesh.size = Vector3(0.12, 0.12, 0.12)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	_fx_mesh.material = m
	_slash_mesh = _make_arc_mesh(deg_to_rad(150.0), 0.9, 2.6, Color(0.85, 0.97, 1.0))
	_ring_mesh = _make_arc_mesh(TAU, 0.85, 1.0, Color(1.0, 0.9, 0.7))


func _make_environment() -> void:
	var we := WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky_mat = ProceduralSkyMaterial.new()
	sky_mat.sky_curve = 0.12
	sky_mat.ground_curve = 0.05
	sky_mat.sun_angle_max = 8.0
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.58, 0.64, 0.8)
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 6.0
	env.glow_enabled = true
	env.glow_intensity = 0.35
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 0.95
	env.fog_enabled = true
	env.fog_light_color = Color(0.72, 0.84, 0.97)
	env.fog_density = 0.0009
	env.fog_aerial_perspective = 0.4
	env.fog_sky_affect = 0.15
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	env.adjustment_contrast = 1.05
	we.environment = env
	add_child(we)

	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 140.0
	sun.directional_shadow_blend_splits = true
	sun.shadow_bias = 0.04
	sun.light_energy = 1.3
	add_child(sun)


func _make_water() -> void:
	water = MeshInstance3D.new()
	water.name = "Ocean"
	var pm := PlaneMesh.new()
	pm.size = Vector2(2400, 2400)
	pm.subdivide_width = 240
	pm.subdivide_depth = 240
	water.mesh = pm
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/water.gdshader")
	mat.set_shader_parameter("height_map", terrain.height_texture)
	mat.set_shader_parameter("world_size", Terrain.SIZE + Terrain.STEP)
	mat.set_shader_parameter("height_scale", 1.0)
	mat.set_shader_parameter("height_offset", 0.0)
	water.material_override = mat
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water)


func _place(node: Node3D, pos: Vector3, yaw := 0.0) -> Node3D:
	node.position = pos
	node.rotation.y = yaw
	add_child(node)
	return node


func _static_box(pos: Vector3, size: Vector3, yaw := 0.0, layer := 1) -> void:
	var body := StaticBody3D.new()
	body.collision_layer = layer
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = size
	cs.shape = box
	body.add_child(cs)
	body.position = pos
	body.rotation.y = yaw
	add_child(body)


func _build_village() -> void:
	var center := Vector2(0, 0)
	var a := -0.45
	var shore := terrain.find_shore(center, a)
	var dir := Vector3(cos(a), 0, sin(a))
	var side := Vector3(-dir.z, 0, dir.x)
	var dock_yaw := atan2(-dir.x, -dir.z)

	# dock (model extends along local -Z)
	var dock_start := shore - dir * 3.0
	dock_start.y = 0.55
	_place(ModelLib.instance("dock"), dock_start, dock_yaw)
	_static_box(dock_start + Vector3(0, 0.45, 0) + dir * 4.5, Vector3(3.0, 0.4, 10.0), dock_yaw)
	_exclusion.append([Vector2(dock_start.x, dock_start.z), 14.0])

	# boat moored next to the dock
	boat = Boat.new()
	var bpos := shore + dir * 13.0 + side * 5.0
	bpos.y = 0.0
	boat.rotation.y = atan2(dir.x, dir.z)
	_place(boat, bpos, atan2(dir.x, dir.z))

	# NPC and player spawn
	var npc_pos := terrain.find_land(Vector2(shore.x, shore.z) - Vector2(dir.x, dir.z) * 7.0 + Vector2(side.x, side.z) * 3.0, 1.0)
	npc = NPC.new()
	_place(npc, npc_pos)
	npc.facing = atan2(dir.x, dir.z)
	var spawn := terrain.find_land(Vector2(shore.x, shore.z) - Vector2(dir.x, dir.z) * 10.0, 1.0)
	player = Player.new()
	player.spawn_point = spawn + Vector3.UP * 0.5
	_place(player, player.spawn_point)
	player.facing = atan2(dir.x, dir.z)
	player.cam.yaw = atan2(-dir.x, -dir.z)

	# huts around the village square
	var village := Vector2(shore.x, shore.z) - Vector2(dir.x, dir.z) * 26.0
	_exclusion.append([village, 26.0])
	for i in 4:
		var ang := a + PI + (i - 1.5) * 0.75
		var hp := terrain.find_land(village + Vector2(cos(ang), sin(ang)) * 14.0, 1.5, 30.0, 0.3)
		hp.y -= 0.2
		var yaw := atan2(village.x - hp.x, village.y - hp.z) + PI
		_place(ModelLib.instance("hut"), hp, yaw)
		_static_box(hp + Vector3.UP * 1.3, Vector3(4.2, 2.6, 4.2), yaw)
	# barrels & crates
	for i in 10:
		var p := Vector2(shore.x, shore.z) - Vector2(dir.x, dir.z) * rng.randf_range(2.0, 18.0) + Vector2(side.x, side.z) * rng.randf_range(-7.0, 7.0)
		var h := terrain.height_at(p.x, p.y)
		if h < 0.6:
			continue
		var is_barrel := rng.randf() < 0.5
		_place(ModelLib.instance("barrel" if is_barrel else "crate"), Vector3(p.x, h - 0.05, p.y), rng.randf() * TAU)
		_static_box(Vector3(p.x, h + 0.5, p.y), Vector3(0.9, 1.1, 0.9), 0.0, 16)
	camps["npc"] = npc_pos


func _build_chests() -> void:
	var spots := [Vector2(45, -55), Vector2(-430, 10), Vector2(-320, 120), Vector2(310, -250),
		Vector2(250, 175), Vector2(-175, -285), Vector2(95, 385)]
	for i in spots.size():
		var p := terrain.find_land(spots[i], 1.2, 40.0, 0.25)
		var c := Chest.new()
		c.chest_id = "chest_%d" % i
		_place(c, p - Vector3.UP * 0.05, rng.randf() * TAU)
		chests.append(c)
		_exclusion.append([Vector2(p.x, p.z), 4.0])


func sync_chests() -> void:
	for c in chests:
		c.set_opened(c.chest_id in GameState.opened_chests)


func _build_camps() -> void:
	var defs := [
		["forest_a", "skeleton", Vector2(-290, -30), 4],
		["forest_b", "skeleton", Vector2(-380, 80), 4],
		["red_beach", "crab", Vector2(270, -210), 8],
		["islet", "crab", Vector2(250, 170), 3],
		["rock", "skeleton", Vector2(-170, -290), 3],
		["skull_beach", "skeleton", Vector2(20, 245), 4],
	]
	for d in defs:
		var c: Vector3 = terrain.find_land(d[2], 1.0, 30.0, 0.3)
		camps[d[0]] = c
		_exclusion.append([Vector2(c.x, c.z), 8.0])
		for i in d[3]:
			var ang: float = TAU * i / float(d[3])
			var p: Vector3 = terrain.find_land(Vector2(c.x, c.z) + Vector2(cos(ang), sin(ang)) * rng.randf_range(3.0, 10.0), 0.8, 40.0, 0.35)
			_spawn_enemy(d[1], p)
	# boss arena
	var arena := terrain.find_land(Vector2(40, 300), 3.0, 60.0, 0.15)
	camps["captain"] = arena
	_exclusion.append([Vector2(arena.x, arena.z), 16.0])
	_spawn_enemy("captain", arena)
	for i in 6:
		var ang := TAU * i / 6.0
		var p := Vector3(arena.x + cos(ang) * 13.0, 0, arena.z + sin(ang) * 13.0)
		p.y = terrain.height_at(p.x, p.z)
		_place(ModelLib.instance("rock"), p - Vector3.UP * 0.3, rng.randf() * TAU).scale = Vector3.ONE * 1.3


func _spawn_enemy(kind: String, pos: Vector3) -> void:
	var e := Enemy.new().setup(kind, pos)
	e.position = pos + Vector3.UP * 0.3
	add_child(e)


func schedule_respawn(kind: String, home: Vector3, delay: float) -> void:
	get_tree().create_timer(delay).timeout.connect(func(): _spawn_enemy(kind, home))


func _excluded(p: Vector2) -> bool:
	for e in _exclusion:
		if p.distance_to(e[0]) < e[1]:
			return true
	return false


func _random_island_point() -> Vector2:
	var isl: Dictionary = Terrain.ISLANDS[rng.randi() % Terrain.ISLANDS.size()]
	var ang := rng.randf() * TAU
	var r := sqrt(rng.randf()) * float(isl.r) * 1.05
	return (isl.pos as Vector2) + Vector2(cos(ang), sin(ang)) * r


func _scatter_props() -> void:
	var sets := {"palm": [], "tree": [], "bush": [], "rock": []}
	var colliders := StaticBody3D.new()
	colliders.name = "PropColliders"
	colliders.collision_layer = 1
	add_child(colliders)
	for i in 5200:
		var p := _random_island_point()
		if _excluded(p):
			continue
		var h := terrain.height_at(p.x, p.y)
		var ny := terrain.normal_at(p.x, p.y).y
		var kind: String = terrain.island_at(p.x, p.y).kind
		var r := rng.randf()
		var what := ""
		if h > 1.3 and h < 4.5 and ny > 0.85 and r < 0.22:
			what = "palm"
		elif h > 4.5 and h < 32.0 and ny > 0.84 and r < (0.55 if kind == "forest" else 0.12):
			what = "tree" if kind != "red" else "palm"
		elif h > 2.6 and h < 28.0 and r > 0.9:
			what = "bush"
		elif h > -3.0 and r > 0.83 and r < 0.9:
			what = "rock"
		if what == "":
			continue
		var s := rng.randf_range(0.8, 1.35)
		if what == "rock":
			s = rng.randf_range(0.5, 2.4)
		var xf := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * s), Vector3(p.x, h - 0.15 * s, p.y))
		if what == "palm":
			xf.basis = xf.basis * Basis(Vector3(1, 0, 0), rng.randf_range(-0.08, 0.08))
		sets[what].append(xf)
		var cs := CollisionShape3D.new()
		if what == "rock":
			var sph := SphereShape3D.new()
			sph.radius = 0.85 * s
			cs.shape = sph
			cs.position = Vector3(p.x, h + 0.25 * s, p.y)
		elif what != "bush":
			var cyl := CylinderShape3D.new()
			cyl.radius = 0.35 * s
			cyl.height = 5.0 * s
			cs.shape = cyl
			cs.position = Vector3(p.x, h + 2.5 * s, p.y)
		else:
			cs.free()
			continue
		colliders.add_child(cs)
	for k in sets:
		var mm := ModelLib.build_multimesh(k, sets[k])
		add_child(mm)


func _scatter_grass() -> void:
	var mesh := ArrayMesh.new()
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	for b in 5:
		var ang := TAU * b / 5.0 + 0.4
		var off := Vector3(cos(ang), 0, sin(ang)) * 0.12
		var right := Vector3(-sin(ang), 0, cos(ang)) * 0.07
		var hgt := 0.45 + 0.2 * (b % 3)
		var lean := Vector3(cos(ang), 0, sin(ang)) * 0.15
		verts.append_array([off - right, off + right, off + lean + Vector3.UP * hgt])
		cols.append_array([Color(1, 1, 1, 0), Color(1, 1, 1, 0), Color(1, 1, 1, 1)])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = cols
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://shaders/grass.gdshader")
	mesh.surface_set_material(0, mat)

	var xfs: Array[Transform3D] = []
	for i in 60000:
		if xfs.size() >= 26000:
			break
		var p := _random_island_point()
		var h := terrain.height_at(p.x, p.y)
		if h < 3.0 or h > 30.0 or terrain.normal_at(p.x, p.y).y < 0.86:
			continue
		var kind: String = terrain.island_at(p.x, p.y).kind
		if kind == "red" and rng.randf() < 0.7:
			continue
		var s := rng.randf_range(0.7, 1.4)
		xfs.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.8, 1.3), s)), Vector3(p.x, h - 0.05, p.y)))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xfs.size()
	for i in xfs.size():
		mm.set_instance_transform(i, xfs[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Grass"
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


# ------------------------------------------------------------------ day / night
func _update_sun(delta: float) -> void:
	time_of_day = fmod(time_of_day + delta / DAY_LENGTH, 1.0)
	var a := (time_of_day - 0.25) * TAU
	var elev := sin(a)
	var day := clampf(elev * 3.0 + 0.2, 0.0, 1.0)
	var dusk := clampf(1.0 - absf(elev) * 4.0, 0.0, 1.0)
	if elev > -0.05:
		sun.rotation = Vector3(-clampf(a, 0.08, PI - 0.08), 0.7, 0.0)
		sun.light_color = Color(1.0, 0.95, 0.86).lerp(Color(1.0, 0.6, 0.35), dusk)
		sun.light_energy = lerpf(0.25, 1.3, day)
	else:
		var m := a - PI
		sun.rotation = Vector3(-clampf(m, 0.25, PI - 0.25), 0.7 + PI, 0.0)
		sun.light_color = Color(0.55, 0.65, 1.0)
		sun.light_energy = 0.32
	var top_day := Color(0.22, 0.5, 0.92)
	var hor_day := Color(0.68, 0.85, 1.0)
	var top_night := Color(0.02, 0.03, 0.1)
	var hor_night := Color(0.08, 0.1, 0.22)
	var hor_dusk := Color(1.0, 0.55, 0.35)
	var top := top_night.lerp(top_day, day)
	var hor := hor_night.lerp(hor_day, day).lerp(hor_dusk, dusk * 0.7)
	sky_mat.sky_top_color = top
	sky_mat.sky_horizon_color = hor
	sky_mat.ground_horizon_color = hor
	sky_mat.ground_bottom_color = top.darkened(0.4)
	env.ambient_light_color = Color(0.25, 0.3, 0.55).lerp(Color(0.6, 0.66, 0.82), day)
	env.ambient_light_energy = lerpf(0.45, 0.55, day)
	env.fog_light_color = hor


func time_string() -> String:
	var minutes := int(time_of_day * 24.0 * 60.0)
	return "%02d:%02d" % [minutes / 60, minutes % 60]


# ------------------------------------------------------------------ effects
func hitstop(duration: float) -> void:
	_hitstop_count += 1
	Engine.time_scale = 0.05
	await get_tree().create_timer(duration, true, false, true).timeout
	_hitstop_count -= 1
	if _hitstop_count <= 0:
		_hitstop_count = 0
		Engine.time_scale = 1.0


func spawn_number(pos: Vector3, text: String, color: Color, big := false) -> void:
	var l := Label3D.new()
	l.text = text
	l.modulate = color
	l.outline_modulate = Color(0.08, 0.04, 0.1)
	l.font_size = 84 if big else 56
	l.outline_size = 18
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.fixed_size = false
	l.pixel_size = 0.006
	l.position = pos + Vector3(randf_range(-0.4, 0.4), 0, randf_range(-0.4, 0.4))
	l.scale = Vector3.ONE * 0.3
	l.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(l)
	var tw := l.create_tween()
	tw.tween_property(l, "scale", Vector3.ONE * (1.4 if big else 1.0), 0.12).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(l, "position:y", l.position.y + 1.4, 0.8).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.parallel().tween_property(l, "modulate:a", 0.0, 0.35).set_delay(0.45)
	tw.parallel().tween_property(l, "outline_modulate:a", 0.0, 0.35).set_delay(0.45)
	tw.tween_callback(l.queue_free)


func spawn_hit_fx(pos: Vector3, color := Color(1, 0.95, 0.8)) -> void:
	var p := CPUParticles3D.new()
	p.mesh = _fx_mesh
	p.amount = 18
	p.lifetime = 0.4
	p.one_shot = true
	p.explosiveness = 1.0
	p.direction = Vector3.UP
	p.spread = 180.0
	p.initial_velocity_min = 4.0
	p.initial_velocity_max = 9.0
	p.gravity = Vector3(0, -14, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.5
	p.color = color
	p.position = pos
	p.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(p)
	p.emitting = true
	get_tree().create_timer(1.0).timeout.connect(p.queue_free)


func spawn_slash(pos: Vector3, yaw: float, full := false) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = _ring_mesh if full else _slash_mesh
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = pos
	mi.rotation = Vector3(0, yaw, 0)
	mi.scale = Vector3(0.7, 1, 0.7) if not full else Vector3(1.6, 1, 1.6)
	var mat: StandardMaterial3D = mi.mesh.surface_get_material(0).duplicate()
	mi.material_override = mat
	add_child(mi)
	var tw := mi.create_tween()
	var final_scale := Vector3(1.15, 1, 1.15) if not full else Vector3(3.6, 1, 3.6)
	tw.tween_property(mi, "scale", final_scale, 0.18).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.parallel().tween_property(mat, "albedo_color:a", 0.0, 0.22)
	tw.tween_callback(mi.queue_free)


func spawn_shockwave(pos: Vector3) -> void:
	pos.y = maxf(terrain.height_at(pos.x, pos.z), 0.0) + 0.15
	var mi := MeshInstance3D.new()
	mi.mesh = _ring_mesh
	mi.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	mi.position = pos
	mi.scale = Vector3(0.5, 1, 0.5)
	var mat: StandardMaterial3D = _ring_mesh.surface_get_material(0).duplicate()
	mi.material_override = mat
	add_child(mi)
	var tw := mi.create_tween()
	tw.tween_property(mi, "scale", Vector3(5.5, 1, 5.5), 0.35).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(mat, "albedo_color:a", 0.0, 0.4)
	tw.tween_callback(mi.queue_free)
	spawn_hit_fx(pos, Color(0.85, 0.75, 0.55))


func _make_arc_mesh(angle: float, inner: float, outer: float, color: Color) -> ArrayMesh:
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var segs := 24
	for i in segs:
		var a0 := -angle * 0.5 + angle * i / segs
		var a1 := -angle * 0.5 + angle * (i + 1) / segs
		var f0 := float(i) / segs
		var f1 := float(i + 1) / segs
		var al0 := sin(f0 * PI) if angle < TAU else 1.0
		var al1 := sin(f1 * PI) if angle < TAU else 1.0
		var p0i := Vector3(sin(a0), 0, cos(a0)) * inner
		var p0o := Vector3(sin(a0), 0, cos(a0)) * outer
		var p1i := Vector3(sin(a1), 0, cos(a1)) * inner
		var p1o := Vector3(sin(a1), 0, cos(a1)) * outer
		verts.append_array([p0i, p0o, p1o, p0i, p1o, p1i])
		var c0 := Color(color, al0 * 0.2)
		var c0o := Color(color, al0)
		var c1 := Color(color, al1 * 0.2)
		var c1o := Color(color, al1)
		cols.append_array([c0, c0o, c1o, c0, c1o, c1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_COLOR] = cols
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.no_depth_test = false
	mesh.surface_set_material(0, mat)
	return mesh


# ------------------------------------------------------------------ loot
func drop_loot(pos: Vector3, gold: int, potion_chance: float) -> void:
	var coins := clampi(gold / 5, 1, 8)
	var per := maxi(1, gold / coins)
	for i in coins:
		_spawn_pickup("coin", per, pos)
	if randf() < potion_chance:
		_spawn_pickup("potion", 1, pos)


func _spawn_pickup(kind: String, amount: int, pos: Vector3) -> void:
	var p := Pickup.new()
	p.kind = kind
	p.amount = amount
	p.position = pos + Vector3.UP * 0.8
	var a := randf() * TAU
	p.vel = Vector3(cos(a) * randf_range(1.5, 3.5), randf_range(5.0, 8.0), sin(a) * randf_range(1.5, 3.5))
	add_child(p)


# ------------------------------------------------------------------ quests
func quest_target() -> Vector3:
	var q := GameState.current_quest()
	if q.is_empty() or not GameState.quest_active or GameState.quest_complete():
		return npc.global_position
	match q.id:
		"bones":
			return camps["forest_a"]
		"crabs":
			return camps["red_beach"]
		"captain":
			return camps["captain"]
		"chests":
			var best := Vector3.INF
			for c in chests:
				if not c.opened and (best == Vector3.INF or c.global_position.distance_to(player.global_position) < best.distance_to(player.global_position)):
					best = c.global_position
			if best != Vector3.INF:
				return best
	return npc.global_position
