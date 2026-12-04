class_name AnimRig
extends RefCounted
## Procedural animation for models made of separate parts
## (Torso, Head, ArmL, ArmR, LegL, LegR).
## If the model brings its own AnimationPlayer (e.g. a rigged model from
## Blender/Mixamo), its animations are used instead - see ANIM_NAMES.

const PART_NAMES := ["Torso", "Head", "ArmL", "ArmR", "LegL", "LegR"]

## state -> list of animation names tried in order on an AnimationPlayer
const ANIM_NAMES := {
	"idle": ["idle", "Idle"], "walk": ["walk", "Walk"], "run": ["run", "Run"],
	"jump": ["jump", "Jump"], "fall": ["fall", "Fall", "jump"], "swim": ["swim", "Swim"],
	"roll": ["roll", "Roll", "dodge"], "hit": ["hit", "Hit"], "die": ["die", "Death", "death"],
	"slash1": ["attack1", "Attack1", "attack"], "slash2": ["attack2", "Attack2", "attack"],
	"slash3": ["attack3", "Attack3", "attack"], "spin": ["heavy", "Heavy", "spin", "attack"],
	"chop": ["attack", "Attack"], "pinch": ["attack", "Attack"], "slam": ["attack", "heavy"],
	"wave": ["wave", "talk", "idle"], "row": ["sit", "idle"],
}

const REST_ARM := Vector3(-0.25, 0.0, 0.0)

# Action keyframes: t (0..1) with poses. Missing parts use the locomotion pose.
const ACTIONS := {
	"slash1": [
		{"t": 0.0, "ArmR": Vector3(-0.3, 0, 0), "twist": 0.0},
		{"t": 0.3, "ArmR": Vector3(-1.4, -1.7, 0), "twist": -0.55, "ArmL": Vector3(-0.6, 0, 0.3)},
		{"t": 0.55, "ArmR": Vector3(-1.4, 1.25, 0), "twist": 0.65, "ArmL": Vector3(0.3, 0, 0.3)},
		{"t": 1.0, "ArmR": Vector3(-0.3, 0, 0), "twist": 0.0},
	],
	"slash2": [
		{"t": 0.0, "ArmR": Vector3(-1.3, 1.1, 0), "twist": 0.5},
		{"t": 0.25, "ArmR": Vector3(-1.6, 1.4, 0), "twist": 0.65},
		{"t": 0.5, "ArmR": Vector3(-1.3, -1.6, 0), "twist": -0.7, "ArmL": Vector3(-0.8, 0, 0.4)},
		{"t": 1.0, "ArmR": Vector3(-0.3, 0, 0), "twist": 0.0},
	],
	"slash3": [
		{"t": 0.0, "ArmR": Vector3(-0.3, 0, 0), "lean": 0.0},
		{"t": 0.35, "ArmR": Vector3(-3.0, 0, 0.15), "ArmL": Vector3(-2.6, 0, -0.2), "lean": -0.2},
		{"t": 0.55, "ArmR": Vector3(-0.5, 0, 0), "ArmL": Vector3(-0.6, 0, 0), "lean": 0.35},
		{"t": 1.0, "ArmR": Vector3(-0.3, 0, 0), "lean": 0.0},
	],
	"spin": [
		{"t": 0.0, "ArmR": Vector3(-0.3, 0, 0), "twist": 0.0, "lean": 0.0},
		{"t": 0.25, "ArmR": Vector3(-0.2, 0, -1.5), "ArmL": Vector3(0, 0, 1.2), "twist": -0.6, "lean": 0.15},
		{"t": 0.75, "ArmR": Vector3(-0.2, 0, -1.5), "ArmL": Vector3(0, 0, 1.2), "twist": TAU, "lean": 0.15},
		{"t": 1.0, "ArmR": Vector3(-0.3, 0, 0), "twist": TAU, "lean": 0.0},
	],
	"chop": [
		{"t": 0.0, "ArmR": Vector3(-0.3, 0, 0), "lean": 0.0},
		{"t": 0.4, "ArmR": Vector3(-2.9, 0, 0.2), "ArmL": Vector3(-1.0, 0, 0.5), "lean": -0.25},
		{"t": 0.55, "ArmR": Vector3(-0.4, 0, 0), "lean": 0.35},
		{"t": 1.0, "ArmR": Vector3(-0.3, 0, 0), "lean": 0.0},
	],
	"slam": [
		{"t": 0.0, "ArmR": Vector3(-0.3, 0, 0), "ArmL": Vector3(0, 0, 0), "lean": 0.0},
		{"t": 0.42, "ArmR": Vector3(-3.1, 0, 0.3), "ArmL": Vector3(-3.0, 0, -0.3), "lean": -0.3},
		{"t": 0.55, "ArmR": Vector3(-0.2, 0, 0), "ArmL": Vector3(-0.3, 0, 0), "lean": 0.5},
		{"t": 1.0, "ArmR": Vector3(-0.3, 0, 0), "ArmL": Vector3(0, 0, 0), "lean": 0.0},
	],
	"pinch": [
		{"t": 0.0, "ArmL": Vector3(0, 0, 0), "ArmR": Vector3(0, 0, 0), "lean": 0.0},
		{"t": 0.4, "ArmL": Vector3(0.5, 0.6, 0), "ArmR": Vector3(0.5, -0.6, 0), "lean": -0.2},
		{"t": 0.55, "ArmL": Vector3(-0.3, -0.4, 0), "ArmR": Vector3(-0.3, 0.4, 0), "lean": 0.3},
		{"t": 1.0, "ArmL": Vector3(0, 0, 0), "ArmR": Vector3(0, 0, 0), "lean": 0.0},
	],
	"hit": [
		{"t": 0.0, "lean": 0.0, "ArmL": Vector3(0, 0, 0), "ArmR": Vector3(-0.3, 0, 0)},
		{"t": 0.25, "lean": -0.35, "ArmL": Vector3(-0.9, 0, 0.6), "ArmR": Vector3(-0.9, 0, -0.6)},
		{"t": 1.0, "lean": 0.0, "ArmL": Vector3(0, 0, 0), "ArmR": Vector3(-0.3, 0, 0)},
	],
	"wave": [
		{"t": 0.0, "ArmL": Vector3(0, 0, 0)},
		{"t": 0.2, "ArmL": Vector3(-0.3, 0, 2.6)},
		{"t": 0.4, "ArmL": Vector3(-0.3, 0, 2.1)},
		{"t": 0.6, "ArmL": Vector3(-0.3, 0, 2.6)},
		{"t": 0.8, "ArmL": Vector3(-0.3, 0, 2.1)},
		{"t": 1.0, "ArmL": Vector3(0, 0, 0)},
	],
}

