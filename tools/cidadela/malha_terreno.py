#!/usr/bin/env python3
"""A malha VISUAL da montanha: triangulação adaptativa (RTIN — right-triangulated irregular network)
sobre assets/cidadela/terreno_2m.bin. Depois de cidadela.py:   python3 tools/cidadela/malha_terreno.py

RTIN: cada triângulo retângulo se parte no meio da hipotenusa em dois filhos iguais. O erro de um
ponto médio é o quanto a altura real foge da interpolação da hipotenusa, e sobe para os pais
(max dos filhos): se um filho precisa partir, o pai também parte. É isso que torna a malha sem
rachadura — os dois triângulos que dividem uma hipotenusa decidem pelo MESMO ponto médio.

A tolerância varia com a distância à cidadela (0,15 m no miolo, vários metros nas serras). Para
continuar sem rachadura com tolerância variável, ela desce para os pais como MÍNIMO dos filhos:
um pai nunca é mais tolerante que um filho dele.

Sai tools/cidadela/_terreno_malha.npz (vértices, triângulos, oclusão, bloco), que
tools/cidadela/massas.py lê no Blender.
"""
import json
import math
import os
import time

import numpy as np

AQUI = os.path.dirname(os.path.abspath(__file__))
PROJETO = os.path.abspath(os.path.join(AQUI, "..", ".."))
DOC = json.load(open(os.path.join(PROJETO, "assets", "cidadela", "cidadela.json"), encoding="utf-8"))
T = DOC["terreno"]
N = T["n"]
S = N - 1
X0, Z0, P = T["x0"], T["z0"], T["passo"]
H = np.fromfile(os.path.join(PROJETO, "assets", "cidadela", T["visual"]), dtype=np.float32).reshape(N, N)

# tolerância (m) por distância à caixa da cidadela
TOL_PERTO, TOL_LONGE = 0.15, 3.5
D_PERTO, D_LONGE = 120.0, 900.0
BLOCOS = 8                      # 8 x 8 blocos de 250 m (culling por bloco)


def tolerancia():
    xs = X0 + np.arange(N) * P
    zs = Z0 + np.arange(N) * P
    Xg, Zg = np.meshgrid(xs, zs)
    sal = DOC["setores"]
    x0 = min(s["x"] - s["w"] / 2 for s in sal); x1 = max(s["x"] + s["w"] / 2 for s in sal)
    z0 = min(s["z"] - s["d"] / 2 for s in sal); z1 = max(s["z"] + s["d"] / 2 for s in sal)
    dx = np.maximum(np.maximum(x0 - Xg, Xg - x1), 0)
    dz = np.maximum(np.maximum(z0 - Zg, Zg - z1), 0)
    d = np.sqrt(dx * dx + dz * dz)
    t = np.clip((d - D_PERTO) / (D_LONGE - D_PERTO), 0, 1)
    tol = TOL_PERTO + (TOL_LONGE - TOL_PERTO) * t * t
    # em volta dos FUROS (túnel e poço de escada) a malha vai na resolução máxima: a borda do furo
    # fica justa no retângulo, em vez de um triângulo grande comer o chão em volta
    for f in T.get("furos", []):
        dentro = (Xg > f[0] - 4) & (Xg < f[2] + 4) & (Zg > f[1] - 4) & (Zg < f[3] + 4)
        tol[dentro] = -1.0
    return tol.astype(np.float32).ravel()


def niveis():
    """Todos os triângulos divisíveis, nível a nível: (a, b, c) com o ângulo reto em c."""
    a = np.array([[0, 0], [S, S]]); b = np.array([[S, S], [0, 0]]); c = np.array([[S, 0], [0, S]])
    lv = []
    while True:
        h = b - a
        if np.abs(h).max() < 2 or (np.abs(h[0]) % 2).any():
            break
        lv.append((a, b, c))
        m = (a + b) // 2
        a, b, c = np.concatenate([c, b]), np.concatenate([a, c]), np.concatenate([m, m])
    return lv


def idx(p):
    return p[:, 1] * N + p[:, 0]


