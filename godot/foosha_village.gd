extends Node3D

const RELVA := preload("res://assets/foosha/relva.gdshader")

@export var pintura_da_vila: Material

@onready var mapa: Node3D = $Vila
@onready var rotores: Array[Node3D] = []


func _ready() -> void:
	for modelo in mapa.find_children("*", "MeshInstance3D", true, false):
		(modelo as MeshInstance3D).material_override = pintura_da_vila
	_contornar(pintura_da_vila)
	var terreno := mapa.get_node("Terreno") as MeshInstance3D
	terreno.material_override = _pintura_do_terreno(pintura_da_vila)
	terreno.create_trimesh_collision()
	var bar := Node3D.new()
	bar.name = "LugarDoBar"
	bar.set_script(preload("res://bar.gd"))
	mapa.add_child(bar)
	var vacas := Node3D.new()
	vacas.name = "Vacas"
	vacas.set_script(preload("res://vacas.gd"))
	mapa.add_child(vacas)
	# Lampiões das estradas (posições em lampioes.json, de gerar_foosha.py).
	var lampioes: Array = JSON.parse_string(FileAccess.get_file_as_string("res://assets/foosha/lampioes.json"))
	for p in lampioes:
		var luz := OmniLight3D.new()
		luz.position = Vector3(p[0], p[1], p[2])
		luz.light_color = Color(1.0, 0.7, 0.38)
		luz.light_energy = 1.6
		luz.omni_range = 7.0
		luz.add_to_group("acende_a_noite")
		mapa.add_child(luz)
	# Luz quente em volta de cada casa, acesa pelo Relogio à noite.
	for casa in mapa.get_children():
		if String(casa.name).begins_with("Casa"):
			var lampiao := OmniLight3D.new()
			lampiao.light_color = Color(1.0, 0.66, 0.34)
			lampiao.light_energy = 1.6
			lampiao.omni_range = 9.0
			lampiao.omni_attenuation = 1.4
			lampiao.position = (casa as Node3D).position + Vector3(0, 2.4, 0)
			lampiao.add_to_group("acende_a_noite")
			add_child(lampiao)
	var relva := mapa.get_node_or_null("RelvaComVento") as MeshInstance3D
	if relva != null:
		var material := ShaderMaterial.new()
		material.shader = RELVA
		material.set_shader_parameter("ruido_vento", preload("res://assets/foosha/vento_ruido.tres"))
		relva.material_override = material
		relva.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		relva.extra_cull_margin = 0.25
	for indice in range(1, 6):
		var rotor := mapa.get_node("Rotor%02d" % indice) as Node3D
		rotores.append(rotor)


func _process(delta: float) -> void:
	for indice in rotores.size():
		rotores[indice].rotate_object_local(Vector3.FORWARD, delta * (0.40 + 0.06 * indice))


func _pintura_do_terreno(base: Material) -> ShaderMaterial:
	var pintura := base.duplicate() as ShaderMaterial
	pintura.next_pass = null
	pintura.set_shader_parameter("e_terreno", true)
	pintura.set_shader_parameter("textura_grama", preload("res://assets/foosha/grama.png"))
	return pintura


## Contorno anime nas casas, cais e pedras (o terreno tira o next_pass).
func _contornar(pintura: Material) -> void:
	if pintura.next_pass == null:
		var contorno := ShaderMaterial.new()
		contorno.shader = preload("res://assets/foosha/contorno.gdshader")
		pintura.next_pass = contorno
