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


var stats_grid: GridContainer
var bg_overlay: Control
var time_passed: float = 0.0

func _ready() -> void:
	_build_ships()
	pivot = Node2D.new()
	pivot.position = Vector2(180, 150) # Moved up to make room for stats
	display_wrapper.add_child(pivot)

	# Build Stats Grid
	stats_grid = GridContainer.new()
	stats_grid.columns = 2
	stats_grid.add_theme_constant_override("h_separation", 16)
	stats_grid.add_theme_constant_override("v_separation", 8)
	var vbox = desc_label.get_parent()
	vbox.add_child(stats_grid)
	vbox.move_child(stats_grid, desc_label.get_index() + 1)
	
	# Enhance title
	var title = get_node_or_null("VBox/Title")
	if title:
		title.add_theme_font_size_override("font_size", 52)
		title.add_theme_constant_override("outline_size", 12)
		
	# Add dynamic glowing background
	var overlay_node = get_node_or_null("Overlay")
	if overlay_node:
		bg_overlay = Control.new()
		bg_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bg_overlay.set_anchors_preset(PRESET_FULL_RECT)
		overlay_node.add_child(bg_overlay)
		bg_overlay.draw.connect(_draw_bg)

	var equip_btn = get_node_or_null("%EquipShipBtn")
	if equip_btn:
		equip_btn.pressed.connect(_on_equip_btn_pressed)

func _draw_bg() -> void:
	if not bg_overlay: return
	var rect = bg_overlay.get_rect()
	var d = SHIPS[current_index]
	var c: Color = d.get("accent", Color(0, 1, 1))
	
	# Draw glowing grid lines
	var step = 60
	for x in range(0, int(rect.size.x), step):
		var alpha = 0.15 + sin(time_passed * 2.0 + x * 0.05) * 0.1
		bg_overlay.draw_line(Vector2(x, 0), Vector2(x, rect.size.y), Color(c.r, c.g, c.b, alpha), 1.0)
	for y in range(0, int(rect.size.y), step):
		var alpha = 0.15 + cos(time_passed * 1.5 + y * 0.05) * 0.1
		bg_overlay.draw_line(Vector2(0, y), Vector2(rect.size.x, y), Color(c.r, c.g, c.b, alpha), 1.0)
		
	# Draw glowing orb in center
	bg_overlay.draw_circle(Vector2(rect.size.x/2, rect.size.y/2 - 100), 300, Color(c.r, c.g, c.b, 0.04 + sin(time_passed)*0.015))

const UNLOCK_LEVELS = [1, 5, 10, 15, 20, 25, 30, 35, 40, 45]

func _get_main() -> Node:
	var n = get_parent()
	while n:
		if "max_unlocked_level" in n:
			return n
		n = n.get_parent()
	if is_inside_tree() and get_tree() and get_tree().current_scene:
		return get_tree().current_scene
	return null

func is_ship_unlocked(idx: int) -> bool:
	if idx < 0 or idx >= UNLOCK_LEVELS.size():
		return false
	var main_scene = _get_main()
	var player_max = main_scene.max_unlocked_level if main_scene and "max_unlocked_level" in main_scene else 1
	return player_max >= UNLOCK_LEVELS[idx]

func get_ship_by_index(idx: int) -> Dictionary:
	if SHIPS.is_empty():
		_build_ships()
	idx = clampi(idx, 0, SHIPS.size() - 1)
	return SHIPS[idx]

func enter_hangar() -> void:
	var main_scene = _get_main()
	if main_scene and "equipped_ship_index" in main_scene:
		current_index = clampi(main_scene.equipped_ship_index, 0, SHIPS.size() - 1)
	else:
		current_index = clampi(current_index, 0, SHIPS.size() - 1)
	build_ship(current_index)

func prev_ship() -> void:
	current_index = (current_index - 1 + SHIPS.size()) % SHIPS.size()
	build_ship(current_index)

func next_ship() -> void:
	current_index = (current_index + 1) % SHIPS.size()
	build_ship(current_index)

func _on_equip_btn_pressed() -> void:
	var main_scene = _get_main()
	if main_scene and main_scene.has_method("equip_ship"):
		main_scene.equip_ship(current_index)
		SoundManager.play("pickup_shield")
		build_ship(current_index)

func build_ship(idx: int) -> void:
	for c in pivot.get_children():
		c.queue_free()
	booster_nodes.clear()

	var design: Dictionary = SHIPS[idx]
	var c_accent: Color = design.get("accent", Color(0,1,1))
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
	name_label.add_theme_color_override("font_color", c_accent)
	name_label.add_theme_color_override("font_outline_color", c_accent * Color(0.3,0.3,0.3,1))
	desc_label.text = design["desc"]
	index_label.text = "%d / %d" % [idx + 1, SHIPS.size()]
	
	# Update Title Color
	var title = get_node_or_null("VBox/Title")
	if title:
		title.add_theme_color_override("font_color", c_accent * 1.2)
		title.add_theme_color_override("font_outline_color", c_accent * Color(0.4, 0.4, 0.4, 1.0))
		
	# Rebuild stats with glassmorphic stat chips
	for child in stats_grid.get_children():
		child.queue_free()
		
	var make_stat = func(lbl: String, val: String, color: Color):
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var cs := StyleBoxFlat.new()
		cs.bg_color = Color(0.02, 0.035, 0.075, 0.72)
		cs.border_width_left = 2
		cs.border_color = Color(color.r, color.g, color.b, 0.75)
		cs.set_corner_radius_all(8)
		cs.content_margin_left = 10
		cs.content_margin_right = 10
		cs.content_margin_top = 6
		cs.content_margin_bottom = 6
		card.add_theme_stylebox_override("panel", cs)

		var vb := VBoxContainer.new()
		vb.add_theme_constant_override("separation", 2)
		card.add_child(vb)

		var nl := Label.new()
		nl.text = lbl
		nl.add_theme_color_override("font_color", Color(0.6, 0.72, 0.85, 0.85))
		nl.add_theme_font_size_override("font_size", 11)
		var vl := Label.new()
		vl.text = val
		vl.add_theme_color_override("font_color", color)
		vl.add_theme_font_size_override("font_size", 15)
		vb.add_child(nl)
		vb.add_child(vl)
		stats_grid.add_child(card)
		
	make_stat.call("SPEED", str(design.get("speed_mult", 1.0)) + "x", c_accent)
	make_stat.call("FIRE RATE", str(design.get("fire_rate", 0.2)) + "s", c_accent)
	make_stat.call("WEAPON", str(design.get("laser_pattern", "")).to_upper(), design.get("laser_color", c_accent))
	make_stat.call("SPECIAL", str(design.get("special_name", "")), Color(1, 0.85, 0.3))

	# Update Equip Button State
	var equip_btn = get_node_or_null("%EquipShipBtn")
	if equip_btn:
		var main_scene = _get_main()
		var player_max = main_scene.max_unlocked_level if main_scene and "max_unlocked_level" in main_scene else 1
		var equipped_idx = main_scene.equipped_ship_index if main_scene and "equipped_ship_index" in main_scene else 0
		var req_lvl = UNLOCK_LEVELS[idx]
		
		if player_max < req_lvl:
			equip_btn.text = "LOCKED • SECTOR %d" % req_lvl
			equip_btn.disabled = true
			equip_btn.add_theme_color_override("font_color", Color(0.7, 0.4, 0.4, 0.8))
		elif idx == equipped_idx:
			equip_btn.text = "ACTIVE • EQUIPPED"
			equip_btn.disabled = true
			equip_btn.add_theme_color_override("font_color", Color(0.2, 1.0, 0.5, 1.0))
		else:
			equip_btn.text = "EQUIP SHIP"
			equip_btn.disabled = false
			equip_btn.add_theme_color_override("font_color", c_accent)
	
	# Force bg redraw
	if bg_overlay:
		bg_overlay.queue_redraw()

