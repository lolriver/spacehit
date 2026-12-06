extends Node2D
class_name StageHazardManager

const HAZARD_MAP := {
	15: "ion_emp_node",
	16: "solar_flare",
	17: "gravity_well",
	18: "meteor_belt",
	19: "ion_emp_node",
	20: "laser_gate",
	21: "warp_rift",
	22: "solar_flare",
	23: "ion_emp_node",
	24: "plasma_arc",
	25: "meteor_belt",
	26: "solar_flare",
	27: "meteor_belt",
	28: "laser_gate",
	29: "ion_emp_node",
	30: "warp_rift",
	31: "gravity_well",
	32: "plasma_arc",
	33: "solar_flare",
	34: "ion_emp_node",
	35: "laser_gate",
	36: "meteor_belt",
	37: "gravity_well",
	38: "solar_flare",
	39: "plasma_arc",
	40: "laser_gate",
	41: "ion_emp_node",
	42: "warp_rift",
	43: "meteor_belt",
	44: "gravity_well",
	45: "warp_rift",
	46: "plasma_arc",
	47: "solar_flare",
	48: "gravity_well",
	49: "plasma_arc",
	50: "warp_rift",
}

const HAZARD_META := {
	"ion_emp_node": {
		"tag": "EMP CAPACITORS",
		"brief": "Anomaly: Shoot drifting EMP Capacitors to detonate chain lightning & clear bullets.",
		"color": Color(0.18, 0.96, 1.0, 1.0),
	},
	"solar_flare": {
		"tag": "SOLAR FLARES",
		"brief": "Anomaly: blazing plasma corridors telegraph before igniting lanes & melting rocks.",
		"color": Color(1.0, 0.60, 0.12, 1.0),
	},
	"gravity_well": {
		"tag": "GRAVITY LENS",
		"brief": "Anomaly: orbiting singularity wells warp nearby projectiles into curved trajectories.",
		"color": Color(0.76, 0.28, 1.0, 1.0),
	},
	"meteor_belt": {
		"tag": "COMET SQUALL",
		"brief": "Anomaly: blazing diagonal comet streaks slice across highlighted flight corridors.",
		"color": Color(0.45, 0.92, 1.0, 1.0),
	},
	"laser_gate": {
		"tag": "LASER TRIPGATES",
		"brief": "Anomaly: horizontal security laser sweeps leave one glowing cyan safe opening.",
		"color": Color(1.0, 0.20, 0.54, 1.0),
	},
	"warp_rift": {
		"tag": "WARP RIFTS",
		"brief": "Anomaly: crimson subspace portals open mid-arena and unleash ricochet ambushes.",
		"color": Color(0.96, 0.24, 0.68, 1.0),
	},
	"plasma_arc": {
		"tag": "TESLA CROSS-ARCS",
		"brief": "Anomaly: twin side emitters discharge angled arc-lightning corridors across center.",
		"color": Color(0.28, 1.0, 0.62, 1.0),
	},
}

var current_stage: int = 1
var current_hazard_id: String = ""
var is_active_run: bool = false

var _main_ref: Node = null
var _spawn_timer: float = 2.6
var _active_nodes: Array[Node] = []
var _cycle_idx: int = 0

static var _cached_bullet_scene: PackedScene = null
static var _shared_add_mat: CanvasItemMaterial = null

static func _get_bullet_scene() -> PackedScene:
	if not _cached_bullet_scene:
		_cached_bullet_scene = load("res://enemy_bullet.tscn")
	return _cached_bullet_scene

static func _get_add_mat() -> CanvasItemMaterial:
	if not _shared_add_mat:
		_shared_add_mat = CanvasItemMaterial.new()
		_shared_add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	return _shared_add_mat

static func get_hazard_spec(lvl: int) -> Dictionary:
	if lvl < 15 or lvl > 50 or not HAZARD_MAP.has(lvl):
		return {"id": "", "tag": "", "brief": "", "color": Color.WHITE}
	var hid: String = String(HAZARD_MAP[lvl])
	var meta: Dictionary = HAZARD_META.get(hid, {})
	return {
		"id": hid,
		"tag": String(meta.get("tag", "")),
		"brief": String(meta.get("brief", "")),
		"color": meta.get("color", Color.CYAN),
	}

