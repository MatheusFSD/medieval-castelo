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
    """Um pedaço da muralha externa: corpo, talude do lado de fora, adarve (não caminhável: o jogo
    não sobe aqui) e parapeito ameado para fora. `fora` vem de muros.py (a normal da borda)."""
    nome = "muralha_%d" % anel
    mp = malha(nome, "casca", "parede")
    mt = malha(nome, "detalhe", "granito")
    ax, az = tr["a"]; bx, bz = tr["b"]
    L = math.hypot(bx - ax, bz - az)
    if L < 0.5:
        return
    ux, uz = (bx - ax) / L, (bz - az) / L
    wx, wz = tr["fora"]
    if wx * -uz + wz * ux < 0:       # (wx, wz) tem que ser perpendicular a u; só confere o sinal
        pass
    e = tr["esp"]
    base = tr["base"]
    ta, tb = tr["topo_a"], tr["topo_b"]
    mx, mz = (ax + bx) / 2, (az + bz) / 2

    def P(u, y, w):
        return (ax + ux * u + wx * w, y, az + uz * u + wz * w)
    giro = -math.atan2(uz, ux)
    Le = L + 0.08                  # os pedaços se sobrepõem 4 cm de cada lado: sem fresta
    caixa(mp, (mx, (base + ta) / 2, mz), (Le, ta - base, e), giro=giro)
    # talude no pé, do lado de fora (só onde o muro é alto)
    alt = ta - base
    if alt > 6.0:
        tal = min(5.0, alt * 0.28)
        mp.g = 0.5
        mp.face([P(-0.04, base, e / 2 + 1.3), P(L + 0.04, base, e / 2 + 1.3), P(L + 0.04, base + tal, e / 2),
                 P(-0.04, base + tal, e / 2)], (wx, 0.5, wz))
        mp.g = 1.0
    # cordão, parapeito de fora com merlões, mureta de dentro
    caixa(mt, P(L / 2, ta - 1.6, e / 2 + 0.08), (Le, 0.3, 0.3), giro=giro)
    n = max(1, int(L / (MERLAO + SETEIRA)))
    passo = L / n
    caixa(mp, P(L / 2, ta + 0.45, e / 2 - 0.28), (Le, 0.9, 0.56), giro=giro)
    caixa(mt, P(L / 2, ta + 0.3, -e / 2 + 0.22), (Le, 0.6, 0.44), giro=giro)
    mp.b = 0.8
    for i in range(n):
        u = (i + 0.5) * passo
        caixa(mp, P(u - passo * 0.18, ta + 1.45, e / 2 - 0.28), (MERLAO * 0.95, 1.1, 0.56), giro=giro)
    mp.b = 0.0
    COLISOES.append({"setor": nome, "tipo": "caixa", "pos": [mx, (base + ta + 1.0) / 2, mz], "tam": [L, ta + 1.0 - base, e],
                     "giro": giro, "eixo": "", "ang": 0.0})


def direcao_muralha(x, z):
    """O giro do pedaço de muralha mais perto de (x, z): a torre quadrada se alinha com ele."""
    melhor, g = 1e9, 0.0
    for an in CID["muralhas"]:
        for tr in an["trechos"]:
            (ax, az), (bx, bz) = tr["a"], tr["b"]
            d = math.hypot((ax + bx) / 2 - x, (az + bz) / 2 - z)
            if d < melhor:
                melhor, g = d, -math.atan2(bz - az, bx - ax)
    return g


