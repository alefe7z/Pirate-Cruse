extends Node3D
## Foosha Village vista do mar, na cena do navio.
##
## Usa o mesmo cenário (assets/foosha/vila.glb) e as mesmas árvores da cena
## foosha_village.tscn. Fica dentro do nó Porto da navegação, ou seja, parada
## no mundo enquanto o navio se move.

const VILA := preload("res://assets/foosha/vila.glb")
const PINTURA := preload("res://assets/foosha/solo_foosha.gdshader")
const ARVORES := preload("res://arvores.gd")

## Centro da ilha no mundo (x, z) e o giro que aponta o cais para o cais de partida.
const CENTRO := Vector2(-420.0, 0.0)
const GIRO := -PI * 0.5
## O navio não chega mais perto do centro do que isto.
const RAIO_DA_COSTA := 112.0
## Onde o navio pode ancorar para desembarcar (ponta do cais da vila).
const ANCORADOURO := Vector2(-300.0, 0.0)
const RAIO_DO_ANCORADOURO := 32.0

var _rotores: Array[Node3D] = []


func _ready() -> void:
	transform = Transform3D(Basis(Vector3.UP, GIRO), Vector3(CENTRO.x, 0.0, CENTRO.y))
	var vila := VILA.instantiate() as Node3D
	vila.name = "Vila"
	add_child(vila)
	var pintura := ShaderMaterial.new()
	pintura.shader = PINTURA
	for modelo in vila.find_children("*", "MeshInstance3D", true, false):
		var malha := modelo as MeshInstance3D
		malha.material_override = pintura
		malha.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		malha.visibility_range_end = 2600.0
	_contornar(pintura)
	var relva := vila.get_node_or_null("RelvaComVento") as MeshInstance3D
	if relva:
		var material_relva := ShaderMaterial.new()
		material_relva.shader = preload("res://assets/foosha/relva.gdshader")
		material_relva.set_shader_parameter("ruido_vento", preload("res://assets/foosha/vento_ruido.tres"))
		relva.material_override = material_relva
		relva.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		relva.visibility_range_end = 220.0
	var terreno := vila.get_node_or_null("Terreno") as MeshInstance3D
	if terreno:
		terreno.material_override = _pintura_do_terreno(pintura)
	for indice in range(1, 6):
		var rotor := vila.get_node_or_null("Rotor%02d" % indice) as Node3D
		if rotor:
			_rotores.append(rotor)
	var bar := Node3D.new()
	bar.name = "LugarDoBar"
	bar.set_script(preload("res://bar.gd"))
	self.add_child(bar)
	var vacas := Node3D.new()
	vacas.name = "Vacas"
	vacas.set_script(preload("res://vacas.gd"))
	self.add_child(vacas)
	var arvores := Node3D.new()
	arvores.name = "Arvores"
	arvores.set_script(ARVORES)
	add_child(arvores)


func _process(delta: float) -> void:
	for indice in _rotores.size():
		_rotores[indice].rotate_object_local(Vector3.FORWARD, delta * (0.40 + 0.06 * indice))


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
