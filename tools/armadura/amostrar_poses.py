"""PASSO 1 — junta o corpo do herói (hero.glb) com as poses gravadas pelo Godot (_cache/ossos.json) e
guarda o corpo deformado + matrizes dos ossos em _cache/poses.npz (V: F x N x 3, B: F x ossos x 4 x 4,
nomes, clipes, repouso, faces, pesos). Rode de novo, com o passo 0 (exportar_poses.gd) antes, se o
hero.glb, os pesos dele ou os clipes (tools/converter_clipes.gd) mudarem.

  blender -b --factory-startup --python tools/armadura/amostrar_poses.py

Os ossos do herói são Mixamo (mixamorig:LeftArm), mas aqui dentro o gerador usa os nomes curtos com
sufixo _l/_r (upperarm_l): é o sufixo que diz qual é o par do outro lado. A tabela é a de
tools/heroi/encaixe_rio.json; construir_blend.py devolve os nomes de verdade na exportação.
"""
import bpy, numpy as np, json, os
AQUI = os.path.dirname(os.path.abspath(__file__))
PROJ = os.path.dirname(os.path.dirname(AQUI))
CACHE = os.path.join(AQUI, "_cache")
CURTO = json.load(open(os.path.join(PROJ, "tools", "heroi", "encaixe_rio.json"), encoding="utf-8"))["mixamo_para_ual"]
curto = lambda n: CURTO.get(n, n)

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=os.path.join(PROJ, "assets", "characters", "hero.glb"))
arm = next(o for o in bpy.data.objects if o.type == 'ARMATURE')
me = next(o for o in bpy.data.objects if o.type == 'MESH' and o.find_armature() == arm)
ossos = [b.name for b in arm.data.bones]
N = len(me.data.vertices)

gn = {g.index: g.name for g in me.vertex_groups}
W = np.zeros((N, len(ossos)))
for v in me.data.vertices:
    for g in v.groups:
        W[v.index, ossos.index(gn[g.group])] = g.weight
W /= W.sum(1, keepdims=True)
M = np.array(me.matrix_world)
R = np.array([v.co for v in me.data.vertices]) @ M[:3, :3].T + M[:3, 3]
faces = np.array([list(p.vertices) for p in me.data.polygons if len(p.vertices) == 3], np.int32)
rest_B = np.array([np.array(arm.matrix_world @ b.matrix_local) for b in arm.data.bones])

# A malha do herói é econômica: a canela tem um anel em cima e outro embaixo, e nada no meio. Como o
# ajuste mede PONTOS do corpo, ela é subdividida aqui (só aqui). MEIOS guarda de que dois vértices sai
# cada ponto novo: na pose ele é a média dos dois já deformados, que é a superfície que a tela mostra.
ARESTA_MAX = 0.03   # m
_, primeiro, soldado = np.unique(np.round(np.c_[R, W], 5), axis=0, return_index=True, return_inverse=True)
soldado = soldado.ravel()
R, W, faces = R[primeiro], W[primeiro], soldado[faces]
MEIOS = []
for _ in range(4):
    novas, meio = [], {}
    pos = list(R)
    def do_meio(a, b):
        k = (min(a, b), max(a, b))
        if k not in meio:
            meio[k] = len(pos)
            pos.append((R[a] + R[b]) / 2)
        return meio[k]
    for a, b, c in faces:
        if max(np.linalg.norm(R[a] - R[b]), np.linalg.norm(R[b] - R[c]), np.linalg.norm(R[c] - R[a])) <= ARESTA_MAX:
            novas.append((a, b, c))
            continue
        ab, bc, ca = do_meio(a, b), do_meio(b, c), do_meio(c, a)
        novas += [(a, ab, ca), (ab, b, bc), (ca, bc, c), (ab, bc, ca)]
    if not meio:
        break
    pares = np.array(list(meio.keys()))
    MEIOS.append(pares)
    R, W = np.array(pos), np.concatenate([W, (W[pares[:, 0]] + W[pares[:, 1]]) / 2])
    faces = np.array(novas, np.int32)
N0 = len(primeiro)

def subdividir(v):
    for pares in MEIOS:
        v = np.concatenate([v, (v[pares[:, 0]] + v[pares[:, 1]]) / 2])
    return v

dados = json.load(open(os.path.join(CACHE, "ossos.json"), encoding="utf-8"))
ordem = [dados["ossos"].index(n.replace(":", "_")) for n in ossos]
C = np.array([[1, 0, 0, 0], [0, 0, -1, 0], [0, 1, 0, 0], [0, 0, 0, 1.0]])   # Y para cima -> Z para cima
V, B, CL = [R], [rest_B], ["repouso"]
for pose in dados["poses"]:
    D = np.tile(np.eye(4), (len(dados["ossos"]), 1, 1))
    D[:, :3] = np.array(pose["m"]).reshape(-1, 3, 4)
    D = C @ D[ordem] @ C.T
    B.append(D @ rest_B)
    S = np.einsum('nb,bij->nij', W[:N0], D)
    V.append(subdividir(np.einsum('nij,nj->ni', S[:, :3, :3], R[:N0]) + S[:, :3, 3]))
    CL.append(pose["clipe"])
np.savez_compressed(os.path.join(CACHE, "poses.npz"), V=np.array(V, np.float32), B=np.array(B, np.float32),
    clipes=np.array(CL), nomes=np.array([curto(n) for n in ossos]), repouso=R.astype(np.float32), faces=faces,
    W=W.astype(np.float32), rest_B=rest_B.astype(np.float32))
print("SALVO", len(V), "poses,", N0, "vértices no corpo,", len(R), "pontos medidos")
