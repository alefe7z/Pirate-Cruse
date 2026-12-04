class_name Chest
extends Node3D
## Treasure chest: press E to open, the lid swings and loot pops out.

var chest_id := ""
var opened := false
var interact_radius := 2.6
var lid: Node3D


func _ready() -> void:
	add_to_group("interactable")
	var m := ModelLib.instance("chest")
	add_child(m)
	lid = m.find_child("Lid", true, false) as Node3D
	var body := StaticBody3D.new()
	body.collision_layer = 16
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(1.2, 1.1, 0.8)
	cs.shape = box
	cs.position.y = 0.55
	body.add_child(cs)
	add_child(body)


func can_interact(_p) -> bool:
	return not opened


func get_prompt() -> String:
	return "[E] Abrir baú"


func set_opened(v: bool) -> void:
	opened = v
	if lid:
		lid.rotation.x = -1.9 if v else 0.0


func interact(_p) -> void:
	if opened:
		return
	opened = true
	var tw := create_tween()
	tw.tween_property(lid, "rotation:x", -1.9, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	GameState.register_chest(chest_id)
	GameState.add_xp(30)
	GameState.world.drop_loot(global_position + Vector3.UP * 0.8, randi_range(40, 90), 0.0)
	GameState.add_item("potion")
	if randf() < 0.5:
		GameState.add_item("rum")
	GameState.world.spawn_hit_fx(global_position + Vector3.UP * 1.0, Color(1, 0.85, 0.3))
