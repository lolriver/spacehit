extends Area2D

## Stage 50 Exclusive Triple-Subset Transformation Boss: TRINITY HYPERION EMPEROR.
## Formed when ALL 3 Stage 50 Phase 1 Armada Subset Cores converge via Triad Vertex Lock.
## Physically morphs through 3 tactical stances (Triad Wheel, Bastion Spread, Nova Spiral)
## with 3 independently articulated weapon booms (Cyan Saw, Gold Cluster, Crimson Scythe).

@export var speed: float = 110.0
@export var explosion_scene: PackedScene = preload("res://explosion.tscn")
@export var bullet_scene: PackedScene = preload("res://enemy_bullet.tscn")
@export var beam_scene: PackedScene = preload("res://boss_beam.tscn")
@export var enemy_scene: PackedScene = preload("res://enemy.tscn")

var enemy_type: int = 5
var boss_part: int = 3
var boss_profile: int = 4
var is_boss_shielded: bool = false
var is_boss_arrived: bool = true
var boss_target_y: float = 300.0
var boss_hover_timer: float = 0.0

var max_health: int = 265
var health: int = 265
var boss_display_name: String = "TRINITY HYPERION EMPEROR"
var _accent_color: Color = Color(1.0, 0.84, 0.22, 1.0)
var _dead: bool = false
var _emerge_invun_timer: float = 0.65
var _punch_scale: float = 1.0
var time_elapsed: float = 0.0
var damage_flash_timer: float = 0.0
var spawn_x: float = 360.0

# 0: TRIAD WHEEL (wide orbiting blades), 1: BASTION LINE (horizontal prism array), 2: NOVA CORE (tight hyper-spin)
var _stance: int = 0
var _stance_timer: float = 4.2
var _alt_step: int = 0

var _visual_root: Node2D = null
var _outer_star_halo: Line2D = null
var _crimson_halo: Line2D = null
var _central_iris: Polygon2D = null
var _tri_booms: Array[Node2D] = []
var _tri_tethers: Array[Line2D] = []
var _tri_colors := [
	Color(0.20, 0.95, 1.0, 1.0), # Saw Wing (Cyan)
	Color(1.0, 0.86, 0.24, 1.0), # Cluster Wing (Gold)
	Color(1.0, 0.18, 0.44, 1.0), # Scythe Wing (Crimson)
]

var _boss_hp_root: Node2D = null
var _boss_hp_fill: Polygon2D = null
var _boss_hp_outline: Line2D = null
var _tracked_fx: Array[Node] = []

static var _shared_add_mat: CanvasItemMaterial = null

static func _get_add_mat() -> CanvasItemMaterial:
	if not _shared_add_mat:
		_shared_add_mat = CanvasItemMaterial.new()
		_shared_add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	return _shared_add_mat

func _get_main() -> Node:
	var n: Node = get_parent()
	while n:
		if n.has_method("on_boss_defeated"):
			return n
		n = n.get_parent()
	return get_tree().current_scene if (is_inside_tree() and get_tree()) else null

func _ready() -> void:
	add_to_group("enemies")
	add_to_group("fusion_boss")
	add_to_group("trinity_emperor")
	area_entered.connect(_on_area_entered)
	spawn_x = position.x

	_build_visuals()
	_build_boss_hp_overlay()

	var m := _get_main()
	if m and m.has_method("show_boss_health_bar"):
		m.show_boss_health_bar(max_health, "%s [TRIAD]" % boss_display_name)
	if m and m.has_method("show_popup"):
		m.show_popup("TRIAD TRANSFORMATION — %s!" % boss_display_name)

	var t_pri := Timer.new()
	t_pri.wait_time = 1.05
	t_pri.autostart = true
	t_pri.timeout.connect(_fire_primary_attack)
	add_child(t_pri)

	var t_spec := Timer.new()
	t_spec.wait_time = 3.0
	t_spec.autostart = true
	t_spec.timeout.connect(_fire_special_attack)
	add_child(t_spec)

	scale = Vector2(0.18, 0.18)
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector2(1.16, 1.16), 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "scale", Vector2.ONE, 0.16).set_ease(Tween.EASE_IN_OUT)

func _exit_tree() -> void:
	_clear_tracked_fx()

func _clear_tracked_fx() -> void:
	for fx in _tracked_fx:
		if is_instance_valid(fx) and not fx.is_queued_for_deletion():
			fx.queue_free()
	_tracked_fx.clear()

