"""CINZA E AÇO — as MASSAS da cidadela no Blender (roda depois de tools/arquitetura/castelo.py, no
mesmo namespace, pelo MCP; ver tools/cidadela/LEIAME e docs/cidadela.md).

O que castelo.py não faz e este faz, lendo assets/cidadela/cidadela.json:
  muralha_1..3   cortinas dos três anéis de Fourier (trechos já recortados nos portões), com
                 adarve, parapeito, merlões e talude; colisão por caixas giradas e inclinadas
  torres_1..3    torres de flanco nas quinas e por comprimento de arco (kit.torre_redonda); a
                 arruinada; o par do Portão Monumental e o do Portão Interno
  menagem        a casca da Torre de Menagem em volta da pilha torre_base..terraço, com torreões
  campanario     a torre sineira da capela (marco)
  ponte_arcos    pilares e arcos da ponte sobre o desfiladeiro (marco)
  <setor>        as ESCADAS HELICOIDAIS dos setores `logico`: x = cx + r cos θ, z = cz + r sin θ,
                 y = base + passo·θ/2π, com o passo ajustado para Blondel (2e + g = 0,63) e para
                 a volta cair exatamente na porta de cima; casca com vãos nas portas
  Terreno        a montanha (malha RTIN de _terreno_malha.npz) em blocos, e o anel do horizonte —
                 exportados à parte para assets/cidadela/terreno/terreno.glb

Variáveis que quem chama pode pôr no namespace: EXPORTAR (True), RENDER (pasta ou None).
"""
import json
import math
import os
import random

import numpy as np

_CID = os.path.join(PROJETO, "tools", "cidadela")
CID = json.load(open(os.path.join(PROJETO, "assets", "cidadela", "cidadela.json"), encoding="utf-8"))
SALAS = {s["nome"]: s for s in CID["setores"]}
_T = CID["terreno"]
_HT = np.fromfile(os.path.join(PROJETO, "assets", "cidadela", _T["visual"]), dtype=np.float32).reshape(_T["n"], _T["n"])
RNG = random.Random(1207)

BLONDEL = 0.63          # 2 espelhos + 1 piso (m)
ESPELHO = 0.17
MENAGEM_FOLGA_DEGRAU = 3.0   # a casca que passa do terraço mais que isto desce em degrau (telhado de pedra)
MENAGEM_DEGRAU = 16.0        # altura desse telhado acima do piso mais alto das salas por baixo dele
MERLAO, SETEIRA = 1.0, 0.75


def terra(x, z):
    n, p = _T["n"], _T["passo"]
    fx = min(max((x - _T["x0"]) / p, 0), n - 1.001)
    fz = min(max((z - _T["z0"]) / p, 0), n - 1.001)
    j, i = int(fx), int(fz)
    tx, tz = fx - j, fz - i
    H = _HT
    return float((H[i, j] * (1 - tx) + H[i, j + 1] * tx) * (1 - tz) + (H[i + 1, j] * (1 - tx) + H[i + 1, j + 1] * tx) * tz)


def ret(s):
    return s["x"] - s["w"] / 2, s["x"] + s["w"] / 2, s["z"] - s["d"] / 2, s["z"] + s["d"] / 2


def col_q(setor, centro, tam, giro, ang):
    """Caixa girada em Y (giro) e inclinada no eixo Z local (ang): ver ArquiteturaCastelo."""
    COLISOES.append({"setor": setor, "tipo": "caixa", "pos": list(centro), "tam": list(tam), "giro": giro,
                     "eixo": "q", "ang": ang})


def quad_strip(m, a, b, c, d, n):
    m.face([a, b, c, d], n)


