extends Area2D

## Stage 50 Final Boss: THE OMEGA CORE — 3-Part Nesting Singularity Citadel
##   Part 1 (WHOLE — scale 1.06, 240 HP): Aegis Citadel + Left/Right Shield Pylons + Rail Prison
##   Part 2 (SMALL — scale 0.68, 225 HP): Exposed Reactor Prism Core + Double-Helix Storm + Gravity Mines
##   Part 3 (VERY SMALL & POWERFUL — scale 0.44, 210 HP): Singularity Heart + 2x Overheat + Spiral Nova + SAFE Sweeps

@export var speed: float = 95.0
@export var omega_part: int = 1 # 1: Whole Citadel, 2: Small Prism Core, 3: Very Small Heart
@export var explosion_scene: PackedScene = preload("res://explosion.tscn")
@export var bullet_scene: PackedScene = preload("res://enemy_bullet.tscn")
@export var beam_scene: PackedScene = preload("res://boss_beam.tscn")
@export var enemy_scene: PackedScene = preload("res://enemy.tscn")

static var _cached_omega_scene: PackedScene = null
static func _get_omega_scene() -> PackedScene:
	if not _cached_omega_scene:
		_cached_omega_scene = load("res://omega_core.tscn")
	return _cached_omega_scene

var enemy_type: int = 5
var boss_profile: int = 4
var is_boss_shielded: bool = false
var is_boss_arrived: bool = false
var boss_target_y: float = 290.0
var boss_hover_timer: float = 0.0

var max_health: int = 240
var health: int = 240
var sub_phase: int = 1 # Kept synced to omega_part (1 / 2 / 3)
var time_elapsed: float = 0.0
var spawn_x: float = 360.0
var damage_flash_timer: float = 0.0
var _punch_scale: float = 1.0
var _emerge_invun_timer: float = 0.0
var _accent_color: Color = Color(1.0, 0.14, 0.34, 1.0)
var _dead: bool = false

# Visual Rig Nodes (all scaled inside _visual_root so BossHPOverlay stays crisp 1.0 scale)
var _visual_root: Node2D = null
var _outer_ring: Node2D = null
var _outer_plates: Array[Node2D] = []
var _turbine_ring: Node2D = null
var _core_body: Node2D = null
var _core_iris: Polygon2D = null
var _core_outline: Line2D = null
var _front_shield_arc: Line2D = null
var _lightning_arcs: Array[Line2D] = []
var _lightning_timer: float = 0.0
var _spiral_angle: float = 0.0

# Destructible Shield Pylons (Phase 1)
const PYLON_MAX_HP := 55
var _pylon_left: Area2D = null
var _pylon_right: Area2D = null
var _pylon_left_hp: int = PYLON_MAX_HP
var _pylon_right_hp: int = PYLON_MAX_HP
var _pylon_left_bar: Polygon2D = null
var _pylon_right_bar: Polygon2D = null
var _tether_left: Line2D = null
var _tether_right: Line2D = null
var _pylons_alive: int = 2
var _shield_hint_shown: bool = false

# Floating Boss HP Overlay (matches enemy.gd BossHPOverlay contract)
var _boss_hp_root: Node2D = null
var _boss_hp_fill: Polygon2D = null
var _boss_hp_outline: Line2D = null
var _boss_hp_width: float = 124.0

# Attack Timers & Pattern State
var _attack_timer: float = 1.2
var _helix_active: bool = false
var _helix_duration: float = 0.0
var _helix_fire_timer: float = 0.0
var _helix_phase: float = 0.0
var _mine_timer: float = 2.6
var _overheat_active: bool = false
var _overheat_timer: float = 0.0
var _overheat_cooldown: float = 3.2
var _sweep_alt: bool = false

# Track external telegraphs freed cleanly on death/exit
var _tracked_fx: Array[Node] = []

static var _shared_add_mat: CanvasItemMaterial = null

static func _get_add_mat() -> CanvasItemMaterial:
	if not _shared_add_mat:
		_shared_add_mat = CanvasItemMaterial.new()
		_shared_add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	return _shared_add_mat

func _get_main() -> Node:
	var p := get_parent()
	if p and "current_level" in p:
		return p
	if is_inside_tree() and get_tree() and get_tree().current_scene:
		return get_tree().current_scene
	return null