def main():
    t0 = time.time()
    hv = H.ravel()
    tol = tolerancia()
    lv = niveis()
    erro = np.zeros(N * N, np.float32)
    # de baixo para cima: erro e tolerância sobem para os pais
    for k in range(len(lv) - 1, -1, -1):
        a, b, c = lv[k]
        m = (a + b) // 2
        im = idx(m)
        e = np.abs(hv[im] - 0.5 * (hv[idx(a)] + hv[idx(b)]))
        if k < len(lv) - 1:
            f1 = idx((c + a) // 2); f2 = idx((b + c) // 2)
            e = np.maximum(e, np.maximum(erro[f1], erro[f2]))
            tl = np.minimum(tol[im], np.minimum(tol[f1], tol[f2]))
            np.minimum.at(tol, im, tl)
        np.maximum.at(erro, im, e)
    # de cima para baixo: parte onde o erro passa a tolerância
    finais = []
    ativos = np.ones(2, bool)
    for k, (a, b, c) in enumerate(lv):
        if k > 0:
            pa, pb, pc = lv[k - 1]
            # os filhos do nível anterior que partiram
            pass
        im = idx((a + b) // 2)
        parte = ativos & (erro[im] > tol[im])
        fica = ativos & ~parte
        finais.append(np.stack([idx(a[fica]), idx(b[fica]), idx(c[fica])], 1))
        if k == len(lv) - 1:
            m = (a + b) // 2
            s_ = parte
            finais.append(np.stack([idx(c[s_]), idx(a[s_]), idx(m[s_])], 1))
            finais.append(np.stack([idx(b[s_]), idx(c[s_]), idx(m[s_])], 1))
        else:
            ativos = np.concatenate([parte, parte])
    tris = np.concatenate(finais)
    # os furos: fora os triângulos com o centro dentro de um túnel ou poço (a terra não o atravessa)
    if T.get("furos"):
        gi, gj = tris // N, tris % N
        cx = X0 + gj.mean(1) * P
        cz = Z0 + gi.mean(1) * P
        tira = np.zeros(len(tris), bool)
        for f in T["furos"]:
            tira |= (cx > f[0]) & (cx < f[2]) & (cz > f[1]) & (cz < f[3])
        tris = tris[~tira]
    usados, inv = np.unique(tris.ravel(), return_inverse=True)
    tris = inv.reshape(-1, 3).astype(np.int32)
    gi, gj = usados // N, usados % N
    v = np.stack([X0 + gj * P, hv[usados], Z0 + gi * P], 1).astype(np.float32)
    # oclusão barata: quanto o ponto está abaixo da média dos vizinhos (vale, fenda) escurece
    k = 7
    cs = np.cumsum(np.cumsum(np.pad(H, ((k + 1, k), (k + 1, k)), mode="edge"), 0), 1)
    media = (cs[2 * k + 1:, 2 * k + 1:] - cs[:-2 * k - 1, 2 * k + 1:] - cs[2 * k + 1:, :-2 * k - 1]
             + cs[:-2 * k - 1, :-2 * k - 1]) / (2 * k + 1) ** 2
    ao = np.clip(1.0 - (media.ravel()[usados] - hv[usados]) / 5.0, 0.35, 1.0).astype(np.float32)
    cen = v[tris].mean(1)
    bx = np.clip(((cen[:, 0] - X0) / (S * P) * BLOCOS).astype(int), 0, BLOCOS - 1)
    bz = np.clip(((cen[:, 2] - Z0) / (S * P) * BLOCOS).astype(int), 0, BLOCOS - 1)
    bloco = (bz * BLOCOS + bx).astype(np.int16)
    np.savez_compressed(os.path.join(AQUI, "_terreno_malha.npz"), v=v, t=tris, ao=ao, bloco=bloco)
    print("RTIN: %d níveis, %d vértices, %d triângulos (grade cheia teria %d), %.1f s"
          % (len(lv), len(v), len(tris), 2 * S * S, time.time() - t0))
    por = np.bincount(bloco, minlength=BLOCOS * BLOCOS)
    print("triângulos por bloco: min %d, máx %d" % (por.min(), por.max()))


if __name__ == "__main__":
    main()