func configure_for_stage(main_node: Node, lvl: int) -> void:
	clear_hazards()
	_main_ref = main_node
	current_stage = lvl
	var spec := get_hazard_spec(lvl)
	current_hazard_id = String(spec.get("id", ""))
	is_active_run = not current_hazard_id.is_empty()
	_cycle_idx = 0
	_spawn_timer = 2.1 if is_active_run else 999.0

func clear_hazards() -> void:
	is_active_run = false
	current_hazard_id = ""
	for n in _active_nodes:
		if is_instance_valid(n) and not n.is_queued_for_deletion():
			n.queue_free()
	_active_nodes.clear()
	for ch in get_children():
		if is_instance_valid(ch):
			ch.queue_free()

func _exit_tree() -> void:
	clear_hazards()

func _physics_process(delta: float) -> void:
	if not is_active_run or current_hazard_id.is_empty():
		return
	if not _main_ref or not is_instance_valid(_main_ref):
		return
	if get_tree() and get_tree().paused:
		return
	if int(_main_ref.get("current_state")) != 2: # STATE_PLAYING
		return
	if (_main_ref.get("_is_stage_clearing") == true) or (_main_ref.get("_is_stage_losing") == true):
		return

	# Prune freed entries
	var kept: Array[Node] = []
	for n in _active_nodes:
		if is_instance_valid(n) and not n.is_queued_for_deletion():
			kept.append(n)
	_active_nodes = kept

	_spawn_timer -= delta
	if _spawn_timer <= 0.0:
		if _active_nodes.size() < 2:
			_trigger_hazard()
		var base_cd := 7.4
		if current_hazard_id == "ion_emp_node":
			base_cd = 8.4
		elif current_hazard_id == "gravity_well":
			base_cd = 8.0
		elif current_hazard_id == "meteor_belt":
			base_cd = 6.6
		if (_main_ref.get("is_boss_active") == true):
			base_cd += 1.4
		if current_stage >= 50 and int(_main_ref.get("level_50_phase")) >= 2:
			base_cd += 2.2
		_spawn_timer = base_cd

func _trigger_hazard() -> void:
	_cycle_idx += 1
	match current_hazard_id:
		"ion_emp_node":
			_spawn_emp_capacitor()
		"solar_flare":
			_spawn_solar_flare()
		"gravity_well":
			_spawn_gravity_well()
		"meteor_belt":
			_spawn_comet_squall()
		"laser_gate":
			_spawn_laser_gate()
		"warp_rift":
			_spawn_warp_rift()
		"plasma_arc":
			_spawn_plasma_arc()

