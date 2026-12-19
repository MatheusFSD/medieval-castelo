#!/usr/bin/env python3
"""CINZA E AÇO — gerador da CIDADELA, versão 2 (platôs horizontais sobre um maciço natural).

Roda com o python do sistema (numpy):   python3 tools/cidadela/cidadela.py

A ordem é a do projeto, e cada etapa só usa as anteriores:
  1. RELEVO NATURAL   relevo.natural(): o promontório, os vales, o desfiladeiro, as serras — sem a planta
  2. PLANTA           planta.planta(): setores com CLASSE, em platôs de cota constante; só escadas,
                      rampas e pontes têm desnível (ver planta.py)
  3. TERRAPLENAGEM    relevo.terraplenar(): platôs por distância assinada + smoothstep, cortes sob as
                      escadas, rocha sobre o subterrâneo
  4. MUROS            muros.muralha() e muros.arrimos(): a muralha pela borda da união suave dos setores,
                      torres só onde a terra sustenta, muros de arrimo onde o platô corta ou aterra
  5. GRAFO            alcance (BFS) com e sem atalhos, articulações, ciclos, A* do percurso, Q dos atalhos
  6. MIRANTES         varredura de horizonte contra o relevo E as caixas das construções
  7. SAÍDAS           assets/cidadela/cidadela.json, terreno_2m.bin, terreno_1m.bin, docs/cidadela/*.svg

As versões antigas (anel de Fourier, recozimento simulado sobre a planta-tartaruga) estão na branch
cidadela-v1.
"""
import json
import math
import os
import random
import sys
import time

import numpy as np

AQUI = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, AQUI)
import planta as PL          # noqa: E402
import relevo as RV          # noqa: E402
import muros as MU           # noqa: E402
from relevo import TER_N, TER_X0, TER_Z0, TER_LADO, TER_PASSO, COL_X0, COL_Z0, COL_NX, COL_NZ, amostrar  # noqa

PROJETO = os.path.abspath(os.path.join(AQUI, "..", ".."))
SAIDA = os.path.join(PROJETO, "assets", "cidadela")
DOCS = os.path.join(PROJETO, "docs", "cidadela")
SEMENTE = 1207

VEL_CORRER = 5.4
VEL_ANDAR = 3.8
CUSTO_CORRER = 18.0
RECUPERA = 15.0
FRACAO_CORRENDO = RECUPERA / (CUSTO_CORRER + RECUPERA)
VEL_EFETIVA = FRACAO_CORRENDO * VEL_CORRER + (1 - FRACAO_CORRENDO) * VEL_ANDAR
ARENA, PASSAGEM, EMBOSCADA, ESTREITO = PL.ARENA, PL.PASSAGEM, PL.EMBOSCADA, PL.ESTREITO

ROTA = ["ponte", "barbaca", "patio_entrada", "escada_vila", "vila", "becos", "rua_becos", "mercado",
        "patamar_escadaria", "portao_interno", "patio_armas", "c_capela", "capela", "sacristia", "cozinha",
        "salao", "enfermaria", "salao", "biblioteca", "salao", "patio_armas", "armaria",
        "escada_masmorra", "celas", "tortura", "c_pomar_sobe", "pomar", "escada_adarve", "adarve_leste",
        "torre_nordeste", "adarve_norte", "torre_base", "patamar", "escada_t2", "antecamara", "trono"]
DESVIOS = [("patio_entrada", "cocheira"), ("vila", "mirante_desfiladeiro"), ("mercado", "horta"),
           ("capela", "terraco_capela"), ("celas", "criptas"), ("patamar", "jardim_alto"),
           ("patamar", "terraco_menagem"), ("adarve_leste", "torre_leste")]
LUTA = {ARENA: 75, EMBOSCADA: 55, ESTREITO: 30, PASSAGEM: 10, "chefe": 300}
EXPLORA = {"mirante": 25, "sala": 8}
IDS_41 = ["ponte", "barbaca", "patio_entrada", "vila", "becos", "estabulos", "cocheira", "c_mercado", "mercado",
          "horta", "c_capela", "capela", "portao_interno", "patio_armas", "cozinha", "armaria", "salao",
          "c_enfermaria", "enfermaria", "c_biblioteca", "biblioteca", "escada_masmorra", "celas", "tortura",
          "c_criptas", "criptas", "c_pomar_sobe", "pomar", "c_pomar", "escada_adarve", "adarve_leste", "c_atalho",
          "adarve_norte", "torre_base", "escada_t1", "patamar", "escada_t2", "c_jardim", "jardim_alto",
          "antecamara", "trono"]
RUINA = (330.0, 430.0)           # a torre arruinada no morro do outro lado do desfiladeiro


# ======================================================================== GRAFO E TEMPO
def no_porta(p):
    return "%s|%s" % (p["a"], p["b"])


def velocidade(s):
    """Velocidade efetiva (m/s) por um setor, sem contar luta. O player não perde velocidade em
    rampa (move_and_slide mantém o módulo); o que pesa é a resistência e as curvas."""
    if s.tipo == "helice":
        return VEL_EFETIVA * 0.8          # curva fechada o tempo todo
    if s.inclinacao() > 0.35:
        return VEL_EFETIVA * 0.92         # degrau íngreme: o jogador solta o correr
    return VEL_EFETIVA * (1.0 if s.aberto else 0.95)


