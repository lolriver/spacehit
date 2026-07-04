import sys

with open("main.tscn", "r", encoding="utf-8") as f:
    lines = f.readlines()

new_ui = """[node name="ShieldPanel" type="PanelContainer" parent="UI/HUD"]
layout_mode = 1
anchors_preset = 2
anchor_top = 1.0
anchor_bottom = 1.0
offset_left = 20.0
offset_top = -300.0
offset_right = 80.0
offset_bottom = -20.0
grow_vertical = 0
theme_override_styles/panel = SubResource("StyleBoxFlat_CyanNeon")

[node name="Margin" type="MarginContainer" parent="UI/HUD/ShieldPanel"]
layout_mode = 2
theme_override_constants/margin_left = 12
theme_override_constants/margin_right = 12
theme_override_constants/margin_top = 12
theme_override_constants/margin_bottom = 12

[node name="Layout" type="VBoxContainer" parent="UI/HUD/ShieldPanel/Margin"]
layout_mode = 2
theme_override_constants/separation = 8
alignment = 1

[node name="Title" type="Label" parent="UI/HUD/ShieldPanel/Margin/Layout"]
layout_mode = 2
theme_override_colors/font_color = Color(0, 0.8, 1, 0.8)
theme_override_font_sizes/font_size = 9
text = "SHIELD"
horizontal_alignment = 1

[node name="ShieldBar" type="VBoxContainer" parent="UI/HUD/ShieldPanel/Margin/Layout"]
unique_name_in_owner = true
layout_mode = 2
theme_override_constants/separation = 4
alignment = 1

[node name="Cell5" type="Panel" parent="UI/HUD/ShieldPanel/Margin/Layout/ShieldBar"]
custom_minimum_size = Vector2(24, 16)
layout_mode = 2

[node name="Cell4" type="Panel" parent="UI/HUD/ShieldPanel/Margin/Layout/ShieldBar"]
custom_minimum_size = Vector2(24, 16)
layout_mode = 2

[node name="Cell3" type="Panel" parent="UI/HUD/ShieldPanel/Margin/Layout/ShieldBar"]
custom_minimum_size = Vector2(24, 16)
layout_mode = 2

[node name="Cell2" type="Panel" parent="UI/HUD/ShieldPanel/Margin/Layout/ShieldBar"]
custom_minimum_size = Vector2(24, 16)
layout_mode = 2

[node name="Cell1" type="Panel" parent="UI/HUD/ShieldPanel/Margin/Layout/ShieldBar"]
custom_minimum_size = Vector2(24, 16)
layout_mode = 2

[node name="Icon" type="Label" parent="UI/HUD/ShieldPanel/Margin/Layout"]
layout_mode = 2
theme_override_colors/font_color = Color(0, 0.941176, 1, 1)
theme_override_font_sizes/font_size = 24
text = "🛡"
horizontal_alignment = 1
vertical_alignment = 1

[node name="BoostPanel" type="PanelContainer" parent="UI/HUD"]
layout_mode = 1
anchors_preset = 3
anchor_left = 1.0
anchor_top = 1.0
anchor_right = 1.0
anchor_bottom = 1.0
offset_left = -80.0
offset_top = -300.0
offset_right = -20.0
offset_bottom = -20.0
grow_horizontal = 0
grow_vertical = 0
theme_override_styles/panel = SubResource("StyleBoxFlat_MagentaNeon")

[node name="Margin" type="MarginContainer" parent="UI/HUD/BoostPanel"]
layout_mode = 2
theme_override_constants/margin_left = 12
theme_override_constants/margin_right = 12
theme_override_constants/margin_top = 12
theme_override_constants/margin_bottom = 12

[node name="Layout" type="VBoxContainer" parent="UI/HUD/BoostPanel/Margin"]
layout_mode = 2
theme_override_constants/separation = 8
alignment = 1

[node name="Title" type="Label" parent="UI/HUD/BoostPanel/Margin/Layout"]
layout_mode = 2
theme_override_colors/font_color = Color(1, 0.2, 0.5, 0.8)
theme_override_font_sizes/font_size = 9
text = "BOOST"
horizontal_alignment = 1

[node name="BoostBar" type="VBoxContainer" parent="UI/HUD/BoostPanel/Margin/Layout"]
unique_name_in_owner = true
layout_mode = 2
theme_override_constants/separation = 4
alignment = 1

[node name="Cell4" type="Panel" parent="UI/HUD/BoostPanel/Margin/Layout/BoostBar"]
custom_minimum_size = Vector2(24, 20)
layout_mode = 2

[node name="Cell3" type="Panel" parent="UI/HUD/BoostPanel/Margin/Layout/BoostBar"]
custom_minimum_size = Vector2(24, 20)
layout_mode = 2

[node name="Cell2" type="Panel" parent="UI/HUD/BoostPanel/Margin/Layout/BoostBar"]
custom_minimum_size = Vector2(24, 20)
layout_mode = 2

[node name="Cell1" type="Panel" parent="UI/HUD/BoostPanel/Margin/Layout/BoostBar"]
custom_minimum_size = Vector2(24, 20)
layout_mode = 2

[node name="Icon" type="Label" parent="UI/HUD/BoostPanel/Margin/Layout"]
layout_mode = 2
theme_override_colors/font_color = Color(1, 0, 0.470588, 1)
theme_override_font_sizes/font_size = 24
text = "⚡"
horizontal_alignment = 1
vertical_alignment = 1

"""

out_lines = []
skip = False
for line in lines:
    if '[node name="ShieldPanel" type="PanelContainer"' in line:
        skip = True
        out_lines.append(new_ui)
    if '[node name="BoostButton"' in line:
        if skip:
            skip = False
            
    if not skip:
        out_lines.append(line)

with open("main.tscn", "w", encoding="utf-8") as f:
    f.writelines(out_lines)

print("Updated ShieldPanel and BoostPanel!")