# ── 1. Shootable EMP Capacitor Node (Skill Reward) ────────────────────────
func _spawn_emp_capacitor() -> void:
	var cap := Area2D.new()
	cap.name = "EMPCapacitorNode"
	cap.add_to_group("stage_hazards")
	cap.collision_layer = 4
	cap.collision_mask = 2
	var start_left := (_cycle_idx % 2 == 1)
	var start_x := 85.0 if start_left else 635.0
	var drift_vx := 78.0 if start_left else -78.0
	cap.position = Vector2(start_x, randf_range(340.0, 520.0))

	var col_shape := CollisionShape2D.new()
	var cs := CircleShape2D.new()
	cs.radius = 28.0
	col_shape.shape = cs
	cap.add_child(col_shape)

	var body := Polygon2D.new()
	var hex := PackedVector2Array()
	for i in range(6):
		var a := TAU * float(i) / 6.0
		hex.append(Vector2(cos(a), sin(a)) * 22.0)
	body.polygon = hex
	body.color = Color(0.05, 0.25, 0.36, 0.92)
	cap.add_child(body)

	var ring := Line2D.new()
	ring.closed = true
	ring.width = 3.0
	ring.material = _get_add_mat()
	ring.default_color = Color(0.18, 0.96, 1.0, 0.96)
	var rpts := PackedVector2Array()
	for i in range(6):
		var a := TAU * float(i) / 6.0
		rpts.append(Vector2(cos(a), sin(a)) * 24.0)
	ring.points = rpts
	cap.add_child(ring)

	var core := Polygon2D.new()
	core.material = _get_add_mat()
	core.color = Color(0.7, 1.0, 1.0, 0.95)
	core.polygon = PackedVector2Array([Vector2(0, -10), Vector2(10, 0), Vector2(0, 10), Vector2(-10, 0)])
	cap.add_child(core)

	var hp_ring := Line2D.new()
	hp_ring.closed = true
	hp_ring.width = 2.0
	hp_ring.material = _get_add_mat()
	hp_ring.default_color = Color(1.0, 0.88, 0.25, 0.9)
	var outer := PackedVector2Array()
	for i in range(12):
		var a := TAU * float(i) / 12.0
		outer.append(Vector2(cos(a), sin(a)) * 31.0)
	hp_ring.points = outer
	cap.add_child(hp_ring)

	cap.set_meta("emp_hp", 3)
	cap.set_meta("emp_age", 0.0)
	cap.set_meta("emp_vx", drift_vx)

	cap.area_entered.connect(func(area: Area2D):
		if not is_instance_valid(cap) or cap.is_queued_for_deletion():
			return
		if area.is_in_group("lasers"):
			if area.has_meta("_hit_consumed"):
				return
			area.set_meta("_hit_consumed", true)
			if not (area.get("is_pierce") == true):
				area.call_deferred("queue_free")
			var hp: int = int(cap.get_meta("emp_hp", 3)) - 1
			cap.set_meta("emp_hp", hp)
			cap.scale = Vector2(1.24, 1.24)
			SoundManager.play("hit")
			if hp <= 0:
				_detonate_emp_capacitor(cap)
	)

	var script_upd := func(node_ref: Area2D, d: float):
		var age: float = float(node_ref.get_meta("emp_age", 0.0)) + d
		node_ref.set_meta("emp_age", age)
		node_ref.position.x += float(node_ref.get_meta("emp_vx", 60.0)) * d
		node_ref.position.y += sin(age * 3.5) * 32.0 * d
		node_ref.rotation += d * 2.2
		node_ref.scale = node_ref.scale.lerp(Vector2.ONE, clampf(d * 10.0, 0.0, 1.0))
		if age > 8.2 or node_ref.position.x < -50.0 or node_ref.position.x > 770.0:
			node_ref.queue_free()

	cap.set_meta("upd", script_upd)
	add_child(cap)
	_active_nodes.append(cap)
	var vfx = _main_ref.get("vfx_manager")
	if vfx:
		vfx.spawn_floating_text(cap.position + Vector2(0, -34), "SHOOT EMP CORE!", Color(0.25, 0.96, 1.0), 0.92)

func _detonate_emp_capacitor(cap: Area2D) -> void:
	if not is_instance_valid(cap) or cap.is_queued_for_deletion():
		return
	var origin: Vector2 = cap.global_position
	cap.queue_free()

	SoundManager.play("explosion")
	var vfx = _main_ref.get("vfx_manager")
	if vfx:
		vfx.add_trauma(0.45)
		vfx.spawn_expanding_ring(origin, Color(0.2, 0.96, 1.0, 0.98), 26.0, 8.5, 0.42, 4.5)
		vfx.spawn_floating_text(origin, "EMP SURGE!", Color(0.35, 1.0, 1.0), 1.25)

	if _main_ref.has_method("add_score"):
		_main_ref.add_score(250)

	# Clear nearby enemy bullets cleanly
	for b in get_tree().get_nodes_in_group("enemy_bullets"):
		if is_instance_valid(b) and not b.is_queued_for_deletion():
			if b.global_position.distance_to(origin) <= 230.0 and not b.name.begins_with("BossBeam"):
				b.queue_free()

	# Chain-lightning damage up to 4 enemies within 290px
	var hits := 0
	for en in get_tree().get_nodes_in_group("enemies"):
		if hits >= 4:
			break
		if is_instance_valid(en) and not en.is_queued_for_deletion():
			var d: float = en.global_position.distance_to(origin)
			if d <= 290.0 and en.has_method("take_damage"):
				hits += 1
				_spawn_chain_lightning(origin, en.global_position, Color(0.22, 0.98, 1.0, 0.98))
				en.take_damage(5)