def torre_quadrada(mp, mt, ml, ma, cx, cz, r, base, topo, giro=0.0, telhado=False):
    """TORRE QUADRADA de flanco: talude, fuste com cordões e seteiras, mísulas e parapeito ameado em
    balanço. `telhado` põe uma pirâmide baixa de ardósia dentro do parapeito (não é coruchéu)."""
    cg, sg = math.cos(-giro), math.sin(-giro)

    def L2M(u, w):                 # local (u ao longo da muralha, w para fora) -> mundo
        return cx + u * cg - w * sg, cz + u * sg + w * cg
    tal = min(4.0, (topo - base) * 0.25)
    mp.g = 0.5
    caixa(mp, (cx, base + tal / 2, cz), (2 * r + 1.6, tal, 2 * r + 1.6), giro=giro)
    mp.g = 1.0
    caixa(mp, (cx, (base + tal + topo) / 2, cz), (2 * r, topo - base - tal, 2 * r), giro=giro)
    for yc in (base + tal + 0.3, base + tal + (topo - base - tal) * 0.55):     # o cordão não encosta no talude
        caixa(mt, (cx, yc, cz), (2 * r + 0.24, 0.3, 2 * r + 0.24), giro=giro)
    # seteiras em duas alturas, nas quatro faces
    for (du, dw) in ((0, 1), (0, -1), (1, 0), (-1, 0)):
        for yy in (base + tal + 3.0, topo - 4.5):
            if yy > base + tal + 1.5:
                px, pz = L2M(du * (r + 0.02), dw * (r + 0.02))
                caixa(ml, (px, yy, pz), (0.24 if dw else 0.06, 1.6, 0.06 if dw else 0.24), giro=giro)
    # mísulas e parapeito em balanço
    rp = r + 0.55
    for lado in range(4):
        for k in range(int(2 * r / 1.0)):
            u = -r + 0.5 + k * 1.0
            du, dw = [(u, r + 0.25), (u, -r - 0.25), (r + 0.25, u), (-r - 0.25, u)][lado]
            px, pz = L2M(du, dw)
            caixa(mt, (px, topo - 0.55, pz), (0.36 if lado < 2 else 0.5, 0.6, 0.5 if lado < 2 else 0.36), giro=giro)
    caixa(mp, (cx, topo + 0.1, cz), (2 * rp, 0.4, 2 * rp), giro=giro)
    for (du, dw, su, sw) in ((0, rp - 0.25, 2 * rp, 0.5), (0, -rp + 0.25, 2 * rp, 0.5),
                             (rp - 0.25, 0, 0.5, 2 * rp - 1.0), (-rp + 0.25, 0, 0.5, 2 * rp - 1.0)):
        px, pz = L2M(du, dw)
        caixa(mp, (px, topo + 0.8, pz), (su, 1.0, sw), giro=giro)
    mp.b = 0.8
    n = max(2, int(2 * rp / 1.75))
    for lado in range(4):
        for k in range(n):
            u = -rp + (k + 0.5) * 2 * rp / n
            du, dw = [(u, rp - 0.25), (u, -rp + 0.25), (rp - 0.25, u), (-rp + 0.25, u)][lado]
            if k % 2:
                continue
            px, pz = L2M(du, dw)
            caixa(mp, (px, topo + 1.85, pz), (0.9 if lado < 2 else 0.5, 1.1, 0.5 if lado < 2 else 0.9), giro=giro)
    mp.b = 0.0
    if telhado:
        yb = topo + 0.3
        q = [L2M(-rp + 0.5, -rp + 0.5), L2M(rp - 0.5, -rp + 0.5), L2M(rp - 0.5, rp - 0.5), L2M(-rp + 0.5, rp - 0.5)]
        ponta = (cx, yb + r * 0.9, cz)
        for i in range(4):
            a_, b_ = q[i], q[(i + 1) % 4]
            ma.face([(a_[0], yb, a_[1]), (b_[0], yb, b_[1]), ponta], ((a_[0] + b_[0]) / 2 - cx, 0.7, (a_[1] + b_[1]) / 2 - cz))


def torres_aneis():
    for an in CID["muralhas"]:
        nome = "torres_%d" % an["anel"]
        mp = malha(nome, "casca", "parede")
        mt = malha(nome, "detalhe", "granito")
        ml = malha(nome, "detalhe", "vidro")
        ma = malha(nome, "casca", "ardosia")
        for t in an["torres"]:
            if t["forma"] == "quadrada":
                g = direcao_muralha(t["x"], t["z"])
                torre_quadrada(mp, mt, ml, ma, t["x"], t["z"], t["r"], t["base"], t["topo"], g, t.get("telhado", False))
                COLISOES.append({"setor": nome, "tipo": "caixa", "pos": [t["x"], (t["base"] + t["topo"] + 2) / 2, t["z"]],
                                 "tam": [2 * t["r"] + 1.1, t["topo"] + 2 - t["base"], 2 * t["r"] + 1.1], "giro": g,
                                 "eixo": "", "ang": 0.0})
            else:
                torre_redonda(mp, mt, ml, ma, t["x"], t["z"], t["r"], t["base"], t["topo"],
                              8 if t["forma"] == "poligonal" else 18, cone=False)
                COLISOES.append({"setor": nome, "tipo": "cilindro", "pos": [t["x"], (t["base"] + t["topo"] + 2) / 2, t["z"]],
                                 "raio": t["r"] + 0.8, "altura": t["topo"] + 2 - t["base"]})


