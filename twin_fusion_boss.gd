extends Area2D

## Stage-Unique Twin-Core Fusion Overlords (Stages 40, 42, 44, 46, 47, 48, 49).
## Emerges when BOTH Twin Boss Inner Cores converge at screen center into a massive
## unified reactor chassis with distinct stage silhouette, orbitals, and signature attacks.

@export var fusion_stage: int = 48
@export var speed: float = 105.0
@export var explosion_scene: PackedScene = preload("res://explosion.tscn")
@export var bullet_scene: PackedScene = preload("res://enemy_bullet.tscn")
@export var beam_scene: PackedScene = preload("res://boss_beam.tscn")
@export var enemy_scene: PackedScene = preload("res://enemy.tscn")

var enemy_type: int = 5
var boss_part: int = 3 # 3: Massive Fused Hyper-Core
var boss_profile: int = 4
var is_boss_shielded: bool = false
var is_boss_arrived: bool = true
var boss_target_y: float = 305.0
var boss_hover_timer: float = 0.0

var max_health: int = 195
var health: int = 195
var boss_display_name: String = "TWIN FUSION OVERLORD"
var _accent_color: Color = Color(1.0, 0.78, 0.18, 1.0)
var _secondary_color: Color = Color(0.66, 0.25, 1.0, 1.0)
var _hull_color: Color = Color(0.10, 0.03, 0.14, 0.98)
var _chassis_kind: String = "eclipse"

var time_elapsed: float = 0.0
var spawn_x: float = 360.0
var damage_flash_timer: float = 0.0
var _emerge_invun_timer: float = 0.55
var _punch_scale: float = 1.0
var _dead: bool = false
var _swing_width: float = 165.0
var _swing_speed: float = 1.15
var _spiral_angle: float = 0.0
var _alt_step: int = 0
var _shield_cycle_seq: int = 0

var _visual_root: Node2D = null
var _outline_node: Line2D = null
var _glow_node: Line2D = null
var _boss_aura_ring: Line2D = null
var _core_eye: Polygon2D = null
var _turbine_ring: Node2D = null
var _satellites: Array[Node2D] = []
var _wings: Array[Node2D] = []
var _lightning_arcs: Array[Line2D] = []
var _lightning_timer: float = 0.0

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

