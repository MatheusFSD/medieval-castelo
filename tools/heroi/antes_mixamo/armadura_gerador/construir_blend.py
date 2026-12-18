"""PASSO 2 — ajusta as peças às poses (_cache/poses.npz), gera malhas, UV e textura, e exporta:
  assets/armor/armadura.glb, armadura_detalhe.png, armadura_regioes.png
e deixa _cache/armadura.blend (herói + armadura + clipes do jogo) para conferir no Blender.

  blender -b --factory-startup --python tools/armadura/construir_blend.py
  (depois: godot --headless --path . --import)

Onde mexer: pecas.py (onde cada placa começa e acaba, folgas, quais ossos), pintar.py (rebites,
correias, lâminas), malha.py (perfil do friso das bordas). Prévia sem abrir o Blender:
  blender -b tools/armadura/_cache/armadura.blend --python tools/armadura/render_poses.py -- saida.png frente
"""
import sys, os, math
AQUI = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, AQUI)
CACHE = os.path.join(AQUI, "_cache")
import numpy as np
import bpy
import importlib, geo, pecas, ajustar, malha
for mod in (geo, pecas, ajustar, malha):
    importlib.reload(mod)
from geo import Poses, Casca
from ajustar import ajustar_tudo
from malha import construir, espelhar_malha, atlas

PROJ = os.path.dirname(os.path.dirname(AQUI))
P = Poses(os.path.join(CACHE, "poses.npz"))
prontos = ajustar_tudo(P)
malhas = []
for nome, seg in prontos.items():
    if nome.endswith("_espelho"):
        continue
    m = construir(seg)
    malhas.append(m)
    if nome.endswith("_E"):
        malhas.append(espelhar_malha(m, nome[:-2] + "_D", seg.osso[:-1] + "r"))
esc = atlas(malhas)
print("ATLAS %.0f px/m  (%.1f mm por pixel)" % (esc, 1000 / esc))
import pintar
importlib.reload(pintar)
TAM = 256
det, reg = pintar.pintar(malhas, TAM)
SAIDA = os.path.join(PROJ, "assets", "armor")
os.makedirs(SAIDA, exist_ok=True)
# cores padrão (as mesmas de Armadura.ESTILOS["aco"] em scripts/armadura.gd), só para a prévia/GLB
CORES = {0: (0.55, 0.57, 0.59), 1: (0.70, 0.55, 0.30), 2: (0.36, 0.22, 0.12), 3: (0.46, 0.13, 0.10)}
def lin(c):
    c = np.asarray(c, float)
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)
def srgb(c):
    c = np.clip(c, 0, 1)
    return np.where(c <= 0.0031308, c * 12.92, 1.055 * c ** (1 / 2.4) - 0.055)
alb = np.zeros((TAM, TAM, 3))
for i, c in CORES.items():
    alb[reg == i] = lin(c)
alb = srgb(alb * det[..., None] * 2)

def salvar_png(nome, rgb, pasta=SAIDA):
    h, w = rgb.shape[:2]
    im = bpy.data.images.new(nome, w, h, alpha=True)
    px = np.ones((h, w, 4)); px[..., :3] = rgb
    im.pixels = px[::-1].ravel()
    im.filepath_raw = os.path.join(pasta, nome)
    im.file_format = 'PNG'
    im.save()
    return im
SALVAR = []
SALVAR.append(("armadura_detalhe.png", np.repeat(det[..., None], 3, 2), SAIDA))
SALVAR.append(("armadura_regioes.png", np.repeat((reg.astype(float) * 16 / 255.0)[..., None], 3, 2), SAIDA))
# a cor padrão vai embutida no GLB (o Godot a extrai como armadura_albedo.png); só para ver o GLB solto
SALVAR.append(("albedo.png", alb, CACHE))

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=os.path.join(PROJ, "assets", "characters", "hero.glb"))
arm = next(o for o in bpy.data.objects if o.type == 'ARMATURE')
heroi = set(bpy.data.objects)
for arq in ("UAL1_Standard.glb", "UAL2_Standard.glb"):
    bpy.ops.import_scene.gltf(filepath=os.path.join(PROJ, "assets", "animations", "source", arq))
