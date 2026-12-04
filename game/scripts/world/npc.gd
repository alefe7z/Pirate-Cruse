class_name NPC
extends Node3D
## Quest giver and merchant ("Velho Barba").

var display_name := "Velho Barba"
var interact_radius := 3.2
var model: Node3D
var rig: AnimRig
var facing := 0.0
var _wave_cd := 0.0
var _label: Label3D


func _ready() -> void:
	add_to_group("interactable")
	model = ModelLib.instance("npc_sailor")
	add_child(model)
	rig = AnimRig.new(model)
	var body := StaticBody3D.new()
	body.collision_layer = 16
	var cs := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.45
	cs.shape = cap
	cs.position.y = 1.0
	body.add_child(cs)
	add_child(body)
	_label = Label3D.new()
	_label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_label.font_size = 40
	_label.outline_size = 12
	_label.position.y = 2.6
	add_child(_label)
	GameState.quest_changed.connect(_refresh)
	_refresh()


func _refresh() -> void:
	var q := GameState.current_quest()
	if q.is_empty():
		_label.text = display_name
		_label.modulate = Color.WHITE
	elif not GameState.quest_active or GameState.quest_complete():
		_label.text = "!" if not GameState.quest_active else "?"
		_label.modulate = Color(1, 0.85, 0.2)
		_label.font_size = 110
	else:
		_label.text = display_name
		_label.modulate = Color(0.85, 0.85, 0.85)
		_label.font_size = 40


func _physics_process(delta: float) -> void:
	var p: Node3D = GameState.player
	_wave_cd -= delta
	if p:
		var to := p.global_position - global_position
		if to.length() < 9.0:
			facing = lerp_angle(facing, atan2(to.x, to.z), 1.0 - exp(-4.0 * delta))
			if _wave_cd <= 0.0 and to.length() < 7.0:
				rig.play_action("wave", 1.6)
				_wave_cd = 12.0
	model.rotation.y = facing
	rig.update(delta, 0.0)


func can_interact(_p) -> bool:
	return true


func get_prompt() -> String:
	return "[E] Falar com %s" % display_name


func interact(_p) -> void:
	GameState.world.hud.open_dialog(self)
