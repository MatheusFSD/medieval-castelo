"""CINZA E AÇO — a PLANTA da cidadela (versão 2: platôs horizontais).

Cada setor é um retângulo em coordenadas ABSOLUTAS (x leste, z sul, metros), com uma CLASSE:

  ROOM, COURTYARD, STREET, DISTRICT, LOOKOUT, TOWER, WALL_WALK, UNDERGROUND   piso HORIZONTAL
  STAIR, RAMP, BRIDGE                                                          podem ter desnível

Só as classes de circulação podem ter rampa: `escada()` e `rampa()` são as únicas funções que fazem
piso inclinado, e calculam a inclinação pelos dois setores que ligam (o de baixo e o de cima). Um
setor principal nunca vira rampa para resolver uma ligação: entre dois níveis entra um setor de
circulação. `porta()` acha sozinha o lado em comum de dois setores que se tocam e confere que o
piso dos dois bate na porta.

NÍVEIS (cota do piso):
  N1   0  entrada fortificada, estábulos, cocheira
  N2  12  vila, becos, mercado, horta
  N3  30  portão interno, pátio de armas, armaria, capela, cozinha, grande salão
  N4  46  enfermaria, biblioteca (o pomar fica num terraço a 38, entre N3 e N4)
  N5  64  menagem: pé da torre 64, patamar 78, antecâmara e trono 92, alto da menagem 118
  subterrâneo: celas e tortura 16, criptas 8
"""

LADOS = ("norte", "sul", "oeste", "leste")
OPOSTO = {"norte": "sul", "sul": "norte", "oeste": "leste", "leste": "oeste"}
CIRCULACAO = ("STAIR", "RAMP", "BRIDGE")
MARGEM_VAO = 1.2
INCLINACAO_MAX = 0.56        # escada: 2e + p = 0,63 com e = 0,165 e p = 0,30 dá 0,55
TIPO_DA_CLASSE = {"ROOM": "sala", "COURTYARD": "sala", "STREET": "rua", "DISTRICT": "rua", "LOOKOUT": "mirante",
                  "TOWER": "torre", "WALL_WALK": "adarve", "UNDERGROUND": "sala", "STAIR": "escada",
                  "RAMP": "escada", "BRIDGE": "ponte"}

N1, N2, N3, N4, N5 = 0.0, 12.0, 30.0, 46.0, 64.0
POMAR = 38.0
SUB1, SUB2 = 16.0, 8.0


class Sala:
    def __init__(s, nome, x0, z0, w, d, piso, classe, **kw):
        s.nome = nome
        s.x, s.z, s.w, s.d = x0 + w / 2.0, z0 + d / 2.0, float(w), float(d)
        s.piso = float(piso)
        s.classe = classe
        s.rampa = None             # {"eixo": "x"|"z", "para": y}
        s.helice = None            # {"y0", "y1"}
        s.aberto = kw.get("aberto", classe in ("COURTYARD", "STREET", "DISTRICT", "LOOKOUT", "WALL_WALK", "BRIDGE"))
        s.muros = list(kw.get("muros", []))
        s.parapeito = list(kw.get("parapeito", []))
        s.beirada = list(kw.get("beirada", []))
        s.sub = kw.get("sub", classe == "UNDERGROUND")
        s.tipo = kw.get("tipo", TIPO_DA_CLASSE[classe])
        s.nivel = kw.get("nivel", "")
        s.cint = kw.get("cint", 1)
        s.sem_saia = kw.get("sem_saia", False)
        s.modelo = kw.get("modelo", nome)
        s.estilo = kw.get("estilo", None)
        s.rotulo = kw.get("rotulo", None)
        s.nota = kw.get("nota", "")
        s.ritmo = kw.get("ritmo", "")
        s.combate = kw.get("combate", "")
        s.piso_tipo = kw.get("piso_tipo", "")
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


