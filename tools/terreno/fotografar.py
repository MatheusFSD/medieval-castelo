"""Fotos do terreno na câmera do jogo (35 graus, giro de 45), sem sair do Blender. Workbench: rápido."""
import bpy, math
from mathutils import Vector, Matrix


def preparar():
    s = bpy.context.scene
    cam = bpy.data.objects.get("CamJogo")
    if cam is None:
        cam = bpy.data.objects.new("CamJogo", bpy.data.cameras.new("CamJogo"))
        s.collection.objects.link(cam)
    cam.data.type = "ORTHO"
    cam.data.clip_end = 900
    cam.rotation_euler = (math.radians(90 - 35.264), 0, math.radians(45))
    s.camera = cam
    s.render.resolution_x, s.render.resolution_y = 1280, 720
    s.render.engine = "BLENDER_WORKBENCH"
    s.display.shading.light = "STUDIO"
    s.display.shading.color_type = "MATERIAL"
    s.display.shading.show_cavity = True
    s.display.shading.show_shadows = True
    s.display.shading.show_backface_culling = True
    return s, cam


def foto(arq, x, y, z, altura, arame=False):
    """Centro em (x, y, z) do JOGO; `altura` = metros visíveis na vertical da tela."""
    s, cam = preparar()
    cam.data.ortho_scale = altura * 1280 / 720
    b = Vector((x, -z, y))
    cam.location = b + cam.rotation_euler.to_matrix() @ Vector((0, 0, 300))
    ter = bpy.data.objects.get("Terreno")
    fio = None
    if arame:
        fio = ter.copy()
        s.collection.objects.link(fio)
        w = fio.modifiers.new("fio", "WIREFRAME")
        w.thickness = altura * 0.0016
        w.use_replace = True
        w.offset = 1
        m = bpy.data.materials.get("fio") or bpy.data.materials.new("fio")
        m.diffuse_color = (1, .85, .3, 1)
        fio.data = ter.data.copy()
        fio.data.materials.clear()
        fio.data.materials.append(m)
        fio.data.polygons.foreach_set("material_index", [0] * len(fio.data.polygons))
    s.render.filepath = arq
    bpy.ops.render.render(write_still=True)
    if fio:
        bpy.data.objects.remove(fio, do_unlink=True)
