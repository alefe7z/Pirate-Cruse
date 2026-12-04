extends Node3D
## Pilotagem do navio.
##
## O navio fica parado na origem da cena (colisões, portas e jardim continuam
## valendo) e o mundo se move ao redor dele: o mar desliza pelo shader, o céu
## e o sol giram e o porto (cais + fundo do mar) recebe a transformação inversa.
## Na mesa de navegação da cabine, E assume ou larga o leme.

const NIVEIS_DE_VELA := [0.0, 4.0, 8.5, 14.0]  # m/s em cada nível
const NOMES_DE_VELA := ["Velas recolhidas", "Meia vela", "Vela cheia", "Toda a força"]
const MESA := Vector3(7.45, 5.3, 2.1)
const ALCANCE_DA_MESA := 2.2
const GIRO_MAXIMO := 0.32  # rad/s com velocidade plena
const RAIO_DO_PORTO := 40.0

@export var mar_material: ShaderMaterial
@export var ceu_material: ShaderMaterial

@onready var pessoa: CharacterBody3D = $"../Visitante"
@onready var olhos: Camera3D = $"../Visitante/Olhos"
@onready var modelo: Node3D = $"../Modelo"
@onready var sol: DirectionalLight3D = $"../Sol"
@onready var vento: Node3D = $"../VentoDasVelas"
@onready var submarino: Node = $"../ObservacaoSubmarina"
@onready var dica: Label = $"../Interface/Mira/Dica"
@onready var rodape: Control = $"../Interface/Rodape"
@onready var mira: Control = $"../Interface/Mira"
@onready var camera: Camera3D = $Camera
@onready var painel: CanvasLayer = $Painel
@onready var leitura: Label = $Painel/Margem/Texto

var no_leme := false
var nivel := 0
var velocidade := 0.0
var rumo := 0.0            # guinada do navio no mundo (rad)
var posicao := Vector2.ZERO  # posição do navio no mundo (x, z)
var _leme := 0.0
var _orbita := Vector2(0.55, 0.28)  # guinada e inclinação da câmera
var _distancia := 46.0
var _porto: Node3D
var _passarela: Array[Node3D] = []
var _sol_base: Vector3
var _vento_base: Vector3
var _inicio_no_cais: Vector3


