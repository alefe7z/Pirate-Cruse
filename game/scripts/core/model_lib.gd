class_name ModelLib
extends RefCounted
## Loads models from res://assets/models/<name>.glb (or .gltf / .tscn),
## converts every material to the cel-shading material and builds MultiMeshes.
##
## To swap in your own model, drop a file with the same name in
## assets/models/ (e.g. pirate.glb). See assets/models/README.md.

const MODEL_DIR := "res://assets/models/"
const EXTENSIONS := [".glb", ".gltf", ".tscn", ".scn"]
const TOON_SHADER := preload("res://shaders/toon.gdshader")
const OUTLINE_SHADER := preload("res://shaders/outline.gdshader")

static var _scene_cache := {}
static var _mat_cache := {}
static var _parts_cache := {}
static var _outline_mat: ShaderMaterial


static func model_path(name: String) -> String:
	for ext in EXTENSIONS:
		var p: String = MODEL_DIR + name + ext
		if ResourceLoader.exists(p):
			return p
	return ""


static func instance(name: String, outline := true) -> Node3D:
	var node: Node3D = null
	var path := model_path(name)
	if path != "":
		var ps: PackedScene = _scene_cache.get(name)
		if ps == null:
			ps = load(path)
			_scene_cache[name] = ps
		if ps != null:
			node = ps.instantiate() as Node3D
	if node == null:
		push_warning("Model '%s' not found in %s, using placeholder." % [name, MODEL_DIR])
		node = _placeholder(name)
	toonify(node, outline)
	return node


static func toonify(root: Node, outline := true) -> void:
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var m: Mesh = (mi as MeshInstance3D).mesh
		if m == null:
			continue
		for s in m.get_surface_count():
			var src: Material = (mi as MeshInstance3D).get_surface_override_material(s)
			if src == null:
				src = m.surface_get_material(s)
			if src is ShaderMaterial and (src as ShaderMaterial).shader == TOON_SHADER:
				continue
			var toon := toon_material_from(src, outline)
			if m is ArrayMesh:
				(m as ArrayMesh).surface_set_material(s, toon)
				(mi as MeshInstance3D).set_surface_override_material(s, null)
			else:
				(mi as MeshInstance3D).set_surface_override_material(s, toon)


static func toon_material_from(src: Material, outline := true) -> ShaderMaterial:
	var color := Color(0.8, 0.8, 0.8)
	var tex: Texture2D = null
	if src is BaseMaterial3D:
		color = (src as BaseMaterial3D).albedo_color
		tex = (src as BaseMaterial3D).albedo_texture
	return toon_material(color, tex, outline)


static func toon_material(color: Color, tex: Texture2D = null, outline := true, vertex_color := false) -> ShaderMaterial:
	var key := "%s|%s|%s|%s" % [color.to_html(), tex.get_instance_id() if tex else 0, outline, vertex_color]
	if _mat_cache.has(key):
		return _mat_cache[key]
	var mat := ShaderMaterial.new()
	mat.shader = TOON_SHADER
	mat.set_shader_parameter("albedo", color)
	mat.set_shader_parameter("use_vertex_color", vertex_color)
	if tex:
		mat.set_shader_parameter("albedo_texture", tex)
		mat.set_shader_parameter("use_texture", true)
	if outline:
		mat.next_pass = outline_material()
	_mat_cache[key] = mat
	return mat


static func outline_material() -> ShaderMaterial:
	if _outline_mat == null:
		_outline_mat = ShaderMaterial.new()
		_outline_mat.shader = OUTLINE_SHADER
	return _outline_mat


## Returns [[Mesh, Transform3D relative to model root], ...]
static func mesh_parts(name: String) -> Array:
	if _parts_cache.has(name):
		return _parts_cache[name]
	var root := instance(name)
	var parts := []
	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var xf := Transform3D.IDENTITY
		var n: Node = mi
		while n != null and n != root:
			if n is Node3D:
				xf = (n as Node3D).transform * xf
			n = n.get_parent()
		parts.append([(mi as MeshInstance3D).mesh, xf])
	root.free()
	_parts_cache[name] = parts
	return parts


## Many copies of one model, one draw call per model part.
static func build_multimesh(name: String, transforms: Array) -> Node3D:
	var holder := Node3D.new()
	holder.name = "MM_" + name
	if transforms.is_empty():
		return holder
	for part in mesh_parts(name):
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = part[0]
		mm.instance_count = transforms.size()
		for i in transforms.size():
			mm.set_instance_transform(i, (transforms[i] as Transform3D) * (part[1] as Transform3D))
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		holder.add_child(mmi)
	return holder


static func _placeholder(name: String) -> Node3D:
	var root := Node3D.new()
	root.name = name
	var mi := MeshInstance3D.new()
	mi.name = "Torso"
	var cap := CapsuleMesh.new()
	cap.radius = 0.4
	cap.height = 1.8
	mi.mesh = cap
	mi.position.y = 0.9
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color.from_hsv(float(name.hash() % 360) / 360.0, 0.6, 0.9)
	cap.material = mat
	root.add_child(mi)
	return root
