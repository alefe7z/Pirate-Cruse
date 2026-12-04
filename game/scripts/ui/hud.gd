class_name HUD
extends CanvasLayer
## All UI, built in code: bars, quest tracker, minimap, compass, toasts,
## boss bar, NPC dialog + shop, inventory, pause/help/title screens.

var root: Control
var hp_bar: ProgressBar
var st_bar: ProgressBar
var xp_bar: ProgressBar
var hp_text: Label
var level_label: Label
var gold_label: Label
var time_label: Label
var quest_title: Label
var quest_body: Label
var prompt: Label
var toasts: VBoxContainer
var boss_box: VBoxContainer
var boss_bar: ProgressBar
var boss_name: Label
var death_label: Label
var dialog: PanelContainer
var dialog_title: Label
var dialog_text: Label
var dialog_buttons: VBoxContainer
var inventory: PanelContainer
var inv_stats: Label
var inv_list: VBoxContainer
var pause_menu: PanelContainer
var help_panel: PanelContainer
var title_screen: Control
var _hp_display := 1.0
var _boss: Node = null
var _npc: Node = null

const GOLD := Color(1.0, 0.84, 0.35)
const INK := Color(0.07, 0.05, 0.1)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	layer = 10
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.theme = _make_theme()
	add_child(root)
	_build_status()
	_build_quest()
	_build_misc()
	_build_dialog()
	_build_inventory()
	_build_pause()
	_build_help()
	_build_title()
	GameState.stats_changed.connect(_refresh_stats)
	GameState.quest_changed.connect(_refresh_quest)
	GameState.inventory_changed.connect(_refresh_inventory)
	GameState.message.connect(toast)
	_refresh_stats()
	_refresh_quest()
	if "--autotest" in OS.get_cmdline_user_args():
		_start_game(false)
		var t: Node = load("res://tests/autotest.gd").new()
		add_child(t)
	else:
		_open_title()


# ------------------------------------------------------------------ theme
func _box(bg: Color, border := INK, radius := 8, bw := 3) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(10)
	return s


func _make_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 18
	t.set_stylebox("panel", "PanelContainer", _box(Color(0.12, 0.09, 0.14, 0.9), Color(0.85, 0.7, 0.4), 12))
	t.set_stylebox("normal", "Button", _box(Color(0.25, 0.17, 0.12), INK, 8))
	t.set_stylebox("hover", "Button", _box(Color(0.45, 0.3, 0.16), GOLD, 8))
	t.set_stylebox("pressed", "Button", _box(Color(0.6, 0.42, 0.2), GOLD, 8))
	t.set_stylebox("focus", "Button", _box(Color(0.45, 0.3, 0.16), GOLD, 8))
	t.set_stylebox("disabled", "Button", _box(Color(0.2, 0.18, 0.18), INK, 8))
	t.set_color("font_color", "Button", Color(1, 0.95, 0.85))
	t.set_color("font_color", "Label", Color(1, 0.97, 0.9))
	t.set_color("font_outline_color", "Label", INK)
	t.set_constant("outline_size", "Label", 6)
	return t


func _bar(fill: Color, w: float, h: float) -> ProgressBar:
	var b := ProgressBar.new()
	b.custom_minimum_size = Vector2(w, h)
	b.show_percentage = false
	b.add_theme_stylebox_override("background", _box(Color(0.1, 0.07, 0.1, 0.85), INK, 6, 3))
	var f := _box(fill, INK, 6, 3)
	f.set_content_margin_all(0)
	b.add_theme_stylebox_override("fill", f)
	return b


func _label(text: String, size := 18, color := Color(1, 0.97, 0.9)) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


