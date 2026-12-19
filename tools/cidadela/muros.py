"""CINZA E AÇO — MURALHAS e MUROS DE ARRIMO (versão 2), tirados da implantação e do terreno.

Nada de anel geométrico: as linhas saem das bordas dos platôs.

  CONTORNO     Marching Squares sobre um campo de distância assinada F(x, z) numa grade de 1 m, com
               interpolação linear nas arestas e os segmentos encadeados em polilinhas fechadas;
               depois Douglas-Peucker (tolerância controlada) para tirar o serrilhado.
  ARRIMO       a borda de cada platô (F = sdf do platô - MARGEM). Onde a terra de fora está mais
               baixa que o platô, é muro de ATERRO (desce até a terra); onde está mais alta, muro de
               CORTE (segura a encosta). Onde a diferença é pequena, não há muro (o relevo já fez o
               talude suave).
  MURALHA      a borda da UNIÃO SUAVE de todos os setores (smin com raio de fusão k): uma linha que
               abraça os platôs e fecha os vãos entre eles sem atravessar vale nenhum, porque só corre
               a poucos metros dos setores. Recortada onde um setor É o muro (adarve, torre, barbacã).
               O topo acompanha o chão de dentro; a base desce até a terra de fora.
  TORRES       nos vértices em que a muralha vira mais de VIRADA_TORRE e a cada ESPACO_TORRE no
               máximo, só onde a terra embaixo sustenta (não mais que FUNDO_MAX abaixo do chão de
               dentro) e longe de outra torre. Formas: quadrada (a maioria), redonda, poligonal.
"""
import math

import numpy as np

import relevo as RV

MARGEM_MURALHA = 4.0      # a muralha corre isto além da parede dos setores
FUSAO = 16.0              # raio da união suave: vãos menores que isto entre setores são fechados
ALTURA_CORTINA = 8.5      # o topo da cortina acima do chão de dentro
ESP_CORTINA = 2.4
PASSO_PECA = 10.0         # pedaço máximo de muro: cada um segue a terra dele
VIRADA_TORRE = 28.0       # graus
ESPACO_TORRE = 42.0
DIST_TORRES = 14.0
FUNDO_MAX = 34.0          # torre cuja base ficaria mais funda que isto abaixo do chão de dentro não sai
DP_TOL = 1.6
DELTA_ARRIMO = 1.2
ESP_ARRIMO = 3.2
DESLOC_ARRIMO = 0.7      # o muro sai isto da divisa para fora: cobre o degrau da malha de 2 m


# ---------------------------------------------------------------- marching squares
def contornos(F, x0, z0, passo):
    """Polilinhas (listas de (x, z)) da curva F = 0. F[i, j] está em (x0 + j·passo, z0 + i·passo)."""
    n, m = F.shape
    neg = F < 0
    borda = (neg[:-1, :-1] != neg[:-1, 1:]) | (neg[:-1, :-1] != neg[1:, :-1]) | (neg[:-1, :-1] != neg[1:, 1:])
    viz = {}

    def ponto(aresta):
        t, i, j = aresta
        if t == "h":      # (i, j) - (i, j+1)
            a, b = F[i, j], F[i, j + 1]
            u = a / (a - b)
            return (x0 + (j + u) * passo, z0 + i * passo)
        a, b = F[i, j], F[i + 1, j]
        u = a / (a - b)
        return (x0 + j * passo, z0 + (i + u) * passo)

    def liga(e1, e2):
        viz.setdefault(e1, []).append(e2)
        viz.setdefault(e2, []).append(e1)
    for i, j in zip(*np.nonzero(borda)):
        a, b, c, d = F[i, j], F[i, j + 1], F[i + 1, j + 1], F[i + 1, j]
        ar = []
        if (a < 0) != (b < 0): ar.append(("h", i, j))
        if (b < 0) != (c < 0): ar.append(("v", i, j + 1))
        if (d < 0) != (c < 0): ar.append(("h", i + 1, j))
        if (a < 0) != (d < 0): ar.append(("v", i, j))
        if len(ar) == 2:
            liga(ar[0], ar[1])
        elif len(ar) == 4:
            centro = (a + b + c + d) / 4
            if (centro < 0) == (a < 0):
                liga(ar[0], ar[1]); liga(ar[2], ar[3])
            else:
                liga(ar[0], ar[3]); liga(ar[1], ar[2])
    vistos = set()
    linhas = []
    for e0 in viz:
        if e0 in vistos:
            continue
        cad = [e0]
        vistos.add(e0)
        ant, cur = None, e0
        while True:
            prox = [e for e in viz[cur] if e != ant and e not in vistos]
            if not prox:
                break
            ant, cur = cur, prox[0]
            vistos.add(cur)
            cad.append(cur)
        if len(cad) > 4:
            linhas.append([ponto(e) for e in cad])
    return linhas