for o in list(bpy.data.objects):
    if o not in heroi:
        bpy.data.objects.remove(o, do_unlink=True)
for a in bpy.data.actions:
    a.use_fake_user = True

imagens = {nome: salvar_png(nome, rgb, pasta) for nome, rgb, pasta in SALVAR}
for nome in ("armadura_detalhe.png", "armadura_regioes.png"):
    imagens[nome].colorspace_settings.name = "Non-Color"
imagens["albedo.png"].name = "albedo"
mat = bpy.data.materials.new("Armadura")
mat.use_nodes = True
bsdf = next(n for n in mat.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
tex = mat.node_tree.nodes.new("ShaderNodeTexImage")
tex.image = imagens["albedo.png"]
tex.interpolation = 'Closest'
mat.node_tree.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
bsdf.inputs["Metallic"].default_value = 0.3
bsdf.inputs["Roughness"].default_value = 0.5

col = bpy.data.collections.new("Armadura")
bpy.context.scene.collection.children.link(col)
nomes_ossos = P.nomes
for m in malhas:
    me = bpy.data.meshes.new(m.nome)
    me.from_pydata([tuple(v) for v in m.V], [], [list(map(int, f)) for f in m.F])
    me.update()
    uvl = me.uv_layers.new(name="UVMap")
    i = 0
    for poly, uvf in zip(me.polygons, m.uv_final):
        for li, uv in zip(poly.loop_indices, uvf):
            uvl.data[li].uv = uv
    for p in me.polygons:
        p.use_smooth = True
    me.set_sharp_from_angle(angle=math.radians(48))
    me.materials.append(mat)
    ob = bpy.data.objects.new(m.nome, me)
    ob["item"] = m.item
    col.objects.link(ob)
    if m.W is not None:
        for b in np.where(m.W.sum(0) > 0)[0]:
            vg = ob.vertex_groups.new(name=nomes_ossos[b])
            for vi in np.where(m.W[:, b] > 0)[0]:
                vg.add([int(vi)], float(m.W[vi, b]), 'REPLACE')
    else:
        vg = ob.vertex_groups.new(name=m.osso)
        vg.add(list(range(len(m.V))), 1.0, 'REPLACE')
    ob.parent = arm
    mod = ob.modifiers.new("Armature", 'ARMATURE')
    mod.object = arm
    print("PECA %-16s item=%-12s osso=%-11s verts=%4d faces=%4d" % (m.nome, m.item, m.osso, len(m.V), len(m.F)))
print("TOTAL tris", sum(len(f) - 2 for m in malhas for f in m.F))
arm.animation_data_create()
arm.animation_data.action = bpy.data.actions.get("Walk_Loop")
if arm.animation_data.action and arm.animation_data.action.slots:
    arm.animation_data.action_slot = arm.animation_data.action.slots[0]
bpy.context.scene.frame_end = 32

# --- exporta só o esqueleto + armadura (sem o corpo, sem animação) -------------------------------
arm.animation_data.action = None
for pb in arm.pose.bones:
    pb.matrix_basis.identity()
bpy.ops.object.select_all(action='DESELECT')
arm.select_set(True)
for ob in col.objects:
    ob.select_set(True)
bpy.context.view_layer.objects.active = arm
destino = os.path.join(SAIDA, "armadura.glb")
bpy.ops.export_scene.gltf(filepath=destino, export_format='GLB', use_selection=True,
                          export_animations=False, export_skins=True, export_yup=True,
                          export_extras=True)
print("EXPORTADO", destino)
arm.animation_data.action = bpy.data.actions.get("Walk_Loop")
if arm.animation_data.action and arm.animation_data.action.slots:
    arm.animation_data.action_slot = arm.animation_data.action.slots[0]
bpy.ops.wm.save_as_mainfile(filepath=os.path.join(CACHE, "armadura.blend"))
print("SALVO")
