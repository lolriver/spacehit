extends Area2D

@export var speed: float = 200.0
@export var enemy_type: int = 0 # 0: Normal, 1: Fast, 2: Heavy, 3: Kamikaze, 4: Fighter, 5: Boss, 6: Stealth, 7: Mine, 8: Drone, 9: Lancer, 10: Aegis Sentinel, 11: Plasma Weaver, 12: Rift Reaper
@export var explosion_scene: PackedScene = preload("res://explosion.tscn")
@export var bullet_scene: PackedScene = preload("res://enemy_bullet.tscn")

var health: int = 1
var max_health: int = 1
var velocity: Vector2 = Vector2.ZERO

# Boss profiles configurations
@export var boss_part: int = 1 # 1: Outer Armored Shell, 2: Exposed Inner Core (emerges from inside)
@export var has_inner_core: bool = false
@export var is_twin_boss: bool = false
@export var is_triple_boss: bool = false
var _triple_fusion_armed: bool = false
var _fusion_group: Array[Area2D] = []
var boss_profile: int = 0 # 1: Vanguard (Stg 5), 2: Goliath (Stg 10), 3: Carrier (Stg 15), 4: Dreadnought (Stg 20)
var is_boss_shielded: bool = false
var boss_target_y: float = 290.0
var is_boss_arrived: bool = false
var boss_hover_timer: float = 0.0
var damage_flash_timer: float = 0.0
var _emerge_invun_timer: float = 0.0
var _dead: bool = false
var _is_fusing: bool = false
var _fusion_partner: Area2D = null
var _fusion_arc: Line2D = null

# Static caches to prevent runtime disk I/O hitches during boss fights
static var _cached_enemy_scene: PackedScene = null
static var _cached_beam_scene: PackedScene = null
static var _cached_pickup_scene: PackedScene = null
static var _cached_fusion_scene: PackedScene = null

static func _get_enemy_scene() -> PackedScene:
	if not _cached_enemy_scene:
		_cached_enemy_scene = load("res://enemy.tscn")
	return _cached_enemy_scene

static func _get_beam_scene() -> PackedScene:
	if not _cached_beam_scene:
		_cached_beam_scene = load("res://boss_beam.tscn")
	return _cached_beam_scene

static func _get_pickup_scene() -> PackedScene:
	if not _cached_pickup_scene:
		_cached_pickup_scene = load("res://pickup.tscn")
	return _cached_pickup_scene

static func _get_fusion_scene() -> PackedScene:
	if not _cached_fusion_scene:
		_cached_fusion_scene = load("res://twin_fusion_boss.tscn")
	return _cached_fusion_scene

# Movement & Action States
var time_elapsed: float = 0.0
var spawn_x: float = 0.0
var charge_timer: float = 0.0
var charge_direction: Vector2 = Vector2.ZERO

# Stealth, Lancer & Tiered Visual Parameters
@export var is_elite: bool = false
var stealth_fade_timer: float = 0.0
var stealth_is_fading_in: bool = false
var _spin_speed: float = 0.0
var _accent_color: Color = Color(1.0, 0.5, 0.2, 1.0)
var _mine_core: Polygon2D = null
var _thruster: Line2D = null
var _elite_halo: Line2D = null
var _boss_aura_ring: Line2D = null
var _core_beacon: Polygon2D = null
var _telegraph_line: Line2D = null
var _stage_tier_level: int = 1
var _lancer_state: int = 0
var _lancer_timer: float = 0.0
var _dread_alt_beam: bool = false
var _sentinel_shield_active: bool = false
var _sentinel_cycle_timer: float = 0.0
var _sentinel_shield_ring: Line2D = null
var _weaver_core: Polygon2D = null
var _weaver_rot_step: int = 0
var _reaper_state: int = 0
var _reaper_timer: float = 0.0
var _reaper_target_x: float = 360.0
var _reaper_warp_count: int = 0
var _base_scale: Vector2 = Vector2.ONE
var _punch_scale: float = 1.0
var _boss_hp_root: Node2D = null
var _boss_hp_fill: Polygon2D = null
var _boss_hp_outline: Line2D = null
var _boss_hp_width: float = 84.0
var _boss_weapon_style: String = "default"
var _inner_core_style: String = "default"
var _boss_wing_ornaments: Array[Node2D] = []
var _twin_link_line: Line2D = null
var _triple_shield_ring: Line2D = null
var _boss_hp_y_offset: float = -88.0
var _triple_settle_ticks: int = 0
var _boss_warp_timer: float = 3.2
var _boss_attack_step: int = 0
@export var lane_home_x: float = -1.0
var _boss_swing_timer: float = 0.0
var _swing_phase_offset: float = 0.0
var _current_swing_width: float = -1.0
var _boss_warp_charging: bool = false
var _boss_warp_charge_timer: float = 0.0
var _boss_warp_dest_x: float = 360.0
var _tracked_beams: Array[Node2D] = []
static var _cached_trinity_scene: PackedScene = null

static func _get_trinity_scene() -> PackedScene:
	if not _cached_trinity_scene:
		_cached_trinity_scene = load("res://trinity_colossus.tscn")
	return _cached_trinity_scene

static var _shared_add_mat: CanvasItemMaterial = null

static func _get_add_mat() -> CanvasItemMaterial:
	if not _shared_add_mat:
		_shared_add_mat = CanvasItemMaterial.new()
		_shared_add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	return _shared_add_mat

func _get_main() -> Node:
	var p = get_parent()
	if p and "current_level" in p:
		return p
	if is_inside_tree() and get_tree() and get_tree().current_scene:
		return get_tree().current_scene
	return null

func _ready() -> void:
	area_entered.connect(_on_area_entered)
	$VisibleOnScreenNotifier2D.screen_exited.connect(_on_screen_exited)
	if is_triple_boss and boss_part == 2:
		var ms := _get_main()
		if ms and "_triple_eject_pending" in ms:
			ms._triple_eject_pending = maxi(0, int(ms._triple_eject_pending) - 1)
	
	spawn_x = position.x
	if enemy_type == 5 and lane_home_x < 0.0:
		lane_home_x = position.x
	
	# Determine Boss Profile based on Stage Number if not already customized
	if enemy_type == 5 and boss_profile == 0:
		var main_scene = _get_main()
		var stage = main_scene.current_level if main_scene and "current_level" in main_scene else 5
		if stage % 20 == 5: boss_profile = 1
		elif stage % 20 == 10: boss_profile = 2
		elif stage % 20 == 15: boss_profile = 3
		elif stage % 20 == 0: boss_profile = 4
		else: boss_profile = ((stage - 1) % 4) + 1
	
	# Configure polygon vertices, colors, scale, and stats
	setup_type_properties()

func _exit_tree() -> void:
	if _fusion_arc and is_instance_valid(_fusion_arc):
		_fusion_arc.queue_free()
		_fusion_arc = null

func setup_type_properties() -> void:
	var main_scene = _get_main()
	var lvl: int = int(main_scene.current_level) if main_scene and "current_level" in main_scene else 1
	_stage_tier_level = lvl
	var hp_bonus: int = 0
	if lvl >= 15:
		hp_bonus = int((lvl - 15) / 10.0) # 1 extra hp every 10 levels after 15
		
	match enemy_type:
		0: # TYPE_NORMAL
			max_health = 1 + hp_bonus
			health = 1 + hp_bonus
			_accent_color = Color(1.0, 0.52, 0.2, 1.0)
			_spin_speed = randf_range(-1.8, 1.8)
			$Polygon2D.scale = Vector2(1, 1)
			$Outline.scale = Vector2(1, 1)
			$Outline.default_color = _accent_color
			_apply_facet(Color(0.24, 0.14, 0.12, 0.8), Vector2(1, 1))
			_apply_glow(Color(1.0, 0.5, 0.2, 0.35), Vector2(1, 1))
			_apply_cracks(Color(1.0, 0.55, 0.2, 0.55), Vector2(1, 1))
		1: # TYPE_FAST
			max_health = 1 + hp_bonus
			health = 1 + hp_bonus
			_accent_color = Color(1.0, 0.15, 0.35, 1.0)
			_spin_speed = randf_range(-4.5, 4.5)
			$Polygon2D.scale = Vector2(0.6, 0.6)
			$Outline.scale = Vector2(0.6, 0.6)
			$Outline.default_color = _accent_color
			$CollisionShape2D.scale = Vector2(0.6, 0.6)
			_apply_facet(Color(0.32, 0.08, 0.14, 0.85), Vector2(0.6, 0.6))
			_apply_glow(Color(1.0, 0.15, 0.35, 0.42), Vector2(0.6, 0.6))
			_apply_cracks(Color(1.0, 0.25, 0.4, 0.65), Vector2(0.6, 0.6))
		2: # TYPE_HEAVY
			max_health = 3 + hp_bonus * 2
			health = 3 + hp_bonus * 2
			_accent_color = Color(0.68, 0.28, 1.0, 1.0)
			_spin_speed = randf_range(-0.9, 0.9)
			$Polygon2D.scale = Vector2(1.8, 1.8)
			$Outline.scale = Vector2(1.8, 1.8)
			$Outline.default_color = _accent_color
			$CollisionShape2D.scale = Vector2(1.8, 1.8)
			$Polygon2D.color = Color(0.11, 0.07, 0.18, 1.0)
			_apply_facet(Color(0.24, 0.12, 0.36, 0.85), Vector2(1.8, 1.8))
			_apply_glow(Color(0.66, 0.23, 1.0, 0.42), Vector2(1.8, 1.8))
			_apply_cracks(Color(0.75, 0.35, 1.0, 0.65), Vector2(1.8, 1.8))
		3: # TYPE_KAMIKAZE (Shooting Star)
			max_health = 1 + hp_bonus
			health = 1 + hp_bonus
			_accent_color = Color(0.0, 1.0, 0.85, 1.0)
			$Polygon2D.scale = Vector2(0.7, 1.3)
			$Outline.scale = Vector2(0.7, 1.3)
			$Outline.default_color = _accent_color
			$CollisionShape2D.scale = Vector2(0.8, 1.2)
			_apply_facet(Color(0.05, 0.35, 0.35, 0.8), Vector2(0.7, 1.3))
			_apply_glow(Color(0.0, 1.0, 0.85, 0.45), Vector2(0.7, 1.3))
			_apply_cracks(Color(0.4, 1.0, 0.9, 0.7), Vector2(0.7, 1.3))
			_add_thruster(Vector2(0, -28), _accent_color, 4.5, 22.0)
			charge_timer = 0.5
			var player_node = main_scene.get_node_or_null("Player") if main_scene else null
			var target_x = player_node.global_position.x if player_node else spawn_x
			charge_direction = Vector2(target_x - position.x, 1000.0).normalized()
			rotation = charge_direction.angle() - PI * 0.5
			if lvl >= 20:
				_telegraph_line = Line2D.new()
				_telegraph_line.width = 1.8
				_telegraph_line.material = _get_add_mat()
				_telegraph_line.default_color = Color(0.0, 1.0, 0.85, 0.48)
				_telegraph_line.points = PackedVector2Array([Vector2.ZERO, Vector2(0, 920)])
				add_child(_telegraph_line)
		4: # TYPE_FIGHTER
			max_health = 2 + hp_bonus
			health = 2 + hp_bonus
			_accent_color = Color(1.0, 0.08, 0.62, 1.0)
			$Polygon2D.scale = Vector2(1.2, 1.2)
			$Outline.scale = Vector2(1.2, 1.2)
			$Outline.default_color = _accent_color
			$CollisionShape2D.scale = Vector2(1.2, 1.2)
			$Polygon2D.polygon = PackedVector2Array([Vector2(0, 20), Vector2(-15, -15), Vector2(-5, -5), Vector2(5, -5), Vector2(15, -15)])
			$Outline.points = PackedVector2Array([Vector2(0, 20), Vector2(-15, -15), Vector2(-5, -5), Vector2(5, -5), Vector2(15, -15), Vector2(0, 20)])
			_apply_facet_custom(Color(0.32, 0.05, 0.22, 0.85), PackedVector2Array([Vector2(0, 14), Vector2(-7, -6), Vector2(7, -6)]), Vector2(1.2, 1.2))
			_apply_glow_custom(Color(1.0, 0.08, 0.62, 0.42), $Outline.points, Vector2(1.2, 1.2))
			_hide_cracks()
			_add_thruster(Vector2(0, -10), Color(1.0, 0.2, 0.65, 0.9), 4.0, 18.0)
			
			var t = Timer.new()
			t.wait_time = 1.2
			t.autostart = true
			t.timeout.connect(fighter_shoot)
			add_child(t)
		6: # TYPE_STEALTH (Translucent, flashes in to fire 3-way)
			max_health = 2
			health = 2
			_accent_color = Color(0.45, 0.72, 1.0, 0.85)
			$Polygon2D.scale = Vector2(1.2, 1.2)
			$Outline.scale = Vector2(1.2, 1.2)
			$Outline.default_color = Color(0.45, 0.72, 0.95, 0.65)
			$CollisionShape2D.scale = Vector2(1.2, 1.2)
			modulate.a = 0.25
			$Polygon2D.polygon = PackedVector2Array([Vector2(0, 15), Vector2(-22, -10), Vector2(-8, -2), Vector2(8, -2), Vector2(22, -10)])
			$Outline.points = PackedVector2Array([Vector2(0, 15), Vector2(-22, -10), Vector2(-8, -2), Vector2(8, -2), Vector2(22, -10), Vector2(0, 15)])
			_apply_facet_custom(Color(0.15, 0.25, 0.4, 0.7), PackedVector2Array([Vector2(0, 10), Vector2(-10, -4), Vector2(10, -4)]), Vector2(1.2, 1.2))
			_apply_glow_custom(Color(0.45, 0.72, 1.0, 0.35), $Outline.points, Vector2(1.2, 1.2))
			_hide_cracks()
		7: # TYPE_MINE (Stationary/slow drift, detonates radial bullets when shot)
			max_health = 1
			health = 1
			_accent_color = Color(1.0, 0.14, 0.14, 1.0)
			_spin_speed = 1.6
			$Polygon2D.scale = Vector2(1.1, 1.1)
			$Outline.scale = Vector2(1.1, 1.1)
			$Outline.default_color = _accent_color
			$CollisionShape2D.scale = Vector2(1.1, 1.1)
			$Polygon2D.polygon = PackedVector2Array([Vector2(0, -15), Vector2(5, -5), Vector2(15, 0), Vector2(5, 5), Vector2(0, 15), Vector2(-5, 5), Vector2(-15, 0), Vector2(-5, -5)])
			$Outline.points = PackedVector2Array([Vector2(0, -15), Vector2(5, -5), Vector2(15, 0), Vector2(5, 5), Vector2(0, 15), Vector2(-5, 5), Vector2(-15, 0), Vector2(-5, -5), Vector2(0, -15)])
			_apply_glow_custom(Color(1.0, 0.14, 0.14, 0.45), $Outline.points, Vector2(1.1, 1.1))
			_hide_cracks()
			_hide_facet()
			_mine_core = Polygon2D.new()
			_mine_core.material = _get_add_mat()
			_mine_core.color = Color(1.0, 0.3, 0.2, 0.95)
			_mine_core.polygon = PackedVector2Array([Vector2(0, -6), Vector2(6, 0), Vector2(0, 6), Vector2(-6, 0)])
			add_child(_mine_core)
		8: # TYPE_DRONE (Green diamond, locks on player's X, fires rapid green beams)
			max_health = 2
			health = 2
			_accent_color = Color(0.15, 1.0, 0.3, 1.0)
			$Polygon2D.scale = Vector2(1.0, 1.0)
			$Outline.scale = Vector2(1.0, 1.0)
			$Outline.default_color = _accent_color
			$CollisionShape2D.scale = Vector2(1.0, 1.0)
			$Polygon2D.polygon = PackedVector2Array([Vector2(0, -12), Vector2(12, 0), Vector2(0, 12), Vector2(-12, 0)])
			$Outline.points = PackedVector2Array([Vector2(0, -12), Vector2(12, 0), Vector2(0, 12), Vector2(-12, 0), Vector2(0, -12)])
			_apply_facet_custom(Color(0.08, 0.45, 0.15, 0.85), PackedVector2Array([Vector2(0, -6), Vector2(6, 0), Vector2(0, 6), Vector2(-6, 0)]), Vector2(1.0, 1.0))
			_apply_glow_custom(Color(0.15, 1.0, 0.3, 0.45), $Outline.points, Vector2(1.0, 1.0))
			_hide_cracks()
			_add_thruster(Vector2(0, -12), _accent_color, 3.0, 14.0)
			if lvl >= 35:
				var lock_ring := Line2D.new()
				lock_ring.closed = true
				lock_ring.width = 1.3
				lock_ring.material = _get_add_mat()
				lock_ring.default_color = Color(0.15, 1.0, 0.3, 0.55)
				var lpts := PackedVector2Array()
				for k in range(12):
					var la := TAU * float(k) / 12.0
					lpts.append(Vector2(cos(la), sin(la)) * 20.0)
				lock_ring.points = lpts
				add_child(lock_ring)
			
			var t = Timer.new()
			t.wait_time = 0.65
			t.autostart = true
			t.timeout.connect(drone_shoot)
			add_child(t)
		9: # TYPE_LANCER (Orbital sniper unlocked at Stage 28+: pauses, telegraphs beam, dashes down)
			max_health = 3 + hp_bonus
			health = max_health
			_accent_color = Color(0.35, 0.92, 1.0, 1.0)
			$Polygon2D.scale = Vector2(1.25, 1.25)
			$Outline.scale = Vector2(1.25, 1.25)
			$Outline.default_color = _accent_color
			$CollisionShape2D.scale = Vector2(1.25, 1.25)
			$Polygon2D.polygon = PackedVector2Array([Vector2(0, 22), Vector2(14, -4), Vector2(6, -18), Vector2(-6, -18), Vector2(-14, -4)])
			$Outline.points = PackedVector2Array([Vector2(0, 22), Vector2(14, -4), Vector2(6, -18), Vector2(-6, -18), Vector2(-14, -4), Vector2(0, 22)])
			$Polygon2D.color = Color(0.05, 0.14, 0.24, 1.0)
			_apply_facet_custom(Color(0.18, 0.52, 0.72, 0.88), PackedVector2Array([Vector2(0, 12), Vector2(7, -3), Vector2(0, -11), Vector2(-7, -3)]), Vector2(1.25, 1.25))
			_apply_glow_custom(Color(0.35, 0.92, 1.0, 0.48), $Outline.points, Vector2(1.25, 1.25))
			_hide_cracks()
			_add_thruster(Vector2(0, -18), Color(0.3, 0.9, 1.0, 0.92), 4.0, 20.0)
			_lancer_state = 0
			_lancer_timer = randf_range(0.55, 0.95)
		10: # TYPE_SENTINEL (Stages 30+: Armored cruiser with cycling cyan deflector barrier & amber 3-way fan)
			max_health = 5 + hp_bonus
			health = max_health
			_accent_color = Color(1.0, 0.72, 0.14, 1.0)
			$Polygon2D.scale = Vector2(1.38, 1.38)
			$Outline.scale = Vector2(1.38, 1.38)
			$Outline.default_color = _accent_color
			$CollisionShape2D.scale = Vector2(1.38, 1.38)
			$Polygon2D.polygon = PackedVector2Array([Vector2(0, 20), Vector2(22, 8), Vector2(18, -14), Vector2(8, -18), Vector2(-8, -18), Vector2(-18, -14), Vector2(-22, 8)])
			$Outline.points = PackedVector2Array([Vector2(0, 20), Vector2(22, 8), Vector2(18, -14), Vector2(8, -18), Vector2(-8, -18), Vector2(-18, -14), Vector2(-22, 8), Vector2(0, 20)])
			$Polygon2D.color = Color(0.20, 0.13, 0.04, 1.0)
			_apply_facet_custom(Color(0.55, 0.36, 0.08, 0.85), PackedVector2Array([Vector2(0, 13), Vector2(12, 3), Vector2(8, -10), Vector2(-8, -10), Vector2(-12, 3)]), Vector2(1.38, 1.38))
			_apply_glow_custom(Color(1.0, 0.72, 0.14, 0.50), $Outline.points, Vector2(1.38, 1.38))
			_hide_cracks()
			_add_thruster(Vector2(0, -18), Color(1.0, 0.75, 0.2, 0.9), 5.0, 20.0)
			_sentinel_shield_active = false
			_sentinel_cycle_timer = 1.05
			_sentinel_shield_ring = Line2D.new()
			_sentinel_shield_ring.name = "SentinelShieldRing"
			_sentinel_shield_ring.closed = true
			_sentinel_shield_ring.z_index = 2
			_sentinel_shield_ring.width = 2.6
			_sentinel_shield_ring.material = _get_add_mat()
			_sentinel_shield_ring.default_color = Color(0.0, 0.95, 1.0, 0.88)
			var sh_pts := PackedVector2Array()
			for k in range(6):
				var sa: float = TAU * float(k) / 6.0
				sh_pts.append(Vector2(cos(sa), sin(sa)) * 34.0)
			_sentinel_shield_ring.points = sh_pts
			_sentinel_shield_ring.visible = false
			add_child(_sentinel_shield_ring)
		11: # TYPE_WEAVER (Stages 35+: Spinning violet prism firing alternating + / X plasma volleys & death shards)
			max_health = 4 + hp_bonus
			health = max_health
			_accent_color = Color(0.84, 0.26, 1.0, 1.0)
			_spin_speed = 1.85
			$Polygon2D.scale = Vector2(1.28, 1.28)
			$Outline.scale = Vector2(1.28, 1.28)
			$Outline.default_color = _accent_color
			$CollisionShape2D.scale = Vector2(1.28, 1.28)
			$Polygon2D.polygon = PackedVector2Array([Vector2(0, 22), Vector2(7, 7), Vector2(22, 0), Vector2(7, -7), Vector2(0, -22), Vector2(-7, -7), Vector2(-22, 0), Vector2(-7, 7)])
			$Outline.points = PackedVector2Array([Vector2(0, 22), Vector2(7, 7), Vector2(22, 0), Vector2(7, -7), Vector2(0, -22), Vector2(-7, -7), Vector2(-22, 0), Vector2(-7, 7), Vector2(0, 22)])
			$Polygon2D.color = Color(0.16, 0.05, 0.24, 1.0)
			_apply_facet_custom(Color(0.50, 0.14, 0.72, 0.85), PackedVector2Array([Vector2(0, 12), Vector2(12, 0), Vector2(0, -12), Vector2(-12, 0)]), Vector2(1.28, 1.28))
			_apply_glow_custom(Color(0.84, 0.26, 1.0, 0.52), $Outline.points, Vector2(1.28, 1.28))
			_hide_cracks()
			_weaver_core = Polygon2D.new()
			_weaver_core.name = "WeaverCore"
			_weaver_core.z_index = 1
			_weaver_core.material = _get_add_mat()
			_weaver_core.color = Color(1.0, 0.45, 1.0, 0.92)
			_weaver_core.polygon = PackedVector2Array([Vector2(0, -8), Vector2(8, 0), Vector2(0, 8), Vector2(-8, 0)])
			add_child(_weaver_core)
			var wt := Timer.new()
			wt.wait_time = 1.55
			wt.autostart = true
			wt.timeout.connect(_weaver_shoot)
			add_child(wt)
		12: # TYPE_REAPER (Stages 40+: Crimson Singularity warp-interceptor that blinks across lanes & fires aimed snaps)
			max_health = 5 + hp_bonus
			health = max_health
			_accent_color = Color(1.0, 0.16, 0.38, 1.0)
			$Polygon2D.scale = Vector2(1.32, 1.32)
			$Outline.scale = Vector2(1.32, 1.32)
			$Outline.default_color = _accent_color
			$CollisionShape2D.scale = Vector2(1.32, 1.32)
			$Polygon2D.polygon = PackedVector2Array([Vector2(0, 24), Vector2(20, 4), Vector2(14, -18), Vector2(4, -8), Vector2(-4, -8), Vector2(-14, -18), Vector2(-20, 4)])
			$Outline.points = PackedVector2Array([Vector2(0, 24), Vector2(20, 4), Vector2(14, -18), Vector2(4, -8), Vector2(-4, -8), Vector2(-14, -18), Vector2(-20, 4), Vector2(0, 24)])
			$Polygon2D.color = Color(0.24, 0.03, 0.09, 1.0)
			_apply_facet_custom(Color(0.68, 0.10, 0.24, 0.9), PackedVector2Array([Vector2(0, 14), Vector2(9, 0), Vector2(0, -5), Vector2(-9, 0)]), Vector2(1.32, 1.32))
			_apply_glow_custom(Color(1.0, 0.16, 0.38, 0.56), $Outline.points, Vector2(1.32, 1.32))
			_hide_cracks()
			_add_thruster(Vector2(0, -10), Color(1.0, 0.22, 0.45, 0.95), 5.0, 22.0)
			_reaper_state = 0
			_reaper_warp_count = 0
			_reaper_timer = randf_range(0.35, 0.65)
		5: # TYPE_BOSS (Stage-based profiles)
			_hide_cracks()
			_hide_facet()
			setup_boss_profile()

	if is_elite and enemy_type != 5:
		_apply_elite_upgrade()

