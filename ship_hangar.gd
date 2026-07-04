extends Control

# ── Ship designs ────────────────────────────────────────────────────────
# Each design is a pure-data dictionary so the hangar can render any ship
# without touching gameplay. Nothing here is pushed into the actual game.
#
# polygons : [{ points, color, z }]
# lines    : [{ points, color, width, z }]
# boosters : [{ x, y, w }]   (flame anchor; palette from flame_base/core)
# scale            : overall ship size multiplier used by the playground
# bullet_shape     : "bolt" | "dart" | "diamond" | "orb" | "beam"
# bullet_width     : playground laser core thickness
# bullet_glow_width: playground laser glow bloom thickness
# explosion_color  : tint applied to target-destroy blasts in the playground
var SHIPS: Array = []

var current_index: int = 0
var _t: float = 0.0

var pivot: Node2D
var booster_nodes: Array = []

@onready var display_wrapper: Control = %HangarDisplayWrapper
@onready var name_label: Label = %HangarShipName
@onready var desc_label: Label = %HangarShipDesc
@onready var index_label: Label = %HangarIndexLabel


func _ready() -> void:
	_build_ships()
	pivot = Node2D.new()
	pivot.position = Vector2(180, 190)
	display_wrapper.add_child(pivot)


func get_ship_by_index(idx: int) -> Dictionary:
	idx = clampi(idx, 0, SHIPS.size() - 1)
	return SHIPS[idx]


func enter_hangar() -> void:
	current_index = clampi(current_index, 0, SHIPS.size() - 1)
	build_ship(current_index)


func prev_ship() -> void:
	current_index = (current_index - 1 + SHIPS.size()) % SHIPS.size()
	build_ship(current_index)


func next_ship() -> void:
	current_index = (current_index + 1) % SHIPS.size()
	build_ship(current_index)


func build_ship(idx: int) -> void:
	for c in pivot.get_children():
		c.queue_free()
	booster_nodes.clear()

	var design: Dictionary = SHIPS[idx]
	pivot.scale = Vector2.ONE * design.get("scale", 1.0)

	for poly in design["polygons"]:
		var p := Polygon2D.new()
		p.polygon = poly["points"]
		p.color = poly["color"]
		p.z_index = int(poly["z"])
		pivot.add_child(p)

	for ln in design["lines"]:
		var l := Line2D.new()
		l.points = ln["points"]
		l.default_color = ln["color"]
		l.width = float(ln["width"])
		l.z_index = int(ln["z"])
		pivot.add_child(l)

	var flame_base: Color = design["flame_base"]
	var flame_core: Color = design["flame_core"]
	for b in design["boosters"]:
		var main := Line2D.new()
		main.z_index = 5
		pivot.add_child(main)
		var core := Line2D.new()
		core.z_index = 6
		pivot.add_child(core)
		booster_nodes.append({
			"main": main, "core": core,
			"x": float(b["x"]), "y": float(b["y"]), "w": float(b["w"]),
			"base": flame_base, "core_c": flame_core
		})

	name_label.text = design["name"]
	desc_label.text = design["desc"]
	index_label.text = "%d / %d" % [idx + 1, SHIPS.size()]


func _process(delta: float) -> void:
	if not visible:
		return
	_t += delta
	if pivot:
		pivot.rotation = sin(_t * 1.2) * 0.12
		pivot.position = Vector2(180, 190 + sin(_t * 1.5) * 6.0)

	for b in booster_nodes:
		var flick := randf_range(0.7, 1.0)
		var x: float = b["x"]
		var y: float = b["y"]
		var w: float = b["w"]
		b["main"].points = PackedVector2Array([
			Vector2(x - w, y),
			Vector2(x, y + randf_range(14.0, 22.0) * flick),
			Vector2(x + w, y)
		])
		b["main"].width = w * 2.2
		b["main"].default_color = b["base"]
		b["core"].points = PackedVector2Array([
			Vector2(x - w * 0.5, y),
			Vector2(x, y + randf_range(10.0, 16.0) * flick),
			Vector2(x + w * 0.5, y)
		])
		b["core"].width = w * 1.2
		b["core"].default_color = b["core_c"]


# ── Design data ─────────────────────────────────────────────────────────
func _build_ships() -> void:
	SHIPS = [
		_falcon(), _viper(), _phantom(), _blaze(), _shard(),
		_wasp(), _titan(), _raptor(), _reaper(), _drifter()
	]


