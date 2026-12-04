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
const ILHA := preload("res://ilha_foosha.gd")
const VILA := "res://foosha_village.tscn"
## Partes que balançam com o navio (o resto da cena fica no mundo).
const PARTES_DO_NAVIO := ["Modelo", "JardimDoConves", "PortaCabine", "PortaDeposito", "LuzDaCabine", "LuzDoDeposito", "VentoDasVelas"]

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
var _balanco: Node3D
var _tempo := 0.0
var _adernar := 0.0
var _onda_altura := 0.0
var _onda_arfagem := 0.0
var _onda_rolagem := 0.0
var _altura_antes := 0.0
var _respingo_proa: CPUParticles3D
var _respingos_laterais: Array[CPUParticles3D] = []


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
	var ilha := Node3D.new()
	ilha.name = "IlhaFoosha"
	ilha.set_script(ILHA)
	_porto.add_child(ilha)
	# Casco, convés, portas e luzes vão para um nó que balança com as ondas.
	_balanco = Node3D.new()
	_balanco.name = "Balanco"
	get_parent().add_child(_balanco)
	for nome in PARTES_DO_NAVIO:
		var parte := get_parent().get_node_or_null(nome)
		if parte:
			parte.reparent(_balanco)
	_criar_respingos()
	# Voltando de uma ilha: o navio continua ancorado onde ficou.
	if not Relogio.navio.is_empty():
		posicao = Relogio.navio["posicao"]
		rumo = Relogio.navio["rumo"]
		Relogio.navio = {}
		_recolher_passarela(true)
		pessoa.global_position = pessoa.inicio
		_aplicar_mundo()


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
	elif event.is_action_pressed("viajar") and not event.is_echo() and _no_ancoradouro() and velocidade < 0.8:
		get_viewport().set_input_as_handled()
		_desembarcar()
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
	# A costa da ilha segura o navio: ele desliza pela borda e perde força.
	var da_ilha := posicao - ILHA.CENTRO
	if da_ilha.length() < ILHA.RAIO_DA_COSTA:
		posicao = ILHA.CENTRO + da_ilha.normalized() * ILHA.RAIO_DA_COSTA
		velocidade *= 0.96
	_balancar(delta)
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
		elif _no_ancoradouro():
			texto += "\nCais de Foosha Village: reduza a vela e pressione F para desembarcar"
		else:
			var falta := (ILHA.ANCORADOURO - posicao).length()
			texto += "\nFoosha Village a %d m" % int(falta)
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
		_porto.position.y -= Relogio.mare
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


## Arfagem, rolagem e afundamento seguindo ondas de períodos diferentes,
## mais o adernar nas curvas. Quem está no convés acompanha o movimento.
func _balancar(delta: float) -> void:
	if _balanco == null:
		return
	_tempo += delta
	var ancorado := posicao.length() < 0.5 and absf(rumo) < 0.01
	var mar := (0.35 if ancorado else 1.0) * Relogio.agitacao
	_adernar = lerpf(_adernar, -_leme * clampf(velocidade / 14.0, 0.0, 1.0) * 0.07, 1.0 - exp(-delta * 1.5))
	# O casco segue o marulho do shader, medido na proa, popa e bordas.
	var proa := altura_do_marulho(_no_mundo(Vector2(-15.0, 0.0)))
	var popa := altura_do_marulho(_no_mundo(Vector2(15.0, 0.0)))
	var bombordo := altura_do_marulho(_no_mundo(Vector2(0.0, 5.5)))
	var estibordo := altura_do_marulho(_no_mundo(Vector2(0.0, -5.5)))
	var alvo_altura := (proa + popa + bombordo + estibordo) * 0.25 * 0.85
	var alvo_arfagem := atan((popa - proa) / 30.0) * 0.8
	var alvo_rolagem := -atan((bombordo - estibordo) / 11.0) * 0.8
	var suave := 1.0 - exp(-delta * 2.5)
	_onda_altura = lerpf(_onda_altura, alvo_altura, suave)
	_onda_arfagem = lerpf(_onda_arfagem, alvo_arfagem, suave)
	_onda_rolagem = lerpf(_onda_rolagem, alvo_rolagem, suave)
	var rolagem := _onda_rolagem + (sin(_tempo * 1.37 + 1.1) * 0.010) * mar + _adernar
	var arfagem := _onda_arfagem + (sin(_tempo * 1.13 + 2.0) * 0.005) * mar
	var altura := _onda_altura * (0.4 if ancorado else 1.0) + sin(_tempo * 1.51 + 0.7) * 0.04 * mar
	var descida := (altura - _altura_antes) / maxf(delta, 0.001)
	_altura_antes = altura
	_atualizar_respingos(descida)
	var antes := _balanco.global_transform
	var centro := Vector3(0.0, 2.0, 0.0)
	var giro := Basis(Vector3.RIGHT, rolagem) * Basis(Vector3.BACK, arfagem)
	var depois := Transform3D(giro, centro - giro * centro + Vector3(0.0, altura, 0.0))
	_balanco.global_transform = depois
	# Carrega quem está a bordo (no chão do convés ou no leme).
	if pessoa.is_on_floor() or no_leme:
		pessoa.global_position = depois * (antes.affine_inverse() * pessoa.global_position)


