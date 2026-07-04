# NEON STARFIGHTER: AGENT PROTOCOL & CONSTRAINTS

**CRITICAL INSTRUCTION FOR ALL AI AGENTS:** You are working on "Neon Starfighter", a Godot 4.x mobile portrait (720x1280) space shooter. Before taking ANY action or writing ANY code, you MUST adhere to the following protocol. Failure to follow this protocol is unacceptable.

## 1. MANDATORY AGENT WORKFLOW
1. **READ MEMORY:** You MUST read the `AGENT_MEMORY.md` file located in the project root to understand the current project state, completed milestones, and architecture.
2. **VERIFY BEFORE EDIT:** Do NOT assume node names or scene structures. Use your tools to view `.tscn` files and verify node hierarchy before modifying or writing `.gd` scripts. 
3. **UPDATE MEMORY:** Upon completing a task, you MUST update `AGENT_MEMORY.md` with a summary of what you changed, any new systems added, and update the TODO list if applicable. Do NOT leave the memory file stale.

## 2. PROJECT ARCHITECTURE & RULES
- **Engine:** Godot 4.x using GDScript.
- **Camera & Movement:** Fixed top-down 2D, portrait orientation. Player ship is fixed near the bottom Y-axis and ONLY moves left/right along the X-axis following the user's mouse/touch drag.
- **Shooting & Hazards:** The player uses an automatic Timer to shoot lasers straight up the -Y axis. Enemies/asteroids spawn at random X coordinates at the top and fall downward.
- **Collisions:** If a laser hits an asteroid, both are destroyed (`queue_free()`) and Score goes up. If an asteroid hits the player, the game resets.
- **UI & States:** The game heavily uses `main.gd` and `main.tscn` to handle state transitions (Menu, Map, Playing, Game Over, Victory). UI elements are accessed via Unique Names (e.g., `%LevelMapScreen`, `%MapContent`). Do NOT break these references.

## 3. DESIGN AESTHETICS (NEON PREMIUM)
- **Visuals:** The game uses a premium, neon-glowing, vector-based aesthetic. Do NOT add external PNG/JPG assets unless instructed. Use `Polygon2D`, `Line2D`, and code-driven tweens for animations and ships.
- **UI Styling:** Use glassmorphism (semi-transparent dark panels with subtle glowing borders). Avoid generic UI; make it look highly polished and premium.