def arrimos():
    """Os MUROS DE ARRIMO das bordas dos platôs (muros.py): aterro mostra a face para fora, corte
    mostra a face para dentro do platô. Contrafortes a cada 6 m onde o muro passa de 5 m."""
    mp = malha("arrimos", "casca", "parede")
    mt = malha("arrimos", "detalhe", "granito")
    for c in CID.get("contencoes", []):
        (ax, az), (bx, bz) = c["a"], c["b"]
        L = math.hypot(bx - ax, bz - az)
        if L < 0.3:
            continue
        ux, uz = (bx - ax) / L, (bz - az) / L
        nx, nz = c["fora"]
        vis = 1.0 if c["tipo"] == "aterro" else -1.0
        e = c["esp"]
        mx, mz = (ax + bx) / 2, (az + bz) / 2
        giro = -math.atan2(uz, ux)
        h = c["topo"] - c["base"]
        caixa(mp, (mx, (c["base"] + c["topo"]) / 2, mz), (L + 0.08, h, e), giro=giro)
        caixa(mt, (mx, c["topo"] + 0.12, mz), (L + 0.12, 0.24, e + 0.3), giro=giro)
        if h > 5.0:
            n = max(1, int(L / 6.0))
            for k in range(n):
                u = (k + 0.5) * L / n - L / 2
                fx = mx + ux * u + nx * vis * (e / 2 + 0.5)
                fz = mz + uz * u + nz * vis * (e / 2 + 0.5)
                hb = h * 0.75
                caixa(mp, (fx, c["base"] + hb / 2, fz), (1.2, hb, 1.0), giro=giro)
        COLISOES.append({"setor": "arrimos", "tipo": "caixa", "pos": [mx, (c["base"] + c["topo"]) / 2, mz],
                         "tam": [L, h, e], "giro": giro, "eixo": "", "ang": 0.0})


def ruina_marco():
    """A fortificação em ruínas no morro do outro lado do desfiladeiro: a torre quebrada e três
    pedaços de muro, que se vêem da ponte, do balcão e da muralha."""
    if "ruina" not in CID:
        return
    x, y, z = CID["ruina"]
    mp = malha("ruina", "casca", "parede")
    mt = malha("ruina", "detalhe", "granito")
    torre_ruina(mp, mt, {"x": x, "z": z, "r": 5.0, "base": terra(x, z) - 2.0, "topo": terra(x, z) + 15.0})
    for (dx, dz, L, g, h) in ((14, -6, 16, 0.3, 5.0), (-12, 8, 12, 1.4, 3.2), (4, 16, 9, 2.6, 2.2)):
        px, pz = x + dx, z + dz
        caixa(mp, (px, terra(px, pz) + h / 2 - 1.0, pz), (L, h + 2.0, 1.8), giro=g)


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
    """O par de torres redondas (sem cone) que flanqueia a barbacã — o Portão Monumental — e o par
    quadrado do Portão Interno, no alto da grande escadaria."""
    for setor, r, alto, forma in (("barbaca", 6.0, 24.0, "redonda"), ("portao_interno", 4.2, 20.0, "quadrada")):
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
            topo = s["piso"] + alto
            if forma == "redonda":
                torre_redonda(mp, mt, ml, ma, x, z, r, base, topo, 20, cone=False)
                COLISOES.append({"setor": nome, "tipo": "cilindro", "pos": [x, (base + topo + 2) / 2, z],
                                 "raio": r + 0.8, "altura": topo + 2 - base})
            else:
                torre_quadrada(mp, mt, ml, ma, x, z, r, base, topo, 0.0, telhado=True)
                COLISOES.append({"setor": nome, "tipo": "caixa", "pos": [x, (base + topo + 2) / 2, z],
                                 "tam": [2 * r + 1.1, topo + 2 - base, 2 * r + 1.1], "giro": 0.0, "eixo": "", "ang": 0.0})


