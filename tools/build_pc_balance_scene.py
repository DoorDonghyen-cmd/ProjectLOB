"""Serialize the isolated compact HUD candidate; never writes production scenes."""
from pathlib import Path

target = Path(__file__).resolve().parents[1] / "새-게임-프로젝트/redesign/samples/pc_balance/hud_compact.tscn"
lines = ['[gd_scene format=3]', '[ext_resource type="PackedScene" path="res://redesign/samples/pc_balance/hud.tscn" id="base"]', '[node name="PCBalanceCompactHUD" instance=ExtResource("base")]', '']

def node(name, parent, **props):
    lines.extend([f'[node name="{name}" parent="{parent}"]', *[f'{key} = {value}' for key, value in props.items()], ''])

rows = "Safe/Screen/Console/ConsoleMargin/ConsoleRows"
node("MagazineHeader", rows, custom_minimum_size="Vector2(0,32)")
for name in ["SelectedDetail", "EjectToggle", "CancelSelection"]:
    width = {"SelectedDetail":84, "EjectToggle":104, "CancelSelection":64}[name]
    node(name, rows+"/MagazineHeader/CountGroup", custom_minimum_size=f"Vector2({width},32)")
node("MagazineHousing", rows+"/HandRow", custom_minimum_size="Vector2(0,94)", size_flags_vertical="8")
node("Actions", rows+"/HandRow", **{"theme_override_constants/separation":"4"})
for name in ["Cool", "Reload"]:
    node(name, rows+"/HandRow/Actions/SupportActions", custom_minimum_size="Vector2(0,40)")
    node(name+"Name", rows+"/HandRow/Actions/SupportActions/"+name, offset_top="2.0",offset_bottom="20.0")
    node(name+"Cost", rows+"/HandRow/Actions/SupportActions/"+name, offset_top="20.0",offset_bottom="38.0")
for index in range(9):
    parent=rows+"/HandRow/MagazineHousing/RoundRow"
    node(f"Round{index}",parent,custom_minimum_size="Vector2(76,94)")
    face=parent+f"/Round{index}/Face{index}"
    for label, top, bottom in [("Index",0,16),("Name",16,32),("Icon",32,56),("Value",32,64),("Cost",64,82)]:
        node(label+str(index),face,offset_top=f"{top}.0",offset_bottom=f"{bottom}.0")
target.write_text("\n".join(lines),encoding="utf-8")
print(target)