# ------------------------------------------------------------------ CORTINAS
def cortina(anel, tr, centro):
    nome = "muralha_%d" % anel
    mp = malha(nome, "casca", "parede")
    mt = malha(nome, "detalhe", "granito")
    ax, az = tr["a"]; bx, bz = tr["b"]
    L = math.hypot(bx - ax, bz - az)
    if L < 1.0:
        return
    ux, uz = (bx - ax) / L, (bz - az) / L
    wx, wz = -uz, ux
    # o "fora" é o lado longe do centro do anel
    mx, mz = (ax + bx) / 2, (az + bz) / 2
    if (mx + wx - centro[0]) ** 2 + (mz + wz - centro[1]) ** 2 < (mx - centro[0]) ** 2 + (mz - centro[1]) ** 2:
        wx, wz = -wx, -wz
    e = tr["esp"]
    base = tr["base"]
    ta, tb = tr["topo_a"], tr["topo_b"]

    def P(u, y, w):
        return (ax + ux * u + wx * w, y, az + uz * u + wz * w)

    def topo(u):
        return ta + (tb - ta) * u / L
    for sgn in (1, -1):        # faces de fora e de dentro
        w = sgn * e / 2
        pts = [P(0, base, w), P(L, base, w), P(L, tb, w), P(0, ta, w)]
        mp.face(pts if sgn > 0 else pts[::-1], (wx * sgn, 0, wz * sgn))
    # o adarve (topo inclinado) e as pontas
    mt.face([P(0, ta, -e / 2), P(L, tb, -e / 2), P(L, tb, e / 2), P(0, ta, e / 2)], (0, 1, 0))
    for u, s_ in ((0, -1), (L, 1)):
        t_ = topo(u)
        pts = [P(u, base, -e / 2), P(u, base, e / 2), P(u, t_, e / 2), P(u, t_, -e / 2)]
        mp.face(pts if s_ > 0 else pts[::-1], (ux * s_, 0, uz * s_))
    # talude no pé, do lado de fora
    tal = min(5.0, (min(ta, tb) - base) * 0.3)
    mp.g = 0.5
    mp.face([P(0, base, e / 2 + 1.4), P(L, base, e / 2 + 1.4), P(L, base + tal, e / 2), P(0, base + tal, e / 2)],
            (wx, 0.5, wz))
    mp.g = 1.0
    # parapeito de fora com merlões em degraus (o adarve sobe a encosta em lances)
    n = max(1, int(L / (MERLAO + SETEIRA)))
    passo = L / n
    mp.b = 0.8
    for i in range(n):
        u = (i + 0.5) * passo
        y = topo(u)
        caixa(mp, P(u, y + 0.45, e / 2 - 0.28), (passo, 0.9, 0.55), giro=-math.atan2(uz, ux))
        caixa(mp, P(u - passo * 0.18, y + 1.45, e / 2 - 0.28), (MERLAO * 0.95, 1.1, 0.55), giro=-math.atan2(uz, ux))
        caixa(mt, P(u, y + 0.3, -e / 2 + 0.22), (passo, 0.6, 0.44), giro=-math.atan2(uz, ux))
    mp.b = 0.0
    # colisão: corpo reto até o topo mais baixo, laje do adarve inclinada, parapeitos
    giro = -math.atan2(uz, ux)
    ymin = min(ta, tb)
    COLISOES.append({"setor": nome, "tipo": "caixa", "pos": [mx, (base + ymin) / 2, mz], "tam": [L, ymin - base, e],
                     "giro": giro, "eixo": "", "ang": 0.0})
    ang = math.atan2(tb - ta, L)
    comp = math.hypot(L, tb - ta)
    col_q(nome, (mx, (ta + tb) / 2 - 0.25, mz), (comp, 0.5, e), giro, ang)
    for w, h in ((e / 2 - 0.28, 2.0), (-e / 2 + 0.22, 0.6)):
        c = P(L / 2, (ta + tb) / 2 + h / 2, w)
        col_q(nome, c, (comp, h, 0.5), giro, ang)


def torres_aneis():
    for an in CID["muralhas"]:
        nome = "torres_%d" % an["anel"]
        mp = malha(nome, "casca", "parede")
        mt = malha(nome, "detalhe", "granito")
        ml = malha(nome, "detalhe", "vidro")
        ma = malha(nome, "casca", "ardosia")
        for t in an["torres"]:
            if t["ruina"]:
                torre_ruina(mp, mt, t)
            else:
                torre_redonda(mp, mt, ml, ma, t["x"], t["z"], t["r"], t["base"], t["topo"], 16,
                              cone=an["anel"] == 3 or RNG.random() < 0.25)
            COLISOES.append({"setor": nome, "tipo": "cilindro", "pos": [t["x"], (t["base"] + t["topo"]) / 2, t["z"]],
                             "raio": t["r"] + 0.3, "altura": t["topo"] - t["base"]})


def torre_ruina(mp, mt, t):
    """A torre arruinada: o fuste para no meio, a borda quebra em dentes irregulares e o entulho
    escorre pela encosta."""
    cx, cz, r = t["x"], t["z"], t["r"]
    cilindro(mp, (cx, 0, cz), r + 0.9, t["base"], t["base"] + 3.5, lados=16, raio_topo=r, tampa=False)
    cilindro(mp, (cx, 0, cz), r, t["base"] + 3.5, t["topo"], lados=16, tampa=False)
    cilindro(mp, (cx, 0, cz), r - 1.2, t["base"] + 3.5, t["topo"], lados=16, tampa=False)
    for i in range(16):
        a = 2 * math.pi * (i + 0.5) / 16
        h = RNG.uniform(0.0, 6.0) * (1 if i % 5 else 0.2)
        if h > 0.4:
            caixa(mp, (cx + (r - 0.6) * math.cos(a), t["topo"] + h / 2, cz + (r - 0.6) * math.sin(a)),
                  (2 * math.pi * r / 16 * 1.05, h, 1.2), giro=-a + math.pi / 2)
    for k in range(14):
        a = RNG.uniform(0, 2 * math.pi)
        d = RNG.uniform(r + 1.0, r + 7.0)
        x, z = cx + d * math.cos(a), cz + d * math.sin(a)
        s = RNG.uniform(0.5, 1.6)
        caixa(mt, (x, terra(x, z) + s * 0.3, z), (s * 1.4, s, s), giro=RNG.uniform(0, 3))


