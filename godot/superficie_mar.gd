@tool
extends MeshInstance3D

@export var material_do_mar: Material

const PASSO_PERTO := 1.25
const CELULAS_PERTO := 57
const EXTREMOS := [76.0, 82.0, 91.0, 105.0, 128.0, 165.0, 220.0, 315.0, 470.0, 690.0, 1030.0, 1500.0]


func _ready() -> void:
	var eixo := PackedFloat32Array()
	for i in range(EXTREMOS.size() - 1, -1, -1):
		eixo.append(-EXTREMOS[i])
	for i in range(-CELULAS_PERTO, CELULAS_PERTO + 1):
		eixo.append(i * PASSO_PERTO)
	eixo.append_array(PackedFloat32Array(EXTREMOS))
	var largura := eixo.size()
	var superficie := SurfaceTool.new()
	superficie.begin(Mesh.PRIMITIVE_TRIANGLES)
	for z in eixo:
		for x in eixo:
			superficie.set_normal(Vector3.UP)
			superficie.add_vertex(Vector3(x, 0.0, z))
	for linha in largura - 1:
		for coluna in largura - 1:
			var a := linha * largura + coluna
			for indice in [a, a + 1, a + largura, a + 1, a + largura + 1, a + largura]:
				superficie.add_index(indice)
	superficie.set_material(material_do_mar)
	mesh = superficie.commit()
	extra_cull_margin = 0.7
