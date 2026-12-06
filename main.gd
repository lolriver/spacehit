extends Node2D

@export var enemy_scene: PackedScene = preload("res://enemy.tscn")
@export var laser_scene: PackedScene = preload("res://laser.tscn")
const OMEGA_CORE_SCENE: PackedScene = preload("res://omega_core.tscn")
const TWIN_FUSION_SCRIPT = preload("res://twin_fusion_boss.gd")

@onready var spawn_timer: Timer = $SpawnTimer
@onready var score_label: Label = %ScoreLabel
@onready var lives_label: Label = %LivesLabel
@onready var game_over_screen: Control = %GameOverScreen
@onready var final_score_label: Label = %FinalScoreLabel
@onready var player: Area2D = $Player

@onready var pause_overlay: Control = %PauseOverlay
@onready var popup_panel: PanelContainer = %PopupPanel
@onready var popup_label: Label = %PopupLabel

# Objectives HUD


@onready var boss_panel: PanelContainer = %BossPanel
@onready var boss_progress_bar: ProgressBar = %BossProgressBar

# Game States Enum
enum GameState {
	STATE_MAIN_MENU = 0,
	STATE_PLAYING = 1,
	STATE_PAUSED = 2,
	STATE_LEVEL_COMPLETE = 3,
	STATE_GAME_OVER = 4,
	STATE_VICTORY = 5,
	STATE_NAME_ENTRY = 6,
	STATE_SETTINGS_PANEL = 7,
	STATE_LEADERBOARD_PANEL = 8,
	STATE_MISSION_PANEL = 9,
	STATE_LEVEL_MAP = 10,
	STATE_SHIP_HANGAR = 11,
	STATE_SHIP_PLAYGROUND = 12,
	STATE_BOSS_TEST_SELECT = 13
}

var current_state: int = GameState.STATE_MAIN_MENU
var is_boss_test_mode: bool = false

const LASER_STYLES = ["sine_chirp", "galaga_retro", "mario_jump", "pac_waka"]
const LASER_STYLE_NAMES = {
	"sine_chirp": "SINE CHIRP (CLEAN)",
	"galaga_retro": "GALAGA RETRO (8-BIT)",
	"mario_jump": "MARIO JUMP (SLIDE)",
	"pac_waka": "PAC-WAKA CHIRP"
}

var sensitivity: float = 1.6
var high_scores: Array = []
var max_unlocked_level: int = 1

var score: int = 0
var current_level: int = 1
var level_goal_kills: int = 15
var level_current_kills: int = 0
var is_endless_mode: bool = false
var survival_timer: float = 0.0

var is_boss_active: bool = false
var active_bosses: int = 0
var boss_health: int = 0
var boss_max_health: int = 0
var level_50_phase: int = 0
var _triple_eject_pending: int = 0

# Map Briefing & Tactical UI Panel Variables
var selected_map_level: int = 1
var briefing_panel: PanelContainer = null
var briefing_title: Label = null
var briefing_desc: Label = null
var briefing_goal: Label = null
var map_player_ship: Node2D = null
var map_ship_tween: Tween = null
var _map_selected_ring: Line2D = null
var _map_ring_tween: Tween = null

var viewport_width: float = 720.0
var bomb_button: Button = null

var ship_hangar: Node = null

# Playground state
var playground_active: bool = false
var playground_laser_color: Color = Color.CYAN
var playground_laser_glow: Color = Color(0, 1, 1, 0.3)
var playground_laser_pattern: String = "single"
var playground_fire_rate: float = 0.18
var playground_speed_mult: float = 1.0
var playground_special_timer: float = 0.0
var playground_special_cooldown: float = 4.0
var playground_special_active: bool = false
var playground_special_duration: float = 0.0
var playground_pierce: bool = false
var playground_wave_time: float = 0.0
var playground_ship_accent: Color = Color.CYAN
var playground_bullet_shape: String = "bolt"
var playground_bullet_width: float = 3.0
var playground_bullet_glow_width: float = 10.0
var playground_explosion_color: Color = Color.WHITE

var playground_ship_art: Node2D = null
var playground_ship_boosters: Array = []
var _playground_hidden_player_children: Array = []

const VFXManagerScript = preload("res://vfx_manager.gd")
const UIFXScript = preload("res://ui_fx.gd")
const StageHazardScript = preload("res://stage_hazard_manager.gd")

var stage_hazards: StageHazardScript = null

var equipped_ship_index: int = 0
var haptics_enabled: bool = true
var vfx_quality_high: bool = true
var relative_touch_mode: bool = true
var _hangar_return_state: int = GameState.STATE_SETTINGS_PANEL
var _combo_base_y: float = 84.0
var _touch_guide_seq: int = 0
var _is_stage_clearing: bool = false
var _is_stage_losing: bool = false
var _state_entered_msec: int = 0
var _clear_seq_id: int = 0
var _boss_spawn_queued: bool = false
var _last_cleared_stage: int = 1
var _last_cleared_was_boss: bool = false
var _last_cleared_boss_label: String = ""
var _unlocked_ship_notice: String = ""
var _wave_pattern_counter: int = 0
var _map_scroll_points: PackedVector2Array = PackedVector2Array()
var campaign_ship_art: Node2D = null
var campaign_ship_boosters: Array = []
var _campaign_hidden_player_children: Array = []

var vfx_manager: VFXManagerScript = null
@onready var starfield: Node2D = $Starfield

var shake_intensity: float = 0.0:
	set(v):
		shake_intensity = v
		if v > 0.0 and vfx_manager:
			vfx_manager.add_trauma(clampf(v / 35.0, 0.15, 1.0))
var shake_decay: float = 5.0

var style_empty: StyleBoxFlat
var style_shield_full: StyleBoxFlat
var style_boost_full: StyleBoxFlat
var style_boss_bg: StyleBoxFlat
var style_boss_fill: StyleBoxFlat

func _ready() -> void:
	viewport_width = get_viewport_rect().size.x
	spawn_timer.timeout.connect(_on_spawn_timer_timeout)
	vfx_manager = VFXManagerScript.new()
	vfx_manager.name = "VFXManager"
	add_child(vfx_manager)
	vfx_manager.setup_camera(self)
	vfx_manager.combo_changed.connect(_on_combo_changed)
	init_bar_styles()
	load_settings()
	apply_vfx_quality()
	load_high_scores()

	%PlayBtn.pressed.connect(start_campaign_mode)
	%PlayEndlessBtn.pressed.connect(start_endless_mode)
	if has_node("%MenuHangarBtn"):
		%MenuHangarBtn.pressed.connect(func(): _open_hangar_from(GameState.STATE_MAIN_MENU))
	if has_node("%MenuHangarCardBtn"):
		%MenuHangarCardBtn.pressed.connect(func(): _open_hangar_from(GameState.STATE_MAIN_MENU))
	if has_node("%HeroTapBtn"):
		%HeroTapBtn.pressed.connect(func(): _open_hangar_from(GameState.STATE_MAIN_MENU))
	%MenuMissionBtn.pressed.connect(func(): set_state(GameState.STATE_MISSION_PANEL))
	%MenuLeaderboardBtn.pressed.connect(func(): set_state(GameState.STATE_LEADERBOARD_PANEL))
	%MenuSettingsBtn.pressed.connect(func(): set_state(GameState.STATE_SETTINGS_PANEL))

	%PauseButton.pressed.connect(toggle_pause)
	%ResumeButton.pressed.connect(toggle_pause)
	%PauseQuitBtn.pressed.connect(func(): set_state(GameState.STATE_MAIN_MENU))

	%MapMenuBackBtn.pressed.connect(func(): set_state(GameState.STATE_MAIN_MENU))
	if has_node("%MapLaunchBtn"):
		%MapLaunchBtn.pressed.connect(func():
			is_boss_test_mode = false
			start_game_at_level(selected_map_level)
		)
	if has_node("%MapJumpBtn"):
		%MapJumpBtn.pressed.connect(_jump_to_map_frontier)
	if has_node("%LevelCompleteMenuBtn"):
		%LevelCompleteMenuBtn.pressed.connect(func():
			is_boss_test_mode = false
			set_state(GameState.STATE_MAIN_MENU)
		)

	bomb_button = Button.new()
	bomb_button.name = "BombButton"
	bomb_button.unique_name_in_owner = true
	bomb_button.text = "EMP (1)"
	bomb_button.add_theme_font_size_override("font_size", 20)
	bomb_button.add_theme_color_override("font_color", Color(1, 0.85, 0.15))
	var bb_style = StyleBoxFlat.new()
	bb_style.bg_color = Color(0.14, 0.04, 0.0, 0.78)
	bb_style.border_width_bottom = 2
	bb_style.border_width_left = 2
	bb_style.border_width_right = 2
	bb_style.border_width_top = 2
	bb_style.border_color = Color(1, 0.82, 0.12, 0.9)
	bb_style.shadow_color = Color(1, 0.78, 0.1, 0.25)
	bb_style.shadow_size = 8
	bb_style.set_corner_radius_all(14)
	bomb_button.add_theme_stylebox_override("normal", bb_style)
	var bb_hover := bb_style.duplicate()
	bb_hover.bg_color = Color(0.32, 0.09, 0.0, 0.92)
	bb_hover.border_color = Color(1.0, 0.94, 0.35, 1.0)
	var bb_disabled := bb_style.duplicate()
	bb_disabled.bg_color = Color(0.06, 0.04, 0.04, 0.45)
	bb_disabled.border_color = Color(0.35, 0.25, 0.15, 0.4)
	bomb_button.add_theme_stylebox_override("hover", bb_hover)
	bomb_button.add_theme_stylebox_override("pressed", bb_hover)
	bomb_button.add_theme_stylebox_override("focus", bb_style)
	bomb_button.add_theme_stylebox_override("disabled", bb_disabled)
	bomb_button.custom_minimum_size = Vector2(136, 62)
	bomb_button.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_RIGHT)
	bomb_button.offset_left = -152.0
	bomb_button.offset_top = -86.0
	bomb_button.offset_right = -16.0
	bomb_button.offset_bottom = -24.0
	bomb_button.pressed.connect(_on_bomb_button_pressed)
	$UI/HUD.add_child(bomb_button)
	bomb_button.owner = self

	%SensLessBtn.pressed.connect(func(): adjust_sensitivity(-0.2))
	%SensMoreBtn.pressed.connect(func(): adjust_sensitivity(0.2))
	if has_node("%TouchModeToggleBtn"):
		%TouchModeToggleBtn.pressed.connect(toggle_touch_mode)
	%PrevSoundBtn.pressed.connect(func(): cycle_laser_style(-1))
	%NextSoundBtn.pressed.connect(func(): cycle_laser_style(1))
	if has_node("%VolLessBtn"):
		%VolLessBtn.pressed.connect(func(): adjust_volume(-0.1))
	if has_node("%VolMoreBtn"):
		%VolMoreBtn.pressed.connect(func(): adjust_volume(0.1))
	if has_node("%MuteBtn"):
		%MuteBtn.pressed.connect(toggle_mute)
	if has_node("%HapticsToggleBtn"):
		%HapticsToggleBtn.pressed.connect(toggle_haptics)
	if has_node("%VfxToggleBtn"):
		%VfxToggleBtn.pressed.connect(toggle_vfx_quality)

	%ResetScoresBtn.pressed.connect(reset_high_scores)
	%SettingsBackBtn.pressed.connect(func(): set_state(GameState.STATE_MAIN_MENU))
	if %BossTestSelectBtn:
		%BossTestSelectBtn.pressed.connect(func(): set_state(GameState.STATE_BOSS_TEST_SELECT))
	if %BossTestBackBtn:
		%BossTestBackBtn.pressed.connect(func(): set_state(GameState.STATE_SETTINGS_PANEL))

	# Ship Hangar
	%ShipHangarBtn.pressed.connect(func(): _open_hangar_from(GameState.STATE_SETTINGS_PANEL))
	%HangarPrevBtn.pressed.connect(func(): if ship_hangar: ship_hangar.prev_ship())
	%HangarNextBtn.pressed.connect(func(): if ship_hangar: ship_hangar.next_ship())
	%HangarBackBtn.pressed.connect(func(): set_state(_hangar_return_state))
	%PlaygroundBtn.pressed.connect(func(): set_state(GameState.STATE_SHIP_PLAYGROUND))
	%PlaygroundBackBtn.pressed.connect(func(): set_state(GameState.STATE_SHIP_HANGAR))
	ship_hangar = %ShipHangarScreen
	if player and player.has_signal("steering_started"):
		player.steering_started.connect(_dismiss_touch_guide)
	if player:
		player.relative_touch_mode = relative_touch_mode

	%CloseLeaderboardBtn.pressed.connect(close_sub_panel)
	%CloseMissionBtn.pressed.connect(close_sub_panel)

	%SubmitScoreBtn.pressed.connect(submit_high_score)
	%NextLevelBtn.pressed.connect(advance_level)
	%LevelCompleteMapBtn.pressed.connect(func(): 
		if is_boss_test_mode:
			is_boss_test_mode = false
			set_state(GameState.STATE_BOSS_TEST_SELECT)
		else:
			set_state(GameState.STATE_LEVEL_MAP)
	)
	%VictoryBackBtn.pressed.connect(func():
		if Time.get_ticks_msec() - _state_entered_msec < 450:
			return
		if is_boss_test_mode:
			is_boss_test_mode = false
			set_state(GameState.STATE_BOSS_TEST_SELECT)
		else:
			set_state(GameState.STATE_LEVEL_MAP)
	)
	if has_node("%VictoryMapBtn"):
		%VictoryMapBtn.pressed.connect(func():
			if is_boss_test_mode:
				is_boss_test_mode = false
				set_state(GameState.STATE_BOSS_TEST_SELECT)
			else:
				set_state(GameState.STATE_LEVEL_MAP)
		)
	if has_node("%VictoryMenuBtn"):
		%VictoryMenuBtn.pressed.connect(func():
			is_boss_test_mode = false
			set_state(GameState.STATE_MAIN_MENU)
		)
	if has_node("%VictoryHighScoreBtn"):
		%VictoryHighScoreBtn.pressed.connect(func():
			set_state(GameState.STATE_NAME_ENTRY)
		)
	if has_node("%GameOverRetryBtn"):
		%GameOverRetryBtn.pressed.connect(func():
			if is_boss_test_mode:
				start_boss_test(current_level)
			elif is_endless_mode:
				start_endless_mode()
			else:
				start_game_at_level(current_level)
		)
	if has_node("%GameOverMapBtn"):
		%GameOverMapBtn.pressed.connect(func():
			if is_boss_test_mode:
				is_boss_test_mode = false
				set_state(GameState.STATE_BOSS_TEST_SELECT)
			else:
				is_endless_mode = false
				set_state(GameState.STATE_LEVEL_MAP)
		)
	if has_node("%GameOverMenuBtn"):
		%GameOverMenuBtn.pressed.connect(func():
			is_boss_test_mode = false
			is_endless_mode = false
			set_state(GameState.STATE_MAIN_MENU)
		)
	if has_node("%GameOverHighScoreBtn"):
		%GameOverHighScoreBtn.pressed.connect(func():
			set_state(GameState.STATE_NAME_ENTRY)
		)

	_setup_ui_polish()
	set_state(GameState.STATE_MAIN_MENU)

	# Animate title glow
	_animate_title()

func _setup_ui_polish() -> void:
	# Holographic scanline/grid backdrops across menus and modal overlays
	if has_node("%MenuBg"):
		UIFXScript.apply_holo_backdrop(%MenuBg, Color(0.0, 0.94, 1.0), 0.32, 0.12, vfx_quality_high)
	var overlay_specs := [
		["UI/SettingsPanel/Overlay", Color(0.0, 0.94, 1.0), 0.85],
		["UI/LeaderboardPanel/Overlay", Color(1.0, 0.80, 0.0), 0.86],
		["UI/MissionPanel/Overlay", Color(0.66, 0.24, 1.0), 0.86],
		["UI/NameEntryScreen/Overlay", Color(1.0, 0.80, 0.0), 0.88],
		["UI/LevelCompleteScreen/Overlay", Color(0.0, 0.94, 1.0), 0.84],
		["UI/VictoryScreen/Overlay", Color(1.0, 0.80, 0.0), 0.88],
		["UI/PauseOverlay/Overlay", Color(0.0, 0.94, 1.0), 0.76],
		["UI/GameOverScreen/Overlay", Color(1.0, 0.14, 0.36), 0.84],
		["UI/LevelMapScreen/Overlay", Color(0.0, 0.94, 1.0), 0.82],
		["UI/BossTestSelectScreen/Overlay", Color(1.0, 0.12, 0.45), 0.88],
	]
	for spec in overlay_specs:
		var rect := get_node_or_null(spec[0]) as ColorRect
		if rect:
			UIFXScript.apply_holo_backdrop(rect, spec[1], spec[2], 0.13, vfx_quality_high)

	# Style compact HUD stage progress bar & Map progress bar cleanly
	for pb_name in ["%MissionProgressHUD", "%MapProgressBar"]:
		var m_bar := get_node_or_null(pb_name) as ProgressBar
		if m_bar:
			var sb_bg := StyleBoxFlat.new()
			sb_bg.bg_color = Color(0.03, 0.05, 0.12, 0.75)
			sb_bg.set_corner_radius_all(3)
			var sb_fill := StyleBoxFlat.new()
			sb_fill.bg_color = Color(0.0, 0.94, 1.0, 0.95)
			sb_fill.shadow_color = Color(0.0, 0.94, 1.0, 0.4)
			sb_fill.shadow_size = 4
			sb_fill.set_corner_radius_all(3)
			m_bar.add_theme_stylebox_override("background", sb_bg)
			m_bar.add_theme_stylebox_override("fill", sb_fill)

	# Tactile spring hover/press polish + SFX across all static UI buttons
	var ui_root := get_node_or_null("UI")
	if ui_root:
		UIFXScript.wire_buttons_recursive(ui_root, true)

	# Mobile safe-area top & bottom insets so notched / gesture-bar screens never clip UI
	var top_cards: Array = []
	for p_name in ["%MenuTopTelemetry", "%ScorePanel", "%TitlePanel", "%LivesPanel", "%PauseButton", "%BossPanel", "%ComboPill", "%PopupPanel"]:
		if has_node(p_name):
			top_cards.append(get_node(p_name))
	if not top_cards.is_empty():
		UIFXScript.apply_safe_top_inset(top_cards, 14.0)

	var combo_node := get_node_or_null("%ComboPill") as Control
	if combo_node:
		_combo_base_y = combo_node.offset_top

	var bottom_cards: Array = []
	if bomb_button:
		bottom_cards.append(bomb_button)
	if has_node("%TouchGuideBanner"):
		bottom_cards.append(%TouchGuideBanner)
	if has_node("%PlaygroundBackBtn"):
		bottom_cards.append(%PlaygroundBackBtn)
	if has_node("%PlaygroundStats"):
		bottom_cards.append(%PlaygroundStats)
	var menu_dock := get_node_or_null("UI/MainMenuScreen/VBox") as Control
	if menu_dock:
		bottom_cards.append(menu_dock)
	if not bottom_cards.is_empty():
		UIFXScript.apply_safe_bottom_inset(bottom_cards, 22.0)

func _open_hangar_from(return_state: int) -> void:
	_hangar_return_state = return_state
	if has_node("%HangarBackBtn"):
		%HangarBackBtn.text = "BACK TO MENU" if return_state == GameState.STATE_MAIN_MENU else "BACK TO SETTINGS"
	set_state(GameState.STATE_SHIP_HANGAR)

func _animate_title() -> void:
	var title_box = %MainMenuScreen.get_node_or_null("TitleBox")
	if title_box:
		var tween = create_tween().set_loops()
		tween.tween_property(title_box, "modulate", Color(1.05, 1.05, 1.15, 1.0), 2.0).set_ease(Tween.EASE_IN_OUT)
		tween.tween_property(title_box, "modulate", Color(0.95, 0.95, 1.0, 1.0), 2.0).set_ease(Tween.EASE_IN_OUT)

func _on_bomb_button_pressed() -> void:
	if player and current_state == GameState.STATE_PLAYING:
		player.use_bomb()