# ------------------------------------------------------------------ MENAGEM, CAMPANÁRIO, PONTE
def menagem():
    """O DONJON: a torre alta em volta do Alto da Menagem e da escada que sobe até ele. Uma massa só,
    da rocha até o terraço, com contrafortes de quina, cordões, lancetas, mata-cães no coroamento e
    quatro torreões de quina ameados (sem coruchéu)."""
    t = SALAS["terraco_menagem"]
    h = SALAS["escada_menagem"]
    tx0, tx1, tz0, tz1 = ret(t)
    hx0, hx1, hz0, hz1 = ret(h)
    x0 = min(tx0, hx0) - 1.6; x1 = max(tx1, hx1) + 1.6
    z0 = min(tz0, hz0) - 1.6; z1 = max(tz1, hz1) + 1.6
    topo = t["piso"] - 0.55
    base = min(terra(x, z) for x in np.linspace(x0, x1, 8) for z in np.linspace(z0, z1, 8)) - 3.0
    mp = malha("menagem", "casca", "parede")
    mt = malha("menagem", "detalhe", "granito")
    ml = malha("menagem", "detalhe", "vidro")
    ma = malha("menagem", "casca", "ardosia")
    e = 2.4
    # a escada da menagem tem casca própria (escada_helice): o donjon não cobre a faixa dela
    for (px0, pz0, px1, pz1, nx, nz) in ((x0, z0, x1, z0, 0, -1), (x1, z0, x1, tz1 + 1.6, 1, 0),
                                         (x1, tz1 + 1.6, x0, tz1 + 1.6, 0, 1), (x0, tz1 + 1.6, x0, z0, -1, 0)):
        L = math.hypot(px1 - px0, pz1 - pz0)
        u = (px1 - px0) / L, (pz1 - pz0) / L
        q = Quadro((px0, 0, pz0), (u[0], 0, u[1]), (nx, 0, nz))
        c = ((px0 + px1) / 2 - nx * e / 2, (base + topo) / 2, (pz0 + pz1) / 2 - nz * e / 2)
        tam = (L + e if nz else e, topo - base, e if nz else L + e)
        caixa(mp, c, tam)
        COLISOES.append({"setor": "menagem", "tipo": "caixa", "pos": list(c), "tam": list(tam), "giro": 0.0,
                         "eixo": "", "ang": 0.0})
        for yc in (base + (topo - base) * 0.3, base + (topo - base) * 0.62, topo - 3.0):
            caixa_q(mt, q, L / 2, yc, 0.2, L + 0.4, 0.35, 0.4)
        nj = max(1, int(L / 8))
        for k in range(1, nj):
            for yy in (topo - 20.0, topo - 11.0):
                if yy > base + 4:
                    janela(mt, ml, q, k * L / nj, yy, 0.9, 3.4, 0.05, 1, "lanceta")
        cachorrada(mt, q, 0.3, L - 0.3, topo + 0.2, 0.0, lado=1)
        mata_caes(mt, q, 1.0, L - 1.0, topo - 1.2, 0.0)
        # contrafortes rasos a cada terço
        for k in (1, 2):
            fx = px0 + u[0] * L * k / 3 + nx * 0.6
            fz = pz0 + u[1] * L * k / 3 + nz * 0.6
            caixa(mp, (fx, (base + topo - 12) / 2, fz), (1.6 if nz else 1.2, topo - 12 - base, 1.2 if nz else 1.6))
    for x, z in ((x0, z0), (x1, z0), (x1, tz1 + 1.6), (x0, tz1 + 1.6)):
        torre_redonda(mp, mt, ml, ma, x, z, 3.0, max(base, topo - 34.0), topo + 8.0, 12, cone=False)


