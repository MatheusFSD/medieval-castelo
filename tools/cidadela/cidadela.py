#!/usr/bin/env python3
"""CINZA E AÇO — gerador da CIDADELA (a planta nova, que substitui a antiga).

Roda com o python do sistema (precisa de numpy):   python3 tools/cidadela/cidadela.py

O que sai:
  assets/cidadela/cidadela.json       o mapa que o jogo lê (CasteloMapa, com CIDADELA = true):
                                      setores, vãos, atalhos, mirantes, muralhas, torres, marcos
  assets/cidadela/terreno_2m.bin      a montanha inteira, 2 x 2 km, float32 1025 x 1025 (visual/LOD)
  assets/cidadela/terreno_1m.bin      o miolo em 1 m, float32 (é a colisão e a altura do jogo)
  tools/cidadela/relatorio.json       números de tudo que foi medido (tempos, Q, mirantes, custo)
  docs/cidadela/*.svg                 planta, corte, grafo

A ordem é a que o trabalho pede, e cada etapa usa a de antes:
  1. PLANTA        o grafo de circulação desenhado como uma "tartaruga": cada setor nasce
                   encostado no lado do pai, com o vão alinhado. Encostar por construção é o que
                   garante que toda porta tem par. Os ciclos (atalhos) fecham com conectores
                   calculados entre dois setores que se olham (`ligar`) ou poços helicoidais
                   (`poco`).
  2. TOPOGRAFIA    H = soma de gaussianas (amplitudes ajustadas por mínimos quadrados para a
                   montanha caber no programa) + fBm + ridged (1-|n|)^2 + desfiladeiro escavado.
  3. RECOZIMENTO   recozimento simulado sobre as folgas da planta (deslocamento das portas e
                   comprimento das muralhas) com o custo C = Σ w_i C_i e aceite P = exp(-ΔC/T).
  4. GRAFO         Dijkstra (tempo), BFS (alcance e camadas), A* 3D (rota), MST (auxiliar),
                   ciclos (número ciclomático), pontos de articulação (Tarjan), Q dos atalhos.
  5. MURALHAS      três perímetros polares de Fourier r(θ) = R + Σ a_k cos(kθ + φ_k),
                   simplificados em segmentos, torres nas mudanças de direção e por comprimento de
                   arco, recortados onde um setor passa (portão/poterna).
  6. TERRAÇOS      H_final = lerp(H_natural, H_terraco, máscara).
  7. MIRANTES      varredura de horizonte sobre o relevo: Q_vista por área vista, marcos à vista,
                   planos de profundidade e céu.
"""
import json
import math
import os
import random
import sys
import time

import numpy as np

AQUI = os.path.dirname(os.path.abspath(__file__))
PROJETO = os.path.abspath(os.path.join(AQUI, "..", ".."))
SAIDA = os.path.join(PROJETO, "assets", "cidadela")
DOCS = os.path.join(PROJETO, "docs", "cidadela")

SEMENTE = 1207

# ======================================================================== parâmetros da montanha
TER_N = 1025                      # 2 km em 1024 passos de 1,953 m
TER_X0, TER_Z0 = -1000.0, -1050.0
TER_LADO = 2000.0
TER_PASSO = TER_LADO / (TER_N - 1)
COL_X0, COL_Z0, COL_NX, COL_NZ = -260.0, -480.0, 521, 841     # miolo em 1 m (colisão)

VALE = -38.0                      # o chão do vale em volta do maciço
RBF_PASSO = 36.0                  # grade das gaussianas do maciço
RBF_SIGMA = 34.0
RBF_LAMBDA = 0.02                 # regularização (suaviza onde não há ponto de controle)
FBM_AMP = 2.2                     # rugosidade perto
RIDGED_AMP = 300.0                # serras ao longe
RIDGED_INI, RIDGED_FIM = 380.0, 950.0
GARGANTA_FUNDO = -62.0
GARGANTA_MEIA = 34.0              # meia largura no lábio
TERRACO_FOLGA = 0.35              # o chão de terra fica isto abaixo da laje
TERRACO_CHEIO = 2.0               # faixa plena em volta do setor
TERRACO_BORDA = 9.0               # e a transição até o relevo natural

# ======================================================================== velocidade (player.gd)
VEL_CORRER = 5.4
VEL_ANDAR = 3.8
CUSTO_CORRER = 18.0               # resistência por segundo correndo
RECUPERA = 15.0                   # resistência por segundo andando
# Correndo o tempo todo a resistência acaba: em regime, corre a fração f = R/(C+R) do tempo.
FRACAO_CORRENDO = RECUPERA / (CUSTO_CORRER + RECUPERA)
VEL_EFETIVA = FRACAO_CORRENDO * VEL_CORRER + (1 - FRACAO_CORRENDO) * VEL_ANDAR    # 4,53 m/s

ESPESSURA = 1.0                   # Setor.ESPESSURA
MARGEM_VAO = 1.2                  # o vão não encosta na quina


# ======================================================================== PLANTA
LADOS = ("norte", "sul", "oeste", "leste")
OPOSTO = {"norte": "sul", "sul": "norte", "oeste": "leste", "leste": "oeste"}


class Sala:
    def __init__(s, nome, x, z, w, d, piso, **kw):
        s.nome, s.x, s.z, s.w, s.d = nome, float(x), float(z), float(w), float(d)
        s.piso = float(piso)
        s.rampa = None             # {"eixo": "x"|"z", "para": y}
        s.aberto = kw.get("aberto", False)
        s.muros = list(kw.get("muros", []))
        s.parapeito = list(kw.get("parapeito", []))
        s.beirada = list(kw.get("beirada", []))
        s.tipo = kw.get("tipo", "sala")
        s.cint = kw.get("cint", 1)            # 1, 2, 3, 0 = subterrâneo, -1 = fora, 9 = travessia
        s.sub = kw.get("sub", False)
        s.terraco = kw.get("terraco", not kw.get("sub", False))
        s.sem_saia = kw.get("sem_saia", False)
        s.modelo = kw.get("modelo", nome)
        s.estilo = kw.get("estilo", None)
        s.rotulo = kw.get("rotulo", None)
        s.nota = kw.get("nota", "")
        s.ritmo = kw.get("ritmo", "")         # C compressão, E expansão, T transição
        s.combate = kw.get("combate", "")
        s.helice = None                        # {"y0","y1"} para poço/escada helicoidal
        s.vaos = []

    def x0(s): return s.x - s.w / 2
    def x1(s): return s.x + s.w / 2
    def z0(s): return s.z - s.d / 2
    def z1(s): return s.z + s.d / 2

    def faixa(s):
        if s.helice:
            return s.helice["y0"], s.helice["y1"]
        if s.rampa:
            return min(s.piso, s.rampa["para"]), max(s.piso, s.rampa["para"])
        return s.piso, s.piso

    def altura_em(s, x, z):
        if not s.rampa:
            return s.piso
        if s.rampa["eixo"] == "x":
            t = min(max((x - s.x0()) / s.w, 0.0), 1.0)
        else:
            t = min(max((z - s.z0()) / s.d, 0.0), 1.0)
        return s.piso + (s.rampa["para"] - s.piso) * t

    def inclinacao(s):
        if not s.rampa:
            return 0.0
        comp = s.w if s.rampa["eixo"] == "x" else s.d
        return abs(s.rampa["para"] - s.piso) / comp

    def ponto_lado(s, lado, pos):
        if lado == "norte": return (s.x + pos, s.z0())
        if lado == "sul": return (s.x + pos, s.z1())
        if lado == "oeste": return (s.x0(), s.z + pos)
        return (s.x1(), s.z + pos)

    def comp_lado(s, lado):
        return s.w if lado in ("norte", "sul") else s.d