def lado_comum(A, B, eps=0.05):
    """O lado de A que encosta em B, e o intervalo em comum (coordenada absoluta ao longo do lado)."""
    if abs(A.x1() - B.x0()) < eps: la = "leste"
    elif abs(A.x0() - B.x1()) < eps: la = "oeste"
    elif abs(A.z1() - B.z0()) < eps: la = "sul"
    elif abs(A.z0() - B.z1()) < eps: la = "norte"
    else:
        return None, None, None
    if la in ("leste", "oeste"):
        lo, hi = max(A.z0(), B.z0()), min(A.z1(), B.z1())
    else:
        lo, hi = max(A.x0(), B.x0()), min(A.x1(), B.x1())
    if hi - lo < 0.5:
        return None, None, None
    return la, lo, hi


class Planta:
    def __init__(s):
        s.salas = {}
        s.ordem = []
        s.portas = []
        s.atalhos = []
        s.erros = []

    def sala(s, nome, x0, z0, w, d, y, classe, **kw):
        if nome in s.salas:
            s.erros.append("%s repetido" % nome)
        a = Sala(nome, x0, z0, w, d, y, classe, **kw)
        s.salas[nome] = a
        s.ordem.append(nome)
        return a

    def escada(s, nome, x0, z0, w, d, baixo, alto, classe="STAIR", y_baixo=None, y_alto=None, **kw):
        """Setor de circulação inclinado entre `baixo` e `alto`, que encostam nas DUAS PONTAS dele."""
        c = s.sala(nome, x0, z0, w, d, 0.0, classe, **kw)
        B, A = s.salas[baixo], s.salas[alto]
        lb, _, _ = lado_comum(c, B)
        la, _, _ = lado_comum(c, A)
        if lb is None or la is None or OPOSTO[lb] != la:
            s.erros.append("%s: %s e %s não encostam em pontas opostas" % (nome, baixo, alto))
            return c
        yb = B.piso if y_baixo is None else y_baixo
        ya = A.piso if y_alto is None else y_alto
        if B.rampa or B.helice:
            yb = y_baixo
        if A.rampa or A.helice:
            ya = y_alto
        eixo = "x" if lb in ("oeste", "leste") else "z"
        # piso = cota na ponta x0/z0; para = cota na ponta x1/z1
        if lb in ("oeste", "norte"):
            c.piso, para = yb, ya
        else:
            c.piso, para = ya, yb
        c.rampa = {"eixo": eixo, "para": para}
        comp = c.w if eixo == "x" else c.d
        if abs(ya - yb) / comp > INCLINACAO_MAX + 1e-3 and classe != "BRIDGE":
            s.erros.append("%s: inclinação %.2f passa de %.2f" % (nome, abs(ya - yb) / comp, INCLINACAO_MAX))
        s.porta(nome, baixo, larg=kw.get("larg"))
        s.porta(nome, alto, larg=kw.get("larg"))
        return c

    def helice(s, nome, x0, z0, lado, baixo, alto, larg=4.0, **kw):
        c = s.sala(nome, x0, z0, lado, lado, 0.0, "STAIR", tipo="helice", **kw)
        B, A = s.salas[baixo], s.salas[alto]
        y0 = B.piso if not B.rampa else kw.get("y0")
        y1 = A.piso if not A.rampa else kw.get("y1")
        c.piso = y0
        c.helice = {"y0": y0, "y1": y1}
        s.porta(nome, baixo, larg=larg)
        s.porta(nome, alto, larg=larg)
        return c

    def porta(s, a, b, larg=None, pos=None, tipo="porta"):
        A, B = s.salas[a], s.salas[b]
        la, lo, hi = lado_comum(A, B)
        if la is None:
            s.erros.append("porta %s-%s: não se tocam" % (a, b))
            return
        lb = OPOSTO[la]
        abertos = A.aberto and B.aberto
        circ = A.classe in CIRCULACAO or B.classe in CIRCULACAO
        if larg is None:
            if circ and abertos:
                larg = hi - lo - 2 * MARGEM_VAO      # escada a céu aberto: a ponta inteira é passagem
            elif circ:
                larg = min(6.0, hi - lo - 2 * MARGEM_VAO)
            else:
                larg = 6.0
        larg = min(larg, hi - lo - 2 * MARGEM_VAO)
        c = (lo + hi) / 2 if pos is None else pos
        if c - larg / 2 < lo + MARGEM_VAO - 1e-3 or c + larg / 2 > hi - MARGEM_VAO + 1e-3:
            s.erros.append("porta %s-%s: vão de %.1f não cabe em %.1f..%.1f" % (a, b, larg, lo, hi))
        if la in ("leste", "oeste"):
            pa, pb = c - A.z, c - B.z
            pt = (A.x1() if la == "leste" else A.x0(), c)
        else:
            pa, pb = c - A.x, c - B.x
            pt = (c, A.z1() if la == "sul" else A.z0())

        def cota(S):
            if S.helice:
                return None
            return S.altura_em(*pt)
        ya, yb = cota(A), cota(B)
        if ya is None: ya = yb
        if yb is None: yb = ya
        if A.helice and B.helice:
            s.erros.append("porta %s-%s entre duas hélices" % (a, b))
        if abs(ya - yb) > 0.05:
            s.erros.append("porta %s-%s: pisos %.2f e %.2f não batem" % (a, b, ya, yb))
        y = ya
        A.vaos.append({"lado": la, "pos": round(pa, 3), "larg": round(larg, 3), "y": round(y, 3)})
        B.vaos.append({"lado": lb, "pos": round(pb, 3), "larg": round(larg, 3), "y": round(y, 3)})
        s.portas.append({"a": a, "la": la, "pa": pa, "b": b, "lb": lb, "pb": pb, "larg": larg, "y": y,
                         "tipo": tipo, "x": pt[0], "z": pt[1]})

    def atalho(s, setor, abre_de, a, b):
        s.atalhos.append({"id": setor, "abre_de": abre_de, "a": a, "b": b, "setor": setor})


