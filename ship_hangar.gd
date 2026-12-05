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

static var _shared_add_mat: CanvasItemMaterial = null

static func _get_add_mat() -> CanvasItemMaterial:
	if not _shared_add_mat:
		_shared_add_mat = CanvasItemMaterial.new()
		_shared_add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	return _shared_add_mat

static func _mx(pts: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	out.resize(pts.size())
	for i in range(pts.size()):
		out[i] = Vector2(-pts[i].x, pts[i].y)
	return out

static func populate_ship_art(root_node: Node2D, design: Dictionary, create_line_boosters: bool = true) -> Array:
	var add_mat := _get_add_mat()
	for poly in design.get("polygons", []):
		var p := Polygon2D.new()
		p.polygon = poly["points"]
		p.color = poly["color"]
		p.antialiased = true
		p.z_index = int(poly.get("z", 0))
		if poly.get("additive", false):
			p.material = add_mat
		root_node.add_child(p)

	for ln in design.get("lines", []):
		var l := Line2D.new()
		l.points = ln["points"]
		l.default_color = ln["color"]
		l.width = float(ln["width"])
		l.antialiased = true
		l.begin_cap_mode = Line2D.LINE_CAP_ROUND
		l.end_cap_mode = Line2D.LINE_CAP_ROUND
		l.z_index = int(ln.get("z", 1))
		if ln.get("additive", false):
			l.material = add_mat
		root_node.add_child(l)

	var boosters_out: Array = []
	if create_line_boosters:
		var flame_base: Color = design.get("flame_base", Color(1.0, 0.45, 0.0, 0.85))
		var flame_core: Color = design.get("flame_core", Color(1.0, 0.9, 0.4, 0.95))
		for b in design.get("boosters", []):
			var main_flame := Line2D.new()
			main_flame.z_index = 5
			main_flame.material = add_mat
			main_flame.begin_cap_mode = Line2D.LINE_CAP_ROUND
			main_flame.end_cap_mode = Line2D.LINE_CAP_ROUND
			root_node.add_child(main_flame)
			var core_flame := Line2D.new()
			core_flame.z_index = 6
			core_flame.material = add_mat
			core_flame.begin_cap_mode = Line2D.LINE_CAP_ROUND
			core_flame.end_cap_mode = Line2D.LINE_CAP_ROUND
			root_node.add_child(core_flame)
			boosters_out.append({
				"main": main_flame, "core": core_flame,
				"x": float(b["x"]), "y": float(b["y"]), "w": float(b["w"]),
				"base": flame_base, "core_c": flame_core
			})
	return boosters_out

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
	pivot.scale = Vector2.ONE * (float(design.get("scale", 1.0)) * 2.15)
	if display_wrapper and display_wrapper.size.x > 10.0:
		pivot.position = display_wrapper.size * 0.5
	booster_nodes = populate_ship_art(pivot, design, true)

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
	# Exact 1:1 visual match of the default player.tscn Neon Falcon interceptor
	var perimeter := PackedVector2Array([
		Vector2(0, -30), Vector2(-6, -18), Vector2(-10, -10), Vector2(-14, -4),
		Vector2(-26, 8), Vector2(-28, 14), Vector2(-22, 16), Vector2(-16, 12),
		Vector2(-10, 14), Vector2(-6, 18), Vector2(0, 20), Vector2(6, 18),
		Vector2(10, 14), Vector2(16, 12), Vector2(22, 16), Vector2(28, 14),
		Vector2(26, 8), Vector2(14, -4), Vector2(10, -10), Vector2(6, -18), Vector2(0, -30)
	])
	var body := PackedVector2Array([
		Vector2(0, -30), Vector2(-6, -18), Vector2(-10, -10), Vector2(-14, -4),
		Vector2(-12, 6), Vector2(-10, 14), Vector2(-6, 18), Vector2(0, 20),
		Vector2(6, 18), Vector2(10, 14), Vector2(12, 6), Vector2(14, -4),
		Vector2(10, -10), Vector2(6, -18)
	])
	var wing_l := PackedVector2Array([
		Vector2(-14, -4), Vector2(-26, 8), Vector2(-28, 14), Vector2(-22, 16), Vector2(-16, 12), Vector2(-12, 6)
	])
	var wing_r := PackedVector2Array([
		Vector2(14, -4), Vector2(26, 8), Vector2(28, 14), Vector2(22, 16), Vector2(16, 12), Vector2(12, 6)
	])
	var wing_panel_l := PackedVector2Array([
		Vector2(-15, -1), Vector2(-23, 9), Vector2(-22, 12), Vector2(-14, 4)
	])
	var wing_panel_r := PackedVector2Array([
		Vector2(15, -1), Vector2(23, 9), Vector2(22, 12), Vector2(14, 4)
	])
	var engine_l := PackedVector2Array([
		Vector2(-20, 12), Vector2(-24, 14), Vector2(-24, 18), Vector2(-20, 18), Vector2(-17, 14)
	])
	var engine_r := PackedVector2Array([
		Vector2(20, 12), Vector2(24, 14), Vector2(24, 18), Vector2(20, 18), Vector2(17, 14)
	])
	var cockpit := PackedVector2Array([
		Vector2(0, -22), Vector2(-4, -10), Vector2(-3, -2), Vector2(0, 0), Vector2(3, -2), Vector2(4, -10)
	])
	var cockpit_hi := PackedVector2Array([
		Vector2(0, -20), Vector2(-2, -12), Vector2(-1, -6), Vector2(0, -5), Vector2(1, -8), Vector2(1.5, -14)
	])
	var accent := Color(0.0, 1.0, 0.8, 1.0)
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
			{"points": wing_l, "color": Color(0.03, 0.2, 0.24, 1), "z": -1},
			{"points": wing_r, "color": Color(0.03, 0.2, 0.24, 1), "z": -1},
			{"points": body, "color": Color(0.02, 0.15, 0.18, 1), "z": 0},
			{"points": wing_panel_l, "color": Color(0.0, 0.7, 0.55, 0.25), "z": 0},
			{"points": wing_panel_r, "color": Color(0.0, 0.7, 0.55, 0.25), "z": 0},
			{"points": engine_l, "color": Color(0.015, 0.1, 0.13, 1), "z": 1},
			{"points": engine_r, "color": Color(0.015, 0.1, 0.13, 1), "z": 1},
			{"points": cockpit, "color": Color(0.0, 0.85, 0.7, 0.45), "z": 2},
			{"points": cockpit_hi, "color": Color(0.6, 1.0, 0.95, 0.3), "z": 3},
		],
		"lines": [
			{"points": perimeter, "color": Color(0.0, 1.0, 0.8, 0.35), "width": 10.0, "z": -2, "additive": true},
			{"points": PackedVector2Array([Vector2(0, 0), Vector2(0, 16)]), "color": Color(0.0, 1.0, 0.8, 0.2), "width": 1.0, "z": 1},
			{"points": PackedVector2Array([Vector2(-5, -16), Vector2(-9, -6), Vector2(-11, 4), Vector2(-9, 12)]), "color": Color(0.0, 1.0, 0.8, 0.12), "width": 0.8, "z": 1},
			{"points": PackedVector2Array([Vector2(5, -16), Vector2(9, -6), Vector2(11, 4), Vector2(9, 12)]), "color": Color(0.0, 1.0, 0.8, 0.12), "width": 0.8, "z": 1},
			{"points": PackedVector2Array([Vector2(-24, 18), Vector2(-20, 18), Vector2(-17, 14)]), "color": Color(0.0, 1.0, 0.8, 0.5), "width": 1.5, "z": 2},
			{"points": PackedVector2Array([Vector2(24, 18), Vector2(20, 18), Vector2(17, 14)]), "color": Color(0.0, 1.0, 0.8, 0.5), "width": 1.5, "z": 2},
			{"points": PackedVector2Array([Vector2(0, -30), Vector2(0, -22)]), "color": Color(0.0, 1.0, 0.8, 0.6), "width": 1.5, "z": 3},
			{"points": perimeter, "color": accent, "width": 2.0, "z": 4},
			{"points": PackedVector2Array([Vector2(-14, -4), Vector2(-26, 8), Vector2(-28, 14)]), "color": Color(0.0, 1.0, 0.8, 0.7), "width": 1.2, "z": 4},
			{"points": PackedVector2Array([Vector2(14, -4), Vector2(26, 8), Vector2(28, 14)]), "color": Color(0.0, 1.0, 0.8, 0.7), "width": 1.2, "z": 4},
		],
		"boosters": [
			{"x": 0.0, "y": 18.0, "w": 2.2},
			{"x": -20.5, "y": 17.0, "w": 1.5},
			{"x": 20.5, "y": 17.0, "w": 1.5},
		],
	}


