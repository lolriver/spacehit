extends Area2D

@export var laser_scene: PackedScene = preload("res://laser.tscn")

@onready var shoot_timer: Timer = $ShootTimer
@onready var laser_spawn: Marker2D = $LaserSpawn
@onready var booster: Line2D = $Booster
@onready var booster_left: Line2D = get_node_or_null("BoosterLeft")
@onready var booster_right: Line2D = get_node_or_null("BoosterRight")
@onready var booster_core: Line2D = get_node_or_null("BoosterCore")
@onready var booster_left_core: Line2D = get_node_or_null("BoosterLeftCore")
@onready var booster_right_core: Line2D = get_node_or_null("BoosterRightCore")

# Gameplay stats
var lives: int = 3
var max_lives: int = 3
var shield: int = 5
var max_shield: int = 5
var boost: float = 4.0
var max_boost: float = 4.0
var weapon_level: int = 1
var bombs: int = 1

# Custom Ship Configuration
var speed_multiplier: float = 1.0
var custom_fire_rate: float = 0.2
var custom_laser_color: Color = Color.TRANSPARENT
var custom_laser_pattern: String = "single"
var custom_bullet_shape: String = "bolt"
var custom_bullet_width: float = 3.0
var custom_bullet_glow_width: float = 10.0
var custom_boosters: Array = []

signal steering_started

const REST_Y_OFFSET: float = 215.0 # Hover cleanly above bottom thumb deck so fingers never hide the ship

# Sensitivity & Touch Control Mode
var sensitivity: float = 1.6 # Can be adjusted (1.0 to 3.0) via Settings
var relative_touch_mode: bool = true # Default: relative drag anywhere so thumb never occludes ship

# State variables
var is_invulnerable: bool = false
var invun_timer: float = 0.0
var flash_timer: float = 0.0
var shield_recharge_timer: float = 0.0
var bomb_active_timer: float = 0.0

var is_boosting: bool = false
var is_double_tap_boosting: bool = false # Managed by double-tap detection

# Robust Touch, Drag & Double-Tap tracking (avoids triggering on movement drag)
const MOUSE_POINTER_KEY: int = -100
var _active_taps: Dictionary = {} # key -> { "time": float, "pos": Vector2 }
var _active_drag_key: int = -999
var _is_dragging: bool = false
var _drag_target_x: float = 360.0
var _last_pointer_x: float = 360.0
var _drag_anchor_pos: Vector2 = Vector2(360.0, 1160.0)
var _touch_ring: Line2D = null
var last_clean_tap_time: float = 0.0
var last_clean_tap_pos: Vector2 = Vector2.ZERO
var double_tap_threshold: float = 0.40 # 400ms window between clean taps
var booster_flicker_timer: float = 0.0

var viewport_width: float = 720.0
var half_width: float = 30.0

# Procedural VFX Overlay (kept under Node2D container so Hangar ship hiding leaves it intact)
var _vfx_overlay: Node2D = null
var _shield_ring: Line2D = null
var _shield_pulse: float = 0.0
var _muzzle_flash: Polygon2D = null
var _muzzle_timer: float = 0.0
var _trail_left: Line2D = null
var _trail_right: Line2D = null
var _trail_pts_l: PackedVector2Array = PackedVector2Array()
var _trail_pts_r: PackedVector2Array = PackedVector2Array()
var _trail_timer: float = 0.0
var _vfx_time: float = 0.0
var _add_mat: CanvasItemMaterial = null

func _get_main() -> Node:
	var p = get_parent()
	if p and "current_level" in p:
		return p
	if is_inside_tree() and get_tree() and get_tree().current_scene:
		return get_tree().current_scene
	return null

func trigger_haptic(ms: int = 50) -> void:
	var main_scene = _get_main()
	if main_scene and main_scene.has_method("trigger_haptic"):
		main_scene.trigger_haptic(ms)
	elif Input.has_method("vibrate_handheld"):
		Input.vibrate_handheld(ms)

func _ready() -> void:
	viewport_width = get_viewport_rect().size.x
	shoot_timer.timeout.connect(_on_shoot_timer_timeout)
	visibility_changed.connect(_on_visibility_changed)
	_init_vfx_overlay()
	reset_player_stats()