class Planta:
    """A tartaruga. `filho` põe um setor encostado no lado de outro, com o vão nos dois."""

    def __init__(s):
        s.salas = {}
        s.ordem = []
        s.portas = []            # dicts: a, la, pa, b, lb, pb, larg, y, tipo
        s.atalhos = []
        s.erros = []

    def _add(s, sala):
        s.salas[sala.nome] = sala
        s.ordem.append(sala.nome)
        return sala

    def raiz(s, nome, x, z, w, d, piso, **kw):
        return s._add(Sala(nome, x, z, w, d, piso, **kw))

    def _porta(s, a, la, pa, b, lb, pb, larg, y, tipo="porta"):
        a.vaos.append({"lado": la, "pos": round(pa, 3), "larg": larg, "y": round(y, 3)})
        b.vaos.append({"lado": lb, "pos": round(pb, 3), "larg": larg, "y": round(y, 3)})
        s.portas.append({"a": a.nome, "la": la, "pa": pa, "b": b.nome, "lb": lb, "pb": pb,
                         "larg": larg, "y": y, "tipo": tipo})

    def filho(s, nome, pai, lado, w, d, op=0.0, of=0.0, larg=6.0, sobe=0.0, eixo=None, h=None,
              topo=None, **kw):
        P = s.salas[pai]
        if lado == "norte":
            z = P.z0() - d / 2; x = P.x + op - of
        elif lado == "sul":
            z = P.z1() + d / 2; x = P.x + op - of
        elif lado == "oeste":
            x = P.x0() - w / 2; z = P.z + op - of
        else:
            x = P.x1() + w / 2; z = P.z + op - of
        px, pz = P.ponto_lado(lado, op)
        if h is None:
            h = P.helice["y1"] if P.helice else P.altura_em(px, pz)
        c = Sala(nome, x, z, w, d, h, **kw)
        if kw.get("tipo") == "helice":
            c.helice = {"y0": h, "y1": h + topo}
            c.piso = h
        elif sobe:
            perp = "z" if lado in ("norte", "sul") else "x"
            ex = eixo or perp
            if ex == perp:
                # o lado que encosta no pai fica na altura da porta; o outro, `sobe` acima
                if lado in ("norte", "oeste"):
                    c.piso, para = h + sobe, h
                else:
                    c.piso, para = h, h + sobe
            else:
                comp = w if ex == "x" else d
                t = ((px - (x - w / 2)) / w) if ex == "x" else ((pz - (z - d / 2)) / d)
                c.piso = h - sobe * t
                para = c.piso + sobe
            c.rampa = {"eixo": ex, "para": para}
        s._add(c)
        s._porta(P, lado, op, c, OPOSTO[lado], of, larg, h)
        return c

    def ligar(s, nome, a, la, b, lb, w=8.0, c=None, larg=6.0, atalho=None, **kw):
        """Conector reto entre o lado `la` de `a` e o lado `lb` de `b`, que se olham com um vão
        entre eles. `c` é a coordenada do eixo do conector ao longo dos lados (None = no meio da
        sobreposição). Vira rampa se as alturas diferem."""
        A, B = s.salas[a], s.salas[b]
        ao_longo_x = la in ("norte", "sul")
        if ao_longo_x:
            lo, hi = max(A.x0(), B.x0()), min(A.x1(), B.x1())
        else:
            lo, hi = max(A.z0(), B.z0()), min(A.z1(), B.z1())
        lo += w / 2 + MARGEM_VAO
        hi -= w / 2 + MARGEM_VAO
        if hi < lo:
            s.erros.append("%s: %s e %s não se olham (sobreposição curta)" % (nome, a, b))
            hi = lo = (lo + hi) / 2
        cc = (lo + hi) / 2 if c is None else min(max(c, lo), hi)
        if la == "norte":
            z1, z0 = A.z0(), B.z1()
        elif la == "sul":
            z0, z1 = A.z1(), B.z0()
        elif la == "oeste":
            x1, x0 = A.x0(), B.x1()
        else:
            x0, x1 = A.x1(), B.x0()
        if ao_longo_x:
            comp = z1 - z0
            sala = Sala(nome, cc, (z0 + z1) / 2, w, max(comp, 1.0), 0.0, **kw)
            pa_pt = (cc, A.z0() if la == "norte" else A.z1())
            pb_pt = (cc, B.z1() if la == "norte" else B.z0())
        else:
            comp = x1 - x0
            sala = Sala(nome, (x0 + x1) / 2, cc, max(comp, 1.0), w, 0.0, **kw)
            pa_pt = (A.x0() if la == "oeste" else A.x1(), cc)
            pb_pt = (B.x1() if la == "oeste" else B.x0(), cc)
        if comp < 1.0:
            s.erros.append("%s: %s e %s se sobrepõem" % (nome, a, b))
        ha = A.altura_em(*pa_pt)
        hb = B.altura_em(*pb_pt)
        # piso em x0/z0, para em x1/z1
        if la in ("norte", "oeste"):       # A fica no fim (x1/z1), B no começo
            sala.piso, para = hb, ha
        else:
            sala.piso, para = ha, hb
        if abs(ha - hb) > 0.01:
            sala.rampa = {"eixo": "z" if ao_longo_x else "x", "para": para}
        else:
            sala.piso = ha
        s._add(sala)
        pos_a = cc - (A.x if ao_longo_x else A.z)
        pos_b = cc - (B.x if ao_longo_x else B.z)
        s._porta(A, la, pos_a, sala, OPOSTO[la], 0.0, larg, ha)
        s._porta(B, lb, pos_b, sala, la, 0.0, larg, hb)
        if atalho:
            s._atalho(nome, atalho, a, b, ha, hb, sala)
        return sala

    def poco(s, nome, a, la, b, lb, lado_poco=10.0, atalho=None, larg=4.0, **kw):
        """Poço helicoidal encostado no lado `la` de `a` e no lado `lb` de `b` (lados diferentes:
        o poço fica na quina de fora dos dois)."""
        A, B = s.salas[a], s.salas[b]
        q = lado_poco

        def faixa_fora(S, lado):
            if lado == "oeste": return ("x", S.x0() - q, S.x0())
            if lado == "leste": return ("x", S.x1(), S.x1() + q)
            if lado == "norte": return ("z", S.z0() - q, S.z0())
            return ("z", S.z1(), S.z1() + q)

        ea, a0, a1 = faixa_fora(A, la)
        eb, b0, b1 = faixa_fora(B, lb)
        if ea == eb:
            s.erros.append("%s: lados paralelos" % nome)
        if ea == "x":
            x0, x1, z0, z1 = a0, a1, b0, b1
        else:
            x0, x1, z0, z1 = b0, b1, a0, a1
        sala = Sala(nome, (x0 + x1) / 2, (z0 + z1) / 2, q, q, 0.0, tipo="helice", **kw)
        ha = A.altura_em(*A.ponto_lado(la, 0.0))
        hb = B.altura_em(*B.ponto_lado(lb, 0.0))
        sala.piso = min(ha, hb)
        sala.helice = {"y0": min(ha, hb), "y1": max(ha, hb)}
        s._add(sala)
        if la in ("oeste", "leste"):
            pa = sala.z - A.z
        else:
            pa = sala.x - A.x
        if lb in ("oeste", "leste"):
            pb = sala.z - B.z
        else:
            pb = sala.x - B.x
        s._porta(A, la, pa, sala, OPOSTO[la], 0.0, larg, ha)
        s._porta(B, lb, pb, sala, OPOSTO[lb], 0.0, larg, hb)
        if atalho:
            s._atalho(nome, atalho, a, b, ha, hb, sala)
        return sala

    def _atalho(s, nome, abre_de, a, b, ha, hb, sala):
        s.atalhos.append({"id": nome, "abre_de": abre_de, "a": a, "b": b, "setor": nome})


# ---------------------------------------------------------------- as folgas que o recozimento mexe
FOLGAS = {
    # nome: (inicial, mínimo, máximo)
    "estab_op": (2.0, -4.0, 6.0),
    "coch_op": (4.0, 0.0, 6.0),
    "vila_of": (12.0, 4.0, 16.0),
    "mird_op": (-6.0, -16.0, 16.0),
    "becos_op": (-23.0, -24.0, -14.0),
    "becos_of": (-19.0, -20.0, -10.0),
    "merc_of": (16.0, 10.0, 18.0),
    "horta_op": (8.0, 0.0, 12.0),
    "esc_op": (-6.0, -14.0, 6.0),
    "pat_of": (0.0, -6.0, 6.0),
    "esc2_op": (-8.0, -8.0, 8.0),
    "patio_of": (-8.0, -16.0, 8.0),
    "arm_op": (-4.0, -8.0, 8.0),
    "ccap_op": (4.0, -6.0, 10.0),
    "cap_of": (0.0, -8.0, 8.0),
    "sal_op": (0.0, -4.0, 4.0),
    "coz_op": (6.0, 0.0, 10.0),
    "enf_of": (2.0, -10.0, 10.0),
    "em_op": (0.0, -6.0, 6.0),
    "celas_of": (-8.0, -14.0, 14.0),
    "tort_op": (4.0, -4.0, 10.0),
    "ccr_op": (-4.0, -6.0, 6.0),
    "cr_of": (-6.0, -10.0, 10.0),
    "cps_op": (4.0, -8.0, 8.0),
    "pom_of": (16.0, 8.0, 18.0),
    "als_len": (176.0, 150.0, 200.0),
    "ant_of": (0.0, -10.0, 10.0),
    "tro_of": (0.0, -16.0, 16.0),
    "cj_op": (0.0, -4.0, 4.0),
    "ja_of": (4.0, -12.0, 12.0),
}

ARENA = "arena"; PASSAGEM = "passagem"; EMBOSCADA = "emboscada"; ESTREITO = "estreito"


