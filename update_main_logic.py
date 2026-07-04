import sys
import re

with open("main.gd", "r", encoding="utf-8") as f:
    content = f.read()

# 1. Update update_player_stats() to dynamically adjust children
old_ui_logic = """	if %ShieldBar:
		var count = %ShieldBar.get_child_count()
		for i in range(count):
			var cell = %ShieldBar.get_child(i)
			if i >= (count - shield):
				cell.add_theme_stylebox_override("panel", style_shield_full)
			else:
				cell.add_theme_stylebox_override("panel", style_empty)

	if %BoostBar:
		var boost_level = int(round(boost))
		var count = %BoostBar.get_child_count()
		for i in range(count):
			var cell = %BoostBar.get_child(i)
			if i >= (count - boost_level):
				cell.add_theme_stylebox_override("panel", style_boost_full)
			else:
				cell.add_theme_stylebox_override("panel", style_empty)"""

new_ui_logic = """	if %ShieldBar and player:
		var target_count = player.max_shield
		while %ShieldBar.get_child_count() < target_count:
			var new_cell = Panel.new()
			new_cell.custom_minimum_size = Vector2(8, 20)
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

	if %BoostBar and player:
		var target_count = int(round(player.max_boost))
		while %BoostBar.get_child_count() < target_count:
			var new_cell = Panel.new()
			new_cell.custom_minimum_size = Vector2(8, 24)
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
				cell.add_theme_stylebox_override("panel", style_empty)"""

content = content.replace(old_ui_logic, new_ui_logic)

# 2. Update enemy spawning logic
old_spawn_logic = """		if current_level < 5:
			selected_type = 0
		elif current_level < 10:
			selected_type = 1 if roll < 0.25 else 0
		elif current_level < 15:
			if roll < 0.20: selected_type = 2
			elif roll < 0.40: selected_type = 1
			else: selected_type = 0
		elif current_level < 20:
			if roll < 0.15: selected_type = 3
			elif roll < 0.30: selected_type = 2
			elif roll < 0.45: selected_type = 1
			else: selected_type = 0
		elif current_level < 25:
			if roll < 0.15: selected_type = 4
			elif roll < 0.30: selected_type = 3
			elif roll < 0.40: selected_type = 2
			elif roll < 0.50: selected_type = 1
			else: selected_type = 0
		elif current_level < 30:
			if roll < 0.15: selected_type = 7
			elif roll < 0.30: selected_type = 4
			elif roll < 0.45: selected_type = 3
			elif roll < 0.55: selected_type = 2
			elif roll < 0.65: selected_type = 1
			else: selected_type = 0
		elif current_level < 35:
			if roll < 0.15: selected_type = 6
			elif roll < 0.30: selected_type = 7
			elif roll < 0.40: selected_type = 4
			elif roll < 0.50: selected_type = 3
			elif roll < 0.60: selected_type = 2
			elif roll < 0.70: selected_type = 1
			else: selected_type = 0
		elif current_level < 40:
			if roll < 0.15: selected_type = 8
			elif roll < 0.25: selected_type = 6
			elif roll < 0.35: selected_type = 7
			elif roll < 0.45: selected_type = 4
			elif roll < 0.55: selected_type = 3
			elif roll < 0.65: selected_type = 2
			elif roll < 0.75: selected_type = 1
			else: selected_type = 0
		else:
			if roll < 0.12: selected_type = 8
			elif roll < 0.24: selected_type = 7
			elif roll < 0.36: selected_type = 6
			elif roll < 0.48: selected_type = 4
			elif roll < 0.60: selected_type = 3
			elif roll < 0.72: selected_type = 2
			elif roll < 0.84: selected_type = 1
			else: selected_type = 0"""

new_spawn_logic = """		if current_level < 5:
			selected_type = 0
		elif current_level < 10:
			selected_type = 1 if roll < 0.30 else 0
		elif current_level < 15:
			if roll < 0.25: selected_type = 2
			elif roll < 0.60: selected_type = 1
			else: selected_type = 0
		elif current_level < 20:
			if roll < 0.30: selected_type = 3 # Kamikaze
			elif roll < 0.65: selected_type = 2 # Heavy
			else: selected_type = 1 # Fast
		elif current_level < 25:
			if roll < 0.30: selected_type = 4 # Fighter
			elif roll < 0.65: selected_type = 3 # Kamikaze
			else: selected_type = 2 # Heavy
		elif current_level < 30:
			if roll < 0.30: selected_type = 7 # Mine
			elif roll < 0.65: selected_type = 4 # Fighter
			else: selected_type = 3 # Kamikaze
		elif current_level < 35:
			if roll < 0.30: selected_type = 6 # Stealth
			elif roll < 0.65: selected_type = 7 # Mine
			else: selected_type = 4 # Fighter
		elif current_level < 40:
			if roll < 0.30: selected_type = 8 # Drone
			elif roll < 0.65: selected_type = 6 # Stealth
			else: selected_type = 7 # Mine
		else:
			# Levels 40-50 mix the toughest 5 enemy types
			if roll < 0.20: selected_type = 8
			elif roll < 0.40: selected_type = 6
			elif roll < 0.60: selected_type = 7
			elif roll < 0.80: selected_type = 4
			else: selected_type = 2"""

content = content.replace(old_spawn_logic, new_spawn_logic)

with open("main.gd", "w", encoding="utf-8") as f:
    f.write(content)

print("Updated main.gd")
