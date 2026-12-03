extends Area2D

@export var speed: float = 550.0
var velocity: Vector2 = Vector2.ZERO
var is_homing: bool = false

func _ready() -> void:
	# Clean up bullet when offscreen
	$VisibleOnScreenNotifier2D.screen_exited.connect(queue_free)
	area_entered.connect(_on_area_entered)
	# Sync glow tint if line color was customized before _ready
	var line := get_node_or_null("Line2D")
	var glow := get_node_or_null("Glow")
	if line and glow:
		var c: Color = line.default_color
		glow.default_color = Color(c.r, c.g, c.b, 0.30)

func set_bullet_color(col: Color) -> void:
	var line := get_node_or_null("Line2D")
	if line:
		line.default_color = col
	var glow := get_node_or_null("Glow")
	if glow:
		glow.default_color = Color(col.r, col.g, col.b, 0.30)
	var core := get_node_or_null("Core")
	if core:
		core.color = Color(lerpf(col.r, 1.0, 0.65), lerpf(col.g, 1.0, 0.65), lerpf(col.b, 1.0, 0.65), 1.0)

func _physics_process(delta: float) -> void:
	# Homing tracking logic
	if is_homing:
		var scene = get_tree().current_scene if (is_inside_tree() and get_tree()) else null
		if not scene and get_parent():
			scene = get_parent()
		var player_node = scene.get_node_or_null("Player") if scene else null
		if player_node:
			var target_x = player_node.global_position.x
			position.x = lerp(position.x, target_x, 1.8 * delta)

	# Move using custom velocity if set, otherwise standard straight down
	if velocity != Vector2.ZERO:
		position += velocity * delta
		rotation = velocity.angle() - PI * 0.5
	else:
		position.y += speed * delta

	if position.y > 1380.0 or position.y < -150.0 or position.x < -150.0 or position.x > 870.0:
		queue_free()

func _on_area_entered(area: Area2D) -> void:
	if area.is_in_group("player"):
		if area.has_method("take_damage"):
			area.take_damage()
		queue_free()