def planta(P):
    L = Planta()
    muralha = dict(aberto=True, terraco=False, estilo="muralha", tipo="adarve")
    L.raiz("ponte", 0, 232, 12, 64, 0.0, aberto=True, parapeito=["leste", "oeste"], tipo="ponte",
           cint=-1, terraco=False, sem_saia=True, ritmo="E", combate=ESTREITO,
           nota="ponte sobre o desfiladeiro; o jogador nasce na ponta sul")
    L.filho("barbaca", "ponte", "norte", 24, 16, ritmo="C", combate=EMBOSCADA)
    L.filho("patio_entrada", "barbaca", "norte", 40, 28, aberto=True, ritmo="E", combate=ARENA)
    L.filho("estabulos", "patio_entrada", "leste", 32, 24, op=P["estab_op"], ritmo="C", combate=EMBOSCADA)
    L.filho("cocheira", "estabulos", "leste", 40, 16, op=P["coch_op"], aberto=True, ritmo="E", combate=PASSAGEM)
    L.filho("c_atalho", "cocheira", "leste", 12, 12, tipo="helice", topo=12.0, larg=4.0,
            terraco=False, ritmo="C", nota="torre da escada que desce da Grande Muralha")
    L.filho("vila", "patio_entrada", "oeste", 56, 48, of=P["vila_of"], sobe=6.0, aberto=True,
            ritmo="C", combate=EMBOSCADA)
    L.filho("mirante_desfiladeiro", "vila", "oeste", 10, 14, op=P["mird_op"], aberto=True,
            parapeito=["norte", "sul", "oeste"], modelo="vila", estilo="muralha", terraco=False,
            rotulo="Balcão do Desfiladeiro", tipo="mirante", ritmo="E")
    L.filho("becos", "vila", "norte", 48, 24, op=P["becos_op"], of=P["becos_of"], eixo="x", sobe=10.0,
            aberto=True, ritmo="C", combate=EMBOSCADA)
    L.filho("mercado", "becos", "leste", 64, 48, op=-6.0, of=P["merc_of"], aberto=True, ritmo="E",
            combate=ARENA)
    L.filho("horta", "mercado", "leste", 32, 32, op=P["horta_op"], aberto=True, larg=8.0, ritmo="E", combate=ARENA)
    L.ligar("c_mercado", "patio_entrada", "norte", "mercado", "sul", w=12.0, c=0.0, aberto=True,
            ritmo="C", nota="rua de degraus: o caminho curto, sem passar pela vila")
    L.ligar("rampa_carrocas", "estabulos", "norte", "horta", "sul", w=8.0, aberto=True,
            atalho="horta", modelo="cocheira", estilo="rua", rotulo="Rampa das Carroças", ritmo="C")
    L.filho("escadaria_1", "mercado", "norte", 12, 20, op=P["esc_op"], sobe=10.0, aberto=True,
            modelo="c_mercado", estilo="muralha", rotulo="Escadaria do Mercado", tipo="escada", ritmo="T")
    L.filho("patamar_escadaria", "escadaria_1", "norte", 28, 12, of=P["pat_of"], aberto=True,
            parapeito=["sul", "leste", "oeste"], modelo="c_mercado", estilo="muralha",
            rotulo="Belvedere da Escadaria", tipo="mirante", ritmo="E")
    L.filho("escadaria_2", "patamar_escadaria", "norte", 12, 20, op=P["esc2_op"], sobe=10.0, aberto=True,
            modelo="c_mercado", estilo="muralha", rotulo="Escadaria do Portão", tipo="escada", ritmo="T")
    L.filho("portao_interno", "escadaria_2", "norte", 16, 16, cint=2, ritmo="C", combate=EMBOSCADA)
    L.filho("patio_armas", "portao_interno", "norte", 56, 40, of=P["patio_of"], aberto=True, cint=2,
            ritmo="E", combate=ARENA)
    L.filho("armaria", "patio_armas", "leste", 28, 28, op=P["arm_op"], cint=2, ritmo="C", combate=EMBOSCADA)
    L.filho("c_capela", "patio_armas", "oeste", 16, 8, op=P["ccap_op"], aberto=True, cint=2, ritmo="T")
    L.filho("capela", "c_capela", "oeste", 28, 32, of=P["cap_of"], cint=2, ritmo="E", combate=ARENA)
    L.filho("terraco_capela", "capela", "sul", 28, 14, aberto=True, parapeito=["sul", "oeste", "leste"],
            modelo="c_capela", estilo="muralha", cint=2, terraco=False, rotulo="Terraço da Capela",
            tipo="mirante", ritmo="E")
    L.filho("salao", "patio_armas", "norte", 48, 40, op=P["sal_op"], cint=2, ritmo="E", combate=ARENA)
    L.filho("cozinha", "salao", "oeste", 32, 28, op=P["coz_op"], cint=2, ritmo="C", combate=EMBOSCADA)
    L.filho("c_enfermaria", "salao", "norte", 8, 16, op=-12.0, cint=2, ritmo="T")
    L.filho("enfermaria", "c_enfermaria", "norte", 36, 32, of=P["enf_of"], cint=2, ritmo="C", combate=EMBOSCADA)
    L.filho("c_biblioteca", "salao", "norte", 8, 16, op=16.0, cint=2, ritmo="T")
    L.ligar("sacristia", "cozinha", "sul", "capela", "norte", w=8.0, cint=2, modelo="c_capela", estilo="servico",
            rotulo="Passagem da Sacristia", ritmo="T", nota="fecha o laço capela - cozinha - salão")
    L.filho("biblioteca", "c_biblioteca", "norte", 32, 32, of=-12.0, cint=2, ritmo="C", combate=EMBOSCADA)
    sub = dict(sub=True, cint=0, terraco=False)
    L.filho("escada_masmorra", "armaria", "norte", 8, 36, op=P["em_op"], sobe=-18.0, ritmo="T", **sub)
    L.filho("celas", "escada_masmorra", "norte", 40, 24, of=P["celas_of"], ritmo="C", combate=ESTREITO, **sub)
    L.filho("tortura", "celas", "norte", 32, 32, op=P["tort_op"], ritmo="E", combate=ARENA, **sub)
    L.filho("c_criptas", "celas", "oeste", 24, 8, op=P["ccr_op"], sobe=-8.0, ritmo="T", **sub)
    L.filho("criptas", "c_criptas", "oeste", 36, 32, of=P["cr_of"], ritmo="C", combate=EMBOSCADA, **sub)
    L.poco("ossario", "criptas", "oeste", "cozinha", "norte", atalho="criptas", modelo="c_criptas",
           estilo="cripta", rotulo="Poço do Ossário", cint=0, sub=True, terraco=False, ritmo="T",
           nota="poço de içar do celeiro; o alçapão da cozinha abre de baixo")
    L.filho("c_pomar_sobe", "tortura", "norte", 8, 64, op=P["cps_op"], sobe=32.0, ritmo="T",
            rotulo="Saída dos Condenados", **sub)
    L.filho("pomar", "c_pomar_sobe", "norte", 40, 32, of=P["pom_of"], aberto=True, cint=2, ritmo="E",
            combate=ARENA)
    L.ligar("c_pomar", "biblioteca", "norte", "pomar", "sul", w=8.0, atalho="pomar", cint=2, ritmo="T",
            nota="galeria que desce do pomar; a grade da biblioteca abre do lado do pomar")
    # ---- a GRANDE MURALHA (anel 1, lado leste): da torre da cocheira até a esquina nordeste
    L.filho("adarve_leste_sul", "c_atalho", "norte", 8, P["als_len"], sobe=22.0, h=12.0,
            parapeito=["leste", "oeste"], modelo="adarve_leste", rotulo="Grande Muralha (sul)",
            cint=1, ritmo="T", combate=ESTREITO, **muralha)
    L.filho("torre_sudeste", "adarve_leste_sul", "norte", 12, 12, parapeito=["leste", "oeste"],
            modelo="adarve_leste", rotulo="Torre do Meio", cint=1, ritmo="E", **muralha)
    alc = 350.0 - P["als_len"]
    L.filho("adarve_leste_centro", "torre_sudeste", "norte", 8, alc, sobe=22.0, parapeito=["leste", "oeste"],
            modelo="adarve_leste", rotulo="Grande Muralha", cint=1, ritmo="T", combate=ESTREITO, **muralha)
    L.filho("torre_leste", "adarve_leste_centro", "norte", 12, 12, parapeito=["leste"],
            modelo="adarve_leste", rotulo="Torre da Muralha", cint=1, tipo="mirante", ritmo="E",
            **{k: v for k, v in muralha.items() if k != "tipo"})
    L.filho("adarve_leste", "torre_leste", "norte", 8, 88, sobe=30.0, parapeito=["leste", "oeste"], cint=1,
            ritmo="T", combate=ESTREITO, **muralha)
    L.filho("torre_nordeste", "adarve_leste", "norte", 12, 12, parapeito=["norte", "leste"],
            modelo="adarve_norte", rotulo="Torre Nordeste", cint=1, ritmo="E", **muralha)
    L.filho("adarve_norte", "torre_nordeste", "oeste", 52, 8, parapeito=["norte", "sul"], cint=9,
            ritmo="T", combate=ESTREITO, **muralha)
    L.ligar("escada_adarve", "pomar", "leste", "torre_leste", "oeste", w=8.0, aberto=True, cint=9,
            estilo="muralha", terraco=False, ritmo="T")
    # ---- o castelo de cima (anel 3): menagem, jardim suspenso, antecâmara, trono
    alto = dict(cint=3, terraco=False)
    L.filho("torre_base", "adarve_norte", "oeste", 16, 16, ritmo="C", **alto)
    L.filho("escada_t1", "torre_base", "norte", 16, 24, sobe=14.0, ritmo="T", **alto)
    L.filho("patamar", "escada_t1", "norte", 32, 16, of=8.0, ritmo="C", combate=EMBOSCADA, **alto)
    L.filho("escada_t2", "patamar", "sul", 16, 24, op=-8.0, sobe=14.0, ritmo="T", **alto)
    L.filho("antecamara", "escada_t2", "sul", 40, 32, of=P["ant_of"], ritmo="C", combate=ARENA, **alto)
    L.filho("trono", "antecamara", "sul", 56, 48, of=P["tro_of"], ritmo="E", combate="chefe", **alto)
    L.filho("c_jardim", "patamar", "oeste", 16, 8, op=P["cj_op"], ritmo="T", **alto)
    L.filho("jardim_alto", "c_jardim", "oeste", 40, 40, of=P["ja_of"], aberto=True,
            parapeito=["norte", "oeste", "sul"], ritmo="E", combate=ARENA, **alto)
    L.filho("escada_menagem", "patamar", "leste", 12, 12, op=-2.0, tipo="helice", topo=40.0, larg=4.0,
            modelo="escada_t2", estilo="torre", rotulo="Escada da Menagem", ritmo="T", **alto)
    L.filho("terraco_menagem", "escada_menagem", "oeste", 32, 40, of=-14.0, larg=4.0, aberto=True,
            parapeito=["norte", "sul", "oeste", "leste"], modelo="jardim_alto", estilo="muralha",
            rotulo="Alto da Menagem", tipo="mirante", ritmo="E", **alto)
    # ---- atalhos que descem para o começo
    L.ligar("rampa_poterna", "armaria", "sul", "horta", "norte", w=8.0, aberto=True, atalho="armaria",
            cint=9, modelo="c_capela", estilo="muralha", terraco=True, rotulo="Rampa da Poterna", ritmo="T")
    L.ligar("escada_penitentes", "terraco_capela", "sul", "becos", "norte", w=8.0, aberto=True,
            atalho="terraco_capela", cint=9, modelo="c_capela", estilo="muralha", terraco=True,
            rotulo="Escada dos Penitentes", ritmo="T")
    L.ligar("passadico_armaria", "armaria", "leste", "torre_sudeste", "oeste", w=8.0, aberto=True,
            atalho="torre_sudeste", cint=9, modelo="adarve_leste", estilo="muralha", terraco=False,
            parapeito=["norte", "sul"], rotulo="Passadiço da Armaria", ritmo="T",
            nota="ponte de pedra da Grande Muralha à armaria; a grade abre do lado da muralha")
    L.ligar("escada_horta", "horta", "leste", "adarve_leste_sul", "oeste", w=8.0, aberto=True,
            atalho="adarve_leste_sul", cint=9, modelo="adarve_leste", estilo="muralha", terraco=False,
            rotulo="Escada da Horta", ritmo="T", nota="desce da muralha para a horta; abre de cima")
    # o atalho da Grande Muralha: a grade no pé da torre da cocheira abre de cima
    L.atalhos.append({"id": "c_atalho", "abre_de": "c_atalho", "a": "cocheira", "b": "adarve_leste_sul",
                      "setor": "c_atalho"})
    return L


# ======================================================================== TOPOGRAFIA
def _ruido_valor(n, celula, rng):
    """Ruído de valor suave na grade n x n com células de `celula` amostras (interp. quíntica)."""
    m = int(math.ceil(n / celula)) + 2
    g = rng.standard_normal((m, m)).astype(np.float32)
    t = np.arange(n, dtype=np.float32) / celula
    i = np.floor(t).astype(int)
    f = t - i
    f = f * f * f * (f * (f * 6 - 15) + 10)
    a = g[np.ix_(i, i)]; b = g[np.ix_(i, i + 1)]
    c = g[np.ix_(i + 1, i)]; d = g[np.ix_(i + 1, i + 1)]
    fx = f[None, :]; fz = f[:, None]
    return (a * (1 - fx) + b * fx) * (1 - fz) + (c * (1 - fx) + d * fx) * fz


def fbm(n, rng, oitavas=5, celula=64.0):
    h = np.zeros((n, n), np.float32)
    amp, tot = 1.0, 0.0
    for o in range(oitavas):
        h += amp * _ruido_valor(n, celula / (2 ** o), rng)
        tot += amp
        amp *= 0.5
    return h / tot


def ridged(n, rng, oitavas=6, celula=180.0):
    """(1 - |n|)^2 somado em oitavas, cada uma pesada pela anterior (multifractal)."""
    h = np.zeros((n, n), np.float32)
    peso = np.ones((n, n), np.float32)
    amp = 1.0
    for o in range(oitavas):
        r = 1.0 - np.abs(_ruido_valor(n, celula / (2 ** o), rng))
        r = r * r
        r *= peso
        peso = np.clip(r * 1.6, 0, 1)
        h += amp * r
        amp *= 0.5
    return h


def grade_xz(n=TER_N, x0=TER_X0, z0=TER_Z0, passo=TER_PASSO):
    xs = x0 + np.arange(n) * passo
    zs = z0 + np.arange(n) * passo
    return xs, zs


def dist_polilinha(X, Z, pts):
    d = np.full(X.shape, 1e9, np.float32)
    for (ax, az), (bx, bz) in zip(pts[:-1], pts[1:]):
        vx, vz = bx - ax, bz - az
        L2 = vx * vx + vz * vz
        t = np.clip(((X - ax) * vx + (Z - az) * vz) / L2, 0, 1)
        dx = X - (ax + t * vx); dz = Z - (az + t * vz)
        d = np.minimum(d, np.sqrt(dx * dx + dz * dz))
    return d


GARGANTA = [(-1000, 300), (-420, 268), (-180, 238), (-60, 232), (0, 232), (90, 236), (200, 222),
            (330, 170), (1000, 140)]