func _falcon() -> Dictionary:
	var body := PackedVector2Array([
		Vector2(0, -30), Vector2(-6, -18), Vector2(-10, -10), Vector2(-14, -4),
		Vector2(-12, 6), Vector2(-10, 14), Vector2(-6, 18), Vector2(0, 20),
		Vector2(6, 18), Vector2(10, 14), Vector2(12, 6), Vector2(14, -4),
		Vector2(10, -10), Vector2(6, -18)
	])
	var accent := Color(0, 1, 0.8, 1)
	return {
		"name": "NEON FALCON",
		"desc": "Standard-issue interceptor. Balanced teal hull with triple boosters. Reliable and swift.",
		"flame_base": Color(1.0, 0.45, 0.0, 0.85),
		"flame_core": Color(1.0, 0.9, 0.4, 0.92),
		"laser_color": Color(0.0, 0.94, 1.0, 1.0),
		"laser_glow": Color(0.0, 0.94, 1.0, 0.3),
		"laser_pattern": "triple",
		"fire_rate": 0.18,
		"trail_color": Color(0.0, 0.94, 1.0, 0.6),
		"special_name": "FLUX SHIELD",
		"special_desc": "Auto-pulse shield ring every 4s",
		"speed_mult": 1.0,
		"scale": 1.0,
		"bullet_shape": "bolt",
		"bullet_width": 3.0,
		"bullet_glow_width": 10.0,
		"explosion_color": Color(0.0, 0.94, 1.0, 1.0),
		"accent": accent,
		"polygons": [
			{"points": body, "color": Color(0.02, 0.15, 0.18, 1), "z": 0},
			{"points": PackedVector2Array([Vector2(-14, -4), Vector2(-26, 8), Vector2(-28, 14), Vector2(-22, 16), Vector2(-16, 12), Vector2(-12, 6)]), "color": Color(0.03, 0.2, 0.24, 1), "z": -1},
			{"points": PackedVector2Array([Vector2(14, -4), Vector2(26, 8), Vector2(28, 14), Vector2(22, 16), Vector2(16, 12), Vector2(12, 6)]), "color": Color(0.03, 0.2, 0.24, 1), "z": -1},
			{"points": PackedVector2Array([Vector2(0, -22), Vector2(-4, -10), Vector2(-3, -2), Vector2(0, 0), Vector2(3, -2), Vector2(4, -10)]), "color": Color(0, 0.85, 0.7, 0.45), "z": 2},
		],
		"lines": [
			{"points": body, "color": accent, "width": 2.0, "z": 4},
			{"points": PackedVector2Array([Vector2(-14, -4), Vector2(-26, 8), Vector2(-28, 14)]), "color": Color(0, 1, 0.8, 0.7), "width": 1.2, "z": 4},
			{"points": PackedVector2Array([Vector2(14, -4), Vector2(26, 8), Vector2(28, 14)]), "color": Color(0, 1, 0.8, 0.7), "width": 1.2, "z": 4},
			{"points": PackedVector2Array([Vector2(0, -30), Vector2(0, -22)]), "color": accent, "width": 1.5, "z": 3},
		],
		"boosters": [
			{"x": 0.0, "y": 18.0, "w": 3.0},
			{"x": -21.0, "y": 17.0, "w": 2.2},
			{"x": 21.0, "y": 17.0, "w": 2.2},
		],
	}