func _process(delta: float) -> void:
	if not visible:
		return
	_t += delta
	time_passed += delta
	
	if bg_overlay:
		bg_overlay.queue_redraw()
		
	if pivot:
		pivot.rotation = sin(_t * 1.2) * 0.12
		var wrap_center := display_wrapper.size * 0.5 if (display_wrapper and display_wrapper.size.x > 10.0) else Vector2(280.0, 170.0)
		pivot.position = Vector2(wrap_center.x, wrap_center.y + sin(_t * 1.5) * 6.0)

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

func _build_ships() -> void:
	SHIPS = [
		_falcon(), _viper(), _phantom(), _blaze(), _shard(),
		_wasp(), _titan(), _raptor(), _reaper(), _drifter()
	]


func _falcon() -> Dictionary:
	# Air-superiority fighter: chined fuselage, big swept wings w/ missile pods, twin tail fins
	var body := PackedVector2Array([
		Vector2(0, -44), Vector2(-4, -30), Vector2(-6, -14), Vector2(-7, 2),
		Vector2(-6, 16), Vector2(-4, 26), Vector2(0, 30), Vector2(4, 26),
		Vector2(6, 16), Vector2(7, 2), Vector2(6, -14), Vector2(4, -30)
	])
	var wing_l := PackedVector2Array([
		Vector2(-7, -6), Vector2(-34, 10), Vector2(-38, 22), Vector2(-26, 24), Vector2(-8, 14)
	])
	var wing_r := PackedVector2Array([
		Vector2(7, -6), Vector2(34, 10), Vector2(38, 22), Vector2(26, 24), Vector2(8, 14)
	])
	var wing_panel_l := PackedVector2Array([
		Vector2(-12, 4), Vector2(-30, 14), Vector2(-32, 20), Vector2(-22, 20), Vector2(-12, 12)
	])
	var wing_panel_r := PackedVector2Array([
		Vector2(12, 4), Vector2(30, 14), Vector2(32, 20), Vector2(22, 20), Vector2(12, 12)
	])
	var pod_l := PackedVector2Array([
		Vector2(-33, 8), Vector2(-40, 10), Vector2(-39, 22), Vector2(-32, 21)
	])
	var pod_r := PackedVector2Array([
		Vector2(33, 8), Vector2(40, 10), Vector2(39, 22), Vector2(32, 21)
	])
	var tail_l := PackedVector2Array([
		Vector2(-3, 16), Vector2(-13, 32), Vector2(-6, 33), Vector2(-1, 23)
	])
	var tail_r := PackedVector2Array([
		Vector2(3, 16), Vector2(13, 32), Vector2(6, 33), Vector2(1, 23)
	])
	var engine := PackedVector2Array([
		Vector2(-6, 16), Vector2(6, 16), Vector2(5, 28), Vector2(-5, 28)
	])
	var accent := Color(0, 1, 0.85, 1)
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
			{"points": tail_l, "color": Color(0.03, 0.15, 0.18, 1), "z": -2},
			{"points": tail_r, "color": Color(0.03, 0.15, 0.18, 1), "z": -2},
			{"points": wing_l, "color": Color(0.02, 0.12, 0.15, 1), "z": -1},
			{"points": wing_r, "color": Color(0.02, 0.12, 0.15, 1), "z": -1},
			{"points": wing_panel_l, "color": Color(0.03, 0.25, 0.28, 0.8), "z": 0},
			{"points": wing_panel_r, "color": Color(0.03, 0.25, 0.28, 0.8), "z": 0},
			{"points": pod_l, "color": Color(0.05, 0.28, 0.32, 1), "z": -1},
			{"points": pod_r, "color": Color(0.05, 0.28, 0.32, 1), "z": -1},
			{"points": body, "color": Color(0.03, 0.18, 0.22, 1), "z": 0},
			{"points": engine, "color": Color(0.01, 0.08, 0.1, 1), "z": 1},
			{"points": PackedVector2Array([Vector2(0, -30), Vector2(-4, -12), Vector2(-3, 2), Vector2(0, 5), Vector2(3, 2), Vector2(4, -12)]), "color": Color(0.4, 1.0, 0.9, 0.55), "z": 2},
			{"points": PackedVector2Array([Vector2(0, -22), Vector2(-2, -10), Vector2(0, 0), Vector2(2, -10)]), "color": Color(1.0, 1.0, 1.0, 0.4), "z": 3},
		],
		"lines": [
			{"points": body, "color": accent, "width": 2.0, "z": 4},
			{"points": wing_l, "color": Color(0, 1, 0.85, 0.8), "width": 1.4, "z": 4},
			{"points": wing_r, "color": Color(0, 1, 0.85, 0.8), "width": 1.4, "z": 4},
			{"points": PackedVector2Array([Vector2(0, -44), Vector2(0, -30)]), "color": Color(1, 1, 1, 0.9), "width": 1.6, "z": 3},
			{"points": PackedVector2Array([Vector2(0, 6), Vector2(0, 16)]), "color": Color(0, 1, 0.85, 0.5), "width": 1.0, "z": 3},
			{"points": PackedVector2Array([Vector2(-36, 12), Vector2(-36, 20)]), "color": Color(0, 1, 0.85, 0.9), "width": 1.5, "z": 4},
			{"points": PackedVector2Array([Vector2(36, 12), Vector2(36, 20)]), "color": Color(0, 1, 0.85, 0.9), "width": 1.5, "z": 4},
		],
		"boosters": [
			{"x": -3.0, "y": 27.0, "w": 2.4},
			{"x": 3.0, "y": 27.0, "w": 2.4},
			{"x": 0.0, "y": 29.0, "w": 1.6},
		],
	}