func _add_poly(parent_n: Node, pts: PackedVector2Array, col: Color, additive: bool = false, z_ord: int = 0) -> Polygon2D:
	var p := Polygon2D.new()
	p.polygon = pts
	p.color = col
	p.z_index = z_ord
	if additive:
		p.material = _get_add_mat()
	parent_n.add_child(p)
	return p

func _add_line(parent_n: Node, pts: PackedVector2Array, col: Color, w: float, closed: bool = true, additive: bool = false, z_ord: int = 1) -> Line2D:
	var l := Line2D.new()
	l.points = pts
	l.width = w
	l.closed = closed
	l.default_color = col
	l.z_index = z_ord
	if additive:
		l.material = _get_add_mat()
	parent_n.add_child(l)
	return l

func _build_visuals() -> void:
	_visual_root = Node2D.new()
	_visual_root.name = "TrinityVisualRoot"
	add_child(_visual_root)

	# Outer Imperial Gold Star Halo
	_outer_star_halo = Line2D.new()
	_outer_star_halo.name = "BossAuraRing"
	_outer_star_halo.closed = true
	_outer_star_halo.z_index = -2
	_outer_star_halo.width = 2.6
	_outer_star_halo.material = _get_add_mat()
	_outer_star_halo.default_color = Color(1.0, 0.84, 0.24, 0.58)
	var spts := PackedVector2Array()
	for i in range(12):
		var a := TAU * float(i) / 12.0
		spts.append(Vector2(cos(a), sin(a)) * (112.0 if (i % 2 == 0) else 86.0))
	_outer_star_halo.points = spts
	_visual_root.add_child(_outer_star_halo)

	# Inner Counter-Rotating Crimson Fracture Nonagon Halo
	_crimson_halo = Line2D.new()
	_crimson_halo.closed = true
	_crimson_halo.z_index = -1
	_crimson_halo.width = 2.2
	_crimson_halo.material = _get_add_mat()
	_crimson_halo.default_color = Color(1.0, 0.18, 0.44, 0.72)
	var cpts := PackedVector2Array()
	for i in range(18):
		var a := TAU * float(i) / 18.0
		cpts.append(Vector2(cos(a), sin(a)) * (88.0 if (i % 2 == 0) else 66.0))
	_crimson_halo.points = cpts
	_visual_root.add_child(_crimson_halo)

	# Central Obsidian Hexagram Core Vault
	var vault_pts := PackedVector2Array([
		Vector2(0, -64), Vector2(54, -22), Vector2(46, 36), Vector2(0, 62), Vector2(-46, 36), Vector2(-54, -22)
	])
	_add_poly(_visual_root, vault_pts, Color(0.08, 0.02, 0.12, 0.98), false, 0)
	_add_poly(_visual_root, PackedVector2Array([Vector2(0, -40), Vector2(36, 18), Vector2(-36, 18)]), Color(0.28, 0.06, 0.22, 0.90), false, 1)
	_add_line(_visual_root, vault_pts, Color(1.0, 0.86, 0.24, 0.95), 3.0, true, false, 2)
	_add_line(_visual_root, vault_pts, Color(1.0, 0.20, 0.48, 0.45), 14.0, true, true, -1)

	# Glowing Tri-Star Reactor Eye
	var epts := PackedVector2Array()
	for i in range(6):
		var a := -PI * 0.5 + TAU * float(i) / 6.0
		epts.append(Vector2(cos(a), sin(a)) * (26.0 if (i % 2 == 0) else 12.0))
	_central_iris = _add_poly(_visual_root, epts, Color(1.0, 0.95, 0.70, 0.98), true, 4)

	# 3 Independent Transforming Weapon Booms + Energy Tethers
	for bi in range(3):
		var t_line := Line2D.new()
		t_line.width = 2.6
		t_line.material = _get_add_mat()
		t_line.default_color = Color(_tri_colors[bi].r, _tri_colors[bi].g, _tri_colors[bi].b, 0.82)
		t_line.z_index = 2
		_visual_root.add_child(t_line)
		_tri_tethers.append(t_line)

		var boom := Node2D.new()
		var col_b: Color = _tri_colors[bi]
		var wpts := PackedVector2Array()
		if bi == 0:
			for k in range(12):
				var ang := TAU * float(k) / 12.0
				wpts.append(Vector2(cos(ang), sin(ang)) * (28.0 if (k % 2 == 0) else 15.0))
		elif bi == 1:
			for k in range(6):
				var ang := TAU * float(k) / 6.0
				wpts.append(Vector2(cos(ang), sin(ang)) * 25.0)
		else:
			wpts = PackedVector2Array([
				Vector2(0, -28), Vector2(24, -8), Vector2(12, 26), Vector2(-12, 26), Vector2(-24, -8)
			])
		_add_poly(boom, wpts, Color(col_b.r * 0.20, col_b.g * 0.20, col_b.b * 0.20, 0.96), false, 3)
		_add_line(boom, wpts, col_b, 2.8, true, true, 4)
		_add_poly(boom, PackedVector2Array([Vector2(0, -9), Vector2(9, 0), Vector2(0, 9), Vector2(-9, 0)]), Color.WHITE, true, 5)
		_visual_root.add_child(boom)
		_tri_booms.append(boom)