def douglas_peucker(pts, tol):
    if len(pts) < 3:
        return list(pts)
    a, b = np.array(pts[0]), np.array(pts[-1])
    ab = b - a
    L = np.hypot(*ab)
    P = np.array(pts)
    if L < 1e-9:
        d = np.hypot(*(P - a).T)
    else:
        d = np.abs(ab[0] * (P[:, 1] - a[1]) - ab[1] * (P[:, 0] - a[0])) / L
    k = int(np.argmax(d))
    if d[k] > tol:
        return douglas_peucker(pts[:k + 1], tol)[:-1] + douglas_peucker(pts[k:], tol)
    return [pts[0], pts[-1]]


def simplificar_fechada(pts, tol):
    if len(pts) < 8:
        return pts
    k = len(pts) // 2
    return douglas_peucker(pts[:k + 1], tol)[:-1] + douglas_peucker(pts[k:] + [pts[0]], tol)[:-1]


def area(pts):
    s = 0.0
    for (x1, z1), (x2, z2) in zip(pts, pts[1:] + pts[:1]):
        s += x1 * z2 - x2 * z1
    return s / 2


def dist_seg(p, a, b):
    ax, az = a; bx, bz = b
    vx, vz = bx - ax, bz - az
    L2 = vx * vx + vz * vz
    t = 0.0 if L2 < 1e-9 else max(0.0, min(1.0, ((p[0] - ax) * vx + (p[1] - az) * vz) / L2))
    return math.hypot(p[0] - ax - t * vx, p[1] - az - t * vz)


def perto_de_ret(p, s, m):
    return s.x0() - m <= p[0] <= s.x1() + m and s.z0() - m <= p[1] <= s.z1() + m


def campo_local(salas, m, passo=1.0, fusao=None):
    x0 = min(s.x0() for s in salas) - m - 12; x1 = max(s.x1() for s in salas) + m + 12
    z0 = min(s.z0() for s in salas) - m - 12; z1 = max(s.z1() for s in salas) + m + 12
    xs = np.arange(x0, x1 + passo, passo); zs = np.arange(z0, z1 + passo, passo)
    X, Z = np.meshgrid(xs, zs)
    F = None
    for s in salas:
        d = RV.sdf_ret(X, Z, s)
        if F is None:
            F = d
        elif fusao:
            F = RV.smin(F, d, fusao)
        else:
            F = np.minimum(F, d)
    return F - m, x0, z0, passo


def pedacos(a, b, passo=PASSO_PECA):
    L = math.dist(a, b)
    n = max(1, int(math.ceil(L / passo)))
    return [((a[0] + (b[0] - a[0]) * k / n, a[1] + (b[1] - a[1]) * k / n),
             (a[0] + (b[0] - a[0]) * (k + 1) / n, a[1] + (b[1] - a[1]) * (k + 1) / n)) for k in range(n)]


def normal_fora(a, b, horario):
    dx, dz = b[0] - a[0], b[1] - a[1]
    L = math.hypot(dx, dz) or 1.0
    nx, nz = dz / L, -dx / L
    return (nx, nz) if horario else (-nx, -nz)


