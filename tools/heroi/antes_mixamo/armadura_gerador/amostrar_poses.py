"""PASSO 1 — amostra as poses de todos os clipes que o jogo usa e guarda o corpo deformado + matrizes
dos ossos em _cache/poses.npz (V: F x N x 3, B: F x ossos x 4 x 4, nomes, clipes, repouso, faces, pesos).
Rode de novo se o hero.glb, os pesos dele ou a lista de clipes (tools/extract_clips.gd) mudarem.

  blender -b --factory-startup --python tools/armadura/amostrar_poses.py
"""
import bpy, numpy as np, math, mathutils, os
AQUI = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.dirname(os.path.dirname(AQUI))
CACHE = os.path.join(AQUI, "_cache")
os.makedirs(CACHE, exist_ok=True)
bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=os.path.join(PROJ, "assets", "characters", "hero.glb"))
arm = next(o for o in bpy.data.objects if o.type == 'ARMATURE')
me = next(o for o in bpy.data.objects if o.type == 'MESH' and o.find_armature() == arm)
heroi = set(bpy.data.objects)
CLIPES = {
    "UAL1_Standard.glb": ["Idle_Loop", "Walk_Loop", "Jog_Fwd_Loop", "Sprint_Loop", "Roll",
        "Hit_Chest", "Hit_Head", "Death01", "Punch_Jab", "Sword_Idle", "Sword_Attack"],
    "UAL2_Standard.glb": ["Sword_Regular_A", "Sword_Regular_B", "Sword_Regular_C", "Sword_Heavy_Combo",
        "Sword_Block", "Sword_Dash", "Idle_Shield_Loop", "Shield_OneShot", "Shield_Dash",
        "Idle_Shield_Break", "Hit_Knockback", "LayToIdle"],
}
acoes = {}
for arq, nomes in CLIPES.items():
    antes = set(bpy.data.actions)
    bpy.ops.import_scene.gltf(filepath=os.path.join(PROJ, "assets", "animations", "source", arq))
    for a in set(bpy.data.actions) - antes:
        base = a.name.split("|")[-1]
        for n in nomes:
            if base == n or a.name == n or base.startswith(n + ".") or a.name.startswith(n + "."):
                acoes.setdefault(n, a)
for o in list(bpy.data.objects):
    if o not in heroi:
        bpy.data.objects.remove(o, do_unlink=True)
print("ACOES", sorted(acoes), "faltam", [n for l in CLIPES.values() for n in l if n not in acoes])

nomes_ossos = [b.name for b in arm.data.bones]
N = len(me.data.vertices)
dg = bpy.context.evaluated_depsgraph_get()
cena = bpy.context.scene
arm.animation_data_create()
V, B, CL = [], [], []

def capturar(rotulo):
    dg.update()
    ev = me.evaluated_get(dg)
    m = ev.to_mesh()
    co = np.empty(N * 3, np.float32)
    m.vertices.foreach_get("co", co)
    ev.to_mesh_clear()
    V.append((np.array(me.matrix_world, np.float32)[:3, :3] @ co.reshape(-1, 3).T).T + np.array(me.matrix_world, np.float32)[:3, 3])
    B.append(np.array([np.array(arm.matrix_world @ pb.matrix) for pb in arm.pose.bones], np.float32))
    CL.append(rotulo)

# torção da cintura do jogador (player.gd): pelve gira +a em torno do "cima", coluna devolve -a dividido
PARTILHA = {"spine_01": 0.3, "spine_02": 0.35, "spine_03": 0.35}
def torcer(a):
    up = mathutils.Vector((0, 0, 1))
    for nome, fr in [("pelvis", 1.0)] + [(k, -v) for k, v in PARTILHA.items()]:
        pb = arm.pose.bones[nome]
        M = pb.matrix.copy()
        R = mathutils.Matrix.Rotation(a * fr, 4, up)
        cabeca = M.translation.copy()
        M2 = R @ M
        M2.translation = cabeca
        pb.matrix = M2
        bpy.context.view_layer.update()

capturar("repouso")  # sem ação = pose de repouso (T)
for nome, a in sorted(acoes.items()):
    arm.animation_data.action = a
    if a.slots:
        arm.animation_data.action_slot = a.slots[0]
    f0, f1 = (int(x) for x in a.frame_range)
    for f in range(f0, f1 + 1, 2):
        cena.frame_set(f)
        capturar(nome)
        if nome in ("Walk_Loop", "Idle_Shield_Loop", "Jog_Fwd_Loop") and f % 6 == 0:
            for ang in (-1.6, -0.8, 0.8, 1.6):
                cena.frame_set(f)
                torcer(ang)
                capturar(nome + "+torcao")
    print("CLIPE", nome, f0, f1)

gn = {g.index: g.name for g in me.vertex_groups}
W = np.zeros((N, len(nomes_ossos)), np.float32)
for v in me.data.vertices:
    for g in v.groups:
        W[v.index, nomes_ossos.index(gn[g.group])] = g.weight
faces = np.array([list(p.vertices) for p in me.data.polygons if len(p.vertices) == 3], np.int32)
repouso = np.array([v.co for v in me.data.vertices], np.float32)
rest_B = np.array([np.array(arm.matrix_world @ b.matrix_local) for b in arm.data.bones], np.float32)
# regiões do mapa (cor do camponês) por vértice, para saber o que é cabelo/rosto
np.savez_compressed(os.path.join(CACHE, "poses.npz"), V=np.array(V), B=np.array(B), clipes=np.array(CL),
    nomes=np.array(nomes_ossos), repouso=repouso, faces=faces, W=W, rest_B=rest_B)
print("SALVO", len(V), "poses")