func _build_boss_hp_overlay() -> void:
	_boss_hp_root = Node2D.new()
	_boss_hp_root.name = "BossHPOverlay"
	_boss_hp_root.z_index = 8
	_boss_hp_root.position = Vector2(0.0, -132.0)
	var w := 136.0
	var hw := w * 0.5
	var hh := 4.5

	var bg := Polygon2D.new()
	bg.color = Color(0.02, 0.03, 0.08, 0.90)
	bg.polygon = PackedVector2Array([Vector2(-hw, -hh), Vector2(hw, -hh), Vector2(hw, hh), Vector2(-hw, hh)])
	_boss_hp_root.add_child(bg)

	_boss_hp_fill = Polygon2D.new()
	_boss_hp_fill.color = _accent_color
	_boss_hp_fill.polygon = PackedVector2Array([Vector2(0.0, -hh + 1.0), Vector2(w - 2.0, -hh + 1.0), Vector2(w - 2.0, hh - 1.0), Vector2(0.0, hh - 1.0)])
	_boss_hp_fill.position = Vector2(-hw + 1.0, 0.0)
	_boss_hp_root.add_child(_boss_hp_fill)

	_boss_hp_outline = Line2D.new()
	_boss_hp_outline.closed = true
	_boss_hp_outline.width = 1.6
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
		if is_boss_shielded:
			_boss_hp_fill.color = Color(0.0, 0.94, 1.0, 1.0)
		elif ratio <= 0.25:
			_boss_hp_fill.color = Color(1.0, 0.16, 0.25, 1.0)
		elif ratio <= 0.5:
			_boss_hp_fill.color = Color(1.0, 0.72, 0.15, 1.0)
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
			_punch_scale = lerpf(_punch_scale, 1.0, minf(delta * 15.0, 1.0))
			scale = Vector2(_punch_scale, _punch_scale)
		elif scale != Vector2.ONE:
			scale = Vector2.ONE

	# Morph between 3 geometric Triad Stances!
	_stance_timer -= delta
	if _stance_timer <= 0.0:
		_stance = (_stance + 1) % 3
		_stance_timer = 3.8 if is_in_group("enraged") else 4.5
		var m := _get_main()
		var v = m.get("vfx_manager") if m else null
		if v:
			v.spawn_expanding_ring(global_position, _tri_colors[_stance], 28.0, 6.0, 0.34, 3.2)

	var rage_mult := 1.32 if is_in_group("enraged") else 1.0
	if _outer_star_halo:
		_outer_star_halo.rotation += 1.2 * rage_mult * delta
	if _crimson_halo:
		_crimson_halo.rotation -= 2.1 * rage_mult * delta
	if _central_iris:
		_central_iris.rotation += 2.6 * rage_mult * delta
		var ip := 1.0 + 0.22 * sin(time_elapsed * 8.0)
		_central_iris.scale = Vector2(ip, ip)

	# Smoothly morph articulated Triad Weapon Booms into current stance coordinates
	for i in range(_tri_booms.size()):
		var boom := _tri_booms[i]
		if not is_instance_valid(boom):
			continue
		var target_pos := Vector2.ZERO
		match _stance:
			0: # Triad Rotating Wheel
				var ang := time_elapsed * 1.9 * rage_mult + TAU * float(i) / 3.0
				target_pos = Vector2(cos(ang) * 116.0, sin(ang) * 74.0)
			1: # Wide Bastion Horizontal Array
				target_pos = Vector2(float(i - 1) * 136.0, 26.0 if i != 1 else -44.0)
			_: # Nova Compact Triangle
				var ang2 := -time_elapsed * 3.1 * rage_mult + TAU * float(i) / 3.0
				target_pos = Vector2(cos(ang2) * 86.0, sin(ang2) * 64.0)
		boom.position = boom.position.lerp(target_pos, clampf(delta * 6.5, 0.0, 1.0))
		boom.rotation += delta * (4.2 if i == 0 else -3.4) * rage_mult
		if i < _tri_tethers.size() and is_instance_valid(_tri_tethers[i]):
			_tri_tethers[i].points = PackedVector2Array([Vector2.ZERO, boom.position])

	boss_hover_timer += delta
	position.y = boss_target_y + sin(boss_hover_timer * 1.75 * rage_mult) * 14.0
	position.x = clampf(spawn_x + sin(boss_hover_timer * 1.25 * rage_mult) * 175.0, 128.0, 592.0)