func _viper() -> Dictionary:
	# Sleek forward-swept stealth interceptor with canard strakes, wingtip rails & twin nacelles
	var perim := PackedVector2Array([
		Vector2(0, -34), Vector2(-4, -22), Vector2(-9, -14), Vector2(-21, -10),
		Vector2(-11, -3), Vector2(-30, -18), Vector2(-33, -10), Vector2(-26, 6),
		Vector2(-18, 12), Vector2(-18, 17), Vector2(-13, 17), Vector2(-9, 13),
		Vector2(-5, 19), Vector2(0, 22), Vector2(5, 19), Vector2(9, 13),
		Vector2(13, 17), Vector2(18, 17), Vector2(18, 12), Vector2(26, 6),
		Vector2(33, -10), Vector2(30, -18), Vector2(11, -3), Vector2(21, -10),
		Vector2(9, -14), Vector2(4, -22), Vector2(0, -34)
	])
	var body := PackedVector2Array([
		Vector2(0, -34), Vector2(-5, -20), Vector2(-9, -10), Vector2(-10, 4),
		Vector2(-8, 14), Vector2(-5, 19), Vector2(0, 22), Vector2(5, 19),
		Vector2(8, 14), Vector2(10, 4), Vector2(9, -10), Vector2(5, -20)
	])
	var canard_l := PackedVector2Array([
		Vector2(-7, -14), Vector2(-21, -10), Vector2(-19, -5), Vector2(-8, -5)
	])
	var wing_l := PackedVector2Array([
		Vector2(-9, -4), Vector2(-30, -18), Vector2(-33, -10), Vector2(-26, 6), Vector2(-10, 12)
	])
	var bevel_l := PackedVector2Array([
		Vector2(-12, -1), Vector2(-27, -13), Vector2(-29, -7), Vector2(-23, 3), Vector2(-12, 6)
	])
	var nacelle_l := PackedVector2Array([
		Vector2(-13, 10), Vector2(-18, 12), Vector2(-18, 17), Vector2(-13, 17), Vector2(-10, 12)
	])
	var rail_l := PackedVector2Array([
		Vector2(-30, -21), Vector2(-32, -21), Vector2(-33, -9), Vector2(-29, -9)
	])
	var cockpit := PackedVector2Array([
		Vector2(0, -24), Vector2(-4, -12), Vector2(-3, -2), Vector2(0, 1), Vector2(3, -2), Vector2(4, -12)
	])
	var cockpit_hi := PackedVector2Array([
		Vector2(0, -21), Vector2(-1.8, -12), Vector2(-0.8, -5), Vector2(0.5, -5), Vector2(1.4, -13)
	])
	var accent := Color(1.0, 0.18, 0.38, 1.0)
	return {
		"name": "CRIMSON VIPER",
		"desc": "Aggressive twin-prong hunter. Forward-swept stealth wings and crimson plating. Strikes first.",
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
			{"points": canard_l, "color": Color(0.14, 0.02, 0.05, 1), "z": -1},
			{"points": _mx(canard_l), "color": Color(0.14, 0.02, 0.05, 1), "z": -1},
			{"points": wing_l, "color": Color(0.11, 0.015, 0.04, 1), "z": -1},
			{"points": _mx(wing_l), "color": Color(0.11, 0.015, 0.04, 1), "z": -1},
			{"points": body, "color": Color(0.16, 0.02, 0.055, 1), "z": 0},
			{"points": bevel_l, "color": Color(0.30, 0.035, 0.10, 0.7), "z": 0},
			{"points": _mx(bevel_l), "color": Color(0.30, 0.035, 0.10, 0.7), "z": 0},
			{"points": rail_l, "color": Color(0.08, 0.01, 0.03, 1), "z": 1},
			{"points": _mx(rail_l), "color": Color(0.08, 0.01, 0.03, 1), "z": 1},
			{"points": nacelle_l, "color": Color(0.07, 0.01, 0.025, 1), "z": 1},
			{"points": _mx(nacelle_l), "color": Color(0.07, 0.01, 0.025, 1), "z": 1},
			{"points": cockpit, "color": Color(0.95, 0.25, 0.45, 0.52), "z": 2},
			{"points": cockpit_hi, "color": Color(1.0, 0.82, 0.88, 0.36), "z": 3},
		],
		"lines": [
			{"points": perim, "color": Color(1.0, 0.16, 0.38, 0.34), "width": 9.5, "z": -2, "additive": true},
			{"points": PackedVector2Array([Vector2(0, -34), Vector2(0, -24)]), "color": Color(1.0, 0.65, 0.75, 0.75), "width": 1.5, "z": 3},
			{"points": PackedVector2Array([Vector2(0, 2), Vector2(0, 17)]), "color": Color(1.0, 0.22, 0.44, 0.25), "width": 1.0, "z": 1},
			{"points": PackedVector2Array([Vector2(-5, -18), Vector2(-8, -6), Vector2(-7, 11)]), "color": Color(1.0, 0.3, 0.48, 0.18), "width": 0.9, "z": 1},
			{"points": PackedVector2Array([Vector2(5, -18), Vector2(8, -6), Vector2(7, 11)]), "color": Color(1.0, 0.3, 0.48, 0.18), "width": 0.9, "z": 1},
			{"points": PackedVector2Array([Vector2(-18, 17), Vector2(-13, 17), Vector2(-10, 12)]), "color": Color(1.0, 0.35, 0.55, 0.65), "width": 1.4, "z": 2},
			{"points": PackedVector2Array([Vector2(18, 17), Vector2(13, 17), Vector2(10, 12)]), "color": Color(1.0, 0.35, 0.55, 0.65), "width": 1.4, "z": 2},
			{"points": PackedVector2Array([Vector2(-31, -21), Vector2(-31, -13)]), "color": Color(1.0, 0.65, 0.78, 0.9), "width": 1.5, "z": 4, "additive": true},
			{"points": PackedVector2Array([Vector2(31, -21), Vector2(31, -13)]), "color": Color(1.0, 0.65, 0.78, 0.9), "width": 1.5, "z": 4, "additive": true},
			{"points": perim, "color": accent, "width": 1.9, "z": 4},
		],
		"boosters": [
			{"x": 0.0, "y": 21.0, "w": 2.6},
			{"x": -15.5, "y": 17.0, "w": 1.7},
			{"x": 15.5, "y": 17.0, "w": 1.7},
		],
	}


