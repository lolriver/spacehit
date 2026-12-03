# 🧠 Agent Memory & Project State
**CRITICAL PROTOCOL:** ALL agents MUST read this file at the start of their task to understand current project state, and MUST update this file when their task is complete.

## 1. Project Context
* **Project Name:** Neon Starfighter
* **Engine:** Godot 4.x
* **Target:** Mobile Portrait (720x1280)
* **Core Loop:** Endless vertical scrolling space shooter. Move left/right, dodge/shoot asteroids and enemies, defeat sector bosses, reach Level 50.

## 2. Recent Major Updates
* **Level Map Sector Selector Bug Resolution & Visual Upgrade:** Fixed a critical bug where tapping an unlocked sector on the campaign map caused the selection indicator to glide towards the tapped node and immediately snap back to the highest unlocked level.
  1. **Root Cause:** In `render_level_map()`, an anonymous infinite looping tween (`set_loops()`) was running directly on `map_player_ship.position`. When a user tapped another level node, `select_level_on_map()` attempted to tween `map_player_ship.position` to the new coordinates, but the active infinite loop continuously pulled the marker right back to the previous level coordinates.
  2. **Resolution:** Separated the marker architecture into a parent `Node2D` (`map_player_ship`) and child `VisualContainer`. The local hover bobbing and booster flickering runs exclusively on `VisualContainer`'s local offsets (`position:y`), while `map_player_ship.position` is managed by a single cancellable `map_ship_tween`. Tapping any unlocked level cleanly interrupts any in-flight move tween and glides the marker to hover permanently above the clicked level without bouncing back.
  3. **Visual & Tactile Polish:** Redesigned the marker from a crude triangle into a sleek Neon Starfighter vector indicator with glowing bloom outline, dark cockpit canopy, pulsing booster flame, and accent color matching the player's equipped ship. Added subtle 30ms haptic and UI click audio upon tapping map nodes.
* **Version 1.1 Major Gameplay Enhancements (Audio, Hangar Ships in Campaign, Haptics):**
  1. **Audio Mute & Master Volume Controls:** Added global volume control in `sound_manager.gd` via `set_volume()`, `toggle_mute()`, `set_mute()`, and `apply_volume()`, manipulating the Master audio bus (`AudioServer.set_bus_mute` and `AudioServer.set_bus_volume_db`). Built glassmorphic controls in Settings (`%VolLessBtn`, `%VolValueLabel`, `%VolMoreBtn`, `%MuteBtn`). Master volume and mute status are saved and loaded in `settings.json`. Removed redundant bottom icon bar from the Main Menu screen to keep the title screen clean and uncluttered.
  2. **Fly Hangar Ships in Campaign Mode:** Unlocked all 10 custom starfighters progressively based on sector clears (every 5 levels: Neon Falcon at Sector 1, Crimson Viper at Sector 5, Void Phantom at Sector 10... up to Aurora Drifter at Sector 45). Added `EQUIP SHIP` button in `%ShipHangarScreen` with dynamic locking status (`🔒 UNLOCKS AT SECTOR X` vs `✓ EQUIPPED` vs `EQUIP SHIP`). When equipped, the ship replaces player visuals in Campaign and Endless modes with custom vector art, unique weapon firing patterns (`single`, `triple`, `spread`, `burst`, `wave`), custom laser colors/widths/glows/tip shapes (`bolt`, `dart`, `orb`, `diamond`, `beam`), speed multipliers, and dynamic glowing booster flames. Selecting default Neon Falcon cleanly restores the classic ship with zero overhead.
  3. **Android Haptics (Vibration):** Integrated tactile feedback via `Input.vibrate_handheld()` with defensive null/method checks across desktop and mobile. Added distinct vibration profiles: Shield Hit (100ms), Life Lost (250ms), Bomb Detonation (350ms), Boost Overdrive (40ms click), and Boss Defeated (200ms rumble). Added `DEVICE HAPTICS: ON / OFF` toggle in Settings with persistence in `settings.json`.
  4. **Robust Main Hierarchy Resolution:** Added `_get_main()` helper across `ship_hangar.gd` and `player.gd` walking up node ancestry to resolve main controller regardless of whether the scene is loaded standalone, dynamically instanced, or embedded in tests.