func _ready() -> void:
	_sol_base = sol.rotation
	_vento_base = vento.vento_mundo
	_inicio_no_cais = pessoa.inicio
	painel.visible = false
	# Tudo o que pertence ao mundo (e não ao navio) passa para o nó Porto.
	_porto = Node3D.new()
	_porto.name = "Porto"
	get_parent().add_child.call_deferred(_porto)
	await get_tree().process_frame
	for nome in ["FundoDoOceano", "RotaFoosha"]:
		get_parent().get_node(nome).reparent(_porto)
	for filho in modelo.get_children():
		var n := String(filho.name)
		if n.begins_with("Cais") or n.begins_with("Estaca do cais") or n.begins_with("Cabeço"):
			filho.reparent(_porto)
		elif n.contains("passarela") or n.begins_with("Passarela") or n.begins_with("Lateral da passarela"):
			_passarela.append(filho)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("usar") and not event.is_echo():
		if no_leme:
			_largar_leme()
			get_viewport().set_input_as_handled()
		elif _perto_da_mesa() and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
			_assumir_leme()
			get_viewport().set_input_as_handled()
		return
	if not no_leme:
		return
	if event.is_action_pressed("andar_frente") and not event.is_echo():
		nivel = mini(nivel + 1, NIVEIS_DE_VELA.size() - 1)
	elif event.is_action_pressed("andar_atras") and not event.is_echo():
		nivel = maxi(nivel - 1, 0)
	elif event.is_action_pressed("viajar") and not event.is_echo() and _no_porto() and velocidade < 0.5:
		_atracar()
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		_orbita.x -= event.relative.x * 0.004
		_orbita.y = clampf(_orbita.y + event.relative.y * 0.003, 0.05, 1.2)
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			_distancia = maxf(_distancia - 3.0, 22.0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_distancia = minf(_distancia + 3.0, 110.0)


func _physics_process(delta: float) -> void:
	velocidade = move_toward(velocidade, NIVEIS_DE_VELA[nivel], delta * 1.6)
	var entrada := 0.0
	if no_leme:
		entrada = Input.get_axis("andar_direita", "andar_esquerda")
	_leme = move_toward(_leme, entrada, delta * 1.5)
	rumo = wrapf(rumo + _leme * GIRO_MAXIMO * clampf(velocidade / 6.0, 0.0, 1.0) * delta, -PI, PI)
	posicao += Vector2(-cos(rumo), sin(rumo)) * velocidade * delta
	if velocidade > 0.05 and _passarela[0].visible:
		_recolher_passarela(true)
	_aplicar_mundo()


func _process(_delta: float) -> void:
	if no_leme:
		var direcao := Vector3(cos(_orbita.x) * cos(_orbita.y), sin(_orbita.y), sin(_orbita.x) * cos(_orbita.y))
		var alvo := Vector3(2.0, 6.0, 0.0)
		camera.global_position = alvo + direcao * _distancia
		camera.look_at(alvo)
		var texto := "%s  ·  %.1f nós  ·  rumo %03d°" % [NOMES_DE_VELA[nivel], velocidade * 1.944, int(round(fposmod(rad_to_deg(rumo), 360.0)))]
		texto += "\nW/S velas  ·  A/D leme  ·  mouse e roda: câmera  ·  E largar o leme"
		if _no_porto() and posicao.length() > 0.5:
			texto += "\nPerto do porto: pare e pressione F para atracar"
		leitura.text = texto
	elif _perto_da_mesa() and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and dica.text == "":
		dica.text = "E  ·  Assumir o leme"


func _aplicar_mundo() -> void:
	if mar_material:
		mar_material.set_shader_parameter("origem_mar", posicao)
		mar_material.set_shader_parameter("rumo_mar", rumo)
		mar_material.set_shader_parameter("rastro", clampf(velocidade / 14.0, 0.0, 1.0))
	if ceu_material:
		ceu_material.set_shader_parameter("rotacao", wrapf(-rumo / TAU, -0.5, 0.5))
	# O sol e a lua são posicionados pelo Relogio; aqui só se informa o giro.
	Relogio.giro = -rumo
	vento.vento_mundo = _vento_base.rotated(Vector3.UP, -rumo)
	# O porto fica parado no mundo: no referencial do navio ele recebe a inversa.
	var navio_no_mundo := Transform3D(Basis(Vector3.UP, rumo), Vector3(posicao.x, 0.0, posicao.y))
	if _porto:
		_porto.transform = navio_no_mundo.affine_inverse()
	var longe := posicao.length() > 1.0 or absf(rumo) > 0.01
	submarino.set_process_unhandled_input(not longe and not no_leme)


func _assumir_leme() -> void:
	no_leme = true
	pessoa.set_physics_process(false)
	pessoa.set_process_unhandled_input(false)
	camera.current = true
	painel.visible = true
	rodape.visible = false
	mira.visible = false
	dica.text = ""


func _largar_leme() -> void:
	no_leme = false
	pessoa.set_physics_process(true)
	pessoa.set_process_unhandled_input(true)
	olhos.current = true
	painel.visible = false
	rodape.visible = true
	mira.visible = true


func _atracar() -> void:
	nivel = 0
	velocidade = 0.0
	posicao = Vector2.ZERO
	rumo = 0.0
	_leme = 0.0
	_recolher_passarela(false)
	_aplicar_mundo()


func _recolher_passarela(recolher: bool) -> void:
	# Sem passarela, o recomeço (R) passa a ser no convés superior.
	pessoa.inicio = Vector3(5.2, 5.35, -4.6) if recolher else _inicio_no_cais
	for parte in _passarela:
		parte.visible = not recolher
		if parte is CollisionObject3D:
			(parte as CollisionObject3D).process_mode = Node.PROCESS_MODE_DISABLED if recolher else Node.PROCESS_MODE_INHERIT


func _perto_da_mesa() -> bool:
	return pessoa.global_position.distance_to(MESA) < ALCANCE_DA_MESA


func _no_porto() -> bool:
	return posicao.length() < RAIO_DO_PORTO
