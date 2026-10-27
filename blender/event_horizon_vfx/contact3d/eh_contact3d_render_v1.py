"""Рендер превью EH_Contact3D: камеры 3/4 (основная) и сбоку, PNG-последовательности 1–74 @30 fps."""
import bpy, os
sc = bpy.context.scene
OUT = r"C:\Users\qusa\Desktop\AuraVFX_Meshes\event_horizon_vfx\contact3d\review"
tg = bpy.data.objects['EH_CamTarget']; tg.animation_data_clear()
for f, p in ((1, (-7, -3.0, 1.6)), (30, (-2.0, -2.2, 1.4)), (38, (-0.3, -1.2, 1.2)), (43, (0.3, -0.5, 1.0)), (47, (0.35, 1.2, 1.0)), (56, (0.4, 5.0, 1.3)), (74, (0.4, 10.0, 1.6))):
    tg.location = p; tg.keyframe_insert('location', frame=f)
bpy.data.objects['EH_Cam34'].location = (6.4, 3.4, 1.5); bpy.data.objects['EH_Cam34'].data.lens = 24
bpy.data.objects['EH_CamSide'].location = (9.5, -0.4, 1.3); bpy.data.objects['EH_CamSide'].data.lens = 24
sc.render.resolution_x, sc.render.resolution_y, sc.render.resolution_percentage = 1280, 720, 80
sc.render.image_settings.file_format = 'PNG'
for cam in ('EH_Cam34', 'EH_CamSide'):
    sc.camera = bpy.data.objects[cam]
    d = os.path.join(OUT, 'seq_' + cam); os.makedirs(d, exist_ok=True)
    sc.render.filepath = os.path.join(d, 'f_####')
    bpy.ops.render.render(animation=True)
bpy.ops.wm.save_mainfile()
print('render done')
