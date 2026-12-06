extends Area2D

@export var speed: float = 550.0
var velocity: Vector2 = Vector2.ZERO
var is_homing: bool = false

var bullet_mode: String = "normal"
var wave_amp: float = 90.0
var wave_freq: float = 8.5
var wave_phase: float = 0.0
var return_accel: float = 460.0
var split_time: float = 0.50
var split_count: int = 3
var bounces_left: int = 2
var accel_delay: float = 0.34
var max_accel_mult: float = 2.45
var orbit_center: Vector2 = Vector2.ZERO
var orbit_time: float = 0.48
var orbit_omega: float = 4.2
var orbit_radius: float = 92.0
var orbit_angle: float = 0.0
var orbit_anchor: Node2D = null
var orbit_offset: Vector2 = Vector2.ZERO

var _age: float = 0.0
var _bullet_color: Color = Color(1.0, 0.12, 0.48, 1.0)
var _boom_sign: float = 1.0
var _split_done: bool = false
var _orbit_released: bool = false
var _base_velocity: Vector2 = Vector2.ZERO
var _halo_ring: Line2D = null

static var _cached_self_scene: PackedScene = null
static var _shared_add_mat: CanvasItemMaterial = null

static func _get_self_scene() -> PackedScene:
	if not _cached_self_scene:
		_cached_self_scene = load("res://enemy_bullet.tscn")
	return _cached_self_scene

static func _get_add_mat() -> CanvasItemMaterial:
	if not _shared_add_mat:
		_shared_add_mat = CanvasItemMaterial.new()
		_shared_add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	return _shared_add_mat

func _ready() -> void:
	# Clean up bullet when offscreen (boomerang/ricochet/orbit use generous arena bounds instead)
	var vn := get_node_or_null("VisibleOnScreenNotifier2D") as VisibleOnScreenNotifier2D
	if vn and not (bullet_mode in ["boomerang", "ricochet", "orbit_release"]):
		vn.screen_exited.connect(queue_free)
	area_entered.connect(_on_area_entered)
	# Sync glow tint if line color was customized before _ready
	var line := get_node_or_null("Line2D")
	var glow := get_node_or_null("Glow")
	if line and glow:
		var c: Color = line.default_color
		_bullet_color = c
		glow.default_color = Color(c.r, c.g, c.b, 0.30)
	if velocity != Vector2.ZERO:
		_base_velocity = velocity
	else:
		_base_velocity = Vector2(0.0, speed)
	if bullet_mode == "boomerang":
		_boom_sign = -signf(_base_velocity.x) if absf(_base_velocity.x) > 8.0 else (1.0 if randf() < 0.5 else -1.0)
	_apply_mode_visuals()

func set_bullet_color(col: Color) -> void:
	_bullet_color = col
	var line := get_node_or_null("Line2D")
	if line:
		line.default_color = col
	var glow := get_node_or_null("Glow")
	if glow:
		glow.default_color = Color(col.r, col.g, col.b, 0.30)
	var core := get_node_or_null("Core")
	if core:
		core.color = Color(lerpf(col.r, 1.0, 0.65), lerpf(col.g, 1.0, 0.65), lerpf(col.b, 1.0, 0.65), 1.0)
	if _halo_ring and is_instance_valid(_halo_ring):
		_halo_ring.default_color = Color(col.r, col.g, col.b, 0.85)

func configure_mode(mode_name: String, params: Dictionary = {}) -> void:
	bullet_mode = mode_name
	for k in params.keys():
		set(k, params[k])
	if velocity != Vector2.ZERO:
		_base_velocity = velocity
	elif _base_velocity == Vector2.ZERO:
		_base_velocity = Vector2(0.0, speed)
	if bullet_mode == "boomerang":
		_boom_sign = -signf(_base_velocity.x) if absf(_base_velocity.x) > 8.0 else (-1.0 if global_position.x > 360.0 else 1.0)
	elif bullet_mode == "accelerating":
		velocity = _base_velocity * 0.34
	if bullet_mode in ["boomerang", "ricochet", "orbit_release"]:
		var vn := get_node_or_null("VisibleOnScreenNotifier2D") as VisibleOnScreenNotifier2D
		if vn and vn.screen_exited.is_connected(queue_free):
			vn.screen_exited.disconnect(queue_free)
	if is_inside_tree():
		_apply_mode_visuals()

