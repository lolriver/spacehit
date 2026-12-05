extends Node2D

# ═══════════════════════════════════════════════════════════════════════
# AAA Procedural Space Environment:
# 1. GPU FBM Nebula Backdrop (1 quad draw call, sector-adaptive colors)
# 2. Procedural Spinning Exoplanet with Atmosphere & Tilted Ring
# 3. 4 Batched Multi-Hue Star Layers with Overdrive Hyperspace Warp
# ═══════════════════════════════════════════════════════════════════════

const SCREEN_W := 720.0
const SCREEN_H := 1280.0
const WRAP_BOTTOM := 1310.0
const WRAP_TOP := -30.0

# [count, color, speed, width, streak_length]
const LAYER_DEFS: Array = [
	[55, Color(0.35, 0.45, 0.65, 0.45),  26.0, 1.0, 2.0],   # deep distant dust
	[34, Color(0.55, 0.78, 1.00, 0.68),  58.0, 1.8, 4.5],   # mid cool stars
	[16, Color(0.82, 0.96, 1.00, 0.95), 115.0, 2.6, 9.0],   # near crisp stars
	[12, Color(1.00, 0.55, 0.85, 0.75),  85.0, 2.0, 6.5],   # vibrant neon stars
]

const NEBULA_SHADER: Shader = preload("res://shaders/space_nebula.gdshader")
const PLANET_SHADER: Shader = preload("res://shaders/planet.gdshader")

var _nebula_rect: ColorRect
var _nebula_mat: ShaderMaterial
var _planet_rect: ColorRect
var _planet_mat: ShaderMaterial

var _layer_stars: Array = []
var _layer_points: Array[PackedVector2Array] = []

var _scroll_acc: float = 0.0
var _planet_spin: float = 0.0
var _planet_pos: Vector2 = Vector2(450.0, 180.0)
var _planet_speed: float = 11.0
var _planet_variant: int = 0

var _warp_factor: float = 1.0
var _target_warp: float = 1.0
var _boost_glow: float = 0.0
var _target_boost_glow: float = 0.0
var _high_vfx: bool = true

var _curr_col_a: Color = Color(0.04, 0.28, 0.48, 1.0)
var _curr_col_b: Color = Color(0.32, 0.06, 0.45, 1.0)
var _curr_core: Color = Color(0.15, 0.65, 0.85, 1.0)
var _target_col_a: Color = Color(0.04, 0.28, 0.48, 1.0)
var _target_col_b: Color = Color(0.32, 0.06, 0.45, 1.0)
var _target_core: Color = Color(0.15, 0.65, 0.85, 1.0)

func _ready() -> void:
	z_index = -10
	_build_nebula_layer()
	_build_planet_layer()
	_build_stars()
	_apply_planet_variant(0)

func _build_nebula_layer() -> void:
	_nebula_rect = ColorRect.new()
	_nebula_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_nebula_rect.position = Vector2(-90.0, -90.0)
	_nebula_rect.size = Vector2(SCREEN_W + 180.0, SCREEN_H + 180.0)
	_nebula_rect.z_index = -3
	_nebula_mat = ShaderMaterial.new()
	_nebula_mat.shader = NEBULA_SHADER
	_nebula_rect.material = _nebula_mat
	add_child(_nebula_rect)

func _build_planet_layer() -> void:
	_planet_rect = ColorRect.new()
	_planet_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_planet_rect.size = Vector2(270.0, 270.0)
	_planet_rect.position = _planet_pos
	_planet_rect.z_index = -2
	_planet_mat = ShaderMaterial.new()
	_planet_mat.shader = PLANET_SHADER
	_planet_rect.material = _planet_mat
	add_child(_planet_rect)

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

func _apply_planet_variant(variant: int) -> void:
	if not _planet_mat:
		return
	var configs: Array = [
		[Color(0.06, 0.30, 0.52), Color(0.18, 0.72, 0.90), Color(0.08, 0.92, 1.0), Color(0.45, 0.88, 1.0, 0.50), 1.0, 0.32],
		[Color(0.05, 0.36, 0.25), Color(0.15, 0.80, 0.55), Color(0.25, 1.0, 0.68), Color(0.35, 1.0, 0.75, 0.45), 0.0, -0.25],
		[Color(0.22, 0.08, 0.42), Color(0.65, 0.22, 0.88), Color(0.82, 0.42, 1.0), Color(0.95, 0.45, 0.98, 0.52), 1.0, -0.35],
		[Color(0.38, 0.18, 0.04), Color(0.92, 0.58, 0.14), Color(1.0, 0.78, 0.25), Color(1.0, 0.75, 0.25, 0.55), 1.0, 0.24],
		[Color(0.35, 0.04, 0.10), Color(0.88, 0.14, 0.26), Color(1.0, 0.22, 0.42), Color(1.0, 0.18, 0.38, 0.52), 1.0, -0.28],
	]
	var cfg: Array = configs[variant % configs.size()]
	_planet_mat.set_shader_parameter("base_color", cfg[0])
	_planet_mat.set_shader_parameter("band_color", cfg[1])
	_planet_mat.set_shader_parameter("atmosphere_color", cfg[2])
	_planet_mat.set_shader_parameter("ring_color", cfg[3])
	_planet_mat.set_shader_parameter("has_ring", cfg[4])
	_planet_mat.set_shader_parameter("ring_tilt", cfg[5])