func _ready() -> void:
	collision_layer = 4
	collision_mask = 3
	add_to_group("enemies")
	add_to_group("final_boss")

	sub_phase = clampi(omega_part, 1, 3)
	spawn_x = 360.0

	match omega_part:
		1:
			max_health = 240
			speed = 95.0
			_accent_color = Color(1.0, 0.14, 0.34, 1.0)
		2:
			max_health = 225
			speed = 135.0
			_accent_color = Color(0.92, 0.24, 1.0, 1.0)
			_emerge_invun_timer = 0.45
			_attack_timer = 0.75
			_mine_timer = 2.0
		3:
			max_health = 210
			speed = 175.0
			_accent_color = Color(1.0, 0.78, 0.22, 1.0)
			_emerge_invun_timer = 0.50
			_attack_timer = 0.85
			_overheat_cooldown = 2.2
			_mine_timer = 1.15
	health = max_health

	area_entered.connect(_on_core_area_entered)
	_build_visual_rig()
	if omega_part == 1:
		_build_pylons()
	else:
		_pylons_alive = 0
	_build_boss_hp_overlay()

	var part_title: String = "THE OMEGA CORE [I/III]"
	if omega_part == 2:
		part_title = "OMEGA PRISM CORE [II/III]"
	elif omega_part == 3:
		part_title = "SINGULARITY HEART [III/III]"

	var main_scene := _get_main()
	if main_scene and main_scene.has_method("show_boss_health_bar"):
		main_scene.show_boss_health_bar(max_health, part_title)
	if main_scene and omega_part >= 2:
		var sf = main_scene.get("starfield")
		if sf and sf.has_method("set_omega_phase"):
			sf.set_omega_phase(omega_part)
		scale = Vector2(0.15, 0.15)
		var em_tw := create_tween()
		em_tw.tween_property(self, "scale", Vector2(1.22, 1.22), 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		em_tw.tween_property(self, "scale", Vector2.ONE, 0.16).set_ease(Tween.EASE_IN_OUT)

func _exit_tree() -> void:
	_clear_tracked_fx()

func _clear_tracked_fx() -> void:
	for n in _tracked_fx:
		if is_instance_valid(n):
			n.queue_free()
	_tracked_fx.clear()

func _build_visual_rig() -> void:
	var add_mat := _get_add_mat()
	var part_scale: float = 1.06 if omega_part == 1 else (0.68 if omega_part == 2 else 0.44)

	_visual_root = Node2D.new()
	_visual_root.name = "VisualRoot"
	_visual_root.scale = Vector2.ONE * part_scale
	add_child(_visual_root)

	var col_shape := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if col_shape:
		var col_s: float = 1.06 if omega_part == 1 else (0.74 if omega_part == 2 else 0.56)
		col_shape.scale = Vector2.ONE * col_s

	# 1. Outer Aegis Ring (Part 1 WHOLE only: 6 rotating obsidian/crimson armored arc plates)
	if omega_part == 1:
		_outer_ring = Node2D.new()
		_outer_ring.name = "OuterAegisRing"
		_visual_root.add_child(_outer_ring)

		for i in range(6):
			var plate := Node2D.new()
			var ang := TAU * float(i) / 6.0
			plate.position = Vector2(cos(ang), sin(ang)) * 102.0
			plate.rotation = ang + PI * 0.5

			var pts := PackedVector2Array([
				Vector2(-32, -10), Vector2(32, -10),
				Vector2(24, 10), Vector2(-24, 10)
			])
			var poly := Polygon2D.new()
			poly.polygon = pts
			poly.color = Color(0.14, 0.02, 0.05, 0.96)
			plate.add_child(poly)

			var edge := Line2D.new()
			edge.closed = true
			edge.points = pts
			edge.width = 2.4
			edge.default_color = Color(1.0, 0.14, 0.34, 0.95)
			plate.add_child(edge)

			var glow := Line2D.new()
			glow.closed = true
			glow.points = pts
			glow.width = 9.0
			glow.material = add_mat
			glow.default_color = Color(1.0, 0.08, 0.25, 0.32)
			plate.add_child(glow)

			_outer_ring.add_child(plate)
			_outer_plates.append(plate)

	# 2. Mid Reactor Turbine Ring (counter-rotating, intensified on Parts 2 & 3)
	_turbine_ring = Node2D.new()
	_turbine_ring.name = "TurbineRing"
	_visual_root.add_child(_turbine_ring)

	var turb_pts := PackedVector2Array()
	for i in range(16):
		var a := TAU * float(i) / 16.0
		var r := (68.0 if (i % 2 == 0) else 54.0) if omega_part < 3 else (74.0 if (i % 2 == 0) else 48.0)
		turb_pts.append(Vector2(cos(a), sin(a)) * r)
	var turb_line := Line2D.new()
	turb_line.closed = true
	turb_line.points = turb_pts
	turb_line.width = 3.0 if omega_part >= 2 else 2.5
	turb_line.material = add_mat
	turb_line.default_color = Color(_accent_color.r, _accent_color.g, _accent_color.b, 0.9)
	_turbine_ring.add_child(turb_line)

	# 3. Central Singularity Core Hull
	_core_body = Node2D.new()
	_core_body.name = "CoreBody"
	_visual_root.add_child(_core_body)

	var oct_pts := PackedVector2Array()
	for i in range(8):
		var a := TAU * float(i) / 8.0 + PI / 8.0
		oct_pts.append(Vector2(cos(a), sin(a)) * 46.0)

	var core_fill := Polygon2D.new()
	core_fill.polygon = oct_pts
	core_fill.color = Color(0.14, 0.02, 0.14, 0.98) if omega_part == 2 else (Color(0.24, 0.04, 0.02, 0.98) if omega_part == 3 else Color(0.10, 0.01, 0.04, 0.98))
	_core_body.add_child(core_fill)

	var core_glow := Line2D.new()
	core_glow.closed = true
	core_glow.points = oct_pts
	core_glow.width = 18.0 if omega_part == 3 else 14.0
	core_glow.material = add_mat
	core_glow.default_color = Color(_accent_color.r, _accent_color.g, _accent_color.b, 0.62 if omega_part == 3 else 0.45)
	_core_body.add_child(core_glow)

	_core_outline = Line2D.new()
	_core_outline.closed = true
	_core_outline.points = oct_pts
	_core_outline.width = 3.6 if omega_part == 3 else 3.0
	_core_outline.default_color = _accent_color
	_core_body.add_child(_core_outline)

	# Inner Pulsing Iris Eye (larger & blazing on tiny Part 3 Heart)
	var iris_pts := PackedVector2Array()
	var iris_r_out: float = 30.0 if omega_part == 3 else 22.0
	var iris_r_in: float = 16.0 if omega_part == 3 else 13.0
	for i in range(10):
		var a := TAU * float(i) / 10.0
		var r := iris_r_out if (i % 2 == 0) else iris_r_in
		iris_pts.append(Vector2(cos(a), sin(a)) * r)
	_core_iris = Polygon2D.new()
	_core_iris.polygon = iris_pts
	_core_iris.material = add_mat
	_core_iris.color = Color(1.0, 0.92, 0.45, 1.0) if omega_part == 3 else Color(_accent_color.r, minf(1.0, _accent_color.g + 0.12), _accent_color.b, 0.95)
	_core_body.add_child(_core_iris)

	if omega_part == 1:
		# Part 1 Front Curved Cyan Barrier (breaks when both Pylons fall)
		_front_shield_arc = Line2D.new()
		_front_shield_arc.width = 4.5
		_front_shield_arc.material = add_mat
		_front_shield_arc.begin_cap_mode = Line2D.LINE_CAP_ROUND
		_front_shield_arc.end_cap_mode = Line2D.LINE_CAP_ROUND
		_front_shield_arc.default_color = Color(0.0, 0.94, 1.0, 0.92)
		var arc_pts := PackedVector2Array()
		for s in range(17):
			var t := lerpf(0.18 * PI, 0.82 * PI, float(s) / 16.0)
			arc_pts.append(Vector2(cos(t), sin(t)) * 78.0)
		_front_shield_arc.points = arc_pts
		_visual_root.add_child(_front_shield_arc)

		_tether_left = Line2D.new()
		_tether_left.width = 2.4
		_tether_left.material = add_mat
		_tether_left.default_color = Color(0.0, 0.94, 1.0, 0.72)
		add_child(_tether_left)

		_tether_right = Line2D.new()
		_tether_right.width = 2.4
		_tether_right.material = add_mat
		_tether_right.default_color = Color(0.0, 0.94, 1.0, 0.72)
		add_child(_tether_right)

	if omega_part == 3:
		# Part 3 Hyper-Dense Heart Crackling Lightning Arcs
		for i in range(6):
			var arc := Line2D.new()
			arc.width = 2.4
			arc.material = add_mat
			arc.default_color = Color(1.0, 0.85, 0.35, 0.95)
			arc.visible = true
			add_child(arc)
			_lightning_arcs.append(arc)

func _build_pylons() -> void:
	var res_left := _create_pylon_pod(Vector2(-128.0, 14.0), -1)
	_pylon_left = res_left[0]
	_pylon_left_bar = res_left[1]
	_pylon_left.area_entered.connect(func(area: Area2D): _on_pylon_hit(-1, area))

	var res_right := _create_pylon_pod(Vector2(128.0, 14.0), 1)
	_pylon_right = res_right[0]
	_pylon_right_bar = res_right[1]
	_pylon_right.area_entered.connect(func(area: Area2D): _on_pylon_hit(1, area))

func _create_pylon_pod(offset: Vector2, _side: int) -> Array:
	var pod := Area2D.new()
	pod.name = "LeftShieldPylon" if _side < 0 else "RightShieldPylon"
	pod.collision_layer = 4
	pod.collision_mask = 2
	pod.position = offset

	var shape := CollisionShape2D.new()
	var circle := CircleShape2D.new()
	circle.radius = 28.0
	shape.shape = circle
	pod.add_child(shape)

	var hex := PackedVector2Array()
	for i in range(6):
		var a := TAU * float(i) / 6.0 - PI * 0.5
		hex.append(Vector2(cos(a), sin(a)) * 22.0)

	var body := Polygon2D.new()
	body.polygon = hex
	body.color = Color(0.04, 0.14, 0.24, 0.96)
	pod.add_child(body)

	var border := Line2D.new()
	border.closed = true
	border.points = hex
	border.width = 2.4
	border.default_color = Color(0.0, 0.94, 1.0, 1.0)
	pod.add_child(border)

	var emitter := Polygon2D.new()
	emitter.material = _get_add_mat()
	emitter.polygon = PackedVector2Array([Vector2(0, -9), Vector2(9, 0), Vector2(0, 9), Vector2(-9, 0)])
	emitter.color = Color(0.25, 0.98, 1.0, 0.95)
	pod.add_child(emitter)

	# Mini Pylon HP strip right under pod
	var hw := 22.0
	var bg := Polygon2D.new()
	bg.color = Color(0.02, 0.04, 0.08, 0.85)
	bg.polygon = PackedVector2Array([Vector2(-hw, 28), Vector2(hw, 28), Vector2(hw, 33), Vector2(-hw, 33)])
	pod.add_child(bg)

	var fill := Polygon2D.new()
	fill.color = Color(0.0, 0.94, 1.0, 1.0)
	fill.polygon = PackedVector2Array([Vector2(0, 29), Vector2(hw * 2.0 - 2.0, 29), Vector2(hw * 2.0 - 2.0, 32), Vector2(0, 32)])
	fill.position = Vector2(-hw + 1.0, 0.0)
	pod.add_child(fill)

	add_child(pod)
	return [pod, fill]

func _build_boss_hp_overlay() -> void:
	if _boss_hp_root and is_instance_valid(_boss_hp_root):
		_boss_hp_root.queue_free()
	_boss_hp_root = Node2D.new()
	_boss_hp_root.name = "BossHPOverlay"
	_boss_hp_root.z_index = 8
	var y_off: float = -124.0 if omega_part == 1 else (-82.0 if omega_part == 2 else -62.0)
	_boss_hp_width = 124.0 if omega_part == 1 else (104.0 if omega_part == 2 else 88.0)
	_boss_hp_root.position = Vector2(0.0, y_off)
	var hw := _boss_hp_width * 0.5
	var hh := 4.0

	var bg := Polygon2D.new()
	bg.color = Color(0.02, 0.03, 0.08, 0.88)
	bg.polygon = PackedVector2Array([Vector2(-hw, -hh), Vector2(hw, -hh), Vector2(hw, hh), Vector2(-hw, hh)])
	_boss_hp_root.add_child(bg)

	_boss_hp_fill = Polygon2D.new()
	_boss_hp_fill.color = _accent_color
	_boss_hp_fill.polygon = PackedVector2Array([Vector2(0.0, -hh + 1.0), Vector2(_boss_hp_width - 2.0, -hh + 1.0), Vector2(_boss_hp_width - 2.0, hh - 1.0), Vector2(0.0, hh - 1.0)])
	_boss_hp_fill.position = Vector2(-hw + 1.0, 0.0)
	_boss_hp_root.add_child(_boss_hp_fill)

	_boss_hp_outline = Line2D.new()
	_boss_hp_outline.closed = true
	_boss_hp_outline.width = 1.5
	_boss_hp_outline.default_color = _accent_color
	_boss_hp_outline.points = PackedVector2Array([Vector2(-hw, -hh), Vector2(hw, -hh), Vector2(hw, hh), Vector2(-hw, hh)])
	_boss_hp_root.add_child(_boss_hp_outline)

	add_child(_boss_hp_root)
	_refresh_boss_hp_overlay()

func _refresh_boss_hp_overlay() -> void:
	if not _boss_hp_root or not is_instance_valid(_boss_hp_root):
		return
	if health <= 0:
		_boss_hp_root.visible = false
		return
	_boss_hp_root.visible = true
	var ratio := clampf(float(health) / float(maxi(1, max_health)), 0.0, 1.0)
	if _boss_hp_fill and is_instance_valid(_boss_hp_fill):
		_boss_hp_fill.scale.x = maxf(ratio, 0.02)
		if _overheat_active:
			_boss_hp_fill.color = Color(1.0, 0.90, 0.20, 1.0)
		elif sub_phase == 1 and _pylons_alive > 0:
			_boss_hp_fill.color = Color(0.0, 0.94, 1.0, 1.0)
		elif ratio <= 0.33:
			_boss_hp_fill.color = Color(1.0, 0.16, 0.25, 1.0)
		elif ratio <= 0.66:
			_boss_hp_fill.color = Color(0.95, 0.28, 0.85, 1.0)
		else:
			_boss_hp_fill.color = _accent_color

func _physics_process(delta: float) -> void:
	if _dead or not is_inside_tree() or get_tree().paused:
		return

	if _emerge_invun_timer > 0.0:
		_emerge_invun_timer -= delta

	time_elapsed += delta
	if damage_flash_timer > 0.0:
		damage_flash_timer -= delta
		if damage_flash_timer <= 0.0:
			modulate = Color.WHITE

	if _emerge_invun_timer <= 0.0:
		if _punch_scale > 1.001:
			_punch_scale = lerpf(_punch_scale, 1.0, minf(delta * 16.0, 1.0))
			scale = Vector2(_punch_scale, _punch_scale)
		elif scale != Vector2.ONE:
			scale = Vector2.ONE

	# Visual Rig Animations
	if _outer_ring and is_instance_valid(_outer_ring):
		_outer_ring.rotation += 0.45 * delta
	if _turbine_ring and is_instance_valid(_turbine_ring):
		var spin_rate := -2.6 if omega_part == 3 else (-1.4 if omega_part == 2 else -0.75)
		_turbine_ring.rotation += spin_rate * delta
	if _core_body and is_instance_valid(_core_body) and omega_part >= 2:
		_core_body.rotation += (1.1 if omega_part == 3 else 0.5) * delta
	if _core_iris and is_instance_valid(_core_iris):
		var pulse_spd := 12.0 if _overheat_active else (8.5 if omega_part == 3 else 4.5)
		var pulse_s := 1.0 + sin(time_elapsed * pulse_spd) * (0.28 if _overheat_active or omega_part == 3 else 0.14)
		_core_iris.scale = Vector2(pulse_s, pulse_s)
		_core_iris.rotation += delta * (3.2 if omega_part == 3 else 0.9)

	# Update Part 1 Pylon positions & tethers
	if omega_part == 1:
		if _pylon_left and is_instance_valid(_pylon_left) and _pylon_left_hp > 0:
			_pylon_left.position = Vector2(-128.0, 14.0 + sin(time_elapsed * 2.4) * 8.0)
			if _tether_left:
				_tether_left.visible = true
				_tether_left.points = PackedVector2Array([_pylon_left.position, Vector2(-58.0, 44.0)])
		elif _tether_left:
			_tether_left.visible = false

		if _pylon_right and is_instance_valid(_pylon_right) and _pylon_right_hp > 0:
			_pylon_right.position = Vector2(128.0, 14.0 - sin(time_elapsed * 2.4) * 8.0)
			if _tether_right:
				_tether_right.visible = true
				_tether_right.points = PackedVector2Array([_pylon_right.position, Vector2(58.0, 44.0)])
		elif _tether_right:
			_tether_right.visible = false

		if _front_shield_arc and is_instance_valid(_front_shield_arc):
			_front_shield_arc.visible = (_pylons_alive > 0)
			if _front_shield_arc.visible:
				_front_shield_arc.default_color.a = 0.72 + 0.25 * sin(time_elapsed * 6.0)

	# Part 3 Crackling Lightning Arcs
	if omega_part == 3:
		_lightning_timer -= delta
		if _lightning_timer <= 0.0:
			_lightning_timer = 0.055
			_update_lightning_arcs()

	# Boss Descent & Fast Progressive Hover
	if not is_boss_arrived:
		var descend_speed := maxf(speed * 2.9, 250.0)
		position.y += descend_speed * delta
		if position.y >= boss_target_y:
			position.y = boss_target_y
			is_boss_arrived = true
			boss_hover_timer = 0.0
		return

	boss_hover_timer += delta
	if omega_part == 1:
		position.y = boss_target_y + sin(boss_hover_timer * 1.45) * 9.0
		position.x = clampf(spawn_x + sin(boss_hover_timer * 0.85) * 85.0, 165.0, 555.0)
	elif omega_part == 2:
		position.y = boss_target_y + sin(boss_hover_timer * 2.1) * 14.0
		position.x = clampf(spawn_x + sin(boss_hover_timer * 1.35) * 155.0, 120.0, 600.0)
	else:
		# Part 3 Very Small Heart: fast figure-8 evasive sweep across entire arena
		position.y = (boss_target_y - 12.0) + sin(boss_hover_timer * 2.8) * 20.0
		position.x = clampf(spawn_x + sin(boss_hover_timer * 1.95) * 225.0, 95.0, 625.0)

	# Execute Active Part Patterns
	_process_phase_attacks(delta)

func _update_lightning_arcs() -> void:
	for i in range(_lightning_arcs.size()):
		var arc := _lightning_arcs[i]
		if not is_instance_valid(arc):
			continue
		arc.visible = true
		var a := TAU * float(i) / float(_lightning_arcs.size()) + time_elapsed * 1.8
		var pts := PackedVector2Array([Vector2.ZERO])
		for seg in range(1, 5):
			var dist := float(seg) * 11.5
			var jitter := Vector2(randf_range(-7.0, 7.0), randf_range(-7.0, 7.0))
			pts.append(Vector2(cos(a), sin(a)) * dist + jitter)
		arc.points = pts
		arc.default_color = Color(1.0, 0.92, 0.35, 0.95) if _overheat_active else Color(1.0, 0.2, 0.38, 0.85)

func _process_phase_attacks(delta: float) -> void:
	var main_scene := _get_main()
	if main_scene and (bool(main_scene.get("_is_stage_clearing")) or bool(main_scene.get("_is_stage_losing"))):
		return

	match omega_part:
		1:
			_attack_timer -= delta
			if _attack_timer <= 0.0:
				_attack_timer = 3.1
				_fire_rail_prison()
			_mine_timer -= delta
			if _mine_timer <= 0.0:
				_mine_timer = 1.45
				_fire_pylon_volleys()
		2:
			if _helix_active:
				_helix_duration -= delta
				_helix_fire_timer -= delta
				if _helix_fire_timer <= 0.0:
					_helix_fire_timer = 0.20
					_helix_phase += 0.36
					_fire_helix_step()
				if _helix_duration <= 0.0:
					_helix_active = false
					_attack_timer = 1.45
			else:
				_attack_timer -= delta
				if _attack_timer <= 0.0:
					_helix_active = true
					_helix_duration = 3.0
					_helix_fire_timer = 0.0

			_mine_timer -= delta
			if _mine_timer <= 0.0:
				_mine_timer = 4.4
				_spawn_gravity_mine_arc()
		3:
			if _overheat_active:
				_overheat_timer -= delta
				if _overheat_timer <= 0.0:
					_set_overheat(false)
			else:
				_overheat_cooldown -= delta
				if _overheat_cooldown <= 0.0:
					_set_overheat(true)

			_attack_timer -= delta
			if _attack_timer <= 0.0:
				_attack_timer = 3.2
				_fire_safe_pocket_sweep()

			_mine_timer -= delta
			if _mine_timer <= 0.0:
				_mine_timer = 1.35
				_fire_heart_spiral()

func _fire_heart_spiral() -> void:
	var parent := get_parent()
	if not bullet_scene or not parent:
		return
	_spiral_angle += 0.42
	for i in range(8):
		var ang: float = _spiral_angle + TAU * float(i) / 8.0
		var b := bullet_scene.instantiate()
		b.global_position = global_position + Vector2(cos(ang), sin(ang)) * 18.0
		b.velocity = Vector2(cos(ang), sin(ang)) * 410.0
		if b.has_method("set_bullet_color"):
			b.set_bullet_color(Color(1.0, 0.82, 0.22, 1.0) if (i % 2 == 0) else Color(1.0, 0.18, 0.38, 1.0))
		parent.add_child(b)
	if _overheat_active:
		for side in [-1.0, 1.0]:
			var sb := bullet_scene.instantiate()
			sb.global_position = global_position + Vector2(side * 24.0, 12.0)
			sb.velocity = Vector2(side * 235.0, 190.0)
			if sb.has_method("set_bullet_color"):
				sb.set_bullet_color(Color(1.0, 0.90, 0.32, 1.0))
			if sb.has_method("configure_mode"):
				sb.configure_mode("boomerang", {"return_accel": 475.0})
			parent.add_child(sb)

func _fire_rail_prison() -> void:
	var parent := get_parent()
	if not beam_scene or not parent:
		return
	var lanes := [105.0, 235.0, 360.0, 485.0, 615.0]
	var pair_a := [0, 2, 4]
	var pair_b := [1, 3]
	var chosen := pair_b if (int(time_elapsed) % 2 == 0) else [pair_a[randi() % 3], pair_a[(randi() % 2 + 1) % 3]]
	for idx in chosen:
		var lx: float = lanes[idx]
		_spawn_beam_at(lx, 210.0, 1.15, false)

func _fire_pylon_volleys() -> void:
	var parent := get_parent()
	if not bullet_scene or not parent:
		return
	var use_ric := (int(time_elapsed) % 2 == 0)
	for pylon in [_pylon_left, _pylon_right]:
		if pylon and is_instance_valid(pylon) and pylon.visible:
			var b := bullet_scene.instantiate()
			b.global_position = pylon.global_position + Vector2(0, 20)
			var vx := (-165.0 if pylon == _pylon_left else 165.0) if use_ric else randf_range(-45.0, 45.0)
			b.velocity = Vector2(vx, 420.0)
			if b.has_method("set_bullet_color"):
				b.set_bullet_color(Color(0.0, 0.94, 1.0, 1.0))
			if use_ric and b.has_method("configure_mode"):
				b.configure_mode("ricochet", {"bounces_left": 1})
			parent.add_child(b)

func _fire_helix_step() -> void:
	var parent := get_parent()
	if not bullet_scene or not parent:
		return
	var safe_center := 360.0 + sin(_helix_phase) * 185.0
	var gap_half := 92.0 # 184px clear horizontal weaving channel
	var left_x := clampf(safe_center - gap_half, 40.0, 680.0)
	var right_x := clampf(safe_center + gap_half, 40.0, 680.0)
	for pair in [[left_x, Color(0.0, 0.94, 1.0)], [right_x, Color(1.0, 0.2, 0.52)]]:
		var b := bullet_scene.instantiate()
		b.global_position = Vector2(float(pair[0]), global_position.y + 42.0)
		b.velocity = Vector2(0.0, 390.0)
		if b.has_method("set_bullet_color"):
			b.set_bullet_color(pair[1])
		parent.add_child(b)

func _spawn_gravity_mine_arc() -> void:
	var parent := get_parent()
	if not enemy_scene or not parent:
		return
	var xs := [140.0, 360.0, 580.0]
	var skip_idx := randi() % 3 # Always leave 1 open corridor immediately
	for i in range(xs.size()):
		if i == skip_idx:
			continue
		var mine := enemy_scene.instantiate()
		mine.enemy_type = 7 # TYPE_MINE
		mine.position = Vector2(xs[i], global_position.y + 65.0)
		mine.speed = 135.0
		parent.add_child(mine)
	if bullet_scene:
		var cl := bullet_scene.instantiate()
		cl.global_position = Vector2(xs[skip_idx], global_position.y + 52.0)
		cl.velocity = Vector2(0.0, 320.0)
		if cl.has_method("set_bullet_color"):
			cl.set_bullet_color(Color(0.76, 0.28, 1.0, 1.0))
		if cl.has_method("configure_mode"):
			cl.configure_mode("cluster_split", {"split_time": 0.45, "split_count": 3})
		parent.add_child(cl)

func _fire_safe_pocket_sweep() -> void:
	var parent := get_parent()
	if not beam_scene or not parent:
		return
	var lanes := [100.0, 230.0, 360.0, 490.0, 620.0]
	var beam_indices := [0, 2, 4] if _sweep_alt else [1, 3]
	var safe_indices := [1, 3] if _sweep_alt else [0, 2, 4]
	_sweep_alt = not _sweep_alt

	for s_idx in safe_indices:
		_spawn_safe_floor_marker(lanes[s_idx], 1.2)
	for b_idx in beam_indices:
		_spawn_beam_at(lanes[b_idx], 200.0, 1.2, true)

func _spawn_beam_at(lane_x: float, start_y: float, warn_t: float, intense: bool) -> void:
	var parent := get_parent()
	if not beam_scene or not parent:
		return
	var b := beam_scene.instantiate()
	b.position = Vector2(lane_x, start_y)
	b.warning_time = warn_t
	b.active_time = 0.85 if intense else 0.95
	if "beam_color" in b:
		b.beam_color = Color(1.0, 0.84, 0.24, 1.0) if (omega_part == 3 and _overheat_active) else Color(1.0, 0.16, 0.36, 1.0)
	parent.add_child(b)
	_tracked_fx.append(b)

func _spawn_safe_floor_marker(lane_x: float, duration: float) -> void:
	var main_scene := _get_main()
	var vfx = main_scene.get("vfx_manager") if main_scene else null
	if vfx and vfx.has_method("spawn_floating_text"):
		vfx.spawn_floating_text(Vector2(lane_x, 975.0), "SAFE", Color(0.15, 0.98, 0.92, 0.92), 0.85)
	var parent := get_parent()
	if not parent:
		return
	var bracket := Line2D.new()
	bracket.add_to_group("enemy_bullets")
	bracket.points = PackedVector2Array([
		Vector2(-26, -8), Vector2(-26, 8), Vector2(26, 8), Vector2(26, -8)
	])
	bracket.width = 3.0
	bracket.material = _get_add_mat()
	bracket.default_color = Color(0.1, 0.96, 0.88, 0.88)
	bracket.position = Vector2(lane_x, 998.0)
	parent.add_child(bracket)
	_tracked_fx.append(bracket)
	var tw := bracket.create_tween()
	tw.tween_property(bracket, "default_color:a", 0.25, 0.18).set_trans(Tween.TRANS_SINE)
	tw.tween_property(bracket, "default_color:a", 0.95, 0.18).set_trans(Tween.TRANS_SINE)
	tw.tween_property(bracket, "default_color:a", 0.0, maxf(0.2, duration - 0.36))
	tw.tween_callback(bracket.queue_free)

func _set_overheat(active: bool) -> void:
	_overheat_active = active
	var main_scene := _get_main()
	var vfx = main_scene.get("vfx_manager") if main_scene else null
	if active:
		_overheat_timer = 3.0
		if _core_iris:
			_core_iris.color = Color(1.0, 0.92, 0.25, 1.0)
		if _core_outline:
			_core_outline.default_color = Color(1.0, 0.88, 0.22, 1.0)
		if vfx:
			vfx.spawn_floating_text(Vector2(clampf(global_position.x, 190.0, 530.0), global_position.y + 72.0), "OVERHEAT! 2x CRIT!", Color(1.0, 0.90, 0.20), 1.15)
			vfx.spawn_expanding_ring(global_position, Color(1.0, 0.88, 0.25, 0.9), 28.0, 4.5, 0.35, 3.0)
	else:
		_overheat_cooldown = 3.4
		if _core_iris:
			_core_iris.color = Color(1.0, 0.24, 0.40, 0.95)
		if _core_outline:
			_core_outline.default_color = _accent_color
	_refresh_boss_hp_overlay()

func _on_pylon_hit(side: int, area: Area2D) -> void:
	if _dead or sub_phase != 1 or not area.is_in_group("lasers"):
		return
	if area.has_meta("_hit_consumed"):
		return
	area.set_meta("_hit_consumed", true)
	var hit_pos := area.global_position
	area.call_deferred("queue_free")

	var main_scene := _get_main()
	var vfx = main_scene.get("vfx_manager") if main_scene else null
	if vfx:
		vfx.spawn_hit_sparks(hit_pos, Color(0.0, 0.95, 1.0), 5)

	if side < 0 and _pylon_left_hp > 0:
		_pylon_left_hp -= 1
		if _pylon_left_bar:
			_pylon_left_bar.scale.x = maxf(float(_pylon_left_hp) / float(PYLON_MAX_HP), 0.02)
		if _pylon_left_hp <= 0:
			_destroy_pylon(_pylon_left)
	elif side > 0 and _pylon_right_hp > 0:
		_pylon_right_hp -= 1
		if _pylon_right_bar:
			_pylon_right_bar.scale.x = maxf(float(_pylon_right_hp) / float(PYLON_MAX_HP), 0.02)
		if _pylon_right_hp <= 0:
			_destroy_pylon(_pylon_right)

	# Transfer pylon breach damage straight to Omega Core so every hit progresses the fight!
	_apply_core_damage(2)

func _destroy_pylon(pod: Area2D) -> void:
	if not is_instance_valid(pod):
		return
	var pos := pod.global_position
	pod.visible = false
	pod.set_deferred("monitoring", false)
	pod.set_deferred("monitorable", false)
	_pylons_alive = maxi(0, _pylons_alive - 1)

	var parent := get_parent()
	if explosion_scene and parent:
		var ex := explosion_scene.instantiate()
		ex.global_position = pos
		ex.scale = Vector2(1.7, 1.7)
		ex.ring_color = Color(0.0, 0.94, 1.0, 1.0)
		parent.call_deferred("add_child", ex)

	SoundManager.play("explosion", -4.0)
	var main_scene := _get_main()
	var vfx = main_scene.get("vfx_manager") if main_scene else null
	if vfx:
		vfx.add_trauma(0.55)
		vfx.hit_stop(0.055, 0.12)
		vfx.spawn_expanding_ring(pos, Color(0.0, 0.94, 1.0, 0.95), 18.0, 5.0, 0.35, 3.5)
		var label_txt := "SHIELD SHATTERED!" if _pylons_alive == 0 else "PYLON DESTROYED!"
		vfx.spawn_floating_text(pos, label_txt, Color(0.25, 0.98, 1.0), 1.2)

	if _pylons_alive == 0 and _front_shield_arc:
		_front_shield_arc.visible = false
		if vfx:
			vfx.spawn_shockwave(global_position, 0.038, 1.1)

func _on_core_area_entered(area: Area2D) -> void:
	if _dead or _emerge_invun_timer > 0.0:
		if _emerge_invun_timer > 0.0 and area.is_in_group("lasers"):
			area.call_deferred("queue_free")
		return
	if area.is_in_group("lasers"):
		if area.has_meta("_hit_consumed"):
			return
		area.set_meta("_hit_consumed", true)
		var hit_pos := area.global_position
		area.call_deferred("queue_free")

		var main_scene := _get_main()
		var vfx = main_scene.get("vfx_manager") if main_scene else null

		# Front barrier in Part 1 while pylons stand deflects with cyan warning spark
		if omega_part == 1 and _pylons_alive > 0:
			if vfx:
				vfx.spawn_hit_sparks(hit_pos, Color(0.0, 0.94, 1.0), 4)
				if not _shield_hint_shown:
					_shield_hint_shown = true
					vfx.spawn_floating_text(global_position + Vector2(0, 75), "DESTROY PYLONS!", Color(0.25, 0.96, 1.0), 1.1)
			_apply_core_damage(1)
			return

		var dmg := 2 if (omega_part == 3 and _overheat_active) else 1
		if vfx:
			var spark_col := Color(1.0, 0.90, 0.25) if dmg >= 2 else _accent_color
			vfx.spawn_hit_sparks(hit_pos, spark_col, 6 if dmg >= 2 else 4)
		_apply_core_damage(dmg)
	elif area.is_in_group("player"):
		if area.has_method("take_damage"):
			area.take_damage()

func take_damage(amount: int = 1) -> void:
	# External damage interface (EMP Bomb, verification scripts)
	if _dead:
		return
	_apply_core_damage(amount)

func _apply_core_damage(amount: int) -> void:
	if _dead or health <= 0:
		return
	health = maxi(0, health - maxi(1, amount))

	modulate = Color(2.4, 2.4, 2.4, 1.0)
	damage_flash_timer = 0.07
	_punch_scale = 1.09

	var main_scene := _get_main()

	_refresh_boss_hp_overlay()
	if main_scene and main_scene.has_method("update_boss_health"):
		main_scene.update_boss_health(health, max_health)

	if health <= 0:
		if omega_part < 3:
			_spawn_next_omega_part(omega_part + 1)
		else:
			_trigger_supernova_defeat()

func _spawn_next_omega_part(next_part: int) -> void:
	if _dead:
		return
	_dead = true
	_helix_active = false
	remove_from_group("enemies")
	remove_from_group("final_boss")
	set_deferred("monitoring", false)
	set_deferred("monitorable", false)
	_clear_tracked_fx()
	if _boss_hp_root:
		_boss_hp_root.visible = false

	if omega_part == 1:
		for pod in [_pylon_left, _pylon_right]:
			if pod and is_instance_valid(pod) and pod.visible:
				pod.visible = false
				pod.set_deferred("monitoring", false)
				pod.set_deferred("monitorable", false)
		_pylons_alive = 0
		_shatter_outer_plates()

	var main_scene := _get_main()
	var vfx = main_scene.get("vfx_manager") if main_scene else null
	var parent := get_parent()

	if main_scene and main_scene.has_method("add_score"):
		main_scene.add_score(350 if omega_part == 1 else 500)

	# Ejection explosion & shockwave (next part bursts straight from inside!)
	SoundManager.play("explosion", -2.5)
	if explosion_scene and parent:
		var blast := explosion_scene.instantiate()
		blast.global_position = global_position
		blast.scale = Vector2(2.6, 2.6) if omega_part == 1 else Vector2(2.2, 2.2)
		blast.ring_color = Color(0.92, 0.24, 1.0, 1.0) if next_part == 2 else Color(1.0, 0.85, 0.25, 1.0)
		parent.call_deferred("add_child", blast)

	if vfx:
		vfx.add_trauma(0.85)
		vfx.hit_stop(0.095, 0.08)
		vfx.spawn_shockwave(global_position, 0.052, 1.15)
		var pop_col := Color(0.95, 0.30, 1.0) if next_part == 2 else Color(1.0, 0.88, 0.25)
		var pop_txt := "ARMOR SHATTERED — PRISM CORE II!" if next_part == 2 else "SINGULARITY HEART III EXPOSED!"
		vfx.spawn_expanding_ring(global_position, pop_col, 24.0, 6.5, 0.45, 4.0)
		vfx.spawn_floating_text(Vector2(360.0, clampf(global_position.y + 85.0, 220.0, 520.0)), pop_txt, pop_col, 1.25)

	var sc := _get_omega_scene()
	if sc and parent:
		var nxt := sc.instantiate()
		nxt.omega_part = next_part
		nxt.position = position
		nxt.boss_target_y = boss_target_y
		nxt.is_boss_arrived = true
		parent.call_deferred("add_child", nxt)

	call_deferred("queue_free")

func _shatter_outer_plates() -> void:
	var main_scene := _get_main()
	var vfx = main_scene.get("vfx_manager") if main_scene else null
	var fx_parent: Node = (vfx.get("_world_fx_layer") as Node) if vfx else null
	if not fx_parent:
		fx_parent = get_parent()
	for i in range(_outer_plates.size()):
		var p := _outer_plates[i]
		if not is_instance_valid(p):
			continue
		var world_p := p.global_position
		var world_r := p.global_rotation
		var ang := world_r - PI * 0.5
		if p.get_parent():
			p.get_parent().remove_child(p)
		if fx_parent:
			fx_parent.add_child(p)
			p.global_position = world_p
			p.global_rotation = world_r
			var dest := world_p + Vector2(cos(ang), sin(ang)) * 340.0
			var tw := p.create_tween().set_parallel(true)
			tw.tween_property(p, "global_position", dest, 0.65).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw.tween_property(p, "rotation", world_r + randf_range(-3.0, 3.0), 0.65)
			tw.tween_property(p, "modulate:a", 0.0, 0.65)
			tw.chain().tween_callback(p.queue_free)
		else:
			p.queue_free()
	_outer_plates.clear()

func _trigger_supernova_defeat() -> void:
	if _dead:
		return
	_dead = true
	_helix_active = false
	set_deferred("monitoring", false)
	set_deferred("monitorable", false)
	_clear_tracked_fx()
	if _boss_hp_root:
		_boss_hp_root.visible = false

	var main_scene := _get_main()
	var vfx = main_scene.get("vfx_manager") if main_scene else null
	var parent := get_parent()

	if main_scene and main_scene.has_method("add_score"):
		main_scene.add_score(1000)

	# Supernova collapse ring + massive chromatic shatter
	SoundManager.play("explosion")
	if explosion_scene and parent:
		var blast := explosion_scene.instantiate()
		blast.global_position = global_position
		blast.scale = Vector2(3.8, 3.8)
		blast.ring_color = Color(1.0, 0.90, 0.35, 1.0)
		parent.call_deferred("add_child", blast)

	if vfx:
		vfx.add_trauma(1.0)
		vfx.hit_stop(0.14, 0.10)
		vfx.spawn_shockwave(global_position, 0.06, 1.2)
		vfx.spawn_shockwave(global_position, 0.04, 0.75)
		vfx.spawn_expanding_ring(global_position, Color(1.0, 0.92, 0.4, 0.98), 110.0, 0.15, 0.45, 5.0)
		vfx.spawn_expanding_ring(global_position, _accent_color, 26.0, 9.5, 0.65, 5.0)
		vfx.spawn_floating_text(global_position, "OMEGA CORE DESTROYED!", Color(1.0, 0.9, 0.35), 1.4)

	if main_scene and main_scene.has_method("_spawn_boss_death_fireworks"):
		main_scene._spawn_boss_death_fireworks(global_position, _accent_color, true)
	if main_scene and main_scene.has_method("on_boss_defeated"):
		main_scene.on_boss_defeated(self)

	call_deferred("queue_free")
