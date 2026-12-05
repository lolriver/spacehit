extends Control
class_name MenuHeroStage

## Live Interactive Home Screen Starfighter Showcase.
## Renders holographic rotating telemetry rings, energy deck glow, and the player's
## currently equipped procedural starfighter with animated thruster flames.

var _pivot: Node2D
var _boosters: Array = []
var _accent: Color = Color(0.0, 0.941176, 1.0, 1.0)
var _time: float = 0.0
var _flame_timer: float = 0.0
var _high_vfx: bool = true

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pivot = Node2D.new()
	_pivot.name = "HeroShipPivot"
	add_child(_pivot)

func set_vfx_quality(high: bool) -> void:
	_high_vfx = high
	queue_redraw()

func set_ship_design(design: Dictionary) -> void:
	if design.is_empty():
		return
	_accent = design.get("accent", Color(0.0, 0.941176, 1.0, 1.0))

	if not _pivot:
		return
	for c in _pivot.get_children():
		c.queue_free()
	_boosters.clear()

	var base_scale: float = float(design.get("scale", 1.0))
	_pivot.scale = Vector2.ONE * (base_scale * 2.15)

	var add_mat := CanvasItemMaterial.new()
	add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD

	for poly in design.get("polygons", []):
		var p := Polygon2D.new()
		p.polygon = poly["points"]
		p.color = poly["color"]
		p.antialiased = true
		p.z_index = int(poly.get("z", 0))
		if poly.get("additive", false):
			p.material = add_mat
		_pivot.add_child(p)

	for ln in design.get("lines", []):
		var l := Line2D.new()
		l.points = ln["points"]
		l.default_color = ln["color"]
		l.width = float(ln["width"])
		l.antialiased = true
		l.begin_cap_mode = Line2D.LINE_CAP_ROUND
		l.end_cap_mode = Line2D.LINE_CAP_ROUND
		l.z_index = int(ln.get("z", 1))
		if ln.get("additive", false):
			l.material = add_mat
		_pivot.add_child(l)
	var flame_base: Color = design.get("flame_base", Color(1.0, 0.45, 0.0, 0.85))
	var flame_core: Color = design.get("flame_core", Color(1.0, 0.9, 0.4, 0.95))
	for b in design.get("boosters", []):
		var glow_poly := Polygon2D.new()
		glow_poly.color = Color(flame_base.r, flame_base.g, flame_base.b, 0.36)
		glow_poly.material = add_mat
		glow_poly.antialiased = true
		glow_poly.z_index = 4
		_pivot.add_child(glow_poly)

		var main := Polygon2D.new()
		main.color = flame_base
		main.material = add_mat
		main.antialiased = true
		main.z_index = 5
		_pivot.add_child(main)

		var core := Polygon2D.new()
		core.color = flame_core
		core.material = add_mat
		core.antialiased = true
		core.z_index = 6
		_pivot.add_child(core)

		_boosters.append({
			"glow": glow_poly, "main": main, "core": core,
			"x": float(b["x"]), "y": float(b["y"]), "w": float(b["w"])
		})

	queue_redraw()

func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_time += delta
	var center := size * 0.5
	if _pivot:
		_pivot.position = Vector2(center.x, center.y - 6.0 + sin(_time * 1.9) * 8.0)
		_pivot.rotation = sin(_time * 1.15) * 0.085

	if _high_vfx:
		queue_redraw()

	_flame_timer += delta
	if _flame_timer >= 0.033:
		_flame_timer = 0.0
		for b in _boosters:
			if not is_instance_valid(b["main"]) or not is_instance_valid(b["core"]):
				continue
			var flick := randf_range(0.80, 1.06)
			var x: float = b["x"]
			var y: float = b["y"]
			var w: float = b["w"] * 1.15
			var len_main := randf_range(16.0, 23.0) * flick
			var gp: Polygon2D = b["glow"]
			gp.polygon = PackedVector2Array([
				Vector2(x - w * 1.65, y),
				Vector2(x + w * 1.65, y),
				Vector2(x, y + len_main * 1.28)
			])
			b["main"].polygon = PackedVector2Array([
				Vector2(x - w, y),
				Vector2(x + w, y),
				Vector2(x, y + len_main)
			])
			b["core"].polygon = PackedVector2Array([
				Vector2(x - w * 0.48, y),
				Vector2(x + w * 0.48, y),
				Vector2(x, y + len_main * 0.62)
			])

func _draw() -> void:
	var c := size * 0.5
	var r := minf(size.x, size.y) * 0.42
	if r <= 8.0:
		return

	var pulse := 0.5 + 0.5 * sin(_time * 2.2)

	# Radial thruster/hologram bay aura behind ship
	draw_circle(c, r * 0.92, Color(_accent.r, _accent.g, _accent.b, 0.045 + pulse * 0.02))
	draw_circle(c, r * 0.52, Color(_accent.r, _accent.g, _accent.b, 0.08 + pulse * 0.03))

	# Outer segmented rotating hangar reticle
	var rot_a := _time * 0.35 if _high_vfx else 0.0
	for i in 4:
		var start_a := rot_a + float(i) * PI * 0.5 + 0.14
		var end_a := start_a + PI * 0.34
		draw_arc(c, r * 0.96, start_a, end_a, 18, Color(_accent.r, _accent.g, _accent.b, 0.42), 2.0, true)

	# Counter-rotating inner telemetry ring
	var rot_b := -_time * 0.55 if _high_vfx else 0.3
	for i in 6:
		var a0 := rot_b + float(i) * (TAU / 6.0) + 0.08
		var a1 := a0 + (TAU / 6.0) - 0.18
		draw_arc(c, r * 0.72, a0, a1, 10, Color(0.65, 0.95, 1.0, 0.28), 1.4, true)

	# Hologram projection emitter ellipse below the ship's thrusters
	var pad_center := Vector2(c.x, c.y + r * 0.78)
	draw_set_transform(pad_center, 0.0, Vector2(1.0, 0.28))
	draw_arc(Vector2.ZERO, r * 0.62, 0.0, TAU, 32, Color(_accent.r, _accent.g, _accent.b, 0.38), 2.2, true)
	draw_arc(Vector2.ZERO, r * 0.40, 0.0, TAU, 24, Color(1.0, 1.0, 1.0, 0.22), 1.4, true)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# Four subtle corner tech brackets framing the circular hangar zone (avoids exoplanet)
	var b_col := Color(_accent.r, _accent.g, _accent.b, 0.34)
	var bl := 14.0
	var b_rad := r * 1.06
	var rect := Rect2(c - Vector2(b_rad, b_rad * 0.94), Vector2(b_rad * 2.0, b_rad * 1.94))
	# Top-left
	draw_line(rect.position, rect.position + Vector2(bl, 0), b_col, 2.0)
	draw_line(rect.position, rect.position + Vector2(0, bl), b_col, 2.0)
	# Top-right
	var tr := Vector2(rect.end.x, rect.position.y)
	draw_line(tr, tr + Vector2(-bl, 0), b_col, 2.0)
	draw_line(tr, tr + Vector2(0, bl), b_col, 2.0)
	# Bottom-left
	var bl_pt := Vector2(rect.position.x, rect.end.y)
	draw_line(bl_pt, bl_pt + Vector2(bl, 0), b_col, 2.0)
	draw_line(bl_pt, bl_pt + Vector2(0, -bl), b_col, 2.0)
	# Bottom-right
	draw_line(rect.end, rect.end + Vector2(-bl, 0), b_col, 2.0)
	draw_line(rect.end, rect.end + Vector2(0, -bl), b_col, 2.0)