func _viper() -> Dictionary:
	# Forward-swept fanged striker: twin mandible fangs ahead of nose, barbed wings
	var body := PackedVector2Array([
		Vector2(0, -16), Vector2(-5, -8), Vector2(-8, 4), Vector2(-8, 16),
		Vector2(-5, 24), Vector2(0, 28), Vector2(5, 24), Vector2(8, 16),
		Vector2(8, 4), Vector2(5, -8)
	])
	var fang_l := PackedVector2Array([
		Vector2(-4, -8), Vector2(-16, -40), Vector2(-11, -40), Vector2(-1, -10)
	])
	var fang_r := PackedVector2Array([
		Vector2(4, -8), Vector2(16, -40), Vector2(11, -40), Vector2(1, -10)
	])
	var wing_l := PackedVector2Array([
		Vector2(-8, 6), Vector2(-32, -8), Vector2(-37, 4), Vector2(-28, 16), Vector2(-8, 16)
	])
	var wing_r := PackedVector2Array([
		Vector2(8, 6), Vector2(32, -8), Vector2(37, 4), Vector2(28, 16), Vector2(8, 16)
	])
	var wing_panel_l := PackedVector2Array([
		Vector2(-12, 4), Vector2(-28, -4), Vector2(-32, 4), Vector2(-24, 12), Vector2(-12, 12)
	])
	var wing_panel_r := PackedVector2Array([
		Vector2(12, 4), Vector2(28, -4), Vector2(32, 4), Vector2(24, 12), Vector2(12, 12)
	])
	var barb_l := PackedVector2Array([
		Vector2(-28, 16), Vector2(-35, 26), Vector2(-25, 23)
	])
	var barb_r := PackedVector2Array([
		Vector2(28, 16), Vector2(35, 26), Vector2(25, 23)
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
			{"points": barb_l, "color": Color(0.12, 0.01, 0.03, 1), "z": -2},
			{"points": barb_r, "color": Color(0.12, 0.01, 0.03, 1), "z": -2},
			{"points": wing_l, "color": Color(0.1, 0.01, 0.03, 1), "z": -1},
			{"points": wing_r, "color": Color(0.1, 0.01, 0.03, 1), "z": -1},
			{"points": wing_panel_l, "color": Color(0.24, 0.02, 0.08, 0.85), "z": 0},
			{"points": wing_panel_r, "color": Color(0.24, 0.02, 0.08, 0.85), "z": 0},
			{"points": fang_l, "color": Color(0.24, 0.04, 0.09, 1), "z": 1},
			{"points": fang_r, "color": Color(0.24, 0.04, 0.09, 1), "z": 1},
			{"points": body, "color": Color(0.18, 0.02, 0.06, 1), "z": 0},
			{"points": PackedVector2Array([Vector2(0, -12), Vector2(-3, -2), Vector2(0, 5), Vector2(3, -2)]), "color": Color(1.0, 0.35, 0.55, 0.6), "z": 2},
			{"points": PackedVector2Array([Vector2(0, -8), Vector2(-1.5, -2), Vector2(0, 2), Vector2(1.5, -2)]), "color": Color(1.0, 1.0, 1.0, 0.5), "z": 3},
		],
		"lines": [
			{"points": body, "color": accent, "width": 2.0, "z": 4},
			{"points": wing_l, "color": accent, "width": 1.3, "z": 4},
			{"points": wing_r, "color": accent, "width": 1.3, "z": 4},
			{"points": PackedVector2Array([Vector2(-16, -40), Vector2(-1, -10)]), "color": Color(1, 0.5, 0.65, 0.9), "width": 1.4, "z": 3},
			{"points": PackedVector2Array([Vector2(16, -40), Vector2(1, -10)]), "color": Color(1, 0.5, 0.65, 0.9), "width": 1.4, "z": 3},
			{"points": PackedVector2Array([Vector2(-12, -40), Vector2(-16, -40)]), "color": accent, "width": 1.5, "z": 4},
			{"points": PackedVector2Array([Vector2(12, -40), Vector2(16, -40)]), "color": accent, "width": 1.5, "z": 4},
		],
		"boosters": [
			{"x": 0.0, "y": 26.0, "w": 3.0},
			{"x": -26.0, "y": 15.0, "w": 1.8},
			{"x": 26.0, "y": 15.0, "w": 1.8},
		],
	}


