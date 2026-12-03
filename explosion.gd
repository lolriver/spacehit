extends CPUParticles2D

var _timer: float = 0.0
var ring_color: Color = Color(1.0, 0.55, 0.2, 0.9)

static var _shared_add_mat: CanvasItemMaterial = null

static func _get_add_mat() -> CanvasItemMaterial:
	if not _shared_add_mat:
		_shared_add_mat = CanvasItemMaterial.new()
		_shared_add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	return _shared_add_mat

func _ready() -> void:
	emitting = true
	_spawn_flash()
	_spawn_ring()

func _process(delta: float) -> void:
	_timer += delta
	if _timer >= lifetime + 0.05:
		queue_free()

func _spawn_flash() -> void:
	var flash := Polygon2D.new()
	var points: PackedVector2Array = PackedVector2Array()
	var sides := 10
	for i in sides:
		var angle := TAU * i / float(sides)
		points.append(Vector2(cos(angle), sin(angle)) * 13.0)
	flash.polygon = points
	flash.color = Color(1.0, 0.96, 0.85, 0.95)
	flash.material = _get_add_mat()
	flash.scale = Vector2(0.5, 0.5)
	add_child(flash)

	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(flash, "scale", Vector2(2.4, 2.4), 0.16).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	tween.tween_property(flash, "color:a", 0.0, 0.16).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
	tween.chain().tween_callback(flash.queue_free)

func _spawn_ring() -> void:
	var ring := Line2D.new()
	ring.closed = true
	ring.width = 2.6
	ring.default_color = ring_color
	ring.material = _get_add_mat()
	var pts := PackedVector2Array()
	var sides := 18
	for i in sides:
		var angle := TAU * i / float(sides)
		pts.append(Vector2(cos(angle), sin(angle)) * 11.0)
	ring.points = pts
	ring.scale = Vector2(0.5, 0.5)
	add_child(ring)

	var tween := create_tween()
	tween.set_parallel(true)
	tween.tween_property(ring, "scale", Vector2(3.6, 3.6), 0.26).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tween.tween_property(ring, "default_color:a", 0.0, 0.26).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(ring.queue_free)