func _spawn_chain_lightning(a: Vector2, b: Vector2, col: Color) -> void:
	var arc := Line2D.new()
	arc.width = 4.2
	arc.material = _get_add_mat()
	arc.default_color = col
	var pts := PackedVector2Array([a])
	for i in range(1, 5):
		var t := float(i) / 5.0
		var p := a.lerp(b, t) + Vector2(randf_range(-18.0, 18.0), randf_range(-18.0, 18.0))
		pts.append(p)
	pts.append(b)
	arc.points = pts
	add_child(arc)
	var tw := arc.create_tween()
	tw.tween_property(arc, "default_color:a", 0.0, 0.24)
	tw.chain().tween_callback(arc.queue_free)

# ── 2. Solar Flare Corridor ───────────────────────────────────────────────
func _spawn_solar_flare() -> void:
	var lane_x := randf_range(115.0, 605.0)
	var flare := Area2D.new()
	flare.name = "SolarFlareHazard"
	flare.add_to_group("stage_hazards")
	flare.collision_layer = 8
	flare.collision_mask = 1
	flare.position = Vector2(lane_x, 640.0)
	flare.monitoring = false

	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	rect.size = Vector2(88.0, 1280.0)
	shape.shape = rect
	flare.add_child(shape)

	var strip := Polygon2D.new()
	strip.polygon = PackedVector2Array([Vector2(-44, -640), Vector2(44, -640), Vector2(44, 640), Vector2(-44, 640)])
	strip.color = Color(1.0, 0.56, 0.12, 0.10)
	strip.material = _get_add_mat()
	flare.add_child(strip)

	var border_l := Line2D.new()
	border_l.width = 2.6
	border_l.material = _get_add_mat()
	border_l.default_color = Color(1.0, 0.65, 0.15, 0.72)
	border_l.points = PackedVector2Array([Vector2(-44, -640), Vector2(-44, 640)])
	flare.add_child(border_l)

	var border_r := Line2D.new()
	border_r.width = 2.6
	border_r.material = _get_add_mat()
	border_r.default_color = Color(1.0, 0.65, 0.15, 0.72)
	border_r.points = PackedVector2Array([Vector2(44, -640), Vector2(44, 640)])
	flare.add_child(border_r)

	flare.set_meta("age", 0.0)
	flare.set_meta("active", false)
	flare.set_meta("hit_done", false)

	flare.area_entered.connect(func(area: Area2D):
		if bool(flare.get_meta("active", false)) and not bool(flare.get_meta("hit_done", false)) and area.is_in_group("player"):
			if area.has_method("take_damage"):
				flare.set_meta("hit_done", true)
				area.take_damage()
	)

	var upd := func(node_ref: Area2D, d: float):
		var age: float = float(node_ref.get_meta("age", 0.0)) + d
		node_ref.set_meta("age", age)
		if not bool(node_ref.get_meta("active", false)):
			var pulse := 0.5 + 0.5 * sin(age * 24.0)
			strip.color.a = 0.08 + pulse * 0.14
			if age >= 1.35:
				node_ref.set_meta("active", true)
				node_ref.set_meta("age", 0.0)
				node_ref.monitoring = true
				strip.color = Color(1.0, 0.72, 0.25, 0.58)
				border_l.width = 5.0
				border_r.width = 5.0
				SoundManager.play("laser")
				var vfx = _main_ref.get("vfx_manager")
				if vfx:
					vfx.add_trauma(0.32)
				# Melt basic rocks caught inside flare ribbon
				for en in get_tree().get_nodes_in_group("enemies"):
					if is_instance_valid(en) and not en.is_queued_for_deletion():
						if int(en.get("enemy_type")) in [0, 1, 2] and absf(en.global_position.x - node_ref.position.x) < 46.0:
							if en.has_method("take_damage"):
								en.take_damage(99)
		else:
			if not bool(node_ref.get_meta("hit_done", false)):
				for ov in node_ref.get_overlapping_areas():
					if ov.is_in_group("player") and ov.has_method("take_damage"):
						node_ref.set_meta("hit_done", true)
						ov.take_damage()
						break
			strip.color.a = maxf(0.0, 0.58 * (1.0 - age / 0.62))
			if age >= 0.62:
				node_ref.queue_free()

	flare.set_meta("upd", upd)
	add_child(flare)
	_active_nodes.append(flare)
	var vfx = _main_ref.get("vfx_manager")
	if vfx:
		vfx.spawn_floating_text(Vector2(lane_x, 220.0), "SOLAR FLARE!", Color(1.0, 0.68, 0.18), 1.0)

