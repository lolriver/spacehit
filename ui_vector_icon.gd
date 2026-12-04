extends Control
class_name UIVectorIcon

## Crisp procedural anti-aliased vector neon icons (zero external PNG dependencies).

@export_enum(
	"target", "infinity", "hangar", "intel", "trophy", "settings",
	"star", "heart", "shield", "bolt", "bomb", "arrow_right"
) var icon_kind: String = "star":
	set(v):
		icon_kind = v
		queue_redraw()

@export var icon_color: Color = Color(0.0, 0.941176, 1.0, 1.0):
	set(v):
		icon_color = v
		queue_redraw()

@export var stroke_width: float = 2.2:
	set(v):
		stroke_width = v
		queue_redraw()

@export var glow_alpha: float = 0.28:
	set(v):
		glow_alpha = v
		queue_redraw()

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _draw() -> void:
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.40
	if r <= 1.0:
		return

	var glow := Color(icon_color.r, icon_color.g, icon_color.b, glow_alpha)
	var core := Color(lerpf(icon_color.r, 1.0, 0.35), lerpf(icon_color.g, 1.0, 0.35), lerpf(icon_color.b, 1.0, 0.35), icon_color.a)

	match icon_kind:
		"target":
			draw_arc(c, r * 0.92, 0.0, TAU, 28, glow, stroke_width * 2.5, true)
			draw_arc(c, r * 0.92, 0.0, TAU, 28, icon_color, stroke_width, true)
			draw_arc(c, r * 0.46, 0.0, TAU, 20, icon_color, stroke_width * 0.85, true)
			draw_circle(c, r * 0.16, core)
			for i in 4:
				var a := float(i) * PI * 0.5
				var dir := Vector2(cos(a), sin(a))
				draw_line(c + dir * (r * 0.62), c + dir * (r * 1.08), core, stroke_width * 0.9, true)

		"infinity":
			var pts := PackedVector2Array()
			for i in 49:
				var t := float(i) / 48.0 * TAU
				var denom := 1.0 + sin(t) * sin(t)
				var x := r * 1.05 * cos(t) / denom
				var y := r * 0.95 * sin(t) * cos(t) / denom
				pts.append(c + Vector2(x, y))
			draw_polyline(pts, glow, stroke_width * 2.6, true)
			draw_polyline(pts, core, stroke_width * 1.15, true)

		"hangar":
			# Sleek delta starfighter silhouette pointing upward
			var hull := PackedVector2Array([
				c + Vector2(0, -r),
				c + Vector2(r * 0.88, r * 0.68),
				c + Vector2(r * 0.28, r * 0.42),
				c + Vector2(0, r * 0.72),
				c + Vector2(-r * 0.28, r * 0.42),
				c + Vector2(-r * 0.88, r * 0.68)
			])
			draw_colored_polygon(hull, Color(icon_color.r, icon_color.g, icon_color.b, 0.22))
			var loop_pts := PackedVector2Array(hull)
			loop_pts.append(hull[0])
			draw_polyline(loop_pts, glow, stroke_width * 2.4, true)
			draw_polyline(loop_pts, core, stroke_width, true)
			draw_line(c + Vector2(0, -r * 0.55), c + Vector2(0, r * 0.28), core, stroke_width * 0.9, true)

		"intel":
			# Radar scan rings + sweep needle
			draw_arc(c, r * 0.92, 0.0, TAU, 28, glow, stroke_width * 2.2, true)
			draw_arc(c, r * 0.92, 0.0, TAU, 28, icon_color, stroke_width * 0.95, true)
			draw_arc(c, r * 0.52, 0.0, TAU, 20, Color(icon_color.r, icon_color.g, icon_color.b, 0.55), stroke_width * 0.7, true)
			draw_line(c + Vector2(-r * 0.92, 0), c + Vector2(r * 0.92, 0), Color(icon_color.r, icon_color.g, icon_color.b, 0.4), 1.2, true)
			draw_line(c + Vector2(0, -r * 0.92), c + Vector2(0, r * 0.92), Color(icon_color.r, icon_color.g, icon_color.b, 0.4), 1.2, true)
			draw_line(c, c + Vector2(r * 0.65, -r * 0.65), core, stroke_width * 1.1, true)
			draw_circle(c + Vector2(r * 0.42, -r * 0.20), r * 0.14, core)

		"trophy":
			# Minimal geometric crown/cup
			var cup := PackedVector2Array([
				c + Vector2(-r * 0.65, -r * 0.72),
				c + Vector2(r * 0.65, -r * 0.72),
				c + Vector2(r * 0.48, r * 0.12),
				c + Vector2(0, r * 0.34),
				c + Vector2(-r * 0.48, r * 0.12)
			])
			draw_colored_polygon(cup, Color(icon_color.r, icon_color.g, icon_color.b, 0.22))
			var cup_line := PackedVector2Array(cup)
			cup_line.append(cup[0])
			draw_polyline(cup_line, glow, stroke_width * 2.3, true)
			draw_polyline(cup_line, core, stroke_width, true)
			draw_line(c + Vector2(0, r * 0.34), c + Vector2(0, r * 0.78), core, stroke_width, true)
			draw_line(c + Vector2(-r * 0.52, r * 0.78), c + Vector2(r * 0.52, r * 0.78), core, stroke_width * 1.15, true)
			draw_arc(c + Vector2(-r * 0.68, -r * 0.38), r * 0.24, PI * 0.5, PI * 1.5, 10, icon_color, stroke_width * 0.8, true)
			draw_arc(c + Vector2(r * 0.68, -r * 0.38), r * 0.24, -PI * 0.5, PI * 0.5, 10, icon_color, stroke_width * 0.8, true)

		"settings":
			var teeth := 8
			var pts := PackedVector2Array()
			for i in teeth * 2:
				var a := float(i) / float(teeth * 2) * TAU
				var rad := r * 0.92 if (i % 2 == 0) else r * 0.66
				pts.append(c + Vector2(cos(a), sin(a)) * rad)
			pts.append(pts[0])
			draw_polyline(pts, glow, stroke_width * 2.2, true)
			draw_polyline(pts, core, stroke_width * 0.95, true)
			draw_arc(c, r * 0.34, 0.0, TAU, 16, core, stroke_width, true)

		"star":
			var pts := PackedVector2Array()
			for i in 10:
				var a := float(i) / 10.0 * TAU - PI * 0.5
				var rad := r * 0.96 if (i % 2 == 0) else r * 0.42
				pts.append(c + Vector2(cos(a), sin(a)) * rad)
			draw_colored_polygon(pts, Color(icon_color.r, icon_color.g, icon_color.b, 0.26))
			var closed := PackedVector2Array(pts)
			closed.append(pts[0])
			draw_polyline(closed, glow, stroke_width * 2.2, true)
			draw_polyline(closed, core, stroke_width, true)

		"heart":
			var pts := PackedVector2Array([
				c + Vector2(0, r * 0.82),
				c + Vector2(-r * 0.92, -r * 0.05),
				c + Vector2(-r * 0.62, -r * 0.68),
				c + Vector2(0, -r * 0.32),
				c + Vector2(r * 0.62, -r * 0.68),
				c + Vector2(r * 0.92, -r * 0.05)
			])
			draw_colored_polygon(pts, Color(icon_color.r, icon_color.g, icon_color.b, 0.28))
			var closed := PackedVector2Array(pts)
			closed.append(pts[0])
			draw_polyline(closed, glow, stroke_width * 2.2, true)
			draw_polyline(closed, core, stroke_width, true)

		"shield":
			var pts := PackedVector2Array([
				c + Vector2(0, -r * 0.9),
				c + Vector2(r * 0.78, -r * 0.55),
				c + Vector2(r * 0.65, r * 0.22),
				c + Vector2(0, r * 0.92),
				c + Vector2(-r * 0.65, r * 0.22),
				c + Vector2(-r * 0.78, -r * 0.55)
			])
			draw_colored_polygon(pts, Color(icon_color.r, icon_color.g, icon_color.b, 0.22))
			var closed := PackedVector2Array(pts)
			closed.append(pts[0])
			draw_polyline(closed, core, stroke_width, true)

		"bolt":
			var pts := PackedVector2Array([
				c + Vector2(r * 0.18, -r * 0.95),
				c + Vector2(-r * 0.45, r * 0.06),
				c + Vector2(r * 0.08, r * 0.06),
				c + Vector2(-r * 0.18, r * 0.95),
				c + Vector2(r * 0.52, -r * 0.12),
				c + Vector2(-r * 0.04, -r * 0.12)
			])
			draw_colored_polygon(pts, Color(icon_color.r, icon_color.g, icon_color.b, 0.32))
			var closed := PackedVector2Array(pts)
			closed.append(pts[0])
			draw_polyline(closed, core, stroke_width * 0.95, true)

		"bomb":
			draw_arc(c, r * 0.75, 0.0, TAU, 24, glow, stroke_width * 2.5, true)
			draw_arc(c, r * 0.75, 0.0, TAU, 24, core, stroke_width, true)
			draw_arc(c, r * 0.35, 0.0, TAU, 16, icon_color, stroke_width * 0.85, true)
			draw_circle(c, r * 0.15, core)

		"arrow_right":
			var pts := PackedVector2Array([
				c + Vector2(-r * 0.35, -r * 0.68),
				c + Vector2(r * 0.45, 0.0),
				c + Vector2(-r * 0.35, r * 0.68)
			])
			draw_polyline(pts, glow, stroke_width * 2.5, true)
			draw_polyline(pts, core, stroke_width * 1.2, true)