func _can_attack() -> bool:
	if _dead or not is_inside_tree() or get_tree().paused:
		return false
	var m := _get_main()
	if m and ((m.get("_is_stage_clearing") == true) or (m.get("_is_stage_losing") == true)):
		return false
	return true

func _spawn_bullet(pos: Vector2, vel: Vector2, col: Color, mode_name: String = "normal", mode_params: Dictionary = {}) -> void:
	var parent := get_parent()
	if not bullet_scene or not parent:
		return
	var b := bullet_scene.instantiate()
	b.global_position = pos
	b.velocity = vel
	if b.has_method("set_bullet_color"):
		b.set_bullet_color(col)
	if mode_name != "normal" and b.has_method("configure_mode"):
		b.configure_mode(mode_name, mode_params)
	parent.add_child(b)

func _spawn_beam(pos: Vector2, warn_t: float, active_t: float, col: Color, rot: float = 0.0, sweep: float = 0.0, follow_target: Node2D = null, follow_offset: Vector2 = Vector2.ZERO) -> void:
	var parent := get_parent()
	if not beam_scene or not parent:
		return
	var b := beam_scene.instantiate()
	if follow_target != null and is_instance_valid(follow_target):
		b.position = follow_target.global_position + follow_offset
		if "anchor_node" in b:
			b.anchor_node = follow_target
			b.anchor_offset = follow_offset
	else:
		b.position = pos
	b.rotation = rot
	b.warning_time = warn_t
	b.active_time = active_t
	b.scale.x = 0.85
	if "beam_color" in b:
		b.beam_color = col
	if "sweep_rate" in b:
		b.sweep_rate = sweep
	parent.add_child(b)
	_tracked_fx.append(b)

func _fire_primary_attack() -> void:
	if not _can_attack():
		return
	_alt_step += 1
	match _stance:
		0: # Wheel Stance: Every Wing fires its native signature projectile simultaneously!
			for i in range(_tri_booms.size()):
				var w := _tri_booms[i]
				if not is_instance_valid(w):
					continue
				var col_b: Color = _tri_colors[i]
				if i == 0:
					for sx in [-210.0, 210.0]:
						_spawn_bullet(w.global_position, Vector2(sx, 390.0), col_b, "ricochet", {"bounces_left": 2})
				elif i == 1:
					_spawn_bullet(w.global_position, Vector2(0.0, 330.0), col_b, "cluster_split", {"split_time": 0.44, "split_count": 3})
				else:
					_spawn_bullet(w.global_position, Vector2(-240.0 if w.position.x < 0 else 240.0, 200.0), col_b, "boomerang", {"return_accel": 475.0})
		1: # Bastion Array Stance: Twin Sine Helix streams + Accelerating Void Spears
			for i in range(_tri_booms.size()):
				var w := _tri_booms[i]
				if not is_instance_valid(w):
					continue
				if i == 1:
					_spawn_bullet(w.global_position, Vector2(0.0, 440.0), _tri_colors[1], "accelerating", {"accel_delay": 0.28, "max_accel_mult": 2.35})
				else:
					_spawn_bullet(w.global_position, Vector2(0.0, 405.0), _tri_colors[i], "sine_wave", {"wave_amp": 58.0, "wave_freq": 8.5, "wave_phase": float(i) * PI})
		_: # Nova Stance: 9-way Triad Ring Burst
			for k in range(9):
				var ang := float(_alt_step) * 0.35 + TAU * float(k) / 9.0
				_spawn_bullet(global_position, Vector2(cos(ang), sin(ang)) * 395.0, _tri_colors[k % 3], "normal")