func _phantom() -> Dictionary:
	# Wide stealth bomber: broad faceted delta, notched trailing edge, winglets
	var body := PackedVector2Array([
		Vector2(0, -38), Vector2(-14, -8), Vector2(-42, 16), Vector2(-36, 24),
		Vector2(-16, 20), Vector2(-8, 28), Vector2(0, 22), Vector2(8, 28),
		Vector2(16, 20), Vector2(36, 24), Vector2(42, 16), Vector2(14, -8)
	])
	var facet_l := PackedVector2Array([
		Vector2(0, -38), Vector2(-14, -8), Vector2(-3, 4), Vector2(0, -10)
	])
	var facet_r := PackedVector2Array([
		Vector2(0, -38), Vector2(14, -8), Vector2(3, 4), Vector2(0, -10)
	])
	var facet_m := PackedVector2Array([
		Vector2(0, -10), Vector2(-3, 4), Vector2(0, 16), Vector2(3, 4)
	])
	var wing_panel_l := PackedVector2Array([
		Vector2(-16, 0), Vector2(-36, 12), Vector2(-34, 18), Vector2(-16, 15)
	])
	var wing_panel_r := PackedVector2Array([
		Vector2(16, 0), Vector2(36, 12), Vector2(34, 18), Vector2(16, 15)
	])
	var wl_l := PackedVector2Array([
		Vector2(-42, 16), Vector2(-47, 12), Vector2(-45, 24), Vector2(-38, 23)
	])
	var wl_r := PackedVector2Array([
		Vector2(42, 16), Vector2(47, 12), Vector2(45, 24), Vector2(38, 23)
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
			{"points": wl_l, "color": Color(0.08, 0.03, 0.15, 1), "z": -1},
			{"points": wl_r, "color": Color(0.08, 0.03, 0.15, 1), "z": -1},
			{"points": body, "color": Color(0.05, 0.02, 0.1, 1), "z": 0},
			{"points": wing_panel_l, "color": Color(0.12, 0.05, 0.22, 0.8), "z": 1},
			{"points": wing_panel_r, "color": Color(0.12, 0.05, 0.22, 0.8), "z": 1},
			{"points": facet_l, "color": Color(0.11, 0.06, 0.22, 1), "z": 2},
			{"points": facet_r, "color": Color(0.08, 0.04, 0.16, 1), "z": 2},
			{"points": facet_m, "color": Color(0.14, 0.08, 0.26, 1), "z": 2},
			{"points": PackedVector2Array([Vector2(0, -20), Vector2(-4, -8), Vector2(0, -2), Vector2(4, -8)]), "color": Color(0.65, 0.4, 1.0, 0.55), "z": 3},
		],
		"lines": [
			{"points": body, "color": accent, "width": 2.0, "z": 4},
			{"points": PackedVector2Array([Vector2(0, -38), Vector2(-3, 4)]), "color": Color(0.8, 0.5, 1.0, 0.7), "width": 1.2, "z": 3},
			{"points": PackedVector2Array([Vector2(0, -38), Vector2(3, 4)]), "color": Color(0.8, 0.5, 1.0, 0.7), "width": 1.2, "z": 3},
			{"points": PackedVector2Array([Vector2(0, -38), Vector2(0, -20)]), "color": Color(1, 1, 1, 0.85), "width": 1.6, "z": 3},
			{"points": PackedVector2Array([Vector2(-16, 20), Vector2(-42, 16)]), "color": Color(0.66, 0.24, 1.0, 0.5), "width": 1.0, "z": 4},
			{"points": PackedVector2Array([Vector2(16, 20), Vector2(42, 16)]), "color": Color(0.66, 0.24, 1.0, 0.5), "width": 1.0, "z": 4},
			{"points": PackedVector2Array([Vector2(-3, 4), Vector2(0, 16), Vector2(3, 4)]), "color": Color(0.85, 0.6, 1.0, 0.8), "width": 1.2, "z": 3},
		],
		"boosters": [
			{"x": -8.0, "y": 22.0, "w": 3.0},
			{"x": 8.0, "y": 22.0, "w": 3.0},
		],
	}


func _blaze() -> Dictionary:
	# Heavy battle-gunship: boxy armor hull, side weapon pods, twin forward cannons
	var body := PackedVector2Array([
		Vector2(0, -24), Vector2(-10, -18), Vector2(-16, -8), Vector2(-18, 4),
		Vector2(-16, 16), Vector2(-10, 24), Vector2(0, 27), Vector2(10, 24),
		Vector2(16, 16), Vector2(18, 4), Vector2(16, -8), Vector2(10, -18)
	])
	var pod_l := PackedVector2Array([
		Vector2(-16, -6), Vector2(-33, -4), Vector2(-35, 12), Vector2(-27, 20), Vector2(-15, 15)
	])
	var pod_r := PackedVector2Array([
		Vector2(16, -6), Vector2(33, -4), Vector2(35, 12), Vector2(27, 20), Vector2(15, 15)
	])
	var cannon_l := PackedVector2Array([
		Vector2(-10, -16), Vector2(-13, -40), Vector2(-7, -40), Vector2(-5, -16)
	])
	var cannon_r := PackedVector2Array([
		Vector2(10, -16), Vector2(13, -40), Vector2(7, -40), Vector2(5, -16)
	])
	var belt := PackedVector2Array([
		Vector2(-16, 2), Vector2(16, 2), Vector2(17, 12), Vector2(-17, 12)
	])
	var panel_l := PackedVector2Array([
		Vector2(-14, -6), Vector2(-28, -4), Vector2(-20, 8), Vector2(-14, 6)
	])
	var panel_r := PackedVector2Array([
		Vector2(14, -6), Vector2(28, -4), Vector2(20, 8), Vector2(14, 6)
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
			{"points": pod_l, "color": Color(0.1, 0.06, 0.01, 1), "z": -1},
			{"points": pod_r, "color": Color(0.1, 0.06, 0.01, 1), "z": -1},
			{"points": cannon_l, "color": Color(0.1, 0.07, 0.02, 1), "z": 1},
			{"points": cannon_r, "color": Color(0.1, 0.07, 0.02, 1), "z": 1},
			{"points": body, "color": Color(0.14, 0.09, 0.02, 1), "z": 0},
			{"points": panel_l, "color": Color(0.24, 0.16, 0.03, 0.7), "z": 1},
			{"points": panel_r, "color": Color(0.24, 0.16, 0.03, 0.7), "z": 1},
			{"points": belt, "color": Color(0.24, 0.16, 0.03, 1), "z": 1},
			{"points": PackedVector2Array([Vector2(0, -14), Vector2(-5, -4), Vector2(0, 2), Vector2(5, -4)]), "color": Color(1.0, 0.85, 0.3, 0.6), "z": 2},
			{"points": PackedVector2Array([Vector2(0, -10), Vector2(-2, -4), Vector2(0, 0), Vector2(2, -4)]), "color": Color(1, 1, 1, 0.5), "z": 3},
		],
		"lines": [
			{"points": body, "color": accent, "width": 2.2, "z": 4},
			{"points": pod_l, "color": accent, "width": 1.3, "z": 4},
			{"points": pod_r, "color": accent, "width": 1.3, "z": 4},
			{"points": belt, "color": Color(1, 0.85, 0.3, 0.6), "width": 1.0, "z": 4},
			{"points": PackedVector2Array([Vector2(-10, -40), Vector2(-10, -16)]), "color": Color(1, 0.95, 0.5, 0.9), "width": 1.8, "z": 3},
			{"points": PackedVector2Array([Vector2(10, -40), Vector2(10, -16)]), "color": Color(1, 0.95, 0.5, 0.9), "width": 1.8, "z": 3},
			{"points": PackedVector2Array([Vector2(-31, 0), Vector2(-31, 8)]), "color": Color(1, 0.85, 0.1, 0.8), "width": 1.2, "z": 4},
			{"points": PackedVector2Array([Vector2(31, 0), Vector2(31, 8)]), "color": Color(1, 0.85, 0.1, 0.8), "width": 1.2, "z": 4},
		],
		"boosters": [
			{"x": 0.0, "y": 25.0, "w": 2.8},
			{"x": -29.0, "y": 19.0, "w": 3.0},
			{"x": 29.0, "y": 19.0, "w": 3.0},
		],
	}