func init_bar_styles() -> void:
	style_empty = StyleBoxFlat.new()
	style_empty.bg_color = Color(0.02, 0.02, 0.05, 0.5)
	style_empty.border_width_left = 1
	style_empty.border_width_top = 1
	style_empty.border_width_right = 1
	style_empty.border_width_bottom = 1
	style_empty.border_color = Color(0.1, 0.3, 0.4, 0.3)
	style_empty.set_corner_radius_all(2)

	style_shield_full = StyleBoxFlat.new()
	style_shield_full.bg_color = Color(0.0, 0.94, 1.0, 1.0)
	style_shield_full.shadow_color = Color(0.0, 0.94, 1.0, 0.6)
	style_shield_full.shadow_size = 4
	style_shield_full.set_corner_radius_all(2)

	style_boost_full = StyleBoxFlat.new()
	style_boost_full.bg_color = Color(1.0, 0.0, 0.47, 1.0)
	style_boost_full.shadow_color = Color(1.0, 0.0, 0.47, 0.6)
	style_boost_full.shadow_size = 4
	style_boost_full.set_corner_radius_all(2)

	style_boss_bg = StyleBoxFlat.new()
	style_boss_bg.bg_color = Color(0.02, 0.02, 0.05, 0.75)
	style_boss_bg.border_width_left = 1
	style_boss_bg.border_width_top = 1
	style_boss_bg.border_width_right = 1
	style_boss_bg.border_width_bottom = 1
	style_boss_bg.border_color = Color(1.0, 0.0, 0.47, 0.5)
	style_boss_bg.set_corner_radius_all(4)

	style_boss_fill = StyleBoxFlat.new()
	style_boss_fill.bg_color = Color(1.0, 0.0, 0.47, 1.0)
	style_boss_fill.shadow_color = Color(1.0, 0.0, 0.47, 0.6)
	style_boss_fill.shadow_size = 4
	style_boss_fill.set_corner_radius_all(4)

	if boss_progress_bar:
		boss_progress_bar.add_theme_stylebox_override("background", style_boss_bg)
		boss_progress_bar.add_theme_stylebox_override("fill", style_boss_fill)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_handle_android_back_button()
	elif what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_handle_android_pause()

func _handle_android_back_button() -> void:
	match current_state:
		GameState.STATE_PLAYING:
			toggle_pause()
		GameState.STATE_PAUSED:
			toggle_pause()
		GameState.STATE_SETTINGS_PANEL, GameState.STATE_LEADERBOARD_PANEL, GameState.STATE_MISSION_PANEL, GameState.STATE_LEVEL_MAP:
			set_state(GameState.STATE_MAIN_MENU)
		GameState.STATE_SHIP_PLAYGROUND:
			set_state(GameState.STATE_SHIP_HANGAR)
		GameState.STATE_SHIP_HANGAR:
			set_state(_hangar_return_state)
		GameState.STATE_BOSS_TEST_SELECT:
			set_state(GameState.STATE_SETTINGS_PANEL)
		GameState.STATE_LEVEL_COMPLETE, GameState.STATE_VICTORY, GameState.STATE_GAME_OVER:
			if is_boss_test_mode:
				is_boss_test_mode = false
				set_state(GameState.STATE_BOSS_TEST_SELECT)
			else:
				set_state(GameState.STATE_LEVEL_MAP)
		GameState.STATE_NAME_ENTRY:
			set_state(GameState.STATE_GAME_OVER)
		GameState.STATE_MAIN_MENU:
			get_tree().quit()

func _handle_android_pause() -> void:
	if current_state == GameState.STATE_PLAYING:
		set_state(GameState.STATE_PAUSED)

var _last_boost_vfx: bool = false

func _process(delta: float) -> void:
	# Playground processing
	if current_state == GameState.STATE_SHIP_PLAYGROUND:
		_process_playground(delta)

	# Survival timer for objectives + overdrive/warp VFX sync
	if current_state == GameState.STATE_PLAYING:
		survival_timer += delta
		if fmod(survival_timer, 1.0) < delta:
			update_objectives()
		var boosting_now := bool(player and player.is_boosting)
		if boosting_now != _last_boost_vfx:
			_last_boost_vfx = boosting_now
			sync_environment_vfx()

func start_campaign_mode() -> void:
	is_boss_test_mode = false
	is_endless_mode = false
	set_state(GameState.STATE_LEVEL_MAP)

func start_endless_mode() -> void:
	is_boss_test_mode = false
	is_endless_mode = true
	start_game_at_level(1)

func set_state(new_state: int) -> void:
	var old_state = current_state
	current_state = new_state
	_state_entered_msec = Time.get_ticks_msec()
	get_tree().paused = (new_state == GameState.STATE_PAUSED)

	# Clean up playground when leaving
	if old_state == GameState.STATE_SHIP_PLAYGROUND and new_state != GameState.STATE_SHIP_PLAYGROUND:
		exit_playground()

	%MainMenuScreen.visible = (new_state == GameState.STATE_MAIN_MENU)
	%HUD.visible = (new_state == GameState.STATE_PLAYING or new_state == GameState.STATE_PAUSED)
	%PauseOverlay.visible = (new_state == GameState.STATE_PAUSED)
	%SettingsPanel.visible = (new_state == GameState.STATE_SETTINGS_PANEL)
	%LeaderboardPanel.visible = (new_state == GameState.STATE_LEADERBOARD_PANEL)
	%MissionPanel.visible = (new_state == GameState.STATE_MISSION_PANEL)
	%NameEntryScreen.visible = (new_state == GameState.STATE_NAME_ENTRY)
	%LevelCompleteScreen.visible = (new_state == GameState.STATE_LEVEL_COMPLETE)
	%VictoryScreen.visible = (new_state == GameState.STATE_VICTORY)
	%GameOverScreen.visible = (new_state == GameState.STATE_GAME_OVER)
	%LevelMapScreen.visible = (new_state == GameState.STATE_LEVEL_MAP)
	%ShipHangarScreen.visible = (new_state == GameState.STATE_SHIP_HANGAR)
	%PlaygroundOverlay.visible = (new_state == GameState.STATE_SHIP_PLAYGROUND)
	%BossTestSelectScreen.visible = (new_state == GameState.STATE_BOSS_TEST_SELECT)

	if new_state == GameState.STATE_MAIN_MENU:
		_clear_seq_id += 1
		_is_stage_clearing = false
		_is_stage_losing = false
		_boss_spawn_queued = false
		clear_game_entities()
		is_boss_active = false
		active_bosses = 0
		_last_boost_vfx = false
		if vfx_manager:
			vfx_manager.clear_screen_fx()
		sync_environment_vfx()
		if boss_panel:
			_hide_boss_panel_immediately()
		if player:
			player.hide()
			player.set_process(false)
			if player.has_node("ShootTimer"):
				player.get_node("ShootTimer").stop()
		update_menu_high_score()
		_update_menu_status_badge()
		_animate_title()
	elif new_state == GameState.STATE_LEVEL_MAP:
		_clear_seq_id += 1
		_is_stage_clearing = false
		_is_stage_losing = false
		_boss_spawn_queued = false
		clear_game_entities()
		is_boss_active = false
		active_bosses = 0
		_last_boost_vfx = false
		if vfx_manager:
			vfx_manager.clear_screen_fx()
		sync_environment_vfx()
		if boss_panel:
			_hide_boss_panel_immediately()
		if player:
			player.hide()
			player.set_process(false)
			if player.has_node("ShootTimer"):
				player.get_node("ShootTimer").stop()
		render_level_map()
		_update_sectors_cleared_label()
	elif new_state == GameState.STATE_PLAYING:
		if old_state != GameState.STATE_PAUSED:
			_apply_equipped_ship_to_player()
		if spawn_timer.is_stopped():
			spawn_timer.start()
		if player:
			if player.has_method("_clear_trails"):
				player._clear_trails()
			player.show()
			player.set_process(true)
			if player.has_node("ShootTimer"):
				player.get_node("ShootTimer").start()
		if %Sub:
			%Sub.text = "STAGE " + str(current_level)
		update_objectives()
		_update_combo_position()
		_last_boost_vfx = bool(player and player.is_boosting)
		sync_environment_vfx()
	elif new_state == GameState.STATE_PAUSED:
		_last_boost_vfx = false
		if vfx_manager:
			vfx_manager.set_boost_visual(false)
		Engine.time_scale = 1.0
	elif new_state == GameState.STATE_LEADERBOARD_PANEL:
		render_leaderboard_list()
	elif new_state == GameState.STATE_MISSION_PANEL:
		update_mission_intel()
	elif new_state == GameState.STATE_NAME_ENTRY:
		%NameEntryScoreLabel.text = "FINAL SCORE: " + str(int(score))
		%NameInput.text = ""
	elif new_state == GameState.STATE_LEVEL_COMPLETE:
		_clear_seq_id += 1
		_is_stage_clearing = false
		_is_stage_losing = false
		_boss_spawn_queued = false
		is_boss_active = false
		active_bosses = 0
		clear_game_entities()
		_last_boost_vfx = false
		if vfx_manager:
			vfx_manager.clear_screen_fx()
		if boss_panel:
			_hide_boss_panel_immediately()
		if player:
			player.hide()
			player.set_process(false)
			if player.has_node("ShootTimer"):
				player.get_node("ShootTimer").stop()
		_populate_level_complete_screen() 
	elif new_state == GameState.STATE_SHIP_HANGAR:
		if ship_hangar and ship_hangar.has_method("enter_hangar"):
			ship_hangar.enter_hangar()
	elif new_state == GameState.STATE_SHIP_PLAYGROUND:
		enter_playground()
	elif new_state == GameState.STATE_BOSS_TEST_SELECT:
		populate_boss_test_list()
	elif new_state == GameState.STATE_GAME_OVER or new_state == GameState.STATE_VICTORY:
		_clear_seq_id += 1
		_is_stage_clearing = false
		_is_stage_losing = false
		_boss_spawn_queued = false
		is_boss_active = false
		active_bosses = 0
		level_50_phase = 0
		clear_game_entities()
		_last_boost_vfx = false
		if vfx_manager:
			vfx_manager.clear_screen_fx()
		sync_environment_vfx()
		if boss_panel:
			_hide_boss_panel_immediately()
		if player:
			player.hide()
			player.set_process(false)
			if player.has_node("ShootTimer"):
				player.get_node("ShootTimer").stop()
		if new_state == GameState.STATE_VICTORY:
			_populate_victory_screen()
		else:
			_populate_game_over_screen()

	_animate_and_focus_state(new_state)

func _animate_and_focus_state(new_state: int) -> void:
	var screen: Control = null
	match new_state:
		GameState.STATE_MAIN_MENU: screen = %MainMenuScreen
		GameState.STATE_PAUSED: screen = %PauseOverlay
		GameState.STATE_SETTINGS_PANEL: screen = %SettingsPanel
		GameState.STATE_LEADERBOARD_PANEL: screen = %LeaderboardPanel
		GameState.STATE_MISSION_PANEL: screen = %MissionPanel
		GameState.STATE_NAME_ENTRY: screen = %NameEntryScreen
		GameState.STATE_LEVEL_COMPLETE: screen = %LevelCompleteScreen
		GameState.STATE_VICTORY: screen = %VictoryScreen
		GameState.STATE_GAME_OVER: screen = %GameOverScreen
		GameState.STATE_LEVEL_MAP: screen = %LevelMapScreen
		GameState.STATE_SHIP_HANGAR: screen = %ShipHangarScreen
		GameState.STATE_BOSS_TEST_SELECT: screen = %BossTestSelectScreen

	if screen:
		UIFXScript.animate_screen_enter(screen)
		if new_state == GameState.STATE_MAIN_MENU and %PlayBtn:
			%PlayBtn.call_deferred("grab_focus")
		elif new_state == GameState.STATE_NAME_ENTRY and %NameInput:
			%NameInput.call_deferred("grab_focus")
		elif new_state == GameState.STATE_GAME_OVER and has_node("%GameOverRetryBtn"):
			%GameOverRetryBtn.call_deferred("grab_focus")
		elif new_state == GameState.STATE_VICTORY and has_node("%VictoryMapBtn"):
			%VictoryMapBtn.call_deferred("grab_focus")
		else:
			UIFXScript.focus_first_interactive(screen)

func _update_sectors_cleared_label() -> void:
	var cleared := clampi(max_unlocked_level - 1, 0, 50)
	var label = get_node_or_null("%SectorsClearedLabel")
	if label:
		label.text = "%d / 50 CLEARED" % cleared
	var bar = get_node_or_null("%MapProgressBar") as ProgressBar
	if bar:
		bar.max_value = 50.0
		bar.value = float(cleared)

func _populate_level_complete_screen() -> void:
	var cleared_stage := clampi(_last_cleared_stage if _last_cleared_stage > 0 else current_level, 1, 50)
	var next_stage := mini(50, cleared_stage + 1)

	if has_node("%ClearedStageBadge"):
		var sector_idx := clampi((cleared_stage - 1) / 10 + 1, 1, 5)
		%ClearedStageBadge.text = "STAGE %d COMPLETE  •  SECTOR %d" % [cleared_stage, sector_idx]

	if has_node("%ClearedScoreLabel"):
		%ClearedScoreLabel.text = "SCORE: " + str(int(score))

	if has_node("%ClearedDetailLabel"):
		if _last_cleared_was_boss and _last_cleared_boss_label != "":
			%ClearedDetailLabel.text = "%s DESTROYED  •  SHIELDS RESTORED" % _last_cleared_boss_label
		elif _last_cleared_was_boss:
			%ClearedDetailLabel.text = "SECTOR BOSS DESTROYED  •  SHIELDS RESTORED"
		else:
			%ClearedDetailLabel.text = "ALL SECTOR THREATS CLEARED  •  SHIELDS RESTORED"

	if has_node("%ClearedUnlockLabel"):
		if _unlocked_ship_notice != "":
			%ClearedUnlockLabel.text = "NEW SHIP UNLOCKED: " + _unlocked_ship_notice
			%ClearedUnlockLabel.visible = true
		else:
			%ClearedUnlockLabel.visible = false

	if has_node("%ClearedNextLabel"):
		if is_boss_test_mode:
			%ClearedNextLabel.text = "TEST SIMULATION COMPLETE"
		elif does_level_have_boss(next_stage):
			var next_info := get_boss_info_for_level(next_stage)
			%ClearedNextLabel.text = "NEXT: STAGE %d  [BOSS: %s]" % [next_stage, str(next_info.desc).to_upper()]
		else:
			%ClearedNextLabel.text = "NEXT: STAGE %d  [COMBAT WAVE]" % next_stage

	if %NextLevelBtn:
		%NextLevelBtn.visible = not is_boss_test_mode
		%NextLevelBtn.text = "NEXT STAGE %d ▶" % next_stage
	if %LevelCompleteMapBtn:
		%LevelCompleteMapBtn.text = "TEST SELECT" if is_boss_test_mode else "SECTOR MAP"
	if has_node("%LevelCompleteMenuBtn"):
		%LevelCompleteMenuBtn.visible = not is_boss_test_mode

func _populate_victory_screen() -> void:
	if has_node("%VictoryScoreLabel"):
		%VictoryScoreLabel.text = "FINAL SCORE: " + str(int(score))
	var sub_lbl := get_node_or_null("%VictorySubLabel") as Label
	if sub_lbl:
		sub_lbl.text = "OMEGA CITADEL SIMULATION CLEARED" if is_boss_test_mode else "THE NEON GALAXY IS SECURE  •  STAGE 50 CLEARED"
	if has_node("%VictoryMenuPrompt"):
		%VictoryMenuPrompt.text = "BOSS TEST COMPLETE — SELECT NEXT DESTINATION" if is_boss_test_mode else "OMEGA CORE CONQUERED — CAMPAIGN COMPLETE"
	if has_node("%VictoryMapBtn"):
		%VictoryMapBtn.text = "TEST SELECT" if is_boss_test_mode else "SECTOR MAP"
	if has_node("%VictoryHighScoreBtn"):
		%VictoryHighScoreBtn.visible = (not is_boss_test_mode) and check_high_score_eligibility()

func _populate_game_over_screen() -> void:
	if has_node("%GameOverLabel"):
		%GameOverLabel.text = "SIMULATION FAILED" if is_boss_test_mode else "MISSION FAILED"
	if has_node("%GameOverStageBadge"):
		if is_boss_test_mode:
			%GameOverStageBadge.text = "BOSS TEST: STAGE %d FAILED  •  HULL DESTROYED" % current_level
		elif is_endless_mode:
			%GameOverStageBadge.text = "ENDLESS WAVE %d FAILED  •  HULL DESTROYED" % current_level
		else:
			%GameOverStageBadge.text = "STAGE %d FAILED  •  HULL DESTROYED" % current_level
	if final_score_label:
		final_score_label.text = "FINAL SCORE: " + str(int(score))
	if has_node("%RestartLabel"):
		%RestartLabel.text = "SHIP HULL DEPLETED — RETRY OR PICK ANOTHER BOSS" if is_boss_test_mode else "SHIP HULL DEPLETED — RETRY OR REGROUP AT MAP"
	if has_node("%GameOverRetryBtn"):
		if is_boss_test_mode:
			%GameOverRetryBtn.text = "RETRY BOSS %d ↻" % current_level
		elif is_endless_mode:
			%GameOverRetryBtn.text = "RETRY RUN ↻"
		else:
			%GameOverRetryBtn.text = "RETRY STAGE %d ↻" % current_level
	if has_node("%GameOverMapBtn"):
		%GameOverMapBtn.text = "TEST SELECT" if is_boss_test_mode else "SECTOR MAP"
	if has_node("%GameOverHighScoreBtn"):
		%GameOverHighScoreBtn.visible = (not is_boss_test_mode) and check_high_score_eligibility()

func _ensure_hazard_manager() -> void:
	if stage_hazards and is_instance_valid(stage_hazards):
		return
	stage_hazards = StageHazardScript.new()
	stage_hazards.name = "StageHazardManager"
	add_child(stage_hazards)
	if has_node("Starfield"):
		move_child(stage_hazards, get_node("Starfield").get_index() + 1)

func clear_game_entities() -> void:
	_triple_eject_pending = 0
	if spawn_timer and current_state != GameState.STATE_PLAYING:
		spawn_timer.stop()
	if stage_hazards and is_instance_valid(stage_hazards):
		stage_hazards.clear_hazards()
	_clear_campaign_ship_art()
	for child in get_children():
		if child.is_in_group("enemies") or child.is_in_group("lasers") or child.is_in_group("enemy_bullets") or child.is_in_group("pickups") or child.is_in_group("stage_hazards") or child is CPUParticles2D:
			child.queue_free()

func start_game() -> void:
	_clear_seq_id += 1
	_is_stage_clearing = false
	_is_stage_losing = false
	_boss_spawn_queued = false
	is_boss_active = false
	active_bosses = 0
	level_50_phase = 0
	_wave_pattern_counter = 0
	clear_game_entities()
	if boss_panel:
		_hide_boss_panel_immediately()
	if vfx_manager:
		vfx_manager.clear_screen_fx()
	score = 0
	current_level = 1
	_show_touch_guide()
	level_goal_kills = get_level_goal_kills(current_level)
	level_current_kills = 0
	survival_timer = 0.0
	_update_spawn_rate()

	update_score_label()
	update_objectives()

	if player:
		player.reset_player_stats(current_level)
		player.sensitivity = sensitivity
		player.relative_touch_mode = relative_touch_mode
	_show_touch_guide()

	set_state(GameState.STATE_PLAYING)

func get_level_goal_kills(lvl: int) -> int:
	if lvl <= 5:
		return 15 + lvl * 5
	elif lvl <= 15:
		return 40 + (lvl - 5) * 3
	elif does_level_have_boss(lvl):
		return 40 + mini(lvl - 15, 35)
	return 55 + mini(lvl - 15, 35)

func _update_spawn_rate() -> void:
	if not spawn_timer:
		return
	var level_base: float = maxf(0.24, 1.15 - float(current_level) * 0.03)
	var wave_prog: float = clampf(float(level_current_kills) / float(maxi(1, level_goal_kills)), 0.0, 1.0)
	spawn_timer.wait_time = maxf(0.18, level_base - wave_prog * 0.16)

func _trigger_boss_wave_entrance() -> void:
	if _is_stage_clearing or is_boss_active or _boss_spawn_queued:
		return
	_boss_spawn_queued = true
	var seq := _clear_seq_id
	if spawn_timer:
		spawn_timer.stop()
	var mini_lbl := get_node_or_null("%ObjectiveMiniLabel") as Label
	if mini_lbl:
		mini_lbl.text = "BOSS INCOMING!"
		mini_lbl.add_theme_color_override("font_color", Color(1.0, 0.3, 0.55, 1.0))
	show_popup("WARNING — BOSS APPROACHING!")
	var t := get_tree().create_timer(0.65, false)
	t.timeout.connect(func():
		if seq == _clear_seq_id and current_state == GameState.STATE_PLAYING and not _is_stage_clearing and not is_boss_active:
			_boss_spawn_queued = false
			spawn_enemy()
			if spawn_timer and current_state == GameState.STATE_PLAYING and not _is_stage_clearing:
				spawn_timer.start()
	)

func _on_spawn_timer_timeout() -> void:
	spawn_enemy()