RAVINA_OESTE = [(-150, 236), (-160, 120), (-168, -40), (-190, -240), (-260, -520), (-400, -1050)]
VALE_LESTE = [(220, 215), (200, 60), (190, -150), (230, -420), (330, -1050)]
CAMPO = (-46, 264, 46, 330)       # a esplanada de chegada, ao sul da ponte (x0, z0, x1, z1)


def pontos_controle(L):
    """Onde a montanha tem que estar, tirado do programa: cada setor quer o chão natural um pouco
    abaixo da laje (terraço raso), o de baixo da terra quer a encosta bem acima do teto, a muralha
    quer a crista uns 14 m abaixo do adarve, o castelo de cima quer o pódio."""
    xs, zs, ts, ws = [], [], [], []
    for s in L.salas.values():
        if s.tipo == "ponte":
            continue
        y0, y1 = s.faixa()
        passo = 8.0
        nx = max(2, int(s.w / passo) + 1)
        nz = max(2, int(s.d / passo) + 1)
        for i in range(nx):
            for j in range(nz):
                x = s.x0() + s.w * i / (nx - 1)
                z = s.z0() + s.d * j / (nz - 1)
                y = s.altura_em(x, z)
                if s.sub:
                    alvo, peso = max(y + 9.0, y1 + 6.0), 0.5
                elif s.tipo in ("adarve",) or s.nome.startswith("torre_") and s.cint == 1:
                    alvo, peso = y - 15.0, 1.0
                elif s.cint == 3:
                    alvo, peso = y - 14.0, 0.8
                elif s.tipo == "helice":
                    alvo, peso = y - 2.0, 0.3
                else:
                    alvo, peso = y - 1.2, 1.0
                xs.append(x); zs.append(z); ts.append(alvo); ws.append(peso)
    # a esplanada de chegada
    for x in np.linspace(CAMPO[0], CAMPO[2], 6):
        for z in np.linspace(CAMPO[1] + 10, CAMPO[3], 5):
            xs.append(x); zs.append(z); ts.append(-1.0); ws.append(1.0)
    # um anel longe, no fundo do vale: a montanha tem que acabar
    for a in np.linspace(0, 2 * math.pi, 90, endpoint=False):
        for r in (260.0, 330.0):
            xs.append(10 + r * math.cos(a) * 0.95); zs.append(-60 + r * math.sin(a) * 1.25)
            ts.append(VALE + 8); ws.append(0.6)
    return np.array(xs), np.array(zs), np.array(ts), np.array(ws)


def topografia(L, rng):
    """H_natural = VALE + Σ A_i exp(-r_i²/2σ²) + fBm + ridged, menos o desfiladeiro."""
    t0 = time.time()
    xs, zs = grade_xz()
    X, Z = np.meshgrid(xs, zs)
    # --- gaussianas: centros numa grade sobre o maciço; amplitudes por mínimos quadrados
    cx = np.arange(-240, 241, RBF_PASSO)
    cz = np.arange(-470, 351, RBF_PASSO)
    C = np.array([(a, b) for a in cx for b in cz])
    px, pz, pt, pw = pontos_controle(L)
    d2 = (px[:, None] - C[None, :, 0]) ** 2 + (pz[:, None] - C[None, :, 1]) ** 2
    A = np.exp(-d2 / (2 * RBF_SIGMA ** 2)) * pw[:, None]
    b = (pt - VALE) * pw
    amp = np.linalg.solve(A.T @ A + RBF_LAMBDA * np.eye(len(C)), A.T @ b)
    H = np.full(X.shape, VALE, np.float32)
    jan = int(3.2 * RBF_SIGMA / TER_PASSO)
    for (gx, gz), a in zip(C, amp):
        if abs(a) < 1e-3:
            continue
        i = int((gz - TER_Z0) / TER_PASSO); j = int((gx - TER_X0) / TER_PASSO)
        i0, i1 = max(0, i - jan), min(TER_N, i + jan + 1)
        j0, j1 = max(0, j - jan), min(TER_N, j + jan + 1)
        dx = X[i0:i1, j0:j1] - gx; dz = Z[i0:i1, j0:j1] - gz
        H[i0:i1, j0:j1] += a * np.exp(-(dx * dx + dz * dz) / (2 * RBF_SIGMA ** 2))
    resid = np.abs(amostrar(H, px, pz) - pt)
    # --- serras ao longe: ridged, que cresce com a distância ao centro da cidadela
    r = np.sqrt((X - 10) ** 2 + ((Z + 60) / 1.15) ** 2)
    longe = np.clip((r - RIDGED_INI) / (RIDGED_FIM - RIDGED_INI), 0, 1)
    longe = longe * longe * (3 - 2 * longe)
    H += RIDGED_AMP * longe * (ridged(TER_N, rng) - 0.35)
    # --- fBm: a rugosidade de perto (menor no miolo, que vai ser terraço)
    H += FBM_AMP * (1 + 3 * longe) * fbm(TER_N, rng)
    # --- o desfiladeiro: perfil em V com paredões, perto da ponte; ravina a oeste e vale a leste
    for linha, fundo, meia, k in ((GARGANTA, GARGANTA_FUNDO, GARGANTA_MEIA, 1.6),
                                  (RAVINA_OESTE, -30.0, 46.0, 1.4), (VALE_LESTE, -24.0, 60.0, 1.2)):
        d = dist_polilinha(X, Z, linha)
        perfil = fundo + (np.clip(d / meia, 0, None) ** k) * (0.0 - fundo)
        # suaviza o encontro (min suave) para o lábio não virar quina
        kk = 6.0
        h_ = np.clip(0.5 + 0.5 * (perfil - H) / kk, 0, 1)
        H = perfil * (1 - h_) + H * h_ - kk * h_ * (1 - h_)
    print("  topografia natural: %d gaussianas, resíduo médio %.2f m (máx %.1f), %.1f s"
          % (len(C), resid.mean(), resid.max(), time.time() - t0))
    return H, X, Z


def amostrar(H, x, z, x0=TER_X0, z0=TER_Z0, passo=TER_PASSO):
    n = H.shape[0]
    fx = (np.asarray(x) - x0) / passo
    fz = (np.asarray(z) - z0) / passo
    j = np.clip(np.floor(fx).astype(int), 0, H.shape[1] - 2)
    i = np.clip(np.floor(fz).astype(int), 0, n - 2)
    tx = np.clip(fx - j, 0, 1); tz = np.clip(fz - i, 0, 1)
    return (H[i, j] * (1 - tx) + H[i, j + 1] * tx) * (1 - tz) + (H[i + 1, j] * (1 - tx) + H[i + 1, j + 1] * tx) * tz


def terracos(L, Hn, X, Z):
    """H_final = lerp(H_natural, H_terraco, máscara). A máscara é 1 sob o setor (mais a faixa
    cheia) e cai em smoothstep até a borda; onde dois setores disputam, ganha o de máscara maior
    (e no empate o mais baixo: cortar é melhor que aterrar). Debaixo da terra, a encosta é
    levantada acima do teto."""
    H = Hn.copy()
    melhor = np.zeros(H.shape, np.float32)
    alvo = np.zeros(H.shape, np.float32)
    salas = [s for s in L.salas.values() if s.terraco and not s.sub]
    pads = salas + [Sala("campo", (CAMPO[0] + CAMPO[2]) / 2, (CAMPO[1] + CAMPO[3]) / 2,
                         CAMPO[2] - CAMPO[0], CAMPO[3] - CAMPO[1], 0.0)]
    for s in pads:
        m = TERRACO_CHEIO + TERRACO_BORDA
        j0 = max(0, int((s.x0() - m - TER_X0) / TER_PASSO)); j1 = min(TER_N, int((s.x1() + m - TER_X0) / TER_PASSO) + 2)
        i0 = max(0, int((s.z0() - m - TER_Z0) / TER_PASSO)); i1 = min(TER_N, int((s.z1() + m - TER_Z0) / TER_PASSO) + 2)
        x = X[i0:i1, j0:j1]; z = Z[i0:i1, j0:j1]
        dx = np.maximum(np.maximum(s.x0() - x, x - s.x1()), 0)
        dz = np.maximum(np.maximum(s.z0() - z, z - s.z1()), 0)
        d = np.sqrt(dx * dx + dz * dz)
        t = np.clip((d - TERRACO_CHEIO) / TERRACO_BORDA, 0, 1)
        w = 1 - t * t * (3 - 2 * t)
        if s.rampa:
            if s.rampa["eixo"] == "x":
                tt = np.clip((x - s.x0()) / s.w, 0, 1)
            else:
                tt = np.clip((z - s.z0()) / s.d, 0, 1)
            y = s.piso + (s.rampa["para"] - s.piso) * tt
        else:
            y = np.full(x.shape, s.piso, np.float32)
        y = y - TERRACO_FOLGA
        mb = melhor[i0:i1, j0:j1]; ab = alvo[i0:i1, j0:j1]
        ganha = (w > mb + 1e-4) | ((np.abs(w - mb) <= 1e-4) & (y < ab))
        mb[ganha] = w[ganha]; ab[ganha] = y[ganha]
    H = H * (1 - melhor) + alvo * melhor
    # dentro da pegada de um setor de terraço, nunca acima do piso
    for s in salas:
        j0 = max(0, int((s.x0() - 1 - TER_X0) / TER_PASSO)); j1 = min(TER_N, int((s.x1() + 1 - TER_X0) / TER_PASSO) + 2)
        i0 = max(0, int((s.z0() - 1 - TER_Z0) / TER_PASSO)); i1 = min(TER_N, int((s.z1() + 1 - TER_Z0) / TER_PASSO) + 2)
        lo = min(s.faixa()) - TERRACO_FOLGA
        H[i0:i1, j0:j1] = np.minimum(H[i0:i1, j0:j1], max(s.faixa()) - TERRACO_FOLGA)
    # debaixo da terra: a encosta passa por cima do teto
    for s in L.salas.values():
        if not s.sub:
            continue
        j0 = max(0, int((s.x0() - 3 - TER_X0) / TER_PASSO)); j1 = min(TER_N, int((s.x1() + 3 - TER_X0) / TER_PASSO) + 2)
        i0 = max(0, int((s.z0() - 3 - TER_Z0) / TER_PASSO)); i1 = min(TER_N, int((s.z1() + 3 - TER_Z0) / TER_PASSO) + 2)
        x = X[i0:i1, j0:j1]; z = Z[i0:i1, j0:j1]
        topo = np.full(x.shape, max(s.faixa()) + 6.5, np.float32)
        if s.rampa:
            tt = np.clip(((x - s.x0()) / s.w) if s.rampa["eixo"] == "x" else ((z - s.z0()) / s.d), 0, 1)
            topo = s.piso + (s.rampa["para"] - s.piso) * tt + 6.5
        H[i0:i1, j0:j1] = np.maximum(H[i0:i1, j0:j1], topo)
    # e de novo o corte das salas de cima, que manda (a boca do túnel encosta nelas)
    for s in salas:
        j0 = max(0, int((s.x0() - TER_X0) / TER_PASSO)); j1 = min(TER_N, int((s.x1() - TER_X0) / TER_PASSO) + 1)
        i0 = max(0, int((s.z0() - TER_Z0) / TER_PASSO)); i1 = min(TER_N, int((s.z1() - TER_Z0) / TER_PASSO) + 1)
        H[i0:i1, j0:j1] = np.minimum(H[i0:i1, j0:j1], max(s.faixa()) - TERRACO_FOLGA)
    return H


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
ROTA = ["ponte", "barbaca", "patio_entrada", "vila", "becos", "mercado",
        "patamar_escadaria", "portao_interno", "patio_armas", "c_capela", "capela", "sacristia", "cozinha",
        "salao", "enfermaria", "salao", "biblioteca", "salao", "patio_armas", "armaria",
        "escada_masmorra", "celas", "tortura", "c_pomar_sobe", "pomar",
        "escada_adarve", "torre_leste", "adarve_leste", "torre_nordeste", "adarve_norte", "torre_base",
        "patamar", "escada_t2", "antecamara", "trono"]
