extends Node
## Passos e aterrissagens do visitante, com som conforme o chão.
##
## Filho do CharacterBody3D (passeio.gd). Um raio para baixo diz o que está sob
## os pés: o terreno de Foosha usa o mapa assets/foosha/solo.bin (grama, terra
## da estrada, areia da praia); qualquer outra coisa (convés, cais, casas,
## bar) soa como madeira. Sons: tools/audio/gerar_passos.py.

const CHAOS := ["grama", "terra", "areia", "madeira"]
const LADO_SOLO := 320
const PASSO := 0.72          ## metros entre passos andando
const PASSO_CORRENDO := 1.25

var _sons := {}
var _quedas := {}
var _solo := PackedByteArray()
var _tocador := AudioStreamPlayer3D.new()
var _andado := 0.0
var _no_ar := 0.0
var _ultimo := -1
@onready var _corpo := get_parent() as CharacterBody3D


func _ready() -> void:
	for chao in CHAOS:
		var lista: Array[AudioStream] = []
		for k in 4:
			lista.append(load("res://assets/audio/passos/%s_%d.wav" % [chao, k]))
		_sons[chao] = lista
		_quedas[chao] = load("res://assets/audio/passos/%s_queda.wav" % chao)
	if FileAccess.file_exists("res://assets/foosha/solo.bin"):
		_solo = FileAccess.get_file_as_bytes("res://assets/foosha/solo.bin")
	_tocador.unit_size = 4.0
	_tocador.max_polyphony = 3
	_tocador.position = Vector3(0, 0.1, 0)
	_corpo.add_child.call_deferred(_tocador)


func _physics_process(delta: float) -> void:
	if not _corpo.is_on_floor():
		_no_ar += delta
		return
	if _no_ar > 0.28:
		_tocar(_quedas[_chao()], 0.0, -2.0 + minf(_no_ar * 6.0, 6.0))
		_andado = 0.0
	_no_ar = 0.0
	var plano := Vector2(_corpo.velocity.x, _corpo.velocity.z).length()
	if plano < 0.3:
		_andado = PASSO * 0.6  # o primeiro passo sai logo ao começar a andar
		return
	var correndo := plano > 5.0
	_andado += plano * delta
	if _andado >= (PASSO_CORRENDO if correndo else PASSO):
		_andado = 0.0
		var lista: Array = _sons[_chao()]
		var k := randi() % lista.size()
		if k == _ultimo:
			k = (k + 1) % lista.size()
		_ultimo = k
		_tocar(lista[k], 0.0 if correndo else -4.0, 0.0)


func _tocar(som: AudioStream, volume: float, extra: float) -> void:
	_tocador.stream = som
	_tocador.volume_db = volume + extra
	_tocador.pitch_scale = randf_range(0.9, 1.1)
	_tocador.play()


func _chao() -> String:
	var origem := _corpo.global_position + Vector3(0, 0.4, 0)
	var raio := PhysicsRayQueryParameters3D.create(origem, origem + Vector3(0, -1.6, 0), 1, [_corpo.get_rid()])
	var hit := _corpo.get_world_3d().direct_space_state.intersect_ray(raio)
	if hit.is_empty():
		return "grama"
	var no := hit.collider as Node
	var no_terreno := false
	while no:
		if String(no.name).begins_with("Terreno"):
			no_terreno = true
			break
		no = no.get_parent()
	if not no_terreno or _solo.is_empty() or get_tree().current_scene.name == "NavioInterativo":
		return "madeira"
	# Coordenadas da vila: o terreno está na origem da cena.
	var p: Vector3 = hit.position
	var coluna := floori(p.x) + LADO_SOLO / 2
	var linha := floori(p.z) + LADO_SOLO / 2
	if coluna < 0 or linha < 0 or coluna >= LADO_SOLO or linha >= LADO_SOLO:
		return "areia"
	return CHAOS[_solo[linha * LADO_SOLO + coluna]]
