"""CINZA E AÇO — o RELEVO (versão 2).

Duas etapas separadas, nesta ordem:

1. GEOGRAFIA NATURAL (`natural`), sem olhar a planta. O maciço é um promontório que sobe de sul para
   norte entre dois vales, com um desfiladeiro ao sul (o rio corre no fundo) e serras ao longe:
     H = H0 + Σ A_i exp(-½ (u_i²/σu_i² + v_i²/σv_i²))       massas gaussianas ELÍPTICAS e giradas
       + fBm(p')   com   p' = p + A_w · N(p)                ruído fractal com domain warping
       + estratos (degraus de rocha nas encostas íngremes) + desfiladeiro escavado
   e depois erosão térmica (o material passa do ângulo de repouso e escorre) e uma erosão hidráulica
   leve (acúmulo de fluxo D8 numa grade de 8 m, canal ∝ √A). Nada de ridged: as serras são massas
   largas, não pináculos.

2. TERRAPLENAGEM (`terraplenar`). Os setores de piso plano com a mesma cota, vizinhos, formam um
   PLATÔ. A máscara é a distância assinada ao retângulo (min sobre os setores do platô); dentro de
   d < MARGEM o chão é a cota do platô menos FOLGA (fica embaixo da laje). Fora, onde a terra natural
   está perto da cota (|ΔH| < 2,5 m), H = (1-w)·H_natural + w·H_platô com w = 1 - smoothstep(d/B);
   onde está longe, a borda é um MURO DE ARRIMO (ver muros.py) e a terra fica natural.
   Escadas cortam a terra embaixo delas; salas subterrâneas ficam com 6 m de rocha por cima.
"""
import math
import time

import numpy as np

TER_N = 1025
TER_X0, TER_Z0 = -1000.0, -1050.0
TER_LADO = 2000.0
TER_PASSO = TER_LADO / (TER_N - 1)
COL_X0, COL_Z0, COL_NX, COL_NZ = -260.0, -380.0, 521, 721     # miolo em 1 m (colisão)

H0 = -48.0                 # o fundo dos vales em volta
FOLGA = 0.6                # a terra fica isto abaixo da laje
MARGEM = 3.0               # o platô passa isto da parede do setor
BANDA = 8.0                # transição suave onde a terra natural está perto da cota
DELTA_SUAVE = 2.5          # até este desnível a borda é talude suave; acima, muro de arrimo
ROCHA_SOBRE_SUB = 6.0
TUNEL_ALTO = 6.0           # m: do piso de um setor subterrâneo ao topo da laje do teto dele
ELEVADO = 10.0             # platô que fica mais que isto acima da terra natural é CONSTRUÍDO (terraço sobre
                           # abóbadas): não vira chão terraplenado nem socalco, a terra fica embaixo
LIMITE_SOCALCO = 16.0      # o socalco aterra ou corta no máximo isto; além, fica a encosta natural
ALCANCE = 34.0             # até onde o rótulo de um platô alcança (cobre os vãos largos dentro da muralha)

