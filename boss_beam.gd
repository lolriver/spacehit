extends Area2D

var warning_time: float = 1.2
var active_time: float = 1.0

var elapsed_time: float = 0.0
var is_active: bool = false
var damage_delivered: bool = false

@onready var line: Line2D = $Line2D
@onready var collision_shape: CollisionShape2D = $CollisionShape2D

var _charge_ring: Line2D
var _add_mat: CanvasItemMaterial

func _ready() -> void:
	collision_shape.disabled = true
	_add_mat = CanvasItemMaterial.new()
	_add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD

	line.width = 2.5
	line.material = _add_mat
	line.default_color = Color(1.0, 0.15, 0.25, 0.45)

	area_entered.connect(_on_area_entered)
	line.points = PackedVector2Array([Vector2(0, 0), Vector2(0, 1150)])

	var shape := RectangleShape2D.new()
	shape.size = Vector2(40.0, 1150.0)
	collision_shape.shape = shape
	collision_shape.position = Vector2(0, 575.0)

	# Charging reticle ring at emitter nozzle
	_charge_ring = Line2D.new()
	_charge_ring.closed = true
	_charge_ring.width = 2.5
	_charge_ring.default_color = Color(1.0, 0.15, 0.45, 0.85)
	_charge_ring.material = _add_mat
	var rpts := PackedVector2Array()
	for i in 16:
		var a := TAU * i / 16.0
		rpts.append(Vector2(cos(a), sin(a)) * 32.0)
	_charge_ring.points = rpts
	add_child(_charge_ring)

func _process(delta: float) -> void:
	elapsed_time += delta
	if not is_active:
		var t_norm := clampf(elapsed_time / warning_time, 0.0, 1.0)
		var pulse := 0.5 + 0.5 * sin(elapsed_time * 28.0)
		line.width = 2.0 + t_norm * 5.0
		line.default_color = Color(1.0, 0.12 + pulse * 0.3, 0.3, 0.35 + pulse * 0.45)
		if is_instance_valid(_charge_ring):
			var s := lerpf(1.6, 0.35, t_norm)
			_charge_ring.scale = Vector2(s, s)
			_charge_ring.rotation += delta * 5.0

		if elapsed_time >= warning_time:
			is_active = true
			elapsed_time = 0.0
			collision_shape.disabled = false
			if is_instance_valid(_charge_ring):
				_charge_ring.queue_free()

			line.width = 36.0
			line.default_color = Color(1.0, 0.94, 1.0, 1.0)

			var glow := Line2D.new()
			glow.points = line.points
			glow.width = 64.0
			glow.material = _add_mat
			glow.default_color = Color(1.0, 0.05, 0.50, 0.72)
			add_child(glow)
			move_child(glow, 0)

			var main = get_tree().current_scene if (is_inside_tree() and get_tree()) else null
			if not main and get_parent() and "shake_intensity" in get_parent():
				main = get_parent()
			if main and "shake_intensity" in main:
				main.shake_intensity = 22.0
			if main and main.get("vfx_manager"):
				main.vfx_manager.spawn_expanding_ring(global_position, Color(1.0, 0.1, 0.55, 0.9), 18.0, 4.5, 0.35, 3.5)
	else:
		if not damage_delivered:
			check_initial_overlaps()
		# Subtle beam energy shimmer
		line.width = 34.0 + sin(elapsed_time * 40.0) * 4.0

		if elapsed_time >= active_time:
			modulate.a = lerp(modulate.a, 0.0, 8.0 * delta)
			if modulate.a < 0.05:
				queue_free()

func check_initial_overlaps() -> void:
	if damage_delivered or not is_inside_tree():
		return
	for area in get_overlapping_areas():
		if area.is_in_group("player"):
			_on_area_entered(area)
			break

func _on_area_entered(area: Area2D) -> void:
	if is_active and not damage_delivered and area.is_in_group("player"):
		if area.has_method("take_damage"):
			damage_delivered = true
			area.take_damage()
