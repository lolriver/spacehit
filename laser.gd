extends Area2D

@export var speed: float = 1000.0

var velocity: Vector2 = Vector2.ZERO

func _ready() -> void:
	# Connect to screen_exited signal to auto-free when offscreen
	var notifier = $VisibleOnScreenNotifier2D
	notifier.screen_exited.connect(_on_screen_exited)
	
	if velocity == Vector2.ZERO:
		velocity = Vector2(0, -speed)

func _physics_process(delta: float) -> void:
	# Move along velocity
	position += velocity * delta
	if position.y < -100.0 or position.y > 1400.0 or position.x < -100.0 or position.x > 820.0:
		queue_free()

func _on_screen_exited() -> void:
	queue_free()