# ---------------------------------------------------------------- as massas (projeto do maciço)
# (cx, cz, σu, σv, giro em graus, amplitude). u é o eixo girado de `giro` a partir de +x.
MACICO = [
    (-15, -60, 170, 250, 8, 40.0),       # o corpo do promontório, alongado N-S
    (10, -245, 100, 70, -15, 22.0),      # o cume
    (-10, 330, 260, 120, 0, 32.0),       # o planalto do sul, do outro lado do desfiladeiro
]
# BANCADAS: camadas de rocha resistente que a erosão deixou como degraus do maciço (mesas de topo
# quase plano e escarpa nas bordas). (cx, cz, meia largura a, meia profundidade b, giro, cota do topo,
# inclinação da escarpa). A borda é uma superelipse de expoente 4, entortada pelo domain warping.
BANCADAS = [
    (28, 140, 70, 30, 0, -1.2, 0.8),     # o ombro da entrada, sobre o desfiladeiro
    (-80, 128, 38, 54, 4, 10.6, 0.8),    # a bancada da vila
    (2, 78, 76, 30, 0, 10.6, 0.8),       # a bancada do mercado e da horta
    (8, -26, 92, 72, -4, 28.6, 0.9),     # a plataforma da fortaleza
    (18, -138, 74, 30, 0, 44.4, 1.1),    # a bancada do palácio
    (8, -222, 108, 50, -6, 62.0, 1.3),   # o pé do cume
    (-68, -208, 46, 30, 8, 86.0, 1.5),   # a rocha do trono
    (26, -252, 28, 22, 0, 84.0, 1.4),    # a rocha da menagem
    (78, -224, 28, 26, 0, 74.0, 1.2),    # o esporão do jardim suspenso
    (-10, 280, 120, 46, 0, -1.4, 0.5),   # a esplanada de chegada, na borda sul do desfiladeiro
]
SERRAS = [
    # longe: maciços largos, não cones (cx, cz, σu, σv, giro, A)
    (-620, -520, 260, 160, 35, 310.0), (-200, -820, 330, 140, -10, 260.0), (420, -760, 260, 150, 25, 290.0),
    (760, -260, 170, 300, 5, 240.0), (-820, 80, 160, 330, -5, 230.0), (650, 380, 220, 140, -30, 150.0),
    (-520, 600, 260, 120, 10, 120.0), (100, -560, 160, 90, 0, 120.0), (-300, -400, 120, 90, 50, 90.0),
    (330, 430, 55, 45, 0, 60.0),        # o morro da TORRE ARRUINADA, do outro lado do desfiladeiro
]
# o desfiladeiro: polilinha do rio ao sul, profundidade e meia largura no lábio
GARGANTA = [(-1000, 360), (-760, 300), (-560, 318), (-380, 262), (-240, 262), (-120, 228), (-40, 204),
            (40, 204), (120, 222), (200, 212), (300, 252), (420, 238), (560, 290), (760, 270), (1000, 330)]
GARGANTA_FUNDO = -58.0
GARGANTA_MEIA = 30.0
VALE_OESTE = [(-140, 236), (-210, 160), (-196, 60), (-250, -40), (-236, -160), (-300, -280), (-290, -420),
              (-380, -560), (-430, -1050)]
VALE_LESTE = [(150, 226), (196, 120), (178, 20), (232, -80), (214, -200), (270, -320), (250, -460),
              (330, -1050)]
CAMPO = (-40, 236, 40, 300)          # a esplanada de chegada, ao sul da ponte


def grade(n=TER_N, x0=TER_X0, z0=TER_Z0, passo=TER_PASSO):
    xs = x0 + np.arange(n) * passo
    zs = z0 + np.arange(n) * passo
    return np.meshgrid(xs, zs)


class Ruido:
    """Ruído de valor em pontos quaisquer (tabela 256x256, interpolação quíntica)."""

    def __init__(s, semente):
        r = np.random.default_rng(semente)
        s.t = r.standard_normal((256, 256)).astype(np.float32)

    def __call__(s, x, z, celula):
        fx = x / celula; fz = z / celula
        ix = np.floor(fx).astype(np.int64); iz = np.floor(fz).astype(np.int64)
        tx = fx - ix; tz = fz - iz
        tx = tx * tx * tx * (tx * (tx * 6 - 15) + 10)
        tz = tz * tz * tz * (tz * (tz * 6 - 15) + 10)
        a = s.t[iz & 255, ix & 255]; b = s.t[iz & 255, (ix + 1) & 255]
        c = s.t[(iz + 1) & 255, ix & 255]; d = s.t[(iz + 1) & 255, (ix + 1) & 255]
        return (a * (1 - tx) + b * tx) * (1 - tz) + (c * (1 - tx) + d * tx) * tz

    def fbm(s, x, z, celula, oitavas=5, ganho=0.5):
        h = np.zeros_like(x, dtype=np.float32)
        amp, tot = 1.0, 0.0
        for o in range(oitavas):
            h += amp * s(x + 37.1 * o, z - 19.7 * o, celula / (2 ** o))
            tot += amp
            amp *= ganho
        return h / tot