DESVIOS = [("patio_entrada", "cocheira"), ("vila", "mirante_desfiladeiro"), ("mercado", "horta"),
           ("capela", "terraco_capela"), ("celas", "criptas"), ("patamar", "jardim_alto"),
           ("patamar", "terraco_menagem")]
MARCOS_TEMPO = {"patio_entrada": 3, "mercado": 10, "armaria": 19, "pomar": 25, "adarve_norte": 31,
                "patamar": 35, "trono": 40}
# Orçamento de luta por espaço (s): é o que o level design PEDE de cada sala, não medida.
LUTA = {ARENA: 75, EMBOSCADA: 55, ESTREITO: 30, PASSAGEM: 10, "chefe": 300}
EXPLORA = {"mirante": 25, "sala": 8}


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
def sobreposicoes(L):
    """Volume (m³) em que dois setores invadem um ao outro com menos de 3 m de folga vertical."""
    tot = 0.0
    lista = []
    nomes = list(L.salas)
    for i in range(len(nomes)):
        A = L.salas[nomes[i]]
        for j in range(i + 1, len(nomes)):
            B = L.salas[nomes[j]]
            ox = min(A.x1(), B.x1()) - max(A.x0(), B.x0())
            oz = min(A.z1(), B.z1()) - max(A.z0(), B.z0())
            if ox <= 0.05 or oz <= 0.05:
                continue
            a0, a1 = A.faixa(); b0, b1 = B.faixa()
            pa = a1 + (A.__dict__.get("pe", 0) or 5.0) + 0.8
            pb = b1 + 5.0 + 0.8
            sep = max(b0 - (a1 + 4.6), a0 - (b1 + 4.6))
            if sep >= 0:
                continue
            v = ox * oz * (-sep)
            tot += v
            lista.append((A.nome, B.nome, round(ox * oz, 1), round(sep, 1)))
    return tot, lista


def custo(L, Hn, detalhe=False):
    C = {}
    vol, lista = sobreposicoes(L)
    C["sobreposicao"] = vol
    # vão dentro do lado, longe da quina
    ruim = 0.0
    for p in L.portas:
        for nome, lado, pos in ((p["a"], p["la"], p["pa"]), (p["b"], p["lb"], p["pb"])):
            S = L.salas[nome]
            folga = S.comp_lado(lado) / 2 - abs(pos) - p["larg"] / 2 - 0.4
            if folga < 0:
                ruim += -folga
    C["vao"] = ruim + 10.0 * len(L.erros)
    # relações de programa (distâncias entre centros, m)
    S = L.salas

    def dist(a, b):
        return math.hypot(S[a].x - S[b].x, S[a].z - S[b].z)
    rel = 0.0
    rel += max(0, dist("cozinha", "salao") - 45)
    rel += max(0, dist("armaria", "patio_armas") - 45)
    rel += max(0, dist("estabulos", "patio_entrada") - 40)
    mil = [S[n] for n in ("patio_armas", "armaria", "salao", "portao_interno")]
    bx0 = min(m.x0() for m in mil) - 60; bx1 = max(m.x1() for m in mil) + 60
    bz0 = min(m.z0() for m in mil) - 60; bz1 = max(m.z1() for m in mil) + 60
    for n in ("celas", "tortura"):
        rel += max(0, bx0 - S[n].x, S[n].x - bx1) + max(0, bz0 - S[n].z, S[n].z - bz1)
    rel += max(0, S["trono"].piso + 1 - max(s.faixa()[1] for k, s in S.items()
                                            if k not in ("trono", "terraco_menagem", "escada_menagem", "antecamara")))
    rel += max(0, 90 - S["jardim_alto"].piso) * 0.5
    C["relacoes"] = rel
    # terreno: quanto corta/aterra cada setor contra a montanha natural
    tc = 0.0
    if Hn is not None:
        for s in S.values():
            if not s.terraco or s.sub:
                continue
            xs = np.array([s.x0(), s.x, s.x1(), s.x0(), s.x1()])
            zs = np.array([s.z0(), s.z, s.z1(), s.z1(), s.z0()])
            h = amostrar(Hn, xs, zs)
            y = np.array([s.altura_em(a, b) for a, b in zip(xs, zs)])
            tc += float(np.mean(np.maximum(np.abs(h - y) - 4.0, 0))) * (s.w * s.d) / 400.0
    C["terreno"] = tc
    # muralha: a escada do adarve tem que achar a torre
    C["rampas"] = sum(max(0, s.inclinacao() - 0.58) * 100 for s in S.values())
    t, _, _ = tempo_rota(L)
    C["tempo"] = abs(t - 480.0) / 60.0 if t < math.inf else 1e3
    W = {"sobreposicao": 0.05, "vao": 20.0, "relacoes": 0.4, "terreno": 0.3, "rampas": 5.0, "tempo": 2.0}
    total = sum(W[k] * v for k, v in C.items())
    if detalhe:
        return total, C, lista
    return total


def recozer(Hn, iters=1400, T0=8.0, T1=0.05, rng=None):
    rng = rng or random.Random(SEMENTE)
    P = {k: v[0] for k, v in FOLGAS.items()}
    L = planta(P)
    c = custo(L, Hn)
    melhor, cmelhor = dict(P), c
    hist = []
    aceitos = 0
    for it in range(iters):
        T = T0 * (T1 / T0) ** (it / max(1, iters - 1))
        k = rng.choice(list(FOLGAS))
        ini, lo, hi = FOLGAS[k]
        Q = dict(P)
        Q[k] = float(min(hi, max(lo, P[k] + rng.choice((-4, -2, -1, 1, 2, 4)))))
        Lq = planta(Q)
        cq = custo(Lq, Hn)
        if cq < c or rng.random() < math.exp(-(cq - c) / T):
            P, c = Q, cq
            aceitos += 1
            if c < cmelhor:
                melhor, cmelhor = dict(P), c
        if it % 100 == 0:
            hist.append((it, round(T, 3), round(c, 3), round(cmelhor, 3)))
    return melhor, cmelhor, hist, aceitos / iters


# ======================================================================== MURALHAS (Fourier)
def anel_fourier(L, cint_min, centro, K, margem_in, margem_out, n=360, na_linha=(), interno=None, folga_anel=9.0):
    """r(θ) = R + Σ_{k=1..K} a_k cos(kθ + φ_k), ajustado por mínimos quadrados pesados a um alvo
    entre o que tem que ficar DENTRO (setores do cinturão >= cint_min) e o que tem que ficar FORA
    (os de fora), com reajuste iterativo até não cortar ninguém de dentro."""
    cx, cz = centro
    th = np.linspace(0, 2 * math.pi, n, endpoint=False)
    # o MIRANTE do próprio cinturão fica de fora: o muro passa por trás dele (e é recortado ali), e o
    # balcão avança para o vazio como uma guarita — senão o anel o cercava e tapava a vista
    dentro = [s for s in L.salas.values() if (s.cint >= cint_min and s.cint not in (9,)) and s.cint != -1
              and not s.sub and s.nome not in na_linha and not (s.tipo == "mirante" and s.cint == cint_min)]
    fora = [s for s in L.salas.values() if 0 < s.cint < cint_min or s.cint == -1]

    def raio_setores(lista, maior):
        r = np.full(n, 0.0 if maior else 1e9)
        for s in lista:
            for x in np.linspace(s.x0(), s.x1(), max(2, int(s.w / 3))):
                for z in (s.z0(), s.z1()):
                    a = math.atan2(z - cz, x - cx) % (2 * math.pi)
                    i = int(a / (2 * math.pi) * n) % n
                    rr = math.hypot(x - cx, z - cz)
                    r[i] = max(r[i], rr) if maior else min(r[i], rr)
            for z in np.linspace(s.z0(), s.z1(), max(2, int(s.d / 3))):
                for x in (s.x0(), s.x1()):
                    a = math.atan2(z - cz, x - cx) % (2 * math.pi)
                    i = int(a / (2 * math.pi) * n) % n
                    rr = math.hypot(x - cx, z - cz)
                    r[i] = max(r[i], rr) if maior else min(r[i], rr)
        return r

    r_in = raio_setores(dentro, True)
    # espalha o máximo para os vizinhos angulares (um retângulo ocupa uma faixa de ângulos)
    r_in = np.maximum.reduce([np.roll(r_in, k) for k in range(-4, 5)])
    r_out = raio_setores(fora, False)
    r_out = np.minimum.reduce([np.roll(r_out, k) for k in range(-4, 5)])
    lim_in = r_in + margem_in
    if interno:
        # o anel de dentro tem que caber inteiro, com folga: é isso que impede dois anéis de se cruzarem
        r_x = np.zeros(n)
        dens = []
        for i in range(len(interno)):
            a, b = interno[i], interno[(i + 1) % len(interno)]
            k = max(2, int(math.dist(a, b) / 2))
            dens += [(a[0] + (b[0] - a[0]) * t / k, a[1] + (b[1] - a[1]) * t / k) for t in range(k)]
        for x, z in dens:
            a = math.atan2(z - cz, x - cx) % (2 * math.pi)
            i = int(a / (2 * math.pi) * n) % n
            r_x[i] = max(r_x[i], math.hypot(x - cx, z - cz))
        r_x = np.maximum.reduce([np.roll(r_x, k) for k in range(-3, 4)])
        lim_in = np.maximum(lim_in, r_x + folga_anel)
        r_in = np.maximum(r_in, r_x)
    alvo = np.where(r_out < 1e8, np.minimum(lim_in + 6.0, 0.5 * (lim_in + r_out - margem_out)), lim_in + 4.0)
    alvo = np.maximum(alvo, lim_in)
    w = np.ones(n)
    # NA LINHA: setores que SÃO o muro (a Grande Muralha). O anel passa pelo eixo deles.
    if na_linha:
        r_l = np.full(n, np.nan)
        for nome in na_linha:
            s = L.salas[nome]
            for z in np.linspace(s.z0(), s.z1(), max(2, int(s.d / 2))):
                for x in np.linspace(s.x0(), s.x1(), max(2, int(s.w / 2))):
                    a = math.atan2(z - cz, x - cx) % (2 * math.pi)
                    i = int(a / (2 * math.pi) * n) % n
                    rr = math.hypot(s.x - cx, z - cz) if s.d > s.w else math.hypot(x - cx, s.z - cz)
                    r_l[i] = rr if np.isnan(r_l[i]) else max(r_l[i], rr)
        tem = ~np.isnan(r_l)
        alvo = np.where(tem, r_l, alvo)
        lim_in = np.where(tem, np.minimum(lim_in, r_l - 0.5), lim_in)
        w = np.where(tem, 8.0, w)
    M = [np.ones(n)]
    for k in range(1, K + 1):
        M += [np.cos(k * th), np.sin(k * th)]
    M = np.array(M).T
    for _ in range(60):
        coef, *_ = np.linalg.lstsq(M * w[:, None], alvo * w, rcond=None)
        r = M @ coef
        viol = lim_in - r
        if viol.max() <= 0.05:
            break
        w = w + 2.0 * (viol > 0)
        alvo = alvo + np.maximum(viol, 0) * 0.6
    R = coef[0]
    a = [math.hypot(coef[2 * k - 1], coef[2 * k]) for k in range(1, K + 1)]
    phi = [math.atan2(-coef[2 * k], coef[2 * k - 1]) for k in range(1, K + 1)]
    pts = [(cx + rr * math.cos(t), cz + rr * math.sin(t)) for rr, t in zip(r, th)]
    folga_fora = float(np.min(np.where(r_out < 1e8, r_out - r, 1e9)))
    return {"R": float(R), "a": a, "phi": phi, "pts": pts, "folga_dentro": float((r - r_in).min()),
            "folga_fora": folga_fora, "r": r, "th": th, "centro": centro}


