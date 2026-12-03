extends Area2D

enum PickupType { SHIELD, HEART, WEAPON, BOMB }

@export var pickup_type: int = PickupType.SHIELD
var speed: float = 120.0
var time_elapsed: float = 0.0
var _collected: bool = false

func _ready() -> void:
	setup_visual()
	area_entered.connect(_on_area_entered)

func setup_visual() -> void:
	var poly = $Polygon2D
	var outline = $Outline
	var glow = $Glow
	
	match pickup_type:
		PickupType.SHIELD:
			# Shield icon shape (hexagon)
			var pts = PackedVector2Array([
				Vector2(0, -14), Vector2(12, -7), Vector2(12, 7),
				Vector2(0, 14), Vector2(-12, 7), Vector2(-12, -7)
			])
			poly.polygon = pts
			poly.color = Color(0.0, 0.2, 0.25, 0.7)
			var closed_pts = pts.duplicate()
			closed_pts.append(pts[0])
			outline.points = closed_pts
			outline.default_color = Color(0.0, 0.94, 1.0, 1.0)
			glow.points = closed_pts
			glow.default_color = Color(0.0, 0.94, 1.0, 0.15)
			
			# Inner shield cross
			var cross = Line2D.new()
			cross.points = PackedVector2Array([Vector2(0, -8), Vector2(0, 8)])
			cross.width = 2.0
			cross.default_color = Color(0.0, 0.94, 1.0, 0.5)
			add_child(cross)
			var cross2 = Line2D.new()
			cross2.points = PackedVector2Array([Vector2(-6, 0), Vector2(6, 0)])
			cross2.width = 2.0
			cross2.default_color = Color(0.0, 0.94, 1.0, 0.5)
			add_child(cross2)
			
		PickupType.HEART:
			# Heart shape approximation
			var pts = PackedVector2Array([
				Vector2(0, 12), Vector2(-12, 0), Vector2(-10, -8),
				Vector2(-5, -12), Vector2(0, -8),
				Vector2(5, -12), Vector2(10, -8), Vector2(12, 0)
			])
			poly.polygon = pts
			poly.color = Color(0.25, 0.02, 0.08, 0.7)
			var closed_pts = pts.duplicate()
			closed_pts.append(pts[0])
			outline.points = closed_pts
			outline.default_color = Color(1.0, 0.0, 0.47, 1.0)
			glow.points = closed_pts
			glow.default_color = Color(1.0, 0.0, 0.47, 0.15)
			
		PickupType.WEAPON:
			# Star / Triangle shape for weapon upgrade
			var pts = PackedVector2Array([
				Vector2(0, -15), Vector2(10, 8), Vector2(-10, 8)
			])
			poly.polygon = pts
			poly.color = Color(0.8, 0.6, 0.0, 0.7)
			var closed_pts = pts.duplicate()
			closed_pts.append(pts[0])
			outline.points = closed_pts
			outline.default_color = Color(1.0, 0.8, 0.0, 1.0)
			glow.points = closed_pts
			glow.default_color = Color(1.0, 0.8, 0.0, 0.15)
			
			# Inner detail
			var cross = Line2D.new()
			cross.points = PackedVector2Array([Vector2(0, -6), Vector2(0, 4)])
			cross.width = 3.0
			cross.default_color = Color(1.0, 1.0, 1.0, 0.8)
			add_child(cross)
			
		PickupType.BOMB:
			# Circular bomb icon with a core
			var pts = PackedVector2Array()
			for i in 12:
				var angle = TAU * i / 12
				pts.append(Vector2(cos(angle), sin(angle)) * 10.0)
			poly.polygon = pts
			poly.color = Color(0.3, 0.2, 0.0, 0.8) # Dark yellow/brown
			var closed_pts = pts.duplicate()
			closed_pts.append(pts[0])
			outline.points = closed_pts
			outline.default_color = Color(1.0, 0.8, 0.1, 1.0) # Bright Yellow
			glow.points = closed_pts
			glow.default_color = Color(1.0, 0.8, 0.1, 0.2)
			
			# Red inner core
			var core = Polygon2D.new()
			var core_pts = PackedVector2Array()
			for i in 8:
				var angle = TAU * i / 8
				core_pts.append(Vector2(cos(angle), sin(angle)) * 4.0)
			core.polygon = core_pts
			core.color = Color(1.0, 0.2, 0.1, 1.0)
			add_child(core)