def gauss_eliptica(X, Z, cx, cz, su, sv, giro, A):
    g = math.radians(giro)
    dx, dz = X - cx, Z - cz
    u = dx * math.cos(g) + dz * math.sin(g)
    v = -dx * math.sin(g) + dz * math.cos(g)
    return A * np.exp(-0.5 * (u * u / (su * su) + v * v / (sv * sv)))


def dist_polilinha(X, Z, pts):
    d = np.full(X.shape, 1e9, np.float32)
    for (ax, az), (bx, bz) in zip(pts[:-1], pts[1:]):
        vx, vz = bx - ax, bz - az
        L2 = vx * vx + vz * vz
        t = np.clip(((X - ax) * vx + (Z - az) * vz) / L2, 0, 1)
        dx = X - (ax + t * vx); dz = Z - (az + t * vz)
        d = np.minimum(d, np.sqrt(dx * dx + dz * dz))
    return d


def smin(a, b, k):
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0, 1)
    return b * (1 - h) + a * h - k * h * (1 - h)


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


def erosao_termica(H, iters=40, talude=0.9, taxa=0.25, passo=TER_PASSO, mascara=None):
    """Onde a diferença para o vizinho passa o ângulo de repouso (talude·passo), metade do excesso
    escorre. Quatro vizinhos, vetorizado; `mascara` (0..1) diz onde a erosão age."""
    lim = talude * passo
    for _ in range(iters):
        dH = np.zeros_like(H)
        for eixo, desl in ((0, 1), (0, -1), (1, 1), (1, -1)):
            viz = np.roll(H, desl, axis=eixo)
            d = H - viz
            mv = np.where(d > lim, (d - lim) * taxa * 0.5, 0.0)
            dH -= mv
            dH += np.roll(mv, -desl, axis=eixo)
        if mascara is not None:
            dH *= mascara
        H = H + dH
    return H


def erosao_hidraulica(H, k=0.9, passo_grosso=4, mascara=None):
    """Acúmulo de fluxo D8 numa grade 4x mais grossa (≈ 8 m): cada célula, da mais alta para a mais
    baixa, passa a água acumulada para o vizinho mais baixo. O canal escava k·√(A/1000) metros."""
    Hg = H[::passo_grosso, ::passo_grosso]
    n, m = Hg.shape
    ordem = np.argsort(-Hg, axis=None)
    A = np.ones(n * m, np.float32)
    hv = Hg.ravel()
    viz = [(-1, -1), (-1, 0), (-1, 1), (0, -1), (0, 1), (1, -1), (1, 0), (1, 1)]
    for idx in ordem:
        i, j = divmod(int(idx), m)
        melhor, alvo = 0.0, -1
        for di, dj in viz:
            ii, jj = i + di, j + dj
            if 0 <= ii < n and 0 <= jj < m:
                q = ii * m + jj
                dd = (hv[idx] - hv[q]) / (1.414 if di and dj else 1.0)
                if dd > melhor:
                    melhor, alvo = dd, q
        if alvo >= 0:
            A[alvo] += A[idx]
    A = A.reshape(n, m)
    canal = k * np.sqrt(A / 1000.0)
    canal = np.minimum(canal, 6.0)
    # volta para a grade fina (bilinear simples por repetição + suavização)
    C = np.kron(canal, np.ones((passo_grosso, passo_grosso), np.float32))[:H.shape[0], :H.shape[1]]
    for _ in range(2):
        C = (C + np.roll(C, 1, 0) + np.roll(C, -1, 0) + np.roll(C, 1, 1) + np.roll(C, -1, 1)) / 5.0
    if mascara is not None:
        C *= mascara
    return H - C


