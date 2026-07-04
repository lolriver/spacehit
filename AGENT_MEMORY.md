# 🧠 Agent Memory & Project State
**CRITICAL PROTOCOL:** ALL agents MUST read this file at the start of their task to understand current project state, and MUST update this file when their task is complete.

## 1. Project Context
* **Project Name:** Neon Starfighter
* **Engine:** Godot 4.x
* **Target:** Mobile Portrait (720x1280)
* **Core Loop:** Endless vertical scrolling space shooter. Move left/right, dodge/shoot asteroids and enemies, defeat sector bosses, reach Level 50.

## 2. Recent Major Updates
* **Bomb Mechanic:** Implemented a screen-clearing bomb that provides a 0.6s continuous safe window.
* **Sound State Handling:** Fixed audio spam bugs; `ShootTimer` stops properly on game state transitions.
* **Level Map UI Redesign:** Replaced old scrollbar with a sleek, glassmorphic briefing panel. Added glowing boss nodes (Yellow for 1, Orange for 2, Red for 3 bosses). Level 50 is a unique skull node.
* **Player Ship:** Upgraded from simple shapes to a premium vector polygon fighter with neon engine trails.

## 3. Active Tasks / Known Issues (TODO)
* [ ] (Add any current tasks here)

## 4. Current Architecture Details
* `main.tscn` / `main.gd` - Handles the Game State Machine (Menu, Map, Playing, Game Over, Victory) and UI rendering. Do NOT modify the scene tree layout unless absolutely necessary; use the Unique Name (`%`) references for UI elements.
* `player.tscn` / `player.gd` - Player logic, input, bomb mechanics, and shooting timer.
* `enemy.tscn` / `enemy.gd` - Handles both normal asteroids and boss ships based on assigned parameters.

*(Agent Note: Update this file continually as architecture evolves and new major features are shipped!)*