func _no_ancoradouro() -> bool:
	return posicao.distance_to(ILHA.ANCORADOURO) < ILHA.RAIO_DO_ANCORADOURO


func _desembarcar() -> void:
	Relogio.navio = {"posicao": posicao, "rumo": rumo}
	if no_leme:
		_largar_leme()
	get_tree().change_scene_to_file(VILA)


## Mesma fórmula de marulho() em agua.gdshader.
func altura_do_marulho(p: Vector2) -> float:
	var a := Relogio.agitacao
	var t := Relogio.tempo_do_mar
	return sin(p.dot(Vector2(0.082, 0.046)) - 0.86 * t) * 0.42 * a \
		+ sin(p.dot(Vector2(-0.051, 0.097)) - 0.73 * t + 1.7) * 0.24 * a \
		+ sin(p.dot(Vector2(0.140, -0.060)) - 1.12 * t + 4.1) * 0.13 * a


## Ponto do referencial do navio (x, z) no mundo, como para_o_mundo() do shader.
func _no_mundo(local: Vector2) -> Vector2:
	var c := cos(rumo)
	var s := sin(rumo)
	return Vector2(local.x * c + local.y * s, -local.x * s + local.y * c) + posicao


func _criar_respingos() -> void:
	var gota := GradientTexture2D.new()
	gota.fill = GradientTexture2D.FILL_RADIAL
	gota.fill_from = Vector2(0.5, 0.5)
	gota.fill_to = Vector2(1.0, 0.5)
	var degrade := Gradient.new()
	degrade.set_color(0, Color(1, 1, 1, 1))
	degrade.set_color(1, Color(1, 1, 1, 0))
	gota.gradient = degrade
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	material.vertex_color_use_as_albedo = true
	material.albedo_texture = gota
	var quadro := QuadMesh.new()
	quadro.size = Vector2(0.8, 0.8)
	quadro.material = material
	var sumir := Gradient.new()
	sumir.set_color(0, Color(0.95, 0.99, 1.0, 0.95))
	sumir.set_color(1, Color(0.85, 0.95, 1.0, 0.0))
	var curva := Curve.new()
	curva.add_point(Vector2(0, 0.5))
	curva.add_point(Vector2(0.3, 1.0))
	curva.add_point(Vector2(1, 1.6))

	_respingo_proa = _novo_respingo(quadro, sumir, curva, Vector3(-17.2, 1.2, 0.0), Vector3(-0.6, 1.0, 0.0), 420)
	_respingo_proa.emission_box_extents = Vector3(0.8, 0.2, 2.2)
	for lado in [-1.0, 1.0]:
		var r := _novo_respingo(quadro, sumir, curva, Vector3(-9.0, 0.8, 4.6 * lado), Vector3(0.3, 0.8, 0.9 * lado), 120)
		r.emission_box_extents = Vector3(7.0, 0.1, 0.3)
		r.initial_velocity_min = 1.5
		r.initial_velocity_max = 4.0
		_respingos_laterais.append(r)


func _novo_respingo(quadro: Mesh, sumir: Gradient, curva: Curve, onde: Vector3, para: Vector3, quantidade: int) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.mesh = quadro
	p.amount = quantidade
	p.lifetime = 1.3
	p.emitting = false
	p.local_coords = false
	p.position = onde
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.direction = para.normalized()
	p.spread = 28.0
	p.gravity = Vector3(0, -9.8, 0)
	p.initial_velocity_min = 3.0
	p.initial_velocity_max = 8.0
	p.damping_min = 0.4
	p.damping_max = 1.2
	p.scale_amount_min = 0.5
	p.scale_amount_max = 1.8
	p.scale_amount_curve = curva
	p.color_ramp = sumir
	_balanco.add_child(p)
	return p


## A proa levanta borrifos quando corta a água rápido ou mergulha numa onda.
func _atualizar_respingos(descida: float) -> void:
	if _respingo_proa == null:
		return
	var rapidez := clampf(velocidade / 14.0, 0.0, 1.0)
	var mergulho := clampf(-descida * 1.5 - _onda_arfagem * 8.0, 0.0, 1.0)
	var forca := clampf(rapidez * 0.8 + mergulho * 0.7 * Relogio.agitacao, 0.0, 1.4)
	_respingo_proa.emitting = forca > 0.12
	_respingo_proa.initial_velocity_min = 2.0 + 4.0 * forca
	_respingo_proa.initial_velocity_max = 4.0 + 7.0 * forca
	for r in _respingos_laterais:
		r.emitting = rapidez > 0.25