def _campo(F, x0, z0, p, x, z):
    i = min(max(int(round((z - z0) / p)), 0), F.shape[0] - 1)
    j = min(max(int(round((x - x0) / p)), 0), F.shape[1] - 1)
    return float(F[i, j])


# ---------------------------------------------------------------- muralha externa
def muralha(L, H, rng):
    sal = [s for s in L.salas.values() if not s.sub and s.classe != "BRIDGE"]
    F, x0, z0, p = campo_local(sal, MARGEM_MURALHA, 1.0, FUSAO)
    linhas = contornos(F, x0, z0, p)
    linhas = [l for l in linhas if abs(area(l)) > 2000]
    poly = max(linhas, key=lambda l: abs(area(l)))
    poly = simplificar_fechada(poly, DP_TOL)
    horario = area(poly) < 0          # z para baixo: área negativa = sentido anti-horário na tela
    corta = [s for s in L.salas.values() if s.helice or (not s.sub and (s.classe in ("WALL_WALK", "TOWER", "BRIDGE")
                                                                         or s.nome == "barbaca"))]
    trechos, torres = [], []
    n = len(poly)
    for k in range(n):
        a, b = poly[k], poly[(k + 1) % n]
        nx, nz = normal_fora(a, b, horario)
        # confere o sentido no próprio campo: para fora a distância à planta cresce
        mq = ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2)
        if _campo(F, x0, z0, p, mq[0] + nx * 2.0, mq[1] + nz * 2.0) < _campo(F, x0, z0, p, mq[0] - nx * 2.0, mq[1] - nz * 2.0):
            nx, nz = -nx, -nz
        for pa, pb in pedacos(a, b):
            mid = ((pa[0] + pb[0]) / 2, (pa[1] + pb[1]) / 2)
            if any(perto_de_ret(mid, s, 7.5 if s.classe == "WALL_WALK" else (5.0 if s.helice else 3.0)) for s in corta):
                continue
            ins = [float(RV.amostrar(H, [q[0] - nx * 4.0], [q[1] - nz * 4.0])[0]) for q in (pa, mid, pb)]
            # o pé da cortina: o chão mais baixo até 6 m para fora (em escarpa o talude não pode ficar
            # pendurado sobre o vale)
            fora = [min(float(RV.amostrar(H, [q[0] + nx * dd], [q[1] + nz * dd])[0]) for dd in (1.5, 3.0, 4.5, 6.0))
                    for q in (pa, mid, pb)]
            linha = [float(RV.amostrar(H, [q[0]], [q[1]])[0]) for q in (pa, mid, pb)]
            y_in = max(ins) + RV.FOLGA
            base = min(fora + linha) - 1.5
            topo = max(y_in + ALTURA_CORTINA, base + 3.0)
            trechos.append({"a": [round(pa[0], 2), round(pa[1], 2)], "b": [round(pb[0], 2), round(pb[1], 2)],
                            "base": round(base, 2), "topo_a": round(topo, 2), "topo_b": round(topo, 2),
                            "esp": ESP_CORTINA, "fora": [round(nx, 3), round(nz, 3)]})
    # torres: nas viradas fortes e a cada ESPACO_TORRE
    cand = []
    acum = 0.0
    for k in range(n):
        a, b, c = poly[k - 1], poly[k], poly[(k + 1) % n]
        v1 = (b[0] - a[0], b[1] - a[1]); v2 = (c[0] - b[0], c[1] - b[1])
        ang = math.degrees(abs(math.atan2(v1[0] * v2[1] - v1[1] * v2[0], v1[0] * v2[0] + v1[1] * v2[1])))
        if ang > VIRADA_TORRE:
            cand.append((b, ang))
    for k in range(n):
        a, b = poly[k], poly[(k + 1) % n]
        Lk = math.dist(a, b)
        for t in np.arange(ESPACO_TORRE / 2, Lk - 8, ESPACO_TORRE):
            cand.append(((a[0] + (b[0] - a[0]) * t / Lk, a[1] + (b[1] - a[1]) * t / Lk), 0.0))
    cand.sort(key=lambda c: -c[1])
    bloqueio = [s for s in L.salas.values() if s.helice or (not s.sub and (s.classe in ("TOWER", "LOOKOUT", "BRIDGE",
                                                                                         "WALL_WALK", "STAIR", "RAMP")
                                                                          or s.nome == "barbaca"))]
    for (q, ang) in cand:
        if any(math.dist(q, (t["x"], t["z"])) < DIST_TORRES for t in torres):
            continue
        if any(perto_de_ret(q, s, 7.0) for s in bloqueio):
            continue
        # o chão de dentro: o mais alto num raio de 8 m (a torre flanqueia o platô)
        ins = max(float(RV.amostrar(H, [q[0] + dx], [q[1] + dz])[0]) for dx in (-8, 0, 8) for dz in (-8, 0, 8))
        forma = "quadrada" if rng.random() < 0.6 else ("redonda" if rng.random() < 0.55 else "poligonal")
        r = 4.6 if forma != "quadrada" else 4.2
        base = min(float(RV.amostrar(H, [q[0] + dx], [q[1] + dz])[0]) for dx in (-r, 0, r) for dz in (-r, 0, r)) - 1.5
        y_in = ins + RV.FOLGA
        if y_in - base > FUNDO_MAX:
            continue
        topo = y_in + ALTURA_CORTINA + rng.uniform(4.5, 8.0)
        torres.append({"x": round(q[0], 2), "z": round(q[1], 2), "r": r, "base": round(base, 2), "topo": round(topo, 2),
                       "forma": forma, "ruina": False, "lados": 8 if forma == "poligonal" else 0,
                       "telhado": forma == "quadrada" and rng.random() < 0.3})
    cx = sum(p_[0] for p_ in poly) / n; cz = sum(p_[1] for p_ in poly) / n
    return {"anel": 1, "poligono": [[round(x, 2), round(z, 2)] for x, z in poly], "trechos": trechos,
            "torres": torres, "centro": [round(cx, 2), round(cz, 2)]}


