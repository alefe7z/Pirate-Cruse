extends Node
## Som do mar (autoload "SomDoMar").
##
## Dois loops (tools/audio/gerar_som_do_mar.py):
##  - mar_aberto: marulho grave, mais alto com o mar agitado (Relogio.agitacao);
##  - praia: ondas quebrando, que crescem perto da costa de Foosha.
## No navio a distância é a do navio até a ilha; na vila, a do visitante até o centro.

const ILHA := preload("res://ilha_foosha.gd")
const RAIO_DA_PRAIA_NA_VILA := 118.0

var _aberto := AudioStreamPlayer.new()
var _praia := AudioStreamPlayer.new()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for par in [[_aberto, "res://assets/audio/mar_aberto.wav"], [_praia, "res://assets/audio/praia.wav"]]:
		var tocador: AudioStreamPlayer = par[0]
		var som := (load(par[1]) as AudioStreamWAV).duplicate() as AudioStreamWAV
		som.loop_mode = AudioStreamWAV.LOOP_FORWARD
		som.loop_begin = 0
		som.loop_end = int(som.get_length() * som.mix_rate)
		tocador.stream = som
		tocador.volume_db = -80.0
		add_child(tocador)
		tocador.play()


func _process(delta: float) -> void:
	var cena := get_tree().current_scene
	var aberto := 0.0
	var praia := 0.0
	if cena and cena.name == "NavioInterativo":
		var nav := cena.find_child("Navegacao", true, false)
		var posicao: Vector2 = nav.get("posicao") if nav else Vector2.ZERO
		var ate_a_costa := posicao.distance_to(ILHA.CENTRO) - ILHA.RAIO_DA_COSTA
		aberto = 0.75 + 0.25 * clampf((Relogio.agitacao - 0.55) / 1.15, 0.0, 1.0)
		praia = 1.0 - smoothstep(10.0, 140.0, ate_a_costa)
		praia = maxf(praia, 0.35 * (1.0 - smoothstep(0.0, 260.0, posicao.length())))  # cais de partida
	elif cena:
		var visitante := cena.get_node_or_null("Visitante") as Node3D
		if visitante:
			var d := Vector2(visitante.global_position.x, visitante.global_position.z).length()
			praia = smoothstep(45.0, RAIO_DA_PRAIA_NA_VILA, d)
			aberto = 0.15 + 0.35 * praia
	_suavizar(_aberto, aberto, delta)
	_suavizar(_praia, praia, delta)


func _suavizar(tocador: AudioStreamPlayer, alvo: float, delta: float) -> void:
	var atual := db_to_linear(tocador.volume_db)
	tocador.volume_db = linear_to_db(maxf(lerpf(atual, alvo * 0.8, clampf(delta * 1.5, 0.0, 1.0)), 0.0001))
