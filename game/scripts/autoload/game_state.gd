extends Node
## Global RPG state: stats, inventory, gold, quests, save/load and input map.

signal stats_changed
signal inventory_changed
signal quest_changed
signal message(text: String, color: Color)
signal leveled_up(level: int)

const SAVE_PATH := "user://savegame.json"

const ITEMS := {
	"potion": {"name": "Poção de Vida", "desc": "Recupera 50 de vida.", "price": 25, "heal": 50},
	"rum": {"name": "Garrafa de Rum", "desc": "Recupera 25 de vida e toda a stamina.", "price": 15, "heal": 25},
	"cutlass_iron": {"name": "Sabre de Ferro", "desc": "Arma inicial. +0 ataque.", "price": 0, "weapon": 0},
	"cutlass_steel": {"name": "Sabre de Aço", "desc": "+8 ataque.", "price": 200, "weapon": 8},
	"cutlass_gold": {"name": "Sabre Dourado", "desc": "+18 ataque.", "price": 600, "weapon": 18},
}

const QUESTS := [
	{"id": "bones", "title": "Ossos no Caminho", "desc": "Derrote 5 esqueletos na Ilha da Floresta (oeste).",
		"type": "kill", "target": "skeleton", "count": 5, "gold": 100, "xp": 150, "item": "potion"},
	{"id": "crabs", "title": "Caranguejos Gigantes", "desc": "Derrote 6 caranguejos na Praia Rubra (nordeste).",
		"type": "kill", "target": "crab", "count": 6, "gold": 120, "xp": 200, "item": "rum"},
	{"id": "chests", "title": "Tesouros Perdidos", "desc": "Abra 4 baús de tesouro espalhados pelo mundo.",
		"type": "chest", "target": "", "count": 4, "gold": 250, "xp": 300, "item": "cutlass_steel"},
	{"id": "captain", "title": "O Capitão Ossudo", "desc": "Derrote o Capitão Ossudo na Ilha da Caveira (sul).",
		"type": "kill", "target": "captain", "count": 1, "gold": 1000, "xp": 1000, "item": "cutlass_gold"},
]

var level := 1
var xp := 0
var gold := 50
var hp := 100.0
var stamina := 100.0
var weapon := "cutlass_iron"
var inventory := {"potion": 3, "rum": 1, "cutlass_iron": 1}
var quest_index := 0          # index of the current quest in QUESTS
var quest_progress := 0
var quest_active := false     # accepted but not turned in
var opened_chests: Array = []
var kills := {}

var world: Node = null        # set by World
var player: Node = null       # set by Player
var paused_by_ui := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_input()


# ------------------------------------------------------------------ stats
func max_hp() -> float:
	return 100.0 + 20.0 * (level - 1)


func max_stamina() -> float:
	return 100.0 + 5.0 * (level - 1)


func attack_power() -> float:
	return 10.0 + 3.0 * (level - 1) + float(ITEMS[weapon].get("weapon", 0))


func defense() -> float:
	return 2.0 * (level - 1)


func xp_to_next() -> int:
	return 100 + (level - 1) * 75


func add_xp(amount: int) -> void:
	xp += amount
	notify("+%d XP" % amount, Color(0.6, 0.85, 1.0))
	while xp >= xp_to_next():
		xp -= xp_to_next()
		level += 1
		hp = max_hp()
		stamina = max_stamina()
		notify("Subiu para o nível %d!" % level, Color(1.0, 0.85, 0.3))
		leveled_up.emit(level)
	stats_changed.emit()


func add_gold(amount: int) -> void:
	gold += amount
	stats_changed.emit()


func damage_player(amount: float) -> float:
	var dealt: float = max(1.0, amount - defense())
	hp = max(0.0, hp - dealt)
	stats_changed.emit()
	return dealt


func heal(amount: float) -> void:
	hp = min(max_hp(), hp + amount)
	stats_changed.emit()


