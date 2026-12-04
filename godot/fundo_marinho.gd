class_name FundoMarinho
extends MeshInstance3D

const LADO := 720.0
const GRADE := 151
const PROFUNDIDADE := 100.0

@export var material_do_fundo: Material


func _ready() -> void:
	var geometria := ArrayMesh.new()
	var construtor := SurfaceTool.new()
	construtor.begin(Mesh.PRIMITIVE_TRIANGLES)
	var passo := LADO / float(GRADE - 1)
	for linha in GRADE:
		for coluna in GRADE:
			var horizontal := Vector2(coluna * passo - LADO * 0.5, linha * passo - LADO * 0.5)
			construtor.add_vertex(Vector3(horizontal.x, altitude(horizontal), horizontal.y))

	for linha in GRADE - 1:
		for coluna in GRADE - 1:
			var a := linha * GRADE + coluna
			for indice in [a, a + 1, a + GRADE, a + 1, a + GRADE + 1, a + GRADE]:
				construtor.add_index(indice)
	construtor.generate_normals()
	construtor.set_material(material_do_fundo)
	construtor.commit(geometria)
	mesh = geometria
	create_trimesh_collision()


static func altitude(p: Vector2) -> float:
	var afastamento := p.x + 0.22 * p.y
	var queda := smoothstep(-97.0, 112.0, afastamento)
	var relevo := sin(p.x * 0.075 + p.y * 0.043) * cos(p.y * 0.081 - p.x * 0.031)
	relevo *= 1.7 + 7.0 * sin(PI * queda)
	return clampf(-lerpf(14.0, PROFUNDIDADE, queda) + relevo, -PROFUNDIDADE, -10.0)
