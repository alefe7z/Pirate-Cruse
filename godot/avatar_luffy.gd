extends Node3D

@onready var visitante := get_parent() as CharacterBody3D
@onready var animacao := find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer


func _ready() -> void:
	for clipe in [&"Repouso", &"Caminhada", &"Corrida"]:
		animacao.get_animation(clipe).loop_mode = Animation.LOOP_LINEAR
	animacao.play(&"Repouso")


func _physics_process(delta: float) -> void:
	var velocidade := visitante.velocity
	velocidade.y = 0.0
	var ritmo := velocidade.length()
	var clipe: StringName = &"Repouso"

	if ritmo > 0.12:
		var direcao := visitante.global_basis.inverse() * velocidade
		var angulo := atan2(direcao.x, direcao.z)
		rotation.y = lerp_angle(rotation.y, angulo, 1.0 - exp(-delta * 12.0))
		clipe = &"Caminhada" if ritmo < 2.1 else &"Corrida"

	if animacao.current_animation != clipe:
		animacao.play(clipe, 0.18)

	match clipe:
		&"Caminhada":
			animacao.speed_scale = clampf(ritmo / 1.08, 0.55, 1.6)
		&"Corrida":
			animacao.speed_scale = clampf(ritmo / 3.95, 0.60, 1.35)
		_:
			animacao.speed_scale = 1.0