# ------------------------------------------------------------------ build
func _build_status() -> void:
	var box := VBoxContainer.new()
	box.position = Vector2(24, 20)
	box.add_theme_constant_override("separation", 6)
	root.add_child(box)
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 14)
	level_label = _label("Nv 1", 26, GOLD)
	gold_label = _label("0", 22, GOLD)
	time_label = _label("", 18, Color(0.8, 0.9, 1))
	top.add_child(level_label)
	top.add_child(_label("Ouro:", 20))
	top.add_child(gold_label)
	top.add_child(time_label)
	box.add_child(top)
	var hp_holder := Control.new()
	hp_holder.custom_minimum_size = Vector2(340, 26)
	hp_bar = _bar(Color(0.86, 0.2, 0.26), 340, 26)
	hp_holder.add_child(hp_bar)
	hp_text = _label("", 15)
	hp_text.position = Vector2(12, 1)
	hp_holder.add_child(hp_text)
	box.add_child(hp_holder)
	st_bar = _bar(Color(0.35, 0.85, 0.4), 280, 14)
	box.add_child(st_bar)

	xp_bar = _bar(Color(0.35, 0.65, 1.0), 10, 10)
	xp_bar.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	xp_bar.offset_top = -14
	xp_bar.offset_bottom = -4
	xp_bar.offset_left = 220
	xp_bar.offset_right = -220
	root.add_child(xp_bar)


func _build_quest() -> void:
	var panel := PanelContainer.new()
	panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	panel.offset_left = -330
	panel.offset_right = -24
	panel.offset_top = 250
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_theme_stylebox_override("panel", _box(Color(0.08, 0.06, 0.1, 0.6), Color(0.85, 0.7, 0.4, 0.6), 10, 2))
	var v := VBoxContainer.new()
	quest_title = _label("", 19, GOLD)
	quest_body = _label("", 16)
	quest_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	quest_body.custom_minimum_size.x = 280
	v.add_child(quest_title)
	v.add_child(quest_body)
	panel.add_child(v)
	root.add_child(panel)

	var mm := Minimap.new()
	mm.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	mm.offset_left = -234
	mm.offset_right = -24
	mm.offset_top = 24
	mm.offset_bottom = 234
	root.add_child(mm)

	var compass := Compass.new()
	compass.set_anchors_preset(Control.PRESET_CENTER_TOP)
	compass.offset_left = -230
	compass.offset_right = 230
	compass.offset_top = 14
	compass.offset_bottom = 48
	root.add_child(compass)


func _build_misc() -> void:
	prompt = _label("", 22, Color(1, 1, 1))
	prompt.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	prompt.offset_left = -300
	prompt.offset_right = 300
	prompt.offset_top = -120
	prompt.offset_bottom = -90
	root.add_child(prompt)

	toasts = VBoxContainer.new()
	toasts.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	toasts.offset_left = 24
	toasts.offset_top = -330
	toasts.offset_bottom = -40
	toasts.offset_right = 520
	toasts.alignment = BoxContainer.ALIGNMENT_END
	toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(toasts)

	boss_box = VBoxContainer.new()
	boss_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	boss_box.offset_left = -320
	boss_box.offset_right = 320
	boss_box.offset_top = 64
	boss_name = _label("", 24, Color(1, 0.75, 0.6))
	boss_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	boss_bar = _bar(Color(0.75, 0.15, 0.3), 640, 22)
	boss_box.add_child(boss_name)
	boss_box.add_child(boss_bar)
	boss_box.visible = false
	root.add_child(boss_box)

	death_label = _label("VOCÊ FOI DERROTADO", 64, Color(1, 0.3, 0.25))
	death_label.set_anchors_preset(Control.PRESET_CENTER)
	death_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	death_label.offset_left = -500
	death_label.offset_right = 500
	death_label.offset_top = -40
	death_label.add_theme_constant_override("outline_size", 14)
	death_label.visible = false
	root.add_child(death_label)

	var hint := _label("F1: Controles", 15, Color(1, 1, 1, 0.6))
	hint.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	hint.offset_left = -150
	hint.offset_top = -40
	root.add_child(hint)


func _center_panel(w: float, h: float) -> PanelContainer:
	var p := PanelContainer.new()
	p.set_anchors_preset(Control.PRESET_CENTER)
	p.offset_left = -w * 0.5
	p.offset_right = w * 0.5
	p.offset_top = -h * 0.5
	p.offset_bottom = h * 0.5
	p.visible = false
	root.add_child(p)
	return p