var model: Node3D
var parts := {}
var anim_player: AnimationPlayer
var phase := 0.0
var time := 0.0
var action := ""
var action_t := 0.0
var action_len := 1.0
var twist := 0.0   # extra yaw for the body (read by the actor)
var lean := 0.0    # forward lean of the whole body
var bob := 0.0
var _current_anim := ""


func _init(p_model: Node3D) -> void:
	model = p_model
	for n in PART_NAMES:
		var node := model.find_child(n, true, false) as Node3D
		if node:
			parts[n] = node
	anim_player = model.find_child("AnimationPlayer", true, false) as AnimationPlayer


func has_action() -> bool:
	return action != ""


func play_action(name: String, length: float) -> void:
	action = name
	action_t = 0.0
	action_len = max(length, 0.05)
	if anim_player:
		_play_clip(name, length)


func stop_action() -> void:
	action = ""
	twist = 0.0


## speed: horizontal m/s. mode: "ground", "air", "swim", "roll", "row"
func update(delta: float, speed: float, mode := "ground") -> void:
	time += delta
	if action != "":
		action_t += delta / action_len
		if action_t >= 1.0:
			action = ""
			twist = 0.0
	if anim_player:
		_update_clips(speed, mode)
		return

	var move := clampf(speed / 6.5, 0.0, 1.4)
	phase += delta * (2.0 + speed * 1.55)
	var s := sin(phase)
	var target := {}
	var breathe := sin(time * 2.2)
	match mode:
		"air":
			target = {"LegL": Vector3(-0.7, 0, 0.05), "LegR": Vector3(0.35, 0, -0.05),
				"ArmL": Vector3(-0.5, 0, 0.7), "ArmR": Vector3(-0.6, 0, -0.7), "Head": Vector3(0.15, 0, 0)}
			bob = 0.0
			lean = lerpf(lean, 0.05, 0.2)
		"swim":
			var p := time * 4.0
			target = {"LegL": Vector3(0.6 + sin(p * 2.0) * 0.4, 0, 0), "LegR": Vector3(0.6 - sin(p * 2.0) * 0.4, 0, 0),
				"ArmL": Vector3(-2.2 + sin(p) * 1.1, 0, 0.3), "ArmR": Vector3(-2.2 - sin(p) * 1.1, 0, -0.3),
				"Head": Vector3(-0.6, 0, 0)}
			bob = sin(time * 2.0) * 0.05
			lean = lerpf(lean, 1.1, 0.1)
		"roll":
			target = {"LegL": Vector3(-1.9, 0, 0), "LegR": Vector3(-1.7, 0, 0),
				"ArmL": Vector3(-1.5, 0, 0.3), "ArmR": Vector3(-1.4, 0, -0.3), "Head": Vector3(0.6, 0, 0)}
			bob = 0.0
		"row":
			target = {"LegL": Vector3(-1.4, 0, 0.1), "LegR": Vector3(-1.4, 0, -0.1),
				"ArmL": Vector3(-1.2 + sin(time * 3.0) * 0.4, 0, 0), "ArmR": Vector3(-1.2 + sin(time * 3.0) * 0.4, 0, 0)}
			bob = -0.45
			lean = 0.0
		_:
			target = {
				"LegL": Vector3(-s * 0.85 * move, 0, 0),
				"LegR": Vector3(s * 0.85 * move, 0, 0),
				"ArmL": Vector3(s * 0.7 * move, 0, 0.08 + 0.03 * breathe),
				"ArmR": Vector3(REST_ARM.x - s * 0.55 * move, 0, -0.08 - 0.03 * breathe),
				"Head": Vector3(0.03 * breathe - 0.08 * move, 0, 0),
				"Torso": Vector3(0.03 * breathe * (1.0 - move), sin(phase) * 0.12 * move, 0),
			}
			bob = absf(cos(phase)) * 0.09 * move + breathe * 0.008
			lean = lerpf(lean, 0.14 * move, 0.15)

	if action != "" and ACTIONS.has(action):
		var pose := _sample(ACTIONS[action], action_t)
		for k in pose:
			if k == "twist":
				twist = pose[k]
			elif k == "lean":
				lean = pose[k]
			else:
				target[k] = pose[k]

	var k_speed := 30.0 if action != "" else 14.0
	var w := 1.0 - exp(-k_speed * delta)
	for n in parts:
		var node: Node3D = parts[n]
		var goal: Vector3 = target.get(n, Vector3.ZERO)
		node.rotation = node.rotation.lerp(goal, w)