static func get_stage_config(stage: int) -> Dictionary:
	match stage:
		40:
			return {
				"name": "CHRONO AEGIS TITAN",
				"kind": "chrono",
				"hp": 165,
				"accent": Color(1.0, 0.78, 0.14, 1.0),
				"secondary": Color(0.16, 0.96, 1.0, 1.0),
				"hull": Color(0.06, 0.09, 0.16, 0.98),
				"swing_w": 175.0,
				"swing_s": 1.25,
				"primary_cd": 1.35,
				"special_cd": 3.30,
			}
		42:
			return {
				"name": "ABYSSAL HIVEMIND",
				"kind": "hivemind",
				"hp": 175,
				"accent": Color(0.76, 0.24, 1.0, 1.0),
				"secondary": Color(1.0, 0.14, 0.45, 1.0),
				"hull": Color(0.09, 0.02, 0.16, 0.98),
				"swing_w": 155.0,
				"swing_s": 1.05,
				"primary_cd": 1.45,
				"special_cd": 3.55,
			}
		44:
			return {
				"name": "TEMPEST VORTEX ARCHON",
				"kind": "vortex",
				"hp": 185,
				"accent": Color(0.0, 0.94, 1.0, 1.0),
				"secondary": Color(1.0, 0.18, 0.44, 1.0),
				"hull": Color(0.03, 0.09, 0.16, 0.98),
				"swing_w": 185.0,
				"swing_s": 1.45,
				"primary_cd": 0.95,
				"special_cd": 3.20,
			}
		46:
			return {
				"name": "PLASMA HYDRA NEXUS",
				"kind": "hydra",
				"hp": 195,
				"accent": Color(0.18, 1.0, 0.56, 1.0),
				"secondary": Color(1.0, 0.18, 0.72, 1.0),
				"hull": Color(0.03, 0.14, 0.09, 0.98),
				"swing_w": 165.0,
				"swing_s": 1.20,
				"primary_cd": 1.30,
				"special_cd": 3.60,
			}
		47:
			return {
				"name": "OBSIDIAN COLOSSUS REX",
				"kind": "colossus",
				"hp": 210,
				"accent": Color(1.0, 0.42, 0.08, 1.0),
				"secondary": Color(1.0, 0.88, 0.25, 1.0),
				"hull": Color(0.14, 0.04, 0.02, 0.98),
				"swing_w": 150.0,
				"swing_s": 1.10,
				"primary_cd": 1.50,
				"special_cd": 3.20,
			}
		48:
			return {
				"name": "ECLIPSE SOVEREIGN",
				"kind": "eclipse",
				"hp": 225,
				"accent": Color(1.0, 0.82, 0.20, 1.0),
				"secondary": Color(0.76, 0.36, 1.0, 1.0),
				"hull": Color(0.08, 0.03, 0.14, 0.98),
				"swing_w": 175.0,
				"swing_s": 1.32,
				"primary_cd": 1.12,
				"special_cd": 3.35,
			}
		49:
			return {
				"name": "APOCALYPSE SERAPH",
				"kind": "seraph",
				"hp": 240,
				"accent": Color(1.0, 0.18, 0.36, 1.0),
				"secondary": Color(1.0, 0.92, 0.56, 1.0),
				"hull": Color(0.16, 0.02, 0.06, 0.98),
				"swing_w": 190.0,
				"swing_s": 1.40,
				"primary_cd": 1.02,
				"special_cd": 3.05,
			}
		_:
			return {
				"name": "TRINITY APEX ARCHON",
				"kind": "trinity",
				"hp": 255,
				"accent": Color(1.0, 0.84, 0.22, 1.0),
				"secondary": Color(1.0, 0.16, 0.44, 1.0),
				"hull": Color(0.10, 0.02, 0.12, 0.98),
				"swing_w": 185.0,
				"swing_s": 1.35,
				"primary_cd": 1.05,
				"special_cd": 3.05,
			}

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
	add_to_group("fusion_boss")

	var main_scene := _get_main()
	if main_scene and "current_level" in main_scene and fusion_stage == 48 and int(main_scene.current_level) != 48:
		fusion_stage = int(main_scene.current_level)

	var cfg := get_stage_config(fusion_stage)
	boss_display_name = "%s [FUSION]" % String(cfg["name"])
	_chassis_kind = String(cfg["kind"])
	max_health = int(cfg["hp"])
	health = max_health
	_accent_color = cfg["accent"]
	_secondary_color = cfg["secondary"]
	_hull_color = cfg["hull"]
	_swing_width = float(cfg["swing_w"])
	_swing_speed = float(cfg["swing_s"])
	spawn_x = 360.0

	area_entered.connect(_on_area_entered)
	_build_fusion_visuals()
	_build_boss_aura_ring()
	_build_boss_hp_overlay()
	_setup_stage_timers(float(cfg["primary_cd"]), float(cfg["special_cd"]))

	if main_scene and main_scene.has_method("show_boss_health_bar"):
		main_scene.show_boss_health_bar(max_health, boss_display_name)

	# Explosive fusion emergence scale-in
	scale = Vector2(0.18, 0.18)
	var tw := create_tween()
	tw.tween_property(self, "scale", Vector2(1.22, 1.22), 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(self, "scale", Vector2.ONE, 0.16).set_ease(Tween.EASE_IN_OUT)

func _exit_tree() -> void:
	_clear_tracked_fx()

func _clear_tracked_fx() -> void:
	for n in _tracked_fx:
		if is_instance_valid(n):
			n.queue_free()
	_tracked_fx.clear()

func _add_poly(parent: Node, pts: PackedVector2Array, col: Color, additive: bool = false, z_ord: int = 0) -> Polygon2D:
	var p := Polygon2D.new()
	p.polygon = pts
	p.color = col
	p.z_index = z_ord
	if additive:
		p.material = _get_add_mat()
	parent.add_child(p)
	return p

func _add_line(parent: Node, pts: PackedVector2Array, col: Color, w: float, closed: bool = true, additive: bool = false, z_ord: int = 0) -> Line2D:
	var l := Line2D.new()
	l.closed = closed
	l.points = pts
	l.default_color = col
	l.width = w
	l.z_index = z_ord
	if additive:
		l.material = _get_add_mat()
	parent.add_child(l)
	return l

func _build_fusion_visuals() -> void:
	_visual_root = Node2D.new()
	_visual_root.name = "FusionVisualRoot"
	add_child(_visual_root)

	var hull_pts := PackedVector2Array()
	var facet_pts := PackedVector2Array()

	match _chassis_kind:
		"chrono":
			hull_pts = PackedVector2Array([
				Vector2(0, -68), Vector2(44, -44), Vector2(96, -24), Vector2(104, 12),
				Vector2(56, 44), Vector2(18, 66), Vector2(-18, 66), Vector2(-56, 44),
				Vector2(-104, 12), Vector2(-96, -24), Vector2(-44, -44)
			])
			facet_pts = PackedVector2Array([
				Vector2(0, -40), Vector2(56, -12), Vector2(38, 32), Vector2(0, 44), Vector2(-38, 32), Vector2(-56, -12)
			])
		"hivemind":
			hull_pts = PackedVector2Array([
				Vector2(0, -64), Vector2(64, -42), Vector2(106, -4), Vector2(88, 38),
				Vector2(34, 62), Vector2(0, 46), Vector2(-34, 62), Vector2(-88, 38),
				Vector2(-106, -4), Vector2(-64, -42)
			])
			facet_pts = PackedVector2Array([
				Vector2(0, -34), Vector2(52, -14), Vector2(44, 24), Vector2(0, 32), Vector2(-44, 24), Vector2(-52, -14)
			])
		"vortex":
			hull_pts = PackedVector2Array([
				Vector2(0, -76), Vector2(30, -28), Vector2(104, -36), Vector2(62, 12),
				Vector2(88, 52), Vector2(24, 40), Vector2(0, 74), Vector2(-24, 40),
				Vector2(-88, 52), Vector2(-62, 12), Vector2(-104, -36), Vector2(-30, -28)
			])
			facet_pts = PackedVector2Array([
				Vector2(0, -42), Vector2(22, -10), Vector2(46, 0), Vector2(22, 14),
				Vector2(0, 40), Vector2(-22, 14), Vector2(-46, 0), Vector2(-22, -10)
			])
		"hydra":
			hull_pts = PackedVector2Array([
				Vector2(-68, -56), Vector2(-26, -34), Vector2(0, -68), Vector2(26, -34), Vector2(68, -56),
				Vector2(106, -6), Vector2(80, 46), Vector2(24, 64), Vector2(-24, 64), Vector2(-80, 46), Vector2(-106, -6)
			])
			facet_pts = PackedVector2Array([
				Vector2(-36, -24), Vector2(0, -38), Vector2(36, -24), Vector2(46, 22), Vector2(0, 42), Vector2(-46, 22)
			])
		"colossus":
			hull_pts = PackedVector2Array([
				Vector2(-48, -68), Vector2(48, -68), Vector2(108, -22), Vector2(108, 22),
				Vector2(56, 62), Vector2(18, 48), Vector2(0, 70), Vector2(-18, 48),
				Vector2(-56, 62), Vector2(-108, 22), Vector2(-108, -22)
			])
			facet_pts = PackedVector2Array([
				Vector2(-30, -40), Vector2(30, -40), Vector2(62, 0), Vector2(30, 38), Vector2(-30, 38), Vector2(-62, 0)
			])
		"eclipse":
			hull_pts = PackedVector2Array([
				Vector2(-92, -52), Vector2(-38, -18), Vector2(0, -64), Vector2(38, -18), Vector2(92, -52),
				Vector2(108, 8), Vector2(64, 54), Vector2(0, 68), Vector2(-64, 54), Vector2(-108, 8)
			])
			facet_pts = PackedVector2Array([
				Vector2(0, -42), Vector2(44, -8), Vector2(34, 34), Vector2(0, 48), Vector2(-34, 34), Vector2(-44, -8)
			])
		"trinity":
			hull_pts = PackedVector2Array([
				Vector2(0, -82), Vector2(40, -34), Vector2(118, -32), Vector2(86, 16),
				Vector2(106, 56), Vector2(36, 46), Vector2(0, 80), Vector2(-36, 46),
				Vector2(-106, 56), Vector2(-86, 16), Vector2(-118, -32), Vector2(-40, -34)
			])
			facet_pts = PackedVector2Array([
				Vector2(0, -52), Vector2(52, 22), Vector2(-52, 22)
			])
		_:
			# seraph
			hull_pts = PackedVector2Array([
				Vector2(0, -76), Vector2(32, -36), Vector2(114, -44), Vector2(74, 4),
				Vector2(98, 44), Vector2(34, 38), Vector2(0, 74), Vector2(-34, 38),
				Vector2(-98, 44), Vector2(-74, 4), Vector2(-114, -44), Vector2(-32, -36)
			])
			facet_pts = PackedVector2Array([
				Vector2(0, -46), Vector2(34, -8), Vector2(46, 18), Vector2(0, 46), Vector2(-46, 18), Vector2(-34, -8)
			])

	_add_poly(_visual_root, hull_pts, _hull_color, false, 0)
	_add_poly(_visual_root, facet_pts, Color(_accent_color.r * 0.34, _accent_color.g * 0.28, _accent_color.b * 0.34, 0.88), false, 1)
	_glow_node = _add_line(_visual_root, hull_pts, Color(_accent_color.r, _accent_color.g, _accent_color.b, 0.45), 14.0, true, true, -1)
	_outline_node = _add_line(_visual_root, hull_pts, _accent_color, 3.2, true, false, 2)

	# Counter-rotating inner turbine blade ring
	_turbine_ring = Node2D.new()
	_turbine_ring.name = "FusionTurbine"
	_visual_root.add_child(_turbine_ring)
	var t_pts := PackedVector2Array()
	for i in range(16):
		var a := TAU * float(i) / 16.0
		var r := 52.0 if (i % 2 == 0) else 38.0
		t_pts.append(Vector2(cos(a), sin(a)) * r)
	_add_line(_turbine_ring, t_pts, Color(_secondary_color.r, _secondary_color.g, _secondary_color.b, 0.90), 2.6, true, true, 3)

	# Glowing Central Fused Reactor Eye
	var eye_pts := PackedVector2Array()
	for i in range(10):
		var a := TAU * float(i) / 10.0
		var r := 28.0 if (i % 2 == 0) else 15.0
		eye_pts.append(Vector2(cos(a), sin(a)) * r)
	_core_eye = _add_poly(_visual_root, eye_pts, Color(1.0, 0.95, 0.72, 0.98) if _chassis_kind == "seraph" else _secondary_color, true, 4)

	# Stage-specific dynamic sub-structures (Hydra Heads, Eclipse Moons, Seraph Wings, Chrono/Vortex Blades)
	match _chassis_kind:
		"hydra":
			for hx in [-72.0, 0.0, 72.0]:
				var head := Node2D.new()
				head.position = Vector2(hx, -28.0 if absf(hx) > 10.0 else -50.0)
				head.set_meta("base_y", head.position.y)
				head.set_meta("phase", hx * 0.04)
				var hpts := PackedVector2Array([Vector2(0, -18), Vector2(15, 0), Vector2(10, 18), Vector2(-10, 18), Vector2(-15, 0)])
				_add_poly(head, hpts, Color(0.05, 0.22, 0.14, 0.96), false, 3)
				_add_line(head, hpts, _accent_color, 2.4, true, false, 4)
				_add_poly(head, PackedVector2Array([Vector2(0, -8), Vector2(6, 2), Vector2(0, 10), Vector2(-6, 2)]), _secondary_color, true, 5)
				_visual_root.add_child(head)
				_satellites.append(head)
		"eclipse":
			for side in [-1.0, 1.0]:
				var moon := Node2D.new()
				moon.position = Vector2(side * 102.0, 0.0)
				moon.set_meta("side", side)
				var mpts := PackedVector2Array()
				for k in range(10):
					var a := TAU * float(k) / 10.0
					mpts.append(Vector2(cos(a), sin(a)) * 16.0)
				_add_poly(moon, mpts, Color(0.14, 0.04, 0.22, 0.96), false, 4)
				_add_line(moon, mpts, _secondary_color if side > 0 else _accent_color, 2.5, true, true, 5)
				_visual_root.add_child(moon)
				_satellites.append(moon)
			_build_lightning_arcs(4)
		"trinity":
			var triad_cols := [Color(0.22, 0.96, 1.0), Color(1.0, 0.20, 0.44), Color(1.0, 0.86, 0.24)]
			for ti in range(3):
				var t_ang := -PI * 0.5 + TAU * float(ti) / 3.0
				var sub := Node2D.new()
				sub.position = Vector2(cos(t_ang), sin(t_ang)) * 102.0
				sub.set_meta("tri_idx", ti)
				var spts := PackedVector2Array()
				for k in range(6):
					var a := TAU * float(k) / 6.0
					var r := 20.0 if (k % 2 == 0) else 10.0
					spts.append(Vector2(cos(a), sin(a)) * r)
				_add_poly(sub, spts, Color(0.16, 0.04, 0.14, 0.96), false, 4)
				_add_line(sub, spts, triad_cols[ti], 2.6, true, true, 5)
				_visual_root.add_child(sub)
				_satellites.append(sub)
			_build_lightning_arcs(6)
		"seraph":
			for side in [-1.0, 1.0]:
				for tier in range(3):
					var wing := Node2D.new()
					wing.position = Vector2(side * 42.0, -24.0 + float(tier) * 24.0)
					wing.set_meta("side", side)
					wing.set_meta("tier", tier)
					var wlen := 88.0 - float(tier) * 14.0
					var wpts := PackedVector2Array([
						Vector2.ZERO,
						Vector2(side * wlen, -18.0 + float(tier) * 8.0),
						Vector2(side * (wlen * 0.72), 14.0),
					])
					_add_poly(wing, wpts, Color(0.32, 0.04, 0.10, 0.86), false, -1)
					_add_line(wing, wpts, _secondary_color if (tier % 2 == 0) else _accent_color, 2.4, true, true, 0)
					_visual_root.add_child(wing)
					_wings.append(wing)
			_build_lightning_arcs(6)
		"hivemind":
			for pad in [Vector2(-78, 12), Vector2(78, 12), Vector2(-50, -34), Vector2(50, -34)]:
				var bay := Node2D.new()
				bay.position = pad
				var bpts := PackedVector2Array([Vector2(0, -11), Vector2(11, 0), Vector2(0, 11), Vector2(-11, 0)])
				_add_poly(bay, bpts, _secondary_color, true, 4)
				_visual_root.add_child(bay)
				_satellites.append(bay)
		"vortex":
			_build_lightning_arcs(4)
			for side in [-1.0, 1.0]:
				var blade := Node2D.new()
				blade.position = Vector2(side * 86.0, -8.0)
				blade.set_meta("side", side)
				var b_pts := PackedVector2Array([Vector2(0, -24), Vector2(side * 22, 0), Vector2(0, 24), Vector2(-side * 8, 0)])
				_add_poly(blade, b_pts, Color(0.04, 0.16, 0.26, 0.94), false, 3)
				_add_line(blade, b_pts, _accent_color, 2.4, true, true, 4)
				_visual_root.add_child(blade)
				_satellites.append(blade)
		"chrono":
			var dial := Node2D.new()
			dial.name = "ChronoDialHands"
			_add_line(dial, PackedVector2Array([Vector2.ZERO, Vector2(0, -56)]), _accent_color, 3.5, false, true, 5)
			_add_line(dial, PackedVector2Array([Vector2.ZERO, Vector2(44, 0)]), _secondary_color, 2.6, false, true, 5)
			_visual_root.add_child(dial)
			_satellites.append(dial)
		_:
			for side in [-1.0, 1.0]:
				var pod := Node2D.new()
				pod.position = Vector2(side * 82.0, 4.0)
				pod.set_meta("side", side)
				var ppts := PackedVector2Array([Vector2(-12, -22), Vector2(12, -22), Vector2(16, 22), Vector2(-16, 22)])
				_add_poly(pod, ppts, Color(0.24, 0.06, 0.03, 0.96), false, 3)
				_add_line(pod, ppts, _accent_color, 2.4, true, true, 4)
				_visual_root.add_child(pod)
				_satellites.append(pod)

func _build_lightning_arcs(count: int) -> void:
	for i in range(count):
		var arc := Line2D.new()
		arc.width = 2.2
		arc.material = _get_add_mat()
		arc.default_color = _secondary_color
		arc.z_index = 5
		_visual_root.add_child(arc)
		_lightning_arcs.append(arc)

func _build_boss_aura_ring() -> void:
	_boss_aura_ring = Line2D.new()
	_boss_aura_ring.name = "BossAuraRing"
	_boss_aura_ring.closed = true
	_boss_aura_ring.z_index = -2
	_boss_aura_ring.width = 2.6
	_boss_aura_ring.material = _get_add_mat()
	_boss_aura_ring.default_color = Color(1.0, 0.72, 0.30, 0.50) if _chassis_kind == "seraph" else Color(_accent_color.r, _accent_color.g, _accent_color.b, 0.60)
	var pts := PackedVector2Array()
	var outer_r := 102.0 if _chassis_kind == "seraph" else 112.0
	var inner_r := 82.0 if _chassis_kind == "seraph" else 90.0
	for i in range(18):
		var ang := TAU * float(i) / 18.0
		var r := outer_r if (i % 2 == 0) else inner_r
		pts.append(Vector2(cos(ang), sin(ang)) * r)
	_boss_aura_ring.points = pts
	_visual_root.add_child(_boss_aura_ring)

func _build_boss_hp_overlay() -> void:
	_boss_hp_root = Node2D.new()
	_boss_hp_root.name = "BossHPOverlay"
	_boss_hp_root.z_index = 8
	_boss_hp_root.position = Vector2(0.0, -134.0)
	var w := 130.0
	var hw := w * 0.5
	var hh := 4.5

	var bg := Polygon2D.new()
	bg.color = Color(0.02, 0.03, 0.08, 0.88)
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
	if _boss_hp_outline and is_instance_valid(_boss_hp_outline):
		_boss_hp_outline.default_color = Color(0.0, 0.94, 1.0, 1.0) if is_boss_shielded else _accent_color

func _setup_stage_timers(primary_cd: float, special_cd: float) -> void:
	var t_pri := Timer.new()
	t_pri.wait_time = primary_cd
	t_pri.autostart = true
	t_pri.timeout.connect(_fire_primary_attack)
	add_child(t_pri)

	var t_spec := Timer.new()
	t_spec.wait_time = special_cd
	t_spec.autostart = true
	t_spec.timeout.connect(_fire_special_attack)
	add_child(t_spec)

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

	if _turbine_ring:
		_turbine_ring.rotation -= (2.4 if is_in_group("enraged") else 1.4) * delta
	if _boss_aura_ring:
		_boss_aura_ring.rotation += (2.1 if is_in_group("enraged") else 1.1) * delta
	if _core_eye:
		var ep := 1.0 + sin(time_elapsed * (9.5 if is_in_group("enraged") else 5.5)) * 0.22
		_core_eye.scale = Vector2(ep, ep)
		_core_eye.rotation += delta * 2.2

	# Stage-unique orbital animations
	if _chassis_kind == "hydra":
		for head in _satellites:
			if is_instance_valid(head):
				var by := float(head.get_meta("base_y"))
				var ph := float(head.get_meta("phase"))
				head.position.y = by + sin(time_elapsed * 4.5 + ph) * 10.0
				head.rotation = sin(time_elapsed * 3.0 + ph) * 0.16
	elif _chassis_kind == "eclipse":
		for i in range(_satellites.size()):
			var moon := _satellites[i]
			if is_instance_valid(moon):
				var ang := time_elapsed * 2.0 + float(i) * PI
				moon.position = Vector2(cos(ang) * 116.0, sin(ang) * 58.0)
				moon.rotation += delta * 3.2
	elif _chassis_kind == "trinity":
		for i in range(_satellites.size()):
			var sub := _satellites[i]
			if is_instance_valid(sub):
				var ang := time_elapsed * 1.85 + TAU * float(i) / 3.0
				sub.position = Vector2(cos(ang) * 114.0, sin(ang) * 70.0)
				sub.rotation -= delta * 3.8
	elif _chassis_kind == "seraph":
		for w in _wings:
			if is_instance_valid(w):
				var side := float(w.get_meta("side"))
				var tier := int(w.get_meta("tier"))
				w.rotation = side * sin(time_elapsed * 3.8 + float(tier) * 0.6) * 0.16
	elif _chassis_kind == "chrono":
		for s in _satellites:
			if is_instance_valid(s):
				s.rotation += delta * 3.4
	elif _chassis_kind == "colossus":
		for s in _satellites:
			if is_instance_valid(s):
				var side := float(s.get_meta("side", 1.0))
				s.position.x = side * (82.0 + sin(time_elapsed * 3.2) * 14.0)
	else:
		for s in _satellites:
			if is_instance_valid(s):
				s.rotation += delta * 2.8

	if not _lightning_arcs.is_empty():
		_lightning_timer -= delta
		if _lightning_timer <= 0.0:
			_lightning_timer = 0.06
			_update_lightning_arcs()

	# Smooth aggressive weaving across the portrait arena
	boss_hover_timer += delta
	var rage_mult := 1.25 if is_in_group("enraged") else 1.0
	position.y = boss_target_y + sin(boss_hover_timer * 1.8 * rage_mult) * 16.0
	position.x = clampf(spawn_x + sin(boss_hover_timer * _swing_speed * rage_mult) * _swing_width, 118.0, 602.0)

func _update_lightning_arcs() -> void:
	for i in range(_lightning_arcs.size()):
		var arc := _lightning_arcs[i]
		if not is_instance_valid(arc):
			continue
		var a := TAU * float(i) / float(_lightning_arcs.size()) + time_elapsed * 1.6
		var pts := PackedVector2Array([Vector2.ZERO])
		for seg in range(1, 5):
			var dist := float(seg) * 20.0
			pts.append(Vector2(cos(a), sin(a)) * dist + Vector2(randf_range(-10.0, 10.0), randf_range(-10.0, 10.0)))
		arc.points = pts
		arc.default_color = Color(1.0, 0.92, 0.35, 0.95) if is_in_group("enraged") else _secondary_color

func _can_attack() -> bool:
	if _dead or not is_inside_tree() or get_tree().paused:
		return false
	var m := _get_main()
	if m and (bool(m.get("_is_stage_clearing")) or bool(m.get("_is_stage_losing"))):
		return false
	return true

func _spawn_bullet(pos: Vector2, vel: Vector2, col: Color, homing: bool = false, base_speed: float = 420.0, mode_name: String = "normal", mode_params: Dictionary = {}) -> void:
	var parent := get_parent()
	if not bullet_scene or not parent:
		return
	var b := bullet_scene.instantiate()
	b.global_position = pos
	if homing:
		b.is_homing = true
		b.speed = base_speed
	else:
		b.velocity = vel
	if b.has_method("set_bullet_color"):
		b.set_bullet_color(col)
	if mode_name != "normal" and b.has_method("configure_mode"):
		b.configure_mode(mode_name, mode_params)
	parent.add_child(b)

func _spawn_beam(lane_x: float, warn_t: float = 1.05, active_t: float = 0.85, scale_x: float = 1.0, beam_col: Color = Color(1.0, 0.14, 0.45, 1.0), beam_rot: float = 0.0, sweep: float = 0.0, follow_target: Node2D = null, follow_offset: Vector2 = Vector2.ZERO) -> void:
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
		b.position = Vector2(clampf(lane_x, 55.0, 665.0), global_position.y + 32.0)
	b.rotation = beam_rot
	b.warning_time = warn_t
	b.active_time = active_t
	b.scale.x = scale_x
	if "beam_color" in b:
		b.beam_color = beam_col
	if "sweep_rate" in b:
		b.sweep_rate = sweep
	parent.add_child(b)
	_tracked_fx.append(b)

func _spawn_safe_floor_marker(lane_x: float, duration: float) -> void:
	var m := _get_main()
	var v = m.get("vfx_manager") if m else null
	if v and v.has_method("spawn_floating_text"):
		v.spawn_floating_text(Vector2(lane_x, 975.0), "SAFE", Color(0.15, 0.98, 0.92, 0.92), 0.85)
	var parent := get_parent()
	if not parent:
		return
	var bracket := Line2D.new()
	bracket.add_to_group("enemy_bullets")
	bracket.points = PackedVector2Array([Vector2(-26, -8), Vector2(-26, 8), Vector2(26, 8), Vector2(26, -8)])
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

func _fire_primary_attack() -> void:
	if not _can_attack():
		return
	_alt_step += 1
	match _chassis_kind:
		"chrono":
			# 40: Wall-Bouncing Chrono Sawblades + Alternating Sine-Wave Needles
			for sx in [-250.0, -125.0, 125.0, 250.0]:
				_spawn_bullet(global_position + Vector2(0, 32), Vector2(sx, 385.0), _accent_color if absf(sx) > 180.0 else _secondary_color, false, 400.0, "ricochet", {"bounces_left": 2})
			_spawn_bullet(global_position + Vector2(0, 34), Vector2(0.0, 410.0), _secondary_color, false, 410.0, "sine_wave", {"wave_amp": 70.0, "wave_freq": 8.5, "wave_phase": float(_alt_step) * 1.2})
		"hivemind":
			# 42: Cluster-Splitting Bio-Pods (burst into 4 shards mid-screen!) + Violet Helix Spore
			for ox in [-105.0, 0.0, 105.0]:
				_spawn_bullet(global_position + Vector2(ox, 28), Vector2(ox * 0.72, 325.0), _accent_color if absf(ox) > 10.0 else _secondary_color, false, 360.0, "cluster_split", {"split_time": 0.44, "split_count": 4})
		"vortex":
			# 44: Twin Boomerang Energy Scythes + Electric Sine-Wave Cyclone
			for side in [-1.0, 1.0]:
				_spawn_bullet(global_position + Vector2(side * 72.0, 18.0), Vector2(side * 255.0, 195.0), _accent_color, false, 420.0, "boomerang", {"return_accel": 475.0})
			for sx in [-85.0, 85.0]:
				_spawn_bullet(global_position + Vector2(0, 28), Vector2(sx, 425.0), _secondary_color, false, 425.0, "sine_wave", {"wave_amp": 66.0, "wave_freq": 9.5, "wave_phase": 0.0 if sx < 0 else PI})
		"hydra":
			# 46: Tri-Head Hydra Interlocking Sine-Wave Venom Streams
			for hi in range(_satellites.size()):
				var head := _satellites[hi]
				if is_instance_valid(head):
					var origin := head.global_position + Vector2(0, 18)
					var vx := float(hi - 1) * 58.0
					_spawn_bullet(origin, Vector2(vx, 425.0), _accent_color if hi != 1 else _secondary_color, false, 425.0, "sine_wave", {"wave_amp": 54.0, "wave_freq": 9.0, "wave_phase": float(hi) * 2.1})
					_spawn_bullet(origin, Vector2(vx * 0.6, 365.0), _secondary_color, false, 365.0, "normal")
		"colossus":
			# 47: Forge Shield Curtain + Accelerating Molten Magma Spears
			var safe_lane := (_alt_step % 4)
			var xs := [95.0, 215.0, 335.0, 455.0, 575.0, 640.0]
			for i in range(xs.size()):
				if i == safe_lane or i == safe_lane + 1:
					continue
				_spawn_bullet(Vector2(xs[i], global_position.y + 42.0), Vector2(0.0, 440.0), _accent_color, false, 440.0, "accelerating" if (i % 2 == 0) else "normal", {"accel_delay": 0.30, "max_accel_mult": 2.3})
		"eclipse":
			# 48: Twin Orbiting Moon Scythe Boomerangs + Orbit-Release Eclipse Halo
			var m := _get_main()
			var p = m.get_node_or_null("Player") if m else null
			var px: float = p.global_position.x if p else 360.0
			var py: float = p.global_position.y if p else 1000.0
			for i in range(_satellites.size()):
				var moon := _satellites[i]
				if is_instance_valid(moon):
					var dir := (Vector2(px, py) - moon.global_position).normalized()
					if dir.y < 0.3:
						dir = Vector2(dir.x * 0.4, 0.9).normalized()
					var base_a := dir.angle()
					var col_m := _secondary_color if i == 1 else _accent_color
					_spawn_bullet(moon.global_position, Vector2(cos(base_a), sin(base_a)) * 455.0, col_m, false, 455.0, "sine_wave", {"wave_amp": 56.0, "wave_freq": 8.5, "wave_phase": float(i) * PI})
					_spawn_bullet(moon.global_position, Vector2((-1.0 if i == 0 else 1.0) * 235.0, 210.0), col_m, false, 430.0, "boomerang", {"return_accel": 470.0})
		"trinity":
			# 50 Triad Boss: 3 Orbiting Subset Pods firing Ricochet Saws + Boomerang Scythes + Cluster Bombs simultaneously!
			var modes := ["ricochet", "boomerang", "cluster_split"]
			var cols := [Color(0.22, 0.96, 1.0), Color(1.0, 0.20, 0.44), Color(1.0, 0.86, 0.24)]
			for i in range(_satellites.size()):
				var sub := _satellites[i]
				if is_instance_valid(sub):
					var mode_s: String = modes[i % 3]
					var col_s: Color = cols[i % 3]
					if mode_s == "ricochet":
						for sx in [-220.0, 220.0]:
							_spawn_bullet(sub.global_position, Vector2(sx, 390.0), col_s, false, 390.0, "ricochet", {"bounces_left": 2})
					elif mode_s == "boomerang":
						_spawn_bullet(sub.global_position, Vector2(-240.0 if sub.position.x < 0 else 240.0, 200.0), col_s, false, 430.0, "boomerang", {"return_accel": 480.0})
					else:
						_spawn_bullet(sub.global_position, Vector2(0.0, 325.0), col_s, false, 350.0, "cluster_split", {"split_time": 0.44, "split_count": 3})
		_:
			# 49: Seraph Wing-Feather Boomerang Sweeps + 10-Way Gold/Crimson Sine Spiral
			_spiral_angle += 0.44
			for i in range(10):
				var ang := _spiral_angle + TAU * float(i) / 10.0
				_spawn_bullet(global_position + Vector2(cos(ang), sin(ang)) * 30.0, Vector2(cos(ang), sin(ang)) * 425.0, _secondary_color if i % 2 == 0 else _accent_color, false, 425.0, "sine_wave" if (i % 2 == 0) else "normal", {"wave_amp": 52.0, "wave_freq": 8.0})
			for side in [-1.0, 1.0]:
				_spawn_bullet(global_position + Vector2(side * 96.0, 14.0), Vector2(side * 240.0, 215.0), _secondary_color, false, 460.0, "boomerang", {"return_accel": 485.0})

func _fire_special_attack() -> void:
	if not _can_attack():
		return
	var parent := get_parent()
	match _chassis_kind:
		"chrono":
			# 40: Cyclic Chrono Aegis Deflect Corona + Sweeping Angled Gold-Cyan X-Beams
			_activate_shield(1.35)
			var sw := 0.14 if (_alt_step % 2 == 0) else -0.14
			_spawn_beam(position.x - 85.0, 1.05, 0.80, 0.85, _secondary_color, -0.25, sw, self, Vector2(-85.0, 32.0))
			_spawn_beam(position.x + 85.0, 1.05, 0.80, 0.85, _accent_color, 0.25, -sw, self, Vector2(85.0, 32.0))
		"hivemind":
			# 42: Swarm Drones + Violet Sweeping Lance Beam
			var sw42 := 0.20 if (_alt_step % 2 == 0) else -0.20
			_spawn_beam(position.x, 1.05, 0.85, 1.0, _accent_color, 0.0, sw42, self, Vector2(0.0, 32.0))
			if enemy_scene and parent:
				for ox in [-125.0, 125.0]:
					var drone = enemy_scene.instantiate()
					drone.enemy_type = 8 if (_alt_step % 2 == 0) else 6
					drone.position = global_position + Vector2(ox, 36.0)
					drone.speed = 210.0
					parent.add_child(drone)
		"vortex":
			# 44: Orbit-Release Hurricane Ring + Twin Electric Cyan Razor Beams
			_spawn_beam(position.x - 135.0, 0.95, 0.80, 0.78, _accent_color, -0.18, 0.10, self, Vector2(-135.0, 32.0))
			_spawn_beam(position.x + 135.0, 0.95, 0.80, 0.78, _accent_color, 0.18, -0.10, self, Vector2(135.0, 32.0))
			for i in range(8):
				var ang := TAU * float(i) / 8.0
				_spawn_bullet(global_position, Vector2.DOWN * 380.0, _accent_color if i % 2 == 0 else _secondary_color, false, 380.0, "orbit_release", {"orbit_center": global_position, "orbit_anchor": self, "orbit_offset": Vector2.ZERO, "orbit_radius": 96.0, "orbit_angle": ang, "orbit_time": 0.46})
		"hydra":
			# 46: 3-Head Emerald Laser Trident + Acid Cluster Bombs
			_spawn_beam(position.x, 1.05, 0.82, 0.9, _accent_color, 0.0, 0.0, self, Vector2(0.0, 32.0))
			_spawn_beam(position.x - 95.0, 1.05, 0.82, 0.75, _secondary_color, -0.30, 0.0, self, Vector2(-95.0, 32.0))
			_spawn_beam(position.x + 95.0, 1.05, 0.82, 0.75, _secondary_color, 0.30, 0.0, self, Vector2(95.0, 32.0))
			for mx in [-140.0, 140.0]:
				_spawn_bullet(global_position + Vector2(mx, 36.0), Vector2(mx * 0.45, 315.0), _accent_color, false, 320.0, "cluster_split", {"split_time": 0.48, "split_count": 3})
		"colossus":
			# 47: Forge Shield Curtain + Wall-Bouncing Magma Saw Wheel Volley
			var lanes := [145.0, 360.0, 575.0] if (_alt_step % 2 == 0) else [245.0, 475.0]
			for lx in lanes:
				_spawn_beam(lx, 1.12, 0.82, 0.95, _accent_color, 0.0, 0.0)
			for k in range(6):
				var vx := float(k - 2.5) * 115.0
				_spawn_bullet(global_position + Vector2(0, 24), Vector2(vx, 370.0), _secondary_color, false, 370.0, "ricochet", {"bounces_left": 2})
		"eclipse":
			# 48: Lunar Corona Shield + Sweeping Gold & Violet X-Beam Gates + Eclipse Orbit Ring
			_activate_shield(1.35)
			var sw48 := 0.12 if (_alt_step % 2 == 0) else -0.12
			_spawn_beam(position.x - 105.0, 1.05, 0.82, 0.85, _accent_color, -0.22, sw48, self, Vector2(-105.0, 32.0))
			_spawn_beam(position.x + 105.0, 1.05, 0.82, 0.85, _secondary_color, 0.22, -sw48, self, Vector2(105.0, 32.0))
			for i in range(6):
				var ang := TAU * float(i) / 6.0
				_spawn_bullet(global_position, Vector2.DOWN * 370.0, _secondary_color if i % 2 == 0 else _accent_color, false, 370.0, "orbit_release", {"orbit_center": global_position, "orbit_anchor": self, "orbit_offset": Vector2.ZERO, "orbit_radius": 92.0, "orbit_angle": ang, "orbit_time": 0.44})
		"trinity":
			# 50 Triad Boss: Center Gold Beam + Twin Sweeping Crimson/Cyan X-Beams + Triad Storm Halo
			_spawn_beam(position.x, 1.02, 0.82, 0.95, Color(1.0, 0.86, 0.24), 0.0, 0.0, self, Vector2(0.0, 32.0))
			_spawn_beam(position.x - 115.0, 1.02, 0.82, 0.80, Color(0.22, 0.96, 1.0), -0.26, 0.14, self, Vector2(-115.0, 32.0))
			_spawn_beam(position.x + 115.0, 1.02, 0.82, 0.80, Color(1.0, 0.20, 0.44), 0.26, -0.14, self, Vector2(115.0, 32.0))
			for i in range(9):
				var ang := TAU * float(i) / 9.0
				_spawn_bullet(global_position, Vector2.DOWN * 390.0, Color(1.0, 0.86, 0.24) if i % 3 == 0 else Color(1.0, 0.20, 0.44), false, 390.0, "orbit_release", {"orbit_center": global_position, "orbit_anchor": self, "orbit_offset": Vector2.ZERO, "orbit_radius": 98.0, "orbit_angle": ang, "orbit_time": 0.46})
		_:
			# 49: Seraph SAFE Floor-Marked Judgment Sweeps + Sweeping Wing X-Lances + Enraged Escort
			var lanes := [100.0, 230.0, 360.0, 490.0, 620.0]
			var even_beams := (_alt_step % 2 == 0)
			var b_idx := [0, 2, 4] if even_beams else [1, 3]
			var s_idx := [1, 3] if even_beams else [0, 2, 4]
			for si in s_idx:
				_spawn_safe_floor_marker(lanes[si], 1.15)
			for bi in b_idx:
				_spawn_beam(lanes[bi], 1.15, 0.85, 0.92, _secondary_color if bi == 2 else _accent_color)
			if _alt_step % 2 == 1:
				_spawn_beam(position.x - 115.0, 1.05, 0.80, 0.72, _secondary_color, -0.22, 0.12, self, Vector2(-115.0, 32.0))
				_spawn_beam(position.x + 115.0, 1.05, 0.80, 0.72, _secondary_color, 0.22, -0.12, self, Vector2(115.0, 32.0))
			if enemy_scene and parent and is_in_group("enraged"):
				var drone = enemy_scene.instantiate()
				drone.enemy_type = 8
				drone.position = global_position + Vector2(0, 45.0)
				drone.speed = 230.0
				parent.add_child(drone)

func _activate_shield(duration: float) -> void:
	is_boss_shielded = true
	_shield_cycle_seq += 1
	var my_seq := _shield_cycle_seq
	if _outline_node:
		_outline_node.default_color = Color(0.0, 0.94, 1.0, 1.0)
		_outline_node.width = 5.0
	var m := _get_main()
	var v = m.get("vfx_manager") if m else null
	if v:
		v.spawn_expanding_ring(global_position, Color(0.0, 0.94, 1.0, 0.9), 30.0, 5.2, 0.30, 3.0)
	_refresh_boss_hp_overlay()
	get_tree().create_timer(duration).timeout.connect(func():
		if is_instance_valid(self) and not _dead and my_seq == _shield_cycle_seq:
			is_boss_shielded = false
			if _outline_node:
				_outline_node.default_color = _accent_color
				_outline_node.width = 3.2
			_refresh_boss_hp_overlay()
	)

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
		if is_boss_shielded:
			area.call_deferred("queue_free")
			modulate = Color(0.0, 3.0, 3.0, 1.0)
			damage_flash_timer = 0.08
			if v:
				v.spawn_hit_sparks(area.global_position, Color(0.0, 0.95, 1.0, 1.0), 5)
			return
		if v:
			v.spawn_hit_sparks(area.global_position, _accent_color, 5)
		area.call_deferred("queue_free")
		take_damage(1)
	elif area.is_in_group("player"):
		if area.has_method("take_damage"):
			area.take_damage()

func take_damage(amount: int = 1) -> void:
	if health <= 0 or _dead:
		return
	health = maxi(0, health - maxi(1, amount))
	modulate = Color(2.4, 2.4, 2.4, 1.0)
	damage_flash_timer = 0.08
	_punch_scale = 1.10

	var m := _get_main()
	var v = m.get("vfx_manager") if m else null
	_refresh_boss_hp_overlay()
	if m and m.has_method("update_boss_health"):
		m.update_boss_health(health, max_health)

	if health <= max_health / 2 and not is_in_group("enraged") and health > 0:
		add_to_group("enraged")
		_accent_color = _accent_color.lerp(Color(1.0, 0.16, 0.25, 1.0), 0.55)
		if _outline_node:
			_outline_node.default_color = _accent_color
		if _boss_aura_ring:
			_boss_aura_ring.default_color = Color(1.0, 0.88, 0.25, 0.90)
			_boss_aura_ring.width = 3.6
		for c in get_children():
			if c is Timer:
				c.wait_time *= 0.72
		if v:
			v.spawn_floating_text(global_position + Vector2(0, 72), "FUSION OVERDRIVE!", Color(1.0, 0.86, 0.25), 1.25)
			v.spawn_shockwave(global_position, 0.044, 1.05)
			v.spawn_expanding_ring(global_position, Color(1.0, 0.85, 0.22, 0.92), 26.0, 5.5, 0.38, 3.8)
			v.hit_stop(0.055, 0.12)

	if health <= 0:
		_trigger_fusion_defeat()

func _trigger_fusion_defeat() -> void:
	if _dead:
		return
	_dead = true
	set_deferred("monitoring", false)
	set_deferred("monitorable", false)
	_clear_tracked_fx()
	if _boss_hp_root:
		_boss_hp_root.visible = false

	var m := _get_main()
	var v = m.get("vfx_manager") if m else null
	var parent := get_parent()

	if m and m.has_method("add_score"):
		m.add_score(900)

	SoundManager.play("explosion")
	if explosion_scene and parent:
		var blast := explosion_scene.instantiate()
		blast.global_position = global_position
		blast.scale = Vector2(3.6, 3.6)
		blast.ring_color = _accent_color
		parent.call_deferred("add_child", blast)

	if v:
		v.add_trauma(0.95)
		v.hit_stop(0.12, 0.08)
		v.spawn_shockwave(global_position, 0.058, 1.2)
		v.spawn_expanding_ring(global_position, _accent_color, 26.0, 8.8, 0.60, 4.8)
		v.spawn_floating_text(global_position, "%s DESTROYED!" % String(get_stage_config(fusion_stage)["name"]), Color(1.0, 0.90, 0.32), 1.35)

	if m and m.has_method("_spawn_boss_death_fireworks"):
		m._spawn_boss_death_fireworks(global_position, _accent_color, true)
	if m and m.has_method("on_boss_defeated"):
		m.on_boss_defeated(self)

	call_deferred("queue_free")