func _viper() -> Dictionary:
	var body := PackedVector2Array([
		Vector2(0, -22), Vector2(-5, -14), Vector2(-9, -2), Vector2(-10, 8),
		Vector2(-7, 16), Vector2(-3, 20), Vector2(3, 20), Vector2(7, 16),
		Vector2(10, 8), Vector2(9, -2), Vector2(5, -14)
	])
	var accent := Color(1.0, 0.18, 0.38, 1)
	return {
		"name": "CRIMSON VIPER",
		"desc": "Aggressive twin-prong hunter. Swept-forward claws and crimson plating. Strikes first.",
		"flame_base": Color(1.0, 0.1, 0.3, 0.88),
		"flame_core": Color(1.0, 0.6, 0.8, 0.95),
		"laser_color": Color(1.0, 0.15, 0.4, 1.0),
		"laser_glow": Color(1.0, 0.15, 0.4, 0.3),
		"laser_pattern": "burst",
		"fire_rate": 0.15,
		"trail_color": Color(1.0, 0.15, 0.4, 0.6),
		"special_name": "VENOM STRIKE",
		"special_desc": "Lasers pierce through enemies for 3s",
		"speed_mult": 1.15,
		"scale": 0.95,
		"bullet_shape": "dart",
		"bullet_width": 3.2,
		"bullet_glow_width": 8.0,
		"explosion_color": Color(1.0, 0.15, 0.4, 1.0),
		"accent": accent,
		"polygons": [
			{"points": body, "color": Color(0.18, 0.03, 0.06, 1), "z": 0},
			{"points": PackedVector2Array([Vector2(-3, -24), Vector2(-5, -36), Vector2(-1, -24)]), "color": Color(0.22, 0.04, 0.08, 1), "z": 1},
			{"points": PackedVector2Array([Vector2(3, -24), Vector2(5, -36), Vector2(1, -24)]), "color": Color(0.22, 0.04, 0.08, 1), "z": 1},
			{"points": PackedVector2Array([Vector2(-9, -2), Vector2(-22, -8), Vector2(-28, 2), Vector2(-22, 12), Vector2(-10, 8)]), "color": Color(0.14, 0.02, 0.05, 1), "z": -1},
			{"points": PackedVector2Array([Vector2(9, -2), Vector2(22, -8), Vector2(28, 2), Vector2(22, 12), Vector2(10, 8)]), "color": Color(0.14, 0.02, 0.05, 1), "z": -1},
			{"points": PackedVector2Array([Vector2(0, -16), Vector2(-3, -6), Vector2(0, -2), Vector2(3, -6)]), "color": Color(1.0, 0.3, 0.5, 0.5), "z": 2},
		],
		"lines": [
			{"points": body, "color": accent, "width": 2.0, "z": 4},
			{"points": PackedVector2Array([Vector2(-9, -2), Vector2(-22, -8), Vector2(-28, 2)]), "color": accent, "width": 1.2, "z": 4},
			{"points": PackedVector2Array([Vector2(9, -2), Vector2(22, -8), Vector2(28, 2)]), "color": accent, "width": 1.2, "z": 4},
			{"points": PackedVector2Array([Vector2(-3, -24), Vector2(-5, -36)]), "color": accent, "width": 1.5, "z": 3},
			{"points": PackedVector2Array([Vector2(3, -24), Vector2(5, -36)]), "color": accent, "width": 1.5, "z": 3},
		],
		"boosters": [
			{"x": 0.0, "y": 20.0, "w": 3.0},
			{"x": -20.0, "y": 14.0, "w": 2.0},
			{"x": 20.0, "y": 14.0, "w": 2.0},
		],
	}


func _phantom() -> Dictionary:
	var body := PackedVector2Array([
		Vector2(0, -28), Vector2(-10, -14), Vector2(-22, 4), Vector2(-28, 14),
		Vector2(-18, 18), Vector2(0, 16), Vector2(18, 18), Vector2(28, 14),
		Vector2(22, 4), Vector2(10, -14)
	])
	var accent := Color(0.66, 0.24, 1.0, 1)
	return {
		"name": "VOID PHANTOM",
		"desc": "Wide-bore stealth delta. Low-profile purple hull with a single oversized core drive.",
		"flame_base": Color(0.66, 0.24, 1.0, 0.85),
		"flame_core": Color(0.85, 0.7, 1.0, 0.95),
		"laser_color": Color(0.7, 0.2, 1.0, 1.0),
		"laser_glow": Color(0.7, 0.2, 1.0, 0.3),
		"laser_pattern": "wave",
		"fire_rate": 0.20,
		"trail_color": Color(0.7, 0.2, 1.0, 0.6),
		"special_name": "PHASE SHIFT",
		"special_desc": "Invisible + speed boost for 2s",
		"speed_mult": 0.95,
		"scale": 1.05,
		"bullet_shape": "diamond",
		"bullet_width": 2.5,
		"bullet_glow_width": 12.0,
		"explosion_color": Color(0.7, 0.2, 1.0, 1.0),
		"accent": accent,
		"polygons": [
			{"points": body, "color": Color(0.06, 0.03, 0.12, 1), "z": 0},
			{"points": PackedVector2Array([Vector2(0, -20), Vector2(-6, -6), Vector2(0, -2), Vector2(6, -6)]), "color": Color(0.5, 0.3, 0.9, 0.5), "z": 2},
			{"points": PackedVector2Array([Vector2(-22, 4), Vector2(-26, 12), Vector2(-18, 16), Vector2(-14, 8)]), "color": Color(0.1, 0.05, 0.18, 1), "z": -1},
			{"points": PackedVector2Array([Vector2(22, 4), Vector2(26, 12), Vector2(18, 16), Vector2(14, 8)]), "color": Color(0.1, 0.05, 0.18, 1), "z": -1},
		],
		"lines": [
			{"points": body, "color": accent, "width": 2.0, "z": 4},
			{"points": PackedVector2Array([Vector2(0, -28), Vector2(-22, 4), Vector2(-28, 14)]), "color": Color(0.66, 0.24, 1.0, 0.7), "width": 1.4, "z": 4},
			{"points": PackedVector2Array([Vector2(0, -28), Vector2(22, 4), Vector2(28, 14)]), "color": Color(0.66, 0.24, 1.0, 0.7), "width": 1.4, "z": 4},
			{"points": PackedVector2Array([Vector2(0, -28), Vector2(0, -20)]), "color": accent, "width": 1.5, "z": 3},
		],
		"boosters": [
			{"x": 0.0, "y": 18.0, "w": 3.6},
		],
	}


