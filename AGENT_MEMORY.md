# 🧠 Agent Memory & Project State
**CRITICAL PROTOCOL:** ALL agents MUST read this file at the start of their task to understand current project state, and MUST update this file when their task is complete.

## 1. Project Context
* **Project Name:** Neon Starfighter
* **Engine:** Godot 4.x
* **Target:** Mobile Portrait (720x1280)
* **Core Loop:** Endless vertical scrolling space shooter. Move left/right, dodge/shoot asteroids and enemies, defeat sector bosses, reach Level 50.

## 2. Recent Major Updates
* **Boss Battle Test Mode:** Added a dedicated boss fight testing selector inside settings (`STATE_BOSS_TEST_SELECT = 13`). Players can choose to fight any boss in the game directly (Stages 5 to 50). Test fights skip regular enemy waves and spawn the boss instantly. All other hazards are disabled, and completing or dying during the fight routes back directly to Settings.
* **Ship Hangar:** Added a demo Ship Hangar screen (Settings > Ship Hangar) with 10 distinct vector polygon ship designs (Neon Falcon, Crimson Viper, Void Phantom, Solar Blaze, Ice Shard, Emerald Wasp, Plasma Titan, Storm Raptor, Obsidian Reaper, Aurora Drifter). Ships are rendered procedurally with rotating display, booster flame animation, and prev/next browsing. Purely cosmetic demo — NOT pushed into gameplay. New state `STATE_SHIP_HANGAR = 11`.
* **Ship Playground (Test Flight):** Added a playground mode (Settings > Ship Hangar > TEST FLIGHT) where players can test-fly each ship. Each ship now flies with its **actual hangar design and size** (not a fixed Falcon) — `main.gd::_build_playground_ship_art()` hides the real `player.tscn` art nodes and builds a scaled `PlaygroundShipArt` container from the ship's `polygons`/`lines`/`boosters` data, restored on exit via `_clear_playground_ship_art()`. Each ship has a unique laser color/width/glow/tip shape (`bullet_shape`: bolt/orb/dart/diamond/beam), firing pattern (single/triple/spread/burst/wave), fire rate, a ship-tinted blast + expanding shockwave ring on target kill (`explosion_color`), and a special ability that auto-activates on cooldown (10 unique specials: Flux Shield, Phase Shift, Solar Flare, Frost Lance, Swarm Volley, Plasma Nova, Chain Lightning, Soul Harvest, Prism Beam). Hexagonal target dummies spawn and explode on hit. Stats panel (themed to the ship's accent color) shows name/laser/fire-rate/speed/size/bullet/special. New state `STATE_SHIP_PLAYGROUND = 12`. All of this is playground-only — the real game (`player.gd`, `STATE_PLAYING`) is untouched.
* **Progressive Stat Limits:** Player gains +1 Max Shield, +1 Max Boost, and +1 Max Lives every 10 levels to keep the game balanced as difficulty increases.
* **Ultra-Thin Cyber UI:** Shield and Boost bars redesigned to be 100% transparent, ultra-thin glowing strips on the absolute left/right edges of the screen, ensuring 0% vision blockage. They dynamically scale to show additional cells as max limits increase.
* **Bomb Mechanic:** Implemented a screen-clearing bomb that provides a 0.6s continuous safe window.
* **Sound State Handling:** Fixed audio spam bugs; `ShootTimer` stops properly on game state transitions.
* **Level Map UI Redesign:** Replaced old scrollbar with a sleek, glassmorphic briefing panel. Added glowing boss nodes (Yellow for 1, Orange for 2, Red for 3 bosses). Level 50 is a unique skull node.
* **Player Ship:** Upgraded from simple shapes to a premium vector polygon fighter with neon engine trails.

## 3. Active Tasks / Known Issues (TODO)
* [ ] (Add any current tasks here)

## 4. Current Architecture Details
* `main.tscn` / `main.gd` - Handles the Game State Machine (Menu, Map, Playing, Game Over, Victory, Settings, Ship Hangar, Ship Playground) and UI rendering. Do NOT modify the scene tree layout unless absolutely necessary; use the Unique Name (`%`) references for UI elements.
* `player.tscn` / `player.gd` - Player logic, input, bomb mechanics, and shooting timer.
* `enemy.tscn` / `enemy.gd` - Handles both normal asteroids and boss ships based on assigned parameters.
* `ship_hangar.gd` - Attached to `%ShipHangarScreen`. Defines 10 ship designs as data dictionaries with gameplay + visual properties (laser_color, laser_pattern, fire_rate, speed_mult, special_name, scale, bullet_shape, bullet_width, bullet_glow_width, explosion_color). Handles procedural rendering, rotation/booster animation, and prev/next navigation. `get_ship_by_index()` returns ship data for playground mode. `build_ship()` applies `design.scale` to the preview pivot.

*(Agent Note: Update this file continually as architecture evolves and new major features are shipped!)*
