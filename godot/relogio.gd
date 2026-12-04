extends Node
## Ciclo de dia e noite (autoload "Relogio").
##
## Guarda a hora do mundo entre as cenas e, em cada cena, comanda o nó "Sol"
## (DirectionalLight3D), cria a luz da lua e ajusta o "Ambiente"
## (WorldEnvironment). Os shaders leem as variáveis globais definidas em
## project.godot: noite, crepusculo, luz_do_dia, direcao_da_luz,
## direcao_do_sol, direcao_da_lua e giro_das_estrelas.
##
## Segure T para acelerar o tempo.

## Começa no fim de tarde (16h30): sol baixo, sombras longas.
@export var hora := 16.5
@export var minutos_por_dia := 16.0
@export var aceleracao := 90.0
## Giro do mundo em torno do navio (definido pela navegação).
var giro := 0.0
## Estado do navio guardado ao desembarcar numa ilha (posição, rumo).
var navio := {}
## Maré: nível da água em metros (duas preamares por dia).
var mare := 0.0
@export var amplitude_da_mare := 0.9
## Estado do mar: 0.55 (calmaria) até 1.7 (mar agitado), muda devagar ao acaso.
var agitacao := 1.0
var tempo_do_mar := 0.0
var _ruido_do_mar := FastNoiseLite.new()

const AZIMUTE := deg_to_rad(-42.0)
const INCLINACAO := 0.42

var _cena: Node
var _sol: DirectionalLight3D
var _lua: DirectionalLight3D
var _ambiente: Environment
var _energia_do_sol := 1.0
var _relogio: Label
var _painel: CanvasLayer


func _ready() -> void:
	_ruido_do_mar.seed = randi()
	_ruido_do_mar.frequency = 0.35
	_painel = CanvasLayer.new()
	_painel.layer = 5
	add_child(_painel)
	_relogio = Label.new()
	_relogio.anchor_left = 1.0
	_relogio.anchor_right = 1.0
	_relogio.offset_left = -420.0
	_relogio.offset_right = -22.0
	_relogio.offset_top = 18.0
	_relogio.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_relogio.add_theme_font_size_override("font_size", 20)
	_relogio.add_theme_color_override("font_color", Color(1, 0.97, 0.88))
	_relogio.add_theme_color_override("font_outline_color", Color(0.03, 0.05, 0.09, 0.9))
	_relogio.add_theme_constant_override("outline_size", 6)
	_relogio.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_painel.add_child(_relogio)


func _process(delta: float) -> void:
	var cena := get_tree().current_scene
	if cena != _cena:
		_preparar(cena)
	var ritmo := aceleracao if Input.is_action_pressed("acelerar_tempo") else 1.0
	hora = fposmod(hora + delta * ritmo * 24.0 / (minutos_por_dia * 60.0), 24.0)
	mare = sin((hora - 3.0) / 12.42 * TAU) * amplitude_da_mare
	# Um dia de jogo percorre alguns "climas" do mar.
	var dias := Time.get_ticks_msec() / 1000.0 / (minutos_por_dia * 60.0) + hora / 24.0
	agitacao = clampf(1.05 + _ruido_do_mar.get_noise_1d(dias * 6.0) * 1.1, 0.55, 1.7)
	tempo_do_mar = fmod(tempo_do_mar + delta, 3600.0)
	RenderingServer.global_shader_parameter_set("agitacao", agitacao)
	RenderingServer.global_shader_parameter_set("tempo_do_mar", tempo_do_mar)
	if _cena:
		var mar := _cena.get_node_or_null("Mar") as Node3D
		if mar and _cena.name != "NavioInterativo":
			mar.position.y = mare
	_aplicar()


func _preparar(cena: Node) -> void:
	_cena = cena
	_sol = null
	_lua = null
	_ambiente = null
	if cena == null:
		return
	_sol = cena.get_node_or_null("Sol") as DirectionalLight3D
	var mundo := cena.get_node_or_null("Ambiente") as WorldEnvironment
	if mundo:
		_ambiente = mundo.environment
	if _sol:
		_energia_do_sol = _sol.light_energy
		# Sombras em 4 cascatas cobrindo a vila inteira, sem corte seco.
		_sol.shadow_enabled = true
	if _sol and cena.name != "NavioInterativo":
		_sol.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		_sol.directional_shadow_max_distance = 180.0
		_sol.directional_shadow_blend_splits = true
		_sol.directional_shadow_fade_start = 0.75
	if _sol:
		_lua = DirectionalLight3D.new()
		_lua.name = "Lua"
		_lua.shadow_enabled = true
		_lua.shadow_bias = _sol.shadow_bias
		_lua.directional_shadow_max_distance = _sol.directional_shadow_max_distance
		_lua.light_color = Color(0.58, 0.68, 1.0)
		cena.add_child(_lua)
	get_tree().call_group("acende_a_noite", "set", "visible", false)


## Direção (para onde a luz vem) do sol na hora dada, já com o giro do mundo.
func direcao_do_sol(h: float) -> Vector3:
	var angulo := (h - 6.0) / 24.0 * TAU
	var d := Vector3(cos(angulo), sin(angulo), INCLINACAO).normalized()
	return d.rotated(Vector3.UP, AZIMUTE + PI * 0.5 + giro)