func _phantom() -> Dictionary:
	# B-2 / YF-23 Stealth Flying Wing: chined radar-deflecting facets, shrouded exhausts, serrated edge
	var perim := PackedVector2Array([
		Vector2(0, -32), Vector2(-9, -15), Vector2(-18, -5), Vector2(-38, 11),
		Vector2(-35, 19), Vector2(-21, 14), Vector2(-13, 21), Vector2(-7, 20),
		Vector2(-4, 17), Vector2(0, 22), Vector2(4, 17), Vector2(7, 20),
		Vector2(13, 21), Vector2(21, 14), Vector2(35, 19), Vector2(38, 11),
		Vector2(18, -5), Vector2(9, -15), Vector2(0, -32)
	])
	var facet_l := PackedVector2Array([
		Vector2(0, -32), Vector2(-11, -12), Vector2(-4, 5), Vector2(0, -8)
	])
	var facet_m := PackedVector2Array([
		Vector2(0, -8), Vector2(-4, 5), Vector2(0, 17), Vector2(4, 5)
	])
	var ram_l := PackedVector2Array([
		Vector2(-15, -3), Vector2(-35, 11), Vector2(-32, 16), Vector2(-14, 11)
	])
	var intake_l := PackedVector2Array([
		Vector2(-6, -12), Vector2(-13, -3), Vector2(-11, 8), Vector2(-5, 6)
	])
	var shroud_l := PackedVector2Array([
		Vector2(-12, 14), Vector2(-12, 20), Vector2(-7, 20), Vector2(-6, 15)
	])
	var cockpit := PackedVector2Array([
		Vector2(0, -21), Vector2(-4, -10), Vector2(-2.5, -3), Vector2(0, -1), Vector2(2.5, -3), Vector2(4, -10)
	])
	var cockpit_hi := PackedVector2Array([
		Vector2(0, -19), Vector2(-1.6, -11), Vector2(-0.6, -5), Vector2(0.8, -6), Vector2(1.4, -12)
	])
	var accent := Color(0.68, 0.28, 1.0, 1.0)
	return {
		"name": "VOID PHANTOM",
		"desc": "Wide-bore stealth delta. Low-profile purple hull with a shrouded twin-vent drive.",
		"flame_base": Color(0.66, 0.24, 1.0, 0.85),
		"flame_core": Color(0.88, 0.72, 1.0, 0.95),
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
			{"points": perim, "color": Color(0.045, 0.02, 0.095, 1), "z": 0},
			{"points": ram_l, "color": Color(0.11, 0.045, 0.22, 0.85), "z": 0},
			{"points": _mx(ram_l), "color": Color(0.11, 0.045, 0.22, 0.85), "z": 0},
			{"points": intake_l, "color": Color(0.025, 0.01, 0.06, 1), "z": 1},
			{"points": _mx(intake_l), "color": Color(0.025, 0.01, 0.06, 1), "z": 1},
			{"points": facet_l, "color": Color(0.11, 0.055, 0.22, 1), "z": 1},
			{"points": _mx(facet_l), "color": Color(0.08, 0.04, 0.17, 1), "z": 1},
			{"points": facet_m, "color": Color(0.14, 0.075, 0.27, 1), "z": 2},
			{"points": shroud_l, "color": Color(0.02, 0.01, 0.05, 1), "z": 2},
			{"points": _mx(shroud_l), "color": Color(0.02, 0.01, 0.05, 1), "z": 2},
			{"points": cockpit, "color": Color(0.72, 0.42, 1.0, 0.52), "z": 3},
			{"points": cockpit_hi, "color": Color(0.95, 0.88, 1.0, 0.35), "z": 3},
		],
		"lines": [
			{"points": perim, "color": Color(0.68, 0.28, 1.0, 0.35), "width": 10.0, "z": -2, "additive": true},
			{"points": PackedVector2Array([Vector2(0, -32), Vector2(-4, 5), Vector2(0, 17), Vector2(4, 5), Vector2(0, -32)]), "color": Color(0.82, 0.52, 1.0, 0.45), "width": 1.1, "z": 2},
			{"points": PackedVector2Array([Vector2(-15, -3), Vector2(-13, 14)]), "color": Color(0.68, 0.28, 1.0, 0.25), "width": 0.9, "z": 2},
			{"points": PackedVector2Array([Vector2(15, -3), Vector2(13, 14)]), "color": Color(0.68, 0.28, 1.0, 0.25), "width": 0.9, "z": 2},
			{"points": PackedVector2Array([Vector2(-12, 20), Vector2(-7, 20)]), "color": Color(0.8, 0.45, 1.0, 0.75), "width": 1.5, "z": 3},
			{"points": PackedVector2Array([Vector2(12, 20), Vector2(7, 20)]), "color": Color(0.8, 0.45, 1.0, 0.75), "width": 1.5, "z": 3},
			{"points": PackedVector2Array([Vector2(0, -32), Vector2(0, -21)]), "color": Color(1, 0.88, 1, 0.75), "width": 1.5, "z": 3},
			{"points": perim, "color": accent, "width": 2.0, "z": 4},
		],
		"boosters": [
			{"x": -9.5, "y": 20.0, "w": 2.4},
			{"x": 9.5, "y": 20.0, "w": 2.4},
		],
	}


