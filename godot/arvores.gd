extends Node3D
## Planta as árvores de Foosha Village.
##
## As quatro variações vêm de assets/foosha/arvores.glb (tools/blender/gerar_arvores.py)
## e as posições de assets/foosha/arvores.json (tools/blender/gerar_foosha.py).
## Cada variação vira um MultiMesh; o tronco de cada árvore ganha um cilindro de colisão.

const MODELO := preload("res://assets/foosha/arvores.glb")
const CASCA := preload("res://assets/foosha/arvore_casca.png")
const FOLHAS := preload("res://assets/foosha/arvore_folhas.png")
const POSICOES := "res://assets/foosha/arvores.json"
const VARIACOES := ["Arvore1", "Arvore2", "Arvore3", "Arvore4"]

@export var escala := 0.92


func _ready() -> void:
	var dados: Array = JSON.parse_string(FileAccess.get_file_as_string(POSICOES))
	var modelo := MODELO.instantiate()
	var casca := StandardMaterial3D.new()
	casca.albedo_texture = CASCA
	casca.albedo_color = Color(0.95, 0.92, 0.88)
	casca.roughness = 0.95
	var folhas := StandardMaterial3D.new()
	folhas.albedo_texture = FOLHAS
	folhas.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	folhas.alpha_scissor_threshold = 0.45
	folhas.alpha_antialiasing_mode = BaseMaterial3D.ALPHA_ANTIALIASING_ALPHA_TO_COVERAGE
	folhas.cull_mode = BaseMaterial3D.CULL_DISABLED
	folhas.roughness = 0.8
	folhas.backlight_enabled = true
	folhas.backlight = Color(0.32, 0.42, 0.12)
	folhas.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC

	var por_variacao: Array[Array] = [[], [], [], []]
	var corpo := StaticBody3D.new()
	corpo.name = "Troncos"
	add_child(corpo)
	for i in dados.size():
		var d: Dictionary = dados[i]
		var tamanho: float = d["tamanho"] * escala
		var giro := fposmod(i * 2.39996, TAU)
		var base := Transform3D(Basis(Vector3.UP, giro).scaled(Vector3.ONE * tamanho), Vector3(d["x"], d["y"], d["z"]))
		por_variacao[(i * 7 + 3) % VARIACOES.size()].append(base)
		var forma := CollisionShape3D.new()
		var cilindro := CylinderShape3D.new()
		cilindro.radius = 0.32 * tamanho
		cilindro.height = 3.0 * tamanho
		forma.shape = cilindro
		forma.position = base.origin + Vector3(0, cilindro.height * 0.5, 0)
		corpo.add_child(forma)

	for v in VARIACOES.size():
		var fonte := modelo.find_child(VARIACOES[v], true, false) as MeshInstance3D
		var malha := fonte.mesh.duplicate() as Mesh
		malha.surface_set_material(0, casca)
		malha.surface_set_material(1, folhas)
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = malha
		multi.instance_count = por_variacao[v].size()
		for k in por_variacao[v].size():
			multi.set_instance_transform(k, por_variacao[v][k])
		var instancia := MultiMeshInstance3D.new()
		instancia.name = VARIACOES[v]
		instancia.multimesh = multi
		add_child(instancia)
	modelo.free()