func _shard() -> Dictionary:
	# Crystalline lance: razor dagger hull, faceted diamond mid-section, swept fins
	var body := PackedVector2Array([
		Vector2(0, -46), Vector2(-3, -26), Vector2(-5, -6), Vector2(-6, 10),
		Vector2(-4, 20), Vector2(-1, 26), Vector2(0, 28), Vector2(1, 26),
		Vector2(4, 20), Vector2(6, 10), Vector2(5, -6), Vector2(3, -26)
	])
	var diamond := PackedVector2Array([
		Vector2(0, -16), Vector2(-6, 2), Vector2(0, 16), Vector2(6, 2)
	])
	var crystal_l := PackedVector2Array([
		Vector2(-4, -16), Vector2(-14, -6), Vector2(-4, 2)
	])
	var crystal_r := PackedVector2Array([
		Vector2(4, -16), Vector2(14, -6), Vector2(4, 2)
	])
	var fin_l := PackedVector2Array([
		Vector2(-4, 4), Vector2(-19, 16), Vector2(-13, 21), Vector2(-4, 14)
	])
	var fin_r := PackedVector2Array([
		Vector2(4, 4), Vector2(19, 16), Vector2(13, 21), Vector2(4, 14)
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
			{"points": fin_l, "color": Color(0.05, 0.14, 0.18, 1), "z": -1},
			{"points": fin_r, "color": Color(0.05, 0.14, 0.18, 1), "z": -1},
			{"points": body, "color": Color(0.04, 0.13, 0.17, 1), "z": 0},
			{"points": crystal_l, "color": Color(0.12, 0.32, 0.42, 0.7), "z": 1},
			{"points": crystal_r, "color": Color(0.12, 0.32, 0.42, 0.7), "z": 1},
			{"points": diamond, "color": Color(0.2, 0.4, 0.5, 1), "z": 2},
			{"points": PackedVector2Array([Vector2(0, -34), Vector2(-2, -18), Vector2(0, -12), Vector2(2, -18)]), "color": Color(0.85, 0.98, 1.0, 0.6), "z": 3},
		],
		"lines": [
			{"points": body, "color": accent, "width": 1.8, "z": 4},
			{"points": fin_l, "color": Color(0.75, 0.95, 1.0, 0.75), "width": 1.1, "z": 4},
			{"points": fin_r, "color": Color(0.75, 0.95, 1.0, 0.75), "width": 1.1, "z": 4},
			{"points": diamond, "color": Color(0.9, 1.0, 1.0, 0.7), "width": 1.0, "z": 3},
			{"points": crystal_l, "color": Color(0.75, 0.95, 1.0, 0.6), "width": 1.0, "z": 3},
			{"points": crystal_r, "color": Color(0.75, 0.95, 1.0, 0.6), "width": 1.0, "z": 3},
			{"points": PackedVector2Array([Vector2(0, -46), Vector2(0, -34)]), "color": Color(1, 1, 1, 0.95), "width": 1.5, "z": 3},
		],
		"boosters": [
			{"x": 0.0, "y": 27.0, "w": 2.4},
		],
	}


