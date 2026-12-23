"""Render the active glTF vehicles for the native lobby without opening Blender."""
import hashlib
import json
import math
from pathlib import Path

import bpy
from mathutils import Vector

ROOT = Path(__file__).resolve().parents[2]
TARGET = ROOT / "Resources/Sprites/TankArena/Previews"
MODELS = {"light":"scout", "medium":"vanguard", "heavy":"juggernaut"}


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def key_light(name, direction, energy, color, softness):
    data = bpy.data.lights.new(name, "SUN")
    data.energy = energy
    data.color = color
    data.angle = math.radians(softness)
    sun = bpy.data.objects.new(name, data)
    bpy.context.collection.objects.link(sun)
    sun.rotation_euler = Vector(direction).to_track_quat("-Z", "Y").to_euler()


def portrait(kind, model):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.samples = 24
    scene.cycles.use_denoising = True
    scene.cycles.max_bounces = 4
    scene.render.film_transparent = True
    scene.render.resolution_x = 512
    scene.render.resolution_y = 312
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.view_settings.view_transform = "AgX"
    scene.view_settings.look = "AgX - Medium High Contrast"
    scene.view_settings.exposure = .35
    scene.world = bpy.data.worlds.new("Valley sky")
    scene.world.use_nodes = True
    sky = scene.world.node_tree.nodes["Background"]
    sky.inputs[0].default_value = (.51,.67,.99,1)
    sky.inputs[1].default_value = .62
    bpy.ops.import_scene.gltf(filepath=str(model), import_pack_images=False)
    key_light("Amber", (-.35,-.58,-.87), 4.25, (1,.846,.66), 7)
    key_light("Rim", (.72,.6,-.35), 3.15, (.86,.93,1), 15)
    key_light("Bounce", (-.84,.17,-.08), .68, (.61,.76,1), 25)
    # Pose the independently rotating gun slightly across the hull.
    for node in scene.objects:
        if node.name.startswith("Turret"):
            node.rotation_mode = "XYZ"
            node.rotation_euler.z = -.225
        if node.type != 'MESH' or node.active_material.name != "Enamel":
            continue
        if kind=="heavy":
            for sample in node.data.color_attributes.active_color.data:
                r,g,b,a = sample.color
                if r>b*2 and r>g*1.88:
                    sample.color = (.072*r,.353*r,.94*r,a)
    camera = bpy.data.cameras.new("Portrait")
    camera.type = "ORTHO"
    obj = bpy.data.objects.new(camera.name, camera)
    bpy.context.collection.objects.link(obj)
    scene.camera = obj
    direction = Vector((4.5,2.9,3.25)).normalized()
    rotation = (-direction).to_track_quat("-Z","Y")
    obj.rotation_euler = rotation.to_euler()
    bpy.context.view_layer.update()
    points = [rotation.inverted() @ (o.matrix_world @ v.co) for o in scene.objects
              if o.type == "MESH" for v in o.data.vertices]
    low = Vector(min(v[i] for v in points) for i in range(3))
    high = Vector(max(v[i] for v in points) for i in range(3))
    extent = high-low
    obj.location = direction*20 + rotation @ ((low+high)*.5)
    camera.ortho_scale = max(extent.x*512/{"light":309,"medium":360,"heavy":396}[kind],extent.y*512/273.)
    output = TARGET / (kind+".png")
    scene.render.filepath = str(output)
    bpy.ops.render.render(write_still=True)
    print(kind, "projected", extent.x*512/camera.ortho_scale, extent.y*512/camera.ortho_scale)
    return {"model":model.name, "sha256":digest(output)}


def main():
    TARGET.mkdir(exist_ok=True, parents=True)
    manifest = {"renderer":"Blender Cycles", "size":[512,312], "version":2,
                "background":"transparent", "team":1, "inputs":{}, "portraits":{}}
    for kind, asset in MODELS.items():
        model = ROOT/"BridgeStudy/Models"/(asset+".glb")
        manifest["inputs"][str(model.relative_to(ROOT))] = digest(model)
        manifest["portraits"][kind] = portrait(kind, model)
    manifest["inputs"]["BridgeStudy/Art/portraits.py"] = digest(Path(__file__))
    (TARGET/"manifest.json").write_text(json.dumps(manifest,indent=2,sort_keys=True)+"\n")


if __name__ == "__main__":
    main()