func _blaze() -> Dictionary:
	# Heavy Armored Twin-Boom Corvette: chined center citadel, extended gun booms & outboard turbines
	var body := PackedVector2Array([
		Vector2(0, -26), Vector2(-8, -21), Vector2(-11, -10), Vector2(-11, 8),
		Vector2(-8, 19), Vector2(-4, 22), Vector2(0, 23), Vector2(4, 22),
		Vector2(8, 19), Vector2(11, 8), Vector2(11, -10), Vector2(8, -21), Vector2(0, -26)
	])
	var boom_l := PackedVector2Array([
		Vector2(-13, -34), Vector2(-17, -34), Vector2(-19, -8), Vector2(-19, 17),
		Vector2(-12, 18), Vector2(-11, -8)
	])
	var wing_l := PackedVector2Array([
		Vector2(-18, -4), Vector2(-33, 4), Vector2(-34, 14), Vector2(-26, 17), Vector2(-18, 13)
	])
	var nac_l := PackedVector2Array([
		Vector2(-24, 3), Vector2(-29, 6), Vector2(-29, 19), Vector2(-22, 19), Vector2(-20, 12)
	])
	var deck := PackedVector2Array([
		Vector2(0, -18), Vector2(-7, -8), Vector2(-7, 11), Vector2(0, 17), Vector2(7, 11), Vector2(7, -8)
	])
	var louver_l := PackedVector2Array([
		Vector2(-20, 0), Vector2(-30, 6), Vector2(-30, 11), Vector2(-20, 8)
	])
	var cockpit := PackedVector2Array([
		Vector2(0, -20), Vector2(-5, -12), Vector2(-4, -3), Vector2(0, -1), Vector2(4, -3), Vector2(5, -12)
	])
	var cockpit_hi := PackedVector2Array([
		Vector2(0, -18), Vector2(-2.2, -12), Vector2(-1, -5), Vector2(1, -6), Vector2(1.8, -13)
	])
	var accent := Color(1.0, 0.72, 0.1, 1.0)
	return {
		"name": "SOLAR BLAZE",
		"desc": "Heavy gold-plated gunship. Extended twin rail-booms and armored nacelles built to soak hits.",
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
			{"points": wing_l, "color": Color(0.11, 0.065, 0.015, 1), "z": -1},
			{"points": _mx(wing_l), "color": Color(0.11, 0.065, 0.015, 1), "z": -1},
			{"points": louver_l, "color": Color(0.28, 0.17, 0.03, 0.78), "z": 0},
			{"points": _mx(louver_l), "color": Color(0.28, 0.17, 0.03, 0.78), "z": 0},
			{"points": boom_l, "color": Color(0.09, 0.055, 0.015, 1), "z": 0},
			{"points": _mx(boom_l), "color": Color(0.09, 0.055, 0.015, 1), "z": 0},
			{"points": body, "color": Color(0.15, 0.095, 0.02, 1), "z": 0},
			{"points": deck, "color": Color(0.24, 0.15, 0.03, 0.9), "z": 1},
			{"points": nac_l, "color": Color(0.07, 0.04, 0.01, 1), "z": 1},
			{"points": _mx(nac_l), "color": Color(0.07, 0.04, 0.01, 1), "z": 1},
			{"points": cockpit, "color": Color(1.0, 0.78, 0.22, 0.56), "z": 2},
			{"points": cockpit_hi, "color": Color(1.0, 0.96, 0.75, 0.42), "z": 3},
		],
		"lines": [
			{"points": body, "color": Color(1.0, 0.72, 0.1, 0.34), "width": 10.0, "z": -2, "additive": true},
			{"points": body, "color": accent, "width": 2.0, "z": 4},
			{"points": boom_l, "color": Color(1.0, 0.78, 0.18, 0.92), "width": 1.5, "z": 4},
			{"points": _mx(boom_l), "color": Color(1.0, 0.78, 0.18, 0.92), "width": 1.5, "z": 4},
			{"points": wing_l, "color": accent, "width": 1.3, "z": 4},
			{"points": _mx(wing_l), "color": accent, "width": 1.3, "z": 4},
			{"points": PackedVector2Array([Vector2(-15, -34), Vector2(-15, -24)]), "color": Color(1.0, 0.95, 0.55, 0.95), "width": 2.0, "z": 4, "additive": true},
			{"points": PackedVector2Array([Vector2(15, -34), Vector2(15, -24)]), "color": Color(1.0, 0.95, 0.55, 0.95), "width": 2.0, "z": 4, "additive": true},
			{"points": PackedVector2Array([Vector2(-29, 19), Vector2(-22, 19)]), "color": Color(1.0, 0.85, 0.3, 0.75), "width": 1.5, "z": 2},
			{"points": PackedVector2Array([Vector2(29, 19), Vector2(22, 19)]), "color": Color(1.0, 0.85, 0.3, 0.75), "width": 1.5, "z": 2},
			{"points": PackedVector2Array([Vector2(0, 2), Vector2(0, 16)]), "color": Color(1.0, 0.8, 0.25, 0.35), "width": 1.1, "z": 2},
		],
		"boosters": [
			{"x": 0.0, "y": 22.0, "w": 2.6},
			{"x": -25.5, "y": 19.0, "w": 2.1},
			{"x": 25.5, "y": 19.0, "w": 2.1},
		],
	}


func _shard() -> Dictionary:
	# Hypersonic Mach-5 Waverider: blended stealth chines, twin intake cones & split tail fins
	var perim := PackedVector2Array([
		Vector2(0, -39), Vector2(-4, -24), Vector2(-7, -11), Vector2(-25, 10),
		Vector2(-23, 17), Vector2(-14, 15), Vector2(-11, 24), Vector2(-6, 19),
		Vector2(-3, 21), Vector2(0, 23), Vector2(3, 21), Vector2(6, 19),
		Vector2(11, 24), Vector2(14, 15), Vector2(23, 17), Vector2(25, 10),
		Vector2(7, -11), Vector2(4, -24), Vector2(0, -39)
	])
	var body := PackedVector2Array([
		Vector2(0, -39), Vector2(-4, -24), Vector2(-7, -11), Vector2(-8, 6),
		Vector2(-6, 19), Vector2(-3, 21), Vector2(0, 23), Vector2(3, 21),
		Vector2(6, 19), Vector2(8, 6), Vector2(7, -11), Vector2(4, -24)
	])
	var wing_l := PackedVector2Array([
		Vector2(-7, -8), Vector2(-25, 10), Vector2(-23, 17), Vector2(-8, 13)
	])
	var stab_l := PackedVector2Array([
		Vector2(-6, 10), Vector2(-13, 17), Vector2(-11, 24), Vector2(-6, 19)
	])
	var cone_l := PackedVector2Array([
		Vector2(-5, -14), Vector2(-13, 2), Vector2(-9, 6), Vector2(-5, -2)
	])
	var spine := PackedVector2Array([
		Vector2(0, -14), Vector2(-4.5, 2), Vector2(0, 15), Vector2(4.5, 2)
	])
	var cockpit := PackedVector2Array([
		Vector2(0, -28), Vector2(-3, -15), Vector2(-2, -6), Vector2(0, -4), Vector2(2, -6), Vector2(3, -15)
	])
	var cockpit_hi := PackedVector2Array([
		Vector2(0, -26), Vector2(-1.2, -16), Vector2(0, -9), Vector2(1, -15)
	])
	var accent := Color(0.72, 0.95, 1.0, 1.0)
	return {
		"name": "ICE SHARD",
		"desc": "Mach-5 waverider interceptor. Sleek frost-titanium chines built for blinding speed.",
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
			{"points": stab_l, "color": Color(0.04, 0.12, 0.18, 1), "z": -1},
			{"points": _mx(stab_l), "color": Color(0.04, 0.12, 0.18, 1), "z": -1},
			{"points": wing_l, "color": Color(0.04, 0.13, 0.19, 1), "z": -1},
			{"points": _mx(wing_l), "color": Color(0.04, 0.13, 0.19, 1), "z": -1},
			{"points": body, "color": Color(0.03, 0.10, 0.15, 1), "z": 0},
			{"points": cone_l, "color": Color(0.14, 0.36, 0.48, 0.65), "z": 1},
			{"points": _mx(cone_l), "color": Color(0.14, 0.36, 0.48, 0.65), "z": 1},
			{"points": spine, "color": Color(0.18, 0.42, 0.56, 0.9), "z": 2},
			{"points": cockpit, "color": Color(0.6, 0.94, 1.0, 0.58), "z": 2},
			{"points": cockpit_hi, "color": Color(1.0, 1.0, 1.0, 0.48), "z": 3},
		],
		"lines": [
			{"points": perim, "color": Color(0.65, 0.94, 1.0, 0.34), "width": 8.5, "z": -2, "additive": true},
			{"points": spine, "color": Color(0.9, 1.0, 1.0, 0.65), "width": 1.1, "z": 3},
			{"points": PackedVector2Array([Vector2(-7, -8), Vector2(-25, 10), Vector2(-23, 17)]), "color": Color(0.75, 0.95, 1.0, 0.72), "width": 1.2, "z": 4},
			{"points": PackedVector2Array([Vector2(7, -8), Vector2(25, 10), Vector2(23, 17)]), "color": Color(0.75, 0.95, 1.0, 0.72), "width": 1.2, "z": 4},
			{"points": PackedVector2Array([Vector2(0, -39), Vector2(0, -28)]), "color": Color(1, 1, 1, 0.95), "width": 1.5, "z": 3, "additive": true},
			{"points": perim, "color": accent, "width": 1.8, "z": 4},
		],
		"boosters": [
			{"x": 0.0, "y": 23.0, "w": 2.3},
		],
	}