def natural(semente=1207):
    """A montanha sem nenhuma construção."""
    t0 = time.time()
    X, Z = grade()
    R = Ruido(semente)
    # domain warping: o ponto é empurrado por um campo vetorial de ruído antes de tudo
    wx = 55.0 * R.fbm(X, Z, 300.0, 3)
    wz = 55.0 * R.fbm(X + 511.0, Z - 233.0, 300.0, 3)
    Xw, Zw = X + wx, Z + wz
    Xb, Zb = X + wx * 0.3, Z + wz * 0.3      # as bancadas entortam menos (a borda fica onde a rocha está)
    H = np.full(X.shape, H0, np.float32)
    for g in MACICO:
        H += gauss_eliptica(Xw, Zw, *g)
    for (cx, cz, a, b, giro, topo, incl) in BANCADAS:
        gr = math.radians(giro)
        dx, dz = Xb - cx, Zb - cz
        u = (dx * math.cos(gr) + dz * math.sin(gr)) / a
        v = (-dx * math.sin(gr) + dz * math.cos(gr)) / b
        d = ((np.abs(u) ** 3 + np.abs(v) ** 3) ** (1 / 3) - 1.0) * min(a, b)    # quinas arredondadas
        mesa = topo - incl * np.maximum(d, 0.0) - 0.004 * np.maximum(-d, 0.0) ** 1.5
        H = -smin(-H, -mesa, 5.0)                  # máximo suave: a bancada aflora do maciço
    for g in SERRAS:
        H += gauss_eliptica(Xw, Zw, *g)
    # fBm: forma média (frequência baixa) e rugosidade, maior longe da cidadela
    r = np.sqrt((X - 0) ** 2 + ((Z + 40) / 1.2) ** 2)
    longe = smoothstep(260.0, 700.0, r)
    H += (6.0 + 34.0 * longe) * R.fbm(Xw * 1.0, Zw * 1.0, 220.0, 6, 0.5)
    H += (1.4 + 4.0 * longe) * R.fbm(Xw, Zw, 28.0, 4, 0.5)
    # vales laterais e o desfiladeiro (perfil em U com paredões), unidos por min suave
    for linha, fundo, meia, expo in ((VALE_OESTE, -40.0, 70.0, 1.3), (VALE_LESTE, -34.0, 80.0, 1.2),
                                     (GARGANTA, GARGANTA_FUNDO, GARGANTA_MEIA, 2.6)):
        d = dist_polilinha(Xb, Zb, linha) if linha is GARGANTA else dist_polilinha(Xw, Zw, linha)
        meia_v = meia * (1.0 + 0.35 * R.fbm(X - 900.0, Z + 400.0, 160.0, 3))
        perfil = fundo + np.clip(d / meia_v, 0, None) ** expo * (60.0) + 6.0 * R.fbm(X, Z, 60.0, 3)
        H = smin(H, perfil, 8.0)
    # estratos: nas encostas íngremes a rocha se parte em bancadas (dolomito, xisto)
    gz, gx = np.gradient(H, TER_PASSO)
    incl = np.sqrt(gx * gx + gz * gz)
    hs = 13.0                                    # camadas grossas: degraus poucos e legíveis
    desvio = 5.0 * R.fbm(X + 300.0, Z - 700.0, 140.0, 3)   # as camadas ondulam, não seguem a curva de nível
    t = (H + desvio) / hs
    f = t - np.floor(t)
    degrau = (np.floor(t) + smoothstep(0.2, 0.8, f)) * hs - desvio
    w = smoothstep(0.7, 1.3, incl) * 0.4
    H = H * (1 - w) + degrau * w
    # erosão: térmica em tudo, hidráulica fora do miolo
    H = erosao_termica(H, iters=30, talude=1.1)
    H = erosao_hidraulica(H, k=1.1, mascara=smoothstep(200.0, 420.0, r))
    H = erosao_termica(H, iters=10, talude=1.0)
    print("  relevo natural: %.1f s; altura %.0f..%.0f" % (time.time() - t0, H.min(), H.max()))
    return H.astype(np.float32), X, Z


def amostrar(H, x, z, x0=TER_X0, z0=TER_Z0, passo=TER_PASSO):
    n = H.shape[0]
    fx = (np.asarray(x, dtype=np.float64) - x0) / passo
    fz = (np.asarray(z, dtype=np.float64) - z0) / passo
    j = np.clip(np.floor(fx).astype(int), 0, H.shape[1] - 2)
    i = np.clip(np.floor(fz).astype(int), 0, n - 2)
    tx = np.clip(fx - j, 0, 1); tz = np.clip(fz - i, 0, 1)
    return (H[i, j] * (1 - tx) + H[i, j + 1] * tx) * (1 - tz) + (H[i + 1, j] * (1 - tx) + H[i + 1, j + 1] * tx) * tz


