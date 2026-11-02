"""Проверочные рендеры Kaiser_EnergyRing_v1 в Blender (без Bloom): сверху, 3/4, сбоку."""
import bpy, os
from mathutils import Vector
sc = bpy.context.scene
w = bpy.data.worlds.new("W"); sc.world = w; w.use_nodes = True; w.node_tree.nodes["Background"].inputs[0].default_value = (0.05, 0.06, 0.09, 1)
ld = bpy.data.lights.new("Sun", "SUN"); ld.energy = 3; lo = bpy.data.objects.new("Sun", ld); sc.collection.objects.link(lo); lo.rotation_euler = (0.8, 0.2, 0.6)
cd = bpy.data.cameras.new("Cam"); cam = bpy.data.objects.new("Cam", cd); sc.collection.objects.link(cam); sc.camera = cam; cd.lens = 40
sc.render.engine = "BLENDER_EEVEE"; sc.render.resolution_x = 900; sc.render.resolution_y = 600
sc.view_settings.view_transform = "Standard"
out = r"C:\Users\qusa\Desktop\AuraVFX_Meshes\kaiser_vfx\review"; os.makedirs(out, exist_ok=True)
for name, loc in (("top", (0, -0.01, 12)), ("34", (8, -8, 5)), ("side", (12, 0, 0.4))):
    cam.location = loc; d = Vector((0, 0, 0)) - cam.location; cam.rotation_euler = d.to_track_quat('-Z', 'Y').to_euler()
    sc.render.filepath = os.path.join(out, f"bl_{name}.png"); bpy.ops.render.render(write_still=True)
bpy.ops.wm.save_mainfile(); print("preview ok")
