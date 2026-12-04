extends Marker3D

@export_file("*.tscn") var destino: String
@export var descricao: String

@onready var visitante: CharacterBody3D = $"../Visitante"
@onready var aviso: Label = $"../Interface/Mira/Destino"


func _process(_delta: float) -> void:
	aviso.text = descricao if _ao_alcance() else ""


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("viajar") and not event.is_echo() and _ao_alcance():
		get_viewport().set_input_as_handled()
		var resultado := get_tree().change_scene_to_file(destino)
		if resultado != OK:
			push_error("Falha ao viajar para %s (%s)" % [destino, resultado])


func _ao_alcance() -> bool:
	return visitante.global_position.distance_to(global_position) < 5.0
