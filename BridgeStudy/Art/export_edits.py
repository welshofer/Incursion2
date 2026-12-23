"""Re-export the bridge or the kit, without rewriting the saved Blender file."""
from pathlib import Path
import os
import sys

import bpy

HERE = Path(__file__).resolve().parent
sys.path.insert(0,str(HERE))
from write_models import export

models = HERE.parent / "Models"
source = Path(os.environ.get("CROSSING_BLEND",models/"The Crossing.blend")).resolve()
out = Path(os.environ.get("CROSSING_MODELS",models)).resolve()
out.mkdir(exist_ok=True,parents=True)
bpy.ops.wm.open_mainfile(filepath=str(source), load_ui=False, use_scripts=False)

if bpy.data.objects.get("Landscape") and not bpy.data.objects.get("Vanguard"):
    root = bpy.data.objects["Landscape"]
    for obj in root.children_recursive:
        if obj.type == "MESH" and not obj.data.color_attributes.get("Pigment"):
            raise RuntimeError(f"Missing Pigment vertex colors on {obj.name}")
    export(root, "field-kit", out)
    sys.exit(0)

# Return each turret and hull to +Y. Swift supplies the pose at runtime.
for name in ["Vanguard","Juggernaut"]:
    root = bpy.data.objects[name]
    root.location = (0,0,0)
    for label in ("Hull","Turret"):
        part = next(c for c in root.children if c.name.split(".")[0] == label)
        part.rotation_euler.z = 0
    for obj in root.children_recursive:
        if obj.name.split(".")[0] == "Recoil":
            obj.location = (0,0,0)

# Godot substitutes its own real-time shaders. The packed Cycles graphs stay in the Blend.
for mat in bpy.data.materials:
    if not mat.use_nodes:
        continue
    tree = mat.node_tree
    principal = next((n for n in tree.nodes if n.type == "BSDF_PRINCIPLED"),None)
    pigment = next((n for n in tree.nodes if n.type == "VERTEX_COLOR"),None)
    if not principal or not pigment:
        continue
    for key in ("Base Color","Normal","Alpha"):
        for link in list(principal.inputs[key].links):
            tree.links.remove(link)
    principal.inputs["Alpha"].default_value = 1.0
    tree.links.new(pigment.outputs["Color"],principal.inputs["Base Color"])
for name in ("Vanguard","Juggernaut","Crossing"):
    root = bpy.data.objects[name]
    for obj in root.children_recursive:
        if obj.type == "MESH" and not obj.data.color_attributes.get("Pigment"):
            raise RuntimeError(f"Missing Pigment vertex colors on {obj.name}")
    export(root,name.lower(),out)