func _apply_elite_upgrade() -> void:
	max_health += 2
	health = max_health
	_accent_color = Color(1.0, 0.78, 0.18, 1.0)
	if has_node("Outline"):
		$Outline.default_color = Color(1.0, 0.85, 0.25, 1.0)
		_apply_glow_custom(Color(1.0, 0.65, 0.12, 0.55), $Outline.points, $Outline.scale)
	_elite_halo = Line2D.new()
	_elite_halo.closed = true
	_elite_halo.width = 2.0
	_elite_halo.material = _get_add_mat()
	_elite_halo.default_color = Color(1.0, 0.82, 0.2, 0.82)
	var r: float = 34.0 * maxf($Polygon2D.scale.x, 1.0)
	_elite_halo.points = PackedVector2Array([
		Vector2(0, -r), Vector2(r * 0.72, -r * 0.72), Vector2(r, 0), Vector2(r * 0.72, r * 0.72),
		Vector2(0, r), Vector2(-r * 0.72, r * 0.72), Vector2(-r, 0), Vector2(-r * 0.72, -r * 0.72)
	])
	add_child(_elite_halo)

func _add_thruster(anchor: Vector2, col: Color, w: float, length: float) -> void:
	_thruster = Line2D.new()
	_thruster.z_index = -1
	_thruster.position = anchor
	_thruster.material = _get_add_mat()
	_thruster.width = w
	_thruster.default_color = col
	_thruster.begin_cap_mode = Line2D.LINE_CAP_ROUND
	_thruster.end_cap_mode = Line2D.LINE_CAP_ROUND
	_thruster.points = PackedVector2Array([Vector2.ZERO, Vector2(0, -length)])
	add_child(_thruster)

func _apply_facet(col: Color, s: Vector2) -> void:
	var facet = get_node_or_null("InnerFacet")
	if facet:
		facet.color = col
		facet.scale = s
		facet.visible = true

func _apply_facet_custom(col: Color, pts: PackedVector2Array, s: Vector2) -> void:
	var facet = get_node_or_null("InnerFacet")
	if facet:
		facet.polygon = pts
		facet.color = col
		facet.scale = s
		facet.visible = true

func _hide_facet() -> void:
	var facet = get_node_or_null("InnerFacet")
	if facet:
		facet.visible = false

func _apply_glow(glow_color: Color, s: Vector2) -> void:
	var glow = get_node_or_null("Glow")
	if glow:
		glow.default_color = glow_color
		glow.scale = s

func _apply_cracks(crack_color: Color, s: Vector2) -> void:
	var c1 = get_node_or_null("SurfaceCrack1")
	var c2 = get_node_or_null("SurfaceCrack2")
	if c1:
		c1.default_color = crack_color
		c1.scale = s
		c1.visible = true
	if c2:
		c2.default_color = Color(crack_color.r, crack_color.g, crack_color.b, crack_color.a * 0.7)
		c2.scale = s
		c2.visible = true

func _apply_glow_custom(glow_color: Color, pts: PackedVector2Array, s: Vector2) -> void:
	var glow = get_node_or_null("Glow")
	if glow:
		glow.points = pts
		glow.default_color = glow_color
		glow.scale = s

func _hide_cracks() -> void:
	var c1 = get_node_or_null("SurfaceCrack1")
	var c2 = get_node_or_null("SurfaceCrack2")
	if c1: c1.visible = false
	if c2: c2.visible = false

func _resolve_stage_boss_style(lvl: int, prof: int) -> Dictionary:
	var base_name := "UNKNOWN"
	match prof:
		1: base_name = "VANGUARD OUTPOST"
		2: base_name = "GOLIATH CRUISER"
		3: base_name = "CARRIER LEVIATHAN"
		4: base_name = "HYPERION DREADNOUGHT"
	var base_core := "INNER CORE"
	match prof:
		1: base_core = "VANGUARD CORE"
		2: base_core = "GOLIATH CORE"
		3: base_core = "LEVIATHAN CORE"
		4: base_core = "HYPERION CORE"
	if lvl < 15 or lvl > 50:
		return {"weapon": "default", "core": "default", "name": base_name, "core_name": base_core, "has_custom_col": false, "col": Color.WHITE}

	var spec := {"weapon": "default", "core": "default", "name": base_name, "core_name": base_core, "has_custom_col": false, "col": Color.WHITE}
	match lvl:
		15: spec = {"weapon": "ricochet_saw", "core": "default", "name": "SENTINEL LEVIATHAN", "core_name": base_core, "has_custom_col": true, "col": Color(0.24, 0.94, 1.0)}
		18: spec = {"weapon": "x_beam_titan", "core": "default", "name": "SOLAR VALKYRIE", "core_name": base_core, "has_custom_col": true, "col": Color(1.0, 0.62, 0.14)}
		20: spec = {"weapon": "cluster_bomber", "core": "default", "name": "OVERLORD MK-II", "core_name": base_core, "has_custom_col": true, "col": Color(1.0, 0.25, 0.60)}
		21: spec = {"weapon": "helix_weaver", "core": "default", "name": "CHRONO VANGUARD", "core_name": base_core, "has_custom_col": true, "col": Color(0.42, 0.92, 1.0)}
		24: spec = {"weapon": "boomerang_cyclone", "core": "default", "name": "CRIMSON RAVAGER", "core_name": base_core, "has_custom_col": true, "col": Color(1.0, 0.18, 0.42)}
		25: spec = {"weapon": "ricochet_saw", "core": "saw_core", "name": "HYPERION LEVIATHAN", "core_name": "PRISM SAW CORE", "has_custom_col": true, "col": Color(1.0, 0.84, 0.20)}
		26: spec = {"weapon": "cluster_bomber", "core": "default", "name": "ION CARRIER X", "core_name": base_core, "has_custom_col": true, "col": Color(0.70, 0.34, 1.0)}
		28: spec = {"weapon": "x_beam_titan", "core": "default", "name": "LANCER ADMIRAL", "core_name": base_core, "has_custom_col": true, "col": Color(0.18, 0.95, 1.0)}
		30: spec = {"weapon": "ricochet_saw", "core": "saw_core", "name": "AEGIS MONOLITH", "core_name": "MIRROR SAW CORE", "has_custom_col": true, "col": Color(1.0, 0.72, 0.18)}
		32: spec = {"weapon": "helix_weaver", "core": "helix_core", "name": "HELIX SOVEREIGN", "core_name": "DNA HELIX CORE", "has_custom_col": true, "col": Color(0.30, 1.0, 0.74)}
		34: spec = {"weapon": "boomerang_cyclone", "core": "warp_core", "name": "VORTEX HARBINGER", "core_name": "CYCLONE SCYTHE CORE", "has_custom_col": true, "col": Color(0.20, 0.88, 1.0)}
		35: spec = {"weapon": "cluster_bomber", "core": "cluster_core", "name": "INFERNO OVERLORD", "core_name": "MAGMA BOMB CORE", "has_custom_col": true, "col": Color(1.0, 0.44, 0.14)}
		36: spec = {"weapon": "helix_weaver", "core": "helix_core", "name": "STARFORGE MATRIARCH", "core_name": "HIVE PRISM CORE", "has_custom_col": true, "col": Color(0.84, 0.30, 1.0)}
		37: spec = {"weapon": "x_beam_titan", "core": "eye_core", "name": "QUANTUM WEAVER", "core_name": "QUANTUM EYE CORE", "has_custom_col": true, "col": Color(0.95, 0.26, 0.92)}
		38: spec = {"weapon": "boomerang_cyclone", "core": "warp_core", "name": "TEMPEST VALIANT", "core_name": "STORM SCYTHE CORE", "has_custom_col": true, "col": Color(0.26, 0.95, 1.0)}
		39: spec = {"weapon": "cluster_bomber", "core": "eye_core", "name": "ECLIPSE WARDEN", "core_name": "ABYSSAL EYE CORE", "has_custom_col": true, "col": Color(0.98, 0.22, 0.48)}
		40:
			var n40 := "CHRONO VANGUARD" if prof == 1 else "CHRONO GOLIATH"
			var cn40 := "CHRONO ALPHA CORE" if prof == 1 else "CHRONO BETA CORE"
			spec = {"weapon": "ricochet_saw", "core": "saw_core", "name": n40, "core_name": cn40, "has_custom_col": true, "col": Color(0.18, 0.95, 1.0) if prof == 1 else Color(1.0, 0.78, 0.16)}
		41: spec = {"weapon": "ricochet_saw", "core": "saw_core", "name": "OBLIVION BASTION", "core_name": "OBLIVION SAW CORE", "has_custom_col": true, "col": Color(1.0, 0.78, 0.16)}
		42:
			var n42 := "HIVEMIND CARRIER" if prof == 3 else "BROOD VANGUARD"
			var cn42 := "SPORE ALPHA CORE" if prof == 3 else "SPORE BETA CORE"
			spec = {"weapon": "cluster_bomber", "core": "cluster_core", "name": n42, "core_name": cn42, "has_custom_col": true, "col": Color(0.76, 0.26, 1.0) if prof == 3 else Color(0.28, 1.0, 0.64)}
		43: spec = {"weapon": "warp_monolith", "core": "warp_core", "name": "RIFT SOVEREIGN", "core_name": "PHANTOM RIFT CORE", "has_custom_col": true, "col": Color(1.0, 0.18, 0.44)}
		44:
			var n44 := "TEMPEST DREADNOUGHT" if prof == 4 else "SQUALL VANGUARD"
			var cn44 := "CYCLONE ALPHA CORE" if prof == 4 else "CYCLONE BETA CORE"
			spec = {"weapon": "boomerang_cyclone", "core": "warp_core", "name": n44, "core_name": cn44, "has_custom_col": true, "col": Color(0.0, 0.94, 1.0) if prof == 4 else Color(1.0, 0.30, 0.56)}
		45: spec = {"weapon": "x_beam_titan", "core": "nova_core", "name": "GENESIS ARCHON", "core_name": "NOVA SERAPH CORE", "has_custom_col": true, "col": Color(1.0, 0.86, 0.32)}
		46:
			var n46 := "VENOM LEVIATHAN" if prof == 3 else "HYDRA DREADNOUGHT"
			var cn46 := "HYDRA ACID CORE" if prof == 3 else "HYDRA VENOM CORE"
			spec = {"weapon": "helix_weaver", "core": "helix_core", "name": n46, "core_name": cn46, "has_custom_col": true, "col": Color(0.22, 1.0, 0.56) if prof == 3 else Color(0.98, 0.24, 0.72)}
		47:
			var n47 := "FORGE GOLIATH" if prof == 2 else "ANVIL DREADNOUGHT"
			var cn47 := "MAGMA ALPHA CORE" if prof == 2 else "MAGMA BETA CORE"
			spec = {"weapon": "x_beam_titan", "core": "cluster_core", "name": n47, "core_name": cn47, "has_custom_col": true, "col": Color(1.0, 0.46, 0.10) if prof == 2 else Color(1.0, 0.84, 0.24)}
		48:
			var n48 := "ECLIPSE GOLIATH" if prof == 2 else "ECLIPSE CARRIER"
			var cn48 := "ECLIPSE ALPHA CORE" if prof == 2 else "ECLIPSE BETA CORE"
			var w48 := "boomerang_cyclone" if prof == 2 else "cluster_bomber"
			var c48 := "eye_core" if prof == 2 else "cluster_core"
			spec = {"weapon": w48, "core": c48, "name": n48, "core_name": cn48, "has_custom_col": true, "col": Color(1.0, 0.80, 0.20) if prof == 2 else Color(0.76, 0.36, 1.0)}
		49:
			var n49 := "SERAPH CARRIER" if prof == 3 else "SERAPH DREADNOUGHT"
			var cn49 := "SERAPH ALPHA CORE" if prof == 3 else "SERAPH BETA CORE"
			var w49 := "x_beam_titan" if prof == 3 else "warp_monolith"
			var c49 := "nova_core" if prof == 3 else "warp_core"
			spec = {"weapon": w49, "core": c49, "name": n49, "core_name": cn49, "has_custom_col": true, "col": Color(1.0, 0.90, 0.45) if prof == 3 else Color(1.0, 0.18, 0.36)}
		50:
			var n50 := "OMEGA VANGUARD" if prof == 1 else ("OMEGA GOLIATH" if prof == 2 else "OMEGA CARRIER")
			var cn50 := "TRINITY SAW CORE" if prof == 1 else ("TRINITY EYE CORE" if prof == 2 else "TRINITY CLUSTER CORE")
			var w50 := "ricochet_saw" if prof == 1 else ("x_beam_titan" if prof == 2 else "cluster_bomber")
			var c50 := "saw_core" if prof == 1 else ("eye_core" if prof == 2 else "cluster_core")
			var col50 := Color(0.20, 0.95, 1.0) if prof == 1 else (Color(1.0, 0.84, 0.22) if prof == 2 else Color(1.0, 0.18, 0.44))
			spec = {"weapon": w50, "core": c50, "name": n50, "core_name": cn50, "has_custom_col": true, "col": col50}
	return spec