func _wasp() -> Dictionary:
	# Stinger interceptor: segmented insectoid body, rear stinger spike, mandibles
	var body := PackedVector2Array([
		Vector2(0, -22), Vector2(-4, -14), Vector2(-7, -4), Vector2(-6, 8),
		Vector2(-4, 16), Vector2(-2, 22), Vector2(0, 26), Vector2(2, 22),
		Vector2(4, 16), Vector2(6, 8), Vector2(7, -4), Vector2(4, -14)
	])
	var stinger := PackedVector2Array([
		Vector2(-2, 24), Vector2(0, 40), Vector2(2, 24)
	])
	var wing_l := PackedVector2Array([
		Vector2(-6, -2), Vector2(-26, 4), Vector2(-24, 12), Vector2(-6, 10)
	])
	var wing_r := PackedVector2Array([
		Vector2(6, -2), Vector2(26, 4), Vector2(24, 12), Vector2(6, 10)
	])
	var wing_vein_l := PackedVector2Array([
		Vector2(-6, 4), Vector2(-24, 8)
	])
	var wing_vein_r := PackedVector2Array([
		Vector2(6, 4), Vector2(24, 8)
	])
	var mand_l := PackedVector2Array([
		Vector2(-3, -14), Vector2(-9, -28), Vector2(-5, -28), Vector2(-1, -16)
	])
	var mand_r := PackedVector2Array([
		Vector2(3, -14), Vector2(9, -28), Vector2(5, -28), Vector2(1, -16)
	])
	var stripe1 := PackedVector2Array([
		Vector2(-6, -2), Vector2(6, -2), Vector2(5, 1), Vector2(-5, 1)
	])
	var stripe2 := PackedVector2Array([
		Vector2(-5, 6), Vector2(5, 6), Vector2(4, 9), Vector2(-4, 9)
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
			{"points": stinger, "color": Color(0.03, 0.15, 0.05, 1), "z": -2},
			{"points": wing_l, "color": Color(0.02, 0.12, 0.04, 1), "z": -1},
			{"points": wing_r, "color": Color(0.02, 0.12, 0.04, 1), "z": -1},
			{"points": mand_l, "color": Color(0.05, 0.22, 0.07, 1), "z": 1},
			{"points": mand_r, "color": Color(0.05, 0.22, 0.07, 1), "z": 1},
			{"points": body, "color": Color(0.02, 0.1, 0.03, 1), "z": 0},
			{"points": stripe1, "color": Color(1.0, 0.85, 0.0, 0.8), "z": 1},
			{"points": stripe2, "color": Color(1.0, 0.85, 0.0, 0.8), "z": 1},
			{"points": PackedVector2Array([Vector2(0, -14), Vector2(-3, -6), Vector2(0, -1), Vector2(3, -6)]), "color": Color(0.6, 1.0, 0.6, 0.6), "z": 2},
		],
		"lines": [
			{"points": body, "color": accent, "width": 1.8, "z": 4},
			{"points": wing_l, "color": accent, "width": 1.0, "z": 4},
			{"points": wing_r, "color": accent, "width": 1.0, "z": 4},
			{"points": wing_vein_l, "color": Color(0.5, 1.0, 0.6, 0.7), "width": 1.0, "z": 4},
			{"points": wing_vein_r, "color": Color(0.5, 1.0, 0.6, 0.7), "width": 1.0, "z": 4},
			{"points": PackedVector2Array([Vector2(-6, 2), Vector2(6, 2)]), "color": Color(0.3, 1.0, 0.35, 0.55), "width": 1.0, "z": 3},
			{"points": PackedVector2Array([Vector2(-5, 12), Vector2(5, 12)]), "color": Color(0.3, 1.0, 0.35, 0.55), "width": 1.0, "z": 3},
			{"points": PackedVector2Array([Vector2(0, 24), Vector2(0, 40)]), "color": Color(0.7, 1.0, 0.5, 0.9), "width": 1.4, "z": 3},
		],
		"boosters": [
			{"x": -3.0, "y": 22.0, "w": 1.8},
			{"x": 3.0, "y": 22.0, "w": 1.8},
		],
	}


func _titan() -> Dictionary:
	# Siege dreadnought: massive hex-armored hull, side weapon banks, prow spike
	var body := PackedVector2Array([
		Vector2(0, -26), Vector2(-12, -20), Vector2(-20, -8), Vector2(-22, 6),
		Vector2(-16, 20), Vector2(-6, 28), Vector2(0, 30), Vector2(6, 28),
		Vector2(16, 20), Vector2(22, 6), Vector2(20, -8), Vector2(12, -20)
	])
	var bank_l := PackedVector2Array([
		Vector2(-20, -8), Vector2(-40, -6), Vector2(-42, 10), Vector2(-34, 22), Vector2(-19, 16)
	])
	var bank_r := PackedVector2Array([
		Vector2(20, -8), Vector2(40, -6), Vector2(42, 10), Vector2(34, 22), Vector2(19, 16)
	])
	var sub_panel_l := PackedVector2Array([
		Vector2(-23, -2), Vector2(-37, -1), Vector2(-38, 8), Vector2(-23, 11)
	])
	var sub_panel_r := PackedVector2Array([
		Vector2(23, -2), Vector2(37, -1), Vector2(38, 8), Vector2(23, 11)
	])
	var gun_l1 := PackedVector2Array([Vector2(-40, -4), Vector2(-47, -4), Vector2(-47, 0), Vector2(-40, 0)])
	var gun_l2 := PackedVector2Array([Vector2(-40, 8), Vector2(-47, 8), Vector2(-47, 12), Vector2(-40, 12)])
	var gun_r1 := PackedVector2Array([Vector2(40, -4), Vector2(47, -4), Vector2(47, 0), Vector2(40, 0)])
	var gun_r2 := PackedVector2Array([Vector2(40, 8), Vector2(47, 8), Vector2(47, 12), Vector2(40, 12)])
	var prow := PackedVector2Array([Vector2(-4, -24), Vector2(0, -42), Vector2(4, -24)])
	var hexpanel := PackedVector2Array([
		Vector2(0, -14), Vector2(-9, -2), Vector2(-7, 14), Vector2(0, 20), Vector2(7, 14), Vector2(9, -2)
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
			{"points": gun_l1, "color": Color(0.16, 0.03, 0.13, 1), "z": -2},
			{"points": gun_l2, "color": Color(0.16, 0.03, 0.13, 1), "z": -2},
			{"points": gun_r1, "color": Color(0.16, 0.03, 0.13, 1), "z": -2},
			{"points": gun_r2, "color": Color(0.16, 0.03, 0.13, 1), "z": -2},
			{"points": bank_l, "color": Color(0.1, 0.01, 0.08, 1), "z": -1},
			{"points": bank_r, "color": Color(0.1, 0.01, 0.08, 1), "z": -1},
			{"points": sub_panel_l, "color": Color(0.24, 0.04, 0.2, 0.8), "z": 0},
			{"points": sub_panel_r, "color": Color(0.24, 0.04, 0.2, 0.8), "z": 0},
			{"points": prow, "color": Color(0.18, 0.03, 0.15, 1), "z": 1},
			{"points": body, "color": Color(0.12, 0.01, 0.1, 1), "z": 0},
			{"points": hexpanel, "color": Color(0.2, 0.03, 0.17, 1), "z": 1},
			{"points": PackedVector2Array([Vector2(0, -8), Vector2(-6, 2), Vector2(0, 10), Vector2(6, 2)]), "color": Color(1.0, 0.5, 0.9, 0.6), "z": 2},
			{"points": PackedVector2Array([Vector2(0, -4), Vector2(-3, 1), Vector2(0, 5), Vector2(3, 1)]), "color": Color(1, 1, 1, 0.5), "z": 3},
		],
		"lines": [
			{"points": body, "color": accent, "width": 2.4, "z": 4},
			{"points": bank_l, "color": accent, "width": 1.4, "z": 4},
			{"points": bank_r, "color": accent, "width": 1.4, "z": 4},
			{"points": hexpanel, "color": Color(1.0, 0.4, 0.9, 0.6), "width": 1.2, "z": 3},
			{"points": PackedVector2Array([Vector2(0, -42), Vector2(0, -24)]), "color": Color(1, 0.8, 0.95, 0.95), "width": 1.8, "z": 3},
			{"points": PackedVector2Array([Vector2(-40, -2), Vector2(-47, -2)]), "color": Color(1, 0.5, 0.9, 0.9), "width": 1.2, "z": 4},
			{"points": PackedVector2Array([Vector2(40, -2), Vector2(47, -2)]), "color": Color(1, 0.5, 0.9, 0.9), "width": 1.2, "z": 4},
		],
		"boosters": [
			{"x": 0.0, "y": 28.0, "w": 3.4},
			{"x": -30.0, "y": 20.0, "w": 3.0},
			{"x": 30.0, "y": 20.0, "w": 3.0},
		],
	}