func _physics_process(delta: float) -> void:
	time_elapsed += delta
	position.y += speed * delta
	
	# Gentle pulsing glow
	var pulse = 0.8 + sin(time_elapsed * 5.0) * 0.2
	scale = Vector2(pulse, pulse)
	
	# Gentle floating side-to-side
	position.x += sin(time_elapsed * 3.0) * 0.5
	
	# Remove if off-screen
	if position.y > 1350:
		queue_free()

func _on_area_entered(area: Area2D) -> void:
	if _collected:
		return
	if area.is_in_group("player"):
		_collected = true
		set_deferred("monitoring", false)
		set_deferred("monitorable", false)
		apply_pickup(area)
		_spawn_pickup_flash()
		call_deferred("queue_free")

func apply_pickup(player_node: Area2D) -> void:
	var main_scene = get_tree().current_scene if (is_inside_tree() and get_tree()) else get_parent()
	var vfx = main_scene.get("vfx_manager") if main_scene else null
	match pickup_type:
		PickupType.SHIELD:
			player_node.shield = min(player_node.max_shield, player_node.shield + 1)
			player_node.update_hud()
			SoundManager.play("pickup_shield")
			if vfx:
				vfx.spawn_floating_text(global_position, "SHIELD +1", Color(0.0, 0.95, 1.0), 1.0)
				vfx.spawn_expanding_ring(global_position, Color(0.0, 0.95, 1.0, 0.9), 12.0, 3.2, 0.25, 2.5)
		PickupType.HEART:
			var max_l = player_node.get("max_lives") if "max_lives" in player_node else 3
			player_node.lives = min(max_l, player_node.lives + 1)
			player_node.update_hud()
			SoundManager.play("pickup_heart")
			if vfx:
				vfx.spawn_floating_text(global_position, "LIFE +1", Color(1.0, 0.2, 0.55), 1.05)
				vfx.spawn_expanding_ring(global_position, Color(1.0, 0.2, 0.55, 0.9), 12.0, 3.2, 0.25, 2.5)
		PickupType.WEAPON:
			if "weapon_level" in player_node:
				player_node.weapon_level = min(4, player_node.weapon_level + 1)
				SoundManager.play("pickup_shield")
				if vfx:
					vfx.spawn_floating_text(global_position, "WEAPON UP!", Color(1.0, 0.85, 0.15), 1.05)
					vfx.spawn_expanding_ring(global_position, Color(1.0, 0.85, 0.15, 0.9), 12.0, 3.2, 0.25, 2.5)
		PickupType.BOMB:
			if "bombs" in player_node:
				player_node.bombs = min(3, player_node.bombs + 1)
				player_node.update_hud()
				SoundManager.play("pickup_shield")
				if vfx:
					vfx.spawn_floating_text(global_position, "BOMB +1", Color(1.0, 0.72, 0.1), 1.05)
					vfx.spawn_expanding_ring(global_position, Color(1.0, 0.72, 0.1, 0.9), 12.0, 3.4, 0.25, 2.5)

func _spawn_pickup_flash() -> void:
	var flash_node = Node2D.new()
	flash_node.global_position = global_position
	var parent_node = get_parent()
	if parent_node:
		parent_node.add_child(flash_node)
	elif is_inside_tree() and get_tree() and get_tree().current_scene:
		get_tree().current_scene.add_child(flash_node)
	else:
		flash_node.queue_free()
		return
	
	var flash = Polygon2D.new()
	var points: PackedVector2Array = PackedVector2Array()
	for i in 6:
		var angle = TAU * i / 6
		points.append(Vector2(cos(angle), sin(angle)) * 10.0)
	flash.polygon = points
	
	match pickup_type:
		PickupType.SHIELD:
			flash.color = Color(0.0, 0.94, 1.0, 0.8)
		PickupType.HEART:
			flash.color = Color(1.0, 0.0, 0.47, 0.8)
		PickupType.WEAPON:
			flash.color = Color(1.0, 0.8, 0.0, 0.8)
		PickupType.BOMB:
			flash.color = Color(1.0, 0.8, 0.1, 0.8)
	
	flash_node.add_child(flash)
	
	var tween = flash_node.create_tween()
	tween.set_parallel(true)
	tween.tween_property(flash, "scale", Vector2(3.0, 3.0), 0.25).set_ease(Tween.EASE_OUT)
	tween.tween_property(flash, "color:a", 0.0, 0.25).set_ease(Tween.EASE_IN)
	tween.chain().tween_callback(flash_node.queue_free)