func _build_dialog() -> void:
	dialog = PanelContainer.new()
	dialog.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	dialog.offset_left = -420
	dialog.offset_right = 420
	dialog.offset_top = -330
	dialog.offset_bottom = -40
	dialog.visible = false
	root.add_child(dialog)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	dialog_title = _label("", 26, GOLD)
	dialog_text = _label("", 19)
	dialog_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	dialog_text.custom_minimum_size.x = 780
	dialog_buttons = VBoxContainer.new()
	v.add_child(dialog_title)
	v.add_child(dialog_text)
	v.add_child(dialog_buttons)
	dialog.add_child(v)


func _build_inventory() -> void:
	inventory = _center_panel(720, 480)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 24)
	var left := VBoxContainer.new()
	left.add_child(_label("Personagem", 26, GOLD))
	inv_stats = _label("", 18)
	left.add_child(inv_stats)
	left.custom_minimum_size.x = 260
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_child(_label("Inventário", 26, GOLD))
	inv_list = VBoxContainer.new()
	inv_list.add_theme_constant_override("separation", 6)
	right.add_child(inv_list)
	var close := Button.new()
	close.text = "Fechar [Tab]"
	close.pressed.connect(_close_all)
	right.add_child(close)
	h.add_child(left)
	h.add_child(right)
	inventory.add_child(h)


func _build_pause() -> void:
	pause_menu = _center_panel(360, 400)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	var t := _label("Pausado", 34, GOLD)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	for pair in [["Continuar", _close_all], ["Salvar jogo (F5)", GameState.save_game],
			["Carregar jogo (F9)", func(): GameState.load_game(); _close_all()],
			["Controles (F1)", func(): _show(help_panel)], ["Sair", func(): get_tree().quit()]]:
		var b := Button.new()
		b.text = pair[0]
		b.custom_minimum_size.y = 44
		b.pressed.connect(pair[1])
		v.add_child(b)
	pause_menu.add_child(v)


func _build_help() -> void:
	help_panel = _center_panel(620, 560)
	var v := VBoxContainer.new()
	v.add_child(_label("Controles", 30, GOLD))
	var txt := """WASD / Analógico — Mover
Mouse / Analógico direito — Câmera   (roda: zoom)
Shift — Correr          Espaço — Pular
Ctrl ou C — Esquiva (rolamento com invencibilidade)
Botão esquerdo — Ataque (combo de 3 golpes)
Botão direito — Ataque giratório (gasta stamina)
Q — Travar mira no inimigo
E — Interagir / falar / abrir baú / embarcar
1 — Poção de vida      2 — Rum
Tab ou I — Inventário   Esc — Pausa
F5 — Salvar   F9 — Carregar

Dica: inimigos brilham em laranja antes de atacar.
Esquive na hora certa e contra-ataque!"""
	var l := _label(txt, 18)
	v.add_child(l)
	var b := Button.new()
	b.text = "Fechar"
	b.pressed.connect(_close_help)
	v.add_child(b)
	help_panel.add_child(v)


func _build_title() -> void:
	title_screen = ColorRect.new()
	(title_screen as ColorRect).color = Color(0.03, 0.05, 0.1, 0.55)
	title_screen.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(title_screen)
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_CENTER)
	v.offset_left = -300
	v.offset_right = 300
	v.offset_top = -200
	v.offset_bottom = 200
	v.add_theme_constant_override("separation", 14)
	var t := _label("PIRATE CRUSE", 84, GOLD)
	t.add_theme_constant_override("outline_size", 22)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var s := _label("Um RPG de ação em mundo aberto nos sete mares", 20)
	s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	v.add_child(s)
	var b1 := Button.new()
	b1.text = "Novo Jogo"
	b1.custom_minimum_size.y = 52
	b1.pressed.connect(_start_game.bind(false))
	v.add_child(b1)
	var b2 := Button.new()
	b2.text = "Continuar"
	b2.custom_minimum_size.y = 52
	b2.disabled = not GameState.has_save()
	b2.pressed.connect(_start_game.bind(true))
	v.add_child(b2)
	title_screen.add_child(v)