# ── 3. Singularity Gravity Lens ───────────────────────────────────────────
func _spawn_gravity_well() -> void:
	var well := Node2D.new()
	well.name = "GravityLensWell"
	well.add_to_group("stage_hazards")
	well.position = Vector2(randf_range(190.0, 530.0), randf_range(470.0, 680.0))

	for r_i in range(2):
		var ring := Line2D.new()
		ring.closed = true
		ring.width = 2.6 if r_i == 0 else 1.8
		ring.material = _get_add_mat()
		ring.default_color = Color(0.78, 0.30, 1.0, 0.85 if r_i == 0 else 0.45)
		var pts := PackedVector2Array()
		var rad := 64.0 if r_i == 0 else 112.0
		var sides := 18 if r_i == 0 else 24
		for i in range(sides):
			var a := TAU * float(i) / float(sides)
			pts.append(Vector2(cos(a), sin(a)) * rad)
		ring.points = pts
		well.add_child(ring)

	var core := Polygon2D.new()
	core.color = Color(0.16, 0.04, 0.28, 0.82)
	var cpts := PackedVector2Array()
	for i in range(12):
		var a := TAU * float(i) / 12.0
		cpts.append(Vector2(cos(a), sin(a)) * 22.0)
	core.polygon = cpts
	well.add_child(core)

	well.set_meta("age", 0.0)
	well.scale = Vector2(0.15, 0.15)
	var upd := func(node_ref: Node2D, d: float):
		var age: float = float(node_ref.get_meta("age", 0.0)) + d
		node_ref.set_meta("age", age)
		var s := clampf(age / 0.45, 0.15, 1.0) if age < 3.6 else clampf(1.0 - (age - 3.6) / 0.45, 0.0, 1.0)
		node_ref.scale = Vector2(s, s)
		node_ref.rotation += d * 2.8
		if age >= 0.45 and age < 3.6:
			# Gently bend passing enemy bullets in curved orbital arcs!
			for b in get_tree().get_nodes_in_group("enemy_bullets"):
				if is_instance_valid(b) and not b.is_queued_for_deletion() and ("velocity" in b):
					var to_center: Vector2 = node_ref.global_position - b.global_position
					var dist: float = to_center.length()
					if dist > 26.0 and dist < 215.0:
						var tang := Vector2(-to_center.y, to_center.x).normalized()
						b.velocity += (tang * 290.0 + to_center.normalized() * 90.0) * d
		if age >= 4.05:
			node_ref.queue_free()

	well.set_meta("upd", upd)
	add_child(well)
	_active_nodes.append(well)

# ── 4. Diagonal Comet Squall ──────────────────────────────────────────────
func _spawn_comet_squall() -> void:
	var from_left := (_cycle_idx % 2 == 1)
	var start_pt := Vector2(-30.0 if from_left else 750.0, randf_range(120.0, 340.0))
	var end_pt := Vector2(760.0 if from_left else -40.0, randf_range(760.0, 1140.0))
	var dir := (end_pt - start_pt).normalized()

	var root_n := Node2D.new()
	root_n.name = "CometSquallWarning"
	root_n.add_to_group("stage_hazards")
	var warn := Line2D.new()
	warn.width = 2.4
	warn.material = _get_add_mat()
	warn.default_color = Color(0.42, 0.92, 1.0, 0.65)
	warn.points = PackedVector2Array([start_pt, end_pt])
	root_n.add_child(warn)

	root_n.set_meta("age", 0.0)
	root_n.set_meta("launched", false)

	var upd := func(node_ref: Node2D, d: float):
		var age: float = float(node_ref.get_meta("age", 0.0)) + d
		node_ref.set_meta("age", age)
		if not bool(node_ref.get_meta("launched", false)):
			warn.default_color.a = 0.25 + 0.55 * (0.5 + 0.5 * sin(age * 28.0))
			if age >= 1.15:
				node_ref.set_meta("launched", true)
				warn.queue_free()
				_launch_comet_projectile(node_ref, start_pt, dir)
		else:
			if age >= 3.2:
				node_ref.queue_free()

	root_n.set_meta("upd", upd)
	add_child(root_n)
	_active_nodes.append(root_n)

