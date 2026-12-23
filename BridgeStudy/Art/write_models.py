"""Blender glTF export contract for the three components of the ford."""
import bpy

def export(root,name,folder):
    bpy.ops.object.select_all(action='DESELECT')
    for obj in [root]+list(root.children_recursive):
        obj.select_set(True)
    bpy.context.view_layer.objects.active=root
    bpy.context.view_layer.update()
    bpy.ops.export_scene.gltf(filepath=str(folder/(name+'.glb')),export_format='GLB',
        use_selection=True, export_yup=True, export_apply=True, export_normals=True,
        export_materials='EXPORT',export_vertex_color='NAME',export_vertex_color_name='Pigment',
        export_animations=False,export_cameras=False,export_lights=False)
    print(name, sum(len(o.data.polygons) for o in root.children_recursive if o.type=='MESH'),'polygons')