def campanario():
    s = SALAS["capela"]
    x0, x1, z0, z1 = ret(s)
    lado = 7.0
    # no recanto entre a capela (sul), a sacristia (leste) e a cozinha (norte), dentro da cortina
    cx, cz = x0 - lado / 2 + 2.5, z0 - lado / 2 - 1.0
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
        # 30 cm acima do pé (sem fundo coplanar) e nunca acima do tabuleiro: nas pontas o pilar é curto
        # e um quebra-mar de 6 m furava o piso e tapava a boca da barbacã
        alto_qm = min(6.0, deck - 0.3 - (fundo + 0.3))
        if alto_qm > 0.5:
            caixa(mt, (s["x"], fundo + 0.3 + alto_qm / 2, z), (larg + 2.0, alto_qm, esp_pilar + 1.0))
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
    # colisão: o HELICOIDE exato (malha de triângulos, 5° por faixa). Caixas retas giradas deixavam
    # uma crista em cada emenda (mais íngreme que o jogador sobe) longe da linha de passo.
    tris = []
    nseg = max(12, int(giro_total / math.radians(5)))
    ri, re = nucleo + 0.02, R + 0.25
    # a rampa nasce ABAIXO do piso de baixo (uma faixa de 10° antes da primeira e 12 cm sob o piso):
    # quem chega pelo chão sobe nela por cima; rente ao piso, a malha sem espessura pegava por baixo
    def h_de(i):
        return y0 - 0.12 + (altura + 0.12) * i / nseg
    pre = math.radians(10)
    for i in range(-1, nseg):
        a0 = th0 + sinal * (i * giro_total / nseg if i >= 0 else -pre)
        a1 = th0 + sinal * (i + 1) * giro_total / nseg
        h0 = h_de(i) if i >= 0 else y0 - 0.4
        h1 = h_de(i + 1)
        # em faixas radiais estreitas: a inclinação muda muito do núcleo (quase a prumo) à casca, e um
        # quadrilátero inteiro partido em dois daria triângulos com a inclinação do núcleo
        nr = 8
        for k in range(nr):
            r0 = ri + (re - ri) * k / nr
            r1 = ri + (re - ri) * (k + 1) / nr
            p00 = (cx + r0 * math.cos(a0), h0, cz + r0 * math.sin(a0)); p01 = (cx + r1 * math.cos(a0), h0, cz + r1 * math.sin(a0))
            p10 = (cx + r0 * math.cos(a1), h1, cz + r0 * math.sin(a1)); p11 = (cx + r1 * math.cos(a1), h1, cz + r1 * math.sin(a1))
            tris += [p00, p01, p11, p00, p11, p10]
    # patamar de cima: setor de anel que COMEÇA no fim da rampa e segue em frente (por cima da volta de
    # baixo, que está um passo inteiro abaixo); para trás dele a rampa ainda sobe, sem teto na cabeça
    ap0, ap1 = th1, th1 + sinal * math.radians(55)
    npat = 12
    for i in range(npat):
        a0 = ap0 + (ap1 - ap0) * i / npat
        a1 = ap0 + (ap1 - ap0) * (i + 1) / npat
        q00 = (cx + ri * math.cos(a0), y1, cz + ri * math.sin(a0)); q01 = (cx + re * math.cos(a0), y1, cz + re * math.sin(a0))
        q10 = (cx + ri * math.cos(a1), y1, cz + ri * math.sin(a1)); q11 = (cx + re * math.cos(a1), y1, cz + re * math.sin(a1))
        tris += [q00, q01, q11, q00, q11, q10]
        md.face([(q00[0], y1, q00[2]), (q10[0], y1, q10[2]), (q11[0], y1, q11[2]), (q01[0], y1, q01[2])], (0, 1, 0))
        md.face([(q00[0], y1 - 0.4, q00[2]), (q01[0], y1 - 0.4, q01[2]), (q11[0], y1 - 0.4, q11[2]), (q10[0], y1 - 0.4, q10[2])], (0, -1, 0))
    COLISOES.append({"setor": nome, "tipo": "malha", "pos": [0.0, 0.0, 0.0],
                     "tris": [round(c, 3) for p_ in tris for c in p_]})
    COLISOES.append({"setor": nome, "tipo": "cilindro", "pos": [cx, (y0 + y1 + 3) / 2, cz], "raio": nucleo + 0.05,
                     "altura": y1 - y0 + 3.0})
    # piso de chegada embaixo (inteiro)
    COLISOES.append({"setor": nome, "tipo": "caixa", "pos": [cx, y0 - 0.25, cz], "tam": [2 * R, 0.5, 2 * R], "giro": 0.0,
                     "eixo": "", "ang": 0.0})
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
    # coroamento ameado (laje, parapeito e merlões), não coruchéu
    rc = R + 1.3
    cilindro(mt, (cx, 0, cz), rc, ytopo, ytopo + 0.45, lados=lados, tampa=True)
    cilindro(mp, (cx, 0, cz), rc, ytopo + 0.45, ytopo + 1.4, lados=lados, tampa=False)
    mp.b = 0.8
    for i in range(0, lados, 2):
        a = 2 * math.pi * (i + 0.5) / lados
        caixa(mp, (cx + (rc - 0.25) * math.cos(a), ytopo + 1.95, cz + (rc - 0.25) * math.sin(a)),
              (2 * math.pi * rc / lados * 0.95, 1.1, 0.5), giro=-a + math.pi / 2)
    mp.b = 0.0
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
    n_a, raios = 160, [980, 1400, 2100, 3200, 4500, 6000]
    rng = np.random.default_rng(5)
    fase = rng.uniform(0, 2 * np.pi, 6)
    vs, fs = [], []
    for j, r in enumerate(raios):
        for i in range(n_a):
            th = 2 * np.pi * i / n_a
            ond = sum(math.sin(k * th + fase[k - 1]) / (k * k) for k in range(1, 5))
            if j == 0:
                h = -60.0
            else:
                h = 90 + 110 * ond + 190 * math.sin(math.pi * min(1, (r - 950) / 4000)) * (0.75 + 0.25 * math.sin(2 * th + fase[0]))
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
    arrimos()
    ruina_marco()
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
