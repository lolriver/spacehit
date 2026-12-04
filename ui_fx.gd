extends RefCounted
class_name UIFX

## Reusable Godot 4.7 UI Animation, Holo-Backdrop, Focus & Mobile Safe-Area Controller.
## Follows godot-ui-control (offset_transform_*, focus styling) & game-ui-ux rules.

const UI_HOLO_SHADER: Shader = preload("res://shaders/ui_holo.gdshader")

static var _holo_materials: Array[ShaderMaterial] = []

static func apply_holo_backdrop(rect: ColorRect, tint: Color, bg_alpha: float = 0.85, grid_str: float = 0.14, high_vfx: bool = true) -> void:
	if not rect:
		return
	var mat: ShaderMaterial = null
	if rect.material is ShaderMaterial and (rect.material as ShaderMaterial).shader == UI_HOLO_SHADER:
		mat = rect.material as ShaderMaterial
	else:
		mat = ShaderMaterial.new()
		mat.shader = UI_HOLO_SHADER
		rect.material = mat
		_holo_materials.append(mat)

	var base_c := rect.color
	mat.set_shader_parameter("bg_color", Color(base_c.r, base_c.g, base_c.b, bg_alpha))
	mat.set_shader_parameter("tint_color", tint)
	mat.set_shader_parameter("grid_strength", grid_str if high_vfx else 0.0)
	mat.set_shader_parameter("scanline_strength", 0.22 if high_vfx else 0.08)
	mat.set_shader_parameter("anim_speed", 1.0 if high_vfx else 0.0)

static func set_holo_quality(high: bool) -> void:
	for i in range(_holo_materials.size() - 1, -1, -1):
		var mat := _holo_materials[i]
		if not is_instance_valid(mat):
			_holo_materials.remove_at(i)
			continue
		mat.set_shader_parameter("grid_strength", 0.14 if high else 0.0)
		mat.set_shader_parameter("scanline_strength", 0.22 if high else 0.08)
		mat.set_shader_parameter("anim_speed", 1.0 if high else 0.0)

static func wire_buttons_recursive(root: Node, play_click: bool = true) -> void:
	if not root:
		return
	if root is BaseButton:
		wire_button(root as BaseButton, play_click)
	for child in root.get_children():
		wire_buttons_recursive(child, play_click)

static func wire_button(btn: BaseButton, play_click: bool = true) -> void:
	if not is_instance_valid(btn) or btn.has_meta("_uifx_wired"):
		return
	btn.set_meta("_uifx_wired", true)
	if btn is Button and (btn as Button).flat:
		return

	# Godot 4.7 offset_transform_* never fights VBoxContainer/HBoxContainer sizing!
	btn.offset_transform_enabled = true
	btn.offset_transform_pivot_ratio = Vector2(0.5, 0.5)

	btn.mouse_entered.connect(func():
		if not btn.disabled:
			_tween_button_scale(btn, Vector2(1.03, 1.03), 0.10, Tween.TRANS_CUBIC)
	)
	btn.mouse_exited.connect(func():
		_tween_button_scale(btn, Vector2.ONE, 0.12, Tween.TRANS_CUBIC)
	)
	btn.focus_entered.connect(func():
		if not btn.disabled:
			_tween_button_scale(btn, Vector2(1.03, 1.03), 0.10, Tween.TRANS_CUBIC)
	)
	btn.focus_exited.connect(func():
		_tween_button_scale(btn, Vector2.ONE, 0.12, Tween.TRANS_CUBIC)
	)
	btn.button_down.connect(func():
		if not btn.disabled:
			_tween_button_scale(btn, Vector2(0.95, 0.95), 0.06, Tween.TRANS_QUAD)
			if play_click and btn.is_inside_tree():
				var sm := btn.get_tree().root.get_node_or_null("SoundManager")
				if sm and sm.has_method("play"):
					sm.play("ui_click", -8.0)
	)
	btn.button_up.connect(func():
		var target := Vector2(1.03, 1.03) if (btn.is_hovered() or btn.has_focus()) and not btn.disabled else Vector2.ONE
		_tween_button_scale(btn, target, 0.15, Tween.TRANS_BACK)
	)