def portoes_monumentais():
    """O par de torres que flanqueia a barbacã (Portão Monumental) e o do Portão Interno."""
    for setor, r, alto in (("barbaca", 6.5, 26.0), ("portao_interno", 5.5, 24.0)):
        s = SALAS[setor]
        x0, x1, z0, z1 = ret(s)
        nome = "portao_" + setor
        mp = malha(nome, "casca", "parede")
        mt = malha(nome, "detalhe", "granito")
        ml = malha(nome, "detalhe", "vidro")
        ma = malha(nome, "casca", "ardosia")
        for x in (x0 - r + 0.6, x1 + r - 0.6):
            z = z1 - r - 0.5
            base = min(terra(x + dx, z + dz) for dx in (-r, 0, r) for dz in (-r, 0, r)) - 2.0
            torre_redonda(mp, mt, ml, ma, x, z, r, base, s["piso"] + alto, 20, cone=setor == "portao_interno")
            COLISOES.append({"setor": nome, "tipo": "cilindro", "pos": [x, (base + s["piso"] + alto) / 2, z],
                             "raio": r + 0.3, "altura": s["piso"] + alto - base})


# ------------------------------------------------------------------ MENAGEM, CAMPANÁRIO, PONTE
def menagem():
    """A casca da Torre de Menagem: uma massa só em volta da pilha de setores do castelo de cima
    (torre_base, as duas escadas, patamar, a escada da menagem, o terraço no alto), com quatro
    torreões nas quinas que passam do terraço e mata-cães no coroamento."""
    nomes = ["torre_base", "escada_t1", "patamar", "escada_t2", "escada_menagem", "terraco_menagem"]
    rs = [ret(SALAS[n]) for n in nomes]
    x0 = min(r[0] for r in rs) - 1.6; x1 = max(r[1] for r in rs) + 1.6
    z0 = min(r[2] for r in rs) - 1.6; z1 = max(r[3] for r in rs) + 1.6
    topo = SALAS["terraco_menagem"]["piso"] - 0.55
    base = min(terra(x, z) for x in np.linspace(x0, x1, 8) for z in np.linspace(z0, z1, 8)) - 3.0
    mp = malha("menagem", "casca", "parede")
    mt = malha("menagem", "detalhe", "granito")
    ml = malha("menagem", "detalhe", "vidro")
    ma = malha("menagem", "casca", "ardosia")
    e = 2.4
    ante = SALAS["antecamara"]   # o trecho sul encosta na antecâmara: a casca só desce até o telhado dela
    # A casca em DEGRAUS. A casca inteira na cota do terraço passava 21 m ao sul e 17 m a leste
    # dele: do Alto da Menagem só se via o coroamento da própria torre, não a cidade. Onde a casca
    # passa do terraço em mais de MENAGEM_FOLGA_DEGRAU, aquela faixa desce para um telhado de pedra
    # logo acima das salas de baixo (MENAGEM_DEGRAU acima do piso mais alto delas); em volta do
    # terraço a torre continua subindo até o topo — o donjon por cima do corpo da menagem.
    tx0, tx1, tz0, tz1 = ret(SALAS["terraco_menagem"])
    tx0 -= 1.6; tx1 += 1.6; tz0 -= 1.6; tz1 += 1.6

    def alto(n):
        q = SALAS[n]
        return max(q["piso"], q.get("rampa", {}).get("para", q["piso"]) if q.get("rampa") else q["piso"])

    def degrau_faixa(fx0, fx1, fz0, fz1):
        hs = [alto(n) for n in nomes + ["antecamara"] if n not in ("escada_menagem", "terraco_menagem")
              and not (ret(SALAS[n])[1] < fx0 or ret(SALAS[n])[0] > fx1 or ret(SALAS[n])[3] < fz0
                       or ret(SALAS[n])[2] > fz1)]
        if not hs:   # faixa sem sala por baixo (só a escada helicoidal): a altura do corpo da menagem
            hs = [alto(n) for n in nomes if n not in ("escada_menagem", "terraco_menagem")]
        return min(topo, max(hs) + MENAGEM_DEGRAU)

    faixas = []   # (x0, x1, z0, z1, cota do telhado)
    if x1 - tx1 > MENAGEM_FOLGA_DEGRAU:
        faixas.append((tx1, x1, z0, z1, degrau_faixa(tx1, x1, z0, z1)))
    if z1 - tz1 > MENAGEM_FOLGA_DEGRAU:
        faixas.append((x0, x1, tz1, z1, degrau_faixa(x0, x1, tz1, z1)))
    if tx0 - x0 > MENAGEM_FOLGA_DEGRAU:
        faixas.append((x0, tx0, z0, z1, degrau_faixa(x0, tx0, z0, z1)))
    if tz0 - z0 > MENAGEM_FOLGA_DEGRAU:
        faixas.append((x0, x1, z0, tz0, degrau_faixa(x0, x1, z0, tz0)))

    def topo_em(x, z):
        hs = [f[4] for f in faixas if f[0] - 0.01 <= x <= f[1] + 0.01 and f[2] - 0.01 <= z <= f[3] + 0.01]
        return min(hs) if hs else topo

    for (px0, pz0, px1, pz1, nx, nz) in ((x0, z0, x1, z0, 0, -1), (x1, z0, x1, z1, 1, 0), (x1, z1, x0, z1, 0, 1),
                                         (x0, z1, x0, z0, -1, 0)):
        b = base
        if nz == 1:
            b = max(base, ante["piso"] + 12.0)
        L = math.hypot(px1 - px0, pz1 - pz0)
        u = (px1 - px0) / L, (pz1 - pz0) / L
        q = Quadro((px0, 0, pz0), (u[0], 0, u[1]), (nx, 0, nz))
        # cortes do lado nas divisas das faixas: cada pedaço tem uma altura só
        cortes = {0.0, L}
        for v in (tx0, tx1) if nz else (tz0, tz1):
            t = (v - (px0 if nz else pz0)) / ((px1 - px0) if nz else (pz1 - pz0))
            if 0.0 < t < 1.0:
                cortes.add(t * L)
        cortes = sorted(cortes)
        for a0, a1 in zip(cortes, cortes[1:]):
            m = (a0 + a1) / 2
            tp = topo_em(px0 + u[0] * m - nx * 0.5, pz0 + u[1] * m - nz * 0.5)
            comp = a1 - a0 + (e if a1 >= L - 0.01 else 0.0)
            c = (px0 + u[0] * m - nx * e / 2, (b + tp) / 2, pz0 + u[1] * m - nz * e / 2)
            tam = (comp if nz else e, tp - b, e if nz else comp)
            caixa(mp, c, tam)
            COLISOES.append({"setor": "menagem", "tipo": "caixa", "pos": list(c), "tam": list(tam), "giro": 0.0,
                             "eixo": "", "ang": 0.0})
            for yc in (b + (tp - b) * 0.35, b + (tp - b) * 0.7):
                caixa_q(mt, q, m, yc, 0.2, a1 - a0 + 0.4, 0.35, 0.4)
            nj = int((a1 - a0) / 9)
            for k in range(1, nj):
                for yy in (tp - 18.0, tp - 9.0):
                    if yy > b + 4:
                        janela(mt, ml, q, a0 + k * (a1 - a0) / nj, yy, 0.9, 3.2, 0.05, 1, "lanceta")
            cachorrada(mt, q, a0 + 0.3, a1 - 0.3, tp + 0.2, 0.0, lado=1)
            mata_caes(mt, q, a0 + 1.0, a1 - 1.0, tp - 1.2, 0.0)
    # os telhados de pedra das faixas baixas e a face do donjon que sobe deles até o terraço
    for fx0, fx1, fz0, fz1, cota in faixas:
        caixa(mp, ((fx0 + fx1) / 2, cota - 0.6, (fz0 + fz1) / 2), (fx1 - fx0, 1.2, fz1 - fz0))
    for (px0, pz0, px1, pz1, nx, nz) in ((tx0, tz0, tx1, tz0, 0, -1), (tx1, tz0, tx1, tz1, 1, 0),
                                         (tx1, tz1, tx0, tz1, 0, 1), (tx0, tz1, tx0, tz0, -1, 0)):
        cx_, cz_ = (px0 + px1) / 2 + nx * e / 2, (pz0 + pz1) / 2 + nz * e / 2
        pe = topo_em(cx_ + nx * (e + 1.0), cz_ + nz * (e + 1.0))
        if pe >= topo - 0.5:
            continue
        L = math.hypot(px1 - px0, pz1 - pz0)
        u = (px1 - px0) / L, (pz1 - pz0) / L
        caixa(mp, (cx_, (pe - 1.0 + topo) / 2, cz_), (L + e * 2 if nz else e, topo - pe + 1.0, e if nz else L + e * 2))
        q = Quadro((px0 + nx * e, 0, pz0 + nz * e), (u[0], 0, u[1]), (nx, 0, nz))
        cachorrada(mt, q, 0.3, L - 0.3, topo + 0.2, 0.0, lado=1)
        mata_caes(mt, q, 1.0, L - 1.0, topo - 1.2, 0.0)
        for k in range(1, int(L / 9)):
            janela(mt, ml, q, k * L / int(L / 9), topo - 7.0, 0.9, 3.2, 0.05, 1, "lanceta")
    for x, z in ((x0, z0), (x1, z0), (x1, z1), (x0, z1)):
        torre_redonda(mp, mt, ml, ma, x, z, 3.2, max(base, topo - 30.0), topo + 9.0, 14, cone=True)