func _attach_boss_ornaments(style_name: String, col: Color) -> void:
	for o in _boss_wing_ornaments:
		if is_instance_valid(o):
			o.queue_free()
	_boss_wing_ornaments.clear()
	if style_name == "default":
		return
	var x_off := 82.0 if boss_profile == 1 else (98.0 if boss_profile == 2 else (122.0 if boss_profile == 3 else 104.0))
	for side in [-1.0, 1.0]:
		var root_o := Node2D.new()
		root_o.position = Vector2(side * x_off, 4.0)
		root_o.z_index = 2
		var poly := Polygon2D.new()
		var line := Line2D.new()
		line.closed = true
		line.width = 2.0
		line.material = _get_add_mat()
		line.default_color = col
		var pts := PackedVector2Array()
		match style_name:
			"ricochet_saw":
				for i in range(10):
					var a := TAU * float(i) / 10.0
					var r := 16.0 if (i % 2 == 0) else 8.0
					pts.append(Vector2(cos(a), sin(a)) * r)
				root_o.set_meta("spin", side * 4.5)
			"x_beam_titan":
				pts = PackedVector2Array([Vector2(0, -18), Vector2(side * 14, 10), Vector2(0, 26), Vector2(-side * 8, 8)])
				root_o.set_meta("spin", 0.0)
			"cluster_bomber":
				for i in range(6):
					var a := TAU * float(i) / 6.0
					pts.append(Vector2(cos(a), sin(a)) * 13.5)
				root_o.set_meta("spin", side * 1.4)
			"helix_weaver":
				pts = PackedVector2Array([Vector2(0, -16), Vector2(12, 0), Vector2(0, 16), Vector2(-12, 0)])
				root_o.set_meta("spin", side * 3.2)
			"boomerang_cyclone":
				pts = PackedVector2Array([Vector2(-side * 12, -14), Vector2(side * 14, -4), Vector2(side * 10, 16), Vector2(-side * 4, 2)])
				root_o.set_meta("spin", side * 3.8)
			_:
				pts = PackedVector2Array([Vector2(0, -18), Vector2(10, 0), Vector2(0, 18), Vector2(-10, 0)])
				root_o.set_meta("spin", side * 2.2)
		poly.polygon = pts
		poly.color = Color(col.r * 0.25, col.g * 0.25, col.b * 0.25, 0.9)
		var lpts := PackedVector2Array(pts)
		lpts.append(pts[0])
		line.points = lpts
		root_o.add_child(poly)
		root_o.add_child(line)
		add_child(root_o)
		_boss_wing_ornaments.append(root_o)

