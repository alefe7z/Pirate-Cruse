class_name PortaNavio
extends Node3D

@export var nome_da_porta := "porta"
@export var dobradicas: Array[NodePath]
@export var larguras := PackedFloat32Array()
@export var angulos := PackedFloat32Array()

var aberta := false
var _animacao: Tween
var _folhas: Array[Node3D] = []


func _ready() -> void:
	for i in dobradicas.size():
		var folha := get_node(dobradicas[i]) as Node3D
		_folhas.append(folha)
		var corpo := AnimatableBody3D.new()
		corpo.sync_to_physics = false
		folha.add_child(corpo)

		var forma := BoxShape3D.new()
		var largura := larguras[i]
		forma.size = Vector3(0.14, 2.06, largura)
		var colisao := CollisionShape3D.new()
		colisao.shape = forma
		colisao.position = Vector3(0.0, 1.03, signf(angulos[i]) * largura * 0.5)
		corpo.add_child(colisao)


func instrucao(pessoa: Vector3) -> String:
	if aberta and _passagem_ocupada(pessoa):
		return "Saia da passagem para fechar"
	var acao := "Fechar" if aberta else "Abrir"
	return "E  ·  %s %s" % [acao, nome_da_porta]


func alternar(pessoa: Vector3) -> void:
	if (_animacao != null and _animacao.is_running()) or (aberta and _passagem_ocupada(pessoa)):
		return
	aberta = not aberta
	_animacao = create_tween().set_parallel().set_process_mode(Tween.TWEEN_PROCESS_PHYSICS)
	_animacao.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	for i in _folhas.size():
		var destino := deg_to_rad(angulos[i]) if aberta else 0.0
		_animacao.tween_property(_folhas[i], "rotation:y", destino, 0.52)


func _passagem_ocupada(pessoa: Vector3) -> bool:
	var local := to_local(pessoa)
	return absf(local.z) < 1.10 and local.x > -0.39 and local.x < 1.40