def campanario():
    s = SALAS["capela"]
    x0, x1, z0, z1 = ret(s)
    lado = 9.0
    cx, cz = x0 - lado / 2 - 1.0, z0 + lado / 2 + 2.0
    base = min(terra(cx + dx, cz + dz) for dx in (-4, 4) for dz in (-4, 4)) - 2.0
    topo = s["piso"] + 44.0
    mp = malha("campanario", "casca", "parede")
    mt = malha("campanario", "detalhe", "granito")
    ma = malha("campanario", "casca", "ardosia")
    sino = topo - 9.0
    caixa(mp, (cx, (base + sino) / 2, cz), (lado, sino - base, lado))
    caixa(mt, (cx, sino + 0.2, cz), (lado + 0.6, 0.4, lado + 0.6))
    # o andar dos sinos: quatro pilares de quina e vãos abertos
    for sx in (-1, 1):
        for sz in (-1, 1):
            caixa(mp, (cx + sx * (lado / 2 - 0.8), sino + 4.0, cz + sz * (lado / 2 - 0.8)), (1.6, 8.0, 1.6))
    caixa(mt, (cx, sino + 8.2, cz), (lado + 0.8, 0.5, lado + 0.8))
    caixa(mt, (cx, sino + 0.6, cz), (lado - 3.0, 1.2, lado - 3.0))
    # coruchéu de ardósia: pirâmide de base quadrada
    h = 16.0
    yb = sino + 8.45
    pts = [(cx - lado / 2 - 0.4, yb, cz - lado / 2 - 0.4), (cx + lado / 2 + 0.4, yb, cz - lado / 2 - 0.4),
           (cx + lado / 2 + 0.4, yb, cz + lado / 2 + 0.4), (cx - lado / 2 - 0.4, yb, cz + lado / 2 + 0.4)]
    ponta = (cx, yb + h, cz)
    for i in range(4):
        a, b = pts[i], pts[(i + 1) % 4]
        mid = ((a[0] + b[0]) / 2 - cx, 0.6, (a[2] + b[2]) / 2 - cz)
        ma.face([a, b, ponta], mid)
    COLISOES.append({"setor": "campanario", "tipo": "caixa", "pos": [cx, (base + sino) / 2, cz],
                     "tam": [lado, sino - base, lado], "giro": 0.0, "eixo": "", "ang": 0.0})