func _blaze() -> Dictionary:
	var body := PackedVector2Array([
		Vector2(0, -26), Vector2(-8, -18), Vector2(-14, -8), Vector2(-18, 2),
		Vector2(-16, 12), Vector2(-10, 18), Vector2(0, 20), Vector2(10, 18),
		Vector2(16, 12), Vector2(18, 2), Vector2(14, -8), Vector2(8, -18)
	])
	var accent := Color(1.0, 0.72, 0.1, 1)
	return {
		"name": "SOLAR BLAZE",
		"desc": "Heavy gold-plated cruiser. Twin armored nacelles and a tri-drive cluster. Built to soak hits.",
		"flame_base": Color(1.0, 0.55, 0.0, 0.88),
		"flame_core": Color(1.0, 0.95, 0.5, 0.95),
		"laser_color": Color(1.0, 0.85, 0.0, 1.0),
		"laser_glow": Color(1.0, 0.85, 0.0, 0.3),
		"laser_pattern": "spread",
		"fire_rate": 0.22,
		"trail_color": Color(1.0, 0.85, 0.0, 0.6),
		"special_name": "SOLAR FLARE",
		"special_desc": "Screen-wide flash damage every 5s",
		"speed_mult": 0.85,
		"scale": 1.2,
		"bullet_shape": "orb",
		"bullet_width": 4.0,
		"bullet_glow_width": 11.0,
		"explosion_color": Color(1.0, 0.85, 0.0, 1.0),
		"accent": accent,
		"polygons": [
			{"points": body, "color": Color(0.14, 0.1, 0.02, 1), "z": 0},
			{"points": PackedVector2Array([Vector2(-18, 2), Vector2(-30, 6), Vector2(-30, 16), Vector2(-20, 16), Vector2(-16, 12)]), "color": Color(0.1, 0.07, 0.02, 1), "z": -1},
			{"points": PackedVector2Array([Vector2(18, 2), Vector2(30, 6), Vector2(30, 16), Vector2(20, 16), Vector2(16, 12)]), "color": Color(0.1, 0.07, 0.02, 1), "z": -1},
			{"points": PackedVector2Array([Vector2(-22, 10), Vector2(-30, 10), Vector2(-30, 20), Vector2(-22, 20)]), "color": Color(0.05, 0.04, 0.01, 1), "z": 1},
			{"points": PackedVector2Array([Vector2(22, 10), Vector2(30, 10), Vector2(30, 20), Vector2(22, 20)]), "color": Color(0.05, 0.04, 0.01, 1), "z": 1},
			{"points": PackedVector2Array([Vector2(0, -20), Vector2(-5, -8), Vector2(0, -4), Vector2(5, -8)]), "color": Color(1.0, 0.8, 0.2, 0.5), "z": 2},
		],
		"lines": [
			{"points": body, "color": accent, "width": 2.0, "z": 4},
			{"points": PackedVector2Array([Vector2(-18, 2), Vector2(-30, 6), Vector2(-30, 16)]), "color": accent, "width": 1.2, "z": 4},
			{"points": PackedVector2Array([Vector2(18, 2), Vector2(30, 6), Vector2(30, 16)]), "color": accent, "width": 1.2, "z": 4},
			{"points": PackedVector2Array([Vector2(0, -26), Vector2(0, -20)]), "color": accent, "width": 1.5, "z": 3},
		],
		"boosters": [
			{"x": 0.0, "y": 20.0, "w": 2.5},
			{"x": -26.0, "y": 20.0, "w": 3.0},
			{"x": 26.0, "y": 20.0, "w": 3.0},
		],
	}


