# 🧠 Agent Memory & Project State
**CRITICAL PROTOCOL:** ALL agents MUST read this file at the start of their task to understand current project state, and MUST update this file when their task is complete.

## 1. Project Context
* **Project Name:** Neon Starfighter
* **Engine:** Godot 4.x
* **Target:** Mobile Portrait (720x1280)
* **Core Loop:** Endless vertical scrolling space shooter. Move left/right, dodge/shoot asteroids and enemies, defeat sector bosses, reach Level 50.

## 2. Recent Major Updates
* **Ship Hangar:** Added a demo Ship Hangar screen (Settings > Ship Hangar) with 5 distinct vector polygon ship designs (Neon Falcon, Crimson Viper, Void Phantom, Solar Blaze, Ice Shard). Ships are rendered procedurally with rotating display, booster flame animation, and prev/next browsing. Purely cosmetic demo — NOT pushed into gameplay. New state `STATE_SHIP_HANGAR = 11`.
* **Ship Playground (Test Flight):** Added a playground mode (Settings > Ship Hangar > TEST FLIGHT) where players can test-fly each ship. Each ship has unique laser color, firing pattern (single/triple/spread/burst/wave), fire rate, and a special ability that auto-activates on cooldown. Hexagonal target dummies spawn and explode on hit. Stats panel shows ship properties. New state `STATE_SHIP_PLAYGROUND = 12`.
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
* `ship_hangar.gd` - Attached to `%ShipHangarScreen`. Defines 5 ship designs as data dictionaries with gameplay properties (laser_color, laser_pattern, fire_rate, speed_mult, special_name). Handles procedural rendering, rotation/booster animation, and prev/next navigation. `get_ship_by_index()` returns ship data for playground mode.

*(Agent Note: Update this file continually as architecture evolves and new major features are shipped!)*