def ponte_arcos():
    """Pilares do fundo do desfiladeiro até o tabuleiro, e arcos de volta perfeita entre eles."""
    s = SALAS["ponte"]
    x0, x1, z0, z1 = ret(s)
    mp = malha("ponte_arcos", "casca", "parede")
    mt = malha("ponte_arcos", "detalhe", "granito")
    vao = 13.0
    esp_pilar = 3.2
    n = int((z1 - z0) / vao)
    zs = [z0 + (z1 - z0) * k / n for k in range(n + 1)]
    deck = s["piso"] - 0.5
    larg = s["w"] + 0.8
    for k, z in enumerate(zs):
        fundo = min(terra(x, z) for x in (x0, s["x"], x1)) - 2.0
        if deck - fundo < 2.0:
            continue
        caixa(mp, (s["x"], (fundo + deck) / 2, z), (larg + 1.0, deck - fundo, esp_pilar))
        # quebra-mar pontudo no pé
        caixa(mt, (s["x"], fundo + 3.3, z), (larg + 2.0, 6.0, esp_pilar + 1.0))   # 30 cm acima: sem fundo coplanar
    for a, b in zip(zs[:-1], zs[1:]):
        za, zb = a + esp_pilar / 2, b - esp_pilar / 2
        v = zb - za
        r = v / 2
        crown = deck - 1.6
        nasc = crown - r
        # o intradorso em semicírculo, e o tímpano (cheio) até o tabuleiro
        seg = 12
        for i in range(seg):
            t0, t1 = math.pi * i / seg, math.pi * (i + 1) / seg
            p0 = ((za + zb) / 2 - r * math.cos(t0), nasc + r * math.sin(t0))
            p1 = ((za + zb) / 2 - r * math.cos(t1), nasc + r * math.sin(t1))
            for sx in (-1, 1):
                xx = s["x"] + sx * larg / 2
                mp.face([(xx, p0[1], p0[0]), (xx, p1[1], p1[0]), (xx, deck, p1[0]), (xx, deck, p0[0])][::sx],
                        (sx, 0, 0))
            mt.face([(s["x"] - larg / 2, p0[1], p0[0]), (s["x"] + larg / 2, p0[1], p0[0]),
                     (s["x"] + larg / 2, p1[1], p1[0]), (s["x"] - larg / 2, p1[1], p1[0])], (0, -1, 0))
        # o fuste do pilar abaixo da nascença já é o pilar; acima, a nascença encosta nele


