extends Node3D
## Vacas pastando pela ilha.
##
## Modelo: assets/vaca.glb (com esqueleto, sem animação). As posições vêm de
## assets/foosha/vacas.json (tools/blender/gerar_foosha.py escolhe os pastos).
## A animação é feita aqui nos ossos: cabeça baixa mastigando o capim, de vez
## em quando levanta, olha em volta e balança o rabo.

const MODELO := preload("res://assets/vaca.glb")
const POSICOES := "res://assets/foosha/vacas.json"

@export var tamanho := 2.3

var _vacas: Array[Dictionary] = []


func _ready() -> void:
	var dados: Array = JSON.parse_string(FileAccess.get_file_as_string(POSICOES))
	var corpo := StaticBody3D.new()
	corpo.name = "CorpoDasVacas"
	add_child(corpo)
	for i in dados.size():
		var d: Dictionary = dados[i]
		var vaca := MODELO.instantiate() as Node3D
		vaca.name = "Vaca%02d" % (i + 1)
		var escala := tamanho * (0.9 + 0.2 * fposmod(i * 0.618, 1.0))
		vaca.transform = Transform3D(Basis(Vector3.UP, d["giro"]).scaled(Vector3.ONE * escala), Vector3(d["x"], d["y"] - 0.05, d["z"]))
		add_child(vaca)
		for malha in vaca.find_children("*", "MeshInstance3D", true, false):
			(malha as MeshInstance3D).visibility_range_end = 160.0
		var forma := CollisionShape3D.new()
		var caixa := BoxShape3D.new()
		caixa.size = Vector3(0.5, 0.75, 1.0) * escala
		forma.shape = caixa
		forma.transform = Transform3D(vaca.transform.basis.orthonormalized(), vaca.position + Vector3(0, 0.37 * escala, 0))
		corpo.add_child(forma)
		var esqueleto := vaca.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
		_vacas.append({
			"esqueleto": esqueleto,
			"pescoco": esqueleto.find_bone("tripo__Spine_1"),
			"cabeca": esqueleto.find_bone("tripo__Head_0"),
			"rabo": esqueleto.find_bone("bone_25"),
			"fase": randf() * TAU,
			"comendo": randf() < 0.8,
			"tempo": randf_range(2.0, 9.0),
			"descida": 1.0,
			"olhar": 0.0,
			"alvo_olhar": 0.0,
		})


func _process(delta: float) -> void:
	var agora := Time.get_ticks_msec() / 1000.0
	for v in _vacas:
		v["tempo"] -= delta
		if v["tempo"] <= 0.0:
			v["comendo"] = randf() < 0.75
			v["tempo"] = randf_range(5.0, 14.0) if v["comendo"] else randf_range(2.5, 5.0)
			v["alvo_olhar"] = 0.0 if v["comendo"] else randf_range(-0.6, 0.6)
		v["descida"] = move_toward(v["descida"], 1.0 if v["comendo"] else 0.0, delta * 0.7)
		v["olhar"] = lerpf(v["olhar"], v["alvo_olhar"], delta * 1.5)
		var t: float = agora + v["fase"]
		var descida := smoothstep(0.0, 1.0, v["descida"])
		# Mastigar: a cabeça sobe e desce um pouco enquanto arranca o capim.
		var mastiga := sin(t * 5.0) * 0.06 * descida
		_girar(v["esqueleto"], v["pescoco"], Vector3.RIGHT, 0.35 * descida)
		_girar(v["esqueleto"], v["cabeca"], Vector3.RIGHT, 0.85 * descida + mastiga, Vector3.UP, v["olhar"])
		_girar(v["esqueleto"], v["rabo"], Vector3.UP, sin(t * 1.7) * 0.35 + sin(t * 4.3) * 0.08)


## Gira o osso em torno de eixos do modelo (frente = +Z), a partir da pose de descanso.
func _girar(esqueleto: Skeleton3D, osso: int, eixo: Vector3, angulo: float, eixo2 := Vector3.ZERO, angulo2 := 0.0) -> void:
	if osso < 0:
		return
	var pai := esqueleto.get_bone_parent(osso)
	var global_pai := esqueleto.get_bone_global_pose(pai).basis if pai >= 0 else Basis()
	var descanso := esqueleto.get_bone_rest(osso).basis
	var giro := Basis(eixo, angulo)
	if angulo2 != 0.0:
		giro = Basis(eixo2, angulo2) * giro
	var global_alvo := giro * (global_pai * descanso)
	esqueleto.set_bone_pose_rotation(osso, (global_pai.inverse() * global_alvo).get_rotation_quaternion())