func _shard() -> Dictionary:
	var body := PackedVector2Array([
		Vector2(0, -34), Vector2(-3, -24), Vector2(-5, -10), Vector2(-6, 4),
		Vector2(-5, 14), Vector2(-2, 20), Vector2(2, 20), Vector2(5, 14),
		Vector2(6, 4), Vector2(5, -10), Vector2(3, -24)
	])
	var accent := Color(0.75, 0.95, 1.0, 1)
	return {
		"name": "ICE SHARD",
		"desc": "Needle-class interceptor. Razor-thin frost-blue frame built for pure speed and evasion.",
		"flame_base": Color(0.6, 0.9, 1.0, 0.85),
		"flame_core": Color(1.0, 1.0, 1.0, 0.95),
		"laser_color": Color(0.6, 0.95, 1.0, 1.0),
		"laser_glow": Color(0.6, 0.95, 1.0, 0.3),
		"laser_pattern": "single",
		"fire_rate": 0.12,
		"trail_color": Color(0.6, 0.95, 1.0, 0.6),
		"special_name": "FROST LANCE",
		"special_desc": "Long-range piercing beam",
		"speed_mult": 1.25,
		"scale": 0.85,
		"bullet_shape": "beam",
		"bullet_width": 2.0,
		"bullet_glow_width": 9.0,
		"explosion_color": Color(0.6, 0.95, 1.0, 1.0),
		"accent": accent,
		"polygons": [
			{"points": body, "color": Color(0.05, 0.16, 0.2, 1), "z": 0},
			{"points": PackedVector2Array([Vector2(-6, 4), Vector2(-16, 8), Vector2(-12, 14), Vector2(-5, 14)]), "color": Color(0.07, 0.2, 0.25, 1), "z": -1},
			{"points": PackedVector2Array([Vector2(6, 4), Vector2(16, 8), Vector2(12, 14), Vector2(5, 14)]), "color": Color(0.07, 0.2, 0.25, 1), "z": -1},
			{"points": PackedVector2Array([Vector2(0, -26), Vector2(-2, -14), Vector2(0, -10), Vector2(2, -14)]), "color": Color(0.8, 0.97, 1.0, 0.5), "z": 2},
		],
		"lines": [
			{"points": body, "color": accent, "width": 1.8, "z": 4},
			{"points": PackedVector2Array([Vector2(-6, 4), Vector2(-16, 8), Vector2(-12, 14)]), "color": Color(0.75, 0.95, 1.0, 0.7), "width": 1.2, "z": 4},
			{"points": PackedVector2Array([Vector2(6, 4), Vector2(16, 8), Vector2(12, 14)]), "color": Color(0.75, 0.95, 1.0, 0.7), "width": 1.2, "z": 4},
			{"points": PackedVector2Array([Vector2(0, -34), Vector2(0, -26)]), "color": accent, "width": 1.5, "z": 3},
		],
		"boosters": [
			{"x": 0.0, "y": 20.0, "w": 2.5},
		],
	}


func _wasp() -> Dictionary:
	var body := PackedVector2Array([
		Vector2(0, -26), Vector2(-4, -16), Vector2(-7, -6), Vector2(-6, 4),
		Vector2(-4, 12), Vector2(-2, 20), Vector2(0, 26), Vector2(2, 20),
		Vector2(4, 12), Vector2(6, 4), Vector2(7, -6), Vector2(4, -16)
	])
	var accent := Color(0.3, 1.0, 0.35, 1)
	return {
		"name": "EMERALD WASP",
		"desc": "Tiny stinger-class scout. Segmented green hull with a needle tail. Built for speed, not comfort.",
		"flame_base": Color(0.3, 1.0, 0.35, 0.85),
		"flame_core": Color(0.8, 1.0, 0.6, 0.95),
		"laser_color": Color(0.35, 1.0, 0.4, 1.0),
		"laser_glow": Color(0.35, 1.0, 0.4, 0.3),
		"laser_pattern": "triple",
		"fire_rate": 0.10,
		"trail_color": Color(0.35, 1.0, 0.4, 0.6),
		"special_name": "SWARM VOLLEY",
		"special_desc": "Rapid stinger barrage — 8 darts in a fan",
		"speed_mult": 1.3,
		"scale": 0.8,
		"bullet_shape": "dart",
		"bullet_width": 2.2,
		"bullet_glow_width": 7.0,
		"explosion_color": Color(0.35, 1.0, 0.4, 1.0),
		"accent": accent,
		"polygons": [
			{"points": body, "color": Color(0.02, 0.1, 0.03, 1), "z": 0},
			{"points": PackedVector2Array([Vector2(-6, -2), Vector2(-20, 4), Vector2(-18, 10), Vector2(-6, 8)]), "color": Color(0.03, 0.16, 0.05, 1), "z": -1},
			{"points": PackedVector2Array([Vector2(6, -2), Vector2(20, 4), Vector2(18, 10), Vector2(6, 8)]), "color": Color(0.03, 0.16, 0.05, 1), "z": -1},
			{"points": PackedVector2Array([Vector2(0, -18), Vector2(-3, -10), Vector2(0, -6), Vector2(3, -10)]), "color": Color(0.5, 1.0, 0.6, 0.5), "z": 2},
		],
		"lines": [
			{"points": body, "color": accent, "width": 1.6, "z": 4},
			{"points": PackedVector2Array([Vector2(-6, -2), Vector2(-20, 4), Vector2(-18, 10)]), "color": accent, "width": 1.0, "z": 4},
			{"points": PackedVector2Array([Vector2(6, -2), Vector2(20, 4), Vector2(18, 10)]), "color": accent, "width": 1.0, "z": 4},
			{"points": PackedVector2Array([Vector2(0, -26), Vector2(0, -18)]), "color": accent, "width": 1.2, "z": 3},
		],
		"boosters": [
			{"x": 0.0, "y": 26.0, "w": 2.2},
		],
	}