# ------------------------------------------------------------------ ESCADAS HELICOIDAIS
DIRECAO = {"norte": (0, -1), "sul": (0, 1), "oeste": (-1, 0), "leste": (1, 0)}


def escada_helice(s):
    """Uma escada helicoidal dentro de uma torre redonda, que ocupa o setor `logico` s."""
    nome = s["nome"]
    cx, cz = s["x"], s["z"]
    R = min(s["w"], s["d"]) / 2 - 0.9          # raio interno da casca
    nucleo = 0.55
    y0, y1 = s["helice"]["y0"], s["helice"]["y1"]
    portas = sorted(s["vaos"], key=lambda v: v["y"])
    v0, v1 = portas[0], portas[-1]

    def ang_da(v):
        dx, dz = DIRECAO[v["lado"]]
        return math.atan2(dz, dx)
    th0 = ang_da(v0)
    th1 = ang_da(v1)
    # Blondel na linha de passo: g = 0,63 - 2e; a linha de passo fica a 55% do raio
    r_passo = nucleo + 0.55 * (R - nucleo)
    g = BLONDEL - 2 * ESPELHO
    passo_ideal = ESPELHO * 2 * math.pi * r_passo / g          # m por volta
    altura = y1 - y0
    # o número de voltas é escolhido para o degrau de cima cair na porta de cima
    dth = (th1 - th0) % (2 * math.pi)
    voltas_ideais = altura / passo_ideal
    k = max(0, round(voltas_ideais - dth / (2 * math.pi)))
    giro_total = dth + 2 * math.pi * k
    if giro_total < 0.5 * math.pi:
        giro_total += 2 * math.pi
    passo = altura / (giro_total / (2 * math.pi))
    sinal = 1.0
    mp = malha(nome, "casca", "parede")
    md = malha(nome, "interior", "silhar")
    mt = malha(nome, "detalhe", "granito")
    ma = malha(nome, "casca", "ardosia")
    # degraus: cunhas do núcleo à casca
    n = max(4, int(round(altura / ESPELHO)))
    esp = altura / n
    dang = giro_total / n
    cilindro(mt, (cx, 0, cz), nucleo, y0 - 0.2, y1 + 3.2, lados=10, tampa=True)
    for i in range(n):
        a0 = th0 + sinal * i * dang
        a1 = a0 + sinal * dang * 1.06
        y = y0 + (i + 1) * esp
        pts = [(cx + nucleo * math.cos(a0), cz + nucleo * math.sin(a0)), (cx + R * math.cos(a0), cz + R * math.sin(a0)),
               (cx + R * math.cos(a1), cz + R * math.sin(a1)), (cx + nucleo * math.cos(a1), cz + nucleo * math.sin(a1))]
        topo = [(p[0], y, p[1]) for p in pts]
        fundo = [(p[0], y - esp - 0.15, p[1]) for p in pts]
        md.face(topo[::-1], (0, 1, 0))
        md.face(fundo, (0, -1, 0))
        am = (a0 + a1) / 2
        md.face([fundo[0], fundo[3], topo[3], topo[0]], (math.cos(a0 - math.pi / 2), 0, math.sin(a0 - math.pi / 2)))
    # colisão: a rampa helicoidal em segmentos de ~10°, cada um uma caixa girada e inclinada
    seg = max(8, int(giro_total / math.radians(10)))
    for i in range(seg):
        a = th0 + sinal * (i + 0.5) * giro_total / seg
        ym = y0 + altura * (i + 0.5) / seg
        rm = (nucleo + R) / 2
        px, pz = cx + rm * math.cos(a), cz + rm * math.sin(a)
        tx, tz = -math.sin(a) * sinal, math.cos(a) * sinal        # tangente no sentido da subida
        comp = rm * giro_total / seg * 1.25
        incl = math.atan2(altura / seg, rm * giro_total / seg)
        col_q(nome, (px, ym - 0.25, pz), (comp, 0.5, R - nucleo), -math.atan2(tz, tx), incl)
    COLISOES.append({"setor": nome, "tipo": "cilindro", "pos": [cx, (y0 + y1 + 3) / 2, cz], "raio": nucleo + 0.05,
                     "altura": y1 - y0 + 3.0})
    # pisos de chegada (embaixo inteiro; em cima, um quarto de círculo na porta)
    COLISOES.append({"setor": nome, "tipo": "caixa", "pos": [cx, y0 - 0.25, cz], "tam": [2 * R, 0.5, 2 * R], "giro": 0.0,
                     "eixo": "", "ang": 0.0})
    dx, dz = DIRECAO[v1["lado"]]
    pc = (cx + dx * R * 0.55, y1 - 0.25, cz + dz * R * 0.55)
    COLISOES.append({"setor": nome, "tipo": "caixa", "pos": list(pc), "tam": [R * 0.95 if dx else R * 1.4, 0.5, R * 1.4 if dx else R * 0.95],
                     "giro": 0.0, "eixo": "", "ang": 0.0})
    caixa(md, pc, (R * 0.95 if dx else R * 1.4, 0.5, R * 1.4 if dx else R * 0.95))
    caixa(md, (cx, y0 - 0.25, cz), (2 * R, 0.5, 2 * R))
    # a casca: anel de painéis, com vão onde há porta (na altura dela)
    lados = 24
    ybase = min(y0 - 1.0, terra(cx, cz) - 2.0)
    ytopo = y1 + 3.6
    vaos = []
    for v in s["vaos"]:
        vaos.append((ang_da(v), v["y"], v["y"] + 3.4, v["larg"] / 2 / R))
    for i in range(lados):
        a0 = 2 * math.pi * i / lados
        a1 = 2 * math.pi * (i + 1) / lados
        am = (a0 + a1) / 2
        cortes = [(yb, yt) for (av, yb, yt, meia) in vaos
                  if abs((am - av + math.pi) % (2 * math.pi) - math.pi) < meia + math.pi / lados]
        faixas = []
        yb = ybase
        for c0, c1 in sorted(cortes):
            faixas.append((yb, c0)); yb = c1
        faixas.append((yb, ytopo))
        for fa, fb in faixas:
            if fb - fa < 0.05:
                continue
            for rr, sgn, mm in ((R + 0.9, 1, mp), (R, -1, md)):
                p0 = (cx + rr * math.cos(a0), cz + rr * math.sin(a0))
                p1 = (cx + rr * math.cos(a1), cz + rr * math.sin(a1))
                pts = [(p0[0], fa, p0[1]), (p1[0], fa, p1[1]), (p1[0], fb, p1[1]), (p0[0], fb, p0[1])]
                mm.face(pts if sgn > 0 else pts[::-1], (math.cos(am) * sgn, 0, math.sin(am) * sgn))
            # colisão da casca por painel
            rr = R + 0.45
            COLISOES.append({"setor": nome, "tipo": "caixa",
                             "pos": [cx + rr * math.cos(am), (fa + fb) / 2, cz + rr * math.sin(am)],
                             "tam": [2 * math.pi * rr / lados * 1.05, fb - fa, 0.9], "giro": -am + math.pi / 2,
                             "eixo": "", "ang": 0.0})
    cilindro(ma, (cx, 0, cz), R + 1.3, ytopo, ytopo + (R + 1.3) * 1.8, lados=lados, raio_topo=0.05, tampa=False)
    return {"setor": nome, "voltas": giro_total / (2 * math.pi), "passo": passo, "degraus": n, "espelho": esp,
            "piso_linha": 2 * math.pi * r_passo * (giro_total / (2 * math.pi)) / n,
            "blondel": 2 * esp + 2 * math.pi * r_passo * (giro_total / (2 * math.pi)) / n}