TORTUOSIDADE = {"vila": 1.6, "becos": 1.35, "mercado": 1.15, "cozinha": 1.25, "biblioteca": 1.3,
                "criptas": 1.3, "celas": 1.25, "pomar": 1.2, "jardim_alto": 1.2, "enfermaria": 1.2}


def grafo(L, incluir_atalhos=True, abertos=None):
    """Grafo de PORTAS: os nós são as portas (e o centro de cada setor); as arestas atravessam um
    setor de porta a porta. Peso = tempo. Atalhos: com `abertos` (conjunto de ids) só esses
    passam; sem, todos; `incluir_atalhos=False` tira os setores-atalho do grafo."""
    ids_atalho = {a["id"]: a for a in L.atalhos}
    adj = {}
    pos = {}

    def liga(u, v, t):
        adj.setdefault(u, []).append((v, t))
        adj.setdefault(v, []).append((u, t))

    portas_por_sala = {}
    for p in L.portas:
        n = no_porta(p)
        A = L.salas[p["a"]]
        x, z = A.ponto_lado(p["la"], p["pa"])
        pos[n] = (x, p["y"], z)
        portas_por_sala.setdefault(p["a"], []).append(n)
        portas_por_sala.setdefault(p["b"], []).append(n)
    for nome, s in L.salas.items():
        c = "@" + nome
        pos[c] = (s.x, s.altura_em(s.x, s.z), s.z)
        if not incluir_atalhos and nome in ids_atalho:
            continue
        if abertos is not None and nome in ids_atalho and nome not in abertos:
            continue
        v = velocidade(s)
        k = TORTUOSIDADE.get(nome, 1.12)
        nos = portas_por_sala.get(nome, []) + [c]
        for i in range(len(nos)):
            for j in range(i + 1, len(nos)):
                a, b = pos[nos[i]], pos[nos[j]]
                if s.tipo == "helice":
                    dy = abs(a[1] - b[1])
                    dist = max(dy / 0.567 * 1.0, 2.0)     # ao longo da linha de passo
                else:
                    dist = math.dist(a, b) * k
                liga(nos[i], nos[j], dist / v)
    return adj, pos


def dijkstra(adj, ini):
    import heapq
    dist = {ini: 0.0}
    ant = {}
    h = [(0.0, ini)]
    while h:
        d, u = heapq.heappop(h)
        if d > dist.get(u, 1e18):
            continue
        for v, w in adj.get(u, []):
            nd = d + w
            if nd < dist.get(v, 1e18):
                dist[v] = nd
                ant[v] = u
                heapq.heappush(h, (nd, v))
    return dist, ant


def astar(adj, pos, ini, fim, vmax=VEL_CORRER):
    """A* 3D: heurística = distância em linha reta no espaço / velocidade máxima (admissível)."""
    import heapq
    g = {ini: 0.0}
    ant = {}
    h = [(math.dist(pos[ini], pos[fim]) / vmax, ini)]
    expandidos = 0
    while h:
        f, u = heapq.heappop(h)
        if u == fim:
            break
        expandidos += 1
        for v, w in adj.get(u, []):
            ng = g[u] + w
            if ng < g.get(v, 1e18):
                g[v] = ng
                ant[v] = u
                heapq.heappush(h, (ng + math.dist(pos[v], pos[fim]) / vmax, v))
    cam = [fim]
    while cam[-1] in ant:
        cam.append(ant[cam[-1]])
    return g.get(fim, math.inf), cam[::-1], expandidos


def grafo_salas(L, incluir_atalhos=True):
    ids = {a["id"] for a in L.atalhos}
    viz = {n: set() for n in L.salas}
    for p in L.portas:
        if not incluir_atalhos and (p["a"] in ids or p["b"] in ids):
            continue
        viz[p["a"]].add(p["b"]); viz[p["b"]].add(p["a"])
    return viz


def bfs(viz, ini):
    camada = {ini: 0}
    fila = [ini]
    while fila:
        u = fila.pop(0)
        for v in viz[u]:
            if v not in camada:
                camada[v] = camada[u] + 1
                fila.append(v)
    return camada


def articulacoes(viz):
    """Tarjan: vértices cuja remoção desconecta o grafo."""
    sys.setrecursionlimit(10000)
    disc, low, ap = {}, {}, set()
    t = [0]

    def dfs(u, pai):
        disc[u] = low[u] = t[0]; t[0] += 1
        filhos = 0
        for v in viz[u]:
            if v not in disc:
                filhos += 1
                dfs(v, u)
                low[u] = min(low[u], low[v])
                if pai is not None and low[v] >= disc[u]:
                    ap.add(u)
            elif v != pai:
                low[u] = min(low[u], disc[v])
        if pai is None and filhos > 1:
            ap.add(u)

    for n in viz:
        if n not in disc and viz[n]:
            dfs(n, None)
    return sorted(ap)


def mst(L, adj_tempo):
    """Kruskal no grafo de salas, peso = tempo de centro a centro. Só ajuda a ler quais ligações
    são 'espinha' e quais fecham laço."""
    arestas = []
    for p in L.portas:
        a, b = L.salas[p["a"]], L.salas[p["b"]]
        w = math.dist((a.x, a.piso, a.z), (b.x, b.piso, b.z))
        arestas.append((w, p["a"], p["b"]))
    pai = {n: n for n in L.salas}

    def acha(n):
        while pai[n] != n:
            pai[n] = pai[pai[n]]
            n = pai[n]
        return n
    arv, laco = [], []
    for w, a, b in sorted(arestas):
        ra, rb = acha(a), acha(b)
        if ra != rb:
            pai[ra] = rb
            arv.append((a, b))
        else:
            laco.append((a, b))
    return arv, laco


