import sys
import re

with open("player.gd", "r", encoding="utf-8") as f:
    content = f.read()

old_func = """func reset_player_stats() -> void:
	lives = 3
	shield = max_shield
	boost = max_boost"""

new_func = """func reset_player_stats(level: int = 1) -> void:
	var bonus = (level - 1) / 10
	max_shield = 5 + bonus
	max_boost = 4.0 + float(bonus)
	var max_lives = 3 + bonus
	
	lives = max_lives
	shield = max_shield
	boost = max_boost"""

content = content.replace(old_func, new_func)

with open("player.gd", "w", encoding="utf-8") as f:
    f.write(content)

with open("main.gd", "r", encoding="utf-8") as f:
    main_content = f.read()

# Update main.gd to pass current_level when calling reset_player_stats()
main_content = main_content.replace("player.reset_player_stats()", "player.reset_player_stats(current_level)")

with open("main.gd", "w", encoding="utf-8") as f:
    f.write(main_content)

print("Updated player.gd and main.gd for level-based scaling!")