func _launch_comet_projectile(parent_n: Node2D, start_pt: Vector2, dir: Vector2) -> void:
	var comet := Area2D.new()
	comet.collision_layer = 8
	comet.collision_mask = 1
	comet.position = start_pt
	comet.rotation = dir.angle() - PI * 0.5

	var cs := CollisionShape2D.new()
	var cr := CircleShape2D.new()
	cr.radius = 20.0
	cs.shape = cr
	comet.add_child(cs)

	var tail := Line2D.new()
	tail.width = 12.0
	tail.material = _get_add_mat()
	tail.default_color = Color(0.35, 0.88, 1.0, 0.72)
	tail.points = PackedVector2Array([Vector2(0, 0), Vector2(0, -90)])
	comet.add_child(tail)

	var head := Polygon2D.new()
	head.color = Color(0.85, 0.98, 1.0, 1.0)
	head.polygon = PackedVector2Array([Vector2(0, 18), Vector2(-13, 0), Vector2(0, -14), Vector2(13, 0)])
	comet.add_child(head)

	comet.set_meta("vel", dir * 680.0)
	comet.area_entered.connect(func(area: Area2D):
		if area.is_in_group("player") and area.has_method("take_damage"):
			area.take_damage()
			comet.queue_free()
	)
	parent_n.add_child(comet)
	comet.set_meta("is_comet", true)

