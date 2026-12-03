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

# Sensitivity control
var sensitivity: float = 1.6 # Can be adjusted (1.0 to 3.0) via Settings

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
var last_clean_tap_time: float = 0.0
var last_clean_tap_pos: Vector2 = Vector2.ZERO
var double_tap_threshold: float = 0.40 # 400ms window between clean taps
var booster_flicker_timer: float = 0.0

var viewport_width: float = 720.0
var half_width: float = 30.0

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
	reset_player_stats()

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

func _reset_input_state() -> void:
	_active_taps.clear()
	_active_drag_key = -999
	_is_dragging = false
	last_clean_tap_time = 0.0
	last_clean_tap_pos = Vector2.ZERO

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
	bombs = 1
	is_invulnerable = false
	is_boosting = false
	is_double_tap_boosting = false
	_reset_input_state()
	visible = true
	set_process(true)
	
	# Safely re-enable monitoring properties
	set_deferred("monitoring", true)
	set_deferred("monitorable", true)
	
	var viewport_size = get_viewport_rect().size
	position = Vector2(viewport_size.x / 2.0, viewport_size.y - 120.0)
	_drag_target_x = position.x
	
	call_deferred("update_hud")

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
			_drag_target_x = event.position.x
		return
	elif event is InputEventMouseMotion:
		if _is_dragging and _active_drag_key == MOUSE_POINTER_KEY:
			_drag_target_x = event.position.x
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
			_drag_target_x = tap_pos.x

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
				if since_last >= 0.04 and since_last <= double_tap_threshold and tap_pos.distance_to(last_clean_tap_pos) <= 110.0:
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
	# Guard against missed mouse release events
	if _is_dragging and _active_drag_key == MOUSE_POINTER_KEY and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_is_dragging = false
		_active_drag_key = -999

	# 1. Movement: Smooth frame-rate-independent steering toward pointer X
	if _is_dragging:
		var target_x: float = clampf(_drag_target_x, half_width, viewport_width - half_width)
		var actual_speed: float = sensitivity * 15.0 * speed_multiplier
		if is_boosting:
			actual_speed *= 1.8 # 80% faster movement slide when boosting!
		var weight: float = 1.0 - exp(-actual_speed * delta)
		position.x = lerpf(position.x, target_x, weight)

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

	# 2. Invulnerability Flash Handler
	if is_invulnerable:
		invun_timer -= delta
		flash_timer += delta
		if flash_timer >= 0.08:
			flash_timer = 0.0
			visible = not visible
		if invun_timer <= 0.0:
			is_invulnerable = false
			visible = true

	# 3. Boost Overdrive Firing Speed Handler
	var main_scene = _get_main()
	var in_playground: bool = main_scene != null and bool(main_scene.get("playground_active"))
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
			update_hud()
	else:
		if shield >= max_shield:
			shield_recharge_timer = 0.0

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

func take_damage() -> void:
	if is_invulnerable:
		return
	
	# Trigger screen shake or hit visual in main if possible
	var main_scene = _get_main()
	if main_scene and main_scene.has_method("spawn_player_hit_effect"):
		main_scene.spawn_player_hit_effect(global_position)
	
	if shield > 0:
		shield -= 1
		print("[Damage] Shield hit! Current shield: ", shield)
		SoundManager.play("shield_hit")
		trigger_haptic(100)
		make_invulnerable(1.0) # Brief invulnerability
	else:
		lives -= 1
		print("[Damage] Life lost! Current lives: ", lives)
		SoundManager.play("explosion", -4.0)
		trigger_haptic(250)
		make_invulnerable(1.8) # Longer invulnerability for life loss
		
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
	
	# Create a visual shockwave from the ship
	var shockwave = Polygon2D.new()
	var points = PackedVector2Array()
	var num_points = 32
	for i in range(num_points):
		var angle = (i / float(num_points)) * TAU
		points.append(Vector2(cos(angle), sin(angle)) * 20.0)
	shockwave.polygon = points
	shockwave.color = Color(1.0, 0.8, 0.2, 0.7)
	shockwave.global_position = global_position
	get_parent().add_child(shockwave)
	
	var tween = create_tween()
	tween.tween_property(shockwave, "scale", Vector2(100.0, 100.0), 0.6).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tween.parallel().tween_property(shockwave, "color", Color(1.0, 0.1, 0.1, 0.0), 0.6)
	tween.tween_callback(shockwave.queue_free)
	
	# Massive screen shake
	var main_scene = _get_main()
	if main_scene and "shake_intensity" in main_scene:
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

func shoot_laser() -> void:
	if not is_visible_in_tree():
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