# A rota PRETENDIDA de uma corrida que dá certo (o caminho principal, em ordem). Os DESVIOS são
# idas-e-voltas opcionais: o tempo deles conta como EXPLORAÇÃO, não como deslocamento.

def tempo_desvios(L, abertos=frozenset()):
    adj, pos = grafo(L, abertos=set(abertos))
    tot = 0.0
    for a, b in DESVIOS:
        tot += 2 * astar(adj, pos, "@" + a, "@" + b)[0]
    return tot


def tempo_rota(L, rota=ROTA, abertos=frozenset()):
    adj, pos = grafo(L, abertos=set(abertos))
    total = 0.0
    trechos = []
    dist_m = 0.0
    for a, b in zip(rota[:-1], rota[1:]):
        d, cam, _ = astar(adj, pos, "@" + a, "@" + b)
        if d == math.inf:
            return math.inf, [], 0.0
        total += d
        for u, v in zip(cam[:-1], cam[1:]):
            dist_m += math.dist(pos[u], pos[v])
        trechos.append((b, total))
    return total, trechos, dist_m


def q_atalhos(L):
    """Q = 1 - T_depois / T_antes, no sentido em que o atalho serve: do lado que abre de volta
    para o outro lado (o retorno ao começo)."""
    r = []
    for a in L.atalhos:
        de = a["abre_de"]
        outro = a["b"] if de == a["a"] else a["a"]
        if de == a["setor"]:
            de, outro = a["b"], a["a"]
        sem = [x["id"] for x in L.atalhos if x["id"] != a["id"]]
        adj0, pos = grafo(L, abertos=set())
        adj1, _ = grafo(L, abertos={a["id"]})
        t0 = astar(adj0, pos, "@" + de, "@" + outro)[0]
        t1 = astar(adj1, pos, "@" + de, "@" + outro)[0]
        r.append({"id": a["id"], "de": de, "para": outro, "t_antes": round(t0, 1), "t_depois": round(t1, 1),
                  "Q": round(1 - t1 / t0, 3) if t0 > 0 else 0.0})
    return r


# ======================================================================== CUSTO E RECOZIMENTO

def poligonos_se_cruzam(A, B):
    def cruza(p1, p2, p3, p4):
        def o(a, b, c):
            return (b[0] - a[0]) * (c[1] - a[1]) - (b[1] - a[1]) * (c[0] - a[0])
        d1, d2 = o(p3, p4, p1), o(p3, p4, p2)
        d3, d4 = o(p1, p2, p3), o(p1, p2, p4)
        return d1 * d2 < 0 and d3 * d4 < 0
    n, m = len(A), len(B)
    for i in range(n):
        for j in range(m):
            if cruza(A[i], A[(i + 1) % n], B[j], B[(j + 1) % m]):
                return True
    return False


def ponto_no_poligono(p, poly):
    x, z = p
    dentro = False
    n = len(poly)
    for i in range(n):
        x1, z1 = poly[i]; x2, z2 = poly[(i + 1) % n]
        if (z1 > z) != (z2 > z):
            if x < x1 + (z - z1) * (x2 - x1) / (z2 - z1):
                dentro = not dentro
    return dentro


def oclusores(L):
    """Caixas que tapam a vista: salas fechadas (até a cumeeira) e o miolo dos muros."""
    caixas = []
    for s in L.salas.values():
        if s.sub or s.aberto or s.tipo == "helice":
            continue
        y0, y1 = s.faixa()
        caixas.append((s.x0(), s.x1(), y0, y1 + 9.0, s.z0(), s.z1()))
    return caixas


def visada(H, p, q, caixas, passo=6.0):
    """O segmento p->q passa livre do relevo e das caixas?"""
    d = math.dist(p, q)
    n = max(2, int(d / passo))
    for i in range(1, n):
        t = i / n
        x = p[0] + (q[0] - p[0]) * t; y = p[1] + (q[1] - p[1]) * t; z = p[2] + (q[2] - p[2]) * t
        if float(amostrar(H, [x], [z])[0]) > y + 0.5:
            return False
        if d * t > 12 and d * (1 - t) > 12:
            for (x0, x1, y0, y1, z0, z1) in caixas:
                if x0 < x < x1 and z0 < z < z1 and y0 < y < y1:
                    return False
    return True


def viewshed(H, p, caixas, azs=180, rmax=2400.0):
    """Varredura de horizonte: para cada azimute, anda pelo raio guardando o maior ângulo de
    elevação; uma amostra é vista se seu ângulo passa o maior até ali. Devolve área vista por
    plano de profundidade e a fração de azimutes que terminam no céu."""
    planos = {"perto": 0.0, "medio": 0.0, "longe": 0.0, "horizonte": 0}
    rs = np.concatenate([np.arange(4, 150, 3.0), np.arange(150, 500, 6.0), np.arange(500, rmax, 14.0)])
    dr = np.diff(np.concatenate([[0], rs]))
    ceu = 0
    for k in range(azs):
        a = 2 * math.pi * k / azs
        xs = p[0] + rs * math.cos(a); zs = p[2] + rs * math.sin(a)
        dentro = (xs > TER_X0) & (xs < TER_X0 + TER_LADO) & (zs > TER_Z0) & (zs < TER_Z0 + TER_LADO)
        h = amostrar(H, xs, zs)
        # oclusores perto (só até 150 m)
        for (x0, x1, y0, y1, z0, z1) in caixas:
            m = (xs > x0) & (xs < x1) & (zs > z0) & (zs < z1) & (rs > 10) & (rs < 400)
            if m.any():
                h = np.where(m, np.maximum(h, y1), h)
        ang = (h - p[1]) / rs
        mx = np.maximum.accumulate(np.concatenate([[-1e9], ang[:-1]]))
        visto = (ang >= mx) & dentro
        area = visto * rs * dr * (2 * math.pi / azs)
        planos["perto"] += float(area[rs < 150].sum())
        planos["medio"] += float(area[(rs >= 150) & (rs < 500)].sum())
        planos["longe"] += float(area[rs >= 500].sum())
        if ang.max() < 0.02:
            ceu += 1
    planos["horizonte"] = ceu / azs
    return planos