func _raptor() -> Dictionary:
	# Bird of prey: jagged talon wings with claw tips, sharp beak, aggressive stance
	var body := PackedVector2Array([
		Vector2(0, -34), Vector2(-5, -22), Vector2(-8, -8), Vector2(-9, 6),
		Vector2(-6, 18), Vector2(-3, 26), Vector2(0, 29), Vector2(3, 26),
		Vector2(6, 18), Vector2(9, 6), Vector2(8, -8), Vector2(5, -22)
	])
	var talon_l := PackedVector2Array([
		Vector2(-8, -6), Vector2(-22, -16), Vector2(-31, -10), Vector2(-25, -2),
		Vector2(-34, 2), Vector2(-24, 7), Vector2(-31, 14), Vector2(-18, 13), Vector2(-9, 7)
	])
	var talon_r := PackedVector2Array([
		Vector2(8, -6), Vector2(22, -16), Vector2(31, -10), Vector2(25, -2),
		Vector2(34, 2), Vector2(24, 7), Vector2(31, 14), Vector2(18, 13), Vector2(9, 7)
	])
	var talon_panel_l := PackedVector2Array([
		Vector2(-14, -8), Vector2(-24, -14), Vector2(-28, -8), Vector2(-22, 0), Vector2(-14, 0)
	])
	var talon_panel_r := PackedVector2Array([
		Vector2(14, -8), Vector2(24, -14), Vector2(28, -8), Vector2(22, 0), Vector2(14, 0)
	])
	var beak := PackedVector2Array([
		Vector2(0, -34), Vector2(-3, -22), Vector2(3, -22)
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
			{"points": talon_l, "color": Color(0.03, 0.1, 0.16, 1), "z": -1},
			{"points": talon_r, "color": Color(0.03, 0.1, 0.16, 1), "z": -1},
			{"points": talon_panel_l, "color": Color(0.05, 0.18, 0.26, 0.8), "z": 0},
			{"points": talon_panel_r, "color": Color(0.05, 0.18, 0.26, 0.8), "z": 0},
			{"points": beak, "color": Color(0.06, 0.16, 0.26, 1), "z": 1},
			{"points": body, "color": Color(0.03, 0.08, 0.13, 1), "z": 0},
			{"points": PackedVector2Array([Vector2(0, -18), Vector2(-4, -6), Vector2(0, 0), Vector2(4, -6)]), "color": Color(0.6, 0.9, 1.0, 0.6), "z": 2},
			{"points": PackedVector2Array([Vector2(0, -14), Vector2(-2, -6), Vector2(0, -2), Vector2(2, -6)]), "color": Color(1, 1, 1, 0.5), "z": 3},
		],
		"lines": [
			{"points": body, "color": accent, "width": 2.0, "z": 4},
			{"points": talon_l, "color": Color(1.0, 0.95, 0.4, 0.75), "width": 1.2, "z": 4},
			{"points": talon_r, "color": Color(1.0, 0.95, 0.4, 0.75), "width": 1.2, "z": 4},
			{"points": PackedVector2Array([Vector2(0, -34), Vector2(0, -18)]), "color": Color(0.8, 0.95, 1.0, 0.95), "width": 1.6, "z": 3},
			{"points": PackedVector2Array([Vector2(-24, -14), Vector2(-31, -10), Vector2(-25, -2)]), "color": Color(0.3, 0.85, 1.0, 0.9), "width": 1.2, "z": 4},
			{"points": PackedVector2Array([Vector2(24, -14), Vector2(31, -10), Vector2(25, -2)]), "color": Color(0.3, 0.85, 1.0, 0.9), "width": 1.2, "z": 4},
		],
		"boosters": [
			{"x": 0.0, "y": 27.0, "w": 2.8},
			{"x": -5.0, "y": 26.0, "w": 1.6},
			{"x": 5.0, "y": 26.0, "w": 1.6},
		],
	}


