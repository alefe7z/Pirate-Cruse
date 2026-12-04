class_name Minimap
extends Control
## Whole-archipelago map with player arrow, NPC, boat, quest marker and nearby enemies.

var texture: Texture2D
var _t := 0.0


func _ready() -> void:
	custom_minimum_size = Vector2(210, 210)
	texture = ImageTexture.create_from_image(GameState.world.terrain.map_image)


func _process(delta: float) -> void:
	_t += delta
	queue_redraw()


func _to_map(p: Vector3) -> Vector2:
	var s := size / Terrain.SIZE
	return Vector2((p.x + Terrain.SIZE * 0.5) * s.x, (p.z + Terrain.SIZE * 0.5) * s.y)


func _draw() -> void:
	var w = GameState.world
	if w == null or w.player == null:
		return
	var r := Rect2(Vector2.ZERO, size)
	draw_rect(r.grow(4), Color(0.1, 0.07, 0.05, 0.9))
	draw_texture_rect(texture, r, false)
	draw_rect(r, Color(0.95, 0.85, 0.6), false, 2.0)
	for e in get_tree().get_nodes_in_group("enemies"):
		if e.global_position.distance_to(w.player.global_position) < 90.0 or e.boss:
			draw_circle(_to_map(e.global_position), 4.0 if e.boss else 2.0, Color(0.9, 0.1, 0.15))
	draw_circle(_to_map(w.boat.global_position), 3.5, Color(0.45, 0.25, 0.1))
	draw_circle(_to_map(w.npc.global_position), 3.5, Color(1, 0.85, 0.2))
	var q: Vector3 = w.quest_target()
	var qp := _to_map(q)
	var pulse := 5.0 + sin(_t * 5.0) * 1.5
	draw_arc(qp, pulse, 0, TAU, 16, Color(1, 0.3, 0.2), 2.0)
	# player arrow
	var pp := _to_map(w.player.global_position)
	var f: float = w.player.facing
	var fwd := Vector2(sin(f), cos(f))
	var right := Vector2(fwd.y, -fwd.x)
	var pts := PackedVector2Array([pp + fwd * 8.0, pp - fwd * 5.0 + right * 5.0, pp - fwd * 2.5, pp - fwd * 5.0 - right * 5.0])
	draw_colored_polygon(pts, Color(1, 1, 1))
	draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), Color(0.1, 0.1, 0.1), 1.5)