# ======================================================================== MIRANTES
def marcos(L, H, anel):
    S = L.salas
    t = S["terraco_menagem"]
    cap = S["capela"]
    ry = float(amostrar(H, [RUINA[0]], [RUINA[1]])[0])
    return [
        {"id": "menagem", "nome": "Torre de Menagem", "x": t.x, "z": t.z, "y": t.piso + 10.0},
        {"id": "campanario", "nome": "Campanário da Capela", "x": cap.x0() - 1.0, "z": cap.z0() - 4.5, "y": cap.piso + 40.0},
        {"id": "portao", "nome": "Portão Monumental", "x": S["barbaca"].x, "z": S["barbaca"].z, "y": S["barbaca"].piso + 20.0},
        {"id": "ponte", "nome": "Ponte do Desfiladeiro", "x": S["ponte"].x, "z": S["ponte"].z, "y": -18.0},
        {"id": "grande_muralha", "nome": "Grande Muralha", "x": S["torre_sudeste"].x, "z": S["torre_sudeste"].z,
         "y": S["torre_sudeste"].helice["y1"] + 4.0},
        {"id": "jardim", "nome": "Jardim Suspenso", "x": S["jardim_alto"].x, "z": S["jardim_alto"].z, "y": S["jardim_alto"].piso + 4.0},
        {"id": "ruina", "nome": "Torre Arruinada", "x": RUINA[0], "z": RUINA[1], "y": ry + 16.0},
        {"id": "vila", "nome": "Telhados da Vila", "x": S["vila"].x, "z": S["vila"].z, "y": S["vila"].piso + 7.0},
        {"id": "trono", "nome": "Salão do Trono", "x": S["trono"].x, "z": S["trono"].z, "y": S["trono"].piso + 26.0},
    ]


def mirantes_def(L):
    S = L.salas

    def em(nome, fx=0.5, fz=0.5):
        s = S[nome]
        x = s.x0() + s.w * fx; z = s.z0() + s.d * fz
        return x, s.altura_em(x, z) + 1.7, z
    return [
        ("m_ponte", "Ponte do Desfiladeiro", "ponte", em("ponte", 0.5, 0.55)),
        ("m_desfiladeiro", "Balcão do Desfiladeiro", "mirante_desfiladeiro", em("mirante_desfiladeiro", 0.5, 0.7)),
        ("m_belvedere", "Belvedere da Escadaria", "patamar_escadaria", em("patamar_escadaria", 0.5, 0.8)),
        ("m_capela", "Terraço da Capela", "terraco_capela", em("terraco_capela", 0.3, 0.8)),
        ("m_muralha_inferior", "Grande Muralha (sul)", "adarve_leste_sul", em("adarve_leste_sul", 0.5, 0.3)),
        ("m_torre", "Torre da Muralha", "torre_leste", em("torre_leste")),
        ("m_jardim", "Jardim Suspenso", "jardim_alto", em("jardim_alto", 0.8, 0.5)),
        ("m_menagem", "Alto da Menagem", "terraco_menagem", em("terraco_menagem", 0.5, 0.7)),
    ]


def oclusores_todos(L, anel):
    cx = oclusores(L)
    for t in anel["trechos"]:
        (ax, az), (bx, bz) = t["a"], t["b"]
        cx.append((min(ax, bx) - 1, max(ax, bx) + 1, t["base"], max(t["topo_a"], t["topo_b"]) + 1.5,
                   min(az, bz) - 1, max(az, bz) + 1))
    for t in anel["torres"]:
        cx.append((t["x"] - t["r"], t["x"] + t["r"], t["base"], t["topo"] + 2, t["z"] - t["r"], t["z"] + t["r"]))
    return cx


def avaliar_mirantes(L, H, anel):
    cx = oclusores_todos(L, anel)
    mk = marcos(L, H, anel)
    r = []
    for mid, nome, setor, p in mirantes_def(L):
        vs = viewshed(H, p, cx)
        vistos = [m["id"] for m in mk if math.dist(p, (m["x"], m["y"], m["z"])) > 20 and
                  visada(H, p, (m["x"], m["y"], m["z"]), cx)]
        area = vs["perto"] + vs["medio"] + vs["longe"]
        prof = sum(1 for k in ("perto", "medio", "longe") if vs[k] > 0.08 * area)
        q = (0.35 * min(1.0, math.log10(1 + area) / 6.3) + 0.35 * len(vistos) / len(mk)
             + 0.15 * prof / 3 + 0.15 * min(1.0, vs["horizonte"] / 0.5))
        r.append({"id": mid, "nome": nome, "setor": setor, "x": round(p[0], 2), "y": round(p[1], 2),
                  "z": round(p[2], 2), "area_vista_m2": round(area), "planos": prof,
                  "horizonte": round(vs["horizonte"], 2), "marcos": vistos, "Q": round(q, 3)})
    return r


