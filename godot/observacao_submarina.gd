extends Node3D

const PASSO := 0.065

@onready var observador: Camera3D = $Camera
@onready var lanterna: OmniLight3D = $Camera/Luz
@onready var pessoa: CharacterBody3D = $"../Visitante"
@onready var olhos: Camera3D = $"../Visitante/Olhos"
@onready var controles: CanvasLayer = $"../Interface"
@onready var painel: CanvasLayer = $Painel
@onready var indicador: Label = $Painel/Margem/Texto

var _progresso := 0.34
var _submerso := false


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_V or (_submerso and event.is_action_pressed("ui_cancel")):
			alternar()
			get_viewport().set_input_as_handled()
	elif _submerso and event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				ir_para(_progresso - PASSO)
			MOUSE_BUTTON_WHEEL_DOWN:
				ir_para(_progresso + PASSO)


func alternar() -> void:
	_submerso = not _submerso
	pessoa.set_physics_process(not _submerso)
	pessoa.set_process_unhandled_input(not _submerso)
	controles.visible = not _submerso
	painel.visible = _submerso
	lanterna.visible = _submerso
	if _submerso:
		ir_para(_progresso)
		observador.make_current()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		olhos.make_current()
		pessoa.capturar_mouse(true)


func ir_para(progresso: float) -> void:
	_progresso = clampf(progresso, 0.0, 1.0)
	var horizontal := Vector2(lerpf(-90.0, 172.0, _progresso), -21.0)
	var fundo := FundoMarinho.altitude(horizontal)
	var y := maxf(fundo + 6.0, -lerpf(6.0, 94.0, _progresso))
	observador.position = Vector3(horizontal.x, y, horizontal.y)
	observador.look_at(observador.position + Vector3(21.0, -8.2, -15.0))
	indicador.text = "%d m de profundidade   ·   Roda  Subir / descer   ·   V  Voltar ao navio" % roundi(-y)
