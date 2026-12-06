extends Node
class_name VFXManager

# ═══════════════════════════════════════════════════════════════════════
# AAA Game-Feel & Visual Effects Controller
# - Trauma-based Camera2D shake (smooth multi-sine, real-time decay, zoom punch)
# - Stack-safe Hit-Stop (never gets Engine.time_scale stuck at 0)
# - Screen-Space Chromatic Shockwaves (bomb & boss kills, idle-culled)
# - Additive Radial Overdrive Speed-Lines & Hull-Hit Vignette
# - Combo Chain + Pooled Floating Score/Event Popups & Laser Hit Sparks
# ═══════════════════════════════════════════════════════════════════════

const SHOCKWAVE_SHADER: Shader = preload("res://shaders/shockwave.gdshader")
const OVERDRIVE_SHADER: Shader = preload("res://shaders/overdrive_fx.gdshader")

const SCREEN_W := 720.0
const SCREEN_H := 1280.0
const MAX_POPUPS := 10
const COMBO_WINDOW := 2.0

signal combo_changed(count: int)

var high_vfx_enabled: bool = true

var camera: Camera2D
var _vfx_layer: CanvasLayer
var _world_fx_layer: Node2D
var _popup_layer: Node2D

var _shockwave_rect: ColorRect
var _shockwave_mat: ShaderMaterial
var _waves: Array[Vector4] = [Vector4.ZERO, Vector4.ZERO, Vector4.ZERO, Vector4.ZERO]
var _wave_active: bool = false

var _overdrive_rect: ColorRect
var _overdrive_mat: ShaderMaterial
var _fx_time: float = 0.0
var _boost_amount: float = 0.0
var _target_boost: float = 0.0
var _danger_amount: float = 0.0

var trauma: float = 0.0
var _shake_time: float = 0.0
var _zoom_punch: float = 0.0
var _hit_stop_id: int = 0

var combo_count: int = 0
var combo_timer: float = 0.0

var _add_mat: CanvasItemMaterial
var _active_popups: int = 0

func _ready() -> void:
	_add_mat = CanvasItemMaterial.new()
	_add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD

	# World-space additive VFX layer (sparks, shock rings, popups)
	_world_fx_layer = Node2D.new()
	_world_fx_layer.name = "WorldVFXLayer"
	_world_fx_layer.z_index = 25
	add_child(_world_fx_layer)

	_popup_layer = Node2D.new()
	_popup_layer.name = "FloatingPopupLayer"
	_popup_layer.z_index = 35
	add_child(_popup_layer)

	# Post-process CanvasLayer sits between gameplay (layer 0) and HUD/UI (layer 2)
	_vfx_layer = CanvasLayer.new()
	_vfx_layer.name = "VFXPostLayer"
	_vfx_layer.layer = 1
	add_child(_vfx_layer)

	# Overdrive speed-lines & damage vignette (drawn before shockwave)
	_overdrive_rect = ColorRect.new()
	_overdrive_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overdrive_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overdrive_rect.visible = false
	_overdrive_mat = ShaderMaterial.new()
	_overdrive_mat.shader = OVERDRIVE_SHADER
	_overdrive_rect.material = _overdrive_mat
	_vfx_layer.add_child(_overdrive_rect)

	# Chromatic shockwave distortion overlay (only visible while a wave is expanding)
	_shockwave_rect = ColorRect.new()
	_shockwave_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shockwave_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_shockwave_rect.visible = false
	_shockwave_mat = ShaderMaterial.new()
	_shockwave_mat.shader = SHOCKWAVE_SHADER
	_shockwave_mat.set_shader_parameter("waves", _waves)
	_shockwave_rect.material = _shockwave_mat
	_vfx_layer.add_child(_shockwave_rect)

