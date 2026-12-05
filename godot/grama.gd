extends Node3D
## Grama anime como MultiMesh.
##
## gerar_foosha.py grava só os tufos (assets/foosha/grama_tufos.bin: x, y, z,
## giro, escala da altura, escala da largura, tom). Aqui um tufo de 3 lâminas
## (largas na base, 4 segmentos, ponta arredondada) é instanciado em blocos de
## 48 m, para o motor descartar o que está fora da câmera.

const ARQUIVO := "res://assets/foosha/grama_tufos.bin"
const BLOCO := 48.0

@export var alcance := 0.0  ## 0 = sem limite de distância


func _ready() -> void:
	var dados := FileAccess.get_file_as_bytes(ARQUIVO).to_float32_array()
	var material := ShaderMaterial.new()
	material.shader = preload("res://assets/foosha/relva.gdshader")
	material.set_shader_parameter("ruido_vento", preload("res://assets/foosha/vento_ruido.tres"))
	var tufo := _malha_do_tufo()
	tufo.surface_set_material(0, material)
	var blocos := {}
	for i in range(0, dados.size() - 6, 7):
		var chave := Vector2i(floori(dados[i] / BLOCO), floori(dados[i + 2] / BLOCO))
		if not blocos.has(chave):
			blocos[chave] = PackedInt32Array()
		blocos[chave].append(i)
	for chave in blocos:
		var lista: PackedInt32Array = blocos[chave]
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.use_colors = true
		multi.mesh = tufo
		multi.instance_count = lista.size()
		for k in lista.size():
			var i := lista[k]
			var base := Basis(Vector3.UP, dados[i + 3]).scaled(Vector3(dados[i + 5], dados[i + 4], dados[i + 5]))
			multi.set_instance_transform(k, Transform3D(base, Vector3(dados[i], dados[i + 1], dados[i + 2])))
			var tom := dados[i + 6]
			multi.set_instance_color(k, Color(0.30 + 0.18 * tom, 0.45 + 0.2 * tom, 0.16, 1.0))
		var instancia := MultiMeshInstance3D.new()
		instancia.multimesh = multi
		instancia.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if alcance > 0.0:
			instancia.visibility_range_end = alcance
		add_child(instancia)


## Três lâminas curvas; UV.y = 1 na base e 0 na ponta (como a malha antiga).
func _malha_do_tufo() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var perfil := [[0.0, 1.0], [0.3, 0.92], [0.6, 0.74], [0.85, 0.45], [1.0, 0.12]]
	var laminas := [[0.0, 0.17, 0.045, 0.09], [2.2, 0.21, 0.05, 0.12], [4.3, 0.14, 0.04, 0.07]]
	for l in laminas:
		var ang: float = l[0]
		var h: float = l[1]
		var largura: float = l[2]
		var inclina: float = l[3]
		var dir := Vector3(cos(ang), 0, sin(ang))
		var lado := Vector3(-dir.z, 0, dir.x)
		var anel := []
		for p in perfil:
			var t: float = p[0]
			var centro := dir * (0.04 + inclina * t * t) + Vector3(0, h * t, 0)
			anel.append([centro - lado * largura * p[1], centro + lado * largura * p[1], t])
		for k in range(anel.size() - 1):
			var a = anel[k]
			var b = anel[k + 1]
			for v in [[a[0], 0.0, a[2]], [a[1], 1.0, a[2]], [b[1], 1.0, b[2]], [a[0], 0.0, a[2]], [b[1], 1.0, b[2]], [b[0], 0.0, b[2]]]:
				st.set_uv(Vector2(v[1], 1.0 - v[2]))
				st.set_normal(Vector3.UP)
				st.set_color(Color.WHITE)
				st.add_vertex(v[0])
	return st.commit()
