extends Node3D

@export var pintura_da_vila: Material

@onready var mapa: Node3D = $Vila
@onready var rotores: Array[Node3D] = []


func _ready() -> void:
	for modelo in mapa.find_children("*", "MeshInstance3D", true, false):
		(modelo as MeshInstance3D).material_override = pintura_da_vila
	var terreno := mapa.get_node("Terreno") as MeshInstance3D
	var pintura_do_terreno := pintura_da_vila.duplicate() as ShaderMaterial
	pintura_do_terreno.set_shader_parameter("e_terreno", true)
	terreno.material_override = pintura_do_terreno
	terreno.create_trimesh_collision()
	for indice in range(1, 6):
		var rotor := mapa.get_node("Rotor%02d" % indice) as Node3D
		rotores.append(rotor)


func _process(delta: float) -> void:
	for indice in rotores.size():
		rotores[indice].rotate_object_local(Vector3.FORWARD, delta * (0.40 + 0.06 * indice))