func setup_camera(main_node: Node2D) -> void:
	# Ensure UI renders crisp above world-space VFX post-layer
	var ui := main_node.get_node_or_null("UI")
	if ui is CanvasLayer:
		ui.layer = 2

	var existing_cam := main_node.get_node_or_null("GameCamera") as Camera2D
	if existing_cam:
		camera = existing_cam
	else:
		camera = Camera2D.new()
		camera.name = "GameCamera"
		camera.position = Vector2(SCREEN_W * 0.5, SCREEN_H * 0.5)
		camera.ignore_rotation = false
		main_node.add_child(camera)
	camera.make_current()

func _exit_tree() -> void:
	Engine.time_scale = 1.0

func set_vfx_quality(high: bool) -> void:
	high_vfx_enabled = high
	if not high:
		clear_screen_fx()

func clear_screen_fx() -> void:
	_hit_stop_id += 1
	for i in range(4):
		_waves[i] = Vector4.ZERO
	_wave_active = false
	if _shockwave_rect:
		_shockwave_rect.visible = false
	_danger_amount = 0.0
	_boost_amount = 0.0
	_target_boost = 0.0
	if _overdrive_rect:
		_overdrive_rect.visible = false
	trauma = 0.0
	_zoom_punch = 0.0
	if camera:
		camera.offset = Vector2.ZERO
		camera.rotation = 0.0
		camera.zoom = Vector2.ONE
	combo_count = 0
	combo_timer = 0.0
	combo_changed.emit(0)
	_active_popups = 0
	if _world_fx_layer:
		for c in _world_fx_layer.get_children():
			c.queue_free()
	if _popup_layer:
		for c in _popup_layer.get_children():
			c.queue_free()
	Engine.time_scale = 1.0

func set_boost_visual(boosting: bool) -> void:
	_target_boost = 1.0 if boosting else 0.0

func trigger_damage_flash() -> void:
	_danger_amount = 1.0
	add_trauma(0.55)
	_zoom_punch = maxf(_zoom_punch, 0.04)

func add_trauma(amount: float) -> void:
	trauma = clampf(trauma + amount, 0.0, 1.0)

func hit_stop(duration: float = 0.05, slow_scale: float = 0.06) -> void:
	if not high_vfx_enabled or not is_inside_tree() or not get_tree():
		return
	if get_tree().paused:
		return
	_hit_stop_id += 1
	var my_id := _hit_stop_id
	Engine.time_scale = slow_scale
	await get_tree().create_timer(duration, true, false, true).timeout
	if my_id == _hit_stop_id:
		Engine.time_scale = 1.0

func spawn_shockwave(world_pos: Vector2, force: float = 0.032, speed: float = 0.9) -> void:
	if not high_vfx_enabled or not _shockwave_mat or not is_inside_tree():
		return
	var screen_pos := get_viewport().get_canvas_transform() * world_pos if get_viewport() else world_pos
	var vp_size := get_viewport().get_visible_rect().size if get_viewport() else Vector2(SCREEN_W, SCREEN_H)
	var uv := Vector2(clampf(screen_pos.x / maxf(vp_size.x, 1.0), 0.0, 1.0), clampf(screen_pos.y / maxf(vp_size.y, 1.0), 0.0, 1.0))
	var slot := 0
	var oldest_age := -1.0
	for i in range(4):
		if _waves[i].w < 0.5:
			slot = i
			break
		if _waves[i].z > oldest_age:
			oldest_age = _waves[i].z
			slot = i
	_waves[slot] = Vector4(uv.x, uv.y, 0.0, 1.0)
	_shockwave_mat.set_shader_parameter("force", force)
	_shockwave_mat.set_shader_parameter("speed", speed)
	_wave_active = true
	_shockwave_rect.visible = true