func _titan() -> Dictionary:
	var body := PackedVector2Array([
		Vector2(0, -24), Vector2(-14, -14), Vector2(-22, -2), Vector2(-24, 10),
		Vector2(-16, 20), Vector2(0, 24), Vector2(16, 20), Vector2(24, 10),
		Vector2(22, -2), Vector2(14, -14)
	])
	var accent := Color(1.0, 0.2, 0.85, 1)
	return {
		"name": "PLASMA TITAN",
		"desc": "Hulking siege cruiser. Hex-armored magenta plating around a triple plasma drive. Slow but devastating.",
		"flame_base": Color(1.0, 0.3, 0.8, 0.85),
		"flame_core": Color(1.0, 0.75, 0.95, 0.95),
		"laser_color": Color(1.0, 0.25, 0.85, 1.0),
		"laser_glow": Color(1.0, 0.25, 0.85, 0.3),
		"laser_pattern": "spread",
		"fire_rate": 0.26,
		"trail_color": Color(1.0, 0.25, 0.85, 0.6),
		"special_name": "PLASMA NOVA",
		"special_desc": "Expanding shockwave nova clears nearby targets",
		"speed_mult": 0.75,
		"scale": 1.3,
		"bullet_shape": "orb",
		"bullet_width": 5.0,
		"bullet_glow_width": 13.0,
		"explosion_color": Color(1.0, 0.25, 0.85, 1.0),
		"accent": accent,
		"polygons": [
			{"points": body, "color": Color(0.14, 0.02, 0.12, 1), "z": 0},
			{"points": PackedVector2Array([Vector2(-22, -2), Vector2(-34, 2), Vector2(-34, 16), Vector2(-24, 18), Vector2(-20, 10)]), "color": Color(0.1, 0.02, 0.09, 1), "z": -1},
			{"points": PackedVector2Array([Vector2(22, -2), Vector2(34, 2), Vector2(34, 16), Vector2(24, 18), Vector2(20, 10)]), "color": Color(0.1, 0.02, 0.09, 1), "z": -1},
			{"points": PackedVector2Array([Vector2(0, -16), Vector2(-7, -2), Vector2(0, 4), Vector2(7, -2)]), "color": Color(1.0, 0.5, 0.9, 0.5), "z": 2},
		],
		"lines": [
			{"points": body, "color": accent, "width": 2.2, "z": 4},
			{"points": PackedVector2Array([Vector2(-22, -2), Vector2(-34, 2), Vector2(-34, 16)]), "color": accent, "width": 1.3, "z": 4},
			{"points": PackedVector2Array([Vector2(22, -2), Vector2(34, 2), Vector2(34, 16)]), "color": accent, "width": 1.3, "z": 4},
			{"points": PackedVector2Array([Vector2(0, -24), Vector2(0, -16)]), "color": accent, "width": 1.6, "z": 3},
		],
		"boosters": [
			{"x": 0.0, "y": 22.0, "w": 4.0},
			{"x": -28.0, "y": 18.0, "w": 3.2},
			{"x": 28.0, "y": 18.0, "w": 3.2},
		],
	}