# ======================================================================== SAÍDAS
def para_json(L, anel, contencoes, grupos, mir, atalhos_q, H):
    sal = []
    for nome in L.ordem:
        s = L.salas[nome]
        d = {"nome": s.nome, "modelo": s.modelo, "x": round(s.x, 3), "z": round(s.z, 3), "w": s.w, "d": s.d,
             "piso": round(s.piso, 3), "aberto": s.aberto, "muros": s.muros, "parapeito": s.parapeito,
             "beirada": s.beirada, "vaos": s.vaos, "cinturao": s.cint, "tipo": s.tipo, "classe": s.classe,
             "nivel": s.nivel, "sub": s.sub, "sem_saia": s.sem_saia, "ritmo": s.ritmo, "combate": s.combate,
             "piso_tipo": s.piso_tipo}
        if s.rampa:
            d["rampa"] = {"eixo": s.rampa["eixo"], "para": round(s.rampa["para"], 3)}
        if s.helice:
            d["helice"] = {"y0": round(s.helice["y0"], 3), "y1": round(s.helice["y1"], 3)}
            d["logico"] = True
        if s.estilo:
            d["estilo"] = s.estilo
        if s.rotulo:
            d["rotulo"] = s.rotulo
        if s.nota:
            d["nota"] = s.nota
        sal.append(d)
    atal = []
    qpor = {a["id"]: a for a in atalhos_q}
    for a in L.atalhos:
        fechado = a["b"] if a["abre_de"] in (a["a"], a["setor"]) and a["abre_de"] != a["b"] else a["a"]
        if a["abre_de"] == a["setor"]:
            fechado = a["a"]
        porta = None
        for p in L.portas:
            if {p["a"], p["b"]} == {a["setor"], fechado}:
                porta = p
        if porta is None:
            continue
        lado_no_setor = porta["lb"] if porta["b"] == a["setor"] else porta["la"]
        atal.append({"id": a["id"], "setor": a["setor"], "fechado": fechado, "abre_de": a["abre_de"],
                     "x": round(porta["x"], 3), "z": round(porta["z"], 3), "y": round(porta["y"], 3),
                     "larg": porta["larg"], "lado": lado_no_setor, "estado_inicial": "fechado",
                     "Q": qpor.get(a["id"], {}).get("Q", 0.0)})
    ini = L.salas["ponte"]
    platos = [{"id": g["id"], "y": g["y"], "salas": [s.nome for s in g["salas"]]} for g in grupos]
    return {
        "versao": 2,
        "inicio": [ini.x, ini.piso, round(ini.z1() - 4.0, 2)],
        "setores": sal,
        "atalhos": atal,
        "mirantes": mir,
        "muralhas": [anel],
        "contencoes": contencoes,
        "platos": platos,
        "marcos": marcos(L, H, anel),
        "ruina": [RUINA[0], round(float(amostrar(H, [RUINA[0]], [RUINA[1]])[0]), 2), RUINA[1]],
        "terreno": {"visual": "terreno_2m.bin", "n": TER_N, "x0": TER_X0, "z0": TER_Z0, "passo": TER_PASSO,
                    "colisao": "terreno_1m.bin", "cx0": COL_X0, "cz0": COL_Z0, "cnx": COL_NX, "cnz": COL_NZ,
                    "campo": list(RV.CAMPO), "folga": RV.FOLGA,
                    # túneis e poços de escada: a terra não passa por dentro deles (furo na colisão e
                    # na malha); quem dá parede e teto é o próprio setor
                    "furos": [[round(s.x0(), 2), round(s.z0(), 2), round(s.x1(), 2), round(s.z1(), 2)]
                              for s in L.salas.values() if (s.sub and s.rampa) or s.helice],
                    "recinto": {"arquivo": "recinto.png", "ret": [round(v, 2) for v in recinto_ret(anel)]}},
        "garganta": RV.GARGANTA,
    }


RECINTO_PASSO = 1.0


def recinto_ret(anel):
    xs = [p[0] for p in anel["poligono"]]; zs = [p[1] for p in anel["poligono"]]
    return min(xs) - 8, min(zs) - 8, max(xs) + 8, max(zs) + 8


def salvar_recinto(L, grupos, anel):
    """Máscara (PNG, 1 m) do que fica DENTRO da muralha: ali a face íngreme da terra é degrau de
    socalco, e o shader a pinta de cantaria (muro de arrimo), não de barranco."""
    from PIL import Image
    x0, z0, x1, z1 = recinto_ret(anel)
    xs = np.arange(x0, x1, RECINTO_PASSO); zs = np.arange(z0, z1, RECINTO_PASSO)
    X, Z = np.meshgrid(xs, zs)
    md, rot = RV.rotulos(grupos, X, Z)
    m = RV.no_poligono(X, Z, anel["poligono"])
    for s in L.salas.values():        # o adarve e a ponte não: do lado de fora deles é encosta
        if s.classe in ("WALL_WALK", "BRIDGE") and not s.sub:
            m &= ~(RV.sdf_ret(X, Z, s) < 0.0)
    img = (m * 255).astype(np.uint8)
    Image.fromarray(img).save(os.path.join(SAIDA, "recinto.png"))