# ------------------------------------------------------------------ inventory
func add_item(id: String, count := 1) -> void:
	inventory[id] = int(inventory.get(id, 0)) + count
	notify("+%d %s" % [count, ITEMS[id].name], Color(0.8, 1.0, 0.7))
	inventory_changed.emit()


func use_item(id: String) -> bool:
	if int(inventory.get(id, 0)) <= 0:
		return false
	var it: Dictionary = ITEMS[id]
	if it.has("weapon"):
		weapon = id
		notify("Equipou: %s" % it.name, Color(1, 0.9, 0.5))
		stats_changed.emit()
		inventory_changed.emit()
		return true
	if it.has("heal"):
		if hp >= max_hp() and id == "potion":
			notify("Vida já está cheia.", Color(1, 1, 1))
			return false
		heal(float(it.heal))
		if id == "rum":
			stamina = max_stamina()
		inventory[id] = int(inventory[id]) - 1
		notify("Usou %s" % it.name, Color(0.7, 1, 0.7))
		inventory_changed.emit()
		stats_changed.emit()
		return true
	return false


func buy(id: String) -> bool:
	var price: int = ITEMS[id].price
	if gold < price:
		notify("Ouro insuficiente!", Color(1, 0.4, 0.4))
		return false
	if ITEMS[id].has("weapon") and int(inventory.get(id, 0)) > 0:
		notify("Você já tem essa arma.", Color(1, 1, 1))
		return false
	gold -= price
	add_item(id)
	stats_changed.emit()
	return true


# ------------------------------------------------------------------ quests
func current_quest() -> Dictionary:
	if quest_index < QUESTS.size():
		return QUESTS[quest_index]
	return {}


func quest_complete() -> bool:
	var q := current_quest()
	return quest_active and not q.is_empty() and quest_progress >= int(q.count)


func accept_quest() -> void:
	if current_quest().is_empty():
		return
	quest_active = true
	quest_progress = 0
	if current_quest().type == "chest":
		quest_progress = min(opened_chests.size(), int(current_quest().count))
	notify("Nova missão: %s" % current_quest().title, Color(1, 0.85, 0.3))
	quest_changed.emit()


func turn_in_quest() -> void:
	var q := current_quest()
	if not quest_complete():
		return
	notify("Missão concluída: %s" % q.title, Color(1, 0.85, 0.3))
	add_gold(int(q.gold))
	add_xp(int(q.xp))
	if q.get("item", "") != "":
		add_item(q.item)
	quest_index += 1
	quest_active = false
	quest_progress = 0
	quest_changed.emit()
	save_game()


func register_kill(kind: String) -> void:
	kills[kind] = int(kills.get(kind, 0)) + 1
	var q := current_quest()
	if quest_active and not q.is_empty() and q.type == "kill" and q.target == kind:
		_progress(q)


func register_chest(id: String) -> void:
	if id in opened_chests:
		return
	opened_chests.append(id)
	var q := current_quest()
	if quest_active and not q.is_empty() and q.type == "chest":
		_progress(q)


func _progress(q: Dictionary) -> void:
	if quest_progress >= int(q.count):
		return
	quest_progress += 1
	if quest_progress >= int(q.count):
		notify("Objetivo cumprido! Volte ao Velho Barba.", Color(1, 0.85, 0.3))
	quest_changed.emit()


# ------------------------------------------------------------------ messages
func notify(text: String, color := Color.WHITE) -> void:
	message.emit(text, color)


# ------------------------------------------------------------------ save / load
func save_game() -> void:
	var data := {
		"level": level, "xp": xp, "gold": gold, "hp": hp, "weapon": weapon,
		"inventory": inventory, "quest_index": quest_index, "quest_progress": quest_progress,
		"quest_active": quest_active, "opened_chests": opened_chests, "kills": kills,
	}
	if player != null:
		var p: Vector3 = player.global_position
		data["pos"] = [p.x, p.y, p.z]
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(data))
		notify("Jogo salvo.", Color(0.7, 0.9, 1))