func _wasp() -> Dictionary:
	# Cyber-aerospace Tandem-Wing Hornet Fighter (sleek twin-blade gunship, zero chunky stripes)
	var body := PackedVector2Array([
		Vector2(0, -28), Vector2(-5, -17), Vector2(-7, -5), Vector2(-7, 8),
		Vector2(-4, 18), Vector2(0, 26), Vector2(4, 18), Vector2(7, 8),
		Vector2(7, -5), Vector2(5, -17), Vector2(0, -28)
	])
	var mand_l := PackedVector2Array([
		Vector2(-4, -18), Vector2(-8, -32), Vector2(-5, -32), Vector2(-1.5, -19)
	])
	var canard_l := PackedVector2Array([
		Vector2(-7, -10), Vector2(-20, -14), Vector2(-21, -7), Vector2(-7, -2)
	])
	var wing_l := PackedVector2Array([
		Vector2(-7, 0), Vector2(-30, 8), Vector2(-28, 15), Vector2(-14, 13), Vector2(-7, 10)
	])
	var pod_l := PackedVector2Array([
		Vector2(-10, 10), Vector2(-15, 12), Vector2(-14, 18), Vector2(-9, 17)
	])
	var trim_l := PackedVector2Array([
		Vector2(-10, 2), Vector2(-25, 8), Vector2(-24, 11), Vector2(-11, 8)
	])
	var cockpit := PackedVector2Array([
		Vector2(0, -20), Vector2(-3.5, -10), Vector2(-2.5, -1), Vector2(0, 2), Vector2(2.5, -1), Vector2(3.5, -10)
	])
	var cockpit_hi := PackedVector2Array([
		Vector2(0, -18), Vector2(-1.5, -10), Vector2(-0.5, -3), Vector2(1.2, -10)
	])
	var accent := Color(0.28, 1.0, 0.42, 1.0)
	return {
		"name": "EMERALD WASP",
		"desc": "Tandem-wing tactical interceptor. Dual razor blades with twin underwing thrusters.",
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
		"scale": 0.85,
		"bullet_shape": "dart",
		"bullet_width": 2.2,
		"bullet_glow_width": 7.0,
		"explosion_color": Color(0.35, 1.0, 0.4, 1.0),
		"accent": accent,
		"polygons": [
			{"points": canard_l, "color": Color(0.025, 0.14, 0.055, 1), "z": -1},
			{"points": _mx(canard_l), "color": Color(0.025, 0.14, 0.055, 1), "z": -1},
			{"points": wing_l, "color": Color(0.02, 0.11, 0.045, 1), "z": -1},
			{"points": _mx(wing_l), "color": Color(0.02, 0.11, 0.045, 1), "z": -1},
			{"points": trim_l, "color": Color(0.06, 0.34, 0.13, 0.72), "z": 0},
			{"points": _mx(trim_l), "color": Color(0.06, 0.34, 0.13, 0.72), "z": 0},
			{"points": mand_l, "color": Color(0.04, 0.22, 0.08, 1), "z": 1},
			{"points": _mx(mand_l), "color": Color(0.04, 0.22, 0.08, 1), "z": 1},
			{"points": body, "color": Color(0.02, 0.10, 0.04, 1), "z": 0},
			{"points": pod_l, "color": Color(0.015, 0.08, 0.03, 1), "z": 1},
			{"points": _mx(pod_l), "color": Color(0.015, 0.08, 0.03, 1), "z": 1},
			{"points": cockpit, "color": Color(0.45, 1.0, 0.55, 0.55), "z": 2},
			{"points": cockpit_hi, "color": Color(0.9, 1.0, 0.9, 0.42), "z": 3},
		],
		"lines": [
			{"points": body, "color": Color(0.28, 1.0, 0.42, 0.34), "width": 9.0, "z": -2, "additive": true},
			{"points": body, "color": accent, "width": 1.9, "z": 4},
			{"points": canard_l, "color": Color(0.55, 1.0, 0.45, 0.8), "width": 1.2, "z": 4},
			{"points": _mx(canard_l), "color": Color(0.55, 1.0, 0.45, 0.8), "width": 1.2, "z": 4},
			{"points": wing_l, "color": accent, "width": 1.3, "z": 4},
			{"points": _mx(wing_l), "color": accent, "width": 1.3, "z": 4},
			{"points": PackedVector2Array([Vector2(-15, 18), Vector2(-9, 17)]), "color": Color(0.45, 1.0, 0.5, 0.75), "width": 1.4, "z": 2},
			{"points": PackedVector2Array([Vector2(15, 18), Vector2(9, 17)]), "color": Color(0.45, 1.0, 0.5, 0.75), "width": 1.4, "z": 2},
			{"points": PackedVector2Array([Vector2(-6, -32), Vector2(-6, -24)]), "color": Color(0.9, 1.0, 0.45, 0.9), "width": 1.4, "z": 4, "additive": true},
			{"points": PackedVector2Array([Vector2(6, -32), Vector2(6, -24)]), "color": Color(0.9, 1.0, 0.45, 0.9), "width": 1.4, "z": 4, "additive": true},
			{"points": PackedVector2Array([Vector2(0, 6), Vector2(0, 24)]), "color": Color(0.45, 1.0, 0.55, 0.6), "width": 1.2, "z": 3},
		],
		"boosters": [
			{"x": 0.0, "y": 25.0, "w": 2.0},
			{"x": -11.5, "y": 17.5, "w": 1.6},
			{"x": 11.5, "y": 17.5, "w": 1.6},
		],
	}