func _close_help() -> void:
	help_panel.visible = false
	if not _any_open():
		_close_all()


# ------------------------------------------------------------------ flow
func _open_title() -> void:
	title_screen.visible = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _start_game(load_save: bool) -> void:
	title_screen.visible = false
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if load_save:
		GameState.load_game()
	else:
		toast("Fale com o Velho Barba perto do cais. [E]", GOLD)


func _any_open() -> bool:
	return dialog.visible or inventory.visible or pause_menu.visible or help_panel.visible or title_screen.visible


func _show(panel: Control) -> void:
	panel.visible = true
	get_tree().paused = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _close_all() -> void:
	dialog.visible = false
	inventory.visible = false
	pause_menu.visible = false
	help_panel.visible = false
	if title_screen.visible:
		return
	get_tree().paused = false
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _input(event: InputEvent) -> void:
	if title_screen.visible:
		return
	if event.is_action_pressed("pause"):
		if _any_open():
			_close_all()
		else:
			_show(pause_menu)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("inventory"):
		if inventory.visible:
			_close_all()
		elif not _any_open():
			_refresh_inventory()
			_show(inventory)
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("help"):
		if help_panel.visible:
			help_panel.visible = false
			if not _any_open():
				_close_all()
		else:
			_show(help_panel)
	elif event.is_action_pressed("save") and not _any_open():
		GameState.save_game()
	elif event.is_action_pressed("load") and not _any_open():
		GameState.load_game()
	elif event is InputEventMouseButton and event.pressed and not _any_open() and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED


func _process(delta: float) -> void:
	var p: Player = GameState.player
	if p == null:
		return
	if p.interact_target and is_instance_valid(p.interact_target) and not _any_open():
		prompt.text = p.interact_target.get_prompt()
	else:
		prompt.text = ""
	# smooth HP bar
	_hp_display = lerpf(_hp_display, GameState.hp / GameState.max_hp(), 1.0 - exp(-10.0 * delta))
	hp_bar.value = _hp_display * 100.0
	st_bar.value = GameState.stamina / GameState.max_stamina() * 100.0
	time_label.text = GameState.world.time_string()
	if _boss and is_instance_valid(_boss):
		boss_bar.value = lerpf(boss_bar.value, _boss.hp / _boss.max_hp * 100.0, 1.0 - exp(-8.0 * delta))


# ------------------------------------------------------------------ refresh
func _refresh_stats() -> void:
	level_label.text = "Nv %d" % GameState.level
	gold_label.text = str(GameState.gold)
	hp_text.text = "%d / %d" % [int(GameState.hp), int(GameState.max_hp())]
	xp_bar.value = float(GameState.xp) / GameState.xp_to_next() * 100.0
	if inventory and inventory.visible:
		_refresh_inventory()


func _refresh_quest() -> void:
	var q := GameState.current_quest()
	if q.is_empty():
		quest_title.text = "Lenda dos Mares"
		quest_body.text = "Todas as missões concluídas! Explore à vontade."
	elif not GameState.quest_active:
		quest_title.text = "Nova missão disponível"
		quest_body.text = "Fale com o Velho Barba no cais."
	elif GameState.quest_complete():
		quest_title.text = q.title + " ✓"
		quest_body.text = "Volte ao Velho Barba para a recompensa."
	else:
		quest_title.text = q.title
		quest_body.text = "%s\n%d / %d" % [q.desc, GameState.quest_progress, int(q.count)]


