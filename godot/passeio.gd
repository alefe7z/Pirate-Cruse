extends CharacterBody3D

const ALCANCE := 2.7
const SENSIBILIDADE := 0.0022

@export var velocidade := 3.25
## Multiplicador aplicado enquanto Shift (ação "correr") estiver pressionado.
@export var fator_corrida := 2.6

@onready var olhos: Camera3D = $Olhos
@onready var dica: Label = $"../Interface/Mira/Dica"
@onready var marca: Label = $"../Interface/Mira/Centro"
var inicio: Vector3
var rumo_inicial: float


func _ready() -> void:
	inicio = position
	rumo_inicial = rotation.y
	floor_snap_length = 0.34
	var passos := Node.new()
	passos.name = "Passos"
	passos.set_script(preload("res://passos.gd"))
	add_child(passos)
	capturar_mouse(true)


func capturar_mouse(capturar: bool) -> void:
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if capturar else Input.MOUSE_MODE_VISIBLE
	marca.visible = capturar
	if not capturar:
		dica.text = "Clique para retomar o passeio"


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		capturar_mouse(false)
		return
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		capturar_mouse(true)
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return
	if event is InputEventMouseMotion:
		rotate_y(-event.relative.x * SENSIBILIDADE)
		olhos.rotation.x = clampf(olhos.rotation.x - event.relative.y * SENSIBILIDADE, -1.48, 1.48)
	if event.is_action_pressed("reiniciar"):
		_retomar()
	if event.is_action_pressed("usar") and not event.is_echo():
		var porta := porta_em_foco()
		if porta != null:
			porta.alternar(global_position)


func _physics_process(delta: float) -> void:
	var entrada := Vector2.ZERO
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		entrada = Input.get_vector("andar_esquerda", "andar_direita", "andar_frente", "andar_atras")
	_mover(entrada, delta)
	if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var porta := porta_em_foco()
		var texto := porta.instrucao(global_position) if porta != null else ""
		dica.text = texto


func _mover(entrada: Vector2, delta: float) -> void:
	var rumo := transform.basis * Vector3(entrada.x, 0, entrada.y)
	var ritmo := velocidade * (fator_corrida if Input.is_action_pressed("correr") else 1.0)
	velocity.x = rumo.x * ritmo
	velocity.z = rumo.z * ritmo
	if not is_on_floor():
		velocity.y -= 18.0 * delta
	move_and_slide()
	if global_position.y < -1.0:
		_retomar()


func porta_em_foco() -> PortaNavio:
	var inicio_raio := olhos.global_position
	var fim_raio := inicio_raio - olhos.global_transform.basis.z * ALCANCE
	var filtro := PhysicsRayQueryParameters3D.create(inicio_raio, fim_raio, 3, [get_rid()])
	filtro.collide_with_areas = true
	var hit := get_world_3d().direct_space_state.intersect_ray(filtro)
	if hit.is_empty() or not hit.collider is Area3D:
		return null
	return hit.collider.get_parent() as PortaNavio


func _retomar() -> void:
	position = inicio
	rotation.y = rumo_inicial
	olhos.rotation.x = 0
	velocity = Vector3.ZERO
