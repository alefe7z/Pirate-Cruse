class_name Terrain
extends Node3D
## Procedural archipelago: height grid -> toon-shaded mesh + heightmap collision.

const SIZE := 1024.0
const STEP := 3.2
const SEA_FLOOR := -40.0

const ISLANDS := [
	{"name": "Porto Inicial", "pos": Vector2(0, 0), "r": 125.0, "h": 8.0, "mount": 10.0, "kind": "home"},
	{"name": "Ilha da Floresta", "pos": Vector2(-330, 30), "r": 155.0, "h": 12.0, "mount": 32.0, "kind": "forest"},
	{"name": "Praia Rubra", "pos": Vector2(270, -210), "r": 110.0, "h": 4.5, "mount": 6.0, "kind": "red"},
	{"name": "Ilha da Caveira", "pos": Vector2(40, 330), "r": 130.0, "h": 9.0, "mount": 34.0, "kind": "skull"},
	{"name": "Ilhota do Coqueiro", "pos": Vector2(250, 170), "r": 50.0, "h": 4.0, "mount": 8.0, "kind": "home"},
	{"name": "Rochedo Solitário", "pos": Vector2(-170, -290), "r": 62.0, "h": 6.0, "mount": 22.0, "kind": "forest"},
]

var res: int
var heights := PackedFloat32Array()
var island_of := PackedByteArray()
var noise := FastNoiseLite.new()
var warp_noise := FastNoiseLite.new()
var height_texture: ImageTexture
var map_image: Image


func generate(seed_value := 1337) -> void:
	res = int(SIZE / STEP) + 1
	noise.seed = seed_value
	noise.frequency = 0.012
	noise.fractal_octaves = 4
	warp_noise.seed = seed_value + 7
	warp_noise.frequency = 0.008

	heights.resize(res * res)
	island_of.resize(res * res)
	for zi in res:
		var z := -SIZE * 0.5 + zi * STEP
		for xi in res:
			var x := -SIZE * 0.5 + xi * STEP
			var r := _compute(x, z)
			heights[zi * res + xi] = r.x
			island_of[zi * res + xi] = int(r.y)
	_build_mesh()
	_build_collision()
	_build_textures()


func _compute(x: float, z: float) -> Vector2:
	var n1 := noise.get_noise_2d(x, z)
	var n2 := noise.get_noise_2d(x * 2.7, z * 2.7)
	var warp := warp_noise.get_noise_2d(x, z) * 0.28
	var best := SEA_FLOOR
	var best_i := 0
	var p := Vector2(x, z)
	for i in ISLANDS.size():
		var isl: Dictionary = ISLANDS[i]
		var d := p.distance_to(isl.pos)
		var t := 1.0 - d / (float(isl.r) * (1.0 + warp))
		var h: float
		if t > 0.0:
			var plateau := 1.0 - pow(1.0 - minf(t * 2.4, 1.0), 2.0)
			var m := clampf((t - 0.3) / 0.7, 0.0, 1.0)
			h = 1.0 + plateau * float(isl.h) + m * m * float(isl.mount) * (0.55 + (n1 * 0.5 + 0.5)) + n2 * 1.3 * plateau
		else:
			h = 1.0 + t * float(isl.r) * 0.45
		if h > best:
			best = h
			best_i = i
	return Vector2(maxf(best, SEA_FLOOR), best_i)


func _h(xi: int, zi: int) -> float:
	xi = clampi(xi, 0, res - 1)
	zi = clampi(zi, 0, res - 1)
	return heights[zi * res + xi]


## Bilinear height, matches the collision surface closely.
func height_at(x: float, z: float) -> float:
	var fx := (x + SIZE * 0.5) / STEP
	var fz := (z + SIZE * 0.5) / STEP
	if fx < 0.0 or fz < 0.0 or fx >= res - 1 or fz >= res - 1:
		return SEA_FLOOR
	var xi := int(fx)
	var zi := int(fz)
	var tx := fx - xi
	var tz := fz - zi
	var a := lerpf(_h(xi, zi), _h(xi + 1, zi), tx)
	var b := lerpf(_h(xi, zi + 1), _h(xi + 1, zi + 1), tx)
	return lerpf(a, b, tz)


func normal_at(x: float, z: float) -> Vector3:
	var e := STEP
	var hx := height_at(x + e, z) - height_at(x - e, z)
	var hz := height_at(x, z + e) - height_at(x, z - e)
	return Vector3(-hx, 2.0 * e, -hz).normalized()


func island_at(x: float, z: float) -> Dictionary:
	var fx := clampi(int((x + SIZE * 0.5) / STEP), 0, res - 1)
	var fz := clampi(int((z + SIZE * 0.5) / STEP), 0, res - 1)
	return ISLANDS[island_of[fz * res + fx]]


## Find a walkable spot near `pos` (spiral search).
func find_land(pos: Vector2, min_h := 1.5, max_h := 40.0, max_slope := 0.35) -> Vector3:
	for ring in 60:
		var r := ring * 3.0
		var steps := maxi(1, ring * 6)
		for s in steps:
			var a := TAU * s / steps
			var p := pos + Vector2(cos(a), sin(a)) * r
			var h := height_at(p.x, p.y)
			if h >= min_h and h <= max_h and normal_at(p.x, p.y).y > 1.0 - max_slope:
				return Vector3(p.x, h, p.y)
	return Vector3(pos.x, height_at(pos.x, pos.y), pos.y)