func _init_vfx_overlay() -> void:
	_add_mat = CanvasItemMaterial.new()
	_add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD

	_vfx_overlay = Node2D.new()
	_vfx_overlay.name = "VFXOverlay"
	add_child(_vfx_overlay)

	# Translucent hexagonal energy shield aura
	_shield_ring = Line2D.new()
	_shield_ring.closed = true
	_shield_ring.width = 2.0
	_shield_ring.material = _add_mat
	_shield_ring.default_color = Color(0.0, 0.94, 1.0, 0.35)
	var s_pts := PackedVector2Array()
	for i in 6:
		var a := TAU * i / 6.0 - PI * 0.5
		s_pts.append(Vector2(cos(a), sin(a)) * 34.0)
	_shield_ring.points = s_pts
	_vfx_overlay.add_child(_shield_ring)

	# Additive muzzle flash star at weapon tip
	_muzzle_flash = Polygon2D.new()
	_muzzle_flash.material = _add_mat
	_muzzle_flash.color = Color(1.0, 0.9, 1.0, 0.95)
	_muzzle_flash.polygon = PackedVector2Array([
		Vector2(0, -14), Vector2(3.5, -3.5), Vector2(12, 0), Vector2(3.5, 3.5),
		Vector2(0, 10), Vector2(-3.5, 3.5), Vector2(-12, 0), Vector2(-3.5, -3.5)
	])
	_muzzle_flash.position = laser_spawn.position if laser_spawn else Vector2(0, -25)
	_muzzle_flash.visible = false
	_vfx_overlay.add_child(_muzzle_flash)

	# Dual additive wingtip ribbon trails (world space via top_level = true)
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 1.0])
	grad.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0.75)])

	_trail_left = Line2D.new()
	_trail_left.top_level = true
	_trail_left.z_index = -1
	_trail_left.width = 3.0
	_trail_left.material = _add_mat
	_trail_left.default_color = Color(0.0, 0.95, 1.0, 0.5)
	_trail_left.gradient = grad
	_trail_left.begin_cap_mode = Line2D.LINE_CAP_ROUND
	_trail_left.end_cap_mode = Line2D.LINE_CAP_ROUND
	_vfx_overlay.add_child(_trail_left)

	_trail_right = Line2D.new()
	_trail_right.top_level = true
	_trail_right.z_index = -1
	_trail_right.width = 3.0
	_trail_right.material = _add_mat
	_trail_right.default_color = Color(0.0, 0.95, 1.0, 0.5)
	_trail_right.gradient = grad
	_trail_right.begin_cap_mode = Line2D.LINE_CAP_ROUND
	_trail_right.end_cap_mode = Line2D.LINE_CAP_ROUND
	_vfx_overlay.add_child(_trail_right)

	# Whisper-thin translucent fingertip feedback reticle (never obscures view)
	_touch_ring = Line2D.new()
	_touch_ring.top_level = true
	_touch_ring.z_index = 12
	_touch_ring.closed = true
	_touch_ring.width = 1.5
	_touch_ring.material = _add_mat
	_touch_ring.default_color = Color(0.0, 0.94, 1.0, 0.22)
	var r_pts := PackedVector2Array()
	for i in 16:
		var a := TAU * float(i) / 16.0
		r_pts.append(Vector2(cos(a), sin(a)) * 18.0)
	_touch_ring.points = r_pts
	_touch_ring.visible = false
	_vfx_overlay.add_child(_touch_ring)

func _is_player_active() -> bool:
	if not is_processing():
		return false
	if is_inside_tree() and get_tree() and get_tree().paused:
		return false
	var main_scene = _get_main()
	if main_scene and "current_state" in main_scene:
		var st: int = main_scene.current_state
		return st == 1 or st == 12 # STATE_PLAYING or STATE_SHIP_PLAYGROUND
	return is_visible_in_tree() or is_invulnerable

func _on_visibility_changed() -> void:
	if not _is_player_active():
		_reset_input_state()

func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_reset_input_state()

func _clear_trails() -> void:
	_trail_pts_l.clear()
	_trail_pts_r.clear()
	if _trail_left:
		_trail_left.clear_points()
	if _trail_right:
		_trail_right.clear_points()

func _reset_input_state() -> void:
	_active_taps.clear()
	_active_drag_key = -999
	_is_dragging = false
	last_clean_tap_time = 0.0
	last_clean_tap_pos = Vector2.ZERO
	if _touch_ring:
		_touch_ring.visible = false
	_clear_trails()

func _is_over_hud_button(pos: Vector2) -> bool:
	var main_scene = _get_main()
	if not main_scene:
		return false
	var pause_btn = main_scene.get_node_or_null("%PauseButton")
	if pause_btn and pause_btn.is_visible_in_tree() and pause_btn.get_global_rect().has_point(pos):
		return true
	var bomb_btn = main_scene.get_node_or_null("%BombButton")
	if not bomb_btn and "bomb_button" in main_scene:
		bomb_btn = main_scene.bomb_button
	if bomb_btn and bomb_btn.is_visible_in_tree() and bomb_btn.get_global_rect().has_point(pos):
		return true
	var playground_back_btn = main_scene.get_node_or_null("%PlaygroundBackBtn")
	if playground_back_btn and playground_back_btn.is_visible_in_tree() and playground_back_btn.get_global_rect().has_point(pos):
		return true
	return false