func _apply_mode_visuals() -> void:
	var line := get_node_or_null("Line2D") as Line2D
	var glow := get_node_or_null("Glow") as Line2D
	var core := get_node_or_null("Core") as Polygon2D
	if not line or not core:
		return

	if _halo_ring and is_instance_valid(_halo_ring):
		_halo_ring.queue_free()
		_halo_ring = null

	match bullet_mode:
		"sine_wave":
			line.points = PackedVector2Array([Vector2(-4, -10), Vector2(3, -3), Vector2(-3, 3), Vector2(4, 10)])
			line.width = 3.6
			if glow:
				glow.points = line.points
				glow.width = 12.0
			core.polygon = PackedVector2Array([Vector2(0, 10), Vector2(-5, 0), Vector2(0, -10), Vector2(5, 0)])
		"boomerang":
			var pts := PackedVector2Array([
				Vector2(-13, -7), Vector2(-4, -12), Vector2(6, -9), Vector2(13, 0), Vector2(6, 9), Vector2(-4, 12), Vector2(-13, 7),
				Vector2(-3, 3), Vector2(4, 0), Vector2(-3, -3)
			])
			core.polygon = pts
			line.points = PackedVector2Array([Vector2(-12, -7), Vector2(-3, -11), Vector2(7, -8), Vector2(12, 0), Vector2(7, 8), Vector2(-3, 11), Vector2(-12, 7)])
			line.width = 3.4
			if glow:
				glow.points = line.points
				glow.width = 11.5
		"cluster_split":
			var hex := PackedVector2Array()
			for i in range(6):
				var a := TAU * float(i) / 6.0
				hex.append(Vector2(cos(a), sin(a)) * 8.5)
			core.polygon = hex
			line.points = PackedVector2Array([Vector2(-6, 0), Vector2(6, 0)])
			line.width = 6.0
			if glow:
				glow.points = PackedVector2Array([Vector2(0, -8), Vector2(0, 8)])
				glow.width = 18.0
			_add_halo_ring(13.0, 6)
		"ricochet":
			var saw := PackedVector2Array()
			for i in range(12):
				var a := TAU * float(i) / 12.0
				var r := 11.5 if (i % 2 == 0) else 5.5
				saw.append(Vector2(cos(a), sin(a)) * r)
			core.polygon = saw
			var rim := PackedVector2Array(saw)
			rim.append(saw[0])
			line.points = rim
			line.width = 2.6
			if glow:
				glow.points = rim
				glow.width = 9.0
			_add_halo_ring(13.5, 10)
		"accelerating":
			line.points = PackedVector2Array([Vector2(0, -14), Vector2(0, 14)])
			line.width = 3.6
			if glow:
				glow.points = PackedVector2Array([Vector2(0, -17), Vector2(0, 17)])
				glow.width = 13.0
			core.polygon = PackedVector2Array([Vector2(0, 16), Vector2(-4, 4), Vector2(0, -10), Vector2(4, 4)])
		"orbit_release":
			var orb := PackedVector2Array()
			for i in range(8):
				var a := TAU * float(i) / 8.0
				orb.append(Vector2(cos(a), sin(a)) * 7.0)
			core.polygon = orb
			if glow:
				glow.points = PackedVector2Array([Vector2(0, -5), Vector2(0, 5)])
				glow.width = 15.0
			_add_halo_ring(11.5, 8)
		_:
			pass

func _add_halo_ring(rad: float, sides: int) -> void:
	_halo_ring = Line2D.new()
	_halo_ring.closed = true
	_halo_ring.width = 1.9
	_halo_ring.material = _get_add_mat()
	_halo_ring.default_color = Color(_bullet_color.r, _bullet_color.g, _bullet_color.b, 0.85)
	var pts := PackedVector2Array()
	for i in range(sides):
		var a := TAU * float(i) / float(sides)
		pts.append(Vector2(cos(a), sin(a)) * rad)
	_halo_ring.points = pts
	add_child(_halo_ring)

