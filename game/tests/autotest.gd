extends Node
## Automated smoke test / screenshot tour. Run with:
##   godot --path game -- --autotest            (with a window: saves screenshots)
##   godot --headless --path game -- --autotest (logic only)
## Exits with code 0 when every check passes.

var shots_dir := "user://autotest"
var failures: Array[String] = []
var world
var player: Player


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(shots_dir))
	_run.call_deferred()


func check(cond: bool, what: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + what)
	if not cond:
		failures.append(what)


func wait(sec: float) -> void:
	await get_tree().create_timer(sec, true, false, true).timeout


func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func shot(name: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path(shots_dir + "/" + name + ".png"))
	print("  shot ", name)


func physics(sec: float) -> void:
	for i in int(sec * Engine.physics_ticks_per_second):
		await get_tree().physics_frame


func hold(action: String, sec: float) -> void:
	Input.action_press(action)
	await physics(sec)
	Input.action_release(action)


func tap(action: String) -> void:
	Input.action_press(action)
	await get_tree().physics_frame
	await get_tree().physics_frame
	Input.action_release(action)
	await get_tree().physics_frame


func _run() -> void:
	world = GameState.world
	player = GameState.player
	print("== Pirate Cruse autotest  (renderer: %s)" % RenderingServer.get_current_rendering_method())
	check(world != null and player != null, "world and player exist")
	check(world.terrain.res > 100, "terrain generated")
	check(get_tree().get_nodes_in_group("enemies").size() >= 25, "enemies spawned (%d)" % get_tree().get_nodes_in_group("enemies").size())
	check(world.chests.size() == 7, "chests placed")
	var start := player.global_position
	await wait(1.0)
	check(absf(player.global_position.y - world.terrain.height_at(player.global_position.x, player.global_position.z)) < 0.6, "player stands on terrain (y=%.2f, ground=%.2f)" % [player.global_position.y, world.terrain.height_at(player.global_position.x, player.global_position.z)])
	await shot("01_start")

	# walk forward
	await hold("move_forward", 1.2)
	check(player.global_position.distance_to(start) > 3.0, "player moves with input (%.1f m)" % player.global_position.distance_to(start))
	player.cam.yaw += PI * 0.8
	await wait(0.4)
	await shot("02_village")

	# talk to NPC and accept quest
	player.teleport(world.npc.global_position + Vector3(0, 0.5, 2.0))
	await wait(0.5)
	check(player.interact_target == world.npc, "NPC is interactable")
	await tap("interact")
	await frames(3)
	check(world.hud.dialog.visible, "dialog opens")
	await shot("03_dialog")
	GameState.accept_quest()
	world.hud._close_all()
	check(GameState.quest_active and GameState.current_quest().id == "bones", "quest accepted")

	# combat at the forest camp
	var camp: Vector3 = world.camps["forest_a"]
	player.teleport(camp + Vector3(0, 1.0, 6.0))
	await wait(1.5)
	var target: Enemy = null
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.kind == "skeleton" and e.global_position.distance_to(player.global_position) < 20.0:
			target = e
			break
	check(target != null, "skeleton near camp")
	if target:
		check(target.state in ["chase", "windup", "recover"], "skeleton noticed the player (%s)" % target.state)
		var kills_before := int(GameState.kills.get("skeleton", 0))
		for i in 40:
			if not is_instance_valid(target) or target.is_dead():
				break
			var to := target.global_position - player.global_position
			player.facing = atan2(to.x, to.z)
			if to.length() > 2.0:
				player.teleport(target.global_position - to.normalized() * 1.8 + Vector3.UP * 0.3)
			await tap("attack")
			await wait(0.25)
			if i == 2:
				await shot("04_combat")
		GameState.hp = GameState.max_hp()
		check(int(GameState.kills.get("skeleton", 0)) > kills_before, "skeleton killed by combo")
		check(GameState.quest_progress >= 1, "quest progress counts kills")
		await wait(0.6)
		await shot("05_loot")

	# spin attack + dodge
	await hold("heavy", 0.1)
	await physics(1.0)
	check(player.state == "move", "spin attack finishes")
	var st := GameState.stamina
	await tap("dodge")
	check(player.state == "dodge" or GameState.stamina < st, "dodge roll")
	await wait(0.6)

	# chest
	var chest: Chest = world.chests[0]
	player.teleport(chest.global_position + Vector3(0, 0.6, 1.8))
	await wait(0.4)
	var gold := GameState.gold
	await tap("interact")
	await physics(2.5)
	check(chest.opened and "chest_0" in GameState.opened_chests, "chest opens")
	check(GameState.gold > gold, "chest gives gold (%d -> %d)" % [gold, GameState.gold])
	await shot("06_chest")

	# boat
	player.teleport(world.boat.global_position + Vector3(0, 1.0, 0))
	await wait(0.3)
	world.boat.interact(player)
	check(player.state == "boat", "board the boat")
	var bstart: Vector3 = world.boat.global_position
	await hold("move_forward", 3.0)
	check(world.boat.global_position.distance_to(bstart) > 5.0, "boat sails (%.1f m)" % world.boat.global_position.distance_to(bstart))
	await shot("07_sailing")
	world.boat.interact(player)
	await wait(0.3)
	check(player.state == "move", "leave the boat")

	# boss arena view
	var arena: Vector3 = world.camps["captain"]
	player.teleport(arena + Vector3(0, 1.0, 14.0))
	player.cam.yaw = 0.0
	await wait(1.2)
	await shot("08_boss")
	GameState.hp = GameState.max_hp()

	# night
	world.time_of_day = 0.9
	player.teleport(world.npc.global_position + Vector3(4, 1, 6))
	await wait(0.8)
	await shot("09_night")

	# save / load
	GameState.save_game()
	var lvl := GameState.level
	GameState.level = 99
	GameState.load_game()
	check(GameState.level == lvl, "save/load round trip")

	print("   fps: %d" % Engine.get_frames_per_second())
	print("== %d failure(s)" % failures.size())
	for f in failures:
		print("   - ", f)
	get_tree().quit(1 if failures.size() > 0 else 0)