func reset_player_stats(level: int = 1) -> void:
	var bonus = (level - 1) / 10
	max_shield = 5 + bonus
	max_boost = 4.0 + float(bonus)
	max_lives = 3 + bonus
	lives = max_lives
	shield = max_shield
	boost = max_boost
	weapon_level = 3 if level >= 35 else (2 if level >= 20 else 1)
	bombs = 1
	is_invulnerable = false
	is_boosting = false
	is_double_tap_boosting = false
	rotation = 0.0
	scale = Vector2.ONE
	modulate = Color.WHITE
	_reset_input_state()
	visible = true
	set_process(true)
	
	# Safely re-enable monitoring properties
	set_deferred("monitoring", true)
	set_deferred("monitorable", true)
	
	var viewport_size = get_viewport_rect().size
	position = Vector2(viewport_size.x / 2.0, viewport_size.y - REST_Y_OFFSET)
	_drag_target_x = position.x
	
	call_deferred("update_hud")

func _apply_drag_pointer_pos(ptr_pos: Vector2) -> void:
	if relative_touch_mode:
		var dx: float = ptr_pos.x - _last_pointer_x
		_last_pointer_x = ptr_pos.x
		var gain: float = clampf(0.95 + (sensitivity - 1.0) * 0.45, 0.95, 2.0)
		_drag_target_x = clampf(_drag_target_x + dx * gain, half_width, viewport_width - half_width)
	else:
		_drag_target_x = clampf(ptr_pos.x, half_width, viewport_width - half_width)
	_drag_anchor_pos = ptr_pos