def sdf_ret(X, Z, s):
    qx = np.abs(X - s.x) - s.w / 2
    qz = np.abs(Z - s.z) - s.d / 2
    fora = np.sqrt(np.maximum(qx, 0) ** 2 + np.maximum(qz, 0) ** 2)
    return fora + np.minimum(np.maximum(qx, qz), 0)


PLANO = ("ROOM", "COURTYARD", "STREET", "DISTRICT", "LOOKOUT")


def plato_de(s):
    """Que setores viram chão terraplenado (plano)."""
    return s.classe in PLANO and not s.sub and not s.helice


def platos(L):
    """Agrupa os setores planos de mesma cota que ficam a menos de 2·MARGEM + 1 m um do outro."""
    sal = [s for s in L.salas.values() if plato_de(s)]
    grupos = []
    for s in sal:
        junto = []
        for g in grupos:
            if abs(g["y"] - s.piso) > 0.01:
                continue
            for o in g["salas"]:
                dx = max(o.x0() - s.x1(), s.x0() - o.x1(), 0)
                dz = max(o.z0() - s.z1(), s.z0() - o.z1(), 0)
                if math.hypot(dx, dz) < 2 * MARGEM + 1.0:
                    junto.append(g)
                    break
        if not junto:
            grupos.append({"y": s.piso, "salas": [s]})
        else:
            g0 = junto[0]
            g0["salas"].append(s)
            for g in junto[1:]:
                g0["salas"] += g["salas"]
                grupos.remove(g)
    for k, g in enumerate(grupos):
        g["id"] = k
        g["x0"] = min(o.x0() for o in g["salas"]) - ALCANCE
        g["x1"] = max(o.x1() for o in g["salas"]) + ALCANCE
        g["z0"] = min(o.z0() for o in g["salas"]) - ALCANCE
        g["z1"] = max(o.z1() for o in g["salas"]) + ALCANCE
    return grupos


def janela(g, X):
    j0 = max(0, int((g["x0"] - TER_X0) / TER_PASSO)); j1 = min(TER_N, int((g["x1"] - TER_X0) / TER_PASSO) + 2)
    i0 = max(0, int((g["z0"] - TER_Z0) / TER_PASSO)); i1 = min(TER_N, int((g["z1"] - TER_Z0) / TER_PASSO) + 2)
    return slice(i0, i1), slice(j0, j1)


def no_poligono(x, z, poly):
    dentro = np.zeros(np.shape(x), bool)
    n = len(poly)
    for k in range(n):
        x1, z1 = poly[k]
        x2, z2 = poly[(k + 1) % n]
        if z1 == z2:
            continue
        c = (z1 > z) != (z2 > z)
        xi = x1 + (z - z1) * (x2 - x1) / (z2 - z1)
        dentro ^= c & (x < xi)
    return dentro


def recinto(L, poly, centro, x, z, melhor_d):
    """Células que viram SOCALCO (terraço de arrimo): dentro da muralha, rotuladas por um platô, fora do
    adarve e da ponte e não do lado de fora de um adarve (ali a terra natural desce pela encosta)."""
    m = no_poligono(x, z, poly) & (melhor_d < 1e8)
    for s in L.salas.values():
        if s.sub or s.classe not in ("WALL_WALK", "BRIDGE"):
            continue
        m &= ~(sdf_ret(x, z, s) < 1.5)
        if s.classe != "WALL_WALK":
            continue
        if s.d >= s.w:     # adarve norte-sul: o lado de fora é o que se afasta do centro em x
            banda = (z > s.z0() - 8) & (z < s.z1() + 8)
            fora = (x > s.x1() - 0.5) if s.x > centro[0] else (x < s.x0() + 0.5)
        else:
            banda = (x > s.x0() - 8) & (x < s.x1() + 8)
            fora = (z > s.z1() - 0.5) if s.z > centro[1] else (z < s.z0() + 0.5)
        m &= ~(banda & fora)
    return m


