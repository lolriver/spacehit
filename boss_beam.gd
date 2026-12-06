extends Area2D

var warning_time: float = 1.2
var active_time: float = 1.0
var beam_color: Color = Color(1.0, 0.14, 0.45, 1.0)
var beam_length: float = 1150.0
var beam_width: float = 36.0
var sweep_rate: float = 0.0
var anchor_node: Node2D = null
var anchor_offset: Vector2 = Vector2.ZERO
var _anchor_had_target: bool = false

var elapsed_time: float = 0.0
var is_active: bool = false
var damage_delivered: bool = false

@onready var line: Line2D = $Line2D
@onready var collision_shape: CollisionShape2D = $CollisionShape2D

var _charge_ring: Line2D
var _glow_line: Line2D
var _add_mat: CanvasItemMaterial

static var _shared_add_mat: CanvasItemMaterial = null

static func _get_add_mat() -> CanvasItemMaterial:
	if not _shared_add_mat:
		_shared_add_mat = CanvasItemMaterial.new()
		_shared_add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	return _shared_add_mat

func _ready() -> void:
	collision_shape.disabled = true
	_add_mat = _get_add_mat()
	_anchor_had_target = (anchor_node != null)
	if anchor_node != null and is_instance_valid(anchor_node) and anchor_node.is_inside_tree():
		global_position = anchor_node.global_position + anchor_offset
	if beam_length < 1380.0 and absf(rotation) > 0.02:
		beam_length = 1480.0

	line.width = 2.5
	line.material = _add_mat
	line.default_color = Color(beam_color.r, beam_color.g, beam_color.b, 0.48)

	area_entered.connect(_on_area_entered)
	line.points = PackedVector2Array([Vector2(0, 0), Vector2(0, beam_length)])

	var shape := RectangleShape2D.new()
	shape.size = Vector2(maxf(beam_width + 4.0, 26.0), beam_length)
	collision_shape.shape = shape
	collision_shape.position = Vector2(0, beam_length * 0.5)

	# Charging reticle ring at emitter nozzle
	_charge_ring = Line2D.new()
	_charge_ring.closed = true
	_charge_ring.width = 2.5
	_charge_ring.default_color = Color(beam_color.r, beam_color.g, beam_color.b, 0.88)
	_charge_ring.material = _add_mat
	var rpts := PackedVector2Array()
	for i in 16:
		var a := TAU * i / 16.0
		rpts.append(Vector2(cos(a), sin(a)) * 32.0)
	_charge_ring.points = rpts
	add_child(_charge_ring)

func _process(delta: float) -> void:
	if _anchor_had_target:
		var anchor_ok := anchor_node != null and is_instance_valid(anchor_node) and anchor_node.is_inside_tree()
		if anchor_ok:
			if (anchor_node.get("_dead") == true) or (anchor_node.get("_is_fusing") == true):
				anchor_ok = false
			else:
				var p := anchor_node.get_parent()
				if p and ((p.get("_dead") == true) or (p.get("_is_fusing") == true)):
					anchor_ok = false
		if anchor_ok:
			global_position = anchor_node.global_position + anchor_offset
		else:
			if not is_active:
				queue_free()
				return
			anchor_node = null
			_anchor_had_target = false

	elapsed_time += delta
	if not is_active:
		var t_norm := clampf(elapsed_time / maxf(warning_time, 0.05), 0.0, 1.0)
		var pulse := 0.5 + 0.5 * sin(elapsed_time * 28.0)
		line.width = 2.0 + t_norm * 5.0
		line.default_color = Color(
			lerpf(beam_color.r, 1.0, pulse * 0.25),
			lerpf(beam_color.g, 1.0, pulse * 0.30),
			lerpf(beam_color.b, 1.0, pulse * 0.25),
			0.35 + pulse * 0.48
		)
		if is_instance_valid(_charge_ring):
			var s := lerpf(1.6, 0.35, t_norm)
			_charge_ring.scale = Vector2(s, s)
			_charge_ring.rotation += delta * (5.0 + absf(sweep_rate) * 2.5)

		if elapsed_time >= warning_time:
			is_active = true
			elapsed_time = 0.0
			collision_shape.disabled = false
			if is_instance_valid(_charge_ring):
				_charge_ring.queue_free()

			line.width = beam_width
			line.default_color = Color(lerpf(beam_color.r, 1.0, 0.72), lerpf(beam_color.g, 1.0, 0.72), lerpf(beam_color.b, 1.0, 0.72), 1.0)

			_glow_line = Line2D.new()
			_glow_line.points = line.points
			_glow_line.width = beam_width * 1.78
			_glow_line.material = _add_mat
			_glow_line.default_color = Color(beam_color.r, beam_color.g, beam_color.b, 0.72)
			add_child(_glow_line)
			move_child(_glow_line, 0)

			var main = get_tree().current_scene if (is_inside_tree() and get_tree()) else null
			if not main and get_parent() and "shake_intensity" in get_parent():
				main = get_parent()
			if main and "shake_intensity" in main:
				main.shake_intensity = maxf(main.shake_intensity, 20.0)
			if main and main.get("vfx_manager"):
				main.vfx_manager.spawn_expanding_ring(global_position, Color(beam_color.r, beam_color.g, beam_color.b, 0.9), 18.0, 4.5, 0.35, 3.5)
	else:
		if not damage_delivered:
			check_initial_overlaps()
		if absf(sweep_rate) > 0.001 and elapsed_time < active_time:
			rotation += sweep_rate * delta
		# Subtle beam energy shimmer
		line.width = beam_width - 2.0 + sin(elapsed_time * 40.0) * 3.8

		if elapsed_time >= active_time:
			collision_shape.disabled = true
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