func _physics_process(delta: float) -> void:
	_age += delta
	var scene := get_tree().current_scene if (is_inside_tree() and get_tree()) else null
	if not scene and get_parent():
		scene = get_parent()

	# Homing tracking logic
	if is_homing:
		var player_node = scene.get_node_or_null("Player") if scene else null
		if player_node:
			var target_x: float = player_node.global_position.x
			position.x = lerp(position.x, target_x, 1.8 * delta)

	match bullet_mode:
		"sine_wave":
			if _base_velocity == Vector2.ZERO:
				_base_velocity = velocity if velocity != Vector2.ZERO else Vector2(0.0, speed)
			var forward_dir: Vector2 = _base_velocity.normalized()
			var perp := Vector2(-forward_dir.y, forward_dir.x)
			var wave_vel: Vector2 = perp * cos(_age * wave_freq + wave_phase) * wave_amp * wave_freq * 0.48
			position += (_base_velocity + wave_vel) * delta
			rotation = (_base_velocity + wave_vel).angle() - PI * 0.5
			if _halo_ring and is_instance_valid(_halo_ring):
				_halo_ring.rotation += delta * 6.0
		"boomerang":
			rotation += 14.0 * delta
			velocity.x += _boom_sign * return_accel * delta
			velocity.y = minf(velocity.y + 150.0 * delta, 440.0)
			position += velocity * delta
			scale = Vector2.ONE * (1.0 + 0.14 * sin(_age * 16.0))
		"cluster_split":
			rotation += 4.2 * delta
			if _halo_ring and is_instance_valid(_halo_ring):
				var p := 1.0 + 0.24 * sin(_age * 20.0)
				_halo_ring.scale = Vector2(p, p)
			if velocity != Vector2.ZERO:
				position += velocity * delta
			else:
				position.y += speed * delta
			if not _split_done and _age >= split_time and position.y > 90.0 and position.y < 920.0:
				_trigger_cluster_split(scene)
				return
		"ricochet":
			rotation += 15.0 * delta
			if velocity != Vector2.ZERO:
				position += velocity * delta
			else:
				position.y += speed * delta
			if bounces_left > 0:
				var bounced := false
				if position.x <= 22.0 and velocity.x < 0.0:
					position.x = 22.0
					velocity.x = absf(velocity.x)
					bounced = true
				elif position.x >= 698.0 and velocity.x > 0.0:
					position.x = 698.0
					velocity.x = -absf(velocity.x)
					bounced = true
				elif position.y <= 32.0 and velocity.y < 0.0:
					position.y = 32.0
					velocity.y = absf(velocity.y)
					bounced = true
				if bounced:
					bounces_left -= 1
					scale = Vector2(1.42, 1.42)
					var vfx = scene.get("vfx_manager") if scene else null
					if vfx:
						vfx.spawn_expanding_ring(global_position, _bullet_color, 18.0, 2.5, 0.22, 1.8)
			scale = scale.lerp(Vector2.ONE, clampf(delta * 10.0, 0.0, 1.0))
		"accelerating":
			if _base_velocity == Vector2.ZERO:
				_base_velocity = velocity if velocity != Vector2.ZERO else Vector2(0.0, speed)
			if _age < accel_delay:
				velocity = _base_velocity * 0.34
				scale = Vector2.ONE * (0.9 + 0.25 * sin(_age * 30.0))
			else:
				var ramp := clampf((_age - accel_delay) / 0.45, 0.0, 1.0)
				velocity = _base_velocity * lerpf(0.45, max_accel_mult, ramp * ramp)
				scale = Vector2(1.0, lerpf(1.0, 1.38, ramp))
			position += velocity * delta
			rotation = velocity.angle() - PI * 0.5
		"orbit_release":
			if not _orbit_released:
				orbit_angle += orbit_omega * delta
				if orbit_anchor != null and is_instance_valid(orbit_anchor) and orbit_anchor.is_inside_tree() and orbit_anchor.get("_dead") != true and orbit_anchor.get("_is_fusing") != true:
					orbit_center = orbit_anchor.global_position + orbit_offset
				position = orbit_center + Vector2(cos(orbit_angle), sin(orbit_angle)) * orbit_radius
				rotation = orbit_angle
				if _age >= orbit_time:
					_orbit_released = true
					var sling := Vector2(cos(orbit_angle), absf(sin(orbit_angle)) * 0.65 + 0.55).normalized()
					velocity = sling * maxf(_base_velocity.length(), 340.0)
			else:
				position += velocity * delta
				rotation = velocity.angle() - PI * 0.5
		_:
			# Move using custom velocity if set, otherwise standard straight down
			if velocity != Vector2.ZERO:
				position += velocity * delta
				rotation = velocity.angle() - PI * 0.5
			else:
				position.y += speed * delta

	if _age > 6.5 or position.y > 1380.0 or position.y < -150.0 or position.x < -150.0 or position.x > 870.0:
		queue_free()

func _trigger_cluster_split(scene: Node) -> void:
	_split_done = true
	var parent := get_parent()
	if not parent or (scene and scene.get("_is_stage_clearing") == true):
		queue_free()
		return
	var vfx = scene.get("vfx_manager") if scene else null
	if vfx:
		vfx.spawn_expanding_ring(global_position, _bullet_color, 26.0, 3.0, 0.28, 2.2)
	var b_sc := _get_self_scene()
	if b_sc:
		var n: int = maxi(split_count, 2)
		for i in range(n):
			var t := float(i) / float(n - 1) - 0.5
			var ang := t * 1.15
			var shard := b_sc.instantiate()
			shard.global_position = global_position
			shard.velocity = Vector2(sin(ang) * 390.0, cos(ang) * 390.0)
			if shard.has_method("set_bullet_color"):
				shard.set_bullet_color(Color(lerpf(_bullet_color.r, 1.0, 0.3), lerpf(_bullet_color.g, 1.0, 0.2), lerpf(_bullet_color.b, 1.0, 0.3), 1.0))
			parent.call_deferred("add_child", shard)
	queue_free()

func _on_area_entered(area: Area2D) -> void:
	if area.is_in_group("player"):
		if area.has_method("take_damage"):
			area.take_damage()
		queue_free()