* **Google Play Store & Mobile Release Readiness:** Completed a comprehensive mobile audit and resolution pass:
  1. **Android Back Button & Navigation:** Implemented `_notification()` in `main.gd` handling `NOTIFICATION_WM_GO_BACK_REQUEST` across every state (pauses gameplay, backs out of settings/hangar/leaderboard/map, and exits gracefully from main menu).
  2. **Mobile Backgrounding Auto-Pause:** Added `NOTIFICATION_APPLICATION_PAUSED` and `NOTIFICATION_APPLICATION_FOCUS_OUT` handlers to automatically pause the game on incoming phone calls, notifications, or app-switching.
  3. **Display Scaling & Ratio Protection:** Configured `window/stretch/aspect="keep"` and `pointing/emulate_mouse_from_touch=true` in `project.godot`. Completely prevents distortion or stretching of circles/vectors on modern tall Android screens (19.5:9 / 20:9).
  4. **Bomb Button Touch Isolation:** Fixed input bug in `player.gd` where tapping the bomb button caused ship drag movement to snap towards the button. Added `%BombButton` hitbox checks to both `_input()` and `_process()`, and registered `unique_name_in_owner = true`.
  5. **Defensive File I/O:** Added null safety checks to `FileAccess.open()` calls in `load_high_scores()`, `save_high_scores()`, `load_settings()`, and `save_settings()` in `main.gd` to prevent crashes on restricted storage or permission failures.
  6. **Level Advance Stat Limits Refresh:** Fixed `advance_level()` in `main.gd` to recalculate dynamic max limits (+1 shield/boost/lives every 10 levels) and refill shields/boost when progressing through campaign stages.
  7. **State Entity Cleanup:** Added entity clearing and spawn timer stopping upon entering `STATE_GAME_OVER` and `STATE_VICTORY` in `set_state()`.
  8. **Export Configuration:** Generated `export_presets.cfg` for Google Play Store Android release (Min SDK 24, Target SDK 34, immersive portrait mode).
  9. **Audio Cleanup & Visual Polish:** Released polyphonic playback reference on exit in `sound_manager.gd`, cleared default demo string in `%PopupPanel`, fixed normal enemy initial health scaling in `enemy.gd`, and added Weapon/Bomb pickup flash particles in `pickup.gd`.
* **Boss Movement Stutter & Disk I/O Hitch Fix:** Fixed visual stutter and freeze during boss movement in `enemy.gd`. The previous code repeatedly checked `if position.y < boss_target_y:`: whenever the hover sine wave went negative, `position.y` became less than `boss_target_y`, causing the boss to drop out of the hover/swing branch for several frames, freezing horizontal movement and causing jitter/teleportation. Resolved by introducing `is_boss_arrived` state and a dedicated `boss_hover_timer` for seamless, silky-smooth continuous floating. Also cached dynamic scene loads (`load("res://boss_beam.tscn")`, `load("res://enemy.tscn")`, `load("res://pickup.tscn")`) in static variables to eliminate disk I/O freezes while the boss is attacking.
* **Performance & System Stability Audit:** Fixed major stutter / lag sources: (1) Optimized `starfield.gd` by eliminating 220 per-frame `Line2D` point re-triangulations and switching to node position translation; (2) Replaced high-frequency `get_tree().create_timer()` allocations on enemy/boss damage in `enemy.gd` with delta-based timers; (3) Cached player booster nodes to eliminate 5 per-frame node path lookups; (4) Added boundary safety checks to `laser.gd` and `enemy_bullet.gd` to prevent offscreen node leaks; (5) Guarded `sound_manager.gd` from creating duplicate SFX audio buses; (6) Fixed `enemy.gd::_ready()` overriding manually assigned boss profiles (Stage 50 multi-boss now correctly spawns Vanguard, Goliath, and Carrier instead of 3 Goliaths); (7) Fixed `pickup.gd` hardcoded life limit to respect player's dynamic `max_lives`; (8) Reset `level_50_phase` and `active_bosses` in `start_game_at_level()`; (9) Fixed multi-boss health accumulation and name clashing in `show_boss_health_bar()`.
* **Boss Visibility & Formation Positioning:** Fixed bosses stopping behind the top `%BossPanel` HUD (previously clamped at `Y = 180.0`). Bosses now descend to `Y = 290.0` with gentle floating hover bobbing (`sin(time_elapsed * 1.5) * 10.0`), rendering completely unobstructed below the HUD. Multi-boss encounters now stagger into military formations (2 bosses at `Y = 280 / 330`, 3 bosses in a V-formation at `Y = 270 / 320`).
* **Boss Battle Test Mode:** Added a dedicated boss fight testing selector inside settings (`STATE_BOSS_TEST_SELECT = 13`). Players can choose to fight any boss in the game directly (Stages 5 to 50). Test fights skip regular enemy waves and spawn the boss instantly. All other hazards are disabled, and completing or dying during the fight routes back directly to Settings.
* **Ship Hangar:** Added a demo Ship Hangar screen (Settings > Ship Hangar) with 10 distinct vector polygon ship designs (Neon Falcon, Crimson Viper, Void Phantom, Solar Blaze, Ice Shard, Emerald Wasp, Plasma Titan, Storm Raptor, Obsidian Reaper, Aurora Drifter). Ships are rendered procedurally with rotating display, booster flame animation, and prev/next browsing. Purely cosmetic demo — NOT pushed into gameplay. New state `STATE_SHIP_HANGAR = 11`.
* **Ship Playground (Test Flight):** Added a playground mode (Settings > Ship Hangar > TEST FLIGHT) where players can test-fly each ship. Each ship now flies with its **actual hangar design and size** (not a fixed Falcon) — `main.gd::_build_playground_ship_art()` hides the real `player.tscn` art nodes and builds a scaled `PlaygroundShipArt` container from the ship's `polygons`/`lines`/`boosters` data, restored on exit via `_clear_playground_ship_art()`. Each ship has a unique laser color/width/glow/tip shape (`bullet_shape`: bolt/orb/dart/diamond/beam), firing pattern (single/triple/spread/burst/wave), fire rate, a ship-tinted blast + expanding shockwave ring on target kill (`explosion_color`), and a special ability that auto-activates on cooldown (10 unique specials: Flux Shield, Phase Shift, Solar Flare, Frost Lance, Swarm Volley, Plasma Nova, Chain Lightning, Soul Harvest, Prism Beam). Hexagonal target dummies spawn and explode on hit. Stats panel (themed to the ship's accent color) shows name/laser/fire-rate/speed/size/bullet/special. New state `STATE_SHIP_PLAYGROUND = 12`. All of this is playground-only — the real game (`player.gd`, `STATE_PLAYING`) is untouched.
* **Progressive Stat Limits:** Player gains +1 Max Shield, +1 Max Boost, and +1 Max Lives every 10 levels to keep the game balanced as difficulty increases.
* **Ultra-Thin Cyber UI:** Shield and Boost bars redesigned to be 100% transparent, ultra-thin glowing strips on the absolute left/right edges of the screen, ensuring 0% vision blockage. They dynamically scale to show additional cells as max limits increase.
* **Bomb Mechanic:** Implemented a screen-clearing bomb that provides a 0.6s continuous safe window.
* **Sound State Handling:** Fixed audio spam bugs; `ShootTimer` stops properly on game state transitions.
* **Level Map UI Redesign:** Replaced old scrollbar with a sleek, glassmorphic briefing panel. Added glowing boss nodes (Yellow for 1, Orange for 2, Red for 3 bosses). Level 50 is a unique skull node.
* **Player Ship:** Upgraded from simple shapes to a premium vector polygon fighter with neon engine trails.