func _raptor() -> Dictionary:
	var body := PackedVector2Array([
		Vector2(0, -30), Vector2(-5, -20), Vector2(-8, -8), Vector2(-9, 4),
		Vector2(-7, 14), Vector2(-3, 20), Vector2(0, 18), Vector2(3, 20),
		Vector2(7, 14), Vector2(9, 4), Vector2(8, -8), Vector2(5, -20)
	])
	var accent := Color(0.25, 0.8, 1.0, 1)
	return {
		"name": "STORM RAPTOR",
		"desc": "Talon-winged electric raptor. Jagged blue plating crackles with stored charge. Strikes in bursts.",
		"flame_base": Color(0.2, 0.7, 1.0, 0.85),
		"flame_core": Color(0.9, 0.95, 1.0, 0.95),
		"laser_color": Color(0.3, 0.8, 1.0, 1.0),
		"laser_glow": Color(0.3, 0.8, 1.0, 0.35),
		"laser_pattern": "burst",
		"fire_rate": 0.14,
		"trail_color": Color(0.3, 0.8, 1.0, 0.6),
		"special_name": "CHAIN LIGHTNING",
		"special_desc": "Lightning arcs jump between all targets on screen",
		"speed_mult": 1.1,
		"scale": 1.0,
		"bullet_shape": "bolt",
		"bullet_width": 3.0,
		"bullet_glow_width": 14.0,
		"explosion_color": Color(0.3, 0.8, 1.0, 1.0),
		"accent": accent,
		"polygons": [
			{"points": body, "color": Color(0.03, 0.08, 0.14, 1), "z": 0},
			{"points": PackedVector2Array([Vector2(-8, -8), Vector2(-24, -14), Vector2(-28, -6), Vector2(-20, 0), Vector2(-24, 6), Vector2(-16, 8), Vector2(-9, 4)]), "color": Color(0.04, 0.12, 0.2, 1), "z": -1},
			{"points": PackedVector2Array([Vector2(8, -8), Vector2(24, -14), Vector2(28, -6), Vector2(20, 0), Vector2(24, 6), Vector2(16, 8), Vector2(9, 4)]), "color": Color(0.04, 0.12, 0.2, 1), "z": -1},
			{"points": PackedVector2Array([Vector2(0, -14), Vector2(-4, -4), Vector2(0, 0), Vector2(4, -4)]), "color": Color(0.6, 0.9, 1.0, 0.5), "z": 2},
		],
		"lines": [
			{"points": body, "color": accent, "width": 2.0, "z": 4},
			{"points": PackedVector2Array([Vector2(-8, -8), Vector2(-24, -14), Vector2(-28, -6)]), "color": Color(1.0, 0.95, 0.4, 0.7), "width": 1.2, "z": 4},
			{"points": PackedVector2Array([Vector2(8, -8), Vector2(24, -14), Vector2(28, -6)]), "color": Color(1.0, 0.95, 0.4, 0.7), "width": 1.2, "z": 4},
			{"points": PackedVector2Array([Vector2(0, -30), Vector2(0, -14)]), "color": accent, "width": 1.5, "z": 3},
		],
		"boosters": [
			{"x": 0.0, "y": 20.0, "w": 3.0},
			{"x": -6.0, "y": 26.0, "w": 1.8},
			{"x": 6.0, "y": 26.0, "w": 1.8},
		],
	}


func _reaper() -> Dictionary:
	var body := PackedVector2Array([
		Vector2(0, -28), Vector2(-6, -16), Vector2(-9, -4), Vector2(-8, 8),
		Vector2(-4, 18), Vector2(0, 22), Vector2(4, 18), Vector2(8, 8),
		Vector2(9, -4), Vector2(6, -16)
	])
	var accent := Color(0.9, 0.1, 0.15, 1)
	return {
		"name": "OBSIDIAN REAPER",
		"desc": "Black scythe-hull hunter with curved blade wings and a smoldering red core. Feared in close quarters.",
		"flame_base": Color(0.8, 0.05, 0.1, 0.85),
		"flame_core": Color(1.0, 0.5, 0.3, 0.9),
		"laser_color": Color(0.95, 0.15, 0.2, 1.0),
		"laser_glow": Color(0.95, 0.15, 0.2, 0.3),
		"laser_pattern": "wave",
		"fire_rate": 0.19,
		"trail_color": Color(0.95, 0.15, 0.2, 0.6),
		"special_name": "SOUL HARVEST",
		"special_desc": "Dark pulse consumes all nearby targets",
		"speed_mult": 1.0,
		"scale": 1.1,
		"bullet_shape": "diamond",
		"bullet_width": 3.5,
		"bullet_glow_width": 10.0,
		"explosion_color": Color(0.9, 0.1, 0.15, 1.0),
		"accent": accent,
		"polygons": [
			{"points": body, "color": Color(0.03, 0.02, 0.03, 1), "z": 0},
			{"points": PackedVector2Array([Vector2(-9, -4), Vector2(-26, -10), Vector2(-34, 4), Vector2(-28, 14), Vector2(-16, 10), Vector2(-8, 8)]), "color": Color(0.05, 0.02, 0.04, 1), "z": -1},
			{"points": PackedVector2Array([Vector2(9, -4), Vector2(26, -10), Vector2(34, 4), Vector2(28, 14), Vector2(16, 10), Vector2(8, 8)]), "color": Color(0.05, 0.02, 0.04, 1), "z": -1},
			{"points": PackedVector2Array([Vector2(0, -18), Vector2(-4, -6), Vector2(0, -2), Vector2(4, -6)]), "color": Color(1.0, 0.3, 0.2, 0.5), "z": 2},
		],
		"lines": [
			{"points": body, "color": accent, "width": 2.0, "z": 4},
			{"points": PackedVector2Array([Vector2(-9, -4), Vector2(-26, -10), Vector2(-34, 4)]), "color": accent, "width": 1.3, "z": 4},
			{"points": PackedVector2Array([Vector2(9, -4), Vector2(26, -10), Vector2(34, 4)]), "color": accent, "width": 1.3, "z": 4},
			{"points": PackedVector2Array([Vector2(0, -28), Vector2(0, -18)]), "color": accent, "width": 1.5, "z": 3},
		],
		"boosters": [
			{"x": 0.0, "y": 20.0, "w": 3.2},
			{"x": -30.0, "y": 10.0, "w": 2.0},
			{"x": 30.0, "y": 10.0, "w": 2.0},
		],
	}


