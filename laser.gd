extends Area2D

@export var speed: float = 1000.0

var velocity: Vector2 = Vector2.ZERO

func _ready() -> void:
	# Connect to screen_exited signal to auto-free when offscreen
	var notifier = $VisibleOnScreenNotifier2D
	notifier.screen_exited.connect(_on_screen_exited)
	
	if velocity == Vector2.ZERO:
		velocity = Vector2(0, -speed)

func set_style(color: Color, width: float = 3.0, glow_width: float = 10.0, shape: String = "bolt") -> void:
	var line = get_node_or_null("Line2D")
	if line:
		line.default_color = color
		line.width = width
	var glow = get_node_or_null("Glow")
	if glow:
		glow.default_color = Color(color.r, color.g, color.b, 0.25)
		glow.width = glow_width
	var tip = get_node_or_null("Tip")
	if tip:
		tip.color = Color(lerp(color.r, 1.0, 0.5), lerp(color.g, 1.0, 0.5), lerp(color.b, 1.0, 0.5), 1.0)
		match shape:
			"orb":
				tip.polygon = PackedVector2Array([Vector2(0, -12), Vector2(-4, -10), Vector2(0, -8), Vector2(4, -10)])
			"dart":
				tip.polygon = PackedVector2Array([Vector2(0, -16), Vector2(-2, -10), Vector2(0, -8), Vector2(2, -10)])
			"diamond":
				tip.polygon = PackedVector2Array([Vector2(0, -15), Vector2(-5, -10), Vector2(0, -5), Vector2(5, -10)])
			"beam":
				tip.polygon = PackedVector2Array([Vector2(-width * 0.5, -10), Vector2(width * 0.5, -10), Vector2(width * 0.5, 10), Vector2(-width * 0.5, 10)])
			_:
				tip.polygon = PackedVector2Array([Vector2(0, -14), Vector2(-3, -10), Vector2(0, -6), Vector2(3, -10)])

func _physics_process(delta: float) -> void:
	# Move along velocity
	position += velocity * delta
	if position.y < -100.0 or position.y > 1400.0 or position.x < -100.0 or position.x > 820.0:
		queue_free()

func _on_screen_exited() -> void:
	queue_free()
