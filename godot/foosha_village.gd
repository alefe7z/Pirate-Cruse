extends Node3D

const RELVA := preload("res://assets/foosha/relva.gdshader")

@export var pintura_da_vila: Material

@onready var mapa: Node3D = $Vila
@onready var rotores: Array[Node3D] = []


func _ready() -> void:
	for modelo in mapa.find_children("*", "MeshInstance3D", true, false):
		(modelo as MeshInstance3D).material_override = pintura_da_vila
	var relva := mapa.get_node_or_null("RelvaComVento") as MeshInstance3D
	if relva != null:
		var material := ShaderMaterial.new()
		material.shader = RELVA
		relva.material_override = material
		relva.extra_cull_margin = 0.25
	(mapa.get_node("Terreno") as MeshInstance3D).create_trimesh_collision()
	for indice in range(1, 6):
		var rotor := mapa.get_node("Rotor%02d" % indice) as Node3D
		rotores.append(rotor)


func _process(delta: float) -> void:
	for indice in rotores.size():
		rotores[indice].rotate_object_local(Vector3.FORWARD, delta * (0.40 + 0.06 * indice))