def dist_poligono(p, poly):
    best = 1e9
    n = len(poly)
    for i in range(n):
        a, b = poly[i], poly[(i + 1) % n]
        vx, vz = b[0] - a[0], b[1] - a[1]
        L2 = vx * vx + vz * vz or 1e-9
        t = max(0, min(1, ((p[0] - a[0]) * vx + (p[1] - a[1]) * vz) / L2))
        best = min(best, math.hypot(p[0] - a[0] - t * vx, p[1] - a[1] - t * vz))
    return best


def aninhar(pts, externo, centro, folga):
    """Puxa para o centro (ao longo do raio) todo ponto do anel interno que estiver fora do externo
    ou a menos de `folga` dele: anéis concêntricos não se cruzam nem se encostam."""
    r = []
    for p in pts:
        def ok(t):
            q = (centro[0] + (p[0] - centro[0]) * t, centro[1] + (p[1] - centro[1]) * t)
            return ponto_no_poligono(q, externo) and dist_poligono(q, externo) >= folga
        if ok(1.0):
            r.append(p)
            continue
        lo, hi = 0.0, 1.0
        for _ in range(24):
            m = (lo + hi) / 2
            if ok(m):
                lo = m
            else:
                hi = m
        r.append((centro[0] + (p[0] - centro[0]) * lo, centro[1] + (p[1] - centro[1]) * lo))
    return r


def emendar_grande_muralha(pts, centro, L):
    """O anel 1 no lado leste É a Grande Muralha (setores andáveis). Tira do Fourier o arco que ela
    cobre e põe no lugar o eixo dela, reto: da torre da cocheira à torre nordeste."""
    S = L.salas
    xm = S["adarve_leste_sul"].x
    zs = S["c_atalho"].z
    zn = S["torre_nordeste"].z
    a_s = math.atan2(zs - centro[1], xm - centro[0]) % (2 * math.pi)
    a_n = math.atan2(zn - centro[1], xm - centro[0]) % (2 * math.pi)

    def no_arco(a):            # o arco leste vai de a_n (passando por 0) até a_s
        return a >= a_n or a <= a_s
    resto = [p for p in pts if not no_arco(math.atan2(p[1] - centro[1], p[0] - centro[0]) % (2 * math.pi))]
    linha = [(xm, z) for z in np.arange(zn, zs + 0.1, 6.0)]
    # `resto` vai de a_s até a_n em θ crescente; a linha fecha de a_n até a_s
    return resto + linha


def douglas_peucker(pts, tol):
    if len(pts) < 3:
        return pts
    a, b = np.array(pts[0]), np.array(pts[-1])
    ab = b - a
    L2 = float(ab @ ab) or 1e-9
    dmax, imax = 0.0, 0
    for i in range(1, len(pts) - 1):
        p = np.array(pts[i])
        t = max(0, min(1, float((p - a) @ ab) / L2))
        d = float(np.linalg.norm(p - (a + t * ab)))
        if d > dmax:
            dmax, imax = d, i
    if dmax > tol:
        return douglas_peucker(pts[:imax + 1], tol)[:-1] + douglas_peucker(pts[imax:], tol)
    return [pts[0], pts[-1]]


def simplificar_anel(pts, tol):
    # fecha o laço e simplifica em duas metades para o DP não perder a quina do começo
    n = len(pts)
    meio = n // 2
    a = douglas_peucker(pts[:meio + 1], tol)
    b = douglas_peucker(pts[meio:] + [pts[0]], tol)
    return a[:-1] + b[:-1]


def segmento_corta_ret(p, q, s, folga):
    """Clip de Liang-Barsky: o trecho do segmento pq dentro do retângulo do setor (alargado)."""
    x0, x1, z0, z1 = s.x0() - folga, s.x1() + folga, s.z0() - folga, s.z1() + folga
    dx, dz = q[0] - p[0], q[1] - p[1]
    t0, t1 = 0.0, 1.0
    for pp, qq in ((-dx, p[0] - x0), (dx, x1 - p[0]), (-dz, p[1] - z0), (dz, z1 - p[1])):
        if abs(pp) < 1e-12:
            if qq < 0:
                return None
            continue
        t = qq / pp
        if pp < 0:
            t0 = max(t0, t)
        else:
            t1 = min(t1, t)
        if t0 > t1:
            return None
    return (t0, t1)


PASSO_MURO = 12.0        # comprimento máximo de um pedaço de muro: o topo de cada um segue a terra dele
RAIO_MURO_BAIXO = 45.0   # trecho de muro (e torre) a menos disto de um mirante desce abaixo do piso dele


def dist_ponto_segmento(p, a, b):
    ax, az = a; bx, bz = b
    dx, dz = bx - ax, bz - az
    l2 = dx * dx + dz * dz
    t = 0.0 if l2 < 1e-9 else max(0.0, min(1.0, ((p[0] - ax) * dx + (p[1] - az) * dz) / l2))
    return math.hypot(p[0] - ax - t * dx, p[1] - az - t * dz)