* **Comprehensive Mobile Null-Safety & Headless Validation Pass:**
  1. **Parse & Scope Error Resolution in `enemy.gd`:** Resolved variable shadowing and parse errors where `var main_scene` was redeclared in sub-blocks (`setup_type_properties()`, `take_damage()`). Replaced with unified function-scoped variables and safe `_get_main()` resolution.
  2. **Defensive Scene Tree Access across Projectiles & Effects:**
     - `pickup.gd`: Replaced unsafe `get_tree().current_scene.add_child()` in `_spawn_pickup_flash()` with hierarchical fallback to `get_parent()` before `current_scene`.
     - `enemy_bullet.gd`: Guarded homing player tracking logic to check `is_inside_tree()`, `get_tree()`, and fallback to parent before resolving `Player`.
     - `boss_beam.gd`: Guarded screen shake intensity setter against null or unparented main scene references.
  3. **Engine Headless Verification:** Validated the complete project via `godot_console.exe --headless --quit-after 100`, confirming 0 errors, 0 compilation issues, and seamless engine initialization.
* **Android Mobile Build & APK Generation Pipeline:**
  1. **Export Templates:** Downloaded and installed official Godot 4.7-stable Android export templates (`android_debug.apk`, `android_release.apk`, `android_source.zip`, `version.txt`) into `%APPDATA%\Godot\export_templates\4.7.stable\`.
  2. **SDK & JDK Integration:** Linked Android Studio's OpenJDK 21 (`C:/Program Files/Android/Android Studio/jbr`) and Android SDK 34/35/36 into Godot's editor settings (`editor_settings-4.7.tres`).
  3. **Texture Compression & Signing:** Enabled `textures/vram_compression/import_etc2_astc=true` in `project.godot` and `package/signed=true` in `export_presets.cfg`.
  4. **APK Generation & Verification:** Built `NeonStarfighter.apk` (~30 MB) with portrait orientation, arm64-v8a architecture, and verified cryptographic signature (v2/v3 schemes) with `apksigner`.
* **Low-End Mobile Performance Optimization & Boost Overdrive Double-Tap Overhaul:**
  1. **Fire Rate / Boost Overdrive Double-Tap Discrimination:**
     - *Issue:* Touching or dragging on screen unexpectedly triggered Boost Overdrive (rapid fire mode) instantly, exhausting boost power and confusing players.
     - *Root Cause 1 (Invisible HUD Button):* `%BoostButton` in `main.tscn` was an invisible flat button occupying a 230x75px touch zone in the lower-right corner. When dragging the ship towards the right, the player's thumb entered the button, triggering `button_down` and locking `is_boost_button_pressed = true`.
     - *Root Cause 2 (Touch/Mouse Duplicate Event Race):* Godot's `emulate_mouse_from_touch = true` emitted both `InputEventScreenTouch` and `InputEventMouseButton` within 0ms for every touch. Input handlers checking both events mistook the emulated mouse event for a second tap immediately upon touching the screen.
     - *Root Cause 3 (Lack of Drag Discrimination):* Tap counter was recording taps on touch-down without checking if the touch was actually held or dragged.
     - *Resolution:* Removed `%BoostButton` from `main.tscn` and disconnected legacy button signals in `main.gd`. In `player.gd`, filtered out emulated input via `InputEvent.DEVICE_ID_EMULATION`. Replaced touch-down triggering with release-validated tap detection: a tap is only recorded on touch release if duration was `<= 0.25s` and movement was `<= 45px`. Two validated taps within `0.40s` and `110px` distance toggle boost overdrive. Ship movement dragging never accidentally activates boost.
  2. **Starfield CanvasItem Batching (`starfield.gd`):**
     - Replaced 110 individual `Line2D` child nodes and 4 `ColorRect` child nodes with batched CanvasItem `_draw()` rendering using `draw_multiline()` and `draw_rect()`.
     - Reduced scene tree child nodes from 114 to 0, and cut draw calls from 110+ down to exactly 7 per frame.
  3. **Audio DSP Thread Optimization (`sound_manager.gd`):**
     - Removed real-time software `AudioEffectReverb` and `AudioEffectDistortion` from the `"SFX"` bus.
     - Reduced polyphonic voices from 16 to 12. Eliminates audio DSP thread starvation and buffer underruns during rapid laser fire.
  4. **Explosion Particles & Memory Churn (`explosion.tscn`, `explosion.gd`):**
     - Reduced particle `amount` from 35 to 20 in `explosion.tscn` (43% reduction in CPU particle physics per asteroid destroy).
     - In `explosion.gd`, replaced `get_tree().create_timer()` with delta timer in `_process(delta)` to eliminate SceneTree timer allocations.
  5. **Booster Flame Allocation Throttling (`player.gd`):**
     - Throttled booster flame point re-triangulation and `PackedVector2Array` allocations to 30Hz (`booster_flicker_timer >= 0.033`) instead of every sub-frame at 60-120Hz.
  6. **Configuration Polish (`project.godot`):**
     - Updated `config/features` tag to `"GL Compatibility"`.
     - Set `window/stretch/aspect="keep"` to guarantee proper letterboxing/pillarboxing across all phone screen aspect ratios without visual distortion.

## 3. Active Tasks / Known Issues (TODO)
* [x] Mobile touch emulation and aspect ratio protection configured.
* [x] Redundant bottom bar removed from Main Menu.
* [x] Level map sector indicator repositioning bug fixed with independent visual container.
* [x] Full null-safety pass across all entities.
* [x] Low-end device performance optimizations (batched starfield, lightweight audio DSP, CPU particle throttling, flame allocation throttling).
* [x] Double-tap fire rate overdrive input discrimination completely fixed (drag-proof, emulated-touch filtered).
* [x] Android export templates installed and build toolchain configured.
* [x] Signed Android APK generated and cryptographically verified (`NeonStarfighter.apk`).
* [ ] Optional: Generate release keystore and export signed AAB when submitting to Google Play Console.

## 4. Current Architecture Details
* `main.tscn` / `main.gd` - Handles the Game State Machine (Menu, Map, Playing, Game Over, Victory, Settings, Ship Hangar, Ship Playground) and UI rendering. Do NOT modify the scene tree layout unless absolutely necessary; use the Unique Name (`%`) references for UI elements.
* `player.tscn` / `player.gd` - Player logic, input, bomb mechanics, and shooting timer.
* `enemy.tscn` / `enemy.gd` - Handles both normal asteroids and boss ships based on assigned parameters.
* `ship_hangar.gd` - Attached to `%ShipHangarScreen`. Defines 10 ship designs as data dictionaries with gameplay + visual properties (laser_color, laser_pattern, fire_rate, speed_mult, special_name, scale, bullet_shape, bullet_width, bullet_glow_width, explosion_color). Handles procedural rendering, rotation/booster animation, and prev/next navigation. `get_ship_by_index()` returns ship data for playground mode. `build_ship()` applies `design.scale` to the preview pivot.

*(Agent Note: Update this file continually as architecture evolves and new major features are shipped!)*