func setup_boss_profile() -> void:
	var main_scene = _get_main()
	var lvl_now: int = int(main_scene.current_level) if main_scene else _stage_tier_level
	var stage_style: Dictionary = _resolve_stage_boss_style(lvl_now, boss_profile)
	_boss_weapon_style = String(stage_style.get("weapon", "default"))
	_inner_core_style = String(stage_style.get("core", "default"))
	
	match boss_profile:
		1: # VANGUARD OUTPOST
			max_health = 20 + int(main_scene.current_level / 5.0 - 1.0) * 10 if main_scene else 20
			health = max_health
			_accent_color = Color(1.0, 0.0, 0.47, 1.0)
			$Polygon2D.scale = Vector2(2.5, 2.5)
			$Outline.scale = Vector2(2.5, 2.5)
			$Outline.default_color = _accent_color
			$CollisionShape2D.scale = Vector2(2.8, 2.7)
			$Polygon2D.polygon = PackedVector2Array([Vector2(0, -30), Vector2(30, -12), Vector2(30, 12), Vector2(0, 30), Vector2(-30, 12), Vector2(-30, -12)])
			$Outline.points = PackedVector2Array([Vector2(0, -30), Vector2(30, -12), Vector2(30, 12), Vector2(0, 30), Vector2(-30, 12), Vector2(-30, -12), Vector2(0, -30)])
			$Polygon2D.color = Color(0.08, 0.04, 0.15, 1.0)
			_apply_facet_custom(Color(0.22, 0.05, 0.20, 0.85), PackedVector2Array([Vector2(0, -16), Vector2(15, -6), Vector2(15, 6), Vector2(0, 16), Vector2(-15, 6), Vector2(-15, -6)]), Vector2(2.5, 2.5))
			_apply_glow_custom(Color(1.0, 0.0, 0.47, 0.42), $Outline.points, Vector2(2.5, 2.5))
			
			var t_shoot = Timer.new()
			t_shoot.wait_time = 0.8
			t_shoot.autostart = true
			t_shoot.timeout.connect(boss_shoot)
			add_child(t_shoot)
			
			var t_meteor = Timer.new()
			t_meteor.wait_time = 2.5
			t_meteor.autostart = true
			t_meteor.timeout.connect(boss_spawn_meteor)
			add_child(t_meteor)
		2: # GOLIATH CRUISER
			max_health = 35 + int(main_scene.current_level / 5.0 - 2.0) * 15 if main_scene else 35
			health = max_health
			_accent_color = Color(1.0, 0.8, 0.0, 1.0)
			$Polygon2D.scale = Vector2(2.5, 2.5)
			$Outline.scale = Vector2(2.5, 2.5)
			$Outline.default_color = _accent_color
			$CollisionShape2D.scale = Vector2(3.2, 2.7)
			$Polygon2D.polygon = PackedVector2Array([Vector2(0, 30), Vector2(-35, -20), Vector2(0, -8), Vector2(35, -20)])
			$Outline.points = PackedVector2Array([Vector2(0, 30), Vector2(-35, -20), Vector2(0, -8), Vector2(35, -20), Vector2(0, 30)])
			$Polygon2D.color = Color(0.15, 0.1, 0.02, 1.0)
			_apply_facet_custom(Color(0.38, 0.25, 0.04, 0.85), PackedVector2Array([Vector2(0, 16), Vector2(-16, -9), Vector2(0, -2), Vector2(16, -9)]), Vector2(2.5, 2.5))
			_apply_glow_custom(Color(1.0, 0.8, 0.0, 0.42), $Outline.points, Vector2(2.5, 2.5))
			
			var t_goliath = Timer.new()
			t_goliath.wait_time = 1.0
			t_goliath.autostart = true
			t_goliath.timeout.connect(goliath_shoot)
			add_child(t_goliath)
			
			var t_shield = Timer.new()
			t_shield.wait_time = 4.0
			t_shield.autostart = true
			t_shield.timeout.connect(toggle_goliath_shield)
			add_child(t_shield)
		3: # CARRIER LEVIATHAN
			max_health = 50 + int(main_scene.current_level / 5.0 - 3.0) * 20 if main_scene else 50
			health = max_health
			_accent_color = Color(0.66, 0.23, 1.0, 1.0)
			$Polygon2D.scale = Vector2(2.5, 2.5)
			$Outline.scale = Vector2(2.5, 2.5)
			$Outline.default_color = _accent_color
			$CollisionShape2D.scale = Vector2(3.9, 2.5)
			$Polygon2D.polygon = PackedVector2Array([Vector2(-45, -15), Vector2(-45, 15), Vector2(-15, 22), Vector2(15, 22), Vector2(45, 15), Vector2(45, -15), Vector2(0, -25)])
			$Outline.points = PackedVector2Array([Vector2(-45, -15), Vector2(-45, 15), Vector2(-15, 22), Vector2(15, 22), Vector2(45, 15), Vector2(45, -15), Vector2(0, -25), Vector2(-45, -15)])
			$Polygon2D.color = Color(0.05, 0.02, 0.12, 1.0)
			_apply_facet_custom(Color(0.22, 0.08, 0.38, 0.85), PackedVector2Array([Vector2(-24, -6), Vector2(-24, 6), Vector2(0, 12), Vector2(24, 6), Vector2(24, -6), Vector2(0, -13)]), Vector2(2.5, 2.5))
			_apply_glow_custom(Color(0.66, 0.23, 1.0, 0.42), $Outline.points, Vector2(2.5, 2.5))
			
			var t_fighter = Timer.new()
			t_fighter.wait_time = 4.2
			t_fighter.autostart = true
			t_fighter.timeout.connect(carrier_spawn_fighter)
			add_child(t_fighter)
			
			var t_homing = Timer.new()
			t_homing.wait_time = 1.5
			t_homing.autostart = true
			t_homing.timeout.connect(carrier_shoot_homing)
			add_child(t_homing)
		4: # HYPERION DREADNOUGHT
			max_health = 75 + int(main_scene.current_level / 5.0 - 4.0) * 25 if main_scene else 75
			health = max_health
			_accent_color = Color(1.0, 0.2, 0.1, 1.0)
			$Polygon2D.scale = Vector2(2.6, 2.6)
			$Outline.scale = Vector2(2.6, 2.6)
			$Outline.default_color = _accent_color
			$CollisionShape2D.scale = Vector2(3.5, 2.9)
			$Polygon2D.polygon = PackedVector2Array([Vector2(-35, -25), Vector2(-15, 0), Vector2(15, 0), Vector2(35, -25), Vector2(25, 25), Vector2(8, 12), Vector2(0, 30), Vector2(-8, 12), Vector2(-25, 25)])
			$Outline.points = PackedVector2Array([Vector2(-35, -25), Vector2(-15, 0), Vector2(15, 0), Vector2(35, -25), Vector2(25, 25), Vector2(8, 12), Vector2(0, 30), Vector2(-8, 12), Vector2(-25, 25), Vector2(-35, -25)])
			$Polygon2D.color = Color(0.14, 0.02, 0.05, 1.0)
			_apply_facet_custom(Color(0.26, 0.03, 0.09, 0.90), PackedVector2Array([Vector2(-12, -3), Vector2(12, -3), Vector2(10, 10), Vector2(0, 15), Vector2(-10, 10)]), Vector2(2.6, 2.6))
			_apply_glow_custom(Color(1.0, 0.2, 0.1, 0.45), $Outline.points, Vector2(2.6, 2.6))
			
			var t_beam = Timer.new()
			t_beam.wait_time = 4.6
			t_beam.autostart = true
			t_beam.timeout.connect(dreadnought_shoot_beam)
			add_child(t_beam)
			
			var t_radial = Timer.new()
			t_radial.wait_time = 2.4
			t_radial.autostart = true
			t_radial.timeout.connect(dreadnought_radial_burst)
			add_child(t_radial)

	if boss_part == 1 and has_inner_core and (is_twin_boss or is_triple_boss):
		var ratio_p1 := 0.62 if is_triple_boss else 0.72
		max_health = maxi(32, int(round(float(max_health) * ratio_p1)))
		health = max_health

	if boss_part == 1 and bool(stage_style.get("has_custom_col", false)):
		var scol: Color = stage_style.get("col", _accent_color)
		_accent_color = scol
		$Outline.default_color = _accent_color
		_apply_glow_custom(Color(_accent_color.r, _accent_color.g, _accent_color.b, 0.48), $Outline.points, $Outline.scale)
		if not is_in_group("final_boss"):
			_attach_boss_ornaments(_boss_weapon_style, _accent_color)

	if boss_part == 2:
		# Part 2 Inner Core emerging from inside shattered outer shell: compact, blazing, faster & deadlier
		for c in get_children():
			if c is Timer:
				c.queue_free()
		for o in _boss_wing_ornaments:
			if is_instance_valid(o):
				o.queue_free()
		_boss_wing_ornaments.clear()
		var core_hp_ratio := 0.80 if is_twin_boss else 0.72
		max_health = maxi(18, int(round(float(max_health) * core_hp_ratio)))
		health = max_health
		var core_base_col: Color = stage_style.get("col", _accent_color) if bool(stage_style.get("has_custom_col", false)) else _accent_color
		_accent_color = Color(minf(1.0, core_base_col.r + 0.15), minf(1.0, core_base_col.g + 0.30), minf(1.0, core_base_col.b + 0.22), 1.0)
		var core_pts := PackedVector2Array()
		var core_facet_pts := PackedVector2Array([Vector2(0, -18), Vector2(16, 0), Vector2(0, 18), Vector2(-16, 0)])
		match _inner_core_style:
			"saw_core":
				for i in range(16):
					var a := TAU * float(i) / 16.0
					var r := 34.0 if (i % 2 == 0) else 19.0
					core_pts.append(Vector2(cos(a), sin(a)) * r)
				_spin_speed = 2.6
			"helix_core":
				core_pts = PackedVector2Array([
					Vector2(0, -32), Vector2(18, -22), Vector2(36, 0), Vector2(18, 22),
					Vector2(0, 32), Vector2(-18, 22), Vector2(-36, 0), Vector2(-18, -22)
				])
				core_facet_pts = PackedVector2Array([Vector2(-20, -10), Vector2(20, -10), Vector2(0, 20)])
			"cluster_core":
				for i in range(12):
					var a := TAU * float(i) / 12.0
					var r := 33.0 if (i % 3 == 0) else 22.0
					core_pts.append(Vector2(cos(a), sin(a)) * r)
			"eye_core":
				core_pts = PackedVector2Array([
					Vector2(-38, 0), Vector2(-16, -24), Vector2(0, -30), Vector2(16, -24),
					Vector2(38, 0), Vector2(16, 24), Vector2(0, 30), Vector2(-16, 24)
				])
				core_facet_pts = PackedVector2Array([Vector2(0, -19), Vector2(6, 0), Vector2(0, 19), Vector2(-6, 0)])
			"warp_core":
				core_pts = PackedVector2Array([
					Vector2(0, -36), Vector2(28, -12), Vector2(14, 0), Vector2(30, 18),
					Vector2(0, 36), Vector2(-30, 18), Vector2(-14, 0), Vector2(-28, -12)
				])
			"nova_core":
				for i in range(14):
					var a := TAU * float(i) / 14.0
					var r := 36.0 if (i % 2 == 0) else 14.0
					core_pts.append(Vector2(cos(a), sin(a)) * r)
				_spin_speed = 1.4
			_:
				core_pts = PackedVector2Array([
					Vector2(0, -32), Vector2(11, -11), Vector2(32, 0), Vector2(11, 11),
					Vector2(0, 32), Vector2(-11, 11), Vector2(-32, 0), Vector2(-11, -11)
				])
		var core_outline_pts := PackedVector2Array(core_pts)
		core_outline_pts.append(core_pts[0])
		$Polygon2D.scale = Vector2(1.55, 1.55)
		$Outline.scale = Vector2(1.55, 1.55)
		$Outline.width = 3.2
		$Outline.default_color = _accent_color if _inner_core_style != "default" else Color(1.0, 0.92, 0.45, 1.0)
		$CollisionShape2D.scale = Vector2(2.05, 2.05)
		$Polygon2D.polygon = core_pts
		$Outline.points = core_outline_pts
		$Polygon2D.color = Color(_accent_color.r * 0.25, _accent_color.g * 0.25, _accent_color.b * 0.25, 1.0)
		_apply_facet_custom(Color(_accent_color.r, _accent_color.g, _accent_color.b, 0.58), core_facet_pts, Vector2(1.55, 1.55))
		_apply_glow_custom(Color(_accent_color.r, _accent_color.g, _accent_color.b, 0.68), core_outline_pts, Vector2(1.65, 1.65))
		_attach_core_beacon(Vector2.ZERO, 16.0, Color(_accent_color.r, _accent_color.g, _accent_color.b, 0.95) if _inner_core_style != "default" else Color(1.0, 0.94, 0.5, 0.95))
		_setup_part2_core_timers()
		_emerge_invun_timer = 0.42
		scale = Vector2(0.18, 0.18)
		var em_tw := create_tween()
		em_tw.tween_property(self, "scale", Vector2(1.20, 1.20), 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		em_tw.tween_property(self, "scale", Vector2.ONE, 0.16).set_ease(Tween.EASE_IN_OUT)
	elif has_inner_core:
		# Part 1 Outer Shell hints the live core reactor throbbing inside!
		var b_col := Color(_accent_color.r, _accent_color.g, _accent_color.b, 0.92) if bool(stage_style.get("has_custom_col", false)) else Color(1.0, 0.88, 0.35, 0.88)
		_attach_core_beacon(Vector2.ZERO, 18.0, b_col)

	# Trigger health bar synchronization with boss name
	var boss_display_name: String = String(stage_style.get("name", "UNKNOWN"))
	if boss_part == 2:
		boss_display_name = "%s [II/II]" % String(stage_style.get("core_name", "INNER CORE"))
	elif has_inner_core:
		boss_display_name += " [I/II]"
	if is_in_group("final_boss"):
		max_health *= 3
		health = max_health
		boss_display_name = "THE OMEGA CORE"
		_accent_color = Color(1.0, 0.0, 0.0, 1.0)
		$Outline.default_color = _accent_color
		_apply_glow_custom(Color(1.0, 0.0, 0.0, 0.55), $Outline.points, $Outline.scale)
		speed = 85.0

	_build_boss_hp_overlay()
	# Higher-stage bosses (Stage 15+) gain rotating orbital reactor halo; Stages 5 & 10 remain classic default
	if main_scene and int(main_scene.current_level) >= 15:
		_build_boss_aura_ring()
	if main_scene:
		if boss_part == 2 and (is_twin_boss or is_triple_boss) and main_scene.has_method("recalc_boss_wave_hp"):
			main_scene.recalc_boss_wave_hp(boss_display_name)
		elif main_scene.has_method("show_boss_health_bar"):
			main_scene.show_boss_health_bar(max_health, boss_display_name)

	# Twin Fusion trigger: if BOTH Twin Inner Cores are now present, pull them together into Stage Fusion Boss!
	if enemy_type == 5 and boss_part == 2 and is_twin_boss:
		var partner := _find_living_twin_core()
		if partner:
			_begin_twin_fusion(partner)
	elif enemy_type == 5 and boss_part == 2 and is_triple_boss:
		_triple_fusion_armed = true
		_triple_settle_ticks = 0
		_triple_shield_ring = Line2D.new()
		_triple_shield_ring.name = "TripleShieldRing"
		_triple_shield_ring.closed = true
		_triple_shield_ring.width = 2.6
		_triple_shield_ring.material = _get_add_mat()
		_triple_shield_ring.default_color = Color(0.15, 0.95, 1.0, 0.86)
		var sh := PackedVector2Array()
		for k in range(12):
			var sa := TAU * float(k) / 12.0
			sh.append(Vector2(cos(sa), sin(sa)) * 66.0)
		_triple_shield_ring.points = sh
		_triple_shield_ring.visible = not _find_living_triple_shells().is_empty()
		add_child(_triple_shield_ring)

func _attach_core_beacon(offset: Vector2, rad: float, col: Color) -> void:
	if _core_beacon and is_instance_valid(_core_beacon):
		_core_beacon.queue_free()
	_core_beacon = Polygon2D.new()
	_core_beacon.name = "InnerCoreBeacon"
	_core_beacon.z_index = 4
	_core_beacon.position = offset
	_core_beacon.material = _get_add_mat()
	_core_beacon.color = col
	_core_beacon.polygon = PackedVector2Array([
		Vector2(0, -rad), Vector2(rad * 0.35, -rad * 0.35),
		Vector2(rad, 0), Vector2(rad * 0.35, rad * 0.35),
		Vector2(0, rad), Vector2(-rad * 0.35, rad * 0.35),
		Vector2(-rad, 0), Vector2(-rad * 0.35, -rad * 0.35)
	])
	add_child(_core_beacon)

func _setup_part2_core_timers() -> void:
	if _inner_core_style != "default":
		var t_sig1 := Timer.new()
		t_sig1.wait_time = 0.92 if _inner_core_style in ["saw_core", "helix_core"] else 1.15
		t_sig1.autostart = true
		t_sig1.timeout.connect(_core_signature_primary)
		add_child(t_sig1)
		var t_sig2 := Timer.new()
		t_sig2.wait_time = 2.65
		t_sig2.autostart = true
		t_sig2.timeout.connect(_core_signature_special)
		add_child(t_sig2)
		return
	match boss_profile:
		1:
			var t1 := Timer.new()
			t1.wait_time = 0.72
			t1.autostart = true
			t1.timeout.connect(_core_vanguard_burst)
			add_child(t1)
			var t2 := Timer.new()
			t2.wait_time = 2.2
			t2.autostart = true
			t2.timeout.connect(boss_spawn_meteor)
			add_child(t2)
		2:
			var t1 := Timer.new()
			t1.wait_time = 0.85
			t1.autostart = true
			t1.timeout.connect(goliath_shoot)
			add_child(t1)
			var t2 := Timer.new()
			t2.wait_time = 3.2
			t2.autostart = true
			t2.timeout.connect(toggle_goliath_shield)
			add_child(t2)
		3:
			var t1 := Timer.new()
			t1.wait_time = 1.25
			t1.autostart = true
			t1.timeout.connect(carrier_shoot_homing)
			add_child(t1)
			var t2 := Timer.new()
			t2.wait_time = 3.2
			t2.autostart = true
			t2.timeout.connect(carrier_spawn_fighter)
			add_child(t2)
		4:
			var t1 := Timer.new()
			t1.wait_time = 1.75
			t1.autostart = true
			t1.timeout.connect(_core_dread_nova)
			add_child(t1)
			var t2 := Timer.new()
			t2.wait_time = 3.4
			t2.autostart = true
			t2.timeout.connect(dreadnought_shoot_beam)
			add_child(t2)

func _build_boss_aura_ring() -> void:
	if _boss_aura_ring and is_instance_valid(_boss_aura_ring):
		_boss_aura_ring.queue_free()
	_boss_aura_ring = Line2D.new()
	_boss_aura_ring.name = "BossAuraRing"
	_boss_aura_ring.closed = true
	_boss_aura_ring.z_index = -2
	_boss_aura_ring.width = 2.4
	_boss_aura_ring.material = _get_add_mat()
	_boss_aura_ring.default_color = Color(_accent_color.r, _accent_color.g, _accent_color.b, 0.52)
	var pts := PackedVector2Array()
	var outer_r := 64.0 if boss_part == 2 else (92.0 if boss_profile == 4 else 84.0)
	var inner_r := outer_r * 0.80
	for i in range(16):
		var ang := TAU * float(i) / 16.0
		var rad := outer_r if (i % 2 == 0) else inner_r
		pts.append(Vector2(cos(ang), sin(ang)) * rad)
	_boss_aura_ring.points = pts
	add_child(_boss_aura_ring)

func _build_boss_hp_overlay() -> void:
	if _boss_hp_root and is_instance_valid(_boss_hp_root):
		_boss_hp_root.queue_free()
	_boss_hp_root = Node2D.new()
	_boss_hp_root.name = "BossHPOverlay"
	_boss_hp_root.z_index = 6
	_boss_hp_y_offset = -78.0 if boss_part == 2 else (-108.0 if (boss_profile == 4 or is_in_group("final_boss")) else -96.0)
	_boss_hp_root.position = Vector2(0.0, _boss_hp_y_offset)
	_boss_hp_width = 110.0 if is_in_group("final_boss") else 84.0
	var hw := _boss_hp_width * 0.5
	var hh := 3.5

	var bg := Polygon2D.new()
	bg.color = Color(0.02, 0.03, 0.08, 0.85)
	bg.polygon = PackedVector2Array([Vector2(-hw, -hh), Vector2(hw, -hh), Vector2(hw, hh), Vector2(-hw, hh)])
	_boss_hp_root.add_child(bg)

	_boss_hp_fill = Polygon2D.new()
	_boss_hp_fill.color = _accent_color
	_boss_hp_fill.polygon = PackedVector2Array([Vector2(0.0, -hh + 1.0), Vector2(_boss_hp_width - 2.0, -hh + 1.0), Vector2(_boss_hp_width - 2.0, hh - 1.0), Vector2(0.0, hh - 1.0)])
	_boss_hp_fill.position = Vector2(-hw + 1.0, 0.0)
	_boss_hp_root.add_child(_boss_hp_fill)

	_boss_hp_outline = Line2D.new()
	_boss_hp_outline.closed = true
	_boss_hp_outline.width = 1.4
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
			_boss_hp_fill.color = Color(1.0, 0.16, 0.22, 1.0)
		elif ratio <= 0.5:
			_boss_hp_fill.color = Color(1.0, 0.65, 0.10, 1.0)
		else:
			_boss_hp_fill.color = _accent_color
	if _boss_hp_outline and is_instance_valid(_boss_hp_outline):
		_boss_hp_outline.default_color = Color(0.0, 0.94, 1.0, 1.0) if is_boss_shielded else _accent_color

func _physics_process(delta: float) -> void:
	if _dead:
		return
	if _is_fusing:
		time_elapsed += delta
		rotation += 8.5 * delta
		if _fusion_arc and is_instance_valid(_fusion_arc):
			if not _fusion_group.is_empty():
				var arc_pts := PackedVector2Array([Vector2.ZERO])
				for mbr in _fusion_group:
					if is_instance_valid(mbr) and mbr != self:
						var p_loc := to_local(mbr.global_position)
						arc_pts.append(p_loc * 0.5 + Vector2(randf_range(-14.0, 14.0), randf_range(-14.0, 14.0)))
						arc_pts.append(p_loc)
				arc_pts.append(Vector2.ZERO)
				_fusion_arc.points = arc_pts
			elif is_instance_valid(_fusion_partner):
				var span := to_local(_fusion_partner.global_position)
				var arc_pts := PackedVector2Array([Vector2.ZERO])
				for seg in range(1, 5):
					var frac := float(seg) / 5.0
					arc_pts.append(span * frac + Vector2(randf_range(-16.0, 16.0), randf_range(-16.0, 16.0)))
				arc_pts.append(span)
				_fusion_arc.points = arc_pts
		return
	if _emerge_invun_timer > 0.0:
		_emerge_invun_timer -= delta
	time_elapsed += delta
	if damage_flash_timer > 0.0:
		damage_flash_timer -= delta
		if damage_flash_timer <= 0.0:
			if enemy_type == 6:
				modulate.r = 1.0
				modulate.g = 1.0
				modulate.b = 1.0
			elif enemy_type != 3:
				modulate = Color.WHITE

	# Decay hit squash/stretch punch cleanly back to rest scale (skip during emergence pop-in)
	if _emerge_invun_timer <= 0.0:
		if _punch_scale > 1.001:
			_punch_scale = lerpf(_punch_scale, 1.0, minf(delta * 16.0, 1.0))
			scale = _base_scale * _punch_scale
		elif scale != _base_scale:
			scale = _base_scale

	if _spin_speed != 0.0:
		rotation += _spin_speed * delta

	# Keep BossHPOverlay horizontal and centered directly above boss even on rotating cores
	if _boss_hp_root and is_instance_valid(_boss_hp_root) and _boss_hp_root.visible:
		_boss_hp_root.rotation = -rotation
		_boss_hp_root.position = Vector2(0.0, _boss_hp_y_offset).rotated(-rotation)

	if _mine_core and is_instance_valid(_mine_core):
		var pulse := 0.8 + 0.45 * sin(time_elapsed * 10.0)
		_mine_core.scale = Vector2(pulse, pulse)

	if _weaver_core and is_instance_valid(_weaver_core):
		var wpulse := 0.82 + 0.35 * sin(time_elapsed * 8.0)
		_weaver_core.scale = Vector2(wpulse, wpulse)
		_weaver_core.rotation -= 3.2 * delta

	if _sentinel_shield_ring and is_instance_valid(_sentinel_shield_ring) and _sentinel_shield_ring.visible:
		_sentinel_shield_ring.rotation -= 1.6 * delta
		var spulse := 0.96 + 0.06 * sin(time_elapsed * 9.0)
		_sentinel_shield_ring.scale = Vector2(spulse, spulse)

	if _thruster and is_instance_valid(_thruster):
		_thruster.scale.y = randf_range(0.75, 1.3)

	if _elite_halo and is_instance_valid(_elite_halo):
		_elite_halo.rotation += 2.6 * delta

	if _boss_aura_ring and is_instance_valid(_boss_aura_ring):
		var aura_spd := 2.6 if boss_part == 2 else (2.1 if is_in_group("enraged") else 0.95)
		_boss_aura_ring.rotation += aura_spd * delta

	for orn in _boss_wing_ornaments:
		if is_instance_valid(orn):
			var osp := float(orn.get_meta("spin", 0.0))
			if absf(osp) > 0.01:
				orn.rotation += osp * delta
			else:
				orn.scale = Vector2.ONE * (1.0 + 0.10 * sin(time_elapsed * 6.0))

	if _triple_fusion_armed and enemy_type == 5 and boss_part == 2 and is_triple_boss:
		var tri_shells := _find_living_triple_shells()
		var ms_t := _get_main()
		var pending_t: int = int(ms_t.get("_triple_eject_pending")) if (ms_t and "_triple_eject_pending" in ms_t) else 0
		if _triple_shield_ring and is_instance_valid(_triple_shield_ring):
			_triple_shield_ring.visible = (pending_t > 0 or not tri_shells.is_empty())
			_triple_shield_ring.rotation -= 2.4 * delta
		if pending_t == 0 and tri_shells.is_empty():
			_triple_settle_ticks += 1
			if _triple_settle_ticks >= 2:
				var tri_cores := _find_living_triple_cores()
				for tc in tri_cores:
					tc._triple_fusion_armed = false
				_triple_fusion_armed = false
				if tri_cores.size() >= 2 and tri_cores[0] == self:
					_begin_triple_fusion(tri_cores)
					return
		else:
			_triple_settle_ticks = 0

	if enemy_type == 5 and boss_part == 1 and (is_twin_boss or is_triple_boss) and _stage_tier_level >= 40:
		var link_target: Area2D = null
		if is_twin_boss:
			var shell_partner := _find_living_twin_shell()
			if shell_partner and get_instance_id() < shell_partner.get_instance_id():
				link_target = shell_partner
		elif is_triple_boss:
			var tri_nodes := _find_living_triple_any()
			var my_idx := tri_nodes.find(self)
			if my_idx != -1 and tri_nodes.size() >= 2:
				link_target = tri_nodes[(my_idx + 1) % tri_nodes.size()]
		if link_target and is_instance_valid(link_target):
			if not _twin_link_line or not is_instance_valid(_twin_link_line):
				_twin_link_line = Line2D.new()
				_twin_link_line.width = 3.2
				_twin_link_line.material = _get_add_mat()
				_twin_link_line.default_color = Color(_accent_color.r, _accent_color.g, _accent_color.b, 0.72)
				_twin_link_line.z_index = 2
				add_child(_twin_link_line)
			var span_t := to_local(link_target.global_position)
			var pts_t := PackedVector2Array([Vector2.ZERO])
			for si in range(1, 5):
				var f := float(si) / 5.0
				var jit := sin(time_elapsed * 18.0 + float(si) * 1.9) * 14.0
				pts_t.append(span_t * f + Vector2(0.0, jit))
			pts_t.append(span_t)
			_twin_link_line.points = pts_t
			_twin_link_line.default_color.a = 0.55 + 0.35 * sin(time_elapsed * 10.0)
		elif _twin_link_line and is_instance_valid(_twin_link_line):
			_twin_link_line.queue_free()
			_twin_link_line = null
	elif _twin_link_line and is_instance_valid(_twin_link_line):
		_twin_link_line.queue_free()
		_twin_link_line = null

	if _core_beacon and is_instance_valid(_core_beacon):
		var cp := 1.0 + 0.25 * sin(time_elapsed * (11.0 if boss_part == 2 else 6.0))
		_core_beacon.scale = Vector2(cp, cp)
		_core_beacon.rotation -= (2.8 if boss_part == 2 else 1.1) * delta

	match enemy_type:
		3: # Kamikaze
			if charge_timer > 0.0:
				charge_timer -= delta
				modulate = Color(3.0, 3.0, 3.0, 1.0) if Engine.get_frames_drawn() % 4 < 2 else Color.WHITE
			else:
				if _telegraph_line and is_instance_valid(_telegraph_line):
					_telegraph_line.queue_free()
					_telegraph_line = null
				modulate = Color.WHITE
				position += charge_direction * speed * 2.2 * delta
		9: # Orbital Lancer (pause, lock beam telegraph, then dive)
			if _lancer_state == 0:
				position.y += speed * 1.15 * delta
				_lancer_timer -= delta
				if position.y >= 115.0 and (_lancer_timer <= 0.0 or position.y >= 265.0):
					_lancer_state = 1
					_lancer_timer = 1.25
					_fire_lancer_beam()
			elif _lancer_state == 1:
				_lancer_timer -= delta
				if _lancer_timer <= 0.0:
					_lancer_state = 2
			else:
				position.y += speed * 1.85 * delta
		10: # Aegis Sentinel (cycles deflecting cyan barrier and 3-way amber burst)
			position.y += speed * 0.68 * delta
			position.x = clampf(spawn_x + sin(time_elapsed * 2.1) * 42.0, 56.0, 664.0)
			_sentinel_cycle_timer -= delta
			if position.y > 880.0 and _sentinel_shield_active:
				_sentinel_shield_active = false
				if _sentinel_shield_ring:
					_sentinel_shield_ring.visible = false
				$Outline.default_color = Color(1.0, 0.72, 0.14, 1.0)
			elif _sentinel_cycle_timer <= 0.0:
				if _sentinel_shield_active or position.y > 880.0:
					_sentinel_shield_active = false
					_sentinel_cycle_timer = 2.0
					if _sentinel_shield_ring:
						_sentinel_shield_ring.visible = false
					$Outline.default_color = Color(1.0, 0.72, 0.14, 1.0)
					_apply_glow_custom(Color(1.0, 0.72, 0.14, 0.50), $Outline.points, $Outline.scale)
					_sentinel_shoot()
				else:
					_sentinel_shield_active = true
					_sentinel_cycle_timer = 1.25
					if _sentinel_shield_ring:
						_sentinel_shield_ring.visible = true
					$Outline.default_color = Color(0.0, 0.95, 1.0, 1.0)
					_apply_glow_custom(Color(0.0, 0.95, 1.0, 0.55), $Outline.points, $Outline.scale)
					var m_sent := _get_main()
					var v_sent = m_sent.get("vfx_manager") if m_sent else null
					if v_sent and v_sent.has_method("spawn_expanding_ring"):
						v_sent.spawn_expanding_ring(global_position, Color(0.0, 0.95, 1.0, 0.75), 14.0, 2.8, 0.22, 2.0)
		11: # Plasma Weaver (smooth drift while spinning + firing alternating + / X turrets)
			position.y += speed * 0.74 * delta
		12: # Rift Reaper (approach, telegraph horizontal warp lane, phase-blink + snap volley)
			match _reaper_state:
				0:
					position.y += speed * 1.1 * delta
					_reaper_timer -= delta
					if position.y >= 115.0 and (_reaper_timer <= 0.0 or position.y >= 240.0):
						_reaper_state = 1
						_start_reaper_warp_charge()
				1:
					modulate = Color(2.5, 1.1, 1.4, 1.0) if Engine.get_frames_drawn() % 4 < 2 else Color(1.0, 0.55, 0.7, 1.0)
					_reaper_timer -= delta
					if _reaper_timer <= 0.0:
						_execute_reaper_warp()
				2:
					position.y += speed * 0.95 * delta
					_reaper_timer -= delta
					if _reaper_timer <= 0.0:
						if _reaper_warp_count < 2 and position.y < 600.0:
							_reaper_state = 1
							_start_reaper_warp_charge()
						else:
							_reaper_state = 3
				_:
					position.y += speed * 1.55 * delta
		4: # Fighter (Zig-zag + banking)
			position.y += speed * delta
			position.x = spawn_x + sin(time_elapsed * 4.0) * 80.0
			rotation = cos(time_elapsed * 4.0) * 0.20
		6: # Stealth Bomber (Fade opacity in/out)
			position.y += speed * delta
			stealth_fade_timer += delta
			if stealth_fade_timer >= 1.6:
				stealth_fade_timer = 0.0
				stealth_shoot()
			
			# Modulate opacity smoothly: peaks at shooting moment
			var weight = sin(stealth_fade_timer * (PI / 1.6))
			modulate.a = lerp(0.2, 1.0, weight)
		7: # Gravity Mine (Slow drift)
			position.y += speed * delta
		8: # Hunter Drone (Tracks player X, slides down)
			position.y += speed * delta
			var drone_main = _get_main()
			var player_node = drone_main.get_node_or_null("Player") if drone_main else null
			if player_node:
				var player_x = player_node.global_position.x
				var old_x := position.x
				position.x = lerp(position.x, player_x, 1.5 * delta)
				rotation = clampf((old_x - position.x) * 0.08, -0.25, 0.25)
		5: # Boss Movement Control
			if not is_boss_arrived:
				var descend_speed: float = maxf(speed * 3.4, 240.0)
				position.y += descend_speed * delta
				if position.y >= boss_target_y:
					position.y = boss_target_y
					is_boss_arrived = true
					boss_hover_timer = 0.0
					_boss_swing_timer = 0.0
					_swing_phase_offset = 0.0
			else:
				var beam_busy := _has_active_beam()
				boss_hover_timer += delta
				position.y = boss_target_y + sin(boss_hover_timer * 1.5) * 10.0
				# Goliath swings faster, Leviathan slower, Dreadnought swings in wider margins
				var swing_speed := 1.2
				var base_width := 200.0
				if boss_profile == 2: swing_speed = 1.6
				elif boss_profile == 3: swing_speed = 0.8
				elif boss_profile == 4: base_width = 220.0
				if boss_part == 2:
					swing_speed *= 1.48

				var other_bosses := _get_living_other_bosses()
				var total_living := 1 + other_bosses.size()
				var target_width := base_width
				if total_living >= 3:
					target_width = base_width * 0.22
				elif total_living == 2:
					target_width = base_width * 0.28
				if _current_swing_width < 0.0:
					_current_swing_width = target_width
				else:
					_current_swing_width = lerpf(_current_swing_width, target_width, clampf(delta * 3.0, 0.0, 1.0))

				if total_living == 1 and (is_twin_boss or is_triple_boss):
					spawn_x = lerpf(spawn_x, 360.0, clampf(delta * 1.6, 0.0, 1.0))
				elif total_living >= 2 and lane_home_x > 0.0:
					if not (_boss_weapon_style == "warp_monolith" or (_stage_tier_level == 43 and boss_part == 2)):
						spawn_x = lerpf(spawn_x, lane_home_x, clampf(delta * 1.8, 0.0, 1.0))

				var min_x: float = 96.0 if boss_profile == 3 else 78.0
				var max_x: float = 720.0 - min_x
				if total_living >= 2:
					var req_sep := 240.0 if total_living == 2 else 175.0
					for ob in other_bosses:
						var diff := position.x - ob.position.x
						if absf(diff) < req_sep:
							var ob_lx_val = ob.get("lane_home_x")
							var ob_lx: float = float(ob_lx_val) if ob_lx_val != null else -1.0
							var push_dir := -1.0 if (lane_home_x >= 0.0 and ob_lx >= 0.0 and lane_home_x < ob_lx) else (1.0 if (lane_home_x >= 0.0 and ob_lx >= 0.0 and lane_home_x > ob_lx) else (-1.0 if diff < 0.0 else 1.0))
							spawn_x = clampf(spawn_x + push_dir * (req_sep - absf(diff)) * 0.55, min_x + 20.0, max_x - 20.0)
					if is_twin_boss and total_living == 2 and lane_home_x > 0.0:
						if lane_home_x < 360.0:
							max_x = minf(max_x, 268.0)
						else:
							min_x = maxf(min_x, 452.0)

				var swing_rate_mult := 0.0 if _boss_warp_charging else (0.35 if beam_busy else 1.0)
				_boss_swing_timer += delta * swing_rate_mult
				var target_x: float = clampf(spawn_x + sin(_boss_swing_timer * swing_speed + _swing_phase_offset) * _current_swing_width, min_x, max_x)
				position.x = lerpf(position.x, target_x, clampf(delta * 10.0, 0.0, 1.0))

				if (_boss_weapon_style == "warp_monolith" or (_stage_tier_level == 43 and boss_part == 2)) and _emerge_invun_timer <= 0.0:
					if _boss_warp_charging:
						_boss_warp_charge_timer -= delta
						modulate = Color(1.9, 1.2, 2.2, 1.0) if Engine.get_frames_drawn() % 4 < 2 else Color.WHITE
						if _boss_warp_charge_timer <= 0.0:
							_boss_warp_charging = false
							modulate = Color.WHITE
							if _telegraph_line and is_instance_valid(_telegraph_line):
								_telegraph_line.queue_free()
								_telegraph_line = null
							var fresh_others := _get_living_other_bosses()
							if not _has_active_beam():
								var safe_dest := clampf(_boss_warp_dest_x, min_x, max_x)
								for ob in fresh_others:
									if absf(safe_dest - ob.position.x) < 235.0:
										safe_dest = _pick_safe_warp_x(fresh_others, min_x, max_x)
										break
								if safe_dest >= 0.0:
									var bm = _get_main()
									var v_w = bm.get("vfx_manager") if bm else null
									if v_w:
										v_w.spawn_expanding_ring(global_position, Color(1.0, 0.18, 0.44, 0.85), 22.0, 4.5, 0.28, 2.6)
									spawn_x = safe_dest
									position.x = safe_dest
									_swing_phase_offset = -_boss_swing_timer * swing_speed
									if v_w:
										v_w.spawn_expanding_ring(global_position, Color(0.25, 0.95, 1.0, 0.92), 26.0, 5.0, 0.30, 2.8)
					else:
						_boss_warp_timer -= delta
						if _boss_warp_timer <= 0.0:
							if beam_busy:
								_boss_warp_timer = 0.55
							else:
								var cand_dest := _pick_safe_warp_x(other_bosses, min_x, max_x)
								if cand_dest < 0.0:
									_boss_warp_timer = 1.6
								else:
									_boss_warp_timer = 3.6
									_boss_warp_dest_x = cand_dest
									_boss_warp_charging = true
									_boss_warp_charge_timer = 0.42
									if _telegraph_line and is_instance_valid(_telegraph_line):
										_telegraph_line.queue_free()
									_telegraph_line = Line2D.new()
									_telegraph_line.width = 2.8
									_telegraph_line.material = _get_add_mat()
									_telegraph_line.default_color = Color(0.25, 0.95, 1.0, 0.78)
									_telegraph_line.points = PackedVector2Array([Vector2.ZERO, Vector2(_boss_warp_dest_x - position.x, 0.0)])
									add_child(_telegraph_line)
									var bm = _get_main()
									var v_c = bm.get("vfx_manager") if bm else null
									if v_c:
										v_c.spawn_expanding_ring(Vector2(_boss_warp_dest_x, position.y), Color(0.25, 0.95, 1.0, 0.85), 10.0, 4.0, 0.42, 2.4)
		_: # Normal, Fast, Heavy
			if velocity != Vector2.ZERO:
				position += velocity * delta
			else:
				position.y += speed * delta

func fighter_shoot() -> void:
	var parent := get_parent()
	if bullet_scene and parent and get_tree().paused == false:
		if _stage_tier_level >= 26:
			for sx in [-55.0, 55.0]:
				var b = bullet_scene.instantiate()
				b.global_position = global_position + Vector2(signf(sx) * 10.0, 18)
				b.velocity = Vector2(sx, 500.0)
				if b.has_method("set_bullet_color"):
					b.set_bullet_color(Color(1.0, 0.25, 0.72, 1.0))
				parent.add_child(b)
		else:
			var b = bullet_scene.instantiate()
			b.global_position = global_position + Vector2(0, 20)
			b.speed = 500.0
			parent.add_child(b)

func _fire_lancer_beam() -> void:
	var parent := get_parent()
	if parent and get_tree().paused == false:
		var beam_res := _get_beam_scene()
		if beam_res:
			var b = beam_res.instantiate()
			b.position = global_position + Vector2(0.0, 24.0)
			b.warning_time = 0.80
			b.active_time = 0.42
			b.scale.x = 0.36
			if "anchor_node" in b:
				b.anchor_node = self
				b.anchor_offset = Vector2(0.0, 24.0)
			parent.add_child(b)
			_tracked_beams.append(b)

func _sentinel_shoot() -> void:
	var parent := get_parent()
	if bullet_scene and parent and get_tree().paused == false:
		for sx in [-120.0, 0.0, 120.0]:
			var b = bullet_scene.instantiate()
			b.global_position = global_position + Vector2(signf(sx) * 14.0, 22.0)
			b.velocity = Vector2(sx, 450.0)
			if b.has_method("set_bullet_color"):
				b.set_bullet_color(Color(1.0, 0.72, 0.14, 1.0))
			if _stage_tier_level >= 32 and absf(sx) > 10.0 and b.has_method("configure_mode"):
				b.configure_mode("ricochet", {"bounces_left": 1})
			parent.add_child(b)

func _weaver_shoot() -> void:
	if position.y < 40.0 or position.y > 920.0:
		return
	var parent := get_parent()
	if bullet_scene and parent and get_tree().paused == false:
		var base_ang: float = 0.0 if (_weaver_rot_step % 2 == 0) else PI * 0.25
		_weaver_rot_step += 1
		var use_helix: bool = (_stage_tier_level >= 36 and (_weaver_rot_step % 2 == 1))
		for i in range(4):
			var ang: float = base_ang + float(i) * (PI * 0.5)
			var b = bullet_scene.instantiate()
			b.global_position = global_position + Vector2(cos(ang), sin(ang)) * 18.0
			b.velocity = Vector2(cos(ang), sin(ang)) * 360.0
			if b.has_method("set_bullet_color"):
				b.set_bullet_color(Color(0.92, 0.28, 1.0, 1.0))
			if use_helix and b.has_method("configure_mode"):
				b.configure_mode("sine_wave", {"wave_amp": 52.0, "wave_freq": 8.0, "wave_phase": float(i) * 1.5})
			parent.add_child(b)

func _start_reaper_warp_charge() -> void:
	var m := _get_main()
	var p = m.get_node_or_null("Player") if m else null
	var px: float = p.global_position.x if p else 360.0
	var dir: float = 1.0 if position.x < px else -1.0
	var offset: float = dir * randf_range(145.0, 220.0)
	var dest_x: float = position.x + offset
	if dest_x < 68.0 or dest_x > 652.0:
		dest_x = clampf(position.x - offset, 68.0, 652.0)
	_reaper_target_x = dest_x
	_reaper_timer = 0.52
	if _telegraph_line and is_instance_valid(_telegraph_line):
		_telegraph_line.queue_free()
	_telegraph_line = Line2D.new()
	_telegraph_line.width = 2.6
	_telegraph_line.material = _get_add_mat()
	_telegraph_line.default_color = Color(1.0, 0.18, 0.42, 0.72)
	_telegraph_line.points = PackedVector2Array([Vector2.ZERO, Vector2(_reaper_target_x - position.x, 0.0)])
	add_child(_telegraph_line)
	var v = m.get("vfx_manager") if m else null
	if v and v.has_method("spawn_expanding_ring"):
		v.spawn_expanding_ring(Vector2(_reaper_target_x, position.y), Color(1.0, 0.18, 0.42, 0.75), 6.0, 3.0, 0.45, 2.2)

func _execute_reaper_warp() -> void:
	if _telegraph_line and is_instance_valid(_telegraph_line):
		_telegraph_line.queue_free()
		_telegraph_line = null
	modulate = Color.WHITE
	var m := _get_main()
	var v = m.get("vfx_manager") if m else null
	if v and v.has_method("spawn_expanding_ring"):
		v.spawn_expanding_ring(global_position, Color(1.0, 0.18, 0.42, 0.8), 10.0, 3.2, 0.24, 2.2)
	position.x = _reaper_target_x
	if v and v.has_method("spawn_expanding_ring"):
		v.spawn_expanding_ring(global_position, Color(1.0, 0.35, 0.55, 0.95), 14.0, 4.0, 0.28, 2.6)
	_reaper_shoot()
	_reaper_warp_count += 1
	_reaper_state = 2
	_reaper_timer = 1.25

func _reaper_shoot() -> void:
	var parent := get_parent()
	if bullet_scene and parent and get_tree().paused == false:
		var m := _get_main()
		var p = m.get_node_or_null("Player") if m else null
		var base_dir: Vector2 = (p.global_position - global_position).normalized() if p else Vector2.DOWN
		if base_dir.y < 0.25:
			base_dir = Vector2(base_dir.x * 0.5, 0.85).normalized()
		var base_ang: float = base_dir.angle()
		for spread_ang in [-0.22, 0.0, 0.22]:
			var b = bullet_scene.instantiate()
			b.global_position = global_position + Vector2(0, 18.0)
			var a: float = base_ang + spread_ang
			b.velocity = Vector2(cos(a), sin(a)) * 480.0
			if b.has_method("set_bullet_color"):
				b.set_bullet_color(Color(1.0, 0.18, 0.42, 1.0))
			if _stage_tier_level >= 42 and absf(spread_ang) < 0.01 and b.has_method("configure_mode"):
				b.configure_mode("accelerating", {"accel_delay": 0.28, "max_accel_mult": 2.2})
			parent.add_child(b)

func drone_shoot() -> void:
	var parent := get_parent()
	if bullet_scene and parent and get_tree().paused == false:
		var b = bullet_scene.instantiate()
		b.global_position = global_position + Vector2(0, 15)
		b.speed = 520.0
		if b.has_method("set_bullet_color"):
			b.set_bullet_color(Color(0.1, 1.0, 0.25, 1.0))
		parent.add_child(b)

func stealth_shoot() -> void:
	var parent := get_parent()
	if bullet_scene and parent and get_tree().paused == false:
		if _stage_tier_level >= 35:
			var m := _get_main()
			var v = m.get("vfx_manager") if m else null
			if v and v.has_method("spawn_expanding_ring"):
				v.spawn_expanding_ring(global_position, Color(0.45, 0.72, 1.0, 0.85), 10.0, 2.8, 0.22, 1.8)
		# 3-way spread stream
		for i in range(3):
			var b = bullet_scene.instantiate()
			b.global_position = global_position + Vector2(0, 15)
			var angle = -0.15 if i == 0 else (0.15 if i == 2 else 0.0)
			b.velocity = Vector2(angle * 500.0, 500.0)
			if b.has_method("set_bullet_color"):
				b.set_bullet_color(Color(0.45, 0.72, 1.0, 1.0))
			parent.add_child(b)

func _spawn_styled_bullet(pos: Vector2, vel: Vector2, col: Color, mode_name: String = "normal", params: Dictionary = {}) -> void:
	var parent := get_parent()
	if not bullet_scene or not parent:
		return
	var b := bullet_scene.instantiate()
	b.global_position = pos
	b.velocity = vel
	if b.has_method("set_bullet_color"):
		b.set_bullet_color(col)
	if mode_name != "normal" and b.has_method("configure_mode"):
		b.configure_mode(mode_name, params)
	parent.add_child(b)

func _get_living_other_bosses() -> Array[Area2D]:
	var res: Array[Area2D] = []
	if not is_inside_tree():
		return res
	for n in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(n) and n != self and not n.is_queued_for_deletion():
			if n.get("enemy_type") == 5 and n.get("_dead") != true and n.get("_is_fusing") != true:
				var hp_val = n.get("health")
				if hp_val != null and int(hp_val) > 0:
					res.append(n as Area2D)
	return res

func _has_active_beam() -> bool:
	var alive: Array[Node2D] = []
	for b in _tracked_beams:
		if is_instance_valid(b) and b.is_inside_tree() and not b.is_queued_for_deletion():
			alive.append(b)
	_tracked_beams = alive
	return not _tracked_beams.is_empty()

func _clear_charging_beams() -> void:
	for b in _tracked_beams:
		if is_instance_valid(b) and not bool(b.get("is_active")):
			b.queue_free()
	_tracked_beams.clear()
	_boss_warp_charging = false
	if _telegraph_line and is_instance_valid(_telegraph_line):
		_telegraph_line.queue_free()
		_telegraph_line = null

func _pick_safe_warp_x(other_bosses: Array[Area2D], min_x: float, max_x: float) -> float:
	if other_bosses.is_empty():
		var opp := randf_range(128.0, 235.0) if position.x >= 360.0 else randf_range(485.0, 592.0)
		return clampf(opp, maxf(min_x, 120.0), minf(max_x, 600.0))
	var cands: Array[float] = []
	if lane_home_x > 0.0:
		cands.append_array([lane_home_x - 58.0, lane_home_x + 58.0, lane_home_x])
	cands.append_array([min_x + 28.0, max_x - 28.0, (min_x + max_x) * 0.5])
	var best := -1.0
	var best_dist := 0.0
	for raw_c in cands:
		var c := clampf(raw_c, min_x, max_x)
		var step_dist := absf(c - position.x)
		if step_dist < 52.0:
			continue
		var safe := true
		for ob in other_bosses:
			if absf(c - ob.position.x) < 235.0 or absf(c - float(ob.get("spawn_x"))) < 225.0:
				safe = false
				break
		if safe and step_dist > best_dist:
			best = c
			best_dist = step_dist
	return best

func _spawn_styled_beam(offset_pos: Vector2, angle: float, col: Color, sweep: float = 0.0, warn_t: float = 1.05, active_t: float = 0.78, bw: float = 30.0, anchor_self: bool = true) -> void:
	var parent := get_parent()
	var beam_sc := _get_beam_scene()
	if not beam_sc or not parent:
		return
	var b := beam_sc.instantiate()
	b.position = global_position + offset_pos if anchor_self else offset_pos
	b.rotation = angle
	b.beam_color = col
	b.sweep_rate = sweep
	b.warning_time = warn_t
	b.active_time = active_t
	b.beam_width = bw
	b.beam_length = 1480.0
	if anchor_self and ("anchor_node" in b):
		b.anchor_node = self
		b.anchor_offset = offset_pos
	parent.add_child(b)
	_tracked_beams.append(b)

func _find_living_twin_shell() -> Area2D:
	if not is_inside_tree():
		return null
	for n in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(n) and n != self and not n.is_queued_for_deletion():
			if n.get("enemy_type") == 5 and int(n.get("boss_part")) == 1 and bool(n.get("is_twin_boss")):
				if int(n.get("health")) > 0 and not bool(n.get("_dead")):
					return n as Area2D
	return null

func _find_living_triple_shells() -> Array[Area2D]:
	var res: Array[Area2D] = []
	if not is_inside_tree():
		return res
	for n in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(n) and not n.is_queued_for_deletion():
			if n.get("enemy_type") == 5 and int(n.get("boss_part")) == 1 and bool(n.get("is_triple_boss")):
				if int(n.get("health")) > 0 and not bool(n.get("_dead")):
					res.append(n as Area2D)
	return res

func _find_living_triple_cores() -> Array[Area2D]:
	var res: Array[Area2D] = []
	if not is_inside_tree():
		return res
	for n in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(n) and not n.is_queued_for_deletion():
			if n.get("enemy_type") == 5 and int(n.get("boss_part")) == 2 and bool(n.get("is_triple_boss")):
				if int(n.get("health")) > 0 and not bool(n.get("_dead")) and not bool(n.get("_is_fusing")):
					res.append(n as Area2D)
	res.sort_custom(func(a: Area2D, b: Area2D): return a.get_instance_id() < b.get_instance_id())
	return res

func _find_living_triple_any() -> Array[Area2D]:
	var res: Array[Area2D] = []
	if not is_inside_tree():
		return res
	for n in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(n) and not n.is_queued_for_deletion():
			if n.get("enemy_type") == 5 and bool(n.get("is_triple_boss")):
				if int(n.get("health")) > 0 and not bool(n.get("_dead")) and not bool(n.get("_is_fusing")):
					res.append(n as Area2D)
	res.sort_custom(func(a: Area2D, b: Area2D): return a.get_instance_id() < b.get_instance_id())
	return res

func _fire_signature_part1_burst() -> bool:
	if _boss_weapon_style == "default" or _stage_tier_level < 15 or _stage_tier_level > 50:
		return false
	_boss_attack_step += 1
	if _boss_attack_step % 2 == 1:
		return false
	match _boss_weapon_style:
		"ricochet_saw":
			for sx in [-210.0, 210.0]:
				_spawn_styled_bullet(global_position + Vector2(signf(sx) * 44.0, 22.0), Vector2(sx, 360.0), _accent_color, "ricochet", {"bounces_left": 2})
		"x_beam_titan":
			var sweep_dir := 0.14 if (_boss_attack_step % 4 == 0) else -0.14
			_spawn_styled_beam(Vector2(-54.0, 26.0), -0.24, _accent_color, sweep_dir, 1.0, 0.72, 22.0)
			_spawn_styled_beam(Vector2(54.0, 26.0), 0.24, _accent_color, -sweep_dir, 1.0, 0.72, 22.0)
		"cluster_bomber":
			for ox in [-72.0, 72.0]:
				_spawn_styled_bullet(global_position + Vector2(ox, 28.0), Vector2(ox * 0.65, 315.0), _accent_color, "cluster_split", {"split_time": 0.46, "split_count": 3})
		"helix_weaver":
			for idx in [-1, 1]:
				_spawn_styled_bullet(global_position + Vector2(float(idx) * 34.0, 24.0), Vector2(float(idx) * 35.0, 395.0), _accent_color, "sine_wave", {"wave_amp": 72.0, "wave_freq": 8.0, "wave_phase": 0.0 if idx < 0 else PI})
		"boomerang_cyclone":
			for side in [-1.0, 1.0]:
				_spawn_styled_bullet(global_position + Vector2(side * 58.0, 16.0), Vector2(side * 245.0, 195.0), _accent_color, "boomerang", {"return_accel": 470.0})
		"warp_monolith":
			for i in range(6):
				var ang := TAU * float(i) / 6.0
				_spawn_styled_bullet(global_position, Vector2.DOWN * 360.0, _accent_color, "orbit_release", {"orbit_center": global_position + Vector2(0, 28), "orbit_anchor": self, "orbit_offset": Vector2(0, 28), "orbit_radius": 78.0, "orbit_angle": ang, "orbit_time": 0.44})
	return true

func _core_signature_primary() -> void:
	if not is_inside_tree() or _is_fusing or _dead or get_tree().paused:
		return
	var m := _get_main()
	if m and (bool(m.get("_is_stage_clearing")) or bool(m.get("_is_stage_losing"))):
		return
	_boss_attack_step += 1
	match _inner_core_style:
		"saw_core":
			for sx in [-240.0, 0.0, 240.0]:
				_spawn_styled_bullet(global_position + Vector2(0, 20), Vector2(sx, 395.0), _accent_color, "ricochet" if absf(sx) > 10.0 else "normal", {"bounces_left": 2})
		"helix_core":
			var ph := float(_boss_attack_step) * 0.9
			for idx in [-1, 0, 1]:
				_spawn_styled_bullet(global_position + Vector2(float(idx) * 26.0, 20.0), Vector2(float(idx) * 55.0, 415.0), _accent_color, "sine_wave", {"wave_amp": 78.0, "wave_freq": 9.0, "wave_phase": ph + float(idx) * PI * 0.65})
		"cluster_core":
			for ox in [-55.0, 55.0]:
				_spawn_styled_bullet(global_position + Vector2(ox, 20.0), Vector2(ox * 1.1, 330.0), _accent_color, "cluster_split", {"split_time": 0.42, "split_count": 4})
		"eye_core":
			for side in [-1.0, 1.0]:
				_spawn_styled_bullet(global_position + Vector2(side * 30.0, 14.0), Vector2(side * 255.0, 210.0), _accent_color, "boomerang", {"return_accel": 490.0})
		"warp_core":
			for side in [-1.0, 0.0, 1.0]:
				var mod := "accelerating" if absf(side) < 0.1 else "boomerang"
				_spawn_styled_bullet(global_position + Vector2(side * 28.0, 18.0), Vector2(side * 235.0, 240.0 if mod == "boomerang" else 420.0), _accent_color, mod, {"return_accel": 465.0, "accel_delay": 0.30, "max_accel_mult": 2.45})
		"nova_core":
			var base_a := float(_boss_attack_step) * 0.55
			for i in range(6):
				var ang := base_a + TAU * float(i) / 6.0
				_spawn_styled_bullet(global_position, Vector2.DOWN * 380.0, _accent_color if i % 2 == 0 else Color(1.0, 0.92, 0.45), "orbit_release", {"orbit_center": global_position, "orbit_anchor": self, "orbit_offset": Vector2.ZERO, "orbit_radius": 84.0, "orbit_angle": ang, "orbit_time": 0.42})

func _core_signature_special() -> void:
	if not is_inside_tree() or _is_fusing or _dead or get_tree().paused:
		return
	var m := _get_main()
	if m and (bool(m.get("_is_stage_clearing")) or bool(m.get("_is_stage_losing"))):
		return
	match _inner_core_style:
		"saw_core":
			for k in range(8):
				var ang := TAU * float(k) / 8.0 + 0.2
				_spawn_styled_bullet(global_position, Vector2(cos(ang), sin(ang)) * 390.0, _accent_color, "ricochet", {"bounces_left": 1})
		"helix_core":
			_spawn_styled_beam(Vector2(0, 28), 0.0, _accent_color, 0.18 if (_boss_attack_step % 2 == 0) else -0.18, 0.95, 0.72, 26.0)
		"cluster_core":
			for k in range(3):
				var vx := float(k - 1) * 140.0
				_spawn_styled_bullet(global_position + Vector2(0, 22), Vector2(vx, 345.0), Color(1.0, 0.65, 0.18), "cluster_split", {"split_time": 0.45, "split_count": 3})
		"eye_core":
			_spawn_styled_beam(Vector2(-30, 22), -0.26, _accent_color, 0.12, 0.95, 0.72, 24.0)
			_spawn_styled_beam(Vector2(30, 22), 0.26, _accent_color, -0.12, 0.95, 0.72, 24.0)
		"warp_core":
			for vx in [-165.0, 0.0, 165.0]:
				_spawn_styled_bullet(global_position + Vector2(0, 22), Vector2(vx, 450.0), _accent_color, "accelerating", {"accel_delay": 0.26, "max_accel_mult": 2.35})
		"nova_core":
			_spawn_styled_beam(Vector2(-38, 22), -0.28, Color(1.0, 0.88, 0.30), 0.20, 0.95, 0.75, 24.0)
			_spawn_styled_beam(Vector2(38, 22), 0.28, Color(1.0, 0.25, 0.50), -0.20, 0.95, 0.75, 24.0)

# Boss-specific firing profiles (Stages 5 & 10 keep classic defaults; 15+ escalate visually & mechanically)
func boss_shoot() -> void:
	var parent := get_parent()
	if bullet_scene and parent and get_tree().paused == false:
		_fire_signature_part1_burst()
		if _stage_tier_level >= 21:
			for sx in [-130.0, -45.0, 45.0, 130.0]:
				var b = bullet_scene.instantiate()
				b.global_position = global_position + Vector2(signf(sx) * 28.0, 30)
				b.velocity = Vector2(sx, 490.0)
				if b.has_method("set_bullet_color"):
					b.set_bullet_color(Color(1.0, 0.16, 0.62, 1.0))
				parent.add_child(b)
		else:
			for i in range(2):
				var b = bullet_scene.instantiate()
				b.global_position = global_position + Vector2(-40 if i == 0 else 40, 30)
				var side_dir = -80.0 if i == 0 else 80.0
				b.velocity = Vector2(side_dir, 480.0)
				parent.add_child(b)

func boss_spawn_meteor() -> void:
	var parent := get_parent()
	if parent and get_tree().paused == false:
		var meteor = _get_enemy_scene().instantiate()
		meteor.enemy_type = 3 if (_stage_tier_level >= 25 and is_in_group("enraged")) else 1
		meteor.position = global_position + Vector2(randf_range(-80.0, 80.0), 30)
		meteor.speed = randf_range(300.0, 450.0)
		parent.add_child(meteor)

func goliath_shoot() -> void:
	var parent := get_parent()
	if bullet_scene and parent and get_tree().paused == false:
		_fire_signature_part1_burst()
		var spread := [-190.0, -95.0, 0.0, 95.0, 190.0] if _stage_tier_level >= 25 else [-150.0, 0.0, 150.0]
		for side_x in spread:
			var b = bullet_scene.instantiate()
			b.global_position = global_position + Vector2(0, 30)
			b.velocity = Vector2(side_x, 480.0)
			if b.has_method("set_bullet_color"):
				b.set_bullet_color(Color(1.0, 0.8, 0.0, 1.0))
			parent.add_child(b)

func toggle_goliath_shield() -> void:
	if get_tree().paused == false:
		is_boss_shielded = !is_boss_shielded
		if is_boss_shielded:
			$Outline.default_color = Color(0.0, 0.94, 1.0, 1.0) # Glowing Cyan shield
			$Outline.width = 6.0
			_apply_glow_custom(Color(0.0, 0.94, 1.0, 0.55), $Outline.points, $Outline.scale)
			if _stage_tier_level >= 18:
				var m = _get_main()
				var v = m.get("vfx_manager") if m else null
				if v:
					v.spawn_expanding_ring(global_position, Color(0.0, 0.94, 1.0, 0.9), 24.0, 4.2, 0.28, 3.0)
			modulate = Color(2.0, 2.0, 2.0, 1.0)
			get_tree().create_timer(0.12).timeout.connect(func():
				if is_instance_valid(self):
					modulate = Color.WHITE
			)
			
			# Automatically drop shield after 1.8 seconds
			get_tree().create_timer(1.8).timeout.connect(func():
				if is_instance_valid(self):
					is_boss_shielded = false
					$Outline.default_color = Color(1.0, 0.8, 0.0, 1.0)
					$Outline.width = 2.2
					_apply_glow_custom(Color(1.0, 0.8, 0.0, 0.42), $Outline.points, $Outline.scale)
					_refresh_boss_hp_overlay()
			)
		_refresh_boss_hp_overlay()

func carrier_spawn_fighter() -> void:
	var parent := get_parent()
	if parent and get_tree().paused == false:
		var f = _get_enemy_scene().instantiate()
		f.enemy_type = 8 if (_stage_tier_level >= 28 and randf() < 0.5) else 4
		f.position = global_position + Vector2(randf_range(-100.0, 100.0), 30)
		f.speed = randf_range(160.0, 220.0)
		parent.add_child(f)

func carrier_shoot_homing() -> void:
	var parent := get_parent()
	if bullet_scene and parent and get_tree().paused == false:
		_fire_signature_part1_burst()
		var offsets := [-75.0, 0.0, 75.0] if _stage_tier_level >= 25 else [-60.0, 60.0]
		for ox in offsets:
			var b = bullet_scene.instantiate()
			b.global_position = global_position + Vector2(ox, 20)
			b.is_homing = true
			b.speed = 380.0
			if b.has_method("set_bullet_color"):
				b.set_bullet_color(Color(0.7, 0.25, 1.0, 1.0))
			parent.add_child(b)

func dreadnought_shoot_beam() -> void:
	var parent := get_parent()
	if parent and get_tree().paused == false:
		_fire_signature_part1_burst()
		var beam_scene = _get_beam_scene()
		if beam_scene:
			_dread_alt_beam = not _dread_alt_beam
			if _stage_tier_level >= 35 and _dread_alt_beam:
				for bx in [-105.0, 105.0]:
					var b = beam_scene.instantiate()
					var off_x := clampf(position.x + bx, 60.0, 660.0) - position.x
					b.position = global_position + Vector2(off_x, 40.0)
					if "anchor_node" in b:
						b.anchor_node = self
						b.anchor_offset = Vector2(off_x, 40.0)
					parent.add_child(b)
					_tracked_beams.append(b)
			else:
				var b = beam_scene.instantiate()
				b.position = global_position + Vector2(0.0, 40.0)
				if "anchor_node" in b:
					b.anchor_node = self
					b.anchor_offset = Vector2(0.0, 40.0)
				parent.add_child(b)
				_tracked_beams.append(b)

func dreadnought_radial_burst() -> void:
	var parent := get_parent()
	if bullet_scene and parent and get_tree().paused == false:
		var count := 10 if _stage_tier_level >= 28 else 8
		var rot_offset := fmod(time_elapsed * 0.7, TAU) if _stage_tier_level >= 28 else 0.0
		for i in range(count):
			var angle := rot_offset + float(i) * (TAU / float(count))
			var b = bullet_scene.instantiate()
			b.global_position = global_position + Vector2(0, 30)
			b.velocity = Vector2(cos(angle) * 400.0, sin(angle) * 400.0)
			if b.has_method("set_bullet_color"):
				b.set_bullet_color(Color(1.0, 0.4, 0.0, 1.0))
			parent.add_child(b)

func _core_vanguard_burst() -> void:
	var parent := get_parent()
	if bullet_scene and parent and get_tree().paused == false:
		for sx in [-170.0, -85.0, 0.0, 85.0, 170.0]:
			var b = bullet_scene.instantiate()
			b.global_position = global_position + Vector2(0, 22)
			b.velocity = Vector2(sx, 500.0)
			if b.has_method("set_bullet_color"):
				b.set_bullet_color(Color(1.0, 0.85, 0.35, 1.0))
			parent.add_child(b)

func _core_dread_nova() -> void:
	var parent := get_parent()
	if bullet_scene and parent and get_tree().paused == false:
		var count: int = 12
		var rot_offset: float = fmod(time_elapsed * 1.15, TAU)
		for i in range(count):
			var ang: float = rot_offset + float(i) * (TAU / float(count))
			var b = bullet_scene.instantiate()
			b.global_position = global_position + Vector2(0, 20)
			b.velocity = Vector2(cos(ang) * 415.0, sin(ang) * 415.0)
			if b.has_method("set_bullet_color"):
				b.set_bullet_color(Color(1.0, 0.82, 0.25, 1.0) if (i % 2 == 0) else Color(1.0, 0.22, 0.35, 1.0))
			parent.add_child(b)

func _on_screen_exited() -> void:
	# Keep bosses active until defeated
	if enemy_type != 5:
		queue_free()

func _on_area_entered(area: Area2D) -> void:
	if health <= 0 or _dead or _is_fusing:
		if _is_fusing and area.is_in_group("lasers"):
			area.call_deferred("queue_free")
		return
	if _emerge_invun_timer > 0.0:
		if area.is_in_group("lasers"):
			area.call_deferred("queue_free")
		return
	if area.is_in_group("lasers"):
		if area.has_meta("_hit_consumed"):
			return
		area.set_meta("_hit_consumed", true)
		var main_scene = _get_main()
		var vfx = main_scene.get("vfx_manager") if main_scene else null
		# Shield reflect block check (Boss shield, Triad-linked Stage 50 core lock & Aegis Sentinel barrier)
		var pending_l: int = int(main_scene.get("_triple_eject_pending")) if (main_scene and "_triple_eject_pending" in main_scene) else 0
		var triple_locked := (enemy_type == 5 and boss_part == 2 and is_triple_boss and (pending_l > 0 or not _find_living_triple_shells().is_empty()))
		if (enemy_type == 5 and (is_boss_shielded or triple_locked)) or (enemy_type == 10 and _sentinel_shield_active):
			area.call_deferred("queue_free")
			modulate = Color(0.0, 3.0, 3.0, 1.0)
			damage_flash_timer = 0.08
			if vfx:
				vfx.spawn_hit_sparks(area.global_position, Color(0.0, 0.95, 1.0, 1.0), 5)
				vfx.spawn_expanding_ring(area.global_position, Color(0.0, 0.95, 1.0, 0.8), 6.0, 2.2, 0.18, 2.0)
			return
			
		if vfx:
			vfx.spawn_hit_sparks(area.global_position, _accent_color, 4)
		area.call_deferred("queue_free")
		take_damage(1)
			
	elif area.is_in_group("player"):
		if area.has_method("take_damage"):
			area.take_damage()
		if enemy_type != 5:
			take_damage(9999) # Player collision destroys normal enemies immediately

func take_damage(amount: int = 1) -> void:
	if health <= 0 or _dead or _is_fusing:
		return # Already dead or converging into fusion
	var main_scene = _get_main()
	var vfx = main_scene.get("vfx_manager") if main_scene else null
	if enemy_type == 5 and boss_part == 2 and is_triple_boss:
		var pend_t: int = int(main_scene.get("_triple_eject_pending")) if (main_scene and "_triple_eject_pending" in main_scene) else 0
		if pend_t > 0 or not _find_living_triple_shells().is_empty():
			modulate = Color(0.0, 2.8, 2.8, 1.0)
			damage_flash_timer = 0.08
			if vfx:
				vfx.spawn_expanding_ring(global_position, Color(0.0, 0.95, 1.0, 0.8), 18.0, 3.0, 0.22, 2.2)
			return
	health -= amount
	
	# Impact white flashing + squash punch (preserve stealth fade alpha)
	var prev_a: float = modulate.a if enemy_type == 6 else 1.0
	modulate = Color(2.6, 2.6, 2.6, prev_a)
	damage_flash_timer = 0.08
	_punch_scale = 1.14
	
	# Sync Boss HP
	if enemy_type == 5:
		_refresh_boss_hp_overlay()
		if main_scene and main_scene.has_method("update_boss_health"):
			main_scene.update_boss_health(health, max_health)
			
		# RAGE PHASE
		if health <= max_health / 2 and not is_in_group("enraged"):
			add_to_group("enraged")
			speed *= 1.3
			_accent_color = Color(1.0, 0.1, 0.1, 1.0)
			
			# Flash Red Outline & Aura Corona
			$Outline.default_color = _accent_color
			_apply_glow_custom(Color(1.0, 0.0, 0.0, 0.5), $Outline.points, $Outline.scale)
			if _boss_aura_ring and is_instance_valid(_boss_aura_ring):
				_boss_aura_ring.default_color = Color(1.0, 0.82, 0.22, 0.88)
				_boss_aura_ring.width = 3.2

			# Increase fire rate of all timers
			for child in get_children():
				if child is Timer:
					child.wait_time *= 0.6

			# Quick camera shake + rage popup + high-stage shockwave
			if main_scene and "shake_intensity" in main_scene:
				main_scene.shake_intensity = 15.0
			if vfx:
				vfx.spawn_floating_text(global_position + Vector2(0, -40), "BOSS ENRAGED!", Color(1.0, 0.2, 0.25), 1.2)
				vfx.spawn_expanding_ring(global_position, Color(1.0, 0.1, 0.1, 0.9), 24.0, 4.5, 0.35, 3.5)
				if _stage_tier_level >= 15:
					vfx.spawn_shockwave(global_position, 0.036, 1.0)
					vfx.hit_stop(0.045, 0.15)
				
	if health <= 0:
		if enemy_type == 5 and boss_part == 1 and has_inner_core:
			_eject_inner_boss_core()
			return
		_dead = true
		if enemy_type == 5:
			_clear_charging_beams()
		if main_scene and main_scene.has_method("add_score"):
			var pts = 10
			match enemy_type:
				1: pts = 15
				2: pts = 30
				3: pts = 20
				4: pts = 25
				6: pts = 35 # Stealth Bomber
				7: pts = 20 # Mine
				8: pts = 30 # Drone
				9: pts = 40 # Orbital Lancer
				10: pts = 55 # Aegis Sentinel
				11: pts = 50 # Plasma Weaver
				12: pts = 65 # Rift Reaper
				5:
					# Scaled Boss Scores
					pts = 100 * boss_profile
			if is_elite and enemy_type != 5:
				pts *= 2
			if vfx and enemy_type != 5:
				pts = vfx.register_kill(global_position, pts, _accent_color)
				if is_elite:
					vfx.spawn_expanding_ring(global_position, Color(1.0, 0.85, 0.22, 0.92), 14.0, 3.8, 0.28, 2.8)
					vfx.spawn_hit_sparks(global_position, Color(1.0, 0.85, 0.22), 9)
					vfx.add_trauma(0.22)
			elif vfx and enemy_type == 5:
				vfx.spawn_floating_text(global_position, "BOSS DESTROYED!", _accent_color, 1.35)
			main_scene.add_score(pts)
		
		# Explosions particle burst + shock rings
		var parent := get_parent()
		if explosion_scene and parent:
			var explosion = explosion_scene.instantiate()
			explosion.global_position = global_position
			explosion.ring_color = _accent_color
			SoundManager.play("enemy_destroy")
			
		# If Boss, add dramatic explosion burst, hit-stop, shockwave, and trauma
			if enemy_type == 5:
				SoundManager.play("explosion")
				explosion.scale = Vector2(3.2, 3.2)
				if vfx:
					vfx.add_trauma(0.95)
					vfx.hit_stop(0.11, 0.08)
					vfx.spawn_shockwave(global_position, 0.048, 1.15)
					vfx.spawn_expanding_ring(global_position, _accent_color, 26.0, 7.2, 0.55, 4.5)
				elif main_scene and "shake_intensity" in main_scene:
					main_scene.shake_intensity = 35.0
				# Notify main for staggered multi-blast destruction sequence before queue_free
				if main_scene and main_scene.has_method("_spawn_boss_death_fireworks"):
					main_scene._spawn_boss_death_fireworks(global_position, _accent_color, is_in_group("final_boss"))
				for offset in [Vector2(-45, -40), Vector2(45, 40), Vector2(-45, 40), Vector2(45, -40)]:
					var ex = explosion_scene.instantiate()
					ex.global_position = global_position + offset
					ex.scale = Vector2(1.6, 1.6)
					ex.ring_color = _accent_color
					parent.call_deferred("add_child", ex)
			elif enemy_type == 2:
				explosion.scale = Vector2(1.8, 1.8)
				if vfx:
					vfx.add_trauma(0.24)
					vfx.hit_stop(0.032, 0.15)
			elif enemy_type == 7:
				if vfx:
					vfx.add_trauma(0.28)
					vfx.hit_stop(0.035, 0.15)
			elif enemy_type == 1:
				explosion.scale = Vector2(0.75, 0.75)
			parent.call_deferred("add_child", explosion)
		
		# Fragments split for Heavy
		if enemy_type == 2:
			spawn_fragments()
			
		# Detonation for Mines & Plasma Weaver shard burst
		if enemy_type == 7:
			trigger_mine_explosion()
		elif enemy_type == 11:
			_trigger_weaver_death_blossom()
		
		# Notify Boss dead (pass self so main verifies remaining live bosses accurately)
		if enemy_type == 5:
			if main_scene and main_scene.has_method("on_boss_defeated"):
				main_scene.on_boss_defeated(self)
				
		check_spawn_pickup()
		call_deferred("queue_free")

func _eject_inner_boss_core() -> void:
	if _dead:
		return
	_dead = true
	_clear_charging_beams()
	remove_from_group("enemies")
	set_deferred("monitoring", false)
	set_deferred("monitorable", false)
	if _boss_hp_root:
		_boss_hp_root.visible = false

	var main_scene = _get_main()
	var vfx = main_scene.get("vfx_manager") if main_scene else null
	var parent := get_parent()

	if main_scene and main_scene.has_method("add_score"):
		main_scene.add_score(100 * boss_profile)

	SoundManager.play("explosion", -2.5)
	if explosion_scene and parent:
		var blast = explosion_scene.instantiate()
		blast.global_position = global_position
		blast.scale = Vector2(2.6, 2.6)
		blast.ring_color = _accent_color
		parent.call_deferred("add_child", blast)

	# Fling 4 outer armor debris shards radially outward as inner core emerges from inside
	var fx_parent: Node = (vfx.get("_world_fx_layer") as Node) if vfx else parent
	if fx_parent:
		for k in range(4):
			var shard := Polygon2D.new()
			shard.polygon = PackedVector2Array([Vector2(-18, -8), Vector2(18, -8), Vector2(0, 14)])
			shard.color = Color(_accent_color.r, _accent_color.g, _accent_color.b, 0.85)
			shard.global_position = global_position
			var ang: float = TAU * float(k) / 4.0 + PI * 0.25
			shard.rotation = ang
			fx_parent.add_child(shard)
			var dest := global_position + Vector2(cos(ang), sin(ang)) * 280.0
			var sw := shard.create_tween().set_parallel(true)
			sw.tween_property(shard, "global_position", dest, 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			sw.tween_property(shard, "rotation", ang + randf_range(-3.0, 3.0), 0.55)
			sw.tween_property(shard, "modulate:a", 0.0, 0.55)
			sw.chain().tween_callback(shard.queue_free)

	var partner_already_core := is_twin_boss and _has_other_twin_shell_broken()
	var triple_shells_left := _find_living_triple_shells().size() if is_triple_boss else 0
	if vfx:
		vfx.add_trauma(0.82)
		vfx.hit_stop(0.085, 0.08)
		vfx.spawn_shockwave(global_position, 0.052, 1.15)
		vfx.spawn_expanding_ring(global_position, Color(1.0, 0.88, 0.35, 0.95), 24.0, 6.2, 0.44, 4.0)
		if is_triple_boss:
			if triple_shells_left > 0:
				vfx.spawn_floating_text(Vector2(360.0, clampf(global_position.y + 82.0, 220.0, 520.0)), "SUBSET CORE EXPOSED — BREAK TRIPLES!", Color(1.0, 0.86, 0.28), 1.18)
		elif not partner_already_core:
			var eject_txt := "CORE I EXPOSED — BREAK TWIN!" if is_twin_boss else "ARMOR SHATTERED — CORE EJECTED!"
			vfx.spawn_floating_text(Vector2(360.0, clampf(global_position.y + 82.0, 220.0, 520.0)), eject_txt, Color(1.0, 0.88, 0.3), 1.25)

	if parent:
		var inner = _get_enemy_scene().instantiate()
		inner.enemy_type = 5
		inner.boss_profile = boss_profile
		inner.boss_part = 2
		inner.has_inner_core = false
		inner.is_twin_boss = is_twin_boss
		inner.is_triple_boss = is_triple_boss
		inner.lane_home_x = lane_home_x
		inner.position = position
		if is_twin_boss:
			inner.boss_target_y = 268.0 if boss_target_y < 320.0 else 306.0
		elif is_triple_boss:
			inner.boss_target_y = 258.0 if boss_target_y < 305.0 else 296.0
		else:
			inner.boss_target_y = boss_target_y
		inner.is_boss_arrived = true
		inner.speed = speed * 1.3
		if is_triple_boss and main_scene and "_triple_eject_pending" in main_scene:
			main_scene._triple_eject_pending += 1
		parent.call_deferred("add_child", inner)

	call_deferred("queue_free")

func _has_other_twin_shell_broken() -> bool:
	return _find_living_twin_core() != null

func _find_living_twin_core() -> Area2D:
	if not is_inside_tree():
		return null
	for n in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(n) and n != self and not n.is_queued_for_deletion():
			if n.get("enemy_type") == 5 and int(n.get("boss_part")) == 2 and bool(n.get("is_twin_boss")):
				if int(n.get("health")) > 0 and not bool(n.get("_dead")) and not bool(n.get("_is_fusing")):
					return n as Area2D
	return null

func _begin_twin_fusion(partner: Area2D) -> void:
	if _is_fusing or _dead or not is_instance_valid(partner) or partner._is_fusing or partner._dead:
		return
	_is_fusing = true
	partner._is_fusing = true
	_fusion_partner = partner
	partner._fusion_partner = self
	_emerge_invun_timer = 1.2
	partner._emerge_invun_timer = 1.2

	for node_ref in [self, partner]:
		node_ref._clear_charging_beams()
		if node_ref._twin_link_line and is_instance_valid(node_ref._twin_link_line):
			node_ref._twin_link_line.queue_free()
			node_ref._twin_link_line = null
		for c in node_ref.get_children():
			if c is Timer:
				c.stop()
				c.queue_free()

	var main_scene = _get_main()
	var lvl_now: int = int(main_scene.current_level) if main_scene else _stage_tier_level
	var vfx = main_scene.get("vfx_manager") if main_scene else null
	var fusion_pos := Vector2(360.0, 290.0)

	var banner_txt := "TWIN INNER CORES CONVERGING!"
	var float_txt := "TWIN CORES JOINING!"
	var ring_col := Color(1.0, 0.88, 0.25, 0.92)
	var arc_col := Color(1.0, 0.92, 0.42, 0.98)
	match lvl_now:
		40:
			banner_txt = "CHRONO CORES SYNCHRONIZING!"
			float_txt = "CHRONO LOCK CONVERGENCE!"
			ring_col = Color(0.20, 0.95, 1.0, 0.95)
			arc_col = Color(1.0, 0.84, 0.22, 0.98)
		42:
			banner_txt = "ABYSSAL BROOD CORES MERGING!"
			float_txt = "SWARM ASSIMILATION!"
			ring_col = Color(0.78, 0.28, 1.0, 0.95)
			arc_col = Color(0.30, 1.0, 0.65, 0.98)
		44:
			banner_txt = "CYCLONE TURBINES IMPLODING!"
			float_txt = "CYCLONE SINGULARITY!"
			ring_col = Color(0.0, 0.95, 1.0, 0.96)
			arc_col = Color(1.0, 0.24, 0.56, 0.98)
		46:
			banner_txt = "HYDRA ACID CORES UNIFYING!"
			float_txt = "TRIPLE-CORE HYDRA GENESIS!"
			ring_col = Color(0.22, 1.0, 0.56, 0.96)
			arc_col = Color(1.0, 0.22, 0.72, 0.98)
		47:
			banner_txt = "FORGE CORES CHARGING ANVIL SLAM!"
			float_txt = "TECTONIC FORGE IMPACT!"
			ring_col = Color(1.0, 0.44, 0.10, 0.96)
			arc_col = Color(1.0, 0.86, 0.24, 0.98)
		48:
			banner_txt = "SOLAR-LUNAR ECLIPSE ALIGNING!"
			float_txt = "ECLIPSE SYZYGY ALIGNMENT!"
			ring_col = Color(0.76, 0.36, 1.0, 0.96)
			arc_col = Color(1.0, 0.82, 0.22, 0.98)
		49:
			banner_txt = "SERAPH CORES ASCENDING!"
			float_txt = "SERAPHIC ASCENSION!"
			ring_col = Color(1.0, 0.18, 0.36, 0.96)
			arc_col = Color(1.0, 0.92, 0.56, 0.98)

	if main_scene and main_scene.has_node("%BossNameLabel"):
		var f_name: String = main_scene.get_twin_fusion_boss_name(lvl_now) if main_scene.has_method("get_twin_fusion_boss_name") else "TWIN FUSION"
		main_scene.get_node("%BossNameLabel").text = "CONVERGING -> %s" % f_name
	if main_scene and main_scene.has_method("show_popup"):
		main_scene.show_popup(banner_txt)

	SoundManager.play("boss_entrance")
	if vfx:
		vfx.add_trauma(0.58)
		vfx.spawn_expanding_ring(fusion_pos, ring_col, 72.0, 0.4, 0.58, 3.6)
		vfx.spawn_expanding_ring(fusion_pos, arc_col, 32.0, 6.0, 0.46, 2.8)
		vfx.spawn_floating_text(Vector2(360.0, 355.0), float_txt, arc_col, 1.3)

	_fusion_arc = Line2D.new()
	_fusion_arc.width = 5.5
	_fusion_arc.material = _get_add_mat()
	_fusion_arc.default_color = arc_col
	_fusion_arc.z_index = 6
	add_child(_fusion_arc)

	var left_sign := -1.0 if global_position.x <= partner.global_position.x else 1.0
	var tw := create_tween()
	match lvl_now:
		40:
			# Clockwork counter-arc lock into center (0.62s total)
			var mid_a := fusion_pos + Vector2(left_sign * 95.0, -82.0)
			var mid_b := fusion_pos + Vector2(-left_sign * 95.0, 82.0)
			tw.set_parallel(true)
			tw.tween_property(self, "global_position", mid_a, 0.26).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
			tw.tween_property(partner, "global_position", mid_b, 0.26).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
			tw.chain().set_parallel(true)
			tw.tween_property(self, "global_position", fusion_pos, 0.36).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
			tw.tween_property(partner, "global_position", fusion_pos, 0.36).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
			tw.tween_property(self, "scale", Vector2(1.45, 1.45), 0.36)
			tw.tween_property(partner, "scale", Vector2(1.45, 1.45), 0.36)
		42:
			# Bioluminescent S-corkscrew swarm assimilation (0.62s total)
			var s_a := Vector2(360.0 + left_sign * 92.0, 215.0)
			var s_b := Vector2(360.0 - left_sign * 92.0, 355.0)
			tw.set_parallel(true)
			tw.tween_property(self, "global_position", s_a, 0.26).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw.tween_property(partner, "global_position", s_b, 0.26).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw.chain().set_parallel(true)
			tw.tween_property(self, "global_position", fusion_pos, 0.36).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
			tw.tween_property(partner, "global_position", fusion_pos, 0.36).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
			tw.tween_property(self, "scale", Vector2(1.5, 1.5), 0.36)
			tw.tween_property(partner, "scale", Vector2(1.5, 1.5), 0.36)
		44:
			# Tempest Cyclone outward slingshot -> fast center implosion (0.64s total)
			var w_a := Vector2(clampf(fusion_pos.x + left_sign * 215.0, 95.0, 625.0), 260.0)
			var w_b := Vector2(clampf(fusion_pos.x - left_sign * 215.0, 95.0, 625.0), 260.0)
			tw.set_parallel(true)
			tw.tween_property(self, "global_position", w_a, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw.tween_property(partner, "global_position", w_b, 0.18).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw.chain().set_parallel(true)
			tw.tween_property(self, "global_position", fusion_pos, 0.46).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
			tw.tween_property(partner, "global_position", fusion_pos, 0.46).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
			tw.tween_property(self, "scale", Vector2(1.4, 1.4), 0.46)
			tw.tween_property(partner, "scale", Vector2(1.4, 1.4), 0.46)
		46:
			# Hydra dual-crest rise -> converging triple-head dive (0.64s total)
			var h_a := Vector2(210.0 if left_sign < 0.0 else 510.0, 175.0)
			var h_b := Vector2(510.0 if left_sign < 0.0 else 210.0, 175.0)
			tw.set_parallel(true)
			tw.tween_property(self, "global_position", h_a, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw.tween_property(partner, "global_position", h_b, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw.chain().set_parallel(true)
			tw.tween_property(self, "global_position", fusion_pos, 0.42).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
			tw.tween_property(partner, "global_position", fusion_pos, 0.42).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
			tw.tween_property(self, "scale", Vector2(1.48, 1.48), 0.42)
			tw.tween_property(partner, "scale", Vector2(1.48, 1.48), 0.42)
		47:
			# Obsidian Anvil wide draw -> violent head-on forge slam (0.64s total)
			var f_a := Vector2(115.0 if left_sign < 0.0 else 605.0, 290.0)
			var f_b := Vector2(605.0 if left_sign < 0.0 else 115.0, 290.0)
			tw.set_parallel(true)
			tw.tween_property(self, "global_position", f_a, 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw.tween_property(partner, "global_position", f_b, 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw.tween_property(self, "modulate", Color(1.8, 1.2, 0.7, 1.0), 0.24)
			tw.tween_property(partner, "modulate", Color(1.8, 1.2, 0.7, 1.0), 0.24)
			tw.chain().set_parallel(true)
			tw.tween_property(self, "global_position", fusion_pos, 0.40).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
			tw.tween_property(partner, "global_position", fusion_pos, 0.40).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
			tw.tween_property(self, "scale", Vector2(1.55, 1.55), 0.40)
			tw.tween_property(partner, "scale", Vector2(1.55, 1.55), 0.40)
		48:
			# Solar-Lunar Eclipse Vertical Syzygy Axis -> Total Eclipse Crush (0.62s total)
			var e_a := Vector2(360.0, 195.0 if left_sign < 0.0 else 385.0)
			var e_b := Vector2(360.0, 385.0 if left_sign < 0.0 else 195.0)
			tw.set_parallel(true)
			tw.tween_property(self, "global_position", e_a, 0.26).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
			tw.tween_property(partner, "global_position", e_b, 0.26).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
			tw.chain().set_parallel(true)
			tw.tween_property(self, "global_position", fusion_pos, 0.36).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
			tw.tween_property(partner, "global_position", fusion_pos, 0.36).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
			tw.tween_property(self, "scale", Vector2(1.5, 1.5), 0.36)
			tw.tween_property(partner, "scale", Vector2(1.5, 1.5), 0.36)
		49:
			# Seraphic High Wing Spread -> Crown Dive Convergence (0.64s total)
			var s49_a := Vector2(150.0 if left_sign < 0.0 else 570.0, 190.0)
			var s49_b := Vector2(570.0 if left_sign < 0.0 else 150.0, 190.0)
			tw.set_parallel(true)
			tw.tween_property(self, "global_position", s49_a, 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw.tween_property(partner, "global_position", s49_b, 0.24).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
			tw.chain().set_parallel(true)
			tw.tween_property(self, "global_position", fusion_pos, 0.40).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
			tw.tween_property(partner, "global_position", fusion_pos, 0.40).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
			tw.tween_property(self, "scale", Vector2(1.55, 1.55), 0.40)
			tw.tween_property(partner, "scale", Vector2(1.55, 1.55), 0.40)
		_:
			tw.set_parallel(true)
			tw.tween_property(self, "global_position", fusion_pos, 0.62).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
			tw.tween_property(partner, "global_position", fusion_pos, 0.62).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
			tw.tween_property(self, "scale", Vector2(1.45, 1.45), 0.62)
			tw.tween_property(partner, "scale", Vector2(1.45, 1.45), 0.62)
	tw.chain().tween_callback(func(): _complete_twin_fusion(partner))

func _complete_twin_fusion(partner: Area2D) -> void:
	if _fusion_arc and is_instance_valid(_fusion_arc):
		_fusion_arc.queue_free()
		_fusion_arc = null

	var main_scene = _get_main()
	var parent := get_parent()
	if not is_inside_tree() or not main_scene or not parent:
		return
	if main_scene.current_state != main_scene.GameState.STATE_PLAYING or bool(main_scene.get("_is_stage_losing")) or bool(main_scene.get("_is_stage_clearing")):
		return

	_dead = true
	_clear_charging_beams()
	remove_from_group("enemies")
	set_deferred("monitoring", false)
	set_deferred("monitorable", false)
	if _boss_hp_root:
		_boss_hp_root.visible = false

	if is_instance_valid(partner):
		partner._dead = true
		partner.remove_from_group("enemies")
		partner.set_deferred("monitoring", false)
		partner.set_deferred("monitorable", false)
		if partner._boss_hp_root:
			partner._boss_hp_root.visible = false
		partner.call_deferred("queue_free")

	for b in get_tree().get_nodes_in_group("enemy_bullets"):
		if is_instance_valid(b):
			b.queue_free()

	var fusion_pos := Vector2(360.0, 290.0)
	var vfx = main_scene.get("vfx_manager")
	SoundManager.play("explosion")
	if explosion_scene:
		var blast := explosion_scene.instantiate()
		blast.global_position = fusion_pos
		blast.scale = Vector2(3.2, 3.2)
		blast.ring_color = Color(1.0, 0.88, 0.28, 1.0)
		parent.call_deferred("add_child", blast)
	if vfx:
		vfx.add_trauma(0.95)
		vfx.hit_stop(0.10, 0.08)
		vfx.spawn_shockwave(fusion_pos, 0.058, 1.2)
		vfx.spawn_expanding_ring(fusion_pos, Color(1.0, 0.88, 0.28, 0.98), 28.0, 9.0, 0.55, 4.5)

	if "active_bosses" in main_scene:
		main_scene.active_bosses = 1
	var fused := _get_fusion_scene().instantiate()
	fused.fusion_stage = int(main_scene.current_level)
	fused.position = fusion_pos
	parent.add_child(fused)

	call_deferred("queue_free")

func _begin_triple_fusion(cores: Array[Area2D]) -> void:
	if cores.size() < 2 or _is_fusing or _dead:
		return
	_fusion_group = cores.duplicate()
	for mbr in cores:
		if is_instance_valid(mbr):
			mbr._is_fusing = true
			mbr._triple_fusion_armed = false
			mbr._emerge_invun_timer = 1.4
			mbr._clear_charging_beams()
			if mbr._triple_shield_ring and is_instance_valid(mbr._triple_shield_ring):
				mbr._triple_shield_ring.visible = false
			if mbr._twin_link_line and is_instance_valid(mbr._twin_link_line):
				mbr._twin_link_line.queue_free()
				mbr._twin_link_line = null
			for c in mbr.get_children():
				if c is Timer:
					c.stop()
					c.queue_free()

	var main_scene = _get_main()
	var vfx = main_scene.get("vfx_manager") if main_scene else null
	var fusion_pos := Vector2(360.0, 300.0)
	var arc_col := Color(1.0, 0.86, 0.26, 0.98)

	if main_scene and main_scene.has_node("%BossNameLabel"):
		main_scene.get_node("%BossNameLabel").text = "TRIAD CONVERGENCE -> TRINITY HYPERION EMPEROR"
	if main_scene and main_scene.has_method("show_popup"):
		main_scene.show_popup("ALL %d SUBSET CORES UNIFYING!" % cores.size())

	SoundManager.play("boss_entrance")
	if vfx:
		vfx.add_trauma(0.72)
		vfx.spawn_expanding_ring(fusion_pos, Color(0.20, 0.95, 1.0, 0.95), 84.0, 0.5, 0.64, 4.0)
		vfx.spawn_expanding_ring(fusion_pos, Color(1.0, 0.20, 0.44, 0.95), 40.0, 7.0, 0.56, 3.4)
		vfx.spawn_floating_text(Vector2(360.0, 375.0), "TRIAD VERTEX TRANSFORMATION!", arc_col, 1.32)

	# Glowing central prism seed drawing inward laser beams from every core!
	var parent := get_parent()
	var triad_cols := [Color(0.20, 0.95, 1.0, 0.98), Color(1.0, 0.86, 0.24, 0.98), Color(1.0, 0.18, 0.44, 0.98)]
	_fusion_arc = Line2D.new()
	_fusion_arc.width = 5.5
	_fusion_arc.material = _get_add_mat()
	_fusion_arc.default_color = arc_col
	_fusion_arc.z_index = 6
	add_child(_fusion_arc)

	var seed_ring := Line2D.new()
	seed_ring.closed = true
	seed_ring.width = 3.2
	seed_ring.material = _get_add_mat()
	seed_ring.default_color = Color(1.0, 0.92, 0.45, 0.95)
	seed_ring.position = fusion_pos
	var spts := PackedVector2Array()
	for si in range(6):
		var a := TAU * float(si) / 6.0
		spts.append(Vector2(cos(a), sin(a)) * 22.0)
	seed_ring.points = spts
	if parent:
		parent.add_child(seed_ring)

	# Phase 1 (0.28s): Snap all surviving cores onto Sacred Triangle Vertices -> Phase 2 (0.40s): Spiral slam inward
	var tw := create_tween()
	tw.set_parallel(true)
	var n_cnt: int = cores.size()
	for i in range(n_cnt):
		var mbr := cores[i]
		if is_instance_valid(mbr):
			var tri_ang := -PI * 0.5 + TAU * float(i) / float(n_cnt)
			var tri_pt := fusion_pos + Vector2(cos(tri_ang), sin(tri_ang)) * 145.0
			tw.tween_property(mbr, "global_position", tri_pt, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw.tween_property(mbr, "modulate", triad_cols[i % 3] * 1.35, 0.28)
	tw.tween_property(seed_ring, "scale", Vector2(2.6, 2.6), 0.28)
	tw.tween_property(seed_ring, "rotation", PI, 0.28)
	tw.chain().set_parallel(true)
	for mbr in cores:
		if is_instance_valid(mbr):
			tw.tween_property(mbr, "global_position", fusion_pos, 0.40).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
			tw.tween_property(mbr, "scale", Vector2(1.7, 1.7), 0.40)
	tw.tween_property(seed_ring, "scale", Vector2(0.1, 0.1), 0.40)
	tw.chain().tween_callback(func():
		if is_instance_valid(seed_ring):
			seed_ring.queue_free()
		_complete_triple_fusion(cores)
	)

func _complete_triple_fusion(cores: Array[Area2D]) -> void:
	if _fusion_arc and is_instance_valid(_fusion_arc):
		_fusion_arc.queue_free()
		_fusion_arc = null

	var main_scene = _get_main()
	var parent := get_parent()
	if not is_inside_tree() or not main_scene or not parent:
		return
	if main_scene.current_state != main_scene.GameState.STATE_PLAYING or (main_scene.get("_is_stage_losing") == true) or (main_scene.get("_is_stage_clearing") == true):
		return

	for mbr in cores:
		if is_instance_valid(mbr):
			mbr._dead = true
			mbr.remove_from_group("enemies")
			mbr.set_deferred("monitoring", false)
			mbr.set_deferred("monitorable", false)
			if mbr._boss_hp_root:
				mbr._boss_hp_root.visible = false
			if mbr != self:
				mbr.call_deferred("queue_free")

	for b in get_tree().get_nodes_in_group("enemy_bullets"):
		if is_instance_valid(b):
			b.queue_free()

	var fusion_pos := Vector2(360.0, 300.0)
	var vfx = main_scene.get("vfx_manager")
	SoundManager.play("explosion")
	if explosion_scene:
		var blast := explosion_scene.instantiate()
		blast.global_position = fusion_pos
		blast.scale = Vector2(3.8, 3.8)
		blast.ring_color = Color(1.0, 0.86, 0.24, 1.0)
		parent.call_deferred("add_child", blast)
	if vfx:
		vfx.add_trauma(1.0)
		vfx.hit_stop(0.11, 0.08)
		vfx.spawn_shockwave(fusion_pos, 0.068, 1.4)
		vfx.spawn_expanding_ring(fusion_pos, Color(0.20, 0.95, 1.0, 0.95), 34.0, 10.5, 0.56, 4.8)
		vfx.spawn_expanding_ring(fusion_pos, Color(1.0, 0.86, 0.24, 0.98), 26.0, 8.0, 0.48, 3.8)

	if "active_bosses" in main_scene:
		main_scene.active_bosses = 1
	var trinity := _get_trinity_scene().instantiate()
	trinity.position = fusion_pos
	parent.add_child(trinity)

	call_deferred("queue_free")

func spawn_fragments() -> void:
	var parent := get_parent()
	if not parent:
		return
	var dirs := [-1.0, 0.0, 1.0] if _stage_tier_level >= 28 else [-1.0, 1.0]
	for side_dir in dirs:
		var frag = _get_enemy_scene().instantiate()
		frag.enemy_type = 0 # TYPE_NORMAL
		frag.position = position
		frag.velocity = Vector2(float(side_dir) * 135.0, speed * (1.22 if side_dir == 0.0 else 1.1))
		parent.call_deferred("add_child", frag)

func trigger_mine_explosion() -> void:
	var parent := get_parent()
	if bullet_scene and parent:
		# Spawn 8 bullets outward radially
		for i in range(8):
			var angle = i * (PI / 4.0)
			var b = bullet_scene.instantiate()
			b.global_position = global_position
			b.velocity = Vector2(cos(angle) * 350.0, sin(angle) * 350.0)
			if b.has_method("set_bullet_color"):
				b.set_bullet_color(Color(1.0, 0.15, 0.15, 1.0))
			parent.call_deferred("add_child", b)

func _trigger_weaver_death_blossom() -> void:
	var parent := get_parent()
	if bullet_scene and parent:
		for i in range(4):
			var angle: float = PI * 0.25 + float(i) * (PI * 0.5)
			var b = bullet_scene.instantiate()
			b.global_position = global_position
			b.velocity = Vector2(cos(angle) * 320.0, sin(angle) * 320.0)
			if b.has_method("set_bullet_color"):
				b.set_bullet_color(Color(0.92, 0.28, 1.0, 1.0))
			parent.call_deferred("add_child", b)

func check_spawn_pickup() -> void:
	var parent := get_parent()
	if not parent:
		return
	var main_scene = _get_main()
	var current_level = main_scene.current_level if main_scene and "current_level" in main_scene else 1
	
	var roll = randf()
	# Spawn chance scales from 12% to 25% max based on level
	var spawn_chance = min(0.25, 0.12 + (current_level * 0.005))
	
	if enemy_type == 5:
		spawn_chance = 1.0 # 100% chance on bosses
	elif is_elite:
		spawn_chance = maxf(spawn_chance, 0.55)
	
	if roll < spawn_chance:
		var pickup_scene = _get_pickup_scene()
		if pickup_scene:
			var pickup = pickup_scene.instantiate()
			pickup.global_position = global_position
			
			# Decide type: 35% shield, 20% heart, 35% weapon, 10% bomb
			var type_roll = randf()
			if type_roll < 0.35:
				pickup.pickup_type = 0 # SHIELD
			elif type_roll < 0.55 or current_level < 15:
				pickup.pickup_type = 1 # HEART
			elif type_roll < 0.9 or current_level < 20:
				pickup.pickup_type = 2 # WEAPON
			else:
				pickup.pickup_type = 3 # BOMB
				
			parent.call_deferred("add_child", pickup)