func _input(event: InputEvent) -> void:
	# Only handle input while player is active on screen (gameplay or test flight)
	if not _is_player_active():
		return

	# Ignore OS/engine emulated duplicates (emulate_mouse_from_touch / emulate_touch_from_mouse)
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return

	# Handle continuous drag motion for the active steering pointer
	if event is InputEventScreenDrag:
		if _is_dragging and event.index == _active_drag_key:
			_apply_drag_pointer_pos(event.position)
		return
	elif event is InputEventMouseMotion:
		if _is_dragging and _active_drag_key == MOUSE_POINTER_KEY:
			if event.button_mask == 0 or (event.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
				_apply_drag_pointer_pos(event.position)
			else:
				_is_dragging = false
				_active_drag_key = -999
		return

	var is_down: bool = false
	var is_up: bool = false
	var tap_pos: Vector2 = Vector2.ZERO
	var pointer_key: int = -999

	if event is InputEventScreenTouch:
		tap_pos = event.position
		is_down = event.pressed
		is_up = not event.pressed
		pointer_key = event.index
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		tap_pos = event.position
		is_down = event.pressed
		is_up = not event.pressed
		pointer_key = MOUSE_POINTER_KEY
	else:
		return

	if is_down:
		if _is_over_hud_button(tap_pos):
			return

		# Begin steering if no pointer is currently steering
		if not _is_dragging:
			_is_dragging = true
			_active_drag_key = pointer_key
			_last_pointer_x = tap_pos.x
			_drag_anchor_pos = tap_pos
			# Relative mode anchors at the ship's current X so touching never causes sudden sideways snap
			_drag_target_x = position.x if relative_touch_mode else clampf(tap_pos.x, half_width, viewport_width - half_width)
			steering_started.emit()

		_active_taps[pointer_key] = {
			"time": Time.get_ticks_msec() / 1000.0,
			"pos": tap_pos
		}

	elif is_up:
		if _is_dragging and pointer_key == _active_drag_key:
			_is_dragging = false
			_active_drag_key = -999

		if _active_taps.has(pointer_key):
			var tap_info: Dictionary = _active_taps[pointer_key]
			_active_taps.erase(pointer_key)
			var now: float = Time.get_ticks_msec() / 1000.0
			var duration: float = now - float(tap_info["time"])
			var dist: float = tap_pos.distance_to(tap_info["pos"])

			# A clean tap must be released quickly without dragging (<0.25s and <45px)
			if duration <= 0.25 and dist <= 45.0:
				var since_last: float = now - last_clean_tap_time
				if since_last >= 0.015 and since_last <= double_tap_threshold and tap_pos.distance_to(last_clean_tap_pos) <= 110.0:
					# Double tap confirmed! Toggle boost overdrive
					if boost > 0.0 or is_double_tap_boosting:
						is_double_tap_boosting = not is_double_tap_boosting
						if not is_double_tap_boosting:
							trigger_haptic(25)
					last_clean_tap_time = 0.0
				else:
					last_clean_tap_time = now
					last_clean_tap_pos = tap_pos
			else:
				# Finger was dragging ship or held down -> reset tap sequence
				last_clean_tap_time = 0.0

func _process(delta: float) -> void:
	_vfx_time = fmod(_vfx_time + delta, 100.0)
	var main_scene = _get_main()
	var in_playground: bool = main_scene != null and main_scene.get("playground_active") as bool
	var vfx = main_scene.get("vfx_manager") if main_scene else null

	# 1. Movement + Ship Banking & Perspective Lean
	var prev_x: float = position.x
	if _is_dragging:
		var target_x: float = clampf(_drag_target_x, half_width, viewport_width - half_width)
		var actual_speed: float = sensitivity * (22.0 if relative_touch_mode else 15.0) * speed_multiplier
		if is_boosting:
			actual_speed *= 1.8 # 80% faster movement slide when boosting!
		var weight: float = 1.0 - exp(-actual_speed * delta)
		position.x = lerpf(position.x, target_x, weight)

	if _touch_ring:
		_touch_ring.visible = _is_dragging and relative_touch_mode and visible and (vfx == null or bool(vfx.high_vfx_enabled))
		if _touch_ring.visible:
			_touch_ring.global_position = _drag_anchor_pos
			var pulse := 0.92 + 0.08 * sin(_vfx_time * 8.0)
			_touch_ring.scale = Vector2(pulse, pulse)
			_touch_ring.default_color = Color(1.0, 0.25, 0.65, 0.26) if is_boosting else Color(0.0, 0.94, 1.0, 0.20)

	var vel_x: float = (position.x - prev_x) / maxf(delta, 0.0001)
	var target_rot: float = clampf(vel_x * 0.00038, -0.22, 0.22)
	rotation = lerpf(rotation, target_rot, minf(delta * 15.0, 1.0))
	var target_scale_x: float = 1.0 - absf(rotation) * 0.52
	scale.x = lerpf(scale.x, target_scale_x, minf(delta * 15.0, 1.0))
	scale.y = lerpf(scale.y, 1.0, minf(delta * 18.0, 1.0))

	# Bomb continuous clearing
	if bomb_active_timer > 0.0:
		bomb_active_timer -= delta
		var bullets = get_tree().get_nodes_in_group("enemy_bullets")
		for bullet in bullets:
			bullet.queue_free()
		var enemies = get_tree().get_nodes_in_group("enemies")
		for enemy in enemies:
			if enemy.has_method("take_damage") and enemy.get("enemy_type") != 5:
				enemy.take_damage(9999)

	# 2. Invulnerability Flash Handler (smooth alpha pulse so ship/trails stay intact)
	if is_invulnerable:
		invun_timer -= delta
		modulate.a = 0.25 if (int(invun_timer * 14.0) % 2 == 0) else 0.92
		if invun_timer <= 0.0:
			is_invulnerable = false
			modulate.a = 1.0
			visible = true

	# 3. Boost Overdrive Firing Speed Handler
	var want_boost = is_double_tap_boosting
	var base_rate = custom_fire_rate if custom_fire_rate > 0.0 else 0.2
	if want_boost and boost > 0.0:
		if not is_boosting:
			is_boosting = true
			shoot_timer.wait_time = base_rate * 0.5 # Double firing rate
			if not in_playground:
				shoot_timer.start()
			SoundManager.play("boost")
			trigger_haptic(40)
			if vfx:
				vfx.set_boost_visual(true)
				vfx.spawn_floating_text(global_position + Vector2(0, -45), "OVERDRIVE!", Color(1.0, 0.2, 0.65), 1.15)
				vfx.spawn_expanding_ring(global_position, Color(1.0, 0.15, 0.58, 0.9), 18.0, 3.2, 0.25, 2.5)
			if main_scene and main_scene.has_method("sync_environment_vfx"):
				main_scene.sync_environment_vfx()
		boost -= delta * 1.5 # Drains in ~2.7 seconds
		if boost < 0.0:
			boost = 0.0
			is_double_tap_boosting = false # Auto-deactivate on empty
	else:
		if is_boosting:
			is_boosting = false
			shoot_timer.wait_time = base_rate # Normal firing rate
			if not in_playground:
				shoot_timer.start()
			if vfx:
				vfx.set_boost_visual(false)
			if main_scene and main_scene.has_method("sync_environment_vfx"):
				main_scene.sync_environment_vfx()
		if boost < max_boost:
			boost += delta * 0.5 # Recharges in 8 seconds
			if boost > max_boost:
				boost = max_boost

	# 4. Shield Recharge Handler (slowly recharge if not hit recently)
	if shield < max_shield and not is_invulnerable:
		shield_recharge_timer += delta
		if shield_recharge_timer >= 12.0:
			shield += 1
			shield_recharge_timer = 0.0
			_shield_pulse = 1.0
			update_hud()
	else:
		if shield >= max_shield:
			shield_recharge_timer = 0.0

	# 4b. Update Shield Aura, Muzzle Flash & Wingtip Ribbon Trails
	_update_vfx_overlay(delta, vfx)

	# 5. Booster Visual Flame Animation (Throttled to 30Hz for optimal mobile performance)
	booster_flicker_timer += delta
	if booster_flicker_timer >= 0.033:
		booster_flicker_timer = 0.0
		if custom_boosters.size() > 0:
			for b in custom_boosters:
				if not is_instance_valid(b["main"]) or not is_instance_valid(b["core"]):
					continue
				var flick := randf_range(0.7, 1.0)
				var mult: float = 1.6 if is_boosting else 1.0
				var x: float = b["x"]
				var y: float = b["y"]
				var w: float = b["w"]
				var flame_len = (randf_range(14.0, 22.0) if not is_boosting else randf_range(26.0, 38.0)) * flick
				b["main"].points = PackedVector2Array([
					Vector2(x - w * mult, y),
					Vector2(x, y + flame_len),
					Vector2(x + w * mult, y)
				])
				b["main"].width = w * 2.2 * mult
				b["main"].default_color = Color(1.0, 0.0, 0.47, 0.9) if is_boosting else b["base"]
				b["core"].points = PackedVector2Array([
					Vector2(x - w * 0.5 * mult, y),
					Vector2(x, y + flame_len * 0.7),
					Vector2(x + w * 0.5 * mult, y)
				])
				b["core"].default_color = Color(1.0, 0.7, 0.9, 0.95) if is_boosting else b["core_c"]
		elif booster:
			var bl = booster_left
			var br = booster_right
			var bc = booster_core
			var blc = booster_left_core
			var brc = booster_right_core

			if is_boosting:
				# Center flame - big and magenta
				booster.points = PackedVector2Array([Vector2(-3, 18), Vector2(0, randf_range(36.0, 44.0)), Vector2(3, 18)])
				booster.width = randf_range(4.5, 6.0)
				booster.default_color = Color(1.0, 0.0, 0.47, 0.9)
				if bc:
					bc.points = PackedVector2Array([Vector2(-1.5, 18), Vector2(0, randf_range(30.0, 38.0)), Vector2(1.5, 18)])
					bc.default_color = Color(1.0, 0.7, 0.9, 0.95)
				# Wing flames - extended and magenta
				if bl:
					bl.points = PackedVector2Array([Vector2(-22, 17), Vector2(-21, randf_range(28.0, 34.0)), Vector2(-19, 17)])
					bl.width = randf_range(3.0, 4.5)
					bl.default_color = Color(1.0, 0.0, 0.47, 0.85)
				if br:
					br.points = PackedVector2Array([Vector2(22, 17), Vector2(21, randf_range(28.0, 34.0)), Vector2(19, 17)])
					br.width = randf_range(3.0, 4.5)
					br.default_color = Color(1.0, 0.0, 0.47, 0.85)
				if blc:
					blc.points = PackedVector2Array([Vector2(-21.5, 17), Vector2(-21, randf_range(24.0, 30.0)), Vector2(-20, 17)])
					blc.default_color = Color(1.0, 0.7, 0.9, 0.9)
				if brc:
					brc.points = PackedVector2Array([Vector2(21.5, 17), Vector2(21, randf_range(24.0, 30.0)), Vector2(20, 17)])
					brc.default_color = Color(1.0, 0.7, 0.9, 0.9)
			else:
				# Center flame - normal orange flicker
				booster.points = PackedVector2Array([Vector2(-3, 18), Vector2(0, randf_range(28.0, 34.0)), Vector2(3, 18)])
				booster.width = randf_range(3.0, 4.0)
				booster.default_color = Color(1.0, 0.45, 0.0, 0.85)
				if bc:
					bc.points = PackedVector2Array([Vector2(-1.5, 18), Vector2(0, randf_range(24.0, 30.0)), Vector2(1.5, 18)])
					bc.default_color = Color(1.0, 0.9, 0.4, 0.9)
				# Wing flames - normal orange
				if bl:
					bl.points = PackedVector2Array([Vector2(-22, 17), Vector2(-21, randf_range(22.0, 27.0)), Vector2(-19, 17)])
					bl.width = randf_range(2.0, 3.0)
					bl.default_color = Color(1.0, 0.4, 0.0, 0.75)
				if br:
					br.points = PackedVector2Array([Vector2(22, 17), Vector2(21, randf_range(22.0, 27.0)), Vector2(19, 17)])
					br.width = randf_range(2.0, 3.0)
					br.default_color = Color(1.0, 0.4, 0.0, 0.75)
				if blc:
					blc.points = PackedVector2Array([Vector2(-21.5, 17), Vector2(-21, randf_range(20.0, 24.0)), Vector2(-20, 17)])
					blc.default_color = Color(1.0, 0.85, 0.35, 0.85)
				if brc:
					brc.points = PackedVector2Array([Vector2(21.5, 17), Vector2(21, randf_range(20.0, 24.0)), Vector2(20, 17)])
					brc.default_color = Color(1.0, 0.85, 0.35, 0.85)

	# 6. Continuous HUD Sync during active status changes
	if want_boost or boost < max_boost or is_invulnerable:
		update_hud()

func _update_vfx_overlay(delta: float, vfx: Node) -> void:
	# Hexagonal energy shield aura
	if _shield_ring:
		if shield > 0:
			_shield_ring.visible = true
			_shield_pulse = maxf(_shield_pulse - delta * 2.5, 0.0)
			var breath := 0.96 + 0.04 * sin(_vfx_time * 3.5)
			var s := breath + _shield_pulse * 0.25
			_shield_ring.scale = Vector2(s, s)
			_shield_ring.rotation = _vfx_time * 0.45
			var base_a := 0.20 + _shield_pulse * 0.65
			var col := Color(0.0, 0.94, 1.0, base_a)
			if custom_laser_color != Color.TRANSPARENT:
				col = Color(custom_laser_color.r, custom_laser_color.g, custom_laser_color.b, base_a)
			_shield_ring.default_color = col
			_shield_ring.width = 1.8 + _shield_pulse * 2.5
		else:
			_shield_ring.visible = false

	# Rapid muzzle flash decay
	if _muzzle_flash and _muzzle_flash.visible:
		_muzzle_timer -= delta
		if _muzzle_timer <= 0.0:
			_muzzle_flash.visible = false
		else:
			var t := _muzzle_timer / 0.055
			_muzzle_flash.scale = Vector2(0.8 + (1.0 - t) * 0.5, 0.8 + (1.0 - t) * 0.5)
			_muzzle_flash.color.a = t

	# Wingtip contrails (lightweight 8-point additive ribbons)
	var show_trails: bool = vfx == null or bool(vfx.high_vfx_enabled)
	if _trail_left and _trail_right:
		if not show_trails or not visible:
			_trail_left.visible = false
			_trail_right.visible = false
		else:
			var trail_flow := 340.0 if is_boosting else 210.0
			for i in _trail_pts_l.size():
				_trail_pts_l[i].y += trail_flow * delta
			for i in _trail_pts_r.size():
				_trail_pts_r[i].y += trail_flow * delta

			var tip_l := to_global(Vector2(-23, 16))
			var tip_r := to_global(Vector2(23, 16))
			if _trail_pts_l.size() > 0 and _trail_pts_l[-1].distance_to(tip_l) > 120.0:
				_clear_trails()

			_trail_timer += delta
			if _trail_timer >= 0.025 or _trail_pts_l.is_empty():
				_trail_timer = 0.0
				_trail_pts_l.append(tip_l)
				_trail_pts_r.append(tip_r)
				if _trail_pts_l.size() > 8:
					_trail_pts_l.remove_at(0)
				if _trail_pts_r.size() > 8:
					_trail_pts_r.remove_at(0)

			var trail_col := Color(1.0, 0.08, 0.55, 0.72) if is_boosting else (
				Color(custom_laser_color.r, custom_laser_color.g, custom_laser_color.b, 0.35) if custom_laser_color != Color.TRANSPARENT else Color(0.0, 0.94, 1.0, 0.35)
			)
			_trail_left.default_color = trail_col
			_trail_right.default_color = trail_col
			_trail_left.width = 4.2 if is_boosting else 2.2
			_trail_right.width = 4.2 if is_boosting else 2.2
			_trail_left.points = _trail_pts_l
			_trail_right.points = _trail_pts_r
			var has_ribbon := _trail_pts_l.size() >= 2
			_trail_left.visible = has_ribbon
			_trail_right.visible = has_ribbon

func take_damage() -> void:
	if is_invulnerable or lives <= 0:
		return
	
	# Trigger screen shake, vignette flash, hit-stop, and hit burst
	var main_scene = _get_main()
	var vfx = main_scene.get("vfx_manager") if main_scene else null
	if main_scene and main_scene.has_method("spawn_player_hit_effect"):
		main_scene.spawn_player_hit_effect(global_position)
	if vfx:
		vfx.trigger_damage_flash()
		vfx.hit_stop(0.055, 0.08)
	
	if shield > 0:
		shield -= 1
		_shield_pulse = 1.0
		print("[Damage] Shield hit! Current shield: ", shield)
		SoundManager.play("shield_hit")
		trigger_haptic(100)
		if vfx:
			vfx.spawn_expanding_ring(global_position, Color(0.0, 0.95, 1.0, 0.95), 22.0, 3.2, 0.25, 3.0)
			vfx.spawn_floating_text(global_position + Vector2(0, -45), "SHIELD HIT", Color(0.2, 0.92, 1.0), 0.95)
		make_invulnerable(1.0) # Brief invulnerability
	else:
		lives = maxi(0, lives - 1)
		print("[Damage] Life lost! Current lives: ", lives)
		SoundManager.play("explosion", -4.0)
		trigger_haptic(250)
		if lives > 0:
			if vfx:
				vfx.spawn_expanding_ring(global_position, Color(1.0, 0.15, 0.25, 0.95), 20.0, 3.8, 0.3, 3.5)
				vfx.spawn_floating_text(global_position + Vector2(0, -45), "HULL HIT!", Color(1.0, 0.25, 0.3), 1.1)
			make_invulnerable(1.8) # Longer invulnerability for surviving hull hit
		else:
			is_invulnerable = true
			invun_timer = 3.0
			if has_node("ShootTimer"):
				get_node("ShootTimer").stop()
			set_deferred("monitoring", false)
			set_deferred("monitorable", false)
		
	# Lose weapon level on hit as penalty
	weapon_level = max(1, weapon_level - 1)
	
	update_hud()
	
	if lives <= 0:
		print("[Damage] Lives depleted. Triggering game over.")
		if main_scene and main_scene.has_method("trigger_game_over"):
			main_scene.trigger_game_over()

func make_invulnerable(duration: float) -> void:
	is_invulnerable = true
	invun_timer = duration
	flash_timer = 0.0

func update_hud() -> void:
	var main_scene = _get_main()
	if main_scene and main_scene.has_method("update_player_stats"):
		main_scene.update_player_stats(lives, shield, boost, bombs)
		
func use_bomb() -> void:
	if bombs <= 0:
		return
	bombs -= 1
	update_hud()
	SoundManager.play("explosion")
	trigger_haptic(350)
	
	# Create an additive visual shockwave from the ship
	var shockwave = Polygon2D.new()
	var points = PackedVector2Array()
	var num_points = 32
	for i in range(num_points):
		var angle = (i / float(num_points)) * TAU
		points.append(Vector2(cos(angle), sin(angle)) * 20.0)
	shockwave.polygon = points
	shockwave.material = _add_mat
	shockwave.color = Color(1.0, 0.85, 0.25, 0.78)
	shockwave.global_position = global_position
	get_parent().add_child(shockwave)
	
	var tween = create_tween()
	tween.set_ignore_time_scale(true)
	tween.tween_property(shockwave, "scale", Vector2(95.0, 95.0), 0.58).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tween.parallel().tween_property(shockwave, "color", Color(1.0, 0.2, 0.4, 0.0), 0.58)
	tween.tween_callback(shockwave.queue_free)
	
	# Massive screen shake, chromatic shockwave, hit-stop & callout
	var main_scene = _get_main()
	var vfx = main_scene.get("vfx_manager") if main_scene else null
	if vfx:
		vfx.add_trauma(0.92)
		vfx.hit_stop(0.08, 0.05)
		vfx.spawn_shockwave(global_position, 0.045, 1.15)
		vfx.spawn_expanding_ring(global_position, Color(1.0, 0.85, 0.2, 0.95), 24.0, 14.0, 0.42, 4.0)
		vfx.spawn_floating_text(global_position + Vector2(0, -55), "EMP NOVA!", Color(1.0, 0.88, 0.25), 1.3)
	elif main_scene and "shake_intensity" in main_scene:
		main_scene.shake_intensity = 40.0
		
	# Determine base bomb damage for bosses (scaled so it hurts but doesn't one-shot)
	var level = 1
	if main_scene and "current_level" in main_scene:
		level = main_scene.current_level
	var boss_damage = 15 + int(level * 1.5)
		
	# Set continuous clear timer
	bomb_active_timer = 0.6
	
	# Damage all bosses on screen
	var enemies = get_tree().get_nodes_in_group("enemies")
	for enemy in enemies:
		if enemy.has_method("take_damage"):
			if enemy.get("enemy_type") == 5:
				enemy.take_damage(boss_damage)

func _on_shoot_timer_timeout() -> void:
	shoot_laser()

func _trigger_muzzle_flash() -> void:
	if _muzzle_flash:
		_muzzle_flash.visible = true
		_muzzle_timer = 0.055
		_muzzle_flash.rotation = randf_range(-0.35, 0.35)
		var col := custom_laser_color if custom_laser_color != Color.TRANSPARENT else Color(1.0, 0.45, 0.55, 1.0)
		_muzzle_flash.color = Color(lerpf(col.r, 1.0, 0.55), lerpf(col.g, 1.0, 0.55), lerpf(col.b, 1.0, 0.55), 0.95)
	scale.y = 0.94

func shoot_laser() -> void:
	if not _is_player_active():
		return
	if laser_scene:
		var effective_level = weapon_level
		var main = _get_main()
		if main and "current_level" in main:
			var lvl = main.current_level
			if lvl < 15:
				effective_level = min(effective_level, 1)
			elif lvl < 25:
				effective_level = min(effective_level, 2)
			elif lvl < 35:
				effective_level = min(effective_level, 3)
			else:
				effective_level = min(effective_level, 4)
				
		if custom_laser_pattern != "single":
			_spawn_custom_pattern_lasers(effective_level)
		else:
			match effective_level:
				1:
					_spawn_single_laser(0.0, 0.0)
				2:
					_spawn_single_laser(-12.0, 0.0)
					_spawn_single_laser(12.0, 0.0)
				3:
					_spawn_single_laser(0.0, 0.0)
					_spawn_single_laser(-15.0, -10.0)
					_spawn_single_laser(15.0, 10.0)
				4:
					_spawn_single_laser(-6.0, 0.0)
					_spawn_single_laser(6.0, 0.0)
					_spawn_single_laser(-20.0, -15.0)
					_spawn_single_laser(20.0, 15.0)
				
		_trigger_muzzle_flash()
		SoundManager.play("laser", -8.0) # Quieter since it fires rapidly

func _spawn_custom_pattern_lasers(effective_level: int) -> void:
	match custom_laser_pattern:
		"triple":
			_spawn_single_laser(0.0, 0.0)
			_spawn_single_laser(-14.0, 0.0)
			_spawn_single_laser(14.0, 0.0)
			if effective_level >= 3:
				_spawn_single_laser(-24.0, -12.0)
				_spawn_single_laser(24.0, 12.0)
		"spread":
			_spawn_single_laser(0.0, 0.0)
			_spawn_single_laser(-10.0, -12.0)
			_spawn_single_laser(10.0, 12.0)
			if effective_level >= 2:
				_spawn_single_laser(-18.0, -22.0)
				_spawn_single_laser(18.0, 22.0)
		"burst":
			_spawn_single_laser(-8.0, 0.0)
			_spawn_single_laser(8.0, 0.0)
			if effective_level >= 2:
				_spawn_single_laser(-18.0, 0.0)
				_spawn_single_laser(18.0, 0.0)
		"wave":
			var t = Time.get_ticks_msec() / 1000.0
			var angle = sin(t * 8.0) * 12.0
			_spawn_single_laser(0.0, angle)
			_spawn_single_laser(-12.0, -angle)
			_spawn_single_laser(12.0, angle)
			if effective_level >= 3:
				_spawn_single_laser(-20.0, -angle * 1.5)
				_spawn_single_laser(20.0, angle * 1.5)
		_:
			_spawn_single_laser(0.0, 0.0)

func _spawn_single_laser(offset_x: float, rotation_deg: float) -> void:
	var laser = laser_scene.instantiate()
	laser.global_position = laser_spawn.global_position + Vector2(offset_x, 0)
	laser.rotation_degrees = rotation_deg
	# Adjust velocity vector based on rotation so it flies outward
	var rad = deg_to_rad(rotation_deg)
	laser.velocity = Vector2(sin(rad), -cos(rad)) * laser.speed
	if custom_laser_color != Color.TRANSPARENT:
		if laser.has_method("set_style"):
			laser.set_style(custom_laser_color, custom_bullet_width, custom_bullet_glow_width, custom_bullet_shape)
	get_parent().add_child(laser)