# ---------------------------------------------------------------- muros de arrimo dos platôs
def arrimos(L, H, grupos, anel):
    """Muros de arrimo na divisa de cada platô (a borda do platô fora da muralha e, dentro dela, a divisa
    entre socalcos). O muro fica do lado de fora da divisa e cobre o degrau vertical da malha da terra."""
    poly = anel["poligono"]
    escadas = [s for s in L.salas.values() if not s.sub and (s.classe in ("STAIR", "RAMP", "BRIDGE") or s.helice)]
    planos = [s for s in L.salas.values() if not s.sub and s.classe not in ("STAIR", "RAMP", "BRIDGE") and not s.helice]
    todos = [s for s in L.salas.values() if not s.sub or s.rampa or s.helice]   # o que aflora do subterrâneo
    xs = [p[0] for p in poly]; zs = [p[1] for p in poly]
    x0, z0 = min(xs) - 12, min(zs) - 12
    gx = np.arange(x0, max(xs) + 12, 1.0); gz = np.arange(z0, max(zs) + 12, 1.0)
    X, Z = np.meshgrid(gx, gz)
    md, rot = RV.rotulos(grupos, X, Z)
    rc = RV.recinto(L, poly, anel["centro"], X, Z, md)
    # só é socalco a célula que ficou na cota do seu platô (o limite de aterro deixa encosta natural)
    cota = {g["id"]: g["y"] - RV.FOLGA for g in grupos}
    alvo = np.vectorize(lambda k: cota.get(k, -1e9))(rot)
    Hg = RV.amostrar(H, X.ravel(), Z.ravel()).reshape(X.shape)
    rc &= np.abs(Hg - alvo) < 0.35
    r = []
    for g in grupos:
        if g.get("elevado"):
            continue
        dg = np.full(X.shape, 1e9, np.float32)
        for s in g["salas"]:
            dg = np.minimum(dg, RV.sdf_ret(X, Z, s))
        regiao = (dg < RV.MARGEM) | (rc & (rot == g["id"]))
        if not regiao.any():
            continue
        F = np.where(regiao, -0.5, 0.5)
        for lin in contornos(F, x0, z0, 1.0):
            lin = simplificar_fechada(lin, 1.1)
            if len(lin) < 3:
                continue
            horario = area(lin) < 0
            for k in range(len(lin)):
                a, b = lin[k], lin[(k + 1) % len(lin)]
                nx, nz = normal_fora(a, b, horario)
                # o sentido do contorno não é confiável num campo binário: confere na própria máscara
                mq = ((a[0] + b[0]) / 2 + nx * 1.5, (a[1] + b[1]) / 2 + nz * 1.5)
                iq, jq = int(round(mq[1] - z0)), int(round(mq[0] - x0))
                if 0 <= iq < X.shape[0] and 0 <= jq < X.shape[1] and regiao[iq, jq]:
                    nx, nz = -nx, -nz
                for pa, pb in pedacos(a, b, 8.0):
                    mid = ((pa[0] + pb[0]) / 2, (pa[1] + pb[1]) / 2)
                    # a muralha já está ali?
                    if min(dist_seg(mid, poly[i], poly[(i + 1) % len(poly)]) for i in range(len(poly))) < 2.6:
                        continue
                    fq = [(q[0] + nx * 3.0, q[1] + nz * 3.0) for q in (pa, mid, pb)]
                    fora = [min(float(RV.amostrar(H, [q[0] + nx * dd], [q[1] + nz * dd])[0]) for dd in (1.0, 2.0, 3.0))
                            for q in (pa, mid, pb)]
                    y = g["y"] - RV.FOLGA
                    # do lado de fora há outro socalco? então o degrau é dele (aterro de quem está em cima)
                    jm, im_ = int(round(fq[1][0] - x0)), int(round(fq[1][1] - z0))
                    fora_socalco = 0 <= im_ < X.shape[0] and 0 <= jm < X.shape[1] and rc[im_, jm]
                    pa = (pa[0] + nx * DESLOC_ARRIMO, pa[1] + nz * DESLOC_ARRIMO)
                    pb = (pb[0] + nx * DESLOC_ARRIMO, pb[1] + nz * DESLOC_ARRIMO)
                    # o corpo do muro (até ESP/2 para cada lado) não pode tocar setor nenhum: ali há
                    # passagem, parede ou fundação do próprio setor
                    corpo = [pa, pb, ((pa[0] + pb[0]) / 2, (pa[1] + pb[1]) / 2)]
                    corpo += [(q[0] + nx * ESP_ARRIMO / 2, q[1] + nz * ESP_ARRIMO / 2) for q in corpo[:3]]
                    corpo += [(q[0] - nx * ESP_ARRIMO / 2, q[1] - nz * ESP_ARRIMO / 2) for q in corpo[:3]]
                    # encostar na parede do setor pode; entrar nele (adarve, escada, sala) não
                    if any(perto_de_ret(q, o, -0.25) for q in corpo for o in todos):
                        continue
                    lo, hi = min(fora), max(fora)
                    if lo < y - DELTA_ARRIMO:
                        r.append({"a": [round(pa[0], 2), round(pa[1], 2)], "b": [round(pb[0], 2), round(pb[1], 2)],
                                  "base": round(lo - 1.0, 2), "topo": round(g["y"] + 0.55, 2), "tipo": "aterro", "esp": ESP_ARRIMO,
                                  "fora": [round(nx, 3), round(nz, 3)], "plato": g["id"]})
                    elif hi > y + DELTA_ARRIMO and not fora_socalco:
                        r.append({"a": [round(pa[0], 2), round(pa[1], 2)], "b": [round(pb[0], 2), round(pb[1], 2)],
                                  "base": round(min(y - 0.4, lo) - 1.0, 2), "topo": round(hi + 0.45, 2), "tipo": "corte", "esp": ESP_ARRIMO,
                                  "fora": [round(nx, 3), round(nz, 3)], "plato": g["id"]})
    return r
