@tool
extends Node

const TINTA = preload("res://tinta_anime.gdshader")
const COM_CONTORNO := [&"Casco", &"VelaPrincipal", &"VelaTraseira"]

var _materiais: Dictionary = {}


func _ready() -> void:
	for raiz in [$"../Modelo", $"../JardimDoConves"]:
		for no in raiz.find_children("*", "MeshInstance3D", true, false):
			_pintar(no)


func _pintar(instancia: MeshInstance3D) -> void:
	if instancia.mesh == null:
		return
	var contornar := instancia.name in COM_CONTORNO
	for superficie in instancia.mesh.get_surface_count():
		var original := instancia.mesh.surface_get_material(superficie) as StandardMaterial3D
		if original == null:
			continue
		var malha := instancia.mesh as ArrayMesh
		var cor_por_vertice: bool = original.vertex_color_use_as_albedo
		if malha != null:
			cor_por_vertice = (malha.surface_get_format(superficie) & Mesh.ARRAY_FORMAT_COLOR) != 0
		var identificador := "%s:%s:%s" % [original.get_instance_id(), contornar, cor_por_vertice]
		var anime := _materiais.get(identificador) as ShaderMaterial
		if anime == null:
			anime = _converter(original, contornar, cor_por_vertice)
			_materiais[identificador] = anime
		instancia.set_surface_override_material(superficie, anime)


func _converter(original: StandardMaterial3D, contornar: bool, cor_por_vertice: bool) -> ShaderMaterial:
	var anime := ShaderMaterial.new()
	anime.resource_name = original.resource_name + " · tinta anime"
	anime.shader = TINTA
	anime.set_shader_parameter("cor_base", original.albedo_color)
	anime.set_shader_parameter("usa_cor_dos_vertices", cor_por_vertice)
	anime.set_shader_parameter("contornar", contornar)
	if original.albedo_texture:
		anime.set_shader_parameter("textura", original.albedo_texture)
	if original.emission_enabled:
		anime.set_shader_parameter("cor_emitida", original.emission)
		anime.set_shader_parameter("brilho_emitido", original.emission_energy_multiplier * 0.75)
	return anime