func _reaper() -> Dictionary:
	# Scythe warship: curved blade wings sweeping forward, dark hull, glowing red core
	var body := PackedVector2Array([
		Vector2(0, -32), Vector2(-5, -20), Vector2(-8, -6), Vector2(-8, 10),
		Vector2(-4, 20), Vector2(0, 25), Vector2(4, 20), Vector2(8, 10),
		Vector2(8, -6), Vector2(5, -20)
	])
	var blade_l := PackedVector2Array([
		Vector2(-8, -4), Vector2(-24, -14), Vector2(-38, -8), Vector2(-42, 4),
		Vector2(-36, 2), Vector2(-30, 9), Vector2(-20, 7), Vector2(-8, 11)
	])
	var blade_r := PackedVector2Array([
		Vector2(8, -4), Vector2(24, -14), Vector2(38, -8), Vector2(42, 4),
		Vector2(36, 2), Vector2(30, 9), Vector2(20, 7), Vector2(8, 11)
	])
	var blade_panel_l := PackedVector2Array([
		Vector2(-16, -6), Vector2(-32, -10), Vector2(-34, 0), Vector2(-20, 4)
	])
	var blade_panel_r := PackedVector2Array([
		Vector2(16, -6), Vector2(32, -10), Vector2(34, 0), Vector2(20, 4)
	])
	var prow := PackedVector2Array([
		Vector2(0, -32), Vector2(-2, -22), Vector2(2, -22)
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
			{"points": blade_l, "color": Color(0.04, 0.01, 0.02, 1), "z": -1},
			{"points": blade_r, "color": Color(0.04, 0.01, 0.02, 1), "z": -1},
			{"points": blade_panel_l, "color": Color(0.14, 0.02, 0.04, 0.85), "z": 0},
			{"points": blade_panel_r, "color": Color(0.14, 0.02, 0.04, 0.85), "z": 0},
			{"points": prow, "color": Color(0.08, 0.03, 0.04, 1), "z": 1},
			{"points": body, "color": Color(0.02, 0.01, 0.02, 1), "z": 0},
			{"points": PackedVector2Array([Vector2(0, -16), Vector2(-4, -4), Vector2(0, 8), Vector2(4, -4)]), "color": Color(1.0, 0.2, 0.15, 0.6), "z": 2},
			{"points": PackedVector2Array([Vector2(0, -10), Vector2(-2, -4), Vector2(0, 0), Vector2(2, -4)]), "color": Color(1, 1, 1, 0.5), "z": 3},
		],
		"lines": [
			{"points": body, "color": accent, "width": 2.0, "z": 4},
			{"points": blade_l, "color": Color(0.95, 0.15, 0.2, 0.85), "width": 1.4, "z": 4},
			{"points": blade_r, "color": Color(0.95, 0.15, 0.2, 0.85), "width": 1.4, "z": 4},
			{"points": PackedVector2Array([Vector2(0, -32), Vector2(0, -16)]), "color": Color(1, 0.4, 0.35, 0.9), "width": 1.6, "z": 3},
			{"points": PackedVector2Array([Vector2(-38, -8), Vector2(-42, 4), Vector2(-36, 2)]), "color": Color(1.0, 0.3, 0.35, 0.9), "width": 1.2, "z": 4},
			{"points": PackedVector2Array([Vector2(38, -8), Vector2(42, 4), Vector2(36, 2)]), "color": Color(1.0, 0.3, 0.35, 0.9), "width": 1.2, "z": 4},
		],
		"boosters": [
			{"x": 0.0, "y": 23.0, "w": 3.0},
			{"x": -34.0, "y": 5.0, "w": 1.8},
			{"x": 34.0, "y": 5.0, "w": 1.8},
		],
	}


func _drifter() -> Dictionary:
	# Prism glider: faceted crystal hull with multi-hue refraction panels, angular wings
	var body := PackedVector2Array([
		Vector2(0, -40), Vector2(-5, -22), Vector2(-8, -2), Vector2(-7, 12),
		Vector2(-4, 22), Vector2(0, 27), Vector2(4, 22), Vector2(7, 12),
		Vector2(8, -2), Vector2(5, -22)
	])
	var facet_l := PackedVector2Array([
		Vector2(0, -40), Vector2(-8, -2), Vector2(-2, 6), Vector2(0, -12)
	])
	var facet_r := PackedVector2Array([
		Vector2(0, -40), Vector2(8, -2), Vector2(2, 6), Vector2(0, -12)
	])
	var facet_low := PackedVector2Array([
		Vector2(0, -12), Vector2(-2, 6), Vector2(0, 18), Vector2(2, 6)
	])
	var wing_l := PackedVector2Array([
		Vector2(-8, 0), Vector2(-28, 8), Vector2(-30, 16), Vector2(-20, 18), Vector2(-8, 12)
	])
	var wing_r := PackedVector2Array([
		Vector2(8, 0), Vector2(28, 8), Vector2(30, 16), Vector2(20, 18), Vector2(8, 12)
	])
	var crystal_l1 := PackedVector2Array([
		Vector2(-12, 2), Vector2(-24, 7), Vector2(-14, 10)
	])
	var crystal_r1 := PackedVector2Array([
		Vector2(12, 2), Vector2(24, 7), Vector2(14, 10)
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
			{"points": wing_l, "color": Color(0.08, 0.05, 0.16, 1), "z": -1},
			{"points": wing_r, "color": Color(0.08, 0.05, 0.16, 1), "z": -1},
			{"points": body, "color": Color(0.06, 0.04, 0.12, 1), "z": 0},
			{"points": facet_l, "color": Color(0.6, 0.3, 1.0, 0.55), "z": 1},
			{"points": facet_r, "color": Color(0.3, 0.9, 1.0, 0.55), "z": 1},
			{"points": facet_low, "color": Color(1.0, 0.5, 0.9, 0.5), "z": 1},
			{"points": crystal_l1, "color": Color(0.3, 0.9, 1.0, 0.45), "z": 2},
			{"points": crystal_r1, "color": Color(0.6, 0.3, 1.0, 0.45), "z": 2},
		],
		"lines": [
			{"points": body, "color": accent, "width": 1.8, "z": 4},
			{"points": PackedVector2Array([Vector2(-8, 0), Vector2(-28, 8)]), "color": Color(0.6, 0.3, 1.0, 0.8), "width": 1.1, "z": 4},
			{"points": PackedVector2Array([Vector2(8, 0), Vector2(28, 8)]), "color": Color(0.3, 0.9, 1.0, 0.8), "width": 1.1, "z": 4},
			{"points": PackedVector2Array([Vector2(0, -40), Vector2(0, 18)]), "color": Color(1, 1, 1, 0.5), "width": 1.0, "z": 3},
			{"points": PackedVector2Array([Vector2(0, -40), Vector2(-2, 6)]), "color": Color(0.9, 0.6, 1.0, 0.6), "width": 1.0, "z": 3},
			{"points": PackedVector2Array([Vector2(0, -40), Vector2(2, 6)]), "color": Color(0.6, 0.95, 1.0, 0.6), "width": 1.0, "z": 3},
			{"points": PackedVector2Array([Vector2(-28, 8), Vector2(-30, 16), Vector2(-20, 18)]), "color": Color(0.7, 0.5, 1.0, 0.85), "width": 1.1, "z": 4},
			{"points": PackedVector2Array([Vector2(28, 8), Vector2(30, 16), Vector2(20, 18)]), "color": Color(0.5, 0.8, 1.0, 0.85), "width": 1.1, "z": 4},
		],
		"boosters": [
			{"x": 0.0, "y": 25.0, "w": 2.6},
		],
	}
