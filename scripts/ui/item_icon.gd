class_name ItemIcon
extends Control
## A small drawn icon for an item or resource id, used in inventory and quick bar slots.

# simple drawn icons so every item reads at a glance in a slot
var id := ""
func _draw():
	var s := size.x; var c := size / 2
	match id:
		"wood":
			draw_rect(Rect2(s * 0.14, s * 0.34, s * 0.62, s * 0.32), Color(0.62, 0.4, 0.2))
			draw_circle(Vector2(s * 0.76, c.y), s * 0.16, Color(0.9, 0.7, 0.42)); draw_circle(Vector2(s * 0.76, c.y), s * 0.08, Color(0.7, 0.48, 0.25))
		"stone":
			draw_colored_polygon(PackedVector2Array([Vector2(0.2, 0.72), Vector2(0.28, 0.38), Vector2(0.5, 0.24), Vector2(0.76, 0.36), Vector2(0.84, 0.72)]) * Transform2D().scaled(Vector2(s, s)), Color(0.72, 0.72, 0.75))
			draw_colored_polygon(PackedVector2Array([Vector2(0.28, 0.38), Vector2(0.5, 0.24), Vector2(0.6, 0.42), Vector2(0.4, 0.5)]) * Transform2D().scaled(Vector2(s, s)), Color(0.88, 0.88, 0.9))
		"ore":
			for p in [[0.38, 0.0, 1.0], [0.62, 0.08, 0.8]]:
				var x: float = p[0]; var t: float = p[1]; var k: float = p[2]
				draw_colored_polygon(PackedVector2Array([Vector2(x, 0.2 + t), Vector2(x + 0.13 * k, 0.48), Vector2(x, 0.8), Vector2(x - 0.13 * k, 0.48)]) * Transform2D().scaled(Vector2(s, s)), Color(1, 0.62, 0.15) if t == 0.0 else Color(1, 0.78, 0.35))
		"scrap":
			for i in 8: draw_rect(Rect2(c - Vector2(s, s) * 0.06 + Vector2.from_angle(i * TAU / 8) * s * 0.26, Vector2(s, s) * 0.12), Color(0.55, 0.75, 0.9))
			draw_circle(c, s * 0.24, Color(0.55, 0.75, 0.9)); draw_circle(c, s * 0.1, Color(0.15, 0.2, 0.25))
		"copper":  # a coil of copper wire
			for i in 3: draw_arc(c + Vector2(s * (-0.12 + i * 0.12), 0), s * 0.2, 0, TAU, 16, Color(0.95, 0.5, 0.35) if i % 2 == 0 else Color(1, 0.68, 0.5), s * 0.06)
		"core":  # the Dragon Core: a glowing furnace gem in a dark cage
			var gem := PackedVector2Array([Vector2(0.5, 0.16), Vector2(0.78, 0.42), Vector2(0.5, 0.86), Vector2(0.22, 0.42)]) * Transform2D().scaled(Vector2(s, s))
			draw_colored_polygon(gem, Color(1, 0.5, 0.12))
			draw_colored_polygon(PackedVector2Array([Vector2(0.5, 0.16), Vector2(0.6, 0.42), Vector2(0.5, 0.6), Vector2(0.4, 0.42)]) * Transform2D().scaled(Vector2(s, s)), Color(1, 0.85, 0.4))
			draw_polyline(gem + PackedVector2Array([gem[0]]), Color(0.25, 0.15, 0.12), s * 0.05)
		"port":  # the charging deck with its glowing ring
			draw_circle(c + Vector2(0, s * 0.06), s * 0.38, Color(0.25, 0.27, 0.32)); draw_arc(c + Vector2(0, s * 0.06), s * 0.25, 0, TAU, 24, Color(0.3, 0.9, 1), s * 0.06)
			for x in [0.16, 0.84]: draw_rect(Rect2(s * (x - 0.05), s * 0.16, s * 0.1, s * 0.3), Color(0.95, 0.5, 0.35))
		"wall":
			for i in 4: draw_rect(Rect2(s * (0.18 + i * 0.16), s * 0.22, s * 0.14, s * 0.58), Color(0.72, 0.48, 0.25) if i % 2 == 0 else Color(0.82, 0.58, 0.32))
		"pillar":
			draw_rect(Rect2(s * 0.36, s * 0.24, s * 0.28, s * 0.52), Color(0.7, 0.7, 0.72))
			draw_rect(Rect2(s * 0.28, s * 0.16, s * 0.44, s * 0.1), Color(0.85, 0.85, 0.87)); draw_rect(Rect2(s * 0.28, s * 0.74, s * 0.44, s * 0.1), Color(0.85, 0.85, 0.87))
		"floor":
			for i in 3:
				var y := 0.42 + i * 0.1
				draw_colored_polygon(PackedVector2Array([Vector2(0.3 - i * 0.05, y), Vector2(0.86 - i * 0.05, y), Vector2(0.8 - i * 0.05, y + 0.09), Vector2(0.24 - i * 0.05, y + 0.09)]) * Transform2D().scaled(Vector2(s, s)), Color(0.72, 0.48, 0.25) if i % 2 == 0 else Color(0.82, 0.58, 0.32))
		"roof":
			draw_colored_polygon(PackedVector2Array([Vector2(0.12, 0.7), Vector2(0.5, 0.24), Vector2(0.88, 0.7)]) * Transform2D().scaled(Vector2(s, s)), Color(0.7, 0.42, 0.22))
			draw_rect(Rect2(s * 0.24, s * 0.7, s * 0.52, s * 0.1), Color(0.5, 0.32, 0.18))
		"turret":
			draw_rect(Rect2(s * 0.26, s * 0.62, s * 0.48, s * 0.2), Color(0.5, 0.52, 0.55))
			draw_rect(Rect2(s * 0.5, s * 0.36, s * 0.36, s * 0.1), Color(0.3, 0.32, 0.35))
			draw_circle(Vector2(s * 0.5, s * 0.46), s * 0.18, Color(0.95, 0.75, 0.2))
		"repair":
			# wrench crossed over a green-cross kit
			draw_rect(Rect2(s * 0.18, s * 0.3, s * 0.64, s * 0.5), Color(0.85, 0.88, 0.9)); draw_rect(Rect2(s * 0.4, s * 0.22, s * 0.2, s * 0.1), Color(0.5, 0.55, 0.6))
			draw_rect(Rect2(s * 0.44, s * 0.38, s * 0.12, s * 0.34), Color(0.25, 0.85, 0.4)); draw_rect(Rect2(s * 0.33, s * 0.49, s * 0.34, s * 0.12), Color(0.25, 0.85, 0.4))
			draw_line(Vector2(s * 0.62, s * 0.86), Vector2(s * 0.9, s * 0.5), Color(0.6, 0.62, 0.66), s * 0.08)
			draw_circle(Vector2(s * 0.9, s * 0.48), s * 0.08, Color(0.6, 0.62, 0.66)); draw_circle(Vector2(s * 0.92, s * 0.44), s * 0.035, Color(0.2, 0.22, 0.25))
		"battery":
			draw_rect(Rect2(s * 0.3, s * 0.22, s * 0.4, s * 0.62), Color(0.2, 0.24, 0.28)); draw_rect(Rect2(s * 0.42, s * 0.14, s * 0.16, s * 0.09), Color(0.6, 0.65, 0.7))
			draw_rect(Rect2(s * 0.35, s * 0.46, s * 0.3, s * 0.33), Color(0.3, 0.85, 1.0))
			draw_colored_polygon(PackedVector2Array([Vector2(0.54, 0.28), Vector2(0.4, 0.54), Vector2(0.5, 0.54), Vector2(0.45, 0.74), Vector2(0.6, 0.46), Vector2(0.5, 0.46)]) * Transform2D().scaled(Vector2(s, s)), Color(1, 0.95, 0.4))