# ------------------------------------------------------------------ TERRENO E HORIZONTE
def terreno_blender():
    import bpy
    d = np.load(os.path.join(_CID, "_terreno_malha.npz"))
    v, t, ao, bloco = d["v"], d["t"], d["ao"], d["bloco"]
    for c in list(bpy.data.collections):
        if c.name.startswith("CidadelaTerreno"):
            for o in list(c.objects):
                bpy.data.objects.remove(o, do_unlink=True)
            bpy.data.collections.remove(c)
    col = bpy.data.collections.new("CidadelaTerreno")
    bpy.context.scene.collection.children.link(col)
    mat = bpy.data.materials.get("terra") or bpy.data.materials.new("terra")
    mat.diffuse_color = (0.42, 0.40, 0.36, 1)
    sal = CID["setores"]
    cx0 = min(s["x"] - s["w"] / 2 for s in sal) - 150; cx1 = max(s["x"] + s["w"] / 2 for s in sal) + 150
    cz0 = min(s["z"] - s["d"] / 2 for s in sal) - 150; cz1 = max(s["z"] + s["d"] / 2 for s in sal) + 150
    objs = []
    for b in np.unique(bloco):
        sel = t[bloco == b]
        us, inv = np.unique(sel.ravel(), return_inverse=True)
        vv = v[us]
        tt = inv.reshape(-1, 3)
        cen = vv.mean(0)
        perto = cx0 < cen[0] < cx1 and cz0 < cen[2] < cz1
        nome = ("perto_%02d" if perto else "longe_%02d") % b
        me = bpy.data.meshes.new(nome)
        me.from_pydata([(p[0], -p[2], p[1]) for p in vv.tolist()], [], tt.tolist())
        me.polygons.foreach_set("use_smooth", [True] * len(me.polygons))
        at = me.color_attributes.new("Color", "FLOAT_COLOR", "POINT")
        a = ao[us]
        at.data.foreach_set("color", np.stack([a, a, a, np.ones_like(a)], 1).ravel().tolist())
        me.materials.append(mat)
        me.validate()
        me.update()
        o = bpy.data.objects.new(nome, me)
        col.objects.link(o)
        objs.append(o)
    # o horizonte: anel polar de serras de 1 a 6 km (o quarto plano de profundidade)
    n_a, raios = 128, [950, 1300, 2000, 3200, 4500, 6000]
    rng = np.random.default_rng(5)
    fase = rng.uniform(0, 2 * np.pi, 6)
    vs, fs = [], []
    for j, r in enumerate(raios):
        for i in range(n_a):
            th = 2 * np.pi * i / n_a
            ond = sum(math.sin(k * th + fase[k - 1]) / k for k in range(1, 7))
            if j == 0:
                h = -60.0
            else:
                h = 140 + 120 * ond + 260 * math.sin(math.pi * min(1, (r - 950) / 4000)) * (0.7 + 0.3 * math.sin(3 * th))
            vs.append((-40 + r * math.cos(th), h, -60 + r * math.sin(th)))
    for j in range(len(raios) - 1):
        for i in range(n_a):
            a = j * n_a + i; b = j * n_a + (i + 1) % n_a
            fs.append((a, b, b + n_a, a + n_a))
    me = bpy.data.meshes.new("longe_horizonte")
    me.from_pydata([(p[0], -p[2], p[1]) for p in vs], [], fs)
    me.materials.append(mat)
    o = bpy.data.objects.new("longe_horizonte", me)
    col.objects.link(o)
    objs.append(o)
    return col, objs, len(t)