func _fire_special_attack() -> void:
	if not _can_attack():
		return
	match _stance:
		0:
			# Prism Cross-Grid Beams anchored directly on the 3 Triad Booms!
			if _tri_booms.size() >= 3:
				_spawn_beam(_tri_booms[0].global_position, 1.0, 0.80, _tri_colors[0], -0.22, 0.12, _tri_booms[0], Vector2.ZERO)
				_spawn_beam(_tri_booms[1].global_position, 1.0, 0.80, _tri_colors[1], 0.0, 0.0, _tri_booms[1], Vector2.ZERO)
				_spawn_beam(_tri_booms[2].global_position, 1.0, 0.80, _tri_colors[2], 0.22, -0.12, _tri_booms[2], Vector2.ZERO)
		1:
			# Orbiting 9-Sphere Storm Halo + Escort Lancer/Drone
			for i in range(9):
				var ang := TAU * float(i) / 9.0
				_spawn_bullet(global_position, Vector2.DOWN * 380.0, _tri_colors[i % 3], "orbit_release", {"orbit_center": global_position, "orbit_anchor": self, "orbit_offset": Vector2.ZERO, "orbit_radius": 98.0, "orbit_angle": ang, "orbit_time": 0.45})
		_:
			# Crown Judgment Sweeps
			for lx in [175.0, 360.0, 545.0]:
				_spawn_beam(Vector2(lx, global_position.y + 30.0), 1.05, 0.80, _tri_colors[int(lx) % 3], 0.0, 0.0)

func _on_area_entered(area: Area2D) -> void:
	if health <= 0 or _dead:
		return
	if _emerge_invun_timer > 0.0:
		if area.is_in_group("lasers"):
			area.call_deferred("queue_free")
		return
	if area.is_in_group("lasers"):
		if area.has_meta("_hit_consumed"):
			return
		area.set_meta("_hit_consumed", true)
		var m := _get_main()
		var v = m.get("vfx_manager") if m else null
		if v:
			v.spawn_hit_sparks(area.global_position, _accent_color, 5)
		area.call_deferred("queue_free")
		take_damage(1)
	elif area.is_in_group("player") and area.has_method("take_damage"):
		area.take_damage()

func take_damage(amount: int = 1) -> void:
	if health <= 0 or _dead:
		return
	health -= amount
	_punch_scale = 1.08
	damage_flash_timer = 0.07
	modulate = Color(2.2, 2.2, 2.2, 1.0)
	_refresh_boss_hp_overlay()

	var m := _get_main()
	var v = m.get("vfx_manager") if m else null
	if m and m.has_method("update_boss_health"):
		m.update_boss_health(health, max_health)

	if health <= max_health / 2 and not is_in_group("enraged"):
		add_to_group("enraged")
		for ch in get_children():
			if ch is Timer:
				ch.wait_time *= 0.68
		if v:
			v.add_trauma(0.55)
			v.spawn_shockwave(global_position, 0.045, 1.15)
			v.spawn_floating_text(global_position + Vector2(0, -52), "%s ENRAGED!" % boss_display_name, Color(1.0, 0.25, 0.35), 1.15)

	if health <= 0:
		_trigger_defeat()

func _trigger_defeat() -> void:
	_dead = true
	remove_from_group("enemies")
	set_deferred("monitoring", false)
	set_deferred("monitorable", false)
	if _boss_hp_root:
		_boss_hp_root.visible = false
	_clear_tracked_fx()

	var m := _get_main()
	var v = m.get("vfx_manager") if m else null
	var parent := get_parent()

	if m and m.has_method("add_score"):
		m.add_score(900)
	SoundManager.play("explosion")
	if explosion_scene and parent:
		var blast := explosion_scene.instantiate()
		blast.global_position = global_position
		blast.scale = Vector2(3.8, 3.8)
		blast.ring_color = _accent_color
		parent.call_deferred("add_child", blast)
	if v:
		v.add_trauma(1.0)
		v.hit_stop(0.12, 0.08)
		v.spawn_shockwave(global_position, 0.06, 1.3)
		v.spawn_expanding_ring(global_position, _accent_color, 34.0, 9.5, 0.55, 5.0)
		v.spawn_floating_text(global_position, "%s SHATTERED!" % boss_display_name, _accent_color, 1.35)
	if m and m.has_method("_spawn_boss_death_fireworks"):
		m._spawn_boss_death_fireworks(global_position, _accent_color, true)
	if m and m.has_method("on_boss_defeated"):
		m.on_boss_defeated(self)
	call_deferred("queue_free")
