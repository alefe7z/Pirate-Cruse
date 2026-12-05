extends Node3D
## Põe o bar (assets/foosha/bar.glb, editado por tools/blender/editar_bar.py)
## no lugar escolhido por gerar_foosha.py (assets/foosha/bar.json).
## Ganha uma luz quente na porta à noite.

func _ready() -> void:
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://assets/foosha/bar.json"))
	var bar := (load("res://assets/foosha/bar.glb") as PackedScene).instantiate() as Node3D
	bar.name = "Bar"
	bar.transform = Transform3D(Basis(Vector3.UP, d["giro"]), Vector3(d["x"], d["y"], d["z"]))
	add_child(bar)
	for no in bar.find_children("*", "MeshInstance3D", true, false):
		(no as MeshInstance3D).visibility_range_end = 2600.0
	var luz := OmniLight3D.new()
	luz.position = Vector3(0, 2.6, 6.2)
	luz.light_color = Color(1.0, 0.68, 0.36)
	luz.light_energy = 2.2
	luz.omni_range = 10.0
	luz.add_to_group("acende_a_noite")
	bar.add_child(luz)
