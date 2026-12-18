"""Renderiza uma folha de poses do armadura.blend (Workbench, segundo plano).
Uso: blender -b armadura.blend --python render_poses.py -- saida.png [vista]"""
import bpy, sys, os, math, mathutils
import numpy as np
argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
saida = argv[0] if argv else os.path.join(os.path.dirname(bpy.data.filepath), "poses.png")
vista = argv[1] if len(argv) > 1 else "frente"
POSES = [("Idle_Shield_Loop", 20), ("Walk_Loop", 8), ("Sprint_Loop", 6), ("Sword_Regular_A", 6),
         ("Sword_Regular_C", 24), ("Sword_Heavy_Combo", 60), ("Roll", 14), ("Idle_Loop", 0)]
if len(argv) > 2 and argv[2]:
    POSES = [(p.split(":")[0], int(p.split(":")[1])) for p in argv[2].split(",")]
ESCALA = float(argv[3]) if len(argv) > 3 else 2.1
ALTURA = float(argv[4]) if len(argv) > 4 else 0.95
sc = bpy.context.scene
sc.render.engine = 'BLENDER_WORKBENCH'
sc.display.shading.light = 'STUDIO'
sc.display.shading.color_type = 'MATERIAL'
sc.display.shading.show_cavity = True
sc.render.resolution_x, sc.render.resolution_y = 360, 560
sc.render.film_transparent = False
sc.world = sc.world or bpy.data.worlds.new("W")
arm = bpy.data.objects["RioRig"]
for o in bpy.data.objects:
    if o.name.startswith("Icosphere"):
        o.hide_render = True
    if len(argv) > 5 and argv[5] == "sem_corpo" and o.name == "hero":
        o.hide_render = True
cam_d = bpy.data.cameras.new("cam"); cam_d.type = 'ORTHO'; cam_d.ortho_scale = ESCALA
cam = bpy.data.objects.new("cam", cam_d); sc.collection.objects.link(cam); sc.camera = cam
angulos = {"frente": -25, "costas": 160, "lado": 90, "cima": -45, "reto": 0}
if vista.startswith("mix"):
    VISTAS = ["reto", "frente", "lado", "costas"]
else:
    VISTAS = None
imgs = []
if VISTAS:
    POSES = [(POSES[0][0], POSES[0][1], v) for v in VISTAS] + [(a, f, "frente") for a, f in POSES[1:]]
else:
    POSES = [(a, f, vista) for a, f in POSES]
for acao, f, vista in POSES:
    a = bpy.data.actions.get(acao)
    arm.animation_data.action = a
    if a.slots:
        arm.animation_data.action_slot = a.slots[0]
    sc.frame_set(f)
    alvo = arm.matrix_world @ arm.pose.bones["pelvis"].head
    alvo = mathutils.Vector((alvo.x, alvo.y, ALTURA))
    yaw = math.radians(angulos[vista])
    elev = math.radians(35 if vista == "cima" else 12)
    d = mathutils.Vector((math.sin(yaw) * math.cos(elev), -math.cos(yaw) * math.cos(elev), math.sin(elev)))
    cam.location = alvo + d * 6
    cam.rotation_euler = (-d).to_track_quat('-Z', 'Y').to_euler()
    sc.render.filepath = os.path.join(os.path.dirname(saida), "_tmp_%s_%d_%s.png" % (acao, f, vista))
    bpy.ops.render.render(write_still=True)
    im = bpy.data.images.load(sc.render.filepath)
    px = np.array(im.pixels[:]).reshape(im.size[1], im.size[0], 4)[::-1]
    imgs.append(px)
    bpy.data.images.remove(im)
    os.remove(sc.render.filepath)
lin = 4
linhas = [np.concatenate(imgs[i:i + lin] + [np.zeros_like(imgs[0])] * (lin - len(imgs[i:i + lin])), 1)
          for i in range(0, len(imgs), lin)]
folha = np.concatenate(linhas, 0)
h, w = folha.shape[:2]
out = bpy.data.images.new("folha", w, h, alpha=True)
out.pixels = folha[::-1].ravel()
out.filepath_raw = saida
out.file_format = 'PNG'
out.save()
print("FOLHA", saida)
