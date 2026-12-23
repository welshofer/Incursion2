"""Photograph the actual Vanguard and bridge for the macOS asset catalog."""
import math
import sys
from pathlib import Path

import bpy
from mathutils import Vector

root = Path(__file__).resolve().parents[2]
bpy.ops.wm.open_mainfile(filepath=str(root/"BridgeStudy/Models/The Crossing.blend"),
                         load_ui=False, use_scripts=False)
scene = bpy.context.scene
tank = bpy.data.objects["Vanguard"]
tank.location = (-.48,1.08,.034)
for item in tank.children:
    if item.name.startswith("Hull"):
        item.rotation_euler.z = -.92
    if item.name.startswith("Turret"):
        item.rotation_euler.z = -1.155
scene.render.engine = 'CYCLES'
scene.cycles.samples = 22
scene.cycles.use_denoising = True
scene.cycles.max_bounces = 3
scene.view_settings.exposure = .68
scene.render.image_settings.file_format = 'PNG'
scene.render.image_settings.color_mode = 'RGB'
scene.render.resolution_percentage = 100
camera = scene.camera
direction = Vector((-.23,-.48,1)).normalized()
camera.location = Vector((-.132,1.21,.374)) + direction * 40
camera.rotation_euler = (-direction).to_track_quat('-Z','Y').to_euler()
camera.data.ortho_scale = 3.25
folder = root/"Resources/Assets.xcassets/AppIcon.appiconset"
preview = "--preview" in sys.argv
for size in ([256] if preview else [1024,512,256,128,64,32,16]):
    scene.render.resolution_x = scene.render.resolution_y = size
    path = root/"DerivedData/BridgeStudy/icon.png" if preview else folder/("Tank-%d.png"%size)
    scene.render.filepath = str(path)
    bpy.ops.render.render(write_still=True)