# ── 5. Orbital Laser TripGate (Safe Opening Doorway) ──────────────────────
func _spawn_laser_gate() -> void:
	var gap_x := randf_range(160.0, 560.0)
	var gap_half := 118.0
	var bar_y := randf_range(660.0, 820.0)

	var gate := Area2D.new()
	gate.name = "LaserTripGate"
	gate.add_to_group("stage_hazards")
	gate.collision_layer = 8
	gate.collision_mask = 1
	gate.position = Vector2(0.0, bar_y)
	gate.monitoring = false

	# Left & Right segments flanking safe gap
	var lw := maxf(gap_x - gap_half, 10.0)
	var rx := minf(gap_x + gap_half, 710.0)
	var rw := maxf(720.0 - rx, 10.0)

	var col_l := CollisionShape2D.new()
	var rl := RectangleShape2D.new()
	rl.size = Vector2(lw, 22.0)
	col_l.shape = rl
	col_l.position = Vector2(lw * 0.5, 0.0)
	gate.add_child(col_l)

	var col_r := CollisionShape2D.new()
	var rr := RectangleShape2D.new()
	rr.size = Vector2(rw, 22.0)
	col_r.shape = rr
	col_r.position = Vector2(rx + rw * 0.5, 0.0)
	gate.add_child(col_r)

	var line_l := Line2D.new()
	line_l.width = 3.0
	line_l.material = _get_add_mat()
	line_l.default_color = Color(1.0, 0.22, 0.54, 0.72)
	line_l.points = PackedVector2Array([Vector2(0.0, 0.0), Vector2(gap_x - gap_half, 0.0)])
	gate.add_child(line_l)

	var line_r := Line2D.new()
	line_r.width = 3.0
	line_r.material = _get_add_mat()
	line_r.default_color = Color(1.0, 0.22, 0.54, 0.72)
	line_r.points = PackedVector2Array([Vector2(gap_x + gap_half, 0.0), Vector2(720.0, 0.0)])
	gate.add_child(line_r)

	var safe_marker := Line2D.new()
	safe_marker.width = 2.4
	safe_marker.material = _get_add_mat()
	safe_marker.default_color = Color(0.0, 1.0, 0.85, 0.72)
	safe_marker.points = PackedVector2Array([
		Vector2(gap_x - gap_half, -18), Vector2(gap_x - gap_half, 18),
		Vector2(gap_x + gap_half, 18), Vector2(gap_x + gap_half, -18)
	])
	gate.add_child(safe_marker)

	gate.set_meta("age", 0.0)
	gate.set_meta("active", false)
	gate.set_meta("hit_done", false)

	gate.area_entered.connect(func(area: Area2D):
		if bool(gate.get_meta("active", false)) and not bool(gate.get_meta("hit_done", false)) and area.is_in_group("player"):
			if area.has_method("take_damage"):
				gate.set_meta("hit_done", true)
				area.take_damage()
	)

	var upd := func(node_ref: Area2D, d: float):
		var age: float = float(node_ref.get_meta("age", 0.0)) + d
		node_ref.set_meta("age", age)
		if not bool(node_ref.get_meta("active", false)):
			var p := 0.4 + 0.6 * (0.5 + 0.5 * sin(age * 24.0))
			line_l.default_color.a = p
			line_r.default_color.a = p
			if age >= 1.35:
				node_ref.set_meta("active", true)
				node_ref.set_meta("age", 0.0)
				node_ref.monitoring = true
				line_l.width = 24.0
				line_r.width = 24.0
				line_l.default_color = Color(1.0, 0.9, 0.95, 1.0)
				line_r.default_color = Color(1.0, 0.9, 0.95, 1.0)
				SoundManager.play("laser")
		else:
			if not bool(node_ref.get_meta("hit_done", false)):
				for ov in node_ref.get_overlapping_areas():
					if ov.is_in_group("player") and ov.has_method("take_damage"):
						node_ref.set_meta("hit_done", true)
						ov.take_damage()
						break
			node_ref.modulate.a = maxf(0.0, 1.0 - age / 0.55)
			if age >= 0.55:
				node_ref.queue_free()

	gate.set_meta("upd", upd)
	add_child(gate)
	_active_nodes.append(gate)
	var vfx = _main_ref.get("vfx_manager")
	if vfx:
		vfx.spawn_floating_text(Vector2(gap_x, bar_y - 26.0), "SAFE GAP", Color(0.1, 1.0, 0.85), 0.95)

# ── 6. Subspace Warp Rift Ambush ──────────────────────────────────────────
func _spawn_warp_rift() -> void:
	var pos := Vector2(randf_range(150.0, 570.0), randf_range(260.0, 420.0))
	var rift := Node2D.new()
	rift.name = "WarpRiftAnomaly"
	rift.add_to_group("stage_hazards")
	rift.position = pos

	var rim := Line2D.new()
	rim.closed = true
	rim.width = 3.0
	rim.material = _get_add_mat()
	rim.default_color = Color(0.98, 0.24, 0.72, 0.95)
	rim.points = PackedVector2Array([Vector2(0, -34), Vector2(18, 0), Vector2(0, 34), Vector2(-18, 0)])
	rift.add_child(rim)

	rift.set_meta("age", 0.0)
	rift.set_meta("fired", false)

	var upd := func(node_ref: Node2D, d: float):
		var age: float = float(node_ref.get_meta("age", 0.0)) + d
		node_ref.set_meta("age", age)
		node_ref.rotation += d * 3.8
		var s := clampf(age / 0.45, 0.2, 1.15)
		node_ref.scale = Vector2(s, s)
		if not bool(node_ref.get_meta("fired", false)) and age >= 1.1:
			node_ref.set_meta("fired", true)
			var b_sc := _get_bullet_scene()
			if b_sc and _main_ref:
				for i in range(3):
					var ang := PI * 0.5 + float(i - 1) * 0.42
					var b := b_sc.instantiate()
					b.global_position = node_ref.global_position
					b.velocity = Vector2(cos(ang) * 340.0, sin(ang) * 340.0)
					if b.has_method("set_bullet_color"):
						b.set_bullet_color(Color(0.98, 0.25, 0.74, 1.0))
					if b.has_method("configure_mode"):
						b.configure_mode("ricochet" if (i != 1) else "sine_wave", {"bounces_left": 1})
					_main_ref.add_child(b)
		if age >= 1.65:
			node_ref.queue_free()

	rift.set_meta("upd", upd)
	add_child(rift)
	_active_nodes.append(rift)

