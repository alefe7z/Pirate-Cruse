extends Node3D

@export var vento_mundo := Vector3(0.784, 0.0, 0.621)
@export_range(0.0, 1.6, 0.01) var intensidade := 1.0
@export_range(0.0, 2.5, 0.01) var velocidade_das_rajadas := 1.0

const FORMAS := [&"Inflar", &"OndaSeno", &"OndaCosseno", &"BordaSeno", &"BordaCosseno"]

@onready var navio: Node3D = $"../Modelo"
@onready var vela_principal: MeshInstance3D = $"../Modelo/VelaPrincipal"
@onready var vela_traseira: MeshInstance3D = $"../Modelo/VelaTraseira"

var _principal := PackedInt32Array()
var _traseira := PackedInt32Array()
var _tempo := 0.0


func _ready() -> void:
	for forma in FORMAS:
		_principal.append(vela_principal.find_blend_shape_by_name(forma))
		_traseira.append(vela_traseira.find_blend_shape_by_name(forma))
	# The original mesh bounds do not include the flexible part of each sail.
	vela_principal.extra_cull_margin = 2.0
	vela_traseira.extra_cull_margin = 2.0


func _process(delta: float) -> void:
	_tempo += delta * velocidade_das_rajadas
	var vento_local := navio.global_basis.orthonormalized().inverse() * vento_mundo
	_aplicar(vela_principal, _principal, vento_local.x * intensidade, 0.28)
	_aplicar(vela_traseira, _traseira, vento_local.z * intensidade * 0.86, 1.64)


func _aplicar(vela: MeshInstance3D, indices: PackedInt32Array, forca: float, fase: float) -> void:
	var rajada := 0.33 + 0.30 * sin(1.36 * _tempo + fase) + 0.17 * sin(2.77 * _tempo + 1.7 * fase)
	var onda := 2.65 * _tempo + fase
	var borda := 8.3 * _tempo + 2.1 * fase
	var pesos := [rajada, sin(onda), cos(onda), sin(borda), cos(borda)]
	for i in indices.size():
		vela.set_blend_shape_value(indices[i], pesos[i] * forca)