def rotulos(grupos, x, z):
    """Para uma grade qualquer: distância ao platô mais próximo, o id dele e a cota."""
    melhor_d = np.full(np.shape(x), 1e9, np.float32)
    rot = np.full(np.shape(x), -1, np.int32)
    for g in grupos:
        if g.get("elevado"):
            continue
        d = np.full(np.shape(x), 1e9, np.float32)
        for s in g["salas"]:
            d = np.minimum(d, sdf_ret(x, z, s))
        d = np.where((x >= g["x0"]) & (x <= g["x1"]) & (z >= g["z0"]) & (z <= g["z1"]), d, 1e9)
        ganha = d < melhor_d
        melhor_d[ganha] = d[ganha]
        rot[ganha] = g["id"]
    return melhor_d, rot


def terraplenar(L, Hn, X, Z, poligono=None, centro=None):
    """Platôs, socalcos dentro da muralha, cortes sob as escadas e rocha sobre o subterrâneo."""
    H = Hn.copy()
    grupos = platos(L)
    # 1. a distância assinada de cada célula ao platô mais próximo (min sobre os setores dele)
    melhor_d = np.full(H.shape, 1e9, np.float32)
    alvo = np.zeros(H.shape, np.float32)
    for g in grupos:
        amostras = []
        for s in g["salas"]:
            for u in np.linspace(0.1, 0.9, 5):
                for v in np.linspace(0.1, 0.9, 5):
                    amostras.append((s.x0() + u * s.w, s.z0() + v * s.d))
        nat = amostrar(Hn, [a[0] for a in amostras], [a[1] for a in amostras])
        g["elevado"] = bool(g["y"] - FOLGA - float(np.median(nat)) > ELEVADO)
    for g in grupos:
        if g["elevado"]:
            continue
        si, sj = janela(g, X)
        x, z = X[si, sj], Z[si, sj]
        d = np.full(x.shape, 1e9, np.float32)
        for s in g["salas"]:
            d = np.minimum(d, sdf_ret(x, z, s))
        md = melhor_d[si, sj]
        ganha = d < md
        md[ganha] = d[ganha]
        alvo[si, sj][ganha] = g["y"] - FOLGA
        g["sdf_max"] = float(d.max())
    dentro = melhor_d < MARGEM
    # 2. transição: perto da cota é talude suave; longe é arrimo (terra natural, muro na borda)
    delta = np.abs(Hn - alvo)
    banda = (melhor_d >= MARGEM) & (melhor_d < MARGEM + BANDA)
    w = (1 - smoothstep(MARGEM, MARGEM + BANDA, melhor_d)) * np.clip(1 - (delta - DELTA_SUAVE) / 1.5, 0, 1)
    H = np.where(banda, Hn * (1 - w) + alvo * w, H)
    H = np.where(dentro, alvo, H)
    # 2b. socalcos: dentro da muralha não sobra encosta solta entre platôs; cada célula fica na cota do
    #     platô mais próximo (degrau vertical na divisa, coberto por um muro de arrimo)
    if poligono is not None:
        xs = [p[0] for p in poligono]; zs = [p[1] for p in poligono]
        j0 = max(0, int((min(xs) - TER_X0) / TER_PASSO)); j1 = min(TER_N, int((max(xs) - TER_X0) / TER_PASSO) + 2)
        i0 = max(0, int((min(zs) - TER_Z0) / TER_PASSO)); i1 = min(TER_N, int((max(zs) - TER_Z0) / TER_PASSO) + 2)
        rc = recinto(L, poligono, centro, X[i0:i1, j0:j1], Z[i0:i1, j0:j1], melhor_d[i0:i1, j0:j1])
        rc &= np.abs(alvo[i0:i1, j0:j1] - Hn[i0:i1, j0:j1]) < LIMITE_SOCALCO
        H[i0:i1, j0:j1] = np.where(rc, alvo[i0:i1, j0:j1], H[i0:i1, j0:j1])
        dentro[i0:i1, j0:j1] |= rc
    # 2c. platôs construídos: a terra fica onde está, só nunca acima da laje
    for g in grupos:
        if not g["elevado"]:
            continue
        for s in g["salas"]:
            m = MARGEM
            j0 = max(0, int((s.x0() - m - TER_X0) / TER_PASSO)); j1 = min(TER_N, int((s.x1() + m - TER_X0) / TER_PASSO) + 2)
            i0 = max(0, int((s.z0() - m - TER_Z0) / TER_PASSO)); i1 = min(TER_N, int((s.z1() + m - TER_Z0) / TER_PASSO) + 2)
            H[i0:i1, j0:j1] = np.minimum(H[i0:i1, j0:j1], g["y"] - FOLGA)
    # 3. escadas, rampas e o adarve: a terra nunca passa acima delas
    for s in L.salas.values():
        if s.sub or s.helice or plato_de(s) or s.classe == "BRIDGE":
            continue
        m = 1.5
        j0 = max(0, int((s.x0() - m - TER_X0) / TER_PASSO)); j1 = min(TER_N, int((s.x1() + m - TER_X0) / TER_PASSO) + 2)
        i0 = max(0, int((s.z0() - m - TER_Z0) / TER_PASSO)); i1 = min(TER_N, int((s.z1() + m - TER_Z0) / TER_PASSO) + 2)
        x, z = X[i0:i1, j0:j1], Z[i0:i1, j0:j1]
        if s.rampa:
            if s.rampa["eixo"] == "x":
                t = np.clip((x - s.x0()) / s.w, 0, 1)
            else:
                t = np.clip((z - s.z0()) / s.d, 0, 1)
            y = s.piso + (s.rampa["para"] - s.piso) * t
        else:
            y = np.full(x.shape, s.piso, np.float32)
        folga = 2.0 if s.classe == "WALL_WALK" else FOLGA
        H[i0:i1, j0:j1] = np.minimum(H[i0:i1, j0:j1], y - folga)
    # 4. o subterrâneo: rocha por cima do teto (sem furar um platô, que manda). Onde a terra não dá
    #    para cobrir o túnel (a ponta de cima de uma escada que mergulha), quem resolve é o FURO
    #    (terreno.furos no JSON): a colisão e a malha da terra não existem dentro do túnel.
    for s in L.salas.values():
        if not s.sub:
            continue
        m = 3.0
        j0 = max(0, int((s.x0() - m - TER_X0) / TER_PASSO)); j1 = min(TER_N, int((s.x1() + m - TER_X0) / TER_PASSO) + 2)
        i0 = max(0, int((s.z0() - m - TER_Z0) / TER_PASSO)); i1 = min(TER_N, int((s.z1() + m - TER_Z0) / TER_PASSO) + 2)
        x, z = X[i0:i1, j0:j1], Z[i0:i1, j0:j1]
        if s.rampa:
            t = np.clip((x - s.x0()) / s.w, 0, 1) if s.rampa["eixo"] == "x" else np.clip((z - s.z0()) / s.d, 0, 1)
            y = s.piso + (s.rampa["para"] - s.piso) * t
        else:
            y = np.full(x.shape, s.piso, np.float32)
        bloco = H[i0:i1, j0:j1]
        livre = ~dentro[i0:i1, j0:j1]
        cobrir = livre & (bloco < y + TUNEL_ALTO + ROCHA_SOBRE_SUB)
        bloco[cobrir] = (y + TUNEL_ALTO + ROCHA_SOBRE_SUB)[cobrir]
    # 5. a esplanada de chegada
    c = CAMPO
    j0 = int((c[0] - TER_X0) / TER_PASSO); j1 = int((c[2] - TER_X0) / TER_PASSO) + 2
    i0 = int((c[1] - TER_Z0) / TER_PASSO); i1 = int((c[3] - TER_Z0) / TER_PASSO) + 2
    x, z = X[i0 - 6:i1 + 6, j0 - 6:j1 + 6], Z[i0 - 6:i1 + 6, j0 - 6:j1 + 6]
    dx = np.maximum(np.maximum(c[0] - x, x - c[2]), 0); dz = np.maximum(np.maximum(c[1] - z, z - c[3]), 0)
    d = np.sqrt(dx * dx + dz * dz)
    w = 1 - smoothstep(0, 10, d)
    blk = H[i0 - 6:i1 + 6, j0 - 6:j1 + 6]
    H[i0 - 6:i1 + 6, j0 - 6:j1 + 6] = blk * (1 - w) + (-0.8) * w
    return H.astype(np.float32), grupos, melhor_d, alvo