func spawn_enemy() -> void:
	if current_state != GameState.STATE_PLAYING or get_tree().paused or _is_stage_clearing:
		return
	if _boss_spawn_queued and not is_boss_active:
		return

	var should_spawn_boss = false
	var bosses_to_spawn = 1

	if level_current_kills >= level_goal_kills:
		should_spawn_boss = does_level_have_boss(current_level)

		if should_spawn_boss:
			if current_level >= 50:
				if level_50_phase == 0:
					level_50_phase = 1
					bosses_to_spawn = 3
				elif level_50_phase == 1:
					bosses_to_spawn = 3
				elif level_50_phase == 2:
					bosses_to_spawn = 1
			else:
				bosses_to_spawn = maxi(1, get_boss_count(current_level))

	if should_spawn_boss:
		if not is_boss_active:
			_boss_spawn_queued = false
			is_boss_active = true
			active_bosses = bosses_to_spawn
			if current_level >= 50 and level_50_phase == 2:
				var omega := OMEGA_CORE_SCENE.instantiate()
				omega.omega_part = 1
				omega.position = Vector2(360.0, -110.0)
				omega.boss_target_y = 290.0
				add_child(omega)
				return

			var profiles: Array[int] = _get_boss_profiles_for_level(current_level)
			var is_twin: bool = (int(bosses_to_spawn) == 2)
			var is_triple: bool = (int(bosses_to_spawn) == 3)
			var is_two_part: bool = does_level_have_two_part_boss(current_level) or is_twin or is_triple

			for i in range(bosses_to_spawn):
				var boss = enemy_scene.instantiate()
				boss.enemy_type = 5
				boss.boss_profile = profiles[i % profiles.size()] if not profiles.is_empty() else 1
				boss.boss_part = 1
				boss.has_inner_core = is_two_part
				boss.is_twin_boss = is_twin
				boss.is_triple_boss = is_triple

				if bosses_to_spawn == 1:
					boss.lane_home_x = 360.0
					boss.position = Vector2(360.0, -90.0)
					boss.boss_target_y = 290.0
				elif bosses_to_spawn == 2:
					var lane_x2 := 185.0 + i * 350.0
					boss.lane_home_x = lane_x2
					boss.position = Vector2(lane_x2, -90.0 - (i % 2) * 35.0)
					boss.boss_target_y = 296.0 + (i % 2) * 45.0
				elif bosses_to_spawn == 3:
					var lane_x3 := 125.0 + i * 235.0
					boss.lane_home_x = lane_x3
					boss.position = Vector2(lane_x3, -90.0 - (i % 2) * 45.0)
					boss.boss_target_y = 282.0 if i == 1 else 326.0
				boss.speed = 70.0
				add_child(boss)
		else:
			if is_boss_test_mode:
				return
			if randf() < 0.15:
				var meteor = enemy_scene.instantiate()
				meteor.enemy_type = 1
				meteor.position = Vector2(randf_range(40.0, viewport_width - 40.0), -50.0)
				meteor.speed = randf_range(320.0, 480.0)
				add_child(meteor)
		return

	if enemy_scene:
		if current_level >= 15:
			_wave_pattern_counter += 1
			var squad_cadence: int = 4 if current_level >= 30 else 6
			if _wave_pattern_counter % squad_cadence == 0:
				_spawn_tactical_squadron()
				return

		var enemy = enemy_scene.instantiate()
		var spawn_x = randf_range(40.0, viewport_width - 40.0)
		enemy.position = Vector2(spawn_x, -50.0)

		var selected_type = 0
		var roll = randf()

		if current_level < 5:
			selected_type = 0
		elif current_level < 10:
			selected_type = 1 if roll < 0.25 else 0
		elif current_level < 15:
			if roll < 0.20: selected_type = 2
			elif roll < 0.40: selected_type = 1
			else: selected_type = 0
		elif current_level < 20:
			if roll < 0.20: selected_type = 3
			elif roll < 0.40: selected_type = 2
			elif roll < 0.60: selected_type = 1
			else: selected_type = 0
		elif current_level < 25:
			if roll < 0.20: selected_type = 4
			elif roll < 0.40: selected_type = 3
			elif roll < 0.58: selected_type = 2
			elif roll < 0.76: selected_type = 1
			else: selected_type = 0
		elif current_level < 28:
			if roll < 0.18: selected_type = 7
			elif roll < 0.30: selected_type = 6
			elif roll < 0.52: selected_type = 4
			elif roll < 0.72: selected_type = 3
			elif roll < 0.88: selected_type = 2
			else: selected_type = 1
		elif current_level < 30:
			if roll < 0.22: selected_type = 9
			elif roll < 0.38: selected_type = 6
			elif roll < 0.56: selected_type = 7
			elif roll < 0.74: selected_type = 4
			elif roll < 0.88: selected_type = 3
			else: selected_type = 2
		elif current_level < 35:
			# Sector IV Entry (30-34): Aegis Sentinels + Lancers + Hunters + Stealth (0 default rock filler)
			if roll < 0.24: selected_type = 10
			elif roll < 0.44: selected_type = 9
			elif roll < 0.62: selected_type = 8
			elif roll < 0.78: selected_type = 6
			elif roll < 0.90: selected_type = 7
			else: selected_type = 4
		elif current_level < 40:
			# Sector IV Apex (35-39): Plasma Weavers + Aegis Sentinels + Lancers + Hunters
			if roll < 0.24: selected_type = 11
			elif roll < 0.42: selected_type = 10
			elif roll < 0.58: selected_type = 9
			elif roll < 0.74: selected_type = 8
			elif roll < 0.88: selected_type = 6
			else: selected_type = 7
		elif current_level < 45:
			# Sector V Entry (40-44): Rift Reapers + Plasma Weavers + Aegis Sentinels + Lancers
			if roll < 0.24: selected_type = 12
			elif roll < 0.44: selected_type = 11
			elif roll < 0.62: selected_type = 10
			elif roll < 0.78: selected_type = 9
			elif roll < 0.90: selected_type = 8
			else: selected_type = 6
		else:
			# Sector V Apex (45-50): Full Endgame Singularity Armada
			if roll < 0.22: selected_type = 12
			elif roll < 0.42: selected_type = 11
			elif roll < 0.60: selected_type = 10
			elif roll < 0.76: selected_type = 9
			elif roll < 0.86: selected_type = 8
			elif roll < 0.93: selected_type = 6
			else: selected_type = 7

		enemy.enemy_type = selected_type
		enemy.speed = _compute_enemy_speed(selected_type)

		if current_level >= 20 and selected_type != 7:
			var elite_chance: float = clampf(0.10 + float(current_level - 20) * 0.008, 0.10, 0.34)
			if randf() < elite_chance:
				enemy.is_elite = true

		add_child(enemy)

func _compute_enemy_speed(e_type: int) -> float:
	var base_speed_min: float = 200.0 + (score / 10.0) * 8.0
	var base_speed_max: float = 350.0 + (score / 10.0) * 12.0
	match e_type:
		1:
			base_speed_min *= 1.6
			base_speed_max *= 1.6
		2:
			base_speed_min *= 0.7
			base_speed_max *= 0.7
		3:
			base_speed_min *= 1.1
			base_speed_max *= 1.1
		6:
			base_speed_min *= 0.85
			base_speed_max *= 0.85
		7:
			base_speed_min *= 0.6
			base_speed_max *= 0.6
		8:
			base_speed_min *= 0.95
			base_speed_max *= 0.95
		9:
			base_speed_min *= 0.88
			base_speed_max *= 0.88
		10:
			base_speed_min *= 0.68
			base_speed_max *= 0.68
		11:
			base_speed_min *= 0.74
			base_speed_max *= 0.74
		12:
			base_speed_min *= 0.92
			base_speed_max *= 0.92
	return randf_range(clampf(base_speed_min, 100.0, 650.0), clampf(base_speed_max, 200.0, 980.0))

func _spawn_tactical_squadron() -> void:
	if not enemy_scene:
		return
	var center_x: float = clampf(randf_range(160.0, viewport_width - 160.0), 160.0, viewport_width - 160.0)
	var specs: Array = []
	var ring_col: Color = Color(1.0, 0.55, 0.25, 0.65)

	if current_level >= 40:
		ring_col = Color(1.0, 0.18, 0.42, 0.82)
		var sec5_pat: int = (_wave_pattern_counter / 4) % 4
		match sec5_pat:
			0:
				# Twin Rift Reaper Ambush + Elite Aegis Sentinel anchor
				specs.append({"type": 12, "x": 140.0, "y": -60.0, "elite": false})
				specs.append({"type": 10, "x": 360.0, "y": -105.0, "elite": true})
				specs.append({"type": 12, "x": viewport_width - 140.0, "y": -60.0, "elite": current_level >= 46})
			1:
				# Singularity Cross-Matrix: Twin Plasma Weavers + Elite Lancer
				specs.append({"type": 11, "x": 150.0, "y": -65.0, "elite": false})
				specs.append({"type": 9, "x": 360.0, "y": -105.0, "elite": true})
				specs.append({"type": 11, "x": viewport_width - 150.0, "y": -65.0, "elite": false})
			2:
				# Omega Vanguard 4-Ship Strike
				specs.append({"type": 6, "x": 115.0, "y": -55.0, "elite": false})
				specs.append({"type": 12, "x": 285.0, "y": -95.0, "elite": false})
				specs.append({"type": 11, "x": 435.0, "y": -95.0, "elite": true})
				specs.append({"type": 8, "x": viewport_width - 115.0, "y": -55.0, "elite": false})
			_:
				# Crimson Lance & Shield Bastion
				specs.append({"type": 9, "x": 135.0, "y": -60.0, "elite": false})
				specs.append({"type": 10, "x": 360.0, "y": -60.0, "elite": true})
				specs.append({"type": 9, "x": viewport_width - 135.0, "y": -60.0, "elite": false})
				specs.append({"type": 12, "x": 360.0, "y": -140.0, "elite": false})
	elif current_level >= 30:
		ring_col = Color(1.0, 0.72, 0.16, 0.75)
		var sec4_pat: int = (_wave_pattern_counter / 4) % 4
		match sec4_pat:
			0:
				# Aegis Phalanx Shield Wall
				var center_lead: int = 11 if current_level >= 35 else 9
				specs.append({"type": 10, "x": 175.0, "y": -60.0, "elite": false})
				specs.append({"type": center_lead, "x": 360.0, "y": -115.0, "elite": true})
				specs.append({"type": 10, "x": viewport_width - 175.0, "y": -60.0, "elite": false})
			1:
				# Dual Rail Crossfire + Elite Hunter
				specs.append({"type": 9, "x": 130.0, "y": -60.0, "elite": false})
				specs.append({"type": 8, "x": 360.0, "y": -110.0, "elite": true})
				specs.append({"type": 9, "x": viewport_width - 130.0, "y": -60.0, "elite": false})
			2:
				# Prism Vortex Diamond
				var wing_prism: int = 11 if current_level >= 35 else 6
				specs.append({"type": wing_prism, "x": 160.0, "y": -60.0, "elite": false})
				specs.append({"type": 10, "x": 360.0, "y": -105.0, "elite": true})
				specs.append({"type": wing_prism, "x": viewport_width - 160.0, "y": -60.0, "elite": false})
			_:
				# Minefield Funnel + Elite Lancer
				specs.append({"type": 7, "x": 175.0, "y": -60.0, "elite": false})
				specs.append({"type": 9, "x": 360.0, "y": -105.0, "elite": true})
				specs.append({"type": 7, "x": viewport_width - 175.0, "y": -60.0, "elite": false})
	else:
		var pattern_idx: int = (_wave_pattern_counter / 6) % 3
		match pattern_idx:
			0:
				var lead_type: int = 2 if current_level >= 22 else 3
				var wing_type: int = 4 if current_level >= 20 else 1
				specs.append({"type": lead_type, "x": center_x, "y": -55.0, "elite": current_level >= 25})
				specs.append({"type": wing_type, "x": clampf(center_x - 95.0, 48.0, viewport_width - 48.0), "y": -110.0, "elite": false})
				specs.append({"type": wing_type, "x": clampf(center_x + 95.0, 48.0, viewport_width - 48.0), "y": -110.0, "elite": false})
			1:
				if current_level >= 28:
					specs.append({"type": 9, "x": 140.0, "y": -60.0, "elite": false})
					specs.append({"type": 2, "x": 360.0, "y": -110.0, "elite": true})
					specs.append({"type": 9, "x": viewport_width - 140.0, "y": -60.0, "elite": false})
				else:
					specs.append({"type": 3, "x": clampf(center_x - 115.0, 48.0, viewport_width - 48.0), "y": -60.0, "elite": false})
					specs.append({"type": 2, "x": center_x, "y": -110.0, "elite": current_level >= 20})
					specs.append({"type": 3, "x": clampf(center_x + 115.0, 48.0, viewport_width - 48.0), "y": -60.0, "elite": false})
			_:
				var t0: int = 6 if current_level >= 25 else 3
				var t1: int = 4 if current_level >= 20 else 2
				var t2: int = 9 if current_level >= 28 else (4 if current_level >= 20 else 3)
				specs.append({"type": t0, "x": 140.0, "y": -55.0, "elite": false})
				specs.append({"type": t1, "x": 360.0, "y": -95.0, "elite": current_level >= 24})
				specs.append({"type": t2, "x": viewport_width - 140.0, "y": -135.0, "elite": false})

	for spec in specs:
		var enemy = enemy_scene.instantiate()
		var s_type: int = int(spec["type"])
		enemy.enemy_type = s_type
		enemy.position = Vector2(float(spec["x"]), float(spec["y"]))
		enemy.speed = _compute_enemy_speed(s_type)
		if bool(spec["elite"]) and current_level >= 20 and s_type != 7:
			enemy.is_elite = true
		add_child(enemy)
		if vfx_manager:
			vfx_manager.spawn_expanding_ring(Vector2(float(spec["x"]), 24.0), ring_col, 10.0, 44.0, 0.24)

func _show_stage_tier_callout(force_tier_banner: bool = false) -> void:
	if current_level < 15:
		return
	var msg: String = ""
	match current_level:
		15:
			msg = "SECTOR 15 — INTERCEPTOR SQUADRONS & COMMANDER FLARES"
		20:
			msg = "SECTOR 20 — ELITE COMMANDS & V-FORMATIONS DETECTED"
		25:
			msg = "SECTOR 25 — GRAVITY MINES & STEALTH RAIDERS ACTIVE"
		28:
			msg = "SECTOR 28 — ORBITAL LANCERS DEPLOYED"
		30:
			msg = "SECTOR IV: HYPERION REACH — AEGIS SENTINELS ACTIVE"
		35:
			msg = "STAGE 35 — PLASMA WEAVERS & FLANKING BEAMS"
		40:
			msg = "SECTOR V: OMEGA SINGULARITY — RIFT REAPERS WARPING"
		45:
			msg = "APEX GAUNTLET — FULL SINGULARITY ARMADA ENGAGED"
		46:
			msg = "ENDGAME GAUNTLET — DUAL CAPITAL FLEETS ACTIVE"
		_:
			if force_tier_banner:
				if current_level >= 40:
					msg = "SECTOR V %d — RIFT REAPERS & PLASMA WEAVERS" % current_level
				elif current_level >= 35:
					msg = "SECTOR IV %d — PLASMA WEAVERS & AEGIS SENTINELS" % current_level
				elif current_level >= 30:
					msg = "SECTOR IV %d — AEGIS SENTINELS & ORBITAL LANCERS" % current_level
				elif current_level >= 28:
					msg = "SECTOR %d — ORBITAL LANCERS & ELITE SQUADRONS" % current_level
				elif current_level >= 20:
					msg = "SECTOR %d — ELITE FORCES & TACTICAL FORMATIONS" % current_level
				else:
					msg = "SECTOR %d — SQUADRON ESCALATION ACTIVE" % current_level
	if not msg.is_empty():
		var hspec: Dictionary = StageHazardScript.get_hazard_spec(current_level)
		var htag: String = String(hspec.get("tag", ""))
		if not htag.is_empty() and not msg.contains(htag):
			msg += "  •  " + htag
		show_popup(msg)

func add_score(amount: int) -> void:
	if current_state != GameState.STATE_PLAYING or _is_stage_clearing or _is_stage_losing:
		return
	score += amount
	update_score_label()

	if is_boss_active:
		return

	level_current_kills += 1
	update_objectives()

	if level_current_kills >= level_goal_kills:
		if not does_level_have_boss(current_level):
			trigger_level_clear(false)
		elif not _boss_spawn_queued:
			_trigger_boss_wave_entrance()
	else:
		_update_spawn_rate()

func update_score_label() -> void:
	if score_label:
		score_label.text = str(score)
		score_label.pivot_offset = score_label.size * 0.5
		# Pulse animation
		if score_label.get_parent():
			var tween = create_tween()
			tween.tween_property(score_label, "scale", Vector2(1.15, 1.15), 0.08).set_ease(Tween.EASE_OUT)
			tween.tween_property(score_label, "scale", Vector2(1.0, 1.0), 0.12).set_ease(Tween.EASE_IN)

func update_objectives() -> void:
	var mini_lbl := get_node_or_null("%ObjectiveMiniLabel") as Label
	var bar := get_node_or_null("%MissionProgressHUD") as ProgressBar
	if not mini_lbl or not bar:
		return

	if _is_stage_losing:
		mini_lbl.text = "SIMULATION FAILED" if is_boss_test_mode else "MISSION FAILED"
		mini_lbl.add_theme_color_override("font_color", Color(1.0, 0.24, 0.30, 1.0))
		bar.value = 0
		return

	if is_boss_active:
		mini_lbl.text = "BOSS ACTIVE"
		mini_lbl.add_theme_color_override("font_color", Color(1.0, 0.35, 0.65, 1.0))
		bar.max_value = 1
		bar.value = 1
	else:
		var goal := maxi(1, level_goal_kills)
		var cur := clampi(level_current_kills, 0, goal)
		if is_endless_mode:
			mini_lbl.text = "WAVE %d  •  %d / %d" % [current_level, cur, goal]
		else:
			mini_lbl.text = "THREATS %d / %d" % [cur, goal]
		mini_lbl.add_theme_color_override("font_color", Color(0.55, 0.94, 1.0, 0.95))
		bar.max_value = goal
		bar.value = cur

var _combo_tw: Tween = null