# ── 7. Twin Side Tesla Cross-Arcs ─────────────────────────────────────────
func _spawn_plasma_arc() -> void:
	var y_l := randf_range(460.0, 740.0)
	var y_r := randf_range(460.0, 740.0)
	var p1 := Vector2(20.0, y_l)
	var p2 := Vector2(700.0, y_r)
	var mid := (p1 + p2) * 0.5
	var ang := (p2 - p1).angle()

	var arc := Area2D.new()
	arc.name = "PlasmaCrossArc"
	arc.add_to_group("stage_hazards")
	arc.collision_layer = 8
	arc.collision_mask = 1
	arc.position = mid
	arc.rotation = ang
	arc.monitoring = false

	var shape := CollisionShape2D.new()
	var rect := RectangleShape2D.new()
	var dist := p1.distance_to(p2)
	rect.size = Vector2(dist, 22.0)
	shape.shape = rect
	arc.add_child(shape)

	var l_node := Line2D.new()
	l_node.width = 2.6
	l_node.material = _get_add_mat()
	l_node.default_color = Color(0.28, 1.0, 0.62, 0.75)
	l_node.points = PackedVector2Array([Vector2(-dist * 0.5, 0.0), Vector2(dist * 0.5, 0.0)])
	arc.add_child(l_node)

	arc.set_meta("age", 0.0)
	arc.set_meta("active", false)
	arc.set_meta("hit_done", false)

	arc.area_entered.connect(func(area: Area2D):
		if bool(arc.get_meta("active", false)) and not bool(arc.get_meta("hit_done", false)) and area.is_in_group("player"):
			if area.has_method("take_damage"):
				arc.set_meta("hit_done", true)
				area.take_damage()
	)

	var upd := func(node_ref: Area2D, d: float):
		var age: float = float(node_ref.get_meta("age", 0.0)) + d
		node_ref.set_meta("age", age)
		if not bool(node_ref.get_meta("active", false)):
			l_node.default_color.a = 0.25 + 0.6 * (0.5 + 0.5 * sin(age * 24.0))
			if age >= 1.25:
				node_ref.set_meta("active", true)
				node_ref.set_meta("age", 0.0)
				node_ref.monitoring = true
				l_node.width = 18.0
				l_node.default_color = Color(0.7, 1.0, 0.85, 1.0)
				SoundManager.play("laser")
		else:
			if not bool(node_ref.get_meta("hit_done", false)):
				for ov in node_ref.get_overlapping_areas():
					if ov.is_in_group("player") and ov.has_method("take_damage"):
						node_ref.set_meta("hit_done", true)
						ov.take_damage()
						break
			node_ref.modulate.a = maxf(0.0, 1.0 - age / 0.50)
			if age >= 0.50:
				node_ref.queue_free()

	arc.set_meta("upd", upd)
	add_child(arc)
	_active_nodes.append(arc)

func _process(delta: float) -> void:
	if not is_active_run or not _main_ref or not is_instance_valid(_main_ref):
		return
	if get_tree() and get_tree().paused:
		return
	if int(_main_ref.get("current_state")) != 2:
		return
	if (_main_ref.get("_is_stage_clearing") == true) or (_main_ref.get("_is_stage_losing") == true):
		return
	for n in _active_nodes:
		if is_instance_valid(n) and not n.is_queued_for_deletion():
			if n.has_meta("upd"):
				var fn: Callable = n.get_meta("upd")
				if fn.is_valid():
					fn.call(n, delta)
			for ch in n.get_children():
				if is_instance_valid(ch) and ch.has_meta("is_comet"):
					ch.position += Vector2(ch.get_meta("vel")) * delta
					if ch.position.y > 1360.0 or ch.position.x < -120.0 or ch.position.x > 840.0:
						ch.queue_free()