func _refresh_inventory() -> void:
	inv_stats.text = "Nível: %d\nXP: %d / %d\nVida: %d / %d\nStamina: %d\nAtaque: %d\nDefesa: %d\nOuro: %d\nArma: %s" % [
		GameState.level, GameState.xp, GameState.xp_to_next(), int(GameState.hp), int(GameState.max_hp()),
		int(GameState.max_stamina()), int(GameState.attack_power()), int(GameState.defense()), GameState.gold,
		GameState.ITEMS[GameState.weapon].name]
	for c in inv_list.get_children():
		c.queue_free()
	for id in GameState.inventory:
		var n := int(GameState.inventory[id])
		if n <= 0:
			continue
		var it: Dictionary = GameState.ITEMS[id]
		var row := HBoxContainer.new()
		var l := _label("%s  x%d\n%s" % [it.name, n, it.desc], 16)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		var b := Button.new()
		if it.has("weapon"):
			b.text = "Equipado" if GameState.weapon == id else "Equipar"
			b.disabled = GameState.weapon == id
		else:
			b.text = "Usar"
		b.custom_minimum_size = Vector2(110, 40)
		b.pressed.connect(func(): GameState.use_item(id); _refresh_inventory())
		row.add_child(b)
		inv_list.add_child(row)


# ------------------------------------------------------------------ toasts / boss / death
func toast(text: String, color := Color.WHITE) -> void:
	var l := _label(text, 20, color)
	toasts.add_child(l)
	if toasts.get_child_count() > 7:
		toasts.get_child(0).queue_free()
	l.modulate.a = 0.0
	var tw := l.create_tween()
	tw.tween_property(l, "modulate:a", 1.0, 0.2)
	tw.tween_interval(3.5)
	tw.tween_property(l, "modulate:a", 0.0, 0.6)
	tw.tween_callback(l.queue_free)


func show_boss(b: Node) -> void:
	_boss = b
	boss_name.text = b.cfg.name
	boss_bar.value = b.hp / b.max_hp * 100.0
	boss_box.visible = true


func update_boss(_b: Node) -> void:
	pass


func hide_boss() -> void:
	_boss = null
	boss_box.visible = false


func show_death() -> void:
	death_label.visible = true
	death_label.modulate.a = 0.0
	death_label.create_tween().tween_property(death_label, "modulate:a", 1.0, 0.6)


func hide_death() -> void:
	death_label.visible = false


# ------------------------------------------------------------------ dialog
func open_dialog(npc: Node) -> void:
	_npc = npc
	_show(dialog)
	_dialog_main()


func _clear_buttons() -> void:
	for c in dialog_buttons.get_children():
		c.queue_free()


func _button(text: String, cb: Callable) -> void:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size.y = 40
	b.pressed.connect(cb)
	dialog_buttons.add_child(b)


func _dialog_main() -> void:
	_clear_buttons()
	dialog_title.text = _npc.display_name
	var q := GameState.current_quest()
	if q.is_empty():
		dialog_text.text = "Arr! Você derrotou o Capitão Ossudo! Seu nome será cantado em todas as tavernas dos sete mares."
	elif not GameState.quest_active:
		dialog_text.text = "Ahoy, marujo! Tenho um trabalho pra você:\n\n%s — %s\n\nRecompensa: %d de ouro, %d XP e %s." % [
			q.title, q.desc, int(q.gold), int(q.xp), GameState.ITEMS[q.item].name]
		_button("Aceitar missão", func(): GameState.accept_quest(); _close_all())
	elif GameState.quest_complete():
		dialog_text.text = "Excelente trabalho! Aqui está sua recompensa, como prometido."
		_button("Receber recompensa", func(): GameState.turn_in_quest(); _dialog_main())
	else:
		dialog_text.text = "Ainda não terminou? %s\nProgresso: %d / %d\n\nDica: pegue o navio no cais para viajar entre as ilhas!" % [
			q.desc, GameState.quest_progress, int(q.count)]
	_button("Loja", _dialog_shop)
	_button("Até mais", _close_all)


func _dialog_shop() -> void:
	_clear_buttons()
	dialog_text.text = "O que vai levar? Você tem %d de ouro." % GameState.gold
	for id in ["potion", "rum", "cutlass_steel", "cutlass_gold"]:
		var it: Dictionary = GameState.ITEMS[id]
		_button("%s — %d ouro  (%s)" % [it.name, int(it.price), it.desc], func(): GameState.buy(id); _dialog_shop())
	_button("Voltar", _dialog_main)