func _titan() -> Dictionary:
	# Capital Heavy Siege Destroyer: split-prow hammerhead bow, stepped armor deck, quad rail sponsons
	var hull := PackedVector2Array([
		Vector2(-3, -21), Vector2(-6, -29), Vector2(-13, -25), Vector2(-15, -13),
		Vector2(-18, -2), Vector2(-17, 13), Vector2(-11, 21), Vector2(-5, 24),
		Vector2(0, 25), Vector2(5, 24), Vector2(11, 21), Vector2(17, 13),
		Vector2(18, -2), Vector2(15, -13), Vector2(13, -25), Vector2(6, -29), Vector2(3, -21), Vector2(-3, -21)
	])
	var sponson_l := PackedVector2Array([
		Vector2(-16, -9), Vector2(-35, -3), Vector2(-37, 10), Vector2(-28, 19), Vector2(-16, 15)
	])
	var bevel_l := PackedVector2Array([
		Vector2(-18, -4), Vector2(-32, 0), Vector2(-33, 8), Vector2(-18, 10)
	])
	var barrel_l := PackedVector2Array([
		Vector2(-30, -14), Vector2(-34, -14), Vector2(-35, 4), Vector2(-30, 4)
	])
	var nac_l := PackedVector2Array([
		Vector2(-19, 11), Vector2(-26, 13), Vector2(-25, 21), Vector2(-18, 20), Vector2(-16, 14)
	])
	var bridge := PackedVector2Array([
		Vector2(0, -13), Vector2(-9, -2), Vector2(-7, 13), Vector2(0, 17), Vector2(7, 13), Vector2(9, -2)
	])
	var cockpit := PackedVector2Array([
		Vector2(0, -9), Vector2(-5, -1), Vector2(-3.5, 6), Vector2(0, 8), Vector2(3.5, 6), Vector2(5, -1)
	])
	var cockpit_hi := PackedVector2Array([
		Vector2(0, -7), Vector2(-2.4, -1), Vector2(0, 3), Vector2(2.4, -1)
	])
	var accent := Color(1.0, 0.22, 0.85, 1.0)
	return {
		"name": "PLASMA TITAN",
		"desc": "Capital siege destroyer. Hammerhead split prow with quad sponson rails and triple plasma drive.",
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
		"scale": 1.25,
		"bullet_shape": "orb",
		"bullet_width": 5.0,
		"bullet_glow_width": 13.0,
		"explosion_color": Color(1.0, 0.25, 0.85, 1.0),
		"accent": accent,
		"polygons": [
			{"points": barrel_l, "color": Color(0.08, 0.015, 0.07, 1), "z": -1},
			{"points": _mx(barrel_l), "color": Color(0.08, 0.015, 0.07, 1), "z": -1},
			{"points": sponson_l, "color": Color(0.11, 0.015, 0.09, 1), "z": -1},
			{"points": _mx(sponson_l), "color": Color(0.11, 0.015, 0.09, 1), "z": -1},
			{"points": hull, "color": Color(0.14, 0.02, 0.12, 1), "z": 0},
			{"points": bevel_l, "color": Color(0.28, 0.04, 0.24, 0.78), "z": 0},
			{"points": _mx(bevel_l), "color": Color(0.28, 0.04, 0.24, 0.78), "z": 0},
			{"points": nac_l, "color": Color(0.07, 0.01, 0.06, 1), "z": 1},
			{"points": _mx(nac_l), "color": Color(0.07, 0.01, 0.06, 1), "z": 1},
			{"points": bridge, "color": Color(0.21, 0.035, 0.18, 1), "z": 1},
			{"points": cockpit, "color": Color(1.0, 0.42, 0.92, 0.62), "z": 2},
			{"points": cockpit_hi, "color": Color(1.0, 0.92, 1.0, 0.45), "z": 3},
		],
		"lines": [
			{"points": hull, "color": Color(1.0, 0.22, 0.85, 0.36), "width": 10.5, "z": -2, "additive": true},
			{"points": hull, "color": accent, "width": 2.1, "z": 4},
			{"points": sponson_l, "color": accent, "width": 1.4, "z": 4},
			{"points": _mx(sponson_l), "color": accent, "width": 1.4, "z": 4},
			{"points": bridge, "color": Color(1.0, 0.5, 0.92, 0.72), "width": 1.3, "z": 3},
			{"points": PackedVector2Array([Vector2(-32, -14), Vector2(-32, -3)]), "color": Color(1.0, 0.7, 0.96, 0.95), "width": 1.7, "z": 4, "additive": true},
			{"points": PackedVector2Array([Vector2(32, -14), Vector2(32, -3)]), "color": Color(1.0, 0.7, 0.96, 0.95), "width": 1.7, "z": 4, "additive": true},
			{"points": PackedVector2Array([Vector2(0, -21), Vector2(0, -13)]), "color": Color(1.0, 0.7, 0.98, 0.85), "width": 2.0, "z": 3, "additive": true},
			{"points": PackedVector2Array([Vector2(-25, 21), Vector2(-18, 20)]), "color": Color(1.0, 0.4, 0.9, 0.75), "width": 1.5, "z": 2},
			{"points": PackedVector2Array([Vector2(25, 21), Vector2(18, 20)]), "color": Color(1.0, 0.4, 0.9, 0.75), "width": 1.5, "z": 2},
		],
		"boosters": [
			{"x": 0.0, "y": 24.0, "w": 3.0},
			{"x": -21.5, "y": 20.5, "w": 2.2},
			{"x": 21.5, "y": 20.5, "w": 2.2},
		],
	}