func _sample(keys: Array, t: float) -> Dictionary:
	t = clampf(t, 0.0, 1.0)
	var a: Dictionary = keys[0]
	var b: Dictionary = keys[keys.size() - 1]
	for i in range(keys.size() - 1):
		if t >= float(keys[i].t) and t <= float(keys[i + 1].t):
			a = keys[i]
			b = keys[i + 1]
			break
	var span := float(b.t) - float(a.t)
	var f := 0.0 if span <= 0.0 else (t - float(a.t)) / span
	f = f * f * (3.0 - 2.0 * f)
	var out := {}
	for k in b:
		if k == "t":
			continue
		if a.has(k):
			out[k] = lerp(a[k], b[k], f)
		else:
			out[k] = b[k]
	return out


# ------------------------------------------------------- AnimationPlayer mode
func _update_clips(speed: float, mode: String) -> void:
	if action != "":
		return
	var state := "idle"
	if mode == "air":
		state = "jump"
	elif mode == "swim":
		state = "swim"
	elif mode == "roll":
		state = "roll"
	elif mode == "row":
		state = "row"
	elif speed > 7.5:
		state = "run"
	elif speed > 0.5:
		state = "walk"
	if state != _current_anim:
		_play_clip(state, -1.0)


func _play_clip(state: String, length: float) -> void:
	for n in ANIM_NAMES.get(state, [state]):
		if anim_player.has_animation(n):
			var anim := anim_player.get_animation(n)
			var spd := 1.0
			if length > 0.0 and anim.length > 0.0:
				spd = anim.length / length
			anim_player.play(n, 0.15, spd)
			_current_anim = state
			return