def exportar_terreno(col):
    import bpy
    import logging
    pasta = os.path.join(PROJETO, "assets", "cidadela", "terreno")
    os.makedirs(pasta, exist_ok=True)
    bpy.ops.object.select_all(action="DESELECT")
    for o in col.objects:
        o.select_set(True)
    bpy.context.view_layer.objects.active = col.objects[0]
    logging.disable(logging.WARNING)
    bpy.ops.export_scene.gltf(filepath=os.path.join(pasta, "terreno.glb"), export_format="GLB", use_selection=True,
                              export_vertex_color="ACTIVE", export_all_vertex_colors=False, export_materials="NONE",
                              export_normals=True, export_yup=True, export_apply=False, export_animations=False,
                              export_skins=False, export_morph=False, export_cameras=False, export_lights=False)
    logging.disable(logging.NOTSET)


# ------------------------------------------------------------------ principal
def montar_cidadela():
    for an in CID["muralhas"]:
        for tr in an["trechos"]:
            cortina(an["anel"], tr, an["centro"])
    torres_aneis()
    portoes_monumentais()
    menagem()
    campanario()
    ponte_arcos()
    hel = [escada_helice(s) for s in CID["setores"] if s.get("logico")]
    return hel


if globals().get("EXECUTAR_CIDADELA", True):
    import time as _t
    _t0 = _t.time()
    dt, tris = montar()                      # castelo.py: salas, paredes, portais, rosáceas
    HELICES = montar_cidadela()
    cols = criar_objetos()
    if globals().get("REFERENCIA", True):
        carregar_referencia()
    tcol, tobjs, ntri_ter = terreno_blender()
    if globals().get("EXPORTAR", True):
        exportar(cols)
        exportar_terreno(tcol)
    total = sum(m.tris() for m in MALHAS.values())
    RESUMO = {"arquitetura_tris": total, "terreno_tris": int(ntri_ter), "colisoes": len(COLISOES),
              "helices": HELICES, "segundos": _t.time() - _t0}
    print(json.dumps(RESUMO, indent=1, default=float))
    with open(os.path.join(_CID, "resumo_blender.json"), "w", encoding="utf-8") as _f:
        json.dump(RESUMO, _f, indent=1, default=float)