func _on_combo_changed(count: int) -> void:
	var pill := get_node_or_null("%ComboPill") as PanelContainer
	var lbl := get_node_or_null("%ComboLabel") as Label
	if not pill or not lbl:
		return
	if count < 2:
		pill.visible = false
		return
	var mult := 3 if count >= 6 else (2 if count >= 3 else 1)
	lbl.text = "COMBO x%d!  (%dX)" % [count, mult]
	_update_combo_position()
	pill.visible = true
	pill.pivot_offset_ratio = Vector2(0.5, 0.5)
	if _combo_tw and _combo_tw.is_valid():
		_combo_tw.kill()
	pill.scale = Vector2(1.24, 1.24)
	_combo_tw = pill.create_tween()
	_combo_tw.set_ignore_time_scale(true)
	_combo_tw.tween_property(pill, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _update_combo_position() -> void:
	var pill := get_node_or_null("%ComboPill") as Control
	if not pill:
		return
	var h := pill.offset_bottom - pill.offset_top
	var top_y := _combo_base_y + (62.0 if is_boss_active else 0.0)
	pill.offset_top = top_y
	pill.offset_bottom = top_y + h

func _show_touch_guide() -> void:
	var banner := get_node_or_null("%TouchGuideBanner") as Control
	if not banner:
		return
	_touch_guide_seq += 1
	var seq := _touch_guide_seq
	var lbl := banner.get_node_or_null("TouchGuideLabel") as Label
	if lbl:
		lbl.text = "SLIDE BELOW SHIP TO STEER  •  2x TAP OVERDRIVE" if relative_touch_mode else "TOUCH ANYWHERE TO STEER  •  2x TAP OVERDRIVE"
	banner.modulate.a = 0.0
	banner.visible = true
	var tw := banner.create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_property(banner, "modulate:a", 0.92, 0.25)
	var timer := get_tree().create_timer(4.0, true, false, true)
	timer.timeout.connect(func():
		if seq == _touch_guide_seq:
			_dismiss_touch_guide()
	)

func _dismiss_touch_guide() -> void:
	var banner := get_node_or_null("%TouchGuideBanner") as Control
	if not banner or not banner.visible:
		return
	_touch_guide_seq += 1
	var seq := _touch_guide_seq
	var tw := banner.create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_property(banner, "modulate:a", 0.0, 0.35)
	tw.tween_callback(func():
		if seq == _touch_guide_seq and is_instance_valid(banner):
			banner.visible = false
	)

func update_player_stats(lives: int, shield: int, boost: float, bombs: int = 0) -> void:
	if lives_label:
		var old_lives = int(lives_label.text) if lives_label.text.is_valid_int() else 3
		lives_label.text = str(lives)
		if lives < old_lives and lives_label.get_parent():
			var tween = create_tween()
			tween.tween_property(lives_label, "modulate", Color(2, 0.5, 0.5, 1), 0.15)
			tween.tween_property(lives_label, "modulate", Color(1, 1, 1, 1), 0.3)

	if bomb_button:
		bomb_button.text = "EMP (" + str(bombs) + ")"
		bomb_button.disabled = (bombs <= 0)
		if bombs > 0:
			bomb_button.add_theme_color_override("font_color", Color(1, 0.85, 0.15))
		else:
			bomb_button.add_theme_color_override("font_color", Color(0.45, 0.4, 0.35))

	if %ShieldBar and player:
		var target_count = player.max_shield
		while %ShieldBar.get_child_count() < target_count:
			var new_cell = Panel.new()
			new_cell.custom_minimum_size = Vector2(8, 20)
			new_cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
			%ShieldBar.add_child(new_cell)
		while %ShieldBar.get_child_count() > target_count:
			var cell = %ShieldBar.get_child(%ShieldBar.get_child_count() - 1)
			%ShieldBar.remove_child(cell)
			cell.queue_free()
		
		var count = %ShieldBar.get_child_count()
		for i in range(count):
			var cell = %ShieldBar.get_child(i)
			if i >= (count - shield):
				cell.add_theme_stylebox_override("panel", style_shield_full)
			else:
				cell.add_theme_stylebox_override("panel", style_empty)

		var shield_ui := get_node_or_null("%ShieldUI") as Control
		if shield_ui:
			shield_ui.modulate = Color(1.0, 0.45, 0.45, 1.0) if shield <= 1 else Color.WHITE

	if %BoostBar and player:
		var target_count = int(round(player.max_boost))
		while %BoostBar.get_child_count() < target_count:
			var new_cell = Panel.new()
			new_cell.custom_minimum_size = Vector2(8, 24)
			new_cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
			%BoostBar.add_child(new_cell)
		while %BoostBar.get_child_count() > target_count:
			var cell = %BoostBar.get_child(%BoostBar.get_child_count() - 1)
			%BoostBar.remove_child(cell)
			cell.queue_free()
			
		var boost_level = int(round(boost))
		var count = %BoostBar.get_child_count()
		for i in range(count):
			var cell = %BoostBar.get_child(i)
			if i >= (count - boost_level):
				cell.add_theme_stylebox_override("panel", style_boost_full)
			else:
				cell.add_theme_stylebox_override("panel", style_empty)

		var boost_ui := get_node_or_null("%BoostUI") as Control
		if boost_ui:
			boost_ui.modulate = Color(1.35, 0.75, 1.2, 1.0) if player.is_boosting else Color.WHITE

func spawn_player_hit_effect(hit_position: Vector2) -> void:
	shake_intensity = 15.0
	var explosion_scene = preload("res://explosion.tscn")
	if explosion_scene:
		var explosion = explosion_scene.instantiate()
		explosion.global_position = hit_position
		explosion.scale = Vector2(1.5, 1.5)
		explosion.ring_color = Color(0.2, 0.9, 1.0, 0.95)
		add_child(explosion)
	if vfx_manager:
		vfx_manager.spawn_hit_sparks(hit_position, Color(0.2, 0.9, 1.0), 10)

var boss_name: String = ""
var boss_entrance_tween: Tween = null
var _boss_panel_fading: bool = false
var _boss_wave_max_hp: int = 0

func _hide_boss_panel_immediately() -> void:
	if boss_entrance_tween and boss_entrance_tween.is_valid():
		boss_entrance_tween.kill()
	boss_entrance_tween = null
	_boss_panel_fading = false
	_boss_wave_max_hp = 0
	if boss_panel:
		boss_panel.hide()
		boss_panel.modulate = Color.WHITE

func show_boss_health_bar(max_hp: int, p_boss_name: String = "UNKNOWN") -> void:
	is_boss_active = true
	sync_environment_vfx()
	update_objectives()
	_update_combo_position()
	if boss_panel and boss_progress_bar:
		# Accumulate HP only for multi-boss units joining the SAME active wave (not while fading out).
		if boss_panel.visible and not _boss_panel_fading and active_bosses > 1 and _boss_wave_max_hp > 0:
			_boss_wave_max_hp += max_hp
			boss_max_health = _boss_wave_max_hp
			boss_health += max_hp
			boss_progress_bar.max_value = boss_max_health
			boss_progress_bar.value = boss_health
			var name_lbl = get_node_or_null("%BossNameLabel")
			if name_lbl and boss_name != p_boss_name:
				name_lbl.text = "TWIN GUARDIANS [I/II]" if get_boss_count(current_level) == 2 else "SECTOR ARMADA FLEET"
			var hp_lbl = get_node_or_null("%BossHPLabel")
			if hp_lbl:
				hp_lbl.text = "100%"
			return

		if boss_entrance_tween and boss_entrance_tween.is_valid():
			boss_entrance_tween.kill()
		_boss_panel_fading = false

		SoundManager.play("boss_entrance")
		if vfx_manager:
			vfx_manager.add_trauma(0.38)
			vfx_manager.spawn_floating_text(Vector2(viewport_width * 0.5, 265.0), "WARNING: " + p_boss_name, Color(1.0, 0.15, 0.45), 1.25)
		_boss_wave_max_hp = max_hp
		boss_max_health = max_hp
		boss_health = max_hp
		boss_name = p_boss_name
		boss_progress_bar.max_value = max_hp
		boss_progress_bar.value = max_hp

		var name_label = get_node_or_null("%BossNameLabel")
		if name_label:
			name_label.text = p_boss_name

		var hp_label = get_node_or_null("%BossHPLabel")
		if hp_label:
			hp_label.text = "100%"

		if style_boss_fill:
			style_boss_fill.bg_color = Color(1.0, 0.0, 0.47, 1.0)
			style_boss_fill.shadow_color = Color(1.0, 0.0, 0.47, 0.6)

		boss_panel.modulate = Color(1, 1, 1, 0)
		boss_panel.show()

		boss_entrance_tween = create_tween()
		boss_entrance_tween.tween_property(boss_panel, "modulate", Color(3, 1, 1, 1), 0.15).set_ease(Tween.EASE_OUT)
		boss_entrance_tween.tween_property(boss_panel, "modulate", Color(1, 1, 1, 1), 0.3).set_ease(Tween.EASE_IN)

func recalc_boss_wave_hp(p_boss_name: String = "") -> void:
	is_boss_active = true
	var total_hp := 0
	var total_max := 0
	for n in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(n) and not n.is_queued_for_deletion() and n.get("enemy_type") == 5:
			total_hp += maxi(0, int(n.health))
			total_max += int(n.max_health)
	if total_max <= 0:
		return
	_boss_wave_max_hp = total_max
	boss_max_health = total_max
	boss_health = total_hp
	if boss_progress_bar:
		boss_progress_bar.max_value = total_max
		boss_progress_bar.value = total_hp
	var name_lbl = get_node_or_null("%BossNameLabel")
	if name_lbl and not p_boss_name.is_empty():
		var multi_tag := "TRIAD" if (current_level >= 50 or active_bosses >= 3) else "TWIN"
		name_lbl.text = p_boss_name if active_bosses <= 1 else "%s + %s" % [p_boss_name, multi_tag]
	var hp_lbl = get_node_or_null("%BossHPLabel")
	if hp_lbl:
		var pct := int(round(float(total_hp) / float(maxi(1, total_max)) * 100.0))
		hp_lbl.text = str(clampi(pct, 0, 100)) + "%"

func update_boss_health(hp: int, max_hp: int) -> void:
	# Calculate total combined health across living bosses against wave max HP so killing 1 boss never jumps % back to 100%
	var total_health = 0
	var summed_max_health = 0

	var bosses = get_tree().get_nodes_in_group("enemies")
	for boss in bosses:
		if is_instance_valid(boss) and not boss.is_queued_for_deletion() and boss.get("enemy_type") == 5:
			total_health += maxi(0, int(boss.health))
			summed_max_health += int(boss.max_health)

	if summed_max_health > 0 or _boss_wave_max_hp > 0:
		var effective_max := maxi(_boss_wave_max_hp, summed_max_health)
		boss_health = total_health
		boss_max_health = effective_max
		if boss_progress_bar:
			boss_progress_bar.max_value = effective_max
			boss_progress_bar.value = total_health

		var hp_label = get_node_or_null("%BossHPLabel")
		if hp_label:
			var pct = int(round(float(total_health) / float(maxi(1, effective_max)) * 100.0))
			hp_label.text = str(clampi(pct, 0, 100)) + "%"
	else:
		# Fallback if no bosses found (already cleared)
		boss_health = maxi(0, hp)
		if boss_progress_bar:
			boss_progress_bar.value = boss_health
		var hp_label = get_node_or_null("%BossHPLabel")
		if hp_label:
			var pct = int(round(float(boss_health) / float(maxi(1, max_hp)) * 100.0))
			hp_label.text = str(clampi(pct, 0, 100)) + "%"

	var hp_ratio = float(boss_health) / float(boss_max_health) if boss_max_health > 0 else 1.0
	if style_boss_fill:
		if hp_ratio <= 0.2:
			var pulse = abs(sin(Time.get_ticks_msec() * 0.008))
			style_boss_fill.bg_color = Color(1.0, lerp(0.0, 0.3, pulse), 0.0, 1.0)
			style_boss_fill.shadow_color = Color(1.0, 0.1, 0.0, 0.6)
		elif hp_ratio <= 0.5:
			style_boss_fill.bg_color = Color(1.0, 0.6, 0.0, 1.0)
			style_boss_fill.shadow_color = Color(1.0, 0.6, 0.0, 0.6)
		else:
			style_boss_fill.bg_color = Color(1.0, 0.0, 0.47, 1.0)
			style_boss_fill.shadow_color = Color(1.0, 0.0, 0.47, 0.6)

func _spawn_boss_death_fireworks(origin: Vector2, col: Color, is_final: bool = false) -> void:
	if not is_inside_tree():
		return
	var seq := _clear_seq_id
	var explosion_scene := preload("res://explosion.tscn")
	var delays := [0.16, 0.34, 0.56, 0.82, 1.08, 1.38] if is_final else [0.18, 0.38, 0.62, 0.90]
	for idx in range(delays.size()):
		var delay: float = delays[idx]
		var is_big: bool = (idx == delays.size() - 1)
		var timer := get_tree().create_timer(delay, true, false, true)
		timer.timeout.connect(func():
			if seq != _clear_seq_id or not is_inside_tree():
				return
			var offset := Vector2.ZERO if is_big else Vector2(randf_range(-85.0, 85.0), randf_range(-65.0, 65.0))
			var blast_pos := origin + offset
			if explosion_scene:
				var ex := explosion_scene.instantiate()
				ex.global_position = blast_pos
				ex.scale = Vector2.ONE * (3.6 if is_big else randf_range(1.4, 2.2))
				ex.ring_color = Color(1.0, 0.92, 0.45, 1.0) if is_big else col
				add_child(ex)
			SoundManager.play("explosion" if is_big else "enemy_destroy", -2.0 if is_big else -6.0)
			trigger_haptic(180 if is_big else 60)
			if vfx_manager:
				vfx_manager.add_trauma(0.90 if is_big else 0.38)
				vfx_manager.spawn_hit_sparks(blast_pos, Color(1.0, 0.9, 0.4) if is_big else col, 14 if is_big else 7)
				if is_big:
					vfx_manager.spawn_shockwave(blast_pos, 0.055, 1.25)
					vfx_manager.spawn_expanding_ring(blast_pos, Color(1.0, 0.9, 0.4, 0.95), 24.0, 9.0, 0.5, 4.5)
				else:
					vfx_manager.spawn_expanding_ring(blast_pos, col, 16.0, 4.2, 0.32, 3.0)
		)

func on_boss_defeated(dead_boss: Node = null) -> void:
	var remaining := 0
	for n in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(n) and n != dead_boss and not n.is_queued_for_deletion():
			if n.get("enemy_type") == 5 and int(n.get("health")) > 0:
				remaining += 1

	active_bosses = mini(maxi(0, active_bosses - 1), remaining)
	if active_bosses > 0:
		update_boss_health(0, 1)
		return

	trigger_haptic(220)

	is_boss_active = false
	_boss_spawn_queued = false
	_boss_wave_max_hp = 0
	_update_combo_position()
	sync_environment_vfx()
	if boss_panel:
		if boss_entrance_tween and boss_entrance_tween.is_valid():
			boss_entrance_tween.kill()
		_boss_panel_fading = true
		boss_entrance_tween = create_tween()
		boss_entrance_tween.set_ignore_time_scale(true)
		boss_entrance_tween.tween_property(boss_panel, "modulate", Color(4, 4, 4, 1), 0.1)
		boss_entrance_tween.tween_property(boss_panel, "modulate", Color(1, 1, 1, 0), 0.35).set_ease(Tween.EASE_IN)
		boss_entrance_tween.tween_callback(func():
			_boss_panel_fading = false
			if is_instance_valid(boss_panel):
				boss_panel.hide()
				boss_panel.modulate = Color.WHITE
		)

	if current_level >= 50 and level_50_phase == 1:
		level_50_phase = 2
		_boss_spawn_queued = true
		if spawn_timer:
			spawn_timer.stop()
		# Clear lingering Phase-1 bullets and escort fighters during Phase-2 intro beat
		for b in get_tree().get_nodes_in_group("enemy_bullets"):
			if is_instance_valid(b):
				b.queue_free()
		for e in get_tree().get_nodes_in_group("enemies"):
			if is_instance_valid(e) and not e.is_queued_for_deletion() and e.get("enemy_type") != 5:
				e.queue_free()
		var mini_lbl := get_node_or_null("%ObjectiveMiniLabel") as Label
		if mini_lbl:
			mini_lbl.text = "OMEGA CORE INCOMING!"
			mini_lbl.add_theme_color_override("font_color", Color(1.0, 0.25, 0.35, 1.0))
		var seq := _clear_seq_id
		show_popup("PHASE 1 CLEARED — OMEGA CORE APPROACHING!")
		get_tree().create_timer(2.2, false).timeout.connect(func():
			if seq == _clear_seq_id and current_state == GameState.STATE_PLAYING and not _is_stage_clearing:
				_boss_spawn_queued = false
				level_current_kills = maxi(level_current_kills, level_goal_kills)
				spawn_enemy()
				if spawn_timer and not is_boss_test_mode and current_state == GameState.STATE_PLAYING and not _is_stage_clearing:
					spawn_timer.start()
		)
		return

	var focus_pos: Vector2 = dead_boss.global_position if (dead_boss and is_instance_valid(dead_boss)) else Vector2(360.0, 300.0)
	var accent_col: Color = dead_boss.get("_accent_color") if (dead_boss and "_accent_color" in dead_boss) else Color(1.0, 0.35, 0.65)
	trigger_level_clear(true, focus_pos, accent_col)

func trigger_level_clear(was_boss: bool = false, focus_pos: Vector2 = Vector2(360.0, 310.0), accent_col: Color = Color(0.0, 0.94, 1.0)) -> void:
	if _is_stage_clearing or _is_stage_losing:
		return
	_is_stage_clearing = true
	_clear_seq_id += 1
	var seq := _clear_seq_id

	if spawn_timer:
		spawn_timer.stop()

	# Clear stray enemy projectiles and non-boss minions cleanly so victory celebration is safe
	for b in get_tree().get_nodes_in_group("enemy_bullets"):
		if is_instance_valid(b):
			b.queue_free()
	for e in get_tree().get_nodes_in_group("enemies"):
		if is_instance_valid(e) and not e.is_queued_for_deletion():
			if e.get("enemy_type") != 5:
				if vfx_manager:
					vfx_manager.spawn_hit_sparks(e.global_position, Color(0.4, 0.9, 1.0), 6)
				e.queue_free()

	_last_cleared_stage = current_level
	_last_cleared_was_boss = was_boss
	_last_cleared_boss_label = ""
	if was_boss:
		var info := get_boss_info_for_level(current_level)
		_last_cleared_boss_label = String(info.desc).to_upper()

	# Check whether clearing this stage unlocks a new hangar starfighter
	_unlocked_ship_notice = ""
	var prev_unlocked := max_unlocked_level
	if not is_boss_test_mode and current_level >= max_unlocked_level:
		max_unlocked_level = mini(50, current_level + 1)
		save_settings()
		if max_unlocked_level > prev_unlocked and ship_hangar:
			for s_idx in range(ship_hangar.UNLOCK_LEVELS.size()):
				if int(ship_hangar.UNLOCK_LEVELS[s_idx]) == max_unlocked_level:
					var sd: Dictionary = ship_hangar.get_ship_by_index(s_idx)
					_unlocked_ship_notice = String(sd.get("name", ""))
					break

	if player:
		player.shield = player.max_shield
		player._shield_pulse = 1.0
		player.make_invulnerable(3.0)
		player.update_hud()

	SoundManager.play("level_clear")

	if vfx_manager:
		if was_boss:
			vfx_manager.spawn_expanding_ring(focus_pos, accent_col, 24.0, 7.5, 0.55, 4.0)
		var msg := "OMEGA CORE DESTROYED!" if (was_boss and current_level >= 50) else (
			"STAGE %d BOSS DESTROYED!" % current_level if was_boss else "STAGE %d CLEARED!" % current_level
		)
		vfx_manager.spawn_floating_text(
			Vector2(viewport_width * 0.5, 420.0),
			msg,
			Color(1.0, 0.88, 0.25) if was_boss else Color(0.15, 0.96, 1.0),
			1.35
		)
		if not was_boss and player:
			vfx_manager.spawn_expanding_ring(player.global_position, Color(0.0, 0.95, 1.0, 0.9), 20.0, 6.0, 0.45, 3.0)
	show_popup("SECTOR %d SECURED!" % current_level)

	var wait_duration := (2.35 if current_level >= 50 else 1.75) if was_boss else 1.05
	var done_timer := get_tree().create_timer(wait_duration, true, false, true)
	done_timer.timeout.connect(func():
		if seq != _clear_seq_id or current_state != GameState.STATE_PLAYING:
			return
		_is_stage_clearing = false
		if is_endless_mode:
			show_popup("WAVE %d CLEARED! DIFFICULTY UP!" % current_level)
			advance_level()
		elif current_level >= 50:
			if %VictoryScoreLabel:
				%VictoryScoreLabel.text = "FINAL SCORE: " + str(int(score))
			set_state(GameState.STATE_VICTORY)
		else:
			set_state(GameState.STATE_LEVEL_COMPLETE)
	)

func advance_level() -> void:
	_clear_seq_id += 1
	_is_stage_clearing = false
	_is_stage_losing = false
	_boss_spawn_queued = false
	is_boss_active = false
	active_bosses = 0
	level_50_phase = 0
	_wave_pattern_counter = 0
	clear_game_entities()
	if boss_panel:
		_hide_boss_panel_immediately()

	current_level += 1
	level_goal_kills = get_level_goal_kills(current_level)
	level_current_kills = 0
	survival_timer = 0.0
	_update_spawn_rate()

	if %Sub:
		%Sub.text = "STAGE " + str(current_level)

	if player:
		var bonus = (current_level - 1) / 10
		player.max_shield = 5 + bonus
		player.max_boost = 4.0 + float(bonus)
		player.max_lives = 3 + bonus
		player.shield = player.max_shield
		player.boost = player.max_boost
		var floor_weapon := 3 if current_level >= 35 else (2 if current_level >= 20 else 1)
		player.weapon_level = maxi(player.weapon_level, floor_weapon)
		player.is_invulnerable = false
		player.modulate = Color.WHITE
		player.update_hud()

	_show_touch_guide()
	set_state(GameState.STATE_PLAYING)
	_show_stage_tier_callout(false)

func trigger_game_over() -> void:
	if _is_stage_clearing or _is_stage_losing or current_state == GameState.STATE_GAME_OVER or current_state == GameState.STATE_NAME_ENTRY or current_state == GameState.STATE_VICTORY:
		return

	_is_stage_losing = true
	_clear_seq_id += 1
	var seq := _clear_seq_id

	if spawn_timer:
		spawn_timer.stop()

	# Clear incoming hazards and active player lasers so defeat signals read cleanly on screen
	for b in get_tree().get_nodes_in_group("enemy_bullets"):
		if is_instance_valid(b):
			b.queue_free()
	for l in get_tree().get_nodes_in_group("lasers"):
		if is_instance_valid(l):
			l.queue_free()

	var death_pos: Vector2 = Vector2(viewport_width * 0.5, 980.0)
	if player:
		death_pos = player.global_position
		player.hide()
		player.set_process(false)
		if player.has_node("ShootTimer"):
			player.get_node("ShootTimer").stop()
		player.set_deferred("monitoring", false)
		player.set_deferred("monitorable", false)

	SoundManager.play("explosion", -2.0)
	SoundManager.play("game_over")
	trigger_haptic(300)

	var exp_sc := preload("res://explosion.tscn")
	if exp_sc and is_inside_tree():
		var ex = exp_sc.instantiate()
		ex.global_position = death_pos
		ex.scale = Vector2(2.4, 2.4)
		ex.ring_color = Color(1.0, 0.18, 0.28, 1.0)
		add_child(ex)

	var fail_world_msg := "BOSS TEST FAILED!" if is_boss_test_mode else (
		"WAVE %d FAILED!" % current_level if is_endless_mode else "STAGE %d FAILED!" % current_level
	)
	var fail_popup_msg := "BOSS TEST FAILED — SHIP DESTROYED!" if is_boss_test_mode else (
		"WAVE %d FAILED — HULL DESTROYED!" % current_level if is_endless_mode else "STAGE %d FAILED — HULL DESTROYED!" % current_level
	)

	var mini_lbl := get_node_or_null("%ObjectiveMiniLabel") as Label
	if mini_lbl:
		mini_lbl.text = "SIMULATION FAILED" if is_boss_test_mode else "MISSION FAILED"
		mini_lbl.add_theme_color_override("font_color", Color(1.0, 0.24, 0.30, 1.0))

	if vfx_manager:
		vfx_manager.trigger_damage_flash()
		vfx_manager.add_trauma(0.88)
		vfx_manager.spawn_shockwave(death_pos, 0.055, 1.1)
		vfx_manager.spawn_expanding_ring(death_pos, Color(1.0, 0.15, 0.25, 0.95), 22.0, 7.0, 0.50, 4.0)
		vfx_manager.spawn_floating_text(
			Vector2(viewport_width * 0.5, 420.0),
			fail_world_msg,
			Color(1.0, 0.24, 0.30),
			1.35
		)
	show_popup(fail_popup_msg)

	var lose_timer := get_tree().create_timer(0.95, true, false, true)
	lose_timer.timeout.connect(func():
		if seq != _clear_seq_id or current_state != GameState.STATE_PLAYING:
			return
		_is_stage_losing = false
		set_state(GameState.STATE_GAME_OVER)
	)

func toggle_pause() -> void:
	if current_state != GameState.STATE_PLAYING and current_state != GameState.STATE_PAUSED:
		return

	if current_state == GameState.STATE_PLAYING:
		set_state(GameState.STATE_PAUSED)
	else:
		set_state(GameState.STATE_PLAYING)

var _popup_seq: int = 0
var _popup_tw: Tween = null

func show_popup(text: String) -> void:
	if popup_label and popup_panel:
		_popup_seq += 1
		var seq := _popup_seq
		popup_label.text = text
		popup_panel.pivot_offset_ratio = Vector2(0.5, 0.5)
		popup_panel.scale = Vector2(0.72, 0.72)
		popup_panel.modulate.a = 0.0
		popup_panel.show()
		if _popup_tw and _popup_tw.is_valid():
			_popup_tw.kill()
		_popup_tw = popup_panel.create_tween()
		_popup_tw.set_ignore_time_scale(true)
		_popup_tw.set_parallel(true)
		_popup_tw.tween_property(popup_panel, "scale", Vector2.ONE, 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_popup_tw.tween_property(popup_panel, "modulate:a", 1.0, 0.16)
		var t = get_tree().create_timer(1.5, true, false, true)
		t.timeout.connect(func():
			if seq == _popup_seq and is_instance_valid(popup_panel):
				var out_tw := popup_panel.create_tween()
				out_tw.set_ignore_time_scale(true)
				out_tw.tween_property(popup_panel, "modulate:a", 0.0, 0.2)
				out_tw.tween_callback(func():
					if seq == _popup_seq and is_instance_valid(popup_panel):
						popup_panel.hide()
				)
		)

func adjust_sensitivity(amount: float) -> void:
	sensitivity = clamp(sensitivity + amount, 1.0, 3.0)
	%SensValueLabel.text = "%.1f" % sensitivity
	if player:
		player.sensitivity = sensitivity
	save_settings()

func close_sub_panel() -> void:
	if player and player.visible:
		set_state(GameState.STATE_PLAYING)
	else:
		is_boss_test_mode = false
		set_state(GameState.STATE_MAIN_MENU)

func load_high_scores() -> void:
	if FileAccess.file_exists("user://high_scores.json"):
		var file = FileAccess.open("user://high_scores.json", FileAccess.READ)
		if file:
			var json_string = file.get_as_text()
			file.close()

			var json = JSON.new()
			var parse_err = json.parse(json_string)
			if parse_err == OK:
				if json.data is Array:
					high_scores = json.data
					return

	high_scores = [
		{"name": "COMMANDER", "score": 1000},
		{"name": "VECTORS", "score": 600},
		{"name": "NEON", "score": 400},
		{"name": "ORION", "score": 200},
		{"name": "SOLAR", "score": 50}
	]
	save_high_scores()

func save_high_scores() -> void:
	var file = FileAccess.open("user://high_scores.json", FileAccess.WRITE)
	if file:
		var json_string = JSON.stringify(high_scores)
		file.store_string(json_string)
		file.close()

func load_settings() -> void:
	if FileAccess.file_exists("user://settings.json"):
		var file = FileAccess.open("user://settings.json", FileAccess.READ)
		if file:
			var json_string = file.get_as_text()
			file.close()

			var json = JSON.new()
			var parse_err = json.parse(json_string)
			if parse_err == OK:
				if json.data is Dictionary:
					sensitivity = json.data.get("sensitivity", 1.6)
					%SensValueLabel.text = "%.1f" % sensitivity
					if SoundManager and json.data.has("laser_style"):
						SoundManager.laser_style = json.data.get("laser_style")
					if json.data.has("max_unlocked_level"):
						max_unlocked_level = int(json.data.get("max_unlocked_level", 1))
					if json.data.has("equipped_ship"):
						equipped_ship_index = int(json.data.get("equipped_ship", 0))
					if json.data.has("haptics_enabled"):
						haptics_enabled = bool(json.data.get("haptics_enabled", true))
					if json.data.has("vfx_quality_high"):
						vfx_quality_high = bool(json.data.get("vfx_quality_high", true))
					if json.data.has("relative_touch"):
						relative_touch_mode = bool(json.data.get("relative_touch", true))
					if player:
						player.relative_touch_mode = relative_touch_mode
					if SoundManager:
						if json.data.has("master_volume"):
							SoundManager.set_volume(float(json.data.get("master_volume", 0.8)))
						if json.data.has("is_muted"):
							SoundManager.set_mute(bool(json.data.get("is_muted", false)))
					_update_sound_label()
					_update_volume_label()
					_update_haptics_label()
					_update_vfx_label()
					_update_touch_mode_label()
					return

	sensitivity = 1.6
	relative_touch_mode = true
	if player:
		player.relative_touch_mode = relative_touch_mode
	%SensValueLabel.text = "%.1f" % sensitivity
	_update_sound_label()
	_update_volume_label()
	_update_haptics_label()
	_update_vfx_label()
	_update_touch_mode_label()

func save_settings() -> void:
	var file = FileAccess.open("user://settings.json", FileAccess.WRITE)
	if file:
		var settings_data = {
			"sensitivity": sensitivity,
			"laser_style": SoundManager.laser_style if SoundManager else "sine_chirp",
			"max_unlocked_level": max_unlocked_level,
			"equipped_ship": equipped_ship_index,
			"haptics_enabled": haptics_enabled,
			"vfx_quality_high": vfx_quality_high,
			"relative_touch": relative_touch_mode,
			"master_volume": SoundManager.master_volume if SoundManager else 0.8,
			"is_muted": SoundManager.is_muted if SoundManager else false
		}
		var json_string = JSON.stringify(settings_data)
		file.store_string(json_string)
		file.close()

func adjust_volume(delta: float) -> void:
	if not SoundManager: return
	SoundManager.set_volume(SoundManager.master_volume + delta)
	SoundManager.set_mute(false)
	_update_volume_label()
	save_settings()

func toggle_mute() -> void:
	if not SoundManager: return
	SoundManager.toggle_mute()
	_update_volume_label()
	save_settings()

func _update_volume_label() -> void:
	if not SoundManager: return
	if has_node("%VolValueLabel"):
		var pct = int(round(SoundManager.master_volume * 100.0))
		%VolValueLabel.text = str(pct) + "%"
	if has_node("%MuteBtn"):
		%MuteBtn.text = "UNMUTE" if SoundManager.is_muted else "MUTE"
		%MuteBtn.add_theme_color_override("font_color", Color(1, 0.4, 0.4) if SoundManager.is_muted else Color(0, 0.94, 1))

func toggle_haptics() -> void:
	haptics_enabled = not haptics_enabled
	_update_haptics_label()
	if haptics_enabled:
		trigger_haptic(80)
	save_settings()

func _update_haptics_label() -> void:
	if has_node("%HapticsToggleBtn"):
		%HapticsToggleBtn.text = "ON" if haptics_enabled else "OFF"
		%HapticsToggleBtn.add_theme_color_override("font_color", Color(0, 0.94, 1) if haptics_enabled else Color(0.6, 0.6, 0.6))

func toggle_vfx_quality() -> void:
	vfx_quality_high = not vfx_quality_high
	apply_vfx_quality()
	save_settings()

func toggle_touch_mode() -> void:
	relative_touch_mode = not relative_touch_mode
	if player:
		player.relative_touch_mode = relative_touch_mode
	_update_touch_mode_label()
	save_settings()

func _update_touch_mode_label() -> void:
	if has_node("%TouchModeToggleBtn"):
		%TouchModeToggleBtn.text = "RELATIVE" if relative_touch_mode else "DIRECT"
		%TouchModeToggleBtn.add_theme_color_override("font_color", Color(0, 0.94, 1) if relative_touch_mode else Color(1.0, 0.72, 0.25))

func _update_vfx_label() -> void:
	if has_node("%VfxToggleBtn"):
		%VfxToggleBtn.text = "HIGH" if vfx_quality_high else "LITE"
		%VfxToggleBtn.add_theme_color_override("font_color", Color(0, 0.94, 1) if vfx_quality_high else Color(1.0, 0.72, 0.25))

func apply_vfx_quality() -> void:
	_update_vfx_label()
	if vfx_manager and vfx_manager.has_method("set_vfx_quality"):
		vfx_manager.set_vfx_quality(vfx_quality_high)
	if starfield and starfield.has_method("set_vfx_quality"):
		starfield.set_vfx_quality(vfx_quality_high)
	var hero := get_node_or_null("%MenuHeroStage")
	if hero and hero.has_method("set_vfx_quality"):
		hero.set_vfx_quality(vfx_quality_high)
	UIFXScript.set_holo_quality(vfx_quality_high)
	sync_environment_vfx()

func sync_environment_vfx() -> void:
	var boosting_now := current_state == GameState.STATE_PLAYING and bool(player and player.is_boosting)
	_last_boost_vfx = boosting_now
	if starfield and starfield.has_method("set_sector_theme"):
		var theme_level := current_level if (current_state == GameState.STATE_PLAYING or current_state == GameState.STATE_PAUSED) else max_unlocked_level
		starfield.set_sector_theme(theme_level, is_boss_active, boosting_now)
	if vfx_manager and vfx_manager.has_method("set_boost_visual"):
		vfx_manager.set_boost_visual(boosting_now)

func trigger_haptic(duration_ms: int = 50) -> void:
	if not haptics_enabled:
		return
	if Input.has_method("vibrate_handheld"):
		Input.vibrate_handheld(duration_ms)

func equip_ship(idx: int) -> void:
	equipped_ship_index = idx
	_update_menu_status_badge()
	save_settings()

func cycle_laser_style(direction: int) -> void:
	if not SoundManager:
		return
	var current_idx = LASER_STYLES.find(SoundManager.laser_style)
	if current_idx == -1:
		current_idx = 0
	var next_idx = (current_idx + direction + LASER_STYLES.size()) % LASER_STYLES.size()
	SoundManager.laser_style = LASER_STYLES[next_idx]
	_update_sound_label()
	SoundManager.play("laser")
	save_settings()

func _update_sound_label() -> void:
	if not SoundManager or not %SoundValueLabel:
		return
	%SoundValueLabel.text = LASER_STYLE_NAMES.get(SoundManager.laser_style, "SINE CHIRP (DEFAULT)")

func reset_high_scores() -> void:
	high_scores = [
		{"name": "COMMANDER", "score": 1000},
		{"name": "VECTORS", "score": 600},
		{"name": "NEON", "score": 400},
		{"name": "ORION", "score": 200},
		{"name": "SOLAR", "score": 50}
	]
	save_high_scores()
	show_popup("Scores Resetted!")

func update_menu_high_score() -> void:
	if high_scores.size() > 0 and %MenuHighScoreLabel:
		%MenuHighScoreLabel.text = "HIGH SCORE: " + str(int(high_scores[0]["score"]))

func _update_menu_status_badge() -> void:
	var ship_name := "NEON FALCON"
	var pattern := "SINGLE"
	var ship_design: Dictionary = {}
	if ship_hangar and ship_hangar.has_method("get_ship_by_index"):
		ship_design = ship_hangar.get_ship_by_index(equipped_ship_index)
		ship_name = String(ship_design.get("name", ship_name))
		pattern = String(ship_design.get("laser_pattern", "single")).to_upper()

	var clamped_sec := clampi(max_unlocked_level, 1, 50)
	var status_lbl := get_node_or_null("%MenuStatusLabel") as Label
	if status_lbl:
		status_lbl.text = "SECTOR %d / 50" % clamped_sec

	var ship_badge := get_node_or_null("%MenuShipBadgeLabel") as Label
	if ship_badge:
		ship_badge.text = "%s  •  %s LASER" % [ship_name, pattern]

	var play_sub := get_node_or_null("%PlaySubLabel") as Label
	if play_sub:
		play_sub.text = "SECTOR %d / 50  •  STORY MODE" % clamped_sec

	var hero := get_node_or_null("%MenuHeroStage")
	if hero and hero.has_method("set_ship_design") and not ship_design.is_empty():
		hero.set_ship_design(ship_design)

func check_high_score_eligibility() -> bool:
	if score <= 0:
		return false
	if high_scores.size() < 5:
		return true
	var lowest_score = high_scores[-1]["score"]
	return score > lowest_score

func submit_high_score() -> void:
	var name_text = %NameInput.text.strip_edges().to_upper()
	if name_text == "":
		name_text = "PILOT"

	high_scores.append({"name": name_text, "score": score})
	high_scores.sort_custom(func(a, b): return a["score"] > b["score"])
	if high_scores.size() > 5:
		high_scores.resize(5)

	save_high_scores()
	set_state(GameState.STATE_LEADERBOARD_PANEL)

func render_leaderboard_list() -> void:
	if not %ScoresList:
		return

	for child in %ScoresList.get_children():
		child.queue_free()

	var rank_colors := [
		Color(1.0, 0.82, 0.15, 1.0),
		Color(0.82, 0.90, 0.98, 1.0),
		Color(0.95, 0.56, 0.22, 1.0),
	]

	for i in range(high_scores.size()):
		var entry = high_scores[i]
		var accent: Color = rank_colors[i] if i < rank_colors.size() else Color(0.0, 0.94, 1.0, 0.85)

		var row_card := PanelContainer.new()
		var rs := StyleBoxFlat.new()
		rs.bg_color = Color(0.025, 0.035, 0.075, 0.80)
		rs.border_width_left = 3
		rs.border_width_top = 1
		rs.border_width_right = 1
		rs.border_width_bottom = 1
		rs.border_color = Color(accent.r, accent.g, accent.b, 0.72)
		rs.set_corner_radius_all(8)
		rs.content_margin_left = 14
		rs.content_margin_right = 14
		rs.content_margin_top = 8
		rs.content_margin_bottom = 8
		row_card.add_theme_stylebox_override("panel", rs)

		var hbox := HBoxContainer.new()
		hbox.add_theme_constant_override("separation", 12)
		row_card.add_child(hbox)

		var rank_lbl := Label.new()
		rank_lbl.text = "#%d" % (i + 1)
		rank_lbl.custom_minimum_size = Vector2(40, 0)
		rank_lbl.add_theme_font_size_override("font_size", 20)
		rank_lbl.add_theme_color_override("font_color", accent)
		hbox.add_child(rank_lbl)

		var pilot_lbl := Label.new()
		pilot_lbl.text = String(entry["name"])
		pilot_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		pilot_lbl.add_theme_font_size_override("font_size", 19)
		pilot_lbl.add_theme_color_override("font_color", Color(0.92, 0.96, 1.0, 0.95))
		hbox.add_child(pilot_lbl)

		var pts_lbl := Label.new()
		pts_lbl.text = str(int(entry["score"]))
		pts_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		pts_lbl.add_theme_font_size_override("font_size", 20)
		pts_lbl.add_theme_color_override("font_color", accent)
		hbox.add_child(pts_lbl)

		%ScoresList.add_child(row_card)

func _describe_wave_intel(lvl: int) -> String:
	match lvl:
		1:
			return "Clear falling hazards and calibrate steering in the outer sector."
		2:
			return "Ultra-fast meteors detected. Double-tap anywhere to toggle Boost Overdrive."
		3:
			return "Shooting Stars active: watch their white charge flash before they dive toward your lane."
		4:
			return "Interceptor Fighters active: zig-zagging hostiles firing downward plasma bolts."
		6:
			return "Hunter Drones active: they track your horizontal lane with green suppressive fire."
		7:
			return "Stealth Bombers active: translucent hulls decloak cleanly before releasing 3-way spreads."
		8:
			return "Gravity Mines active: destroying them detonates an 8-way shrapnel burst."
	if lvl >= 45:
		return "Singularity Apex: Rift Reapers, Plasma Weavers, Aegis Sentinels & Lancers strike in 4-ship squadrons."
	elif lvl >= 40:
		return "Sector V Rift: Crimson Rift Reapers phase-blink across lanes with aimed snap fans & Plasma Weavers."
	elif lvl >= 35:
		return "Hyperion Core: Plasma Weavers fire alternating + / X volleys alongside Aegis Sentinels & Lancers."
	elif lvl >= 30:
		return "Sector IV Siege: Aegis Sentinels cycle deflecting cyan shields between gold bursts & phalanx formations."
	elif lvl >= 28:
		return "Orbital Lancers lock slim sniper rails down lanes; watch their beam telegraphs."
	elif lvl >= 25:
		return "Gravity Mines & Stealth Raiders patrol deep Sector III lanes with Elite escorts."
	elif lvl >= 20:
		return "Armored Elites (+2 HP golden halo) lead tactical V-squadrons and Interceptor waves."
	elif lvl >= 15:
		return "Escalating Heavy, Kamikaze & Interceptor squadrons launch in coordinated waves."
	return "Destroy escalating sector patrols across incoming lanes."

func _sector_wave_tag(lvl: int) -> String:
	if lvl >= 45:
		return "Rift Reapers, Plasma Weavers & Sentinels"
	elif lvl >= 40:
		return "Rift Reapers & Plasma Weavers"
	elif lvl >= 35:
		return "Plasma Weavers, Aegis Sentinels & Lancers"
	elif lvl >= 30:
		return "Aegis Sentinels, Lancers & Hunters"
	elif lvl >= 28:
		return "Orbital Lancers & Stealth"
	elif lvl >= 25:
		return "Gravity Mines & Stealth"
	elif lvl >= 20:
		return "Elite Fighters & Minefields"
	elif lvl >= 15:
		return "Fighters & Kamikazes"
	return "hostiles"

func update_mission_intel() -> void:
	if not %MissionLevelLabel:
		return

	var target_stage := clampi(max_unlocked_level if current_state != GameState.STATE_PLAYING else current_level, 1, 50)
	%MissionLevelLabel.text = "STAGE " + str(target_stage)

	if does_level_have_boss(target_stage):
		var info := get_boss_info_for_level(target_stage)
		var b_count := get_boss_count(target_stage)
		var goal_kills := get_level_goal_kills(target_stage)
		var hspec_b: Dictionary = StageHazardScript.get_hazard_spec(target_stage)
		var h_brief_b: String = String(hspec_b.get("brief", ""))
		if target_stage >= 50:
			%MissionProgressLabel.text = "%d KILLS -> TRINITY EMPEROR + 3-PART OMEGA CORE" % goal_kills
			%MissionDescLabel.text = "Final Showdown: Shatter the 3 Triad Armada shells so ALL 3 Subset Cores transform into TRINITY HYPERION EMPEROR, then defeat the 3-Part OMEGA CORE! %s" % h_brief_b
		elif b_count == 2:
			var fusion_name := get_twin_fusion_boss_name(target_stage)
			%MissionProgressLabel.text = "WAVE %d KILLS -> TWIN FUSION: %s" % [goal_kills, fusion_name]
			%MissionDescLabel.text = "Twin Core Fusion (%s): Break both shells -> custom combining assault forms %s! %s" % [String(info.desc), fusion_name, h_brief_b]
		else:
			var two_part_txt := " [2-PART CORE]" if does_level_have_two_part_boss(target_stage) else ""
			%MissionProgressLabel.text = "WAVE %d KILLS -> BOSS%s: %s" % [goal_kills, two_part_txt, String(info.desc).to_upper()]
			var base_desc := ""
			match int(info.profile):
				1:
					base_desc = "Boss Encounter: Vanguard Bastion armed with orbital shields & stage signature cannons."
				2:
					base_desc = "Boss Encounter: Goliath Siege Dreadnought with angled beams & armored salvos."
				3:
					base_desc = "Boss Encounter: Carrier Leviathan deploying escorts, mines & cluster warheads."
				4:
					base_desc = "Boss Encounter: Hyperion Dreadnought executing sweeping beams & helix streams."
			if does_level_have_two_part_boss(target_stage):
				base_desc += " Destroy outer armor to eject its evolved Inner Core!"
			if not h_brief_b.is_empty():
				base_desc += " " + h_brief_b
			%MissionDescLabel.text = base_desc
	else:
		var goal := get_level_goal_kills(target_stage)
		%MissionProgressLabel.text = "OBJECTIVE: DESTROY %d THREATS" % goal
		var w_intel := _describe_wave_intel(target_stage)
		var hspec_w: Dictionary = StageHazardScript.get_hazard_spec(target_stage)
		var h_brief_w: String = String(hspec_w.get("brief", ""))
		if not h_brief_w.is_empty():
			w_intel += "\n" + h_brief_w
		%MissionDescLabel.text = w_intel

func _input(event: InputEvent) -> void:
	if event.device == InputEvent.DEVICE_ID_EMULATION:
		return
	# Screen navigation buttons handle VictoryScreen and GameOverScreen explicitly without accidental combat tap dismissal.
	pass

func render_level_map() -> void:
	var map_content = %MapContent
	if not map_content:
		return

	if map_ship_tween and map_ship_tween.is_valid():
		map_ship_tween.kill()
	if _map_ring_tween and _map_ring_tween.is_valid():
		_map_ring_tween.kill()
	map_ship_tween = null
	_map_ring_tween = null
	map_player_ship = null
	_map_selected_ring = null

	var scroll_container = get_node_or_null("%MapScroll") as ScrollContainer
	if scroll_container:
		scroll_container.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll_container.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO

	for child in map_content.get_children():
		child.queue_free()

	var num_levels := 50
	var points := PackedVector2Array()
	var map_w := 650.0
	var center_x := map_w * 0.5
	var spacing_y := 112.0
	var end_y := 120.0
	var start_y := end_y + float(num_levels - 1) * spacing_y
	var total_h := start_y + 150.0

	map_content.custom_minimum_size = Vector2(map_w, total_h)

	# Keep all map layers at z_index = 0 and sort strictly by tree order so MapScroll clips cleanly
	# and paths render ABOVE MapFrame / Overlay instead of getting buried behind them.
	var bg_layer := Control.new()
	bg_layer.name = "MapBgLayer"
	bg_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bg_layer.size = Vector2(map_w, total_h)
	map_content.add_child(bg_layer)

	var paths_layer := Control.new()
	paths_layer.name = "PathsLayer"
	paths_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	paths_layer.size = Vector2(map_w, total_h)
	map_content.add_child(paths_layer)

	var banners_layer := Control.new()
	banners_layer.name = "BannersLayer"
	banners_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banners_layer.size = Vector2(map_w, total_h)
	map_content.add_child(banners_layer)

	var nodes_layer := Control.new()
	nodes_layer.name = "NodesLayer"
	nodes_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	nodes_layer.size = Vector2(map_w, total_h)
	map_content.add_child(nodes_layer)

	var overlay_layer := Control.new()
	overlay_layer.name = "OverlayLayer"
	overlay_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay_layer.size = Vector2(map_w, total_h)
	map_content.add_child(overlay_layer)

	for gx in range(40, int(map_w), 85):
		var line := Line2D.new()
		line.points = PackedVector2Array([Vector2(gx, 0), Vector2(gx, total_h)])
		line.width = 1.0
		line.default_color = Color(0.0, 0.94, 1.0, 0.075)
		bg_layer.add_child(line)

	for gy in range(0, int(total_h), 112):
		var line := Line2D.new()
		line.points = PackedVector2Array([Vector2(0, gy), Vector2(map_w, gy)])
		line.width = 1.0
		line.default_color = Color(0.0, 0.94, 1.0, 0.065)
		bg_layer.add_child(line)

	for i in range(num_levels):
		var x := center_x + sin(float(i) * 1.25) * 145.0
		var y := start_y - float(i) * spacing_y
		points.append(Vector2(x, y))
	_map_scroll_points = points

	var sectors := [
		{"name": "SECTOR I  •  VANGUARD BORDER", "color": Color(0.0, 0.94, 1.0, 1.0), "start_idx": 0, "end_idx": 9},
		{"name": "SECTOR II  •  GOLIATH OUTPOST", "color": Color(0.1, 1.0, 0.58, 1.0), "start_idx": 10, "end_idx": 19},
		{"name": "SECTOR III  •  CARRIER NEBULA", "color": Color(0.78, 0.25, 1.0, 1.0), "start_idx": 20, "end_idx": 29},
		{"name": "SECTOR IV  •  HYPERION REACH", "color": Color(1.0, 0.65, 0.12, 1.0), "start_idx": 30, "end_idx": 39},
		{"name": "SECTOR V  •  OMEGA SINGULARITY", "color": Color(1.0, 0.2, 0.38, 1.0), "start_idx": 40, "end_idx": 49}
	]

	# Constellation curved path edges connecting every sector node 1 -> 50
	for i in range(num_levels - 1):
		var src_lvl := i + 1
		var dst_lvl := i + 2
		var sec_src: Dictionary = sectors[mini(i / 10, sectors.size() - 1)]
		var sec_dst: Dictionary = sectors[mini((i + 1) / 10, sectors.size() - 1)]
		var src_col: Color = sec_src.color
		var dst_col: Color = sec_dst.color
		var route_col := src_col.lerp(dst_col, 0.5)
		var curve_pts := _build_map_route_curve(points[i], points[i + 1], spacing_y, 16)

		if dst_lvl <= max_unlocked_level:
			# Conquered / Unlocked Neon Laser Hyperlane
			var glow_line := Line2D.new()
			glow_line.points = curve_pts
			glow_line.width = 16.0
			glow_line.begin_cap_mode = Line2D.LINE_CAP_ROUND
			glow_line.end_cap_mode = Line2D.LINE_CAP_ROUND
			glow_line.joint_mode = Line2D.LINE_JOINT_ROUND
			glow_line.default_color = Color(route_col.r, route_col.g, route_col.b, 0.26)
			paths_layer.add_child(glow_line)

			var core_line := Line2D.new()
			core_line.points = curve_pts
			core_line.width = 5.5
			core_line.begin_cap_mode = Line2D.LINE_CAP_ROUND
			core_line.end_cap_mode = Line2D.LINE_CAP_ROUND
			core_line.joint_mode = Line2D.LINE_JOINT_ROUND
			core_line.default_color = Color(route_col.r, route_col.g, route_col.b, 0.94)
			paths_layer.add_child(core_line)

			var fil_line := Line2D.new()
			fil_line.points = curve_pts
			fil_line.width = 2.0
			fil_line.begin_cap_mode = Line2D.LINE_CAP_ROUND
			fil_line.end_cap_mode = Line2D.LINE_CAP_ROUND
			fil_line.joint_mode = Line2D.LINE_JOINT_ROUND
			fil_line.default_color = Color(lerpf(route_col.r, 1.0, 0.72), lerpf(route_col.g, 1.0, 0.72), lerpf(route_col.b, 1.0, 0.72), 0.90)
			paths_layer.add_child(fil_line)

			_add_map_chevron(paths_layer, curve_pts, Color(lerpf(route_col.r, 1.0, 0.65), lerpf(route_col.g, 1.0, 0.65), lerpf(route_col.b, 1.0, 0.65), 0.95), 2.8)
		elif src_lvl == max_unlocked_level:
			# Active Frontier Target Route (glowing amber breach trail toward next locked stage)
			var breach_col := Color(1.0, 0.74, 0.16, 1.0)
			var guide := Line2D.new()
			guide.points = curve_pts
			guide.width = 9.0
			guide.begin_cap_mode = Line2D.LINE_CAP_ROUND
			guide.end_cap_mode = Line2D.LINE_CAP_ROUND
			guide.joint_mode = Line2D.LINE_JOINT_ROUND
			guide.default_color = Color(breach_col.r, breach_col.g, breach_col.b, 0.22)
			paths_layer.add_child(guide)

			for dash_range in [[2, 4], [5, 7], [9, 11], [12, 14]]:
				var dash := Line2D.new()
				var d_pts := PackedVector2Array()
				for k in range(dash_range[0], dash_range[1] + 1):
					d_pts.append(curve_pts[k])
				dash.points = d_pts
				dash.width = 4.2
				dash.begin_cap_mode = Line2D.LINE_CAP_ROUND
				dash.end_cap_mode = Line2D.LINE_CAP_ROUND
				dash.default_color = Color(1.0, 0.85, 0.30, 0.95)
				paths_layer.add_child(dash)

			_add_map_chevron(paths_layer, curve_pts, Color(1.0, 0.92, 0.48, 0.98), 2.8)
		else:
			# Future Uncharted Route (subtle rail + clear tactical sensor dashes up to Stage 50)
			var rail := Line2D.new()
			rail.points = curve_pts
			rail.width = 2.0
			rail.begin_cap_mode = Line2D.LINE_CAP_ROUND
			rail.end_cap_mode = Line2D.LINE_CAP_ROUND
			rail.joint_mode = Line2D.LINE_JOINT_ROUND
			rail.default_color = Color(route_col.r, route_col.g, route_col.b, 0.24)
			paths_layer.add_child(rail)

			for dash_range in [[2, 4], [5, 7], [9, 11], [12, 14]]:
				var dash := Line2D.new()
				var d_pts := PackedVector2Array()
				for k in range(dash_range[0], dash_range[1] + 1):
					d_pts.append(curve_pts[k])
				dash.points = d_pts
				dash.width = 3.2
				dash.begin_cap_mode = Line2D.LINE_CAP_ROUND
				dash.end_cap_mode = Line2D.LINE_CAP_ROUND
				dash.default_color = Color(route_col.r, route_col.g, route_col.b, 0.62)
				paths_layer.add_child(dash)

			_add_map_chevron(paths_layer, curve_pts, Color(route_col.r, route_col.g, route_col.b, 0.72), 2.2)

	for s_idx in range(sectors.size()):
		var sec = sectors[s_idx]
		var start_pos: Vector2 = points[sec.start_idx]
		var dock_right := false
		var banner_y := start_pos.y + 42.0

		if s_idx > 0:
			var boundary_y := start_pos.y + (spacing_y * 0.5)
			banner_y = boundary_y - 14.0
			var bridge_mid_x := (points[sec.start_idx - 1].x + start_pos.x) * 0.5
			dock_right = bridge_mid_x < center_x
			var boundary_line := Line2D.new()
			boundary_line.points = PackedVector2Array([Vector2(18, boundary_y), Vector2(map_w - 18, boundary_y)])
			boundary_line.width = 1.5
			boundary_line.default_color = Color(sec.color.r, sec.color.g, sec.color.b, 0.34)
			bg_layer.add_child(boundary_line)

		var banner := PanelContainer.new()
		banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
		banner.custom_minimum_size = Vector2(236.0, 0.0)
		banner.position = Vector2(map_w - 254.0 if dock_right else 18.0, banner_y)
		var b_style := StyleBoxFlat.new()
		b_style.bg_color = Color(0.015, 0.025, 0.06, 0.92)
		if dock_right:
			b_style.border_width_right = 3
		else:
			b_style.border_width_left = 3
		b_style.border_color = Color(sec.color.r, sec.color.g, sec.color.b, 0.90)
		b_style.set_corner_radius_all(6)
		b_style.content_margin_left = 10
		b_style.content_margin_right = 10
		b_style.content_margin_top = 4
		b_style.content_margin_bottom = 4
		banner.add_theme_stylebox_override("panel", b_style)

		var title_label := Label.new()
		title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		title_label.text = sec.name
		title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if dock_right else HORIZONTAL_ALIGNMENT_LEFT
		title_label.add_theme_font_size_override("font_size", 12)
		title_label.add_theme_color_override("font_color", sec.color)
		banner.add_child(title_label)
		banners_layer.add_child(banner)

	var style_unlocked_base := StyleBoxFlat.new()
	style_unlocked_base.bg_color = Color(0.015, 0.06, 0.11, 0.95)
	style_unlocked_base.border_width_left = 2
	style_unlocked_base.border_width_top = 2
	style_unlocked_base.border_width_right = 2
	style_unlocked_base.border_width_bottom = 2

	var style_locked := StyleBoxFlat.new()
	style_locked.bg_color = Color(0.018, 0.022, 0.045, 0.65)
	style_locked.border_width_left = 1
	style_locked.border_width_top = 1
	style_locked.border_width_right = 1
	style_locked.border_width_bottom = 1
	style_locked.border_color = Color(0.18, 0.24, 0.34, 0.45)

	var style_current := StyleBoxFlat.new()
	style_current.bg_color = Color(0.12, 0.03, 0.10, 0.96)
	style_current.border_width_left = 3
	style_current.border_width_top = 3
	style_current.border_width_right = 3
	style_current.border_width_bottom = 3

	for i in range(num_levels):
		var level_num := i + 1
		var boss_count := get_boss_count(level_num)
		var is_boss := boss_count > 0

		var sector = sectors[0]
		for sec in sectors:
			if level_num - 1 >= sec.start_idx and level_num - 1 <= sec.end_idx:
				sector = sec
				break

		var btn_size := 50.0
		if level_num == 50:
			btn_size = 76.0
		elif boss_count == 2:
			btn_size = 64.0
		elif boss_count == 1:
			btn_size = 56.0

		var btn := Button.new()
		btn.name = "StageBtn_%d" % level_num
		btn.custom_minimum_size = Vector2(btn_size, btn_size)
		btn.size = Vector2(btn_size, btn_size)
		btn.position = points[i] - (Vector2(btn_size, btn_size) / 2.0)

		var is_unlocked := (level_num <= max_unlocked_level)
		var is_highest := (level_num == clampi(max_unlocked_level, 1, num_levels))

		var tier_col: Color = sector.color
		if level_num == 50:
			tier_col = Color(1.0, 0.16, 0.30, 1.0)
		elif boss_count == 2:
			tier_col = Color(1.0, 0.48, 0.08, 1.0)
		elif boss_count == 1:
			tier_col = Color(1.0, 0.82, 0.15, 1.0)

		btn.text = str(level_num)
		btn.add_theme_font_size_override("font_size", 24 if level_num == 50 else (19 if is_boss else 16))

		if is_unlocked:
			btn.add_theme_color_override("font_color", Color(0.95, 0.99, 1.0) if not is_boss else Color(1.0, 0.94, 0.78))
			if is_highest:
				# Pulsing frontier outer ring
				var halo := Line2D.new()
				halo.closed = true
				halo.width = 2.0
				halo.default_color = Color(tier_col.r, tier_col.g, tier_col.b, 0.65)
				halo.position = points[i]
				var h_pts := PackedVector2Array()
				for k in 24:
					var a := TAU * float(k) / 24.0
					h_pts.append(Vector2(cos(a), sin(a)) * (btn_size * 0.5 + 8.0))
				halo.points = h_pts
				overlay_layer.add_child(halo)
				var h_tw := halo.create_tween().set_loops()
				h_tw.tween_property(halo, "scale", Vector2(1.16, 1.16), 0.75).set_trans(Tween.TRANS_SINE)
				h_tw.tween_property(halo, "scale", Vector2(0.98, 0.98), 0.75).set_trans(Tween.TRANS_SINE)

				var s_curr := style_current.duplicate()
				s_curr.set_corner_radius_all(int(btn_size * 0.5))
				s_curr.border_color = tier_col
				s_curr.shadow_color = Color(tier_col.r, tier_col.g, tier_col.b, 0.6)
				s_curr.shadow_size = 14
				btn.add_theme_stylebox_override("normal", s_curr)
				btn.add_theme_stylebox_override("hover", s_curr)
				btn.add_theme_stylebox_override("pressed", s_curr)
				btn.add_theme_stylebox_override("focus", s_curr)
			else:
				var s := style_unlocked_base.duplicate()
				s.set_corner_radius_all(int(btn_size * 0.5))
				s.border_color = tier_col
				s.shadow_color = Color(tier_col.r, tier_col.g, tier_col.b, 0.32)
				s.shadow_size = 8
				if is_boss:
					s.border_width_left = 3
					s.border_width_top = 3
					s.border_width_right = 3
					s.border_width_bottom = 3
				btn.add_theme_stylebox_override("normal", s)
				btn.add_theme_stylebox_override("hover", s)
				btn.add_theme_stylebox_override("pressed", s)
				btn.add_theme_stylebox_override("focus", s)

			var target_ship_pos := Vector2(points[i].x, points[i].y - (btn_size / 2.0) - 22.0)
			btn.pressed.connect(func():
				SoundManager.play("pickup_shield")
				trigger_haptic(30)
				select_level_on_map(level_num, target_ship_pos)
			)
		else:
			btn.add_theme_color_override("font_disabled_color", Color(tier_col.r, tier_col.g, tier_col.b, 0.35))
			var s_lock := style_locked.duplicate()
			s_lock.set_corner_radius_all(int(btn_size * 0.5))
			s_lock.border_color = Color(tier_col.r, tier_col.g, tier_col.b, 0.28)
			if is_boss:
				s_lock.border_width_left = 2
				s_lock.border_width_top = 2
				s_lock.border_width_right = 2
				s_lock.border_width_bottom = 2
			btn.add_theme_stylebox_override("disabled", s_lock)
			btn.disabled = true

		nodes_layer.add_child(btn)

	UIFXScript.wire_buttons_recursive(nodes_layer, true)

	_map_selected_ring = Line2D.new()
	_map_selected_ring.closed = true
	_map_selected_ring.width = 2.5
	_map_selected_ring.default_color = Color(0.82, 0.99, 1.0, 0.92)
	var sel_pts := PackedVector2Array()
	for k in 28:
		var ang := TAU * float(k) / 28.0
		sel_pts.append(Vector2(cos(ang), sin(ang)) * 38.0)
	_map_selected_ring.points = sel_pts
	overlay_layer.add_child(_map_selected_ring)

	map_player_ship = _create_map_selector_marker()
	overlay_layer.add_child(map_player_ship)

	var init_level := clampi(max_unlocked_level, 1, num_levels)
	var init_idx := init_level - 1
	var init_btn_size := 76.0 if init_level == 50 else (64.0 if get_boss_count(init_level) == 2 else (56.0 if get_boss_count(init_level) == 1 else 50.0))
	var init_pos := Vector2(points[init_idx].x, points[init_idx].y - (init_btn_size / 2.0) - 22.0)
	map_player_ship.position = init_pos
	_map_selected_ring.position = points[init_idx]
	select_level_on_map(init_level, init_pos)
	_jump_to_map_frontier()

func _build_map_route_curve(p0: Vector2, p1: Vector2, spacing_y: float, segments: int = 16) -> PackedVector2Array:
	var c1 := p0 + Vector2(0.0, -spacing_y * 0.48)
	var c2 := p1 + Vector2(0.0, spacing_y * 0.48)
	var pts := PackedVector2Array()
	for s in range(segments + 1):
		var t := float(s) / float(segments)
		pts.append(p0.bezier_interpolate(c1, c2, p1, t))
	return pts

func _add_map_chevron(parent: Node, curve_pts: PackedVector2Array, col: Color, w: float = 2.4) -> void:
	if curve_pts.size() < 5:
		return
	var mid := curve_pts.size() / 2
	var mid_pt := curve_pts[mid]
	var dir := (curve_pts[mini(mid + 1, curve_pts.size() - 1)] - curve_pts[maxi(mid - 1, 0)]).normalized()
	if dir.length_squared() < 0.001:
		dir = Vector2.UP
	var perp := Vector2(-dir.y, dir.x)
	var chev := Line2D.new()
	chev.points = PackedVector2Array([
		mid_pt - dir * 5.5 + perp * 6.5,
		mid_pt + dir * 4.5,
		mid_pt - dir * 5.5 - perp * 6.5,
	])
	chev.width = w
	chev.begin_cap_mode = Line2D.LINE_CAP_ROUND
	chev.end_cap_mode = Line2D.LINE_CAP_ROUND
	chev.joint_mode = Line2D.LINE_JOINT_ROUND
	chev.default_color = col
	parent.add_child(chev)

func _jump_to_map_frontier() -> void:
	var scroll_container = get_node_or_null("%MapScroll") as ScrollContainer
	if not scroll_container or _map_scroll_points.is_empty():
		return
	var init_idx := clampi(max_unlocked_level - 1, 0, _map_scroll_points.size() - 1)
	var target_y := maxi(0, int(_map_scroll_points[init_idx].y - 280.0))
	scroll_container.set_deferred("scroll_vertical", target_y)

func _create_map_selector_marker() -> Node2D:
	var root_node = Node2D.new()
	root_node.name = "MapSelectorMarker"

	var visual_container = Node2D.new()
	visual_container.name = "VisualContainer"
	root_node.add_child(visual_container)

	var accent_color = Color(0.0, 1.0, 0.85, 1.0)
	if equipped_ship_index > 0 and ship_hangar and ship_hangar.has_method("get_ship_by_index"):
		var ship_data = ship_hangar.get_ship_by_index(equipped_ship_index)
		accent_color = ship_data.get("accent", accent_color)

	# 1. Glowing outer bloom
	var glow = Line2D.new()
	glow.points = PackedVector2Array([
		Vector2(0, -18), Vector2(-13, 8), Vector2(-6, 5),
		Vector2(0, 7), Vector2(6, 5), Vector2(13, 8), Vector2(0, -18)
	])
	glow.width = 6.0
	glow.default_color = Color(accent_color.r, accent_color.g, accent_color.b, 0.3)
	visual_container.add_child(glow)

	# 2. Crisp outer neon outline
	var outline = Line2D.new()
	outline.points = PackedVector2Array([
		Vector2(0, -18), Vector2(-13, 8), Vector2(-6, 5),
		Vector2(0, 7), Vector2(6, 5), Vector2(13, 8), Vector2(0, -18)
	])
	outline.width = 2.0
	outline.default_color = accent_color
	visual_container.add_child(outline)

	# 3. Main ship fuselage polygon
	var fuselage = Polygon2D.new()
	fuselage.polygon = PackedVector2Array([
		Vector2(0, -18), Vector2(-13, 8), Vector2(-6, 5),
		Vector2(0, 7), Vector2(6, 5), Vector2(13, 8)
	])
	fuselage.color = Color(0.02, 0.16, 0.22, 0.95)
	visual_container.add_child(fuselage)

	# 4. Cockpit neon canopy
	var cockpit = Polygon2D.new()
	cockpit.polygon = PackedVector2Array([
		Vector2(0, -12), Vector2(-3, -3), Vector2(0, 0), Vector2(3, -3)
	])
	cockpit.color = Color(lerp(accent_color.r, 1.0, 0.6), lerp(accent_color.g, 1.0, 0.6), lerp(accent_color.b, 1.0, 0.6), 0.95)
	visual_container.add_child(cockpit)

	# 5. Mini Booster Flame
	var flame = Line2D.new()
	flame.points = PackedVector2Array([
		Vector2(0, 7), Vector2(0, 15)
	])
	flame.width = 3.0
	flame.default_color = Color(1.0, 0.55, 0.1, 0.9)
	visual_container.add_child(flame)

	var flame_core = Line2D.new()
	flame_core.points = PackedVector2Array([
		Vector2(0, 7), Vector2(0, 12)
	])
	flame_core.width = 1.5
	flame_core.default_color = Color(1.0, 0.95, 0.5, 0.95)
	visual_container.add_child(flame_core)

	# 6. Local hover bobbing tween (ONLY modulates visual_container local Y position)
	var bob_tw = visual_container.create_tween().set_loops()
	bob_tw.tween_property(visual_container, "position:y", -5.0, 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	bob_tw.tween_property(visual_container, "position:y", 0.0, 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)

	var flame_tw = flame.create_tween().set_loops()
	flame_tw.tween_property(flame, "scale:y", 1.35, 0.18).set_trans(Tween.TRANS_SINE)
	flame_tw.tween_property(flame, "scale:y", 0.85, 0.18).set_trans(Tween.TRANS_SINE)

	return root_node

func select_level_on_map(level_num: int, target_pos: Vector2) -> void:
	update_map_briefing(level_num)
	if _map_selected_ring and is_instance_valid(_map_selected_ring) and level_num >= 1 and level_num <= _map_scroll_points.size():
		if _map_ring_tween and _map_ring_tween.is_valid():
			_map_ring_tween.kill()
		var node_center := _map_scroll_points[level_num - 1]
		var target_scale := 1.15 if level_num == 50 else (0.98 if get_boss_count(level_num) == 2 else (0.88 if get_boss_count(level_num) == 1 else 0.78))
		_map_ring_tween = create_tween().set_parallel(true)
		_map_ring_tween.tween_property(_map_selected_ring, "position", node_center, 0.24).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_map_ring_tween.tween_property(_map_selected_ring, "scale", Vector2(target_scale, target_scale), 0.24).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if map_player_ship and is_instance_valid(map_player_ship):
		if map_ship_tween and map_ship_tween.is_valid():
			map_ship_tween.kill()
		map_ship_tween = create_tween()
		map_ship_tween.tween_property(map_player_ship, "position", target_pos, 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

func update_map_briefing(level_num: int) -> void:
	selected_map_level = level_num
	var boss_count := get_boss_count(level_num)
	var is_boss := boss_count > 0
	var sector_color := Color(0.0, 0.94, 1.0)
	if level_num > 40: sector_color = Color(1.0, 0.2, 0.38)
	elif level_num > 30: sector_color = Color(1.0, 0.65, 0.12)
	elif level_num > 20: sector_color = Color(0.78, 0.25, 1.0)
	elif level_num > 10: sector_color = Color(0.1, 1.0, 0.58)

	var title_lbl := get_node_or_null("%MapBriefingStage") as Label
	var goal_lbl := get_node_or_null("%MapBriefingGoal") as Label
	var desc_lbl := get_node_or_null("%MapBriefingDesc") as Label
	var launch_btn := get_node_or_null("%MapLaunchBtn") as Button
	var kills_needed := get_level_goal_kills(level_num)

	if title_lbl:
		var is_two := does_level_have_two_part_boss(level_num)
		var tag := "FINAL OMEGA (3-PART)" if level_num >= 50 else ("TWIN FUSION" if boss_count == 2 else ("2-PART BOSS" if is_two else ("BOSS STAGE" if is_boss else "COMBAT WAVE")))
		title_lbl.text = "STAGE %d  •  %s" % [level_num, tag]
		title_lbl.add_theme_color_override("font_color", Color(1.0, 0.32, 0.58) if is_boss else sector_color)

	if goal_lbl:
		if is_boss:
			var info := get_boss_info_for_level(level_num)
			goal_lbl.text = "%d KILLS -> %s" % [kills_needed, String(info.desc).to_upper()]
		else:
			goal_lbl.text = "OBJECTIVE: DESTROY %d THREATS" % kills_needed

	if desc_lbl:
		var desc := "Clear hostiles and defend the star lane."
		if level_num >= 50:
			desc = "Phase 1 Triad Armada (All 3 Subset Cores -> TRINITY HYPERION EMPEROR) -> 3-Part OMEGA CORE."
		elif boss_count == 2:
			var profs: Array[int] = _get_boss_profiles_for_level(level_num)
			var pair_str := "%s + %s" % [_boss_profile_name(profs[0]), _boss_profile_name(profs[1])] if profs.size() >= 2 else "Twin Bosses"
			var f_name := get_twin_fusion_boss_name(level_num)
			desc = "Clear %d %s, shatter %s shells -> both Inner Cores fuse into %s!" % [kills_needed, _sector_wave_tag(level_num), pair_str, f_name]
		elif is_boss:
			var binfo := get_boss_info_for_level(level_num)
			if does_level_have_two_part_boss(level_num):
				desc = "Break %d %s, shatter %s armor, then defeat its evolved Inner Core." % [kills_needed, _sector_wave_tag(level_num), String(binfo.desc)]
			else:
				desc = "Break %d %s, then defeat %s." % [kills_needed, _sector_wave_tag(level_num), String(binfo.desc)]
		else:
			desc = _describe_wave_intel(level_num)
		var map_hspec: Dictionary = StageHazardScript.get_hazard_spec(level_num)
		var map_htag: String = String(map_hspec.get("tag", ""))
		if not map_htag.is_empty():
			desc += " [%s]" % map_htag
		desc_lbl.text = desc

	if launch_btn:
		launch_btn.text = "LAUNCH %d ▶" % level_num

func start_game_at_level(level_num: int) -> void:
	_clear_seq_id += 1
	_is_stage_clearing = false
	_is_stage_losing = false
	_boss_spawn_queued = false
	is_boss_active = false
	active_bosses = 0
	level_50_phase = 0
	_wave_pattern_counter = 0
	clear_game_entities()
	_ensure_hazard_manager()
	if vfx_manager:
		vfx_manager.clear_screen_fx()
	current_level = level_num
	score = 0
	level_goal_kills = get_level_goal_kills(current_level)
	level_current_kills = 0
	survival_timer = 0.0
	if boss_panel:
		_hide_boss_panel_immediately()

	update_score_label()
	update_objectives()

	if player:
		player.reset_player_stats(current_level)
		player.sensitivity = sensitivity
		player.relative_touch_mode = relative_touch_mode
	_show_touch_guide()

	_update_spawn_rate()

	if %Sub:
		%Sub.text = "STAGE " + str(current_level)

	set_state(GameState.STATE_PLAYING)
	if stage_hazards:
		stage_hazards.configure_for_stage(self, current_level)
	_show_stage_tier_callout(true)

func does_level_have_boss(lvl: int) -> bool:
	if lvl % 5 == 0:
		return true
	if lvl < 15:
		return false
	if lvl <= 25:
		return lvl in [15, 18, 20, 21, 24, 25]
	if lvl <= 34:
		return lvl % 2 == 0
	return true

func get_boss_count(lvl: int) -> int:
	if not does_level_have_boss(lvl):
		return 0
	if lvl >= 50:
		return 3
	if (lvl >= 46 and lvl <= 49) or (lvl >= 40 and lvl <= 45 and lvl % 2 == 0):
		return 2
	return 1

func does_level_have_two_part_boss(lvl: int) -> bool:
	if lvl >= 50 or get_boss_count(lvl) != 1:
		return false
	return lvl == 25 or lvl >= 30

func does_level_have_twin_fusion_boss(lvl: int) -> bool:
	return get_boss_count(lvl) == 2

func get_twin_fusion_boss_name(lvl: int) -> String:
	var cfg: Dictionary = TWIN_FUSION_SCRIPT.get_stage_config(lvl)
	return String(cfg.get("name", "TWIN FUSION OVERLORD"))

func _boss_profile_name(profile: int) -> String:
	match profile:
		1: return "Vanguard"
		2: return "Goliath"
		3: return "Carrier"
		4: return "Dreadnought"
	return "Vanguard"

func _boss_profile_color(profile: int) -> Color:
	match profile:
		1: return Color(1.0, 0.0, 0.47)
		2: return Color(1.0, 0.6, 0.0)
		3: return Color(0.0, 1.0, 0.8)
		4: return Color(0.66, 0.23, 1.0)
	return Color(1.0, 0.0, 0.47)

func _get_boss_profiles_for_level(lvl: int) -> Array[int]:
	var count := get_boss_count(lvl)
	var profiles: Array[int] = []
	if count <= 0:
		return profiles
	if lvl >= 50:
		profiles = [1, 2, 3]
		return profiles
	if count == 2:
		match lvl:
			40: profiles = [1, 2]
			42: profiles = [3, 1]
			44: profiles = [4, 1]
			46: profiles = [3, 4]
			47: profiles = [2, 4]
			48: profiles = [2, 3]
			49: profiles = [3, 4]
			_:
				var lead := ((lvl / 2 - 1) % 3) + 1
				profiles = [lead, 4]
		return profiles

	var p_single := 1
	if lvl % 20 == 5: p_single = 1
	elif lvl % 20 == 10: p_single = 2
	elif lvl % 20 == 15: p_single = 3
	elif lvl % 20 == 0: p_single = 4
	else:
		p_single = ((lvl - 1) % 4) + 1
	profiles.append(p_single)
	return profiles


# ── Ship Playground ────────────────────────────────────────────────────

var playground_shoot_timer: Timer = null
var playground_target_timer: Timer = null

func enter_playground() -> void:
	if not ship_hangar:
		return

	var ship_data = ship_hangar.get_ship_by_index(ship_hangar.current_index)

	# Store gameplay properties
	playground_laser_color = ship_data.get("laser_color", Color.CYAN)
	playground_laser_glow = ship_data.get("laser_glow", Color(0, 1, 1, 0.3))
	playground_laser_pattern = ship_data.get("laser_pattern", "single")
	playground_fire_rate = ship_data.get("fire_rate", 0.18)
	playground_speed_mult = ship_data.get("speed_mult", 1.0)
	playground_special_timer = 2.0 # First activation comes quickly
	playground_special_active = false
	playground_special_duration = 0.0
	playground_pierce = false
	playground_wave_time = 0.0
	playground_ship_accent = ship_data.get("accent", Color.CYAN)
	playground_bullet_shape = ship_data.get("bullet_shape", "bolt")
	playground_bullet_width = ship_data.get("bullet_width", 3.0)
	playground_bullet_glow_width = ship_data.get("bullet_glow_width", 10.0)
	playground_explosion_color = ship_data.get("explosion_color", Color.WHITE)

	# Update stats panel
	%PlaygroundTitle.text = "TEST FLIGHT — " + ship_data["name"]
	%PlaygroundTitle.add_theme_color_override("font_color", playground_laser_color)
	%ShipNameLabel.text = ship_data["name"]
	%ShipNameLabel.add_theme_color_override("font_color", playground_laser_color)
	%LaserLabel.text = "LASER: " + playground_laser_pattern.to_upper()
	%LaserLabel.add_theme_color_override("font_color", playground_laser_color)
	%FireRateLabel.text = "FIRE RATE: %.2fs" % playground_fire_rate
	%FireRateLabel.add_theme_color_override("font_color", playground_laser_color)
	%SpeedLabel.text = "SPEED: %.2fx" % playground_speed_mult
	%SpeedLabel.add_theme_color_override("font_color", playground_laser_color)
	%SizeLabel.text = "SIZE: %.2fx" % ship_data.get("scale", 1.0)
	%SizeLabel.add_theme_color_override("font_color", playground_laser_color)
	%BulletLabel.text = "BULLET: " + playground_bullet_shape.to_upper()
	%BulletLabel.add_theme_color_override("font_color", playground_laser_color)
	%SpecialLabel.text = "SPECIAL: " + ship_data.get("special_name", "NONE")
	%SpecialDescLabel.text = ship_data.get("special_desc", "")

	# Tint stats panel border to this ship's accent
	var panel_style: StyleBoxFlat = %PlaygroundStats.get_theme_stylebox("panel").duplicate()
	panel_style.border_color = Color(playground_ship_accent.r, playground_ship_accent.g, playground_ship_accent.b, 0.9)
	%PlaygroundStats.add_theme_stylebox_override("panel", panel_style)

	# Show player safely above thumb & bottom HUD pods
	if player:
		player.is_invulnerable = false
		player.is_boosting = false
		player.is_double_tap_boosting = false
		player.sensitivity = sensitivity
		player.relative_touch_mode = relative_touch_mode
		player.position = Vector2(viewport_width / 2.0, get_viewport_rect().size.y - player.REST_Y_OFFSET)
		player._drag_target_x = player.position.x
		player._reset_input_state()
		player.show()
		player.set_process(true)
		player.set_deferred("monitoring", true)
		player.set_deferred("monitorable", true)
		# Disable player's own shoot timer — playground uses its own
		if player.has_node("ShootTimer"):
			player.get_node("ShootTimer").stop()

		# Build the actual selected ship's visual design (playground-only)
		_build_playground_ship_art(ship_data)

	# Create shoot timer
	if not playground_shoot_timer:
		playground_shoot_timer = Timer.new()
		playground_shoot_timer.one_shot = false
		add_child(playground_shoot_timer)
		playground_shoot_timer.timeout.connect(_playground_fire)
	playground_shoot_timer.wait_time = playground_fire_rate
	playground_shoot_timer.start()

	# Create target spawn timer
	if not playground_target_timer:
		playground_target_timer = Timer.new()
		playground_target_timer.one_shot = false
		add_child(playground_target_timer)
		playground_target_timer.timeout.connect(_spawn_playground_target)
	playground_target_timer.wait_time = 1.2
	playground_target_timer.start()

	# Spawn initial targets
	for i in range(3):
		_spawn_playground_target()

	playground_active = true

func exit_playground() -> void:
	playground_active = false

	if playground_shoot_timer:
		playground_shoot_timer.stop()
	if playground_target_timer:
		playground_target_timer.stop()

	# Remove all playground targets
	for t in get_tree().get_nodes_in_group("playground_targets"):
		t.queue_free()

	if player:
		player.hide()
		player.set_process(false)
		if player.has_node("ShootTimer"):
			player.get_node("ShootTimer").stop()
		player.set_deferred("monitoring", false)
		player.set_deferred("monitorable", false)

	_clear_playground_ship_art()

func _build_playground_ship_art(ship_data: Dictionary) -> void:
	if not player:
		return

	# Hide the real player art — the playground draws the selected ship instead
	_playground_hidden_player_children.clear()
	for child in player.get_children():
		if child is Polygon2D or child is Line2D:
			child.visible = false
			_playground_hidden_player_children.append(child)

	playground_ship_art = Node2D.new()
	playground_ship_art.name = "PlaygroundShipArt"
	playground_ship_art.scale = Vector2.ONE * ship_data.get("scale", 1.0)
	player.add_child(playground_ship_art)

	playground_ship_boosters = ship_hangar.populate_ship_art(playground_ship_art, ship_data, true)

func _clear_playground_ship_art() -> void:
	if playground_ship_art and is_instance_valid(playground_ship_art):
		playground_ship_art.queue_free()
	playground_ship_art = null
	playground_ship_boosters.clear()

	for child in _playground_hidden_player_children:
		if is_instance_valid(child):
			child.visible = true
	_playground_hidden_player_children.clear()

func _apply_equipped_ship_to_player() -> void:
	if not player:
		return

	_clear_campaign_ship_art()

	if equipped_ship_index <= 0 or not ship_hangar:
		# Classic Neon Falcon (Default player ship)
		player.speed_multiplier = 1.0
		player.custom_fire_rate = 0.2
		player.custom_laser_color = Color.TRANSPARENT
		player.custom_laser_pattern = "single"
		player.custom_bullet_shape = "bolt"
		player.custom_bullet_width = 3.0
		player.custom_bullet_glow_width = 10.0
		player.custom_boosters = []
		if player.has_node("ShootTimer"):
			player.get_node("ShootTimer").wait_time = 0.2
		return

	var ship_data: Dictionary = ship_hangar.get_ship_by_index(equipped_ship_index)
	if ship_data.is_empty():
		return

	# Hide default player art nodes
	_campaign_hidden_player_children.clear()
	for child in player.get_children():
		if child is Polygon2D or child is Line2D:
			child.visible = false
			_campaign_hidden_player_children.append(child)

	campaign_ship_art = Node2D.new()
	campaign_ship_art.name = "CampaignShipArt"
	campaign_ship_art.scale = Vector2.ONE * float(ship_data.get("scale", 1.0))
	player.add_child(campaign_ship_art)

	campaign_ship_boosters = ship_hangar.populate_ship_art(campaign_ship_art, ship_data, true)

	player.custom_boosters = campaign_ship_boosters
	player.speed_multiplier = float(ship_data.get("speed_mult", 1.0))
	player.custom_fire_rate = float(ship_data.get("fire_rate", 0.2))
	player.custom_laser_color = ship_data.get("laser_color", Color(0, 0.94, 1))
	player.custom_laser_pattern = String(ship_data.get("laser_pattern", "single"))
	player.custom_bullet_shape = String(ship_data.get("bullet_shape", "bolt"))
	player.custom_bullet_width = float(ship_data.get("bullet_width", 3.0))
	player.custom_bullet_glow_width = float(ship_data.get("bullet_glow_width", 10.0))

	if player.has_node("ShootTimer"):
		player.get_node("ShootTimer").wait_time = player.custom_fire_rate

func _clear_campaign_ship_art() -> void:
	if campaign_ship_art and is_instance_valid(campaign_ship_art):
		campaign_ship_art.queue_free()
	campaign_ship_art = null
	campaign_ship_boosters.clear()

	if player:
		player.custom_boosters = []

	for child in _campaign_hidden_player_children:
		if is_instance_valid(child):
			child.visible = true
	_campaign_hidden_player_children.clear()

func _playground_fire() -> void:
	if not playground_active or not player or not player.is_visible_in_tree():
		return

	var spawn_pos = player.global_position + Vector2(0, -30)

	match playground_laser_pattern:
		"single":
			_spawn_playground_laser(spawn_pos, Vector2(0, -1), 0.0)
		"triple":
			_spawn_playground_laser(spawn_pos, Vector2(0, -1), 0.0)
			_spawn_playground_laser(spawn_pos + Vector2(-12, 0), Vector2(0, -1), 0.0)
			_spawn_playground_laser(spawn_pos + Vector2(12, 0), Vector2(0, -1), 0.0)
		"spread":
			_spawn_playground_laser(spawn_pos, Vector2(-0.17, -0.98), -10.0)
			_spawn_playground_laser(spawn_pos, Vector2(0, -1), 0.0)
			_spawn_playground_laser(spawn_pos, Vector2(0.17, -0.98), 10.0)
		"burst":
			for angle_deg in [-8.0, -4.0, 0.0, 4.0, 8.0]:
				var rad = deg_to_rad(angle_deg)
				_spawn_playground_laser(spawn_pos, Vector2(sin(rad), -cos(rad)), angle_deg)
		"wave":
			playground_wave_time += playground_fire_rate
			var wave_offset = sin(playground_wave_time * 8.0) * 25.0
			_spawn_playground_laser(spawn_pos + Vector2(wave_offset, 0), Vector2(0, -1), 0.0)

	SoundManager.play("laser", -10.0)

func _spawn_playground_laser(pos: Vector2, dir: Vector2, angle_deg: float) -> void:
	if not laser_scene:
		return
	var laser = laser_scene.instantiate()
	laser.global_position = pos
	laser.rotation_degrees = angle_deg

	# Override laser look with this ship's bullet style
	for child in laser.get_children():
		if child is Line2D:
			if child.name == "Glow":
				child.default_color = playground_laser_glow
				child.width = playground_bullet_glow_width
			else:
				child.default_color = playground_laser_color
				child.width = playground_bullet_width
		elif child is Polygon2D:
			child.color = playground_laser_color
			child.polygon = _playground_bullet_tip(playground_bullet_shape)

	# Set velocity based on direction
	laser.velocity = dir * laser.speed

	# Store pierce flag
	laser.set_meta("playground_pierce", playground_pierce)

	add_child(laser)

func _playground_bullet_tip(shape: String) -> PackedVector2Array:
	match shape:
		"dart":
			return PackedVector2Array([Vector2(0, -20), Vector2(-1.5, -8), Vector2(1.5, -8)])
		"diamond":
			return PackedVector2Array([Vector2(0, -16), Vector2(-5, -9), Vector2(0, -2), Vector2(5, -9)])
		"orb":
			var pts := PackedVector2Array()
			for i in range(10):
				var ang = TAU * i / 10.0
				pts.append(Vector2(cos(ang), sin(ang)) * 5.0 + Vector2(0, -8))
			return pts
		"beam":
			return PackedVector2Array([Vector2(-2, -20), Vector2(2, -20), Vector2(2, 4), Vector2(-2, 4)])
		_: # "bolt"
			return PackedVector2Array([Vector2(0, -14), Vector2(-3, -10), Vector2(0, -6), Vector2(3, -10)])

func _spawn_playground_target() -> void:
	if not playground_active:
		return

	var target = Node2D.new()
	target.add_to_group("playground_targets")

	var x = randf_range(50.0, viewport_width - 50.0)
	target.position = Vector2(x, -40.0)

	# Hexagonal target shape
	var hex = Polygon2D.new()
	var hex_points = PackedVector2Array()
	for i in range(6):
		var angle = (i / 6.0) * TAU - PI / 6.0
		hex_points.append(Vector2(cos(angle), sin(angle)) * 18.0)
	hex.polygon = hex_points
	hex.color = Color(0.3, 0.3, 0.35, 0.8)
	target.add_child(hex)

	var outline = Line2D.new()
	outline.points = hex_points
	outline.closed = true
	outline.width = 2.0
	outline.default_color = Color(0.5, 0.55, 0.6, 0.7)
	target.add_child(outline)

	# Add Area2D for collision
	var area = Area2D.new()
	area.collision_layer = 4
	area.collision_mask = 2
	var shape = CollisionShape2D.new()
	var circle = CircleShape2D.new()
	circle.radius = 18.0
	shape.shape = circle
	area.add_child(shape)
	target.add_child(area)

	# Store speed on the target
	target.set_meta("speed", 150.0)
	target.set_meta("area", area)

	add_child(target)

	# Connect collision
	area.area_entered.connect(func(_area): _on_playground_target_hit(target))

var _playground_add_mat: CanvasItemMaterial = null

func _get_playground_add_mat() -> CanvasItemMaterial:
	if not _playground_add_mat:
		_playground_add_mat = CanvasItemMaterial.new()
		_playground_add_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	return _playground_add_mat

func _on_playground_target_hit(target: Node2D) -> void:
	if not is_instance_valid(target):
		return

	var hit_pos := target.global_position

	# Spawn explosion tinted to this ship's blast color
	var explosion_scene = preload("res://explosion.tscn")
	if explosion_scene:
		var explosion = explosion_scene.instantiate()
		explosion.global_position = hit_pos
		explosion.modulate = playground_explosion_color
		explosion.ring_color = playground_explosion_color
		add_child(explosion)

	if vfx_manager:
		vfx_manager.spawn_hit_sparks(hit_pos, playground_explosion_color, 7)
		vfx_manager.add_trauma(0.14)

	_spawn_playground_shockwave(hit_pos)

	SoundManager.play("enemy_destroy")

	target.queue_free()

func _spawn_playground_shockwave(pos: Vector2) -> void:
	var ring = Line2D.new()
	ring.width = 2.5
	ring.closed = true
	ring.default_color = playground_explosion_color
	ring.material = _get_playground_add_mat()
	var ring_points = PackedVector2Array()
	for i in range(16):
		var angle = (i / 16.0) * TAU
		ring_points.append(Vector2(cos(angle), sin(angle)) * 10.0)
	ring.points = ring_points
	ring.global_position = pos
	add_child(ring)

	var tween = create_tween()
	tween.tween_property(ring, "scale", Vector2(2.8, 2.8), 0.35).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(ring, "default_color:a", 0.0, 0.35)
	tween.tween_callback(ring.queue_free)

func _process_playground(delta: float) -> void:
	if not playground_active:
		return

	# Move targets downward
	for t in get_tree().get_nodes_in_group("playground_targets"):
		if is_instance_valid(t):
			var spd = t.get_meta("speed", 150.0)
			t.position.y += spd * delta
			# Pulse animation
			var pulse = 0.9 + sin(Time.get_ticks_msec() * 0.005 + t.position.x) * 0.1
			t.scale = Vector2(pulse, pulse)
			# Remove if off screen
			if t.position.y > 1350.0:
				t.queue_free()

	# Animate the selected ship's booster flames
	for b in playground_ship_boosters:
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

	# Special ability cooldown cycle
	playground_special_timer -= delta
	if playground_special_timer <= 0.0 and not playground_special_active:
		_activate_playground_special()

	# Handle active special duration
	if playground_special_active:
		playground_special_duration -= delta
		if playground_special_duration <= 0.0:
			_deactivate_playground_special()

func _activate_playground_special() -> void:
	playground_special_active = true
	playground_special_duration = 3.0

	var ship_data = ship_hangar.get_ship_by_index(ship_hangar.current_index)
	var special_name = ship_data.get("special_name", "")

	# Show popup
	show_popup(special_name + "!")

	match special_name:
		"FLUX SHIELD":
			_special_flux_shield()
		"VENOM STRIKE":
			playground_pierce = true
		"PHASE SHIFT":
			_special_phase_shift()
		"SOLAR FLARE":
			_special_solar_flare()
		"FROST LANCE":
			_special_frost_lance()
		"SWARM VOLLEY":
			_special_swarm_volley()
		"PLASMA NOVA":
			_special_plasma_nova()
		"CHAIN LIGHTNING":
			_special_chain_lightning()
		"SOUL HARVEST":
			_special_soul_harvest()
		"PRISM BEAM":
			_special_prism_beam()

func _deactivate_playground_special() -> void:
	playground_special_active = false
	playground_special_timer = 4.0
	playground_pierce = false

	# Reset player visual
	if player:
		player.modulate = Color.WHITE

func _special_flux_shield() -> void:
	# Create expanding ring effect around player
	if not player:
		return
	var ring = Line2D.new()
	ring.width = 3.0
	ring.default_color = Color(0, 0.94, 1.0, 0.8)
	var ring_points = PackedVector2Array()
	for i in range(24):
		var angle = (i / 24.0) * TAU
		ring_points.append(Vector2(cos(angle), sin(angle)) * 25.0)
	ring.points = ring_points
	ring.global_position = player.global_position
	add_child(ring)

	var tween = create_tween()
	tween.tween_property(ring, "scale", Vector2(4.0, 4.0), 0.8).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(ring, "default_color", Color(0, 0.94, 1.0, 0.0), 0.8)
	tween.tween_callback(ring.queue_free)

func _special_phase_shift() -> void:
	# Make player flicker invisible
	if not player:
		return
	var tween = create_tween().set_loops(6)
	tween.tween_property(player, "modulate", Color(1, 1, 1, 0.15), 0.15)
	tween.tween_property(player, "modulate", Color(1, 1, 1, 0.85), 0.15)

func _special_solar_flare() -> void:
	# Screen-wide white flash
	var flash = ColorRect.new()
	flash.color = Color(1, 0.95, 0.6, 0.7)
	flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	%PlaygroundOverlay.add_child(flash)

	var tween = create_tween()
	tween.tween_property(flash, "color:a", 0.0, 0.4).set_ease(Tween.EASE_IN)
	tween.tween_callback(flash.queue_free)

	# Destroy all targets on screen
	for t in get_tree().get_nodes_in_group("playground_targets"):
		if is_instance_valid(t):
			var explosion_scene = preload("res://explosion.tscn")
			var explosion = explosion_scene.instantiate()
			explosion.global_position = t.global_position
			explosion.scale = Vector2(0.6, 0.6)
			add_child(explosion)
			t.queue_free()

func _special_frost_lance() -> void:
	# Fire a long-range piercing beam
	if not player:
		return
	var beam = Line2D.new()
	beam.width = 5.0
	beam.default_color = Color(0.6, 0.95, 1.0, 0.9)
	beam.points = PackedVector2Array([Vector2(0, 0), Vector2(0, -1300)])
	beam.global_position = player.global_position + Vector2(0, -30)
	add_child(beam)

	# Glow
	var beam_glow = Line2D.new()
	beam_glow.width = 14.0
	beam_glow.default_color = Color(0.6, 0.95, 1.0, 0.25)
	beam_glow.points = beam.points
	beam_glow.global_position = beam.global_position
	add_child(beam_glow)

	var tween = create_tween()
	tween.tween_property(beam, "default_color", Color(0.6, 0.95, 1.0, 0.0), 0.5)
	tween.parallel().tween_property(beam_glow, "default_color", Color(0.6, 0.95, 1.0, 0.0), 0.5)
	tween.tween_callback(beam.queue_free)
	tween.tween_callback(beam_glow.queue_free)

	# Destroy all targets in beam path (x range)
	for t in get_tree().get_nodes_in_group("playground_targets"):
		if is_instance_valid(t):
			if abs(t.global_position.x - player.global_position.x) < 30.0:
				var explosion_scene = preload("res://explosion.tscn")
				var explosion = explosion_scene.instantiate()
				explosion.global_position = t.global_position
				explosion.scale = Vector2(0.5, 0.5)
				add_child(explosion)
				t.queue_free()

func _special_swarm_volley() -> void:
	# Instant fan of stinger darts
	if not player:
		return
	var spawn_pos = player.global_position + Vector2(0, -30)
	for i in range(8):
		var angle_deg = -35.0 + (70.0 / 7.0) * i
		var rad = deg_to_rad(angle_deg)
		_spawn_playground_laser(spawn_pos, Vector2(sin(rad), -cos(rad)), angle_deg)

func _special_plasma_nova() -> void:
	# Expanding thick shockwave ring, destroys nearby targets
	if not player:
		return
	var ring = Line2D.new()
	ring.width = 6.0
	ring.closed = true
	ring.default_color = Color(1.0, 0.25, 0.85, 0.85)
	var ring_points = PackedVector2Array()
	for i in range(28):
		var angle = (i / 28.0) * TAU
		ring_points.append(Vector2(cos(angle), sin(angle)) * 20.0)
	ring.points = ring_points
	ring.global_position = player.global_position
	add_child(ring)

	var tween = create_tween()
	tween.tween_property(ring, "scale", Vector2(9.0, 9.0), 0.6).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(ring, "default_color:a", 0.0, 0.6)
	tween.tween_callback(ring.queue_free)

	for t in get_tree().get_nodes_in_group("playground_targets"):
		if is_instance_valid(t) and player.global_position.distance_to(t.global_position) < 260.0:
			var explosion_scene = preload("res://explosion.tscn")
			var explosion = explosion_scene.instantiate()
			explosion.global_position = t.global_position
			explosion.modulate = Color(1.0, 0.25, 0.85, 1.0)
			add_child(explosion)
			t.queue_free()

func _special_chain_lightning() -> void:
	# Zig-zag bolts hopping between targets on screen
	if not player:
		return
	var valid_targets: Array = []
	for t in get_tree().get_nodes_in_group("playground_targets"):
		if is_instance_valid(t):
			valid_targets.append(t)
	if valid_targets.is_empty():
		return

	var prev_pos = player.global_position + Vector2(0, -30)
	var hit := 0
	for t in valid_targets:
		if hit >= 4:
			break
		var bolt = Line2D.new()
		bolt.width = 3.0
		bolt.default_color = Color(0.3, 0.8, 1.0, 0.9)
		bolt.global_position = prev_pos
		bolt.points = PackedVector2Array([Vector2.ZERO, t.global_position - prev_pos])
		add_child(bolt)

		var glow = Line2D.new()
		glow.width = 9.0
		glow.default_color = Color(0.3, 0.8, 1.0, 0.3)
		glow.global_position = bolt.global_position
		glow.points = bolt.points
		add_child(glow)

		var tween = create_tween()
		tween.tween_property(bolt, "default_color:a", 0.0, 0.3)
		tween.parallel().tween_property(glow, "default_color:a", 0.0, 0.3)
		tween.tween_callback(bolt.queue_free)
		tween.tween_callback(glow.queue_free)

		var explosion_scene = preload("res://explosion.tscn")
		var explosion = explosion_scene.instantiate()
		explosion.global_position = t.global_position
		explosion.modulate = Color(0.3, 0.8, 1.0, 1.0)
		add_child(explosion)
		t.queue_free()

		prev_pos = t.global_position
		hit += 1

func _special_soul_harvest() -> void:
	# Dark pulse that consumes nearby targets
	if not player:
		return
	var ring = Line2D.new()
	ring.width = 4.0
	ring.closed = true
	ring.default_color = Color(0.9, 0.1, 0.15, 0.85)
	var ring_points = PackedVector2Array()
	for i in range(24):
		var angle = (i / 24.0) * TAU
		ring_points.append(Vector2(cos(angle), sin(angle)) * 15.0)
	ring.points = ring_points
	ring.global_position = player.global_position
	add_child(ring)

	var tween = create_tween()
	tween.tween_property(ring, "scale", Vector2(10.0, 10.0), 0.7).set_ease(Tween.EASE_IN)
	tween.parallel().tween_property(ring, "default_color:a", 0.0, 0.7)
	tween.tween_callback(ring.queue_free)

	for t in get_tree().get_nodes_in_group("playground_targets"):
		if is_instance_valid(t) and player.global_position.distance_to(t.global_position) < 300.0:
			var explosion_scene = preload("res://explosion.tscn")
			var explosion = explosion_scene.instantiate()
			explosion.global_position = t.global_position
			explosion.modulate = Color(0.9, 0.1, 0.15, 1.0)
			explosion.scale = Vector2(0.7, 0.7)
			add_child(explosion)
			t.queue_free()

func _special_prism_beam() -> void:
	# Wide multi-color piercing beam across the whole lane
	if not player:
		return
	var colors = [
		Color(1.0, 0.3, 0.3, 0.55), Color(1.0, 0.85, 0.3, 0.55), Color(0.3, 1.0, 0.4, 0.55),
		Color(0.3, 0.7, 1.0, 0.55), Color(0.7, 0.3, 1.0, 0.55)
	]
	var base_pos = player.global_position + Vector2(0, -30)
	var beams: Array = []
	for i in range(colors.size()):
		var offset = (i - 2) * 6.0
		var beam = Line2D.new()
		beam.width = 6.0
		beam.default_color = colors[i]
		beam.points = PackedVector2Array([Vector2(offset, 0), Vector2(offset, -1300)])
		beam.global_position = base_pos
		add_child(beam)
		beams.append(beam)

	var tween = create_tween()
	tween.set_parallel(true)
	for beam in beams:
		tween.tween_property(beam, "default_color:a", 0.0, 0.5)
	tween.chain().tween_callback(func():
		for beam in beams:
			beam.queue_free()
	)

	# Destroy all targets in the wide beam path
	for t in get_tree().get_nodes_in_group("playground_targets"):
		if is_instance_valid(t):
			if abs(t.global_position.x - player.global_position.x) < 60.0:
				var explosion_scene = preload("res://explosion.tscn")
				var explosion = explosion_scene.instantiate()
				explosion.global_position = t.global_position
				explosion.modulate = Color(0.85, 0.7, 1.0, 1.0)
				explosion.scale = Vector2(0.6, 0.6)
				add_child(explosion)
				t.queue_free()


# ── Boss Battle Test Mode ──────────────────────────────────────────────

const BOSS_TEST_LEVELS = [5, 10, 15, 18, 20, 21, 24, 25, 26, 28, 30, 32, 34, 35, 40, 42, 44, 45, 46, 47, 48, 49, 50]

func get_boss_info_for_level(lvl: int) -> Dictionary:
	var profiles := _get_boss_profiles_for_level(lvl)
	var lead_profile := profiles[0] if not profiles.is_empty() else 1
	var primary_name := _boss_profile_name(lead_profile)
	var desc := primary_name

	if lvl >= 50:
		desc = "All 3 Triad Subset Cores -> TRINITY HYPERION EMPEROR + 3-Part Omega Core"
	elif profiles.size() == 2:
		var second_name := _boss_profile_name(profiles[1])
		desc = "%s + %s -> %s" % [primary_name, second_name, get_twin_fusion_boss_name(lvl)]

	return {
		"name": primary_name,
		"desc": desc,
		"color": _boss_profile_color(lead_profile),
		"profile": lead_profile
	}

func populate_boss_test_list() -> void:
	var list = %BossList
	if not list:
		return
		
	for child in list.get_children():
		child.queue_free()
		
	for lvl in BOSS_TEST_LEVELS:
		var info = get_boss_info_for_level(lvl)
		
		var btn = Button.new()
		btn.custom_minimum_size = Vector2(0, 74)
		btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		btn.clip_contents = true
		
		var style = StyleBoxFlat.new()
		style.bg_color = Color(0.03, 0.03, 0.08, 0.7)
		style.border_width_left = 3
		style.border_color = info.color
		style.shadow_color = Color(info.color.r, info.color.g, info.color.b, 0.1)
		style.shadow_size = 4
		style.set_corner_radius_all(4)
		
		btn.add_theme_stylebox_override("normal", style)
		btn.add_theme_stylebox_override("hover", style)
		btn.add_theme_stylebox_override("pressed", style)
		
		var hbox = HBoxContainer.new()
		hbox.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		hbox.offset_left = 14.0
		hbox.offset_top = 6.0
		hbox.offset_right = -14.0
		hbox.offset_bottom = -6.0
		hbox.add_theme_constant_override("separation", 10)
		hbox.mouse_filter = Control.MOUSE_FILTER_IGNORE
		
		var stage_lbl = Label.new()
		stage_lbl.text = "STAGE " + str(lvl)
		stage_lbl.custom_minimum_size = Vector2(102, 0)
		stage_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		stage_lbl.add_theme_font_size_override("font_size", 18)
		stage_lbl.add_theme_color_override("font_color", Color(1, 1, 1, 0.92))
		hbox.add_child(stage_lbl)
		
		var desc_lbl = Label.new()
		desc_lbl.text = info.desc
		desc_lbl.add_theme_font_size_override("font_size", 13)
		desc_lbl.add_theme_color_override("font_color", info.color)
		desc_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		desc_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		desc_lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		desc_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		hbox.add_child(desc_lbl)
		
		var action_lbl = Label.new()
		action_lbl.text = "FIGHT ▶"
		action_lbl.custom_minimum_size = Vector2(68, 0)
		action_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		action_lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		action_lbl.add_theme_font_size_override("font_size", 14)
		action_lbl.add_theme_color_override("font_color", Color(1, 0.85, 0, 0.92))
		hbox.add_child(action_lbl)
		
		btn.add_child(hbox)
		btn.pressed.connect(func(): start_boss_test(lvl))
		list.add_child(btn)

	UIFXScript.wire_buttons_recursive(list, true)

func start_boss_test(lvl: int) -> void:
	is_boss_test_mode = true
	start_game_at_level(lvl)
	
	# Bypass normal enemy wave objectives
	level_goal_kills = 0
	level_current_kills = 0
	update_objectives()
	
	# Instantiate and spawn the boss immediately
	spawn_enemy()