func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


func load_game() -> bool:
	if not has_save():
		notify("Nenhum jogo salvo.", Color(1, 0.5, 0.5))
		return false
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if typeof(parsed) != TYPE_DICTIONARY:
		return false
	var d: Dictionary = parsed
	level = int(d.get("level", 1))
	xp = int(d.get("xp", 0))
	gold = int(d.get("gold", 0))
	hp = float(d.get("hp", max_hp()))
	weapon = String(d.get("weapon", "cutlass_iron"))
	inventory = {}
	for k in d.get("inventory", {}):
		inventory[k] = int(d.inventory[k])
	quest_index = int(d.get("quest_index", 0))
	quest_progress = int(d.get("quest_progress", 0))
	quest_active = bool(d.get("quest_active", false))
	opened_chests = d.get("opened_chests", [])
	kills = d.get("kills", {})
	if player != null and d.has("pos"):
		player.teleport(Vector3(d.pos[0], d.pos[1] + 1.0, d.pos[2]))
	if world != null:
		world.sync_chests()
	stats_changed.emit()
	inventory_changed.emit()
	quest_changed.emit()
	notify("Jogo carregado.", Color(0.7, 0.9, 1))
	return true


# ------------------------------------------------------------------ input
func _setup_input() -> void:
	var keys := {
		"move_forward": [KEY_W, KEY_UP], "move_back": [KEY_S, KEY_DOWN],
		"move_left": [KEY_A, KEY_LEFT], "move_right": [KEY_D, KEY_RIGHT],
		"jump": [KEY_SPACE], "sprint": [KEY_SHIFT], "dodge": [KEY_CTRL, KEY_C],
		"interact": [KEY_E], "lock_on": [KEY_Q], "use_potion": [KEY_1], "use_rum": [KEY_2],
		"inventory": [KEY_TAB, KEY_I], "pause": [KEY_ESCAPE], "help": [KEY_F1],
		"save": [KEY_F5], "load": [KEY_F9],
	}
	var pads := {
		"jump": [JOY_BUTTON_A], "dodge": [JOY_BUTTON_B], "interact": [JOY_BUTTON_Y],
		"attack": [JOY_BUTTON_X], "heavy": [JOY_BUTTON_RIGHT_SHOULDER], "lock_on": [JOY_BUTTON_RIGHT_STICK],
		"sprint": [JOY_BUTTON_LEFT_STICK], "use_potion": [JOY_BUTTON_DPAD_UP], "use_rum": [JOY_BUTTON_DPAD_DOWN],
		"inventory": [JOY_BUTTON_BACK], "pause": [JOY_BUTTON_START],
	}
	for action in keys:
		_ensure(action)
		for k in keys[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = k
			InputMap.action_add_event(action, ev)
	for action in pads:
		_ensure(action)
		for b in pads[action]:
			var ev := InputEventJoypadButton.new()
			ev.button_index = b
			InputMap.action_add_event(action, ev)
	_ensure("attack")
	var lmb := InputEventMouseButton.new()
	lmb.button_index = MOUSE_BUTTON_LEFT
	InputMap.action_add_event("attack", lmb)
	_ensure("heavy")
	var rmb := InputEventMouseButton.new()
	rmb.button_index = MOUSE_BUTTON_RIGHT
	InputMap.action_add_event("heavy", rmb)
	var axes := {"move_left": [JOY_AXIS_LEFT_X, -1.0], "move_right": [JOY_AXIS_LEFT_X, 1.0],
		"move_forward": [JOY_AXIS_LEFT_Y, -1.0], "move_back": [JOY_AXIS_LEFT_Y, 1.0]}
	for action in axes:
		var ev := InputEventJoypadMotion.new()
		ev.axis = axes[action][0]
		ev.axis_value = axes[action][1]
		InputMap.action_add_event(action, ev)


func _ensure(action: String) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.2)