func set_vfx_quality(high: bool) -> void:
	_high_vfx = high
	if _nebula_mat:
		_nebula_mat.set_shader_parameter("high_quality", 1.0 if high else 0.0)
	if _planet_rect:
		_planet_rect.visible = high

func set_sector_theme(level: int, is_boss: bool, is_boosting: bool) -> void:
	if level <= 10:
		_target_col_a = Color(0.04, 0.28, 0.52, 1.0)
		_target_col_b = Color(0.28, 0.06, 0.48, 1.0)
		_target_core = Color(0.12, 0.72, 0.95, 1.0)
	elif level <= 20:
		_target_col_a = Color(0.03, 0.36, 0.30, 1.0)
		_target_col_b = Color(0.06, 0.22, 0.46, 1.0)
		_target_core = Color(0.10, 0.92, 0.62, 1.0)
	elif level <= 30:
		_target_col_a = Color(0.28, 0.06, 0.52, 1.0)
		_target_col_b = Color(0.50, 0.05, 0.38, 1.0)
		_target_core = Color(0.80, 0.28, 1.00, 1.0)
	elif level <= 40:
		_target_col_a = Color(0.42, 0.20, 0.04, 1.0)
		_target_col_b = Color(0.32, 0.06, 0.40, 1.0)
		_target_core = Color(1.00, 0.62, 0.14, 1.0)
	else:
		_target_col_a = Color(0.46, 0.04, 0.14, 1.0)
		_target_col_b = Color(0.26, 0.02, 0.32, 1.0)
		_target_core = Color(1.00, 0.16, 0.38, 1.0)

	if is_boss:
		_target_core = _target_core.lerp(Color(1.0, 0.15, 0.45, 1.0), 0.5)

	_target_warp = 3.2 if is_boosting else (1.35 if is_boss else 1.0)
	_target_boost_glow = 1.0 if is_boosting else 0.0

func set_omega_phase(phase: int) -> void:
	match phase:
		2:
			_target_col_a = Color(0.35, 0.04, 0.48, 1.0)
			_target_col_b = Color(0.55, 0.06, 0.25, 1.0)
			_target_core = Color(0.95, 0.25, 0.90, 1.0)
			_target_warp = maxf(_target_warp, 1.85)
		3:
			_target_col_a = Color(0.56, 0.03, 0.12, 1.0)
			_target_col_b = Color(0.28, 0.02, 0.22, 1.0)
			_target_core = Color(1.00, 0.78, 0.22, 1.0)
			_target_warp = maxf(_target_warp, 2.45)

func _process(delta: float) -> void:
	# Smoothly transition warp speed & nebula palette
	_warp_factor = lerpf(_warp_factor, _target_warp, minf(delta * 6.0, 1.0))
	_boost_glow = lerpf(_boost_glow, _target_boost_glow, minf(delta * 7.0, 1.0))

	_curr_col_a = _curr_col_a.lerp(_target_col_a, minf(delta * 2.5, 1.0))
	_curr_col_b = _curr_col_b.lerp(_target_col_b, minf(delta * 2.5, 1.0))
	_curr_core = _curr_core.lerp(_target_core, minf(delta * 2.5, 1.0))

	_scroll_acc = fmod(_scroll_acc + delta * (0.28 * _warp_factor), 1000.0)
	if _nebula_mat:
		_nebula_mat.set_shader_parameter("scroll_offset", _scroll_acc)
		_nebula_mat.set_shader_parameter("nebula_color_a", _curr_col_a)
		_nebula_mat.set_shader_parameter("nebula_color_b", _curr_col_b)
		_nebula_mat.set_shader_parameter("nebula_core", _curr_core)
		_nebula_mat.set_shader_parameter("boost_intensity", _boost_glow)

	if _planet_rect and _planet_rect.visible:
		_planet_spin = fmod(_planet_spin + delta * 0.07, TAU)
		_planet_pos.y += _planet_speed * _warp_factor * delta
		if _planet_pos.y > SCREEN_H + 60.0:
			_planet_pos.y = -320.0
			_planet_pos.x = randf_range(-40.0, SCREEN_W - 220.0)
			_planet_variant = (_planet_variant + 1) % 5
			_apply_planet_variant(_planet_variant)
		_planet_rect.position = _planet_pos
		_planet_mat.set_shader_parameter("spin_phase", _planet_spin)

	# Move batched stars & apply warp streak elongation
	for l in LAYER_DEFS.size():
		var def = LAYER_DEFS[l]
		var speed: float = def[2] * _warp_factor
		var streak: float = def[4] * (1.0 + (_warp_factor - 1.0) * 1.65)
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

	queue_redraw()

func _draw() -> void:
	for l in LAYER_DEFS.size():
		var def = LAYER_DEFS[l]
		var col: Color = def[1]
		var width: float = def[3]
		draw_multiline(_layer_points[l], col, width)