func _raptor() -> Dictionary:
	# Variable-Sweep F-14/ADF Aerospace Interceptor: swept chevron wings, twin vertical tails & arc rails
	var perim := PackedVector2Array([
		Vector2(0, -34), Vector2(-5, -21), Vector2(-8, -11), Vector2(-12, -3),
		Vector2(-34, 11), Vector2(-32, 18), Vector2(-21, 15), Vector2(-13, 14),
		Vector2(-11, 22), Vector2(-7, 22), Vector2(-4, 21), Vector2(0, 23),
		Vector2(4, 21), Vector2(7, 22), Vector2(11, 22), Vector2(13, 14),
		Vector2(21, 15), Vector2(32, 18), Vector2(34, 11), Vector2(12, -3),
		Vector2(8, -11), Vector2(5, -21), Vector2(0, -34)
	])
	var body := PackedVector2Array([
		Vector2(0, -34), Vector2(-5, -21), Vector2(-8, -11), Vector2(-10, 4),
		Vector2(-7, 21), Vector2(-3, 22), Vector2(0, 23), Vector2(3, 22),
		Vector2(7, 21), Vector2(10, 4), Vector2(8, -11), Vector2(5, -21)
	])
	var wing_l := PackedVector2Array([
		Vector2(-10, -4), Vector2(-34, 11), Vector2(-32, 18), Vector2(-10, 13)
	])
	var bevel_l := PackedVector2Array([
		Vector2(-12, 0), Vector2(-30, 12), Vector2(-28, 16), Vector2(-11, 11)
	])
	var fin_l := PackedVector2Array([
		Vector2(-8, 11), Vector2(-14, 17), Vector2(-11, 24), Vector2(-6, 19)
	])
	var pylon_l := PackedVector2Array([
		Vector2(-32, 4), Vector2(-35, 4), Vector2(-35, 16), Vector2(-32, 16)
	])
	var cockpit := PackedVector2Array([
		Vector2(0, -24), Vector2(-4, -12), Vector2(-3, -2), Vector2(0, 0), Vector2(3, -2), Vector2(4, -12)
	])
	var cockpit_hi := PackedVector2Array([
		Vector2(0, -22), Vector2(-1.6, -12), Vector2(-0.5, -5), Vector2(1.2, -13)
	])
	var accent := Color(0.25, 0.82, 1.0, 1.0)
	return {
		"name": "STORM RAPTOR",
		"desc": "Variable-sweep electric interceptor. Canted twin tail fins and wingtip arc-rail emitters.",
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
			{"points": fin_l, "color": Color(0.04, 0.12, 0.22, 1), "z": -1},
			{"points": _mx(fin_l), "color": Color(0.04, 0.12, 0.22, 1), "z": -1},
			{"points": wing_l, "color": Color(0.035, 0.10, 0.19, 1), "z": -1},
			{"points": _mx(wing_l), "color": Color(0.035, 0.10, 0.19, 1), "z": -1},
			{"points": body, "color": Color(0.03, 0.08, 0.15, 1), "z": 0},
			{"points": bevel_l, "color": Color(0.08, 0.22, 0.38, 0.75), "z": 0},
			{"points": _mx(bevel_l), "color": Color(0.08, 0.22, 0.38, 0.75), "z": 0},
			{"points": pylon_l, "color": Color(0.05, 0.14, 0.24, 1), "z": 1},
			{"points": _mx(pylon_l), "color": Color(0.05, 0.14, 0.24, 1), "z": 1},
			{"points": cockpit, "color": Color(0.45, 0.9, 1.0, 0.58), "z": 2},
			{"points": cockpit_hi, "color": Color(0.95, 1.0, 1.0, 0.45), "z": 3},
		],
		"lines": [
			{"points": perim, "color": Color(0.25, 0.82, 1.0, 0.35), "width": 9.5, "z": -2, "additive": true},
			{"points": PackedVector2Array([Vector2(0, -34), Vector2(0, -24)]), "color": Color(0.85, 0.98, 1.0, 0.92), "width": 1.6, "z": 3},
			{"points": PackedVector2Array([Vector2(-7, -14), Vector2(-10, 10)]), "color": Color(1.0, 0.92, 0.35, 0.42), "width": 1.0, "z": 2},
			{"points": PackedVector2Array([Vector2(7, -14), Vector2(10, 10)]), "color": Color(1.0, 0.92, 0.35, 0.42), "width": 1.0, "z": 2},
			{"points": PackedVector2Array([Vector2(-33.5, 4), Vector2(-33.5, 15)]), "color": Color(1.0, 0.95, 0.45, 0.95), "width": 1.5, "z": 4, "additive": true},
			{"points": PackedVector2Array([Vector2(33.5, 4), Vector2(33.5, 15)]), "color": Color(1.0, 0.95, 0.45, 0.95), "width": 1.5, "z": 4, "additive": true},
			{"points": PackedVector2Array([Vector2(-12, -3), Vector2(-34, 11)]), "color": Color(0.5, 0.9, 1.0, 0.78), "width": 1.3, "z": 4},
			{"points": PackedVector2Array([Vector2(12, -3), Vector2(34, 11)]), "color": Color(0.5, 0.9, 1.0, 0.78), "width": 1.3, "z": 4},
			{"points": perim, "color": accent, "width": 1.9, "z": 4},
		],
		"boosters": [
			{"x": 0.0, "y": 23.0, "w": 2.1},
			{"x": -7.0, "y": 21.5, "w": 1.9},
			{"x": 7.0, "y": 21.5, "w": 1.9},
		],
	}


func _reaper() -> Dictionary:
	# Sleek Stealth Crescent-Scythe Night-Ops Fighter: smooth geometric blades, twin nacelles
	var perim := PackedVector2Array([
		Vector2(0, -32), Vector2(-4, -20), Vector2(-8, -7), Vector2(-23, -16),
		Vector2(-36, -6), Vector2(-33, 6), Vector2(-22, 11), Vector2(-17, 15),
		Vector2(-12, 16), Vector2(-8, 12), Vector2(-5, 19), Vector2(0, 23),
		Vector2(5, 19), Vector2(8, 12), Vector2(12, 16), Vector2(17, 15),
		Vector2(22, 11), Vector2(33, 6), Vector2(36, -6), Vector2(23, -16),
		Vector2(8, -7), Vector2(4, -20), Vector2(0, -32)
	])
	var body := PackedVector2Array([
		Vector2(0, -32), Vector2(-5, -18), Vector2(-8, -5), Vector2(-8, 12),
		Vector2(-4, 20), Vector2(0, 23), Vector2(4, 20), Vector2(8, 12),
		Vector2(8, -5), Vector2(5, -18)
	])
	var scythe_l := PackedVector2Array([
		Vector2(-8, -7), Vector2(-23, -16), Vector2(-36, -6), Vector2(-33, 6), Vector2(-20, 10), Vector2(-8, 12)
	])
	var blade_bevel_l := PackedVector2Array([
		Vector2(-11, -5), Vector2(-23, -12), Vector2(-32, -4), Vector2(-28, 4), Vector2(-14, 7)
	])
	var nac_l := PackedVector2Array([
		Vector2(-12, 10), Vector2(-18, 12), Vector2(-17, 17), Vector2(-12, 17), Vector2(-9, 12)
	])
	var cockpit := PackedVector2Array([
		Vector2(0, -20), Vector2(-4, -8), Vector2(-2.5, 2), Vector2(0, 5), Vector2(2.5, 2), Vector2(4, -8)
	])
	var cockpit_hi := PackedVector2Array([
		Vector2(0, -17), Vector2(-1.5, -8), Vector2(-0.4, 0), Vector2(1.2, -9)
	])
	var accent := Color(0.95, 0.14, 0.22, 1.0)
	return {
		"name": "OBSIDIAN REAPER",
		"desc": "Stealth crescent-scythe hunter with swept carbon blades and a dark crimson core.",
		"flame_base": Color(0.85, 0.08, 0.14, 0.85),
		"flame_core": Color(1.0, 0.55, 0.35, 0.92),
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
			{"points": scythe_l, "color": Color(0.035, 0.012, 0.02, 1), "z": -1},
			{"points": _mx(scythe_l), "color": Color(0.035, 0.012, 0.02, 1), "z": -1},
			{"points": blade_bevel_l, "color": Color(0.16, 0.025, 0.05, 0.82), "z": 0},
			{"points": _mx(blade_bevel_l), "color": Color(0.16, 0.025, 0.05, 0.82), "z": 0},
			{"points": body, "color": Color(0.02, 0.01, 0.02, 1), "z": 0},
			{"points": nac_l, "color": Color(0.06, 0.015, 0.025, 1), "z": 1},
			{"points": _mx(nac_l), "color": Color(0.06, 0.015, 0.025, 1), "z": 1},
			{"points": cockpit, "color": Color(1.0, 0.18, 0.2, 0.6), "z": 2},
			{"points": cockpit_hi, "color": Color(1.0, 0.78, 0.78, 0.42), "z": 3},
		],
		"lines": [
			{"points": perim, "color": Color(0.95, 0.12, 0.2, 0.36), "width": 10.0, "z": -2, "additive": true},
			{"points": PackedVector2Array([Vector2(0, -32), Vector2(0, -20)]), "color": Color(1.0, 0.5, 0.45, 0.9), "width": 1.6, "z": 3},
			{"points": PackedVector2Array([Vector2(-23, -16), Vector2(-36, -6), Vector2(-33, 6)]), "color": Color(1.0, 0.3, 0.35, 0.85), "width": 1.4, "z": 4, "additive": true},
			{"points": PackedVector2Array([Vector2(23, -16), Vector2(36, -6), Vector2(33, 6)]), "color": Color(1.0, 0.3, 0.35, 0.85), "width": 1.4, "z": 4, "additive": true},
			{"points": PackedVector2Array([Vector2(-17, 17), Vector2(-12, 17)]), "color": Color(1.0, 0.25, 0.3, 0.7), "width": 1.4, "z": 2},
			{"points": PackedVector2Array([Vector2(17, 17), Vector2(12, 17)]), "color": Color(1.0, 0.25, 0.3, 0.7), "width": 1.4, "z": 2},
			{"points": perim, "color": accent, "width": 1.9, "z": 4},
		],
		"boosters": [
			{"x": 0.0, "y": 22.5, "w": 2.7},
			{"x": -14.5, "y": 17.5, "w": 1.7},
			{"x": 14.5, "y": 17.5, "w": 1.7},
		],
	}


