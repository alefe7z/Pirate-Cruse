class_name Compass
extends Control
## Horizontal compass strip with a quest marker.

const LABELS := {0: "N", 45: "NE", 90: "L", 135: "SE", 180: "S", 225: "SO", 270: "O", 315: "NO"}
var font: Font


func _ready() -> void:
	custom_minimum_size = Vector2(460, 34)
	font = get_theme_default_font()


func _process(_d: float) -> void:
	queue_redraw()


func _heading(dir: Vector3) -> float:
	# degrees clockwise from north (-Z)
	return fposmod(rad_to_deg(atan2(dir.x, -dir.z)), 360.0)


func _draw() -> void:
	var w = GameState.world
	if w == null or w.player == null:
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.04, 0.08, 0.55))
	var cam: Camera3D = w.player.cam.camera
	var fwd := -cam.global_transform.basis.z
	var heading := _heading(fwd)
	var span := 160.0
	var cx := size.x * 0.5
	for deg in range(0, 360, 15):
		var d := wrapf(deg - heading, -180.0, 180.0)
		if absf(d) > span * 0.5:
			continue
		var x := cx + d / span * size.x
		if LABELS.has(deg):
			var t: String = LABELS[deg]
			var col := Color(1, 0.4, 0.35) if t == "N" else Color(1, 0.95, 0.85)
			draw_string(font, Vector2(x - 8.0 * t.length(), 24), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, col)
		else:
			draw_line(Vector2(x, 8), Vector2(x, 16), Color(1, 1, 1, 0.5), 1.5)
	var q: Vector3 = w.quest_target()
	var qd := wrapf(_heading(q - w.player.global_position) - heading, -180.0, 180.0)
	var qx := cx + clampf(qd / span, -0.5, 0.5) * size.x
	draw_colored_polygon(PackedVector2Array([Vector2(qx, 30), Vector2(qx - 7, 20), Vector2(qx + 7, 20)]), Color(1, 0.3, 0.2))
	draw_line(Vector2(cx, 0), Vector2(cx, 6), Color(1, 1, 1), 2.0)