func _aplicar() -> void:
	var sol := direcao_do_sol(hora)
	var lua := (-sol + Vector3(0.0, 0.35, 0.0)).normalized().rotated(Vector3.UP, 0.5)
	var altura := sol.y
	var dia := smoothstep(-0.10, 0.22, altura)
	var noite := 1.0 - smoothstep(-0.26, -0.03, altura)
	var crepusculo := clampf(1.0 - absf(altura + 0.03) / 0.28, 0.0, 1.0)

	var tom_dia := Color(1, 1, 1)
	var tom_crep := Color(1.0, 0.72, 0.58)
	var tom_noite := Color(0.27, 0.34, 0.60)
	var luz := tom_noite.lerp(tom_dia, dia).lerp(tom_crep, crepusculo * 0.65)

	RenderingServer.global_shader_parameter_set("noite", noite)
	RenderingServer.global_shader_parameter_set("crepusculo", crepusculo)
	RenderingServer.global_shader_parameter_set("luz_do_dia", luz)
	RenderingServer.global_shader_parameter_set("direcao_do_sol", sol)
	RenderingServer.global_shader_parameter_set("direcao_da_lua", lua)
	RenderingServer.global_shader_parameter_set("direcao_da_luz", sol if altura > -0.04 else lua)
	RenderingServer.global_shader_parameter_set("giro_das_estrelas", hora / 24.0 * TAU + giro)

	if is_instance_valid(_sol):
		_sol.look_at_from_position(Vector3.ZERO, -sol if altura > -0.2 else Vector3.DOWN, Vector3.UP if absf(sol.y) < 0.99 else Vector3.FORWARD)
		_sol.light_energy = _energia_do_sol * smoothstep(-0.03, 0.18, altura)
		_sol.light_color = Color(1.0, 0.52, 0.30).lerp(Color(1.0, 0.93, 0.80), smoothstep(0.02, 0.38, altura))
		_sol.visible = altura > -0.05
	if is_instance_valid(_lua):
		_lua.look_at_from_position(Vector3.ZERO, -lua, Vector3.UP)
		_lua.light_energy = 0.42 * noite * smoothstep(0.0, 0.15, lua.y)
		_lua.visible = _lua.light_energy > 0.01
	if _ambiente:
		var ambiente_dia := Color(0.72, 0.80, 0.86)
		var ambiente_noite := Color(0.16, 0.22, 0.46)
		_ambiente.ambient_light_color = ambiente_noite.lerp(ambiente_dia, dia).lerp(Color(0.86, 0.62, 0.55), crepusculo * 0.5)
		_ambiente.ambient_light_energy = lerpf(0.36, 0.51, dia)
		_ambiente.fog_light_color = Color(0.07, 0.10, 0.20).lerp(Color(0.64, 0.75, 0.78), dia).lerp(Color(0.92, 0.62, 0.50), crepusculo * 0.6)
		_ambiente.adjustment_enabled = true
		_ambiente.adjustment_saturation = lerpf(1.0, 1.1, dia)
		_ambiente.adjustment_contrast = 1.06
		_ambiente.glow_enabled = true
		_ambiente.glow_intensity = lerpf(0.35, 1.1, noite)
		_ambiente.glow_bloom = lerpf(0.04, 0.08, noite)
		_ambiente.glow_hdr_threshold = lerpf(1.2, 0.85, noite)

	var acesas := noite > 0.35
	for no in get_tree().get_nodes_in_group("acende_a_noite"):
		no.visible = acesas

	var minuto := int(hora * 60.0) % 60
	var icone := "☾" if noite > 0.5 else "☀"
	var estado := "calmaria" if agitacao < 0.8 else ("mar agitado" if agitacao > 1.35 else "mar normal")
	var sentido := "enchente" if cos((hora - 3.0) / 12.42 * TAU) > 0.0 else "vazante"
	_relogio.text = "%s  %02d:%02d\nmaré %+.1f m (%s) · %s" % [icone, int(hora), minuto, mare, sentido, estado]
	_painel.visible = _cena != null and _cena.name != "T"


## F12 salva um print da tela em user://prints (veja o caminho no aviso).
func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("capturar_tela") and not event.is_echo():
		_painel.visible = false
		await RenderingServer.frame_post_draw
		var imagem := get_viewport().get_texture().get_image()
		_painel.visible = true
		DirAccess.make_dir_recursive_absolute("user://prints")
		var nome := "user://prints/print_%s.png" % Time.get_datetime_string_from_system().replace(":", "-")
		imagem.save_png(nome)
		_avisar("Print salvo em " + ProjectSettings.globalize_path(nome))


func _avisar(texto: String) -> void:
	var aviso := Label.new()
	aviso.text = texto
	aviso.position = Vector2(22, 760)
	aviso.add_theme_font_size_override("font_size", 16)
	aviso.add_theme_color_override("font_color", Color(1, 0.97, 0.88))
	aviso.add_theme_color_override("font_outline_color", Color(0.03, 0.05, 0.09, 0.9))
	aviso.add_theme_constant_override("outline_size", 6)
	_painel.add_child(aviso)
	get_tree().create_timer(3.0).timeout.connect(aviso.queue_free)