func _drifter() -> Dictionary:
	# Faceted Orbital Prism Starfighter: supersonic titanium frame, compound crystal wings & tip fins
	var perim := PackedVector2Array([
		Vector2(0, -36), Vector2(-5, -19), Vector2(-9, -4), Vector2(-31, 9),
		Vector2(-32, 17), Vector2(-22, 16), Vector2(-13, 13), Vector2(-12, 19),
		Vector2(-7, 18), Vector2(-4, 22), Vector2(0, 25), Vector2(4, 22),
		Vector2(7, 18), Vector2(12, 19), Vector2(13, 13), Vector2(22, 16),
		Vector2(32, 17), Vector2(31, 9), Vector2(9, -4), Vector2(5, -19), Vector2(0, -36)
	])
	var body := PackedVector2Array([
		Vector2(0, -36), Vector2(-5, -19), Vector2(-9, -4), Vector2(-8, 12),
		Vector2(-4, 22), Vector2(0, 25), Vector2(4, 22), Vector2(8, 12),
		Vector2(9, -4), Vector2(5, -19)
	])
	var wing_l := PackedVector2Array([
		Vector2(-8, -2), Vector2(-31, 9), Vector2(-32, 17), Vector2(-21, 16), Vector2(-8, 11)
	])
	var tip_l := PackedVector2Array([
		Vector2(-30, 4), Vector2(-34, 7), Vector2(-34, 18), Vector2(-30, 17)
	])
	var facet_l := PackedVector2Array([
		Vector2(0, -36), Vector2(-8, -2), Vector2(-2, 7), Vector2(0, -10)
	])
	var facet_r := _mx(facet_l)
	var facet_low := PackedVector2Array([
		Vector2(0, -10), Vector2(-2.5, 7), Vector2(0, 18), Vector2(2.5, 7)
	])
	var crystal_l := PackedVector2Array([
		Vector2(-11, 2), Vector2(-26, 10), Vector2(-22, 13), Vector2(-11, 9)
	])
	var shroud_l := PackedVector2Array([
		Vector2(-12, 13), Vector2(-12, 19), Vector2(-7, 18), Vector2(-7, 12)
	])
	var accent := Color(0.88, 0.95, 1.0, 1.0)
	return {
		"name": "AURORA DRIFTER",
		"desc": "Faceted quantum prism fighter. Multi-spectral crystal armor over a sleek orbital frame.",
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
		"scale": 0.95,
		"bullet_shape": "beam",
		"bullet_width": 2.8,
		"bullet_glow_width": 16.0,
		"explosion_color": Color(0.85, 0.7, 1.0, 1.0),
		"accent": accent,
		"polygons": [
			{"points": tip_l, "color": Color(0.10, 0.06, 0.24, 1), "z": -1},
			{"points": _mx(tip_l), "color": Color(0.05, 0.14, 0.24, 1), "z": -1},
			{"points": wing_l, "color": Color(0.07, 0.05, 0.16, 1), "z": -1},
			{"points": _mx(wing_l), "color": Color(0.05, 0.09, 0.18, 1), "z": -1},
			{"points": body, "color": Color(0.05, 0.04, 0.11, 1), "z": 0},
			{"points": facet_l, "color": Color(0.55, 0.28, 1.0, 0.55), "z": 1},
			{"points": facet_r, "color": Color(0.25, 0.88, 1.0, 0.55), "z": 1},
			{"points": facet_low, "color": Color(1.0, 0.45, 0.88, 0.5), "z": 2},
			{"points": crystal_l, "color": Color(0.28, 0.85, 1.0, 0.46), "z": 2},
			{"points": _mx(crystal_l), "color": Color(0.65, 0.35, 1.0, 0.46), "z": 2},
			{"points": shroud_l, "color": Color(0.03, 0.03, 0.09, 1), "z": 2},
			{"points": _mx(shroud_l), "color": Color(0.03, 0.03, 0.09, 1), "z": 2},
		],
		"lines": [
			{"points": perim, "color": Color(0.7, 0.65, 1.0, 0.34), "width": 9.5, "z": -2, "additive": true},
			{"points": PackedVector2Array([Vector2(-8, -2), Vector2(-31, 9)]), "color": Color(0.6, 0.35, 1.0, 0.85), "width": 1.2, "z": 4},
			{"points": PackedVector2Array([Vector2(8, -2), Vector2(31, 9)]), "color": Color(0.3, 0.9, 1.0, 0.85), "width": 1.2, "z": 4},
			{"points": PackedVector2Array([Vector2(0, -36), Vector2(0, 18)]), "color": Color(1, 1, 1, 0.65), "width": 1.2, "z": 3, "additive": true},
			{"points": PackedVector2Array([Vector2(0, -36), Vector2(-2.5, 7)]), "color": Color(0.9, 0.55, 1.0, 0.65), "width": 1.0, "z": 3},
			{"points": PackedVector2Array([Vector2(0, -36), Vector2(2.5, 7)]), "color": Color(0.55, 0.95, 1.0, 0.65), "width": 1.0, "z": 3},
			{"points": perim, "color": accent, "width": 1.8, "z": 4},
		],
		"boosters": [
			{"x": 0.0, "y": 24.5, "w": 2.4},
			{"x": -9.5, "y": 19.0, "w": 1.4},
			{"x": 9.5, "y": 19.0, "w": 1.4},
		],
	}