ARENA = "arena"; PASSAGEM = "passagem"; EMBOSCADA = "emboscada"; ESTREITO = "estreito"


def planta():
    L = Planta()
    S = L.sala
    # ================================================================ N1 · 0 m · a entrada
    S("ponte", -6, 170, 12, 64, N1, "BRIDGE", parapeito=["leste", "oeste"], cint=-1, sem_saia=True, nivel="N0",
      ritmo="E", combate=ESTREITO, piso_tipo="lajes",
      nota="ponte de arcos sobre o desfiladeiro; o jogador nasce na ponta sul")
    S("barbaca", -12, 154, 24, 16, N1, "ROOM", nivel="N1", ritmo="C", combate=EMBOSCADA, piso_tipo="lajes")
    S("patio_entrada", -24, 122, 48, 32, N1, "COURTYARD", nivel="N1", ritmo="E", combate=ARENA, piso_tipo="lajes")
    S("estabulos", 24, 118, 32, 24, N1, "ROOM", nivel="N1", ritmo="C", combate=EMBOSCADA, piso_tipo="madeira")
    S("cocheira", 56, 122, 40, 16, N1, "COURTYARD", nivel="N1", ritmo="E", combate=PASSAGEM, piso_tipo="paralelepipedo")
    L.porta("ponte", "barbaca", larg=6.0)
    # a ponta sul da ponte é a chegada: aberta para a esplanada (nenhum setor do outro lado)
    L.salas["ponte"].vaos.append({"lado": "sul", "pos": 0.0, "larg": 10.0, "y": N1})
    L.porta("barbaca", "patio_entrada", larg=6.0)
    L.porta("patio_entrada", "estabulos", pos=130.0)
    L.porta("estabulos", "cocheira")
    # ================================================================ N2 · 12 m · vila, becos, mercado, horta
    S("mercado", -32, 52, 64, 48, N2, "COURTYARD", nivel="N2", ritmo="E", combate=ARENA, piso_tipo="paralelepipedo",
      nota="ENCRUZILHADA: a grande escadaria sobe do lado norte")
    L.escada("c_mercado", -7, 100, 14, 22, "patio_entrada", "mercado", aberto=True, parapeito=[], nivel="N1-N2",
             rotulo="Rua do Mercado", ritmo="C", piso_tipo="degraus",
             nota="a rua de degraus que sobe do pátio de entrada para a praça")
    S("vila", -106, 114, 56, 48, N2, "DISTRICT", nivel="N2", ritmo="C", combate=EMBOSCADA, piso_tipo="pedra_irregular")
    L.escada("escada_vila", -50, 132, 26, 12, "patio_entrada", "vila", aberto=True, nivel="N1-N2",
             modelo="c_mercado", estilo="rua", rotulo="Escadaria da Vila", ritmo="T", piso_tipo="degraus")
    S("mirante_desfiladeiro", -120, 126, 14, 16, N2, "LOOKOUT", parapeito=["sul", "oeste", "norte"], nivel="N2",
      modelo="vila", estilo="muralha", rotulo="Balcão do Desfiladeiro", ritmo="E", piso_tipo="lajes")
    L.porta("vila", "mirante_desfiladeiro", larg=6.0, pos=134.0)
    S("becos", -106, 90, 48, 24, N2, "STREET", nivel="N2", ritmo="C", combate=EMBOSCADA, piso_tipo="pedra_irregular")
    L.porta("vila", "becos", pos=-78.0)
    S("rua_becos", -58, 90.5, 26, 8, N2, "STREET", nivel="N2", modelo="becos", estilo="rua", rotulo="Rua dos Becos",
      ritmo="T", piso_tipo="pedra_irregular")
    L.porta("becos", "rua_becos")
    L.porta("rua_becos", "mercado")
    S("horta", 32, 60, 32, 32, N2, "COURTYARD", nivel="N2", ritmo="E", combate=ARENA, piso_tipo="terra")
    L.porta("mercado", "horta")
    L.escada("rampa_carrocas", 40, 92, 8, 26, "estabulos", "horta", classe="RAMP", aberto=True, nivel="N1-N2",
             modelo="cocheira", estilo="rua", rotulo="Rampa das Carroças", ritmo="C", piso_tipo="paralelepipedo")
    L.atalho("rampa_carrocas", "horta", "estabulos", "horta")
    # ================================================================ a GRANDE MURALHA (leste), sul
    S("adarve_leste_sul", 86, 30, 8, 80, 22.0, "WALL_WALK", parapeito=["leste", "oeste"], nivel="M22",
      modelo="adarve_leste", estilo="muralha", rotulo="Grande Muralha (sul)", ritmo="T", combate=ESTREITO,
      piso_tipo="lajes")
    L.helice("c_atalho", 84, 110, 12, "cocheira", "adarve_leste_sul", rotulo="Descida da Muralha", nivel="N1-M",
             ritmo="C", nota="torre da escada que desce da Grande Muralha")
    L.atalho("c_atalho", "c_atalho", "cocheira", "adarve_leste_sul")
    L.escada("escada_horta", 64, 72, 22, 8, "horta", "adarve_leste_sul", aberto=True, nivel="N2-M",
             modelo="adarve_leste", estilo="muralha", rotulo="Escada da Horta", ritmo="T", piso_tipo="degraus",
             nota="desce da muralha para a horta; abre de cima")
    L.atalho("escada_horta", "adarve_leste_sul", "horta", "adarve_leste_sul")
    # ================================================================ N3 · 30 m · a fortaleza
    S("patamar_escadaria", -16, 22, 32, 12, 21.0, "LOOKOUT", parapeito=["sul", "leste", "oeste"], nivel="N2-N3",
      modelo="c_mercado", estilo="muralha", rotulo="Belvedere da Escadaria", ritmo="E", piso_tipo="lajes")
    L.escada("escadaria_1", -6, 34, 12, 18, "mercado", "patamar_escadaria", aberto=True, nivel="N2-N3",
             modelo="c_mercado", estilo="muralha", rotulo="Escadaria do Mercado", ritmo="T", piso_tipo="degraus")
    S("portao_interno", -8, -12, 16, 16, N3, "ROOM", nivel="N3", cint=2, ritmo="C", combate=EMBOSCADA, piso_tipo="lajes")
    L.escada("escadaria_2", -6, 4, 12, 18, "patamar_escadaria", "portao_interno", aberto=True, nivel="N2-N3",
             modelo="c_mercado", estilo="muralha", rotulo="Escadaria do Portão", ritmo="T", piso_tipo="degraus")
    S("patio_armas", -28, -52, 56, 40, N3, "COURTYARD", nivel="N3", cint=2, ritmo="E", combate=ARENA, piso_tipo="lajes",
      nota="guardas de verdade; a menagem aparece ao norte, por cima de tudo")
    L.porta("portao_interno", "patio_armas")
    S("armaria", 28, -46, 28, 28, N3, "ROOM", nivel="N3", cint=2, ritmo="C", combate=EMBOSCADA, piso_tipo="lajes")
    L.porta("patio_armas", "armaria")
    # a POTERNA: o caminho dos fundos da armaria, por uma galeria e uma escada na encosta, até a horta
    S("poterna", 40, -18, 8, 42, N3, "ROOM", nivel="N3", cint=2, modelo="c_capela", estilo="servico",
      rotulo="Galeria da Poterna", ritmo="T", piso_tipo="lajes")
    L.porta("armaria", "poterna")
    L.escada("rampa_poterna", 40, 24, 8, 36, "horta", "poterna", aberto=True, nivel="N2-N3", modelo="c_capela",
             estilo="muralha", rotulo="Rampa da Poterna", ritmo="T", piso_tipo="degraus",
             nota="a escada da poterna desce a encosta até a horta; a grade abre do lado da armaria")
    L.atalho("rampa_poterna", "poterna", "poterna", "horta")
    S("c_capela", -26, -12, 8, 8, N3, "STREET", nivel="N3", cint=2, rotulo="Adro", ritmo="T", piso_tipo="lajes")
    S("capela", -44, -4, 28, 32, N3, "ROOM", nivel="N3", cint=2, ritmo="E", combate=ARENA, piso_tipo="cantaria")
    L.porta("patio_armas", "c_capela")
    L.porta("c_capela", "capela")
    S("terraco_capela", -44, 28, 28, 14, N3, "LOOKOUT", parapeito=["sul", "oeste"], nivel="N3",
      modelo="c_capela", estilo="muralha", cint=2, rotulo="Terraço da Capela", ritmo="E", piso_tipo="lajes")
    L.porta("capela", "terraco_capela")
    S("patamar_penitentes", -42, 62, 8, 8, 21.0, "STAIR", nivel="N2-N3", aberto=True, parapeito=["oeste"],
      modelo="c_capela", estilo="muralha", rotulo="Patamar dos Penitentes", ritmo="T", piso_tipo="lajes")
    L.escada("escada_penitentes", -42, 42, 8, 20, "patamar_penitentes", "terraco_capela", aberto=True, nivel="N2-N3",
             modelo="c_capela", estilo="muralha", rotulo="Escada dos Penitentes", ritmo="T", piso_tipo="degraus")
    L.escada("escada_penitentes_baixa", -42, 70, 8, 20.5, "rua_becos", "patamar_penitentes", aberto=True,
             nivel="N2-N3", modelo="c_capela", estilo="muralha", rotulo="Escada dos Penitentes", ritmo="T",
             piso_tipo="degraus")
    L.atalho("escada_penitentes", "terraco_capela", "terraco_capela", "patamar_penitentes")
    S("cozinha", -60, -52, 32, 28, N3, "ROOM", nivel="N3", cint=2, ritmo="C", combate=EMBOSCADA, piso_tipo="madeira")
    S("sacristia", -40, -24, 8, 20, N3, "ROOM", nivel="N3", cint=2, modelo="c_capela", estilo="servico",
      rotulo="Passagem da Sacristia", ritmo="T", nota="fecha o laço capela - cozinha - salão", piso_tipo="lajes")
    L.porta("cozinha", "sacristia")
    L.porta("sacristia", "capela")
    S("salao", -40, -92, 48, 40, N3, "ROOM", nivel="N3", cint=2, ritmo="E", combate=ARENA, piso_tipo="cantaria")
    L.porta("patio_armas", "salao", pos=0.0)
    L.porta("cozinha", "salao")
    # ================================================================ N4 · 46 m · o palácio
    S("enfermaria", -44, -156, 36, 32, N4, "ROOM", nivel="N4", cint=3, ritmo="C", combate=EMBOSCADA, piso_tipo="lajes")
    L.escada("c_enfermaria", -34, -124, 8, 32, "salao", "enfermaria", nivel="N3-N4", cint=3,
             rotulo="Corredor dos Gritos", ritmo="T", piso_tipo="degraus")
    S("biblioteca", -8, -156, 32, 32, N4, "ROOM", nivel="N4", cint=3, ritmo="C", combate=EMBOSCADA, piso_tipo="madeira")
    L.escada("c_biblioteca", -2, -124, 8, 32, "salao", "biblioteca", nivel="N3-N4", cint=3,
             rotulo="Passagem dos Livros", ritmo="T", piso_tipo="degraus")
    S("pomar", 40, -146, 40, 32, POMAR, "COURTYARD", nivel="N3-N4", cint=3, ritmo="E", combate=ARENA, piso_tipo="terra")
    L.escada("c_pomar", 24, -139, 16, 8, "pomar", "biblioteca", nivel="N3-N4", cint=3, rotulo="Porta dos Fundos",
             ritmo="T", piso_tipo="degraus", nota="galeria que desce do pomar; a grade da biblioteca abre do lado do pomar")
    L.atalho("c_pomar", "pomar", "biblioteca", "pomar")
    # ================================================================ subterrâneo
    S("celas", 12, -98, 40, 24, SUB1, "UNDERGROUND", nivel="SUB", cint=0, ritmo="C", combate=ESTREITO, piso_tipo="lajes_velhas")
    L.escada("escada_masmorra", 38, -74, 8, 28, "celas", "armaria", nivel="SUB", cint=0, sub=True,
             rotulo="Descida da Masmorra", ritmo="T", piso_tipo="degraus")
    S("tortura", 52, -102, 32, 32, SUB1, "UNDERGROUND", nivel="SUB", cint=0, ritmo="E", combate=ARENA, piso_tipo="lajes_velhas")
    L.porta("celas", "tortura")
    S("criptas", -40, -88, 36, 32, SUB2, "UNDERGROUND", nivel="SUB", cint=0, ritmo="C", combate=EMBOSCADA, piso_tipo="lajes_velhas")
    L.escada("c_criptas", -4, -84, 16, 8, "criptas", "celas", nivel="SUB", cint=0, sub=True,
             rotulo="Degraus das Criptas", ritmo="T", piso_tipo="degraus")
    L.helice("ossario", -52, -64, 12, "criptas", "cozinha", modelo="c_criptas", estilo="cripta", rotulo="Poço do Ossário",
             cint=0, sub=True, nivel="SUB-N3", ritmo="T", nota="poço de içar do celeiro; o alçapão da cozinha abre de baixo")
    L.atalho("ossario", "criptas", "criptas", "cozinha")
    L.helice("c_pomar_sobe", 60, -114, 12, "tortura", "pomar", rotulo="Saída dos Condenados", cint=0, sub=True,
             nivel="SUB-N4", ritmo="T", nota="o poço em caracol que sobe da sala de tortura para o pomar")
    # ================================================================ a GRANDE MURALHA, centro e norte
    S("adarve_leste_centro", 86, -44, 8, 62, 40.0, "WALL_WALK", parapeito=["leste", "oeste"], nivel="M40",
      modelo="adarve_leste", estilo="muralha", rotulo="Grande Muralha", ritmo="T", combate=ESTREITO, piso_tipo="lajes")
    L.helice("torre_sudeste", 84, 18, 12, "adarve_leste_sul", "adarve_leste_centro", modelo="adarve_leste",
             rotulo="Torre do Meio", nivel="M22-M40", ritmo="E")
    L.escada("passadico_armaria", 56, -36, 30, 8, "armaria", "adarve_leste_centro", classe="BRIDGE", aberto=True,
             parapeito=["norte", "sul"], nivel="N3-M", modelo="adarve_leste", estilo="muralha",
             rotulo="Passadiço da Armaria", ritmo="T", piso_tipo="lajes",
             nota="ponte de pedra da Grande Muralha à armaria; a grade abre do lado da muralha")
    L.atalho("passadico_armaria", "adarve_leste_centro", "armaria", "adarve_leste_centro")
    S("torre_leste", 84, -56, 12, 12, 40.0, "LOOKOUT", parapeito=["leste", "norte"], nivel="M40",
      modelo="adarve_leste", estilo="muralha", rotulo="Torre da Muralha", ritmo="E", piso_tipo="lajes")
    L.porta("adarve_leste_centro", "torre_leste")
    S("adarve_leste", 86, -172, 8, 116, 40.0, "WALL_WALK", parapeito=["leste", "oeste"], nivel="M40",
      ritmo="T", combate=ESTREITO, piso_tipo="lajes")
    L.porta("torre_leste", "adarve_leste")
    L.escada("escada_adarve", 80, -123, 6, 8, "pomar", "adarve_leste", classe="RAMP", aberto=True, nivel="N3-M",
             estilo="muralha", ritmo="T", piso_tipo="degraus")
    S("adarve_norte", 40, -182, 44, 8, N5, "WALL_WALK", parapeito=["norte", "sul"], nivel="N5", ritmo="T",
      combate=ESTREITO, piso_tipo="lajes")
    L.helice("torre_nordeste", 84, -184, 12, "adarve_leste", "adarve_norte", modelo="adarve_norte",
             rotulo="Torre Nordeste", nivel="M40-N5", ritmo="E")
    # ================================================================ N5 · a menagem
    alto = dict(cint=3, nivel="N5")
    S("torre_base", 24, -186, 16, 16, N5, "ROOM", ritmo="C", piso_tipo="lajes", **alto)
    L.porta("adarve_norte", "torre_base")
    S("patamar", 20, -230, 24, 16, 78.0, "ROOM", ritmo="C", combate=EMBOSCADA, piso_tipo="lajes", **alto)
    L.escada("escada_t1", 26, -214, 12, 28, "torre_base", "patamar", rotulo="Torre — primeiro lance", ritmo="T",
             piso_tipo="degraus", **alto)
    S("antecamara", -48, -238, 40, 32, 92.0, "ROOM", ritmo="C", combate=ARENA, piso_tipo="cantaria", **alto)
    L.escada("escada_t2", -8, -228, 28, 12, "patamar", "antecamara", rotulo="Torre — segundo lance", ritmo="T",
             piso_tipo="degraus", **alto)
    S("trono", -104, -230, 56, 48, 92.0, "ROOM", ritmo="E", combate="chefe", piso_tipo="cantaria", **alto)
    L.porta("antecamara", "trono", larg=8.0)
    S("c_jardim", 44, -226, 16, 8, 78.0, "STREET", rotulo="Passagem do Jardim", ritmo="T", piso_tipo="lajes", **alto)
    L.porta("patamar", "c_jardim")
    S("jardim_alto", 60, -242, 40, 40, 78.0, "COURTYARD", parapeito=["norte", "leste", "sul"], ritmo="E",
      combate=ARENA, piso_tipo="terra", **alto)
    L.porta("c_jardim", "jardim_alto")
    S("terraco_menagem", 8, -270, 40, 28, 118.0, "LOOKOUT", parapeito=["norte", "sul", "oeste", "leste"],
      modelo="jardim_alto", estilo="muralha", rotulo="Alto da Menagem", ritmo="E", piso_tipo="lajes", **alto)
    L.helice("escada_menagem", 26, -242, 12, "patamar", "terraco_menagem", modelo="escada_t2", estilo="torre",
             rotulo="Escada da Menagem", ritmo="T", **alto)
    return L