func register_kill(world_pos: Vector2, base_points: int, accent: Color = Color(0.0, 0.94, 1.0)) -> int:
	combo_count = mini(combo_count + 1, 8)
	combo_timer = COMBO_WINDOW
	combo_changed.emit(combo_count)
	var mult := 1
	if combo_count >= 6:
		mult = 3
	elif combo_count >= 3:
		mult = 2
	var total := base_points * mult
	if combo_count >= 2:
		spawn_floating_text(world_pos + Vector2(0, -14), "+%d  x%d!" % [total, combo_count], Color(1.0, 0.85, 0.25), 1.15)
	elif base_points >= 25:
		spawn_floating_text(world_pos + Vector2(0, -10), "+%d" % total, accent, 0.95)
	return total

func spawn_floating_text(world_pos: Vector2, text: String, col: Color = Color(0.2, 0.95, 1.0), scale_mult: float = 1.0) -> void:
	if not _popup_layer or _active_popups >= MAX_POPUPS:
		return
	_active_popups += 1

	var lbl := Label.new()
	lbl.text = text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.add_theme_font_size_override("font_size", int(20 * scale_mult))
	lbl.add_theme_color_override("font_color", col)
	lbl.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.9))
	lbl.add_theme_constant_override("outline_size", 5)
	var box_w := 560.0 if text.length() > 14 else (320.0 if text.length() > 8 else 160.0)
	var jitter_x := 0.0 if text.length() > 8 else randf_range(-20.0, 20.0)
	lbl.position = Vector2(clampf(world_pos.x + jitter_x, box_w * 0.5 + 10.0, SCREEN_W - box_w * 0.5 - 10.0) - box_w * 0.5, world_pos.y - 18.0)
	lbl.custom_minimum_size = Vector2(box_w, 36)
	lbl.pivot_offset = Vector2(box_w * 0.5, 18.0)
	lbl.scale = Vector2(0.45, 0.45)
	_popup_layer.add_child(lbl)

	var tw := lbl.create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_property(lbl, "scale", Vector2.ONE * 1.12, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(lbl, "position:y", lbl.position.y - 42.0, 0.58).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(lbl, "scale", Vector2.ONE, 0.1)
	tw.tween_property(lbl, "modulate:a", 0.0, 0.28).set_ease(Tween.EASE_IN)
	tw.tween_callback(func():
		_active_popups = maxi(0, _active_popups - 1)
		if is_instance_valid(lbl):
			lbl.queue_free()
	)

func spawn_hit_sparks(world_pos: Vector2, col: Color = Color(1.0, 0.6, 0.2), count: int = 5) -> void:
	if not _world_fx_layer:
		return
	var spark_count: int = count if high_vfx_enabled else mini(count, 3)

	# Additive micro-flash
	var flare := Polygon2D.new()
	flare.polygon = PackedVector2Array([Vector2(0, -10), Vector2(3, -3), Vector2(10, 0), Vector2(3, 3), Vector2(0, 10), Vector2(-3, 3), Vector2(-10, 0), Vector2(-3, -3)])
	flare.color = Color(minf(col.r * 1.3 + 0.3, 1.0), minf(col.g * 1.3 + 0.3, 1.0), minf(col.b * 1.3 + 0.3, 1.0), 0.95)
	flare.material = _add_mat
	flare.position = world_pos
	flare.rotation = randf_range(0.0, TAU)
	_world_fx_layer.add_child(flare)

	var f_tw := flare.create_tween()
	f_tw.set_parallel(true)
	f_tw.tween_property(flare, "scale", Vector2(1.8, 1.8), 0.11).set_ease(Tween.EASE_OUT)
	f_tw.tween_property(flare, "color:a", 0.0, 0.11)
	f_tw.chain().tween_callback(flare.queue_free)

	for i in spark_count:
		var line := Line2D.new()
		line.points = PackedVector2Array([Vector2.ZERO, Vector2(0, 12)])
		line.width = 2.2
		line.default_color = col
		line.material = _add_mat
		line.position = world_pos
		var ang := randf_range(0.0, TAU)
		line.rotation = ang - PI * 0.5
		_world_fx_layer.add_child(line)

		var target := world_pos + Vector2(cos(ang), sin(ang)) * randf_range(24.0, 56.0)
		var tw := line.create_tween()
		tw.set_parallel(true)
		tw.tween_property(line, "position", target, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(line, "default_color:a", 0.0, 0.18)
		tw.chain().tween_callback(line.queue_free)

func spawn_expanding_ring(world_pos: Vector2, col: Color, start_radius: float = 12.0, end_scale: float = 4.0, duration: float = 0.28, width: float = 3.0) -> void:
	if not _world_fx_layer:
		return
	var ring := Line2D.new()
	ring.closed = true
	ring.width = width
	ring.default_color = col
	ring.material = _add_mat
	ring.position = world_pos
	var pts := PackedVector2Array()
	var sides := 20
	for i in sides:
		var a := TAU * i / float(sides)
		pts.append(Vector2(cos(a), sin(a)) * start_radius)
	ring.points = pts
	_world_fx_layer.add_child(ring)

	var tw := ring.create_tween()
	tw.set_ignore_time_scale(true)
	tw.set_parallel(true)
	tw.tween_property(ring, "scale", Vector2(end_scale, end_scale), duration).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(ring, "default_color:a", 0.0, duration).set_ease(Tween.EASE_IN)
	tw.chain().tween_callback(ring.queue_free)

func _process(delta: float) -> void:
	var real_dt := delta / maxf(Engine.time_scale, 0.0001)

	# Decay combo chain
	if combo_timer > 0.0:
		combo_timer -= delta
		if combo_timer <= 0.0:
			combo_count = 0
			combo_changed.emit(0)

	# Trauma-based Camera2D shake (smooth incommensurate sines + zoom punch)
	if camera:
		if trauma > 0.0 or _zoom_punch > 0.0005:
			trauma = maxf(trauma - 1.45 * real_dt, 0.0)
			_zoom_punch = maxf(_zoom_punch - 0.18 * real_dt, 0.0)
			var shake := trauma * trauma
			_shake_time += real_dt * 34.0
			camera.offset = Vector2(
				16.0 * shake * (0.6 * sin(_shake_time * 1.1) + 0.4 * sin(_shake_time * 2.3)),
				12.0 * shake * (0.6 * cos(_shake_time * 1.4) + 0.4 * sin(_shake_time * 2.7))
			)
			camera.rotation = 0.032 * shake * sin(_shake_time * 0.9)
			var z := 1.0 + _zoom_punch
			camera.zoom = Vector2(z, z)
			if trauma <= 0.0 and _zoom_punch <= 0.0005:
				camera.offset = Vector2.ZERO
				camera.rotation = 0.0
				camera.zoom = Vector2.ONE

	# Radial Overdrive Speed-Lines & Damage Vignette
	_boost_amount = lerpf(_boost_amount, _target_boost, minf(real_dt * 6.5, 1.0))
	_danger_amount = maxf(_danger_amount - 2.4 * real_dt, 0.0)
	var show_overdrive := high_vfx_enabled and (_boost_amount > 0.01 or _danger_amount > 0.01)
	if _overdrive_rect:
		_overdrive_rect.visible = show_overdrive
		if show_overdrive and _overdrive_mat:
			_fx_time = fmod(_fx_time + real_dt, 100.0)
			_overdrive_mat.set_shader_parameter("fx_time", _fx_time)
			_overdrive_mat.set_shader_parameter("boost_amount", _boost_amount)
			_overdrive_mat.set_shader_parameter("danger_amount", _danger_amount)

	# Advance active chromatic shockwaves
	if _wave_active and _shockwave_mat:
		var any_alive := false
		for i in range(4):
			if _waves[i].w > 0.5:
				_waves[i].z += real_dt
				if _waves[i].z >= 1.0:
					_waves[i] = Vector4.ZERO
				else:
					any_alive = true
		_shockwave_mat.set_shader_parameter("waves", _waves)
		if not any_alive:
			_wave_active = false
			_shockwave_rect.visible = false
