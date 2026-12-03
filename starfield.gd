extends Node2D

# ═══════════════════════════════════════════════════════════════════════
# High-Performance Batched Starfield & Nebula Renderer
# Renders 110 animated stars and drifting nebulae in only 7 draw calls
# using custom CanvasItem batching (_draw) — zero scene tree node overhead.
# ═══════════════════════════════════════════════════════════════════════

const SCREEN_W := 720.0
const SCREEN_H := 1280.0
const WRAP_BOTTOM := 1300.0
const WRAP_TOP := -20.0

# Layer definition: [count, color, speed, width, streak_length]
const LAYER_DEFS: Array = [
	[60, Color(0.3, 0.4, 0.5, 0.4),  30.0, 1.0, 2.0],   # far
	[35, Color(0.5, 0.7, 0.9, 0.6),  60.0, 2.0, 4.0],   # mid
	[15, Color(0.7, 0.9, 1.0, 0.9), 120.0, 3.0, 8.0],   # near
]

var _layer_stars: Array = []
var _layer_points: Array[PackedVector2Array] = []

# Nebulae
const NEBULA_COUNT := 4
const NEBULA_SPEED := 10.0
var _nebula_data: Array = []

func _ready() -> void:
	z_index = -10
	_build_stars()
	_build_nebulae()

func _build_stars() -> void:
	_layer_stars.clear()
	_layer_points.clear()
	for def in LAYER_DEFS:
		var count: int = def[0]
		var streak: float = def[4]
		var stars: Array = []
		var pts := PackedVector2Array()
		pts.resize(count * 2)
		for i in count:
			var x := randf_range(0.0, SCREEN_W)
			var y := randf_range(WRAP_TOP, SCREEN_H)
			stars.append({"x": x, "y": y})
			pts[i * 2] = Vector2(x, y)
			pts[i * 2 + 1] = Vector2(x, y + streak)
		_layer_stars.append(stars)
		_layer_points.append(pts)

func _build_nebulae() -> void:
	var palette: Array[Color] = [
		Color(0.25, 0.15, 0.45, 0.04),   # deep purple
		Color(0.15, 0.20, 0.50, 0.05),   # royal blue
		Color(0.30, 0.10, 0.40, 0.03),   # violet
		Color(0.10, 0.25, 0.55, 0.06),   # cyan-blue
	]
	_nebula_data.clear()
	for i in NEBULA_COUNT:
		var w := randf_range(200.0, 400.0)
		var h := randf_range(200.0, 400.0)
		var x := randf_range(-100.0, SCREEN_W - 100.0)
		var y := randf_range(WRAP_TOP, SCREEN_H)
		_nebula_data.append({
			"rect": Rect2(x, y, w, h),
			"color": palette[i]
		})

func _process(delta: float) -> void:
	# Move stars
	for l in LAYER_DEFS.size():
		var def = LAYER_DEFS[l]
		var speed: float = def[2]
		var streak: float = def[4]
		var stars: Array = _layer_stars[l]
		var pts: PackedVector2Array = _layer_points[l]
		for i in stars.size():
			var s = stars[i]
			s["y"] += speed * delta
			if s["y"] > WRAP_BOTTOM:
				s["y"] = WRAP_TOP
				s["x"] = randf_range(0.0, SCREEN_W)
			pts[i * 2] = Vector2(s["x"], s["y"])
			pts[i * 2 + 1] = Vector2(s["x"], s["y"] + streak)

	# Move nebulae
	for n in _nebula_data:
		var r: Rect2 = n["rect"]
		r.position.y += NEBULA_SPEED * delta
		if r.position.y > WRAP_BOTTOM:
			r.position.y = WRAP_TOP - r.size.y
			r.position.x = randf_range(-100.0, SCREEN_W - 100.0)
		n["rect"] = r

	queue_redraw()

func _draw() -> void:
	# Draw nebulae first (background)
	for n in _nebula_data:
		draw_rect(n["rect"], n["color"], true)

	# Draw stars (3 batched draw calls instead of 110 Line2D nodes)
	for l in LAYER_DEFS.size():
		var def = LAYER_DEFS[l]
		var col: Color = def[1]
		var width: float = def[3]
		draw_multiline(_layer_points[l], col, width)