def muralhas(L, H, rng):
    """Três anéis concêntricos. Para cada um: Fourier, Douglas-Peucker, torres nas quinas
    (> 18°) e por comprimento de arco (<= PASSO_TORRE), e recorte onde um setor atravessa a linha
    (vira portão/poterna; o setor é que leva a passagem)."""
    S = L.salas
    cfg = [
        # anel, cinturões dentro, centro, harmônicas, margem dentro, margem fora, altura muro, torre extra, passo torre
        (1, 1, (12.0, -40.0), 10, 7.0, 4.0, (15.0, 20.0), 9.0, 62.0),
        (2, 2, (10.0, -150.0), 8, 7.0, 4.0, (20.0, 26.0), 10.0, 56.0),
        (3, 3, (16.0, -300.0), 6, 6.0, 3.0, (22.0, 26.0), 12.0, 48.0),
    ]
    grande = [n for n, s in S.items() if s.cint == 1 and (s.tipo == "adarve" or n.startswith("torre_"))]
    aneis = []
    interno = None
    # de DENTRO para fora: cada anel tem que envolver o de dentro com folga
    for anel, cmin, centro, K, mi, mo, (hmin, hmax), extra, passo in reversed(cfg):
        f = anel_fourier(L, cmin, centro, K, mi, mo, na_linha=grande if anel == 1 else (), interno=interno)
        pts = f["pts"]
        if anel == 1:
            pts = emendar_grande_muralha(pts, centro, L)
        poly = simplificar_anel(pts, 2.5)
        interno = poly
        # torres: quinas e passo de arco
        torres = []
        n = len(poly)
        for i in range(n):
            a, b, c = np.array(poly[i - 1]), np.array(poly[i]), np.array(poly[(i + 1) % n])
            u, v = b - a, c - b
            ang = math.degrees(math.acos(max(-1, min(1, float(u @ v) / (np.linalg.norm(u) * np.linalg.norm(v) + 1e-9)))))
            if ang > 18:
                torres.append(tuple(b))
        # passo de arco
        tor2 = []
        for i in range(n):
            a, b = np.array(poly[i]), np.array(poly[(i + 1) % n])
            comp = float(np.linalg.norm(b - a))
            k = int(comp // passo)
            for j in range(1, k + 1):
                p = a + (b - a) * j / (k + 1)
                tor2.append(tuple(p))
        torres += tor2
        # recorte pelos setores (portões): trechos de muro que sobram
        trechos = []
        for i in range(n):
            p, q = poly[i], poly[(i + 1) % n]
            cortes = []
            sobre = []   # galeria subterrânea por baixo do muro: o alicerce para acima do teto dela
            for s in S.values():
                r = segmento_corta_ret(p, q, s, 1.5)
                if r and s.sub:
                    sobre.append((r[0], r[1], s.faixa()[1] + 7.0))
                elif r:
                    cortes.append(r)
            cortes.sort()
            livres = []
            t = 0.0
            for a0, a1 in cortes:
                if a0 > t:
                    livres.append((t, a0))
                t = max(t, a1)
            if t < 1.0:
                livres.append((t, 1.0))
            for l0, l1 in livres:
                marcos = sorted({l0, l1} | {c for u0, u1, _ in sobre for c in (u0, u1) if l0 < c < l1})
                for a0, a1 in zip(marcos, marcos[1:]):
                    pa = (p[0] + (q[0] - p[0]) * a0, p[1] + (q[1] - p[1]) * a0)
                    pb = (p[0] + (q[0] - p[0]) * a1, p[1] + (q[1] - p[1]) * a1)
                    piso_min = max([b for u0, u1, b in sobre if u0 < (a0 + a1) / 2 < u1], default=-1e9)
                    if math.dist(pa, pb) > 1.0:
                        trechos.append((pa, pb, piso_min))
        # tira torre que cai dentro de setor; marca as que flanqueiam um corte
        def dentro_de_setor(pt, folga=2.0):
            return any(s.x0() - folga < pt[0] < s.x1() + folga and s.z0() - folga < pt[1] < s.z1() + folga
                       for s in S.values())
        torres = [t for t in torres if not dentro_de_setor(t, 4.0)]
        # torres distantes umas das outras pelo menos 14 m
        filtradas = []
        for t in torres:
            if all(math.dist(t, u) > 14 for u in filtradas):
                filtradas.append(t)
        # alturas: a base é o chão sob o muro; o topo acompanha o chão suavizado + a altura do muro
        def chao(pt):
            return float(amostrar(H, [pt[0]], [pt[1]])[0])
        tre = []
        # O muro ACOMPANHA A TERRA: cada trecho vai em pedaços de até PASSO_MURO, e cada pedaço tem o
        # topo na altura do chão dele + a altura do muro. Uma linha reta de ponta a ponta virava, sobre
        # uma ravina, uma barragem de 100 m (e a torre ali, uma coluna de 170 m).
        for pa, pb, piso_min in trechos:
            comp = math.dist(pa, pb)
            alt = hmin + (hmax - hmin) * rng.random()
            npc = max(1, math.ceil(comp / PASSO_MURO))
            for j in range(npc):
                qa = (pa[0] + (pb[0] - pa[0]) * j / npc, pa[1] + (pb[1] - pa[1]) * j / npc)
                qb = (pa[0] + (pb[0] - pa[0]) * (j + 1) / npc, pa[1] + (pb[1] - pa[1]) * (j + 1) / npc)
                k = max(3, int(math.dist(qa, qb) / 2) + 1)
                amostras = [(qa[0] + (qb[0] - qa[0]) * i / (k - 1), qa[1] + (qb[1] - qa[1]) * i / (k - 1)) for i in range(k)]
                hs = [chao(p) for p in amostras]
                if piso_min > min(hs) - 0.5:
                    continue   # a galeria sai perto da superfície: ali o muro abre (poterna), não passa por cima
                topo_a = max(hs[: max(1, k // 3)]) + alt
                topo_b = max(hs[-max(1, k // 3):]) + alt
                tre.append({"a": [round(qa[0], 2), round(qa[1], 2)], "b": [round(qb[0], 2), round(qb[1], 2)],
                            "base": round(max(min(hs) - 2.0, piso_min), 2), "topo_a": round(topo_a, 2),
                            "topo_b": round(topo_b, 2), "esp": 3.2 if anel == 1 else 3.8})
        # DIANTE DE UM MIRANTE o muro desce: um pano baixo, de topo abaixo do piso do balcão, em vez da
        # cortina inteira tapando a vista a 20 m do olho
        mirs = [m for m in S.values() if m.tipo == "mirante" and not m.sub]

        def teto_mirante(pt_a, pt_b=None):
            teto = 1e9
            for m in mirs:
                d = dist_ponto_segmento((m.x, m.z), pt_a, pt_b or pt_a)
                if d < RAIO_MURO_BAIXO:
                    teto = min(teto, m.piso - 2.0)
            return teto
        for tr in tre:
            tt = teto_mirante(tuple(tr["a"]), tuple(tr["b"]))
            if tt < 1e8:
                tr["topo_a"] = round(max(tr["base"] + 4.0, min(tr["topo_a"], tt)), 2)
                tr["topo_b"] = round(max(tr["base"] + 4.0, min(tr["topo_b"], tt)), 2)
                tr["baixo"] = True
        tor = []
        for t in filtradas:
            h0 = chao(t)
            # o topo de uma torre passa o do muro vizinho em `extra`
            # (só os pedaços que encostam nela: o muro já segue a terra, a torre também)
            vizinhos = [tr["topo_a"] if math.dist(t, tr["a"]) < math.dist(t, tr["b"]) else tr["topo_b"]
                        for tr in tre if min(math.dist(t, tr["a"]), math.dist(t, tr["b"])) < PASSO_MURO]
            topo = max(max(vizinhos) if vizinhos else h0 + hmax, h0 + hmin) + extra
            if teto_mirante(t) < 1e8:
                # bastião baixo diante do mirante: 1,5 m acima do muro rebaixado (topos no mesmo plano brigam)
                topo = max(h0 + 6.0, min(topo, teto_mirante(t) + 1.5))
            raio = 5.0 if anel == 1 else 5.6
            ruina = False
            tor.append({"x": round(t[0], 2), "z": round(t[1], 2), "r": raio, "base": round(h0 - 2.0, 2),
                        "topo": round(topo, 2), "ruina": ruina})
        aneis.append({"anel": anel, "R": round(f["R"], 2), "a": [round(v, 3) for v in f["a"]],
                      "phi": [round(v, 3) for v in f["phi"]], "centro": centro, "harmonicas": K,
                      "poligono": [[round(p[0], 2), round(p[1], 2)] for p in poly],
                      "trechos": tre, "torres": tor,
                      "folga_dentro": round(f["folga_dentro"], 2), "folga_fora": round(f["folga_fora"], 2)})
    aneis.sort(key=lambda a: a["anel"])
    # a torre arruinada: a do anel 1 mais a oeste
    oeste = min(aneis[0]["torres"], key=lambda t: t["x"])
    oeste["ruina"] = True
    oeste["topo"] = round(oeste["base"] + (oeste["topo"] - oeste["base"]) * 0.55, 2)
    return aneis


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


# ======================================================================== MIRANTES
def marcos(L, aneis):
    S = L.salas
    keep_x = (S["torre_base"].x0() + S["escada_menagem"].x1()) / 2
    keep_z = (S["patamar"].z0() + S["torre_base"].z1()) / 2
    cap = S["capela"]
    return [
        {"id": "menagem", "nome": "Torre de Menagem", "x": keep_x, "z": keep_z, "y": S["terraco_menagem"].piso + 14.0},
        {"id": "campanario", "nome": "Campanário da Capela", "x": cap.x0() + 5, "z": cap.z0() + 5, "y": cap.piso + 44.0},
        {"id": "portao", "nome": "Portão Monumental", "x": S["barbaca"].x, "z": S["barbaca"].z, "y": S["barbaca"].piso + 22.0},
        {"id": "ponte", "nome": "Ponte do Desfiladeiro", "x": S["ponte"].x, "z": S["ponte"].z, "y": -20.0},
        {"id": "grande_muralha", "nome": "Grande Muralha", "x": S["torre_sudeste"].x, "z": S["torre_sudeste"].z,
         "y": S["torre_sudeste"].piso + 6.0},
        {"id": "jardim", "nome": "Jardim Suspenso", "x": S["jardim_alto"].x, "z": S["jardim_alto"].z, "y": S["jardim_alto"].piso + 4.0},
        {"id": "ruina", "nome": "Torre Arruinada", "x": [t for t in aneis[0]["torres"] if t["ruina"]][0]["x"],
         "z": [t for t in aneis[0]["torres"] if t["ruina"]][0]["z"],
         "y": [t for t in aneis[0]["torres"] if t["ruina"]][0]["topo"]},
        {"id": "salao", "nome": "Telhado do Grande Salão", "x": S["salao"].x, "z": S["salao"].z, "y": S["salao"].piso + 24.0},
        {"id": "trono", "nome": "Salão do Trono", "x": S["trono"].x, "z": S["trono"].z, "y": S["trono"].piso + 28.0},
    ]


def mirantes_def(L):
    S = L.salas

    def em(nome, fx=0.5, fz=0.5, lado=None):
        s = S[nome]
        x = s.x0() + s.w * fx; z = s.z0() + s.d * fz
        return x, s.altura_em(x, z) + 1.7, z
    return [
        ("m_ponte", "Ponte do Desfiladeiro", "ponte", em("ponte", 0.5, 0.45)),
        ("m_muralha_inferior", "Muralha Inferior", "adarve_leste_sul", em("adarve_leste_sul", 0.5, 0.93)),
        ("m_desfiladeiro", "Balcão do Desfiladeiro", "mirante_desfiladeiro", em("mirante_desfiladeiro", 0.2, 0.5)),
        ("m_belvedere", "Belvedere da Escadaria", "patamar_escadaria", em("patamar_escadaria", 0.5, 0.8)),
        ("m_capela", "Terraço da Capela", "terraco_capela", em("terraco_capela", 0.4, 0.8)),
        ("m_muralha_intermediaria", "Torre da Muralha", "torre_leste", em("torre_leste")),
        ("m_jardim", "Jardim Suspenso", "jardim_alto", em("jardim_alto", 0.15, 0.5)),
        ("m_menagem", "Alto da Menagem", "terraco_menagem", em("terraco_menagem", 0.5, 0.15)),
    ]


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


def avaliar_mirantes(L, H, aneis):
    cx = oclusores(L)
    mk = marcos(L, aneis)
    r = []
    for mid, nome, setor, p in mirantes_def(L):
        vs = viewshed(H, p, cx)
        vistos = [m["id"] for m in mk if math.dist(p, (m["x"], m["y"], m["z"])) > 20 and
                  visada(H, p, (m["x"], m["y"], m["z"]), cx)]
        area = vs["perto"] + vs["medio"] + vs["longe"]
        prof = sum(1 for k in ("perto", "medio", "longe") if vs[k] > 0.08 * area)
        # Q_vista = 0,35 área (log) + 0,35 marcos + 0,15 planos de profundidade + 0,15 céu aberto
        q = (0.35 * min(1.0, math.log10(1 + area) / 6.3) + 0.35 * len(vistos) / len(mk)
             + 0.15 * prof / 3 + 0.15 * min(1.0, vs["horizonte"] / 0.5))
        r.append({"id": mid, "nome": nome, "setor": setor, "x": round(p[0], 2), "y": round(p[1], 2),
                  "z": round(p[2], 2), "area_vista_m2": round(area), "planos": prof,
                  "horizonte": round(vs["horizonte"], 2), "marcos": vistos, "Q": round(q, 3),
                  "perto_m2": round(vs["perto"]), "medio_m2": round(vs["medio"]), "longe_m2": round(vs["longe"])})
    return r


# ======================================================================== SAÍDAS
def para_json(L, aneis, mir, atalhos_q, H):
    sal = []
    for nome in L.ordem:
        s = L.salas[nome]
        d = {"nome": s.nome, "modelo": s.modelo, "x": round(s.x, 3), "z": round(s.z, 3), "w": s.w, "d": s.d,
             "piso": round(s.piso, 3), "aberto": s.aberto, "muros": s.muros, "parapeito": s.parapeito,
             "beirada": s.beirada, "vaos": s.vaos, "cinturao": s.cint, "tipo": s.tipo, "sub": s.sub,
             "terraco": s.terraco, "sem_saia": s.sem_saia, "ritmo": s.ritmo, "combate": s.combate}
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
    # portões de atalho: no vão do setor `setor` que dá para quem NÃO abre
    atal = []
    qpor = {a["id"]: a for a in atalhos_q}
    for a in L.atalhos:
        setor = L.salas[a["setor"]]
        # o vão que leva ao lado "fechado"
        fechado = a["b"] if a["abre_de"] in (a["a"], a["setor"]) and a["abre_de"] != a["b"] else a["a"]
        if a["abre_de"] == a["setor"]:
            fechado = a["a"]
        porta = None
        for p in L.portas:
            if {p["a"], p["b"]} == {a["setor"], fechado}:
                porta = p
        if porta is None:
            continue
        A = L.salas[porta["a"]]
        x, z = A.ponto_lado(porta["la"], porta["pa"])
        lado_no_setor = porta["lb"] if porta["b"] == a["setor"] else porta["la"]
        atal.append({"id": a["id"], "setor": a["setor"], "fechado": fechado, "abre_de": a["abre_de"],
                     "x": round(x, 3), "z": round(z, 3), "y": round(porta["y"], 3), "larg": porta["larg"],
                     "lado": lado_no_setor, "estado_inicial": "fechado",
                     "Q": qpor.get(a["id"], {}).get("Q", 0.0)})
    ini = L.salas["ponte"]
    doc = {
        "versao": 1,
        "inicio": [ini.x, ini.piso, round(ini.z1() - 4.0, 2)],
        "setores": sal,
        "atalhos": atal,
        "mirantes": mir,
        "muralhas": aneis,
        "marcos": marcos(L, aneis),
        "terreno": {"visual": "terreno_2m.bin", "n": TER_N, "x0": TER_X0, "z0": TER_Z0, "passo": TER_PASSO,
                    "colisao": "terreno_1m.bin", "cx0": COL_X0, "cz0": COL_Z0, "cnx": COL_NX, "cnz": COL_NZ,
                    "campo": list(CAMPO)},
        "garganta": GARGANTA,
    }
    return doc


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


# ======================================================================== principal
IDS_41 = ["ponte", "barbaca", "patio_entrada", "vila", "becos", "estabulos", "cocheira", "c_mercado", "mercado",
          "horta", "c_capela", "capela", "portao_interno", "patio_armas", "cozinha", "armaria", "salao",
          "c_enfermaria", "enfermaria", "c_biblioteca", "biblioteca", "escada_masmorra", "celas", "tortura",
          "c_criptas", "criptas", "c_pomar_sobe", "pomar", "c_pomar", "escada_adarve", "adarve_leste", "c_atalho",
          "adarve_norte", "torre_base", "escada_t1", "patamar", "escada_t2", "c_jardim", "jardim_alto",
          "antecamara", "trono"]


def principal(iters=1400):
    t0 = time.time()
    os.makedirs(SAIDA, exist_ok=True)
    os.makedirs(DOCS, exist_ok=True)
    rng_np = np.random.default_rng(SEMENTE)
    print("1. planta inicial (tartaruga)")
    P0 = {k: v[0] for k, v in FOLGAS.items()}
    L0 = planta(P0)
    if L0.erros:
        print("   ERROS:", L0.erros)
    faltam = [n for n in IDS_41 if n not in L0.salas]
    print("   %d setores (%d dos 41 ids; faltam %s), %d portas, %d atalhos"
          % (len(L0.salas), 41 - len(faltam), faltam, len(L0.portas), len(L0.atalhos)))
    print("2. topografia natural")
    Hn, X, Z = topografia(L0, rng_np)
    print("3. recozimento simulado (%d iterações)" % iters)
    c0, C0, _ = custo(L0, Hn, True)
    P, cbest, hist, taxa = recozer(Hn, iters=iters)
    L = planta(P)
    c1, C1, sob = custo(L, Hn, True)
    print("   custo %.2f -> %.2f  (aceite %.0f%%)" % (c0, c1, taxa * 100))
    print("   termos:", {k: round(v, 2) for k, v in C1.items()})
    if sob:
        print("   SOBREPOSIÇÕES:", sob)
    print("4. terraços")
    H = terracos(L, Hn, X, Z)
    print("5. muralhas (Fourier)")
    aneis = muralhas(L, H, random.Random(SEMENTE))
    for a in aneis:
        print("   anel %d: R=%.1f, %d vértices, %d trechos, %d torres, folga dentro %.1f fora %.1f"
              % (a["anel"], a["R"], len(a["poligono"]), len(a["trechos"]), len(a["torres"]),
                 a["folga_dentro"], a["folga_fora"]))
    cruzam = [(i + 1, j + 1) for i in range(3) for j in range(i + 1, 3)
              if poligonos_se_cruzam(aneis[i]["poligono"], aneis[j]["poligono"])]
    print("   anéis que se cruzam:", cruzam or "nenhum")
    contencao = {}
    for a in aneis:
        fora = [s.nome for s in L.salas.values() if s.cint >= a["anel"] and s.cint not in (9,) and not s.sub
                and not (a["anel"] == 1 and s.tipo in ("adarve", "helice") or s.nome.startswith("torre_") and s.cint == 1)
                and not (s.tipo == "mirante" and s.cint == a["anel"])
                and not ponto_no_poligono((s.x, s.z), a["poligono"])]
        contencao[a["anel"]] = fora
    print("   setores que deviam estar dentro e não estão:", contencao)
    print("6. grafo")
    viz = grafo_salas(L)
    viz0 = grafo_salas(L, incluir_atalhos=False)
    cam = bfs(viz, "ponte")
    art = articulacoes(viz)
    art0 = articulacoes(viz0)
    E = sum(len(v) for v in viz.values()) // 2
    E0 = sum(len(v) for v in viz0.values()) // 2
    V = len(viz)
    V0 = len([n for n in viz0 if viz0[n]])
    arv, laco = mst(L, None)
    print("   V=%d E=%d, ciclos independentes %d (sem atalhos: %d)" % (V, E, E - V + 1, E0 - V0 + 1))
    print("   BFS: profundidade máx %d (%s)" % (max(cam.values()), max(cam, key=cam.get)))
    print("   articulações (com atalhos):", art)
    print("   articulações (primeira visita):", art0)
    print("7. tempo e atalhos")
    t, trechos, dist = tempo_rota(L)
    tempos = {b: round(tt / 60, 2) for b, tt in trechos}
    print("   rota pretendida: %.0f m, %.1f min de deslocamento" % (dist, t / 60))
    print("   marcos (só deslocamento, min):", {k: tempos.get(k) for k in MARCOS_TEMPO})
    print("   desvios (exploração): %.1f min" % (tempo_desvios(L) / 60))
    adj, pos = grafo(L, abertos=set())
    tmin, cam_min, exp = astar(adj, pos, "@ponte", "@trono")
    print("   rota mínima ponte->trono: %.1f min (A* expandiu %d nós)" % (tmin / 60, exp))
    visitados = set(ROTA) | {b for a, b in DESVIOS}
    luta = sum(LUTA.get(s.combate, 0) for s in L.salas.values() if s.nome in visitados)
    t_desv = tempo_desvios(L)
    explora = t_desv + sum(EXPLORA["mirante"] for s in L.salas.values() if s.tipo == "mirante" and s.nome in visitados)
    portas_rota = len(ROTA) - 1
    trans = portas_rota * 2.0 + sum(10 for n in set(ROTA) if L.salas[n].tipo in ("helice", "escada"))
    qa = q_atalhos(L)
    for q in qa:
        print("   atalho %-18s %s -> %s: %.0f s -> %.0f s  Q=%.2f" % (q["id"], q["de"], q["para"], q["t_antes"],
                                                                    q["t_depois"], q["Q"]))
    print("8. mirantes")
    mir = avaliar_mirantes(L, H, aneis)
    for m in mir:
        print("   %-26s Q=%.2f  área %8.0f m²  planos %d  céu %.2f  marcos %s"
              % (m["nome"], m["Q"], m["area_vista_m2"], m["planos"], m["horizonte"], ",".join(m["marcos"])))
    # hierarquia de volumes L[n] = L0 q^n
    alturas = {"menagem": 14.0 + L.salas["terraco_menagem"].piso - float(amostrar(H, [L.salas["torre_base"].x],
                                                                                    [L.salas["torre_base"].z])[0])}
    print("9. saídas")
    doc = para_json(L, aneis, mir, qa, H)
    json.dump(doc, open(os.path.join(SAIDA, "cidadela.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    H.astype(np.float32).tofile(os.path.join(SAIDA, "terreno_2m.bin"))
    cx_ = COL_X0 + np.arange(COL_NX); cz_ = COL_Z0 + np.arange(COL_NZ)
    CX, CZ = np.meshgrid(cx_, cz_)
    H1 = amostrar(H, CX.ravel(), CZ.ravel()).reshape(CZ.shape).astype(np.float32)
    H1.tofile(os.path.join(SAIDA, "terreno_1m.bin"))
    svg_planta(L, aneis, mir, os.path.join(DOCS, "planta.svg"), "Cinza e Aço — planta da cidadela (cotas em m)")
    svg_corte(L, H, os.path.join(DOCS, "corte.svg"))
    svg_grafo(L, art0, laco, os.path.join(DOCS, "grafo.svg"))
    ys = [y for s in L.salas.values() for y in s.faixa()]
    ext = {"x": [min(s.x0() for s in L.salas.values()), max(s.x1() for s in L.salas.values())],
           "z": [min(s.z0() for s in L.salas.values()), max(s.z1() for s in L.salas.values())],
           "y": [min(ys), max(ys)]}
    rel = {
        "semente": SEMENTE, "folgas": P, "custo_inicial": c0, "custo_final": c1, "termos_iniciais": C0,
        "termos_finais": C1, "recozimento": hist, "taxa_aceite": taxa,
        "setores": len(L.salas), "portas": len(L.portas), "ids_41_presentes": 41 - len(faltam),
        "extensao": ext, "desnivel_exploravel": max(ys) - min(ys),
        "aneis": [{k: a[k] for k in ("anel", "R", "a", "phi", "harmonicas", "folga_dentro", "folga_fora")} |
                  {"vertices": len(a["poligono"]), "trechos": len(a["trechos"]), "torres": len(a["torres"]),
                   "perimetro": round(sum(math.dist(a["poligono"][i], a["poligono"][(i + 1) % len(a["poligono"])])
                                          for i in range(len(a["poligono"]))), 1)} for a in aneis],
        "aneis_cruzados": cruzam, "contencao": contencao,
        "grafo": {"V": V, "E": E, "ciclos": E - V + 1, "ciclos_sem_atalhos": E0 - V0 + 1, "bfs_prof": max(cam.values()),
                  "articulacoes": art, "articulacoes_primeira_visita": art0, "mst": arv, "lacos": laco},
        "rota": ROTA, "rota_m": dist, "rota_deslocamento_min": t / 60, "rota_marcos_min": tempos,
        "rota_minima_min": tmin / 60, "luta_orcada_min": luta / 60, "exploracao_orcada_min": explora / 60,
        "transicoes_min": trans / 60,
        "total_estimado_min": (t + luta + explora + trans) / 60,
        "atalhos": qa, "mirantes": mir, "alturas": alturas,
        "tempo_geracao_s": time.time() - t0,
    }
    json.dump(rel, open(os.path.join(AQUI, "relatorio.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1,
              default=float)
    print("   total estimado: deslocamento %.1f + luta %.1f + exploração %.1f + transições %.1f = %.1f min"
          % (t / 60, luta / 60, explora / 60, trans / 60, rel["total_estimado_min"]))
    print("   extensão x %s z %s, desnível explorável %.0f m; %.1f s" % (ext["x"], ext["z"], rel["desnivel_exploravel"],
                                                                         time.time() - t0))
    return L, H, aneis, mir, rel


if __name__ == "__main__":
    principal(int(sys.argv[1]) if len(sys.argv) > 1 else 1400)