func _drifter() -> Dictionary:
	var body := PackedVector2Array([
		Vector2(0, -32), Vector2(-4, -22), Vector2(-7, -10), Vector2(-8, 2),
		Vector2(-6, 12), Vector2(-3, 20), Vector2(0, 24), Vector2(3, 20),
		Vector2(6, 12), Vector2(8, 2), Vector2(7, -10), Vector2(4, -22)
	])
	var accent := Color(0.9, 0.95, 1.0, 1)
	return {
		"name": "AURORA DRIFTER",
		"desc": "Crystalline prism-hull glider. Faceted rainbow plating refracts light along its slender frame.",
		"flame_base": Color(0.6, 0.4, 1.0, 0.85),
		"flame_core": Color(1.0, 1.0, 1.0, 0.95),
		"laser_color": Color(0.85, 0.9, 1.0, 1.0),
		"laser_glow": Color(0.8, 0.6, 1.0, 0.35),
		"laser_pattern": "single",
		"fire_rate": 0.10,
		"trail_color": Color(0.8, 0.6, 1.0, 0.6),
		"special_name": "PRISM BEAM",
		"special_desc": "Wide rainbow beam pierces the entire lane",
		"speed_mult": 1.2,
		"scale": 0.9,
		"bullet_shape": "beam",
		"bullet_width": 2.8,
		"bullet_glow_width": 16.0,
		"explosion_color": Color(0.85, 0.7, 1.0, 1.0),
		"accent": accent,
		"polygons": [
			{"points": body, "color": Color(0.08, 0.06, 0.14, 1), "z": 0},
			{"points": PackedVector2Array([Vector2(-7, -10), Vector2(-14, -4), Vector2(-8, 2), Vector2(-6, -4)]), "color": Color(0.6, 0.3, 1.0, 0.5), "z": -1},
			{"points": PackedVector2Array([Vector2(7, -10), Vector2(14, -4), Vector2(8, 2), Vector2(6, -4)]), "color": Color(0.3, 0.9, 1.0, 0.5), "z": -1},
			{"points": PackedVector2Array([Vector2(0, -26), Vector2(-3, -16), Vector2(0, -12), Vector2(3, -16)]), "color": Color(1.0, 0.5, 0.9, 0.5), "z": 2},
		],
		"lines": [
			{"points": body, "color": accent, "width": 1.6, "z": 4},
			{"points": PackedVector2Array([Vector2(-7, -10), Vector2(-14, -4), Vector2(-8, 2)]), "color": Color(0.6, 0.3, 1.0, 0.8), "width": 1.0, "z": 4},
			{"points": PackedVector2Array([Vector2(7, -10), Vector2(14, -4), Vector2(8, 2)]), "color": Color(0.3, 0.9, 1.0, 0.8), "width": 1.0, "z": 4},
			{"points": PackedVector2Array([Vector2(0, -32), Vector2(0, -26)]), "color": accent, "width": 1.3, "z": 3},
		],
		"boosters": [
			{"x": 0.0, "y": 24.0, "w": 2.6},
		],
	}