static func _tween_button_scale(btn: BaseButton, target: Vector2, duration: float, trans: Tween.TransitionType) -> void:
	if not is_instance_valid(btn) or not btn.is_inside_tree():
		return
	if btn.has_meta("_uifx_btn_tw"):
		var old_tw: Variant = btn.get_meta("_uifx_btn_tw")
		if old_tw is Tween and (old_tw as Tween).is_valid():
			(old_tw as Tween).kill()
	var tw := btn.create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_property(btn, "offset_transform_scale", target, duration).set_trans(trans).set_ease(Tween.EASE_OUT)
	btn.set_meta("_uifx_btn_tw", tw)

static func animate_screen_enter(screen: Control) -> void:
	if not is_instance_valid(screen) or not screen.is_inside_tree():
		return

	if screen.has_meta("_uifx_screen_tw"):
		var prev_tw: Variant = screen.get_meta("_uifx_screen_tw")
		if prev_tw is Tween and (prev_tw as Tween).is_valid():
			(prev_tw as Tween).kill()

	var card := screen.get_node_or_null("Card") as Control
	if not card:
		card = screen.get_node_or_null("VBox") as Control

	screen.modulate.a = 0.0
	var tw := screen.create_tween()
	tw.set_ignore_time_scale(true)
	tw.set_parallel(true)
	tw.tween_property(screen, "modulate:a", 1.0, 0.18).set_ease(Tween.EASE_OUT)

	if card:
		card.pivot_offset_ratio = Vector2(0.5, 0.5)
		card.scale = Vector2(0.93, 0.93)
		tw.tween_property(card, "scale", Vector2.ONE, 0.24).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

	screen.set_meta("_uifx_screen_tw", tw)

static func focus_first_interactive(screen: Control) -> void:
	if not is_instance_valid(screen) or not screen.is_visible_in_tree():
		return
	var target := _find_focus_target(screen, false)
	if not target:
		target = _find_focus_target(screen, true)
	if target:
		target.call_deferred("grab_focus")

static func _find_focus_target(node: Node, allow_flat: bool = false) -> Control:
	if node is Control:
		var ctrl := node as Control
		if not ctrl.visible:
			return null
		if (ctrl is BaseButton or ctrl is LineEdit) and ctrl.focus_mode == Control.FOCUS_ALL:
			if ctrl is BaseButton and (ctrl as BaseButton).disabled:
				pass
			elif allow_flat or not (ctrl is Button and (ctrl as Button).flat):
				return ctrl
	for child in node.get_children():
		var found := _find_focus_target(child, allow_flat)
		if found:
			return found
	return null

static func apply_safe_top_inset(controls: Array, base_top: float = 20.0) -> void:
	if not OS.has_feature("mobile") or controls.is_empty():
		return
	var safe := Rect2(DisplayServer.get_display_safe_area())
	var win := Rect2(Rect2i(DisplayServer.window_get_position(), DisplayServer.window_get_size()))
	if win.size.y <= 0.0 or not controls[0] is Control:
		return
	var ref_ctrl := controls[0] as Control
	if not ref_ctrl.is_inside_tree():
		return
	var inner := safe.intersection(win)
	var vp_h := ref_ctrl.get_viewport_rect().size.y
	var inset_top := maxi(0, int((inner.position.y - win.position.y) * (vp_h / win.size.y)))
	if inset_top <= 0:
		return
	var delta := maxf(0.0, float(inset_top) - base_top + 10.0)
	if delta <= 0.0:
		return
	for c in controls:
		if c is Control:
			(c as Control).offset_top += delta
			(c as Control).offset_bottom += delta

static func apply_safe_bottom_inset(controls: Array, base_bottom: float = 20.0) -> void:
	if not OS.has_feature("mobile") or controls.is_empty():
		return
	var safe := Rect2(DisplayServer.get_display_safe_area())
	var win := Rect2(Rect2i(DisplayServer.window_get_position(), DisplayServer.window_get_size()))
	if win.size.y <= 0.0 or not controls[0] is Control:
		return
	var ref_ctrl := controls[0] as Control
	if not ref_ctrl.is_inside_tree():
		return
	var inner := safe.intersection(win)
	var vp_h := ref_ctrl.get_viewport_rect().size.y
	var inset_bottom := maxi(0, int((win.end.y - inner.end.y) * (vp_h / win.size.y)))
	if inset_bottom <= 0:
		return
	var delta := maxf(0.0, float(inset_bottom) - base_bottom + 8.0)
	if delta <= 0.0:
		return
	for c in controls:
		if c is Control:
			var ctrl := c as Control
			ctrl.offset_top -= delta
			ctrl.offset_bottom -= delta