## Walk from the island center along `angle` until reaching water.
func find_shore(center: Vector2, angle: float) -> Vector3:
	var dir := Vector2(cos(angle), sin(angle))
	var last := Vector3(center.x, height_at(center.x, center.y), center.y)
	for i in 400:
		var p := center + dir * i * 1.0
		var h := height_at(p.x, p.y)
		if h < 0.4:
			return last
		last = Vector3(p.x, h, p.y)
	return last


func _color_for(h: float, ny: float, kind: String, n: float) -> Color:
	var sand := Color(0.97, 0.87, 0.62)
	var grass := Color(0.38, 0.72, 0.32).lerp(Color(0.5, 0.8, 0.36), n)
	var rock := Color(0.58, 0.55, 0.58)
	match kind:
		"red":
			sand = Color(0.98, 0.72, 0.58)
			grass = Color(0.55, 0.7, 0.3).lerp(Color(0.66, 0.74, 0.35), n)
		"skull":
			grass = Color(0.38, 0.45, 0.32).lerp(Color(0.46, 0.5, 0.36), n)
			rock = Color(0.45, 0.42, 0.5)
		"forest":
			grass = Color(0.24, 0.6, 0.28).lerp(Color(0.33, 0.68, 0.3), n)
	var c: Color
	if h < -0.5:
		c = sand.darkened(clampf(-h / 30.0, 0.0, 0.5))
	elif h < 2.4:
		c = sand
	elif h < 3.2:
		c = sand.lerp(grass, (h - 2.4) / 0.8)
	else:
		c = grass
	if ny < 0.78 and h > 1.0:
		c = rock
	elif ny < 0.84 and h > 1.0:
		c = c.lerp(rock, 0.5)
	# rock strata and slope darkening give the toon terrain readable shape
	if ny < 0.84 and h > 1.0:
		c = c.darkened(0.12 * float(int(floor(h / 2.5)) % 2) + (0.84 - ny) * 0.5)
	elif h > 3.2:
		c = c.darkened((1.0 - ny) * 1.2)
	if h > 34.0:
		c = rock.lerp(Color(0.92, 0.92, 0.95), clampf((h - 34.0) / 6.0, 0.0, 1.0))
	return c


func _build_mesh() -> void:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var indices := PackedInt32Array()
	verts.resize(res * res)
	normals.resize(res * res)
	colors.resize(res * res)
	for zi in res:
		for xi in res:
			var i := zi * res + xi
			var h := heights[i]
			var x := -SIZE * 0.5 + xi * STEP
			var z := -SIZE * 0.5 + zi * STEP
			verts[i] = Vector3(x, h, z)
			var nrm := Vector3(_h(xi - 1, zi) - _h(xi + 1, zi), 2.0 * STEP, _h(xi, zi - 1) - _h(xi, zi + 1)).normalized()
			normals[i] = nrm
			var n := noise.get_noise_2d(x * 3.0, z * 3.0) * 0.5 + 0.5
			var kind: String = ISLANDS[island_of[i]].kind
			colors[i] = _color_for(h, nrm.y, kind, n).srgb_to_linear()
	indices.resize((res - 1) * (res - 1) * 6)
	var k := 0
	for zi in res - 1:
		for xi in res - 1:
			var a := zi * res + xi
			var b := a + 1
			var c := a + res
			var d := c + 1
			indices[k] = a; indices[k + 1] = b; indices[k + 2] = c
			indices[k + 3] = b; indices[k + 4] = d; indices[k + 5] = c
			k += 6
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_INDEX] = indices
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mat := ModelLib.toon_material(Color.WHITE, null, false, true).duplicate() as ShaderMaterial
	mat.set_shader_parameter("rim_amount", 0.0)
	mat.set_shader_parameter("specular_amount", 0.0)
	mat.set_shader_parameter("mid_band", 0.08)
	mat.set_shader_parameter("shade_softness", 0.35)
	mat.set_shader_parameter("shade_threshold", -0.15)
	mesh.surface_set_material(0, mat)
	var mi := MeshInstance3D.new()
	mi.name = "TerrainMesh"
	mi.mesh = mesh
	add_child(mi)


func _build_collision() -> void:
	var body := StaticBody3D.new()
	body.name = "TerrainBody"
	body.collision_layer = 1
	body.collision_mask = 0
	var shape := HeightMapShape3D.new()
	shape.map_width = res
	shape.map_depth = res
	var scaled := PackedFloat32Array()
	scaled.resize(heights.size())
	for i in heights.size():
		scaled[i] = heights[i] / STEP
	shape.map_data = scaled
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.scale = Vector3(STEP, STEP, STEP)
	body.add_child(cs)
	add_child(body)


func _build_textures() -> void:
	var img := Image.create(res, res, false, Image.FORMAT_RH)
	for zi in res:
		for xi in res:
			img.set_pixel(xi, zi, Color(heights[zi * res + xi], 0, 0))
	height_texture = ImageTexture.create_from_image(img)

	# small colored map for the minimap
	var m := 256
	map_image = Image.create(m, m, false, Image.FORMAT_RGBA8)
	for y in m:
		for x in m:
			var wx := -SIZE * 0.5 + (x + 0.5) * SIZE / m
			var wz := -SIZE * 0.5 + (y + 0.5) * SIZE / m
			var h := height_at(wx, wz)
			var c: Color
			if h < 0.0:
				c = Color(0.16, 0.45, 0.7).lerp(Color(0.3, 0.75, 0.8), clampf(1.0 + h / 8.0, 0.0, 1.0))
			else:
				c = _color_for(h, normal_at(wx, wz).y, island_at(wx, wz).kind, 0.5)
				c = c.darkened(0.08 * floor(h / 6.0) * 0.5)
			map_image.set_pixel(x, y, c)