def principal():
    t0 = time.time()
    os.makedirs(SAIDA, exist_ok=True)
    os.makedirs(DOCS, exist_ok=True)
    print("1. relevo natural (sem a planta)")
    Hn, X, Z = RV.natural(SEMENTE)
    print("2. planta")
    L = PL.planta()
    if L.erros:
        print("   ERROS:", L.erros)
    faltam = [n for n in IDS_41 if n not in L.salas]
    print("   %d setores (%d dos 41 ids; faltam %s), %d portas, %d atalhos"
          % (len(L.salas), 41 - len(faltam), faltam, len(L.portas), len(L.atalhos)))
    inclinados = [s.nome for s in L.salas.values() if s.rampa and s.classe not in PL.CIRCULACAO]
    print("   setores principais inclinados:", inclinados or "nenhum")
    print("3. terraplenagem")
    H, grupos, dist_plato, alvo = RV.terraplenar(L, Hn, X, Z)
    print("   %d platôs: %s" % (len(grupos), ", ".join("%g m (%d)" % (g["y"], len(g["salas"])) for g in grupos)))
    print("4. muralha, socalcos e arrimos")
    # o traçado da muralha só depende da planta; com ele, a terra de dentro vira socalcos
    anel0 = MU.muralha(L, H, random.Random(SEMENTE))
    H, grupos, dist_plato, alvo = RV.terraplenar(L, Hn, X, Z, anel0["poligono"], anel0["centro"])
    anel = MU.muralha(L, H, random.Random(SEMENTE))
    cont = MU.arrimos(L, H, grupos, anel)
    alt = [max(t["topo_a"], t["topo_b"]) - t["base"] for t in anel["trechos"]]
    print("   muralha: perímetro %.0f m, %d pedaços (altura mediana %.1f m, máx %.1f), %d torres"
          % (sum(math.dist(anel["poligono"][i], anel["poligono"][(i + 1) % len(anel["poligono"])])
                 for i in range(len(anel["poligono"]))), len(anel["trechos"]), float(np.median(alt)), max(alt),
             len(anel["torres"])))
    print("   arrimos: %d pedaços (%d de aterro, %d de corte), altura máx %.1f m"
          % (len(cont), sum(1 for c in cont if c["tipo"] == "aterro"), sum(1 for c in cont if c["tipo"] == "corte"),
             max((c["topo"] - c["base"]) for c in cont) if cont else 0))
    print("5. grafo")
    viz = grafo_salas(L)
    viz0 = grafo_salas(L, incluir_atalhos=False)
    cam = bfs(viz, "ponte")
    cam0 = bfs(viz0, "ponte")
    ids_at = {a["id"] for a in L.atalhos}
    fora0 = [n for n in L.salas if n not in cam0 and n not in ids_at]
    art0 = articulacoes(viz0)
    E = sum(len(v) for v in viz.values()) // 2
    V = len(viz)
    print("   V=%d E=%d, ciclos independentes %d; sem atalhos, inalcançáveis: %s" % (V, E, E - V + 1, fora0 or "nenhum"))
    t, trechos, dist = tempo_rota(L)
    print("   rota pretendida: %.0f m, %.1f min de deslocamento" % (dist, t / 60))
    qa = q_atalhos(L)
    for q in qa:
        print("   atalho %-18s %s -> %s: %.0f s -> %.0f s  Q=%.2f" % (q["id"], q["de"], q["para"], q["t_antes"],
                                                                    q["t_depois"], q["Q"]))
    visitados = set(ROTA) | {b for a, b in DESVIOS}
    luta = sum(LUTA.get(s.combate, 0) for s in L.salas.values() if s.nome in visitados)
    explora = tempo_desvios(L) + sum(EXPLORA["mirante"] for s in L.salas.values() if s.tipo == "mirante" and s.nome in visitados)
    print("   orçamento (referência de dimensionamento, não medida): deslocamento %.1f + luta %.1f + exploração %.1f = %.1f min"
          % (t / 60, luta / 60, explora / 60, (t + luta + explora) / 60))
    print("6. mirantes")
    mir = avaliar_mirantes(L, H, anel)
    for m in mir:
        print("   %-26s Q=%.2f  área %9.0f m²  planos %d  céu %.2f  marcos %s"
              % (m["nome"], m["Q"], m["area_vista_m2"], m["planos"], m["horizonte"], ",".join(m["marcos"])))
    print("7. saídas")
    doc = para_json(L, anel, cont, grupos, mir, qa, H)
    json.dump(doc, open(os.path.join(SAIDA, "cidadela.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    H.astype(np.float32).tofile(os.path.join(SAIDA, "terreno_2m.bin"))
    salvar_recinto(L, grupos, anel)
    cx_ = COL_X0 + np.arange(COL_NX); cz_ = COL_Z0 + np.arange(COL_NZ)
    CX, CZ = np.meshgrid(cx_, cz_)
    H1 = amostrar(H, CX.ravel(), CZ.ravel()).reshape(CZ.shape).astype(np.float32)
    H1.tofile(os.path.join(SAIDA, "terreno_1m.bin"))
    np.save(os.path.join(AQUI, "_relevo_natural.npy"), Hn)
    svg_planta(L, [anel], mir, os.path.join(DOCS, "planta.svg"), "Cinza e Aço — planta da cidadela (cotas em m)")
    svg_corte(L, H, os.path.join(DOCS, "corte.svg"))
    ys = [y for s in L.salas.values() for y in s.faixa()]
    ext = {"x": [min(s.x0() for s in L.salas.values()), max(s.x1() for s in L.salas.values())],
           "z": [min(s.z0() for s in L.salas.values()), max(s.z1() for s in L.salas.values())], "y": [min(ys), max(ys)]}
    rel = {"semente": SEMENTE, "setores": len(L.salas), "portas": len(L.portas), "ids_41_presentes": 41 - len(faltam),
           "erros_planta": L.erros, "setores_principais_inclinados": inclinados, "extensao": ext,
           "platos": [{"y": g["y"], "salas": [s.nome for s in g["salas"]]} for g in grupos],
           "muralha": {"trechos": len(anel["trechos"]), "torres": len(anel["torres"]), "altura_mediana": float(np.median(alt))},
           "arrimos": len(cont), "grafo": {"V": V, "E": E, "ciclos": E - V + 1, "inalcancaveis_sem_atalhos": fora0,
                                           "articulacoes_primeira_visita": art0},
           "rota_m": dist, "rota_deslocamento_min": t / 60, "luta_orcada_min": luta / 60, "exploracao_orcada_min": explora / 60,
           "atalhos": qa, "mirantes": mir, "tempo_geracao_s": time.time() - t0}
    json.dump(rel, open(os.path.join(AQUI, "relatorio.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1,
              default=float)
    print("   extensão x %s z %s; %.1f s" % (ext["x"], ext["z"], time.time() - t0))
    return L, H, anel, cont, mir, rel



def svg_planta(L, aneis, mir, caminho, titulo):
    S = L.salas
    xs = [s.x0() for s in S.values()] + [s.x1() for s in S.values()]
    zs = [s.z0() for s in S.values()] + [s.z1() for s in S.values()]
    for a in aneis:
        xs += [p[0] for p in a["poligono"]]; zs += [p[1] for p in a["poligono"]]
    x0, x1, z0, z1 = min(xs) - 20, max(xs) + 20, min(zs) - 20, max(zs) + 40
    esc = 1.6
    W, Hh = (x1 - x0) * esc, (z1 - z0) * esc

    def P(x, z):
        return (x - x0) * esc, (z - z0) * esc
    cor = {-1: "#8a8f96", 1: "#b9a57e", 2: "#8fa39a", 3: "#b08a8a", 0: "#5d566a", 9: "#c9b98a"}
    o = ['<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d" '
         'font-family="Georgia, serif">' % (W, Hh, W, Hh),
         '<rect width="100%%" height="100%%" fill="#efe9dc"/>',
         '<text x="16" y="26" font-size="20" fill="#333">%s</text>' % titulo]
    for a in aneis:
        pts = " ".join("%.1f,%.1f" % P(*p) for p in a["poligono"])
        o.append('<polygon points="%s" fill="none" stroke="#bbb" stroke-dasharray="4 4" stroke-width="1"/>' % pts)
        for t in a["trechos"]:
            (ax, az), (bx, bz) = P(*t["a"]), P(*t["b"])
            o.append('<line x1="%.1f" y1="%.1f" x2="%.1f" y2="%.1f" stroke="#444" stroke-width="%.1f"/>'
                     % (ax, az, bx, bz, t["esp"] * esc))
        for t in a["torres"]:
            cx, cz = P(t["x"], t["z"])
            o.append('<circle cx="%.1f" cy="%.1f" r="%.1f" fill="%s" stroke="#222"/>'
                     % (cx, cz, t["r"] * esc, "#9c8f7a" if t["ruina"] else "#555"))
    for nome in L.ordem:
        s = S[nome]
        ax, az = P(s.x0(), s.z0())
        tr = ' stroke-dasharray="3 2"' if s.sub else ""
        o.append('<rect x="%.1f" y="%.1f" width="%.1f" height="%.1f" fill="%s" fill-opacity="%.2f" stroke="#222"%s/>'
                 % (ax, az, s.w * esc, s.d * esc, cor.get(s.cint, "#aaa"), 0.55 if s.sub else 0.9, tr))
        cx, cz = P(s.x, s.z)
        y0, y1 = s.faixa()
        alt = ("%.0f" % y0) if abs(y1 - y0) < 0.1 else ("%.0f→%.0f" % (s.piso, s.rampa["para"]) if s.rampa else "%.0f↑%.0f" % (y0, y1))
        fs = 7 if min(s.w, s.d) < 14 else 9
        o.append('<text x="%.1f" y="%.1f" font-size="%d" text-anchor="middle" fill="#111">%s</text>'
                 % (cx, cz, fs, nome))
        o.append('<text x="%.1f" y="%.1f" font-size="%d" text-anchor="middle" fill="#7a2b1d">%s</text>'
                 % (cx, cz + fs + 1, fs - 1, alt))
    for p in L.portas:
        A = S[p["a"]]
        x, z = A.ponto_lado(p["la"], p["pa"])
        cx, cz = P(x, z)
        o.append('<circle cx="%.1f" cy="%.1f" r="2.2" fill="#fff" stroke="#000"/>' % (cx, cz))
    for a in L.atalhos:
        s = S[a["setor"]]
        cx, cz = P(s.x, s.z)
        o.append('<circle cx="%.1f" cy="%.1f" r="7" fill="none" stroke="#c0392b" stroke-width="2"/>' % (cx, cz))
    for m in mir:
        cx, cz = P(m["x"], m["z"])
        o.append('<path d="M%.1f %.1f l6 -12 l6 12 z" fill="#2e86c1" stroke="#123"/>' % (cx - 6, cz + 4))
        o.append('<text x="%.1f" y="%.1f" font-size="9" fill="#1b4f72">%s (Q %.2f)</text>'
                 % (cx + 8, cz - 6, m["nome"], m["Q"]))
    # escala
    bx, bz = 20, Hh - 20
    o.append('<line x1="%d" y1="%d" x2="%d" y2="%d" stroke="#000" stroke-width="3"/>' % (bx, bz, bx + 100 * esc, bz))
    o.append('<text x="%d" y="%d" font-size="11">100 m</text>' % (bx, bz - 6))
    o.append('<text x="%d" y="%d" font-size="11">norte ↑ (−z)</text>' % (bx + 180, bz - 6))
    o.append("</svg>")
    open(caminho, "w", encoding="utf-8").write("\n".join(o))


def svg_corte(L, H, caminho):
    """Corte longitudinal x = 0 (sul à direita), mais a projeção de cada setor no plano."""
    S = L.salas
    z0, z1 = -380, 300
    ymin, ymax = -70, 170
    esc_x, esc_y = 1.6, 2.4
    W, Hh = (z1 - z0) * esc_x + 40, (ymax - ymin) * esc_y + 60

    def P(z, y):
        return 20 + (z - z0) * esc_x, 30 + (ymax - y) * esc_y
    o = ['<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" font-family="Georgia, serif">' % (W, Hh),
         '<rect width="100%" height="100%" fill="#efe9dc"/>',
         '<text x="16" y="22" font-size="18">Corte norte–sul (perfil do terreno em x = 0 e x = 60; setores projetados)</text>']
    for xc, corp in ((0.0, "#6b5d4b"), (60.0, "#a39580")):
        zs = np.linspace(z0, z1, 400)
        hs = amostrar(H, np.full_like(zs, xc), zs)
        pts = " ".join("%.1f,%.1f" % P(z, h) for z, h in zip(zs, hs))
        o.append('<polyline points="%s" fill="none" stroke="%s" stroke-width="2"/>' % (pts, corp))
    for s in S.values():
        y0, y1 = s.faixa()
        a = P(s.z0(), y1 + (0 if s.aberto else 6)); b = P(s.z1(), min(y0, y1))
        cor = "#5d566a" if s.sub else ("#c9b98a" if s.aberto else "#8c7f6c")
        o.append('<rect x="%.1f" y="%.1f" width="%.1f" height="%.1f" fill="%s" fill-opacity="0.55" stroke="#222" stroke-width="0.5"/>'
                 % (a[0], a[1], max(1, b[0] - a[0]), max(1.5, b[1] - a[1]), cor))
    for y in range(-60, 171, 20):
        a = P(z0, y)
        o.append('<text x="2" y="%.1f" font-size="9">%d</text>' % (a[1] + 3, y))
        o.append('<line x1="20" y1="%.1f" x2="%.1f" y2="%.1f" stroke="#ccc" stroke-width="0.5"/>' % (a[1], W - 20, a[1]))
    for nome in ("ponte", "barbaca", "mercado", "portao_interno", "salao", "pomar", "trono", "terraco_menagem", "criptas"):
        s = S[nome]
        a = P(s.z, s.faixa()[1] + 10)
        o.append('<text x="%.1f" y="%.1f" font-size="10" text-anchor="middle">%s</text>' % (a[0], a[1], nome))
    o.append("</svg>")
    open(caminho, "w", encoding="utf-8").write("\n".join(o))


def svg_grafo(L, art, laco, caminho):
    S = L.salas
    xs = [s.x for s in S.values()]; zs = [s.z for s in S.values()]
    x0, x1, z0, z1 = min(xs) - 30, max(xs) + 30, min(zs) - 30, max(zs) + 30
    esc = 1.5
    W, Hh = (x1 - x0) * esc, (z1 - z0) * esc

    def P(x, z):
        return (x - x0) * esc, (z - z0) * esc
    ids_at = {a["id"] for a in L.atalhos}
    o = ['<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" font-family="Georgia, serif">' % (W, Hh),
         '<rect width="100%" height="100%" fill="#f6f3ec"/>',
         '<text x="12" y="20" font-size="16">Grafo de circulação — vermelho: atalho; azul tracejado: fecha laço (fora da MST); '
         'círculo grosso: ponto de articulação</text>']
    lacos = {frozenset(e) for e in laco}
    for p in L.portas:
        a, b = S[p["a"]], S[p["b"]]
        (ax, az), (bx, bz) = P(a.x, a.z), P(b.x, b.z)
        at = p["a"] in ids_at or p["b"] in ids_at
        cor = "#c0392b" if at else ("#2e86c1" if frozenset((p["a"], p["b"])) in lacos else "#555")
        tr = ' stroke-dasharray="5 3"' if frozenset((p["a"], p["b"])) in lacos else ""
        o.append('<line x1="%.1f" y1="%.1f" x2="%.1f" y2="%.1f" stroke="%s" stroke-width="2"%s/>' % (ax, az, bx, bz, cor, tr))
    for s in S.values():
        cx, cz = P(s.x, s.z)
        o.append('<circle cx="%.1f" cy="%.1f" r="%d" fill="%s" stroke="#000" stroke-width="%d"/>'
                 % (cx, cz, 6, "#5d566a" if s.sub else "#d8c9a3", 3 if s.nome in art else 1))
        o.append('<text x="%.1f" y="%.1f" font-size="9">%s (%.0f)</text>' % (cx + 8, cz + 3, s.nome, s.faixa()[1]))
    o.append("</svg>")
    open(caminho, "w", encoding="utf-8").write("\n".join(o))


if __name__ == "__main__":
    principal()
