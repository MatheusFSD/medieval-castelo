# MONTADOR DA ARQUITETURA — roda DENTRO do Blender (pelo MCP ou em lote).
#
#   exec(open(r"...\tools\arquitetura\castelo.py", encoding="utf-8").read(), {"__file__": r"...\castelo.py"})
#
# Lê tools/arquitetura/programa.json (que tools/arquitetura/exportar_programa.gd tira do jogo) e
# aplica o kit (kit.py) a cada compartimento: portais em arco em todos os vãos, abóbadas e colunas
# nas salas fechadas, telhados e terraços ameados por cima, contrafortes, cachorradas, cordões,
# janelas e ameias nas faces que dão para fora, degraus nas rampas, torres de flanco.
#
# Saída:
#   assets/arquitetura/setores/<setor>.glb   uma malha por (grupo, material) do setor
#   assets/arquitetura/colisoes.json         caixas e cilindros de colisão (colunas, contrafortes,
#                                            tetos e enchimentos de arco: o que a câmera não pode
#                                            atravessar e o blockout não tem)
#   tools/arquitetura/castelo_arquitetura.blend   tudo montado, em coleções por setor
#
# GRUPOS (o jogo usa para cortar por distância, ver scripts/arquitetura/arquitetura_castelo.gd):
#   casca     volume que dá a silhueta: telhados, empenas, contrafortes, torres, enchimento de arco
#   detalhe   leitura de perto: cachorrada, cordões, ameias, ombreiras, molduras de janela
#   interior  só existe de dentro da sala: abóbadas, nervuras, colunas, bancos, degraus cobertos
import json, math, os, time

try:
    _AQUI = os.path.dirname(os.path.abspath(__file__))
except NameError:
    _AQUI = r"C:\Users\Matheus\medieval\tools\arquitetura"
PROJETO = os.path.abspath(os.path.join(_AQUI, "..", ".."))
if "Malha" not in globals():
    exec(open(os.path.join(_AQUI, "kit.py"), encoding="utf-8").read(), globals())

# ------------------------------------------------------------------ constantes de projeto
VAO_FOLGA = 0.1            # MARGEM_VAO do blockout: a parede para 10 cm antes do vão
PE_LIVRE_PORTA = 2.7       # nenhuma porta abaixo disto (o jogador tem 1,8 m e a câmera passa por cima)
NASCENCA_PORTA = {"fortificado": 3.9, "ogival": 3.3, "romanico": 3.0, "segmental": 2.9}
VAO_TRAMO = {"masmorra": 4.6, "corredor": 5.0, "servico": 6.0, "salao": 6.4, "capela": 7.0,
             "torre": 5.0, "portaria": 6.0}
# SALAS DE NAVE: em vez da floresta de colunas (grade uniforme), uma nave central larga e duas
# naves laterais (colaterais) — duas filas de pilares ao longo do eixo maior. É o que dá escala
# de igreja-salão ao trono e à capela. Fração da largura que é nave central e o passo dos pilares.
NAVE = {"trono": 0.48, "capela": 0.5, "antecamara": 0.46, "salao": 0.42}
NAVE_EIXO = {"salao": "z"}     # o salão se atravessa do pátio de armas (sul) para o fundo
NAVE_PASSO = {"trono": 7.0, "capela": 6.0, "antecamara": 6.4, "salao": 6.4}
CONTRAFORTE_PASSO = 7.5
JANELA_PASSO = {"lanceta": 5.5, "seteira": 4.0, "gradeada": 5.0}
INCLINACAO_TELHADO = {"capela": 52.0, "salao": 48.0, "servico": 33.0}
INCLINACAO_PADRAO = 40.0
# Rosácea: setor -> (lado, deslocamento ao longo do lado, altura do centro acima do piso, raio)
ROSACEAS = {"capela": ("leste", 0.0, 10.2, 2.3)}

D = json.load(open(os.path.join(_AQUI, "programa.json"), encoding="utf-8"))
SET = {s["nome"]: s for s in D["setores"]}
OBST = D["obstaculos"]
E = D["espessura"]


# ------------------------------------------------------------------ consultas da planta
def piso_de(s, x, z):
    if not s["eixo"]:
        return s["a"]
    if s["eixo"] == "x":
        t = (x - s["x0"]) / (s["x1"] - s["x0"])
    else:
        t = (z - s["z0"]) / (s["z1"] - s["z0"])
    return lerp(s["a"], s["b"], min(max(t, 0.0), 1.0))


def contem(s, x, z, m=0.0):
    return s["x0"] - m <= x <= s["x1"] + m and s["z0"] - m <= z <= s["z1"] + m


def setor_em(x, z, y):
    melhor = None
    for s in D["setores"]:
        if not contem(s, x, z):
            continue
        h = piso_de(s, x, z)
        if h > y + 0.5:
            continue
        if melhor is None or h > piso_de(melhor, x, z):
            melhor = s
    return melhor


def chao(x, z, y):
    s = setor_em(x, z, y)
    return piso_de(s, x, z) if s else 0.0


def topo_sala(s):
    return max(s["a"], s["b"]) + s["pe"] + D["laje_teto"]


def classificar(x, z, y):
    """O que há diante de uma face: 'fora' (campo, vazio ou telhado), 'patio' (setor aberto) ou
    'sala' (dentro de um setor fechado, abaixo do teto dele)."""
    s = setor_em(x, z, y)
    if s is None:
        return "fora", None
    if s["aberto"]:
        return "patio", s
    if y < piso_de(s, x, z) + s["pe"]:
        return "sala", s
    return "fora", s


def obstruido(x0, x1, z0, z1, folga=0.3):
    for o in OBST:
        if o["x1"] + folga > x0 and o["x0"] - folga < x1 and o["z1"] + folga > z0 and o["z0"] - folga < z1:
            return True
    return False


def coberto_por_cima(s):
    """Outra sala passa por cima desta? (então o telhado não pode ser de duas águas)"""
    topo = max(s["a"], s["b"])
    for o in D["setores"]:
        if o is s:
            continue
        sx = min(s["x1"], o["x1"]) - max(s["x0"], o["x0"])
        sz = min(s["z1"], o["z1"]) - max(s["z0"], o["z0"])
        if sx > 0.5 and sz > 0.5 and min(o["a"], o["b"]) > topo + 1.0:
            return True
    return False


def linha_do_lado(s, lado):
    return {"norte": s["z0"], "sul": s["z1"], "oeste": s["x0"], "leste": s["x1"]}[lado]


# ------------------------------------------------------------------ acumuladores
# para onde vão os GLB e a colisão: o castelo antigo em assets/arquitetura; a cidadela passa
# PASTA_SAIDA = assets/cidadela/arquitetura (ver tools/cidadela/massas.py)
PASTA_SAIDA = globals().get("PASTA_SAIDA") or os.path.join(PROJETO, "assets", "arquitetura")
MALHAS = {}
COLISOES = []
LADO_ATUAL = [""]


def malha(setor, grupo, mat):
    k = (setor, grupo, mat)
    if k not in MALHAS:
        MALHAS[k] = Malha(chao)
    return MALHAS[k]


def guarnicao(s):
    """Pedra dos acabamentos: cantaria na fase gótica, granito no resto."""
    return "cantaria" if s and s["prog"].get("fase", 0) == 1 else "granito"


def colisao(setor, pos, tam, giro=0.0, eixo="", ang=0.0, teto=False):
    """teto=True: o volume da abóbada (só segura a câmera). Vai num corpo à parte no Godot, para
    sondas de chão vindas de cima poderem ignorá-lo."""
    c = {"setor": setor, "tipo": "caixa", "pos": list(pos), "tam": list(tam), "giro": giro,
         "eixo": eixo, "ang": ang}
    if teto:
        c["teto"] = True
    COLISOES.append(c)


# ------------------------------------------------------------------ planejamento das salas
PLANO = {}


def planejar(s):
    """Decide a cobertura de uma sala fechada: retângulo interno, tramos, nascença e fecho."""
    p = s["prog"]
    teto = p.get("teto", "berco")
    x0, x1, z0, z1 = s["x0"] + E, s["x1"] - E, s["z0"] + E, s["z1"] - E
    W, Dp = x1 - x0, z1 - z0
    pe = s["pe"]
    pl = {"teto": teto, "rect": (x0, x1, z0, z1), "pe": pe}
    if teto == "berco":
        # o eixo do berço segue as portas: se elas estão nas pontas, o berço corre entre elas
        lados = {v["lado"] for v in s["vaos"]}
        if s["eixo"]:
            eixo = s["eixo"]
        elif lados <= {"leste", "oeste"}:
            eixo = "x"
        elif lados <= {"norte", "sul"}:
            eixo = "z"
        else:
            eixo = "x" if W >= Dp else "z"
        vao = Dp if eixo == "x" else W
        flecha = min(vao / 2, pe - 2.8)
        pl.update(eixo=eixo, flecha=flecha, nasc=pe - flecha,
                  perfil="redondo" if flecha >= vao / 2 - 0.05 else "segmental", vao=vao)
    elif teto in ("aresta", "nervurada"):
        tipo = "ogival" if teto == "nervurada" else "redondo"
        alto = 1.45 if tipo == "ogival" else 1.0
        minimo = 3.3 if tipo == "ogival" else 2.9
        if s["nome"] in NAVE:
            # eixo maior = eixo da nave; através dele: colateral | nave | colateral
            frac = NAVE[s["nome"]]
            # a nave corre de porta a porta (entrada → trono/altar); só sem pista, no eixo maior
            lados = {v["lado"] for v in s["vaos"]}
            if s["nome"] in NAVE_EIXO:
                ao_x = NAVE_EIXO[s["nome"]] == "x"
            elif lados and lados <= {"norte", "sul"}:
                ao_x = False
            elif lados and lados <= {"leste", "oeste"}:
                ao_x = True
            else:
                ao_x = W >= Dp
            larg, comp, ini_l, ini_c = (Dp, W, z0, x0) if ao_x else (W, Dp, x0, z0)
            lat = larg * (1 - frac) / 2
            atravessa = [ini_l, ini_l + lat, ini_l + larg - lat, ini_l + larg]
            n = _tramos(s, comp, NAVE_PASSO[s["nome"]], "x" if ao_x else "z", ini_c)
            ao_longo = [ini_c + comp * i / n for i in range(n + 1)]
            xs, zs = (ao_longo, atravessa) if ao_x else (atravessa, ao_longo)
            # igreja-salão: todas as naves fecham na mesma altura; a flecha vem do pé-direito
            flecha = max(min(pe * 0.45, pe - minimo), 0.8)
        else:
            alvo = VAO_TRAMO.get(p["tipo"], 6.0)
            nx = _tramos(s, W, alvo, "x", x0)
            nz = _tramos(s, Dp, alvo, "z", z0)
            xs = [x0 + W * i / nx for i in range(nx + 1)]
            zs = [z0 + Dp * j / nz for j in range(nz + 1)]
            flecha = min(alto * min(W / nx / 2, Dp / nz / 2), pe - minimo)
            flecha = max(flecha, 0.8)
        pl.update(xs=xs, zs=zs, perfil=tipo, flecha=flecha, nasc=pe - flecha)
    else:   # vigas
        pl.update(nasc=pe, flecha=0.0)
    PLANO[s["nome"]] = pl
    return pl


def _portas_internas(s):
    """Faixas de passagem das portas da sala: (centro ao longo do eixo do lado, meia largura)."""
    r = []
    for v in s["vaos"]:
        r.append((v["lado"], float(v["pos"]), float(v["larg"]) / 2 + 1.0))
    return r


def _tramos(s, comp, alvo, eixo, ini):
    """Quantos tramos ao longo de um eixo. Prefere o que NÃO põe coluna na frente de porta: a linha
    de colunas não pode cair no corredor que liga duas portas."""
    base = max(1, int(round(comp / alvo)))
    cands = sorted({max(1, base + d) for d in (0, 1, -1, 2)}, key=lambda n: (abs(n - comp / alvo)))
    for n in cands:
        ok = True
        for lado, pos, meia in _portas_internas(s):
            ao_longo = "x" if lado in ("norte", "sul") else "z"
            if ao_longo != eixo:
                continue
            centro = (s["x0"] + s["x1"]) / 2 if eixo == "x" else (s["z0"] + s["z1"]) / 2
            c = centro + pos
            for i in range(1, n):
                linha = ini + comp * i / n
                if abs(linha - c) < meia:
                    ok = False
        if ok:
            return n
    return cands[0]


# ------------------------------------------------------------------ salas fechadas
def construir_sala(s):
    pl = planejar(s)
    nome = s["nome"]
    tr = guarnicao(s)
    x0, x1, z0, z1 = pl["rect"]
    piso = min(s["a"], s["b"])
    rampa = bool(s["eixo"])
    mi = malha(nome, "interior", "parede")
    mtr = malha(nome, "interior", tr)
    if pl["teto"] == "berco":
        eixo = pl["eixo"]
        y_r = None
        base = s["a"]
        if rampa and s["eixo"] == eixo:
            y_r = (lambda k, s=s: (s["b"] - s["a"]) * k)
        elif rampa:
            base = max(s["a"], s["b"])
        abobada_berco(mi, x0, x1, z0, z1, eixo, base + pl["nasc"], base + pl["pe"], y_r,
                      n=14, tipo="redondo" if pl["perfil"] == "redondo" else "redondo")
        if pl["perfil"] != "redondo":
            pass
        # arcos torais a cada ~4 m: o ritmo do berço, e o que impede o corredor de virar tubo
        L0, L1 = (x0, x1) if eixo == "x" else (z0, z1)
        n = max(1, int((L1 - L0) // 4.0))
        for i in range(1, n + 1):
            L = L0 + (L1 - L0) * i / (n + 1)
            t = (L - L0) / (L1 - L0)
            dy = (s["b"] - s["a"]) * t if y_r else 0.0
            cam = []
            A0, A1 = (z0, z1) if eixo == "x" else (x0, x1)
            for k in range(13):
                sa = -1 + 2 * k / 12
                a = (A0 + A1) / 2 + sa * (A1 - A0) / 2
                y = base + dy + pl["nasc"] + pl["flecha"] * perfil_normal("redondo", abs(sa)) - 0.01
                cam.append((L, y, a) if eixo == "x" else (a, y, L))
            varrer(mtr, cam, ((-0.3, 0.0), (0.3, 0.0), (0.3, 0.2), (-0.3, 0.2)))
            # pilastras que recebem o arco
            for a in (A0, A1):
                sg = 1 if a == A0 else -1
                if _em_porta(s, *((L, a) if eixo == "x" else (a, L))):
                    continue        # a pilastra não fica plantada no meio de uma porta
                if eixo == "x":
                    caixa(mtr, (L, (base + dy + base + dy + pl["nasc"]) / 2, a + sg * 0.1), (0.62, pl["nasc"], 0.2))
                else:
                    caixa(mtr, (a + sg * 0.1, (base + dy + base + dy + pl["nasc"]) / 2, L), (0.2, pl["nasc"], 0.62))
        _colisao_teto(s, pl, base)
    elif pl["teto"] in ("aresta", "nervurada"):
        xs, zs = pl["xs"], pl["zs"]
        nx, nz = len(xs) - 1, len(zs) - 1
        yb = piso + pl["nasc"]
        yc = piso + pl["pe"]
        gotica = pl["teto"] == "nervurada"
        for i in range(nx):
            for j in range(nz):
                cx = (xs[i] + xs[i + 1]) / 2
                cz = (zs[j] + zs[j + 1]) / 2
                hx = (xs[i + 1] - xs[i]) / 2
                hz = (zs[j + 1] - zs[j]) / 2
                abobada_aresta(mi, cx, cz, hx, hz, yb, yc, pl["perfil"], n=6, k=3)
                if gotica:
                    nervuras_tramo(mtr, cx, cz, hx, hz, yb, yc, pl["perfil"],
                                   bordas=(i == 0, True, j == 0, True), n=7)
                    # fecho (a chave de abóbada) onde as nervuras se encontram
                    cilindro(mtr, (cx, 0, cz), 0.32, yc - 0.32, yc - 0.02, lados=8, tampa=True)
                else:
                    # arcos torais românicos só entre tramos
                    for (ex, sg, ok) in (("x", 1, i < nx - 1), ("z", 1, j < nz - 1)):
                        if not ok:
                            continue
                        cam = []
                        for k in range(13):
                            sa = -1 + 2 * k / 12
                            y = yb + pl["flecha"] * perfil_normal("redondo", abs(sa)) - 0.01
                            cam.append((cx + hx, y, cz + sa * hz) if ex == "x" else (cx + sa * hx, y, cz + hz))
                        varrer(mtr, cam, ((-0.32, 0.0), (0.32, 0.0), (0.32, 0.22), (-0.32, 0.22)))
        # colunas nos nós internos, responsões (meias-colunas) nos nós de parede
        estilo = "gotica" if gotica else "romanica"
        # pilar engrossa com a altura (esbeltez ~1:13); nunca menos que os 42 cm de antes
        raio = max(0.42, pl["nasc"] * 0.075)
        mc = malha(nome, "interior", tr)
        for i in range(nx + 1):
            for j in range(nz + 1):
                x = xs[i]
                z = zs[j]
                borda_x = i in (0, nx)
                borda_z = j in (0, nz)
                if borda_x and borda_z:
                    continue
                if not borda_x and not borda_z:
                    if obstruido(x - 0.6, x + 0.6, z - 0.6, z + 0.6):
                        continue
                    coluna(mc, x, z, piso, yb, raio, 8, estilo)
                    colisao(nome, (x, piso + pl["nasc"] / 2, z), (raio * 2, pl["nasc"], raio * 2))
                else:
                    # responsão encostado na parede (não na frente de porta)
                    if _em_porta(s, x, z):
                        continue
                    dx = 0.0 if not borda_x else (0.22 if i == 0 else -0.22)
                    dz = 0.0 if not borda_z else (0.22 if j == 0 else -0.22)
                    caixa(mc, (x + dx, piso + pl["nasc"] / 2, z + dz),
                          (0.44 if borda_x else 0.7, pl["nasc"], 0.44 if borda_z else 0.7))
                    caixa(mc, (x + dx * 1.3, yb - 0.1, z + dz * 1.3),
                          (0.6 if borda_x else 0.95, 0.2, 0.6 if borda_z else 0.95))
        _colisao_teto(s, pl, piso)
    else:
        # VIGAS: forro de tábua e vigas atravessando o vão menor, apoiadas em mísulas de pedra
        yc = piso + pl["pe"]
        mm = malha(nome, "interior", "madeira")
        mm.face([(x0, yc, z0), (x1, yc, z0), (x1, yc, z1), (x0, yc, z1)], (0, -1, 0))
        ao_x = (x1 - x0) <= (z1 - z0)
        L0, L1 = (z0, z1) if ao_x else (x0, x1)
        n = int((L1 - L0) // 2.4)
        for i in range(n + 1):
            L = L0 + 0.6 + (L1 - L0 - 1.2) * i / max(n, 1)
            if ao_x:
                caixa(mm, ((x0 + x1) / 2, yc - 0.22, L), (x1 - x0, 0.44, 0.32))
                for xx, sg in ((x0, 1), (x1, -1)):
                    caixa(mtr, (xx + sg * 0.2, yc - 0.62, L), (0.4, 0.36, 0.5))
            else:
                caixa(mm, (L, yc - 0.22, (z0 + z1) / 2), (0.32, 0.44, z1 - z0))
                for zz, sg in ((z0, 1), (z1, -1)):
                    caixa(mtr, (L, yc - 0.62, zz + sg * 0.2), (0.5, 0.36, 0.4))
        colisao(nome, ((x0 + x1) / 2, yc + 0.25, (z0 + z1) / 2), (x1 - x0, 0.5, z1 - z0))
    if s["eixo"]:
        _escada(s, x0, x1, z0, z1, "interior")
    _cobertura(s, pl)


def _em_porta(s, x, z):
    for v in s["vaos"]:
        meia = float(v["larg"]) / 2 + 0.8
        if v["lado"] in ("norte", "sul"):
            cx = (s["x0"] + s["x1"]) / 2 + float(v["pos"])
            if abs(x - cx) < meia and abs(z - linha_do_lado(s, v["lado"])) < 2.0:
                return True
        else:
            cz = (s["z0"] + s["z1"]) / 2 + float(v["pos"])
            if abs(z - cz) < meia and abs(x - linha_do_lado(s, v["lado"])) < 2.0:
                return True
    return False


def _colisao_teto(s, pl, base):
    """A câmera não pode subir acima da nascença: ali começa a abóbada, que de costas é invisível."""
    x0, x1, z0, z1 = pl["rect"]
    y0 = pl["nasc"]
    top = pl["pe"] + 0.6
    if s["eixo"]:
        L = (s["x1"] - s["x0"]) if s["eixo"] == "x" else (s["z1"] - s["z0"])
        ang = math.atan2(s["b"] - s["a"], L)
        ym = (s["a"] + s["b"]) / 2
        tam = ((L / math.cos(ang)) if s["eixo"] == "x" else x1 - x0, top - y0,
               (L / math.cos(ang)) if s["eixo"] == "z" else z1 - z0)
        colisao(s["nome"], ((x0 + x1) / 2, ym + (y0 + top) / 2, (z0 + z1) / 2), tam, eixo=s["eixo"], ang=ang,
                teto=True)
    else:
        colisao(s["nome"], ((x0 + x1) / 2, base + (y0 + top) / 2, (z0 + z1) / 2), (x1 - x0, top - y0, z1 - z0),
                teto=True)


def _recuo_empena(s, eixo, linha, sg):
    """Empena numa ponta encostada em outro setor (duas salas cobertas lado a lado): as duas empenas
    cairiam no mesmo plano (z-fighting). Cada uma recua 5 cm para dentro da própria sala."""
    for o in D["setores"]:
        if o is s or o["nome"] == s["nome"]:
            continue
        if eixo == "x":
            toca = abs((o["x0"] if sg > 0 else o["x1"]) - linha) < 0.1 and o["z0"] < s["z1"] and o["z1"] > s["z0"]
        else:
            toca = abs((o["z0"] if sg > 0 else o["z1"]) - linha) < 0.1 and o["x0"] < s["x1"] and o["x1"] > s["x0"]
        if toca:
            return sg * 0.05
    return 0.0


def _cobertura(s, pl):
    """O que fica POR CIMA da sala: telhado de ardósia em duas águas (com empenas de pedra), terraço
    ameado, ou terra (masmorra enterrada)."""
    nome = s["nome"]
    tel = s["prog"].get("telhado", "ameado")
    if tel == "duas_aguas" and coberto_por_cima(s):
        tel = "ameado"
    H = topo_sala(s)
    x0, x1, z0, z1 = pl["rect"]
    if tel in ("ameado", "terra"):
        mat = "terra" if tel == "terra" else "lajeado"
        m = malha(nome, "casca", mat)
        m.face([(x0, H, z0), (x1, H, z0), (x1, H, z1), (x0, H, z1)], UP)
        return
    # DUAS ÁGUAS: cumeeira no eixo maior. As águas nascem na face EXTERNA das paredes (+ beiral).
    beiral = 0.45
    X0, X1, Z0, Z1 = s["x0"] - E - beiral, s["x1"] + E + beiral, s["z0"] - E - beiral, s["z1"] + E + beiral
    ao_x = (X1 - X0) >= (Z1 - Z0)
    inc = math.radians(INCLINACAO_TELHADO.get(s["prog"]["tipo"], INCLINACAO_PADRAO))
    meio = (Z1 - Z0) / 2 if ao_x else (X1 - X0) / 2
    alto = H + meio * math.tan(inc)
    mt = malha(nome, "casca", "ardosia")
    mm = malha(nome, "casca", "madeira")
    mp = malha(nome, "casca", "parede")
    esp = 0.28
    if ao_x:
        zc = (Z0 + Z1) / 2
        for zb, sg in ((Z0, -1), (Z1, 1)):
            n = norm((0.0, math.cos(inc), sg * math.sin(inc)))
            mt.face([(X0, H, zb), (X1, H, zb), (X1, alto, zc), (X0, alto, zc)], n)
            mm.face([(X0, H - esp, zb), (X1, H - esp, zb), (X1, H, zb), (X0, H, zb)], (0, 0, sg))
            mm.face([(X0, H - esp, zb), (X1, H - esp, zb), (X1, alto - esp, zc), (X0, alto - esp, zc)], (0, -1, 0))
        # empenas: o triângulo de parede que fecha as pontas, na espessura da parede
        for xe, sg in ((s["x0"], -1), (s["x1"], 1)):
            rec = _recuo_empena(s, "x", xe, sg)
            for w in (xe - E, xe + E):
                mp.face([(w - rec, H, s["z0"] - E), (w - rec, H, s["z1"] + E), (w - rec, alto - 0.2, zc)],
                        (sg if w != xe - sg * E else -sg, 0, 0))
            mtr = malha(nome, "detalhe", guarnicao(s))
            # rufo de pedra sobre a empena
            for zb in (Z0, Z1):
                varrer(mtr, [(xe, H + 0.15, zb + (0.3 if zb == Z0 else -0.3)), (xe, alto + 0.12, zc)],
                       ((-E - 0.15, 0.0), (E + 0.15, 0.0), (E + 0.15, -0.25), (-E - 0.15, -0.25)), cima=(0, 1, 0))
        caixa(mt, ((X0 + X1) / 2, alto + 0.08, zc), (X1 - X0, 0.22, 0.42))
    else:
        xc = (X0 + X1) / 2
        for xb, sg in ((X0, -1), (X1, 1)):
            n = norm((sg * math.sin(inc), math.cos(inc), 0.0))
            mt.face([(xb, H, Z0), (xb, H, Z1), (xc, alto, Z1), (xc, alto, Z0)], n)
            mm.face([(xb, H - esp, Z0), (xb, H - esp, Z1), (xb, H, Z1), (xb, H, Z0)], (sg, 0, 0))
            mm.face([(xb, H - esp, Z0), (xb, H - esp, Z1), (xc, alto - esp, Z1), (xc, alto - esp, Z0)], (0, -1, 0))
        for ze, sg in ((s["z0"], -1), (s["z1"], 1)):
            rec = _recuo_empena(s, "z", ze, sg)
            for w in (ze - E, ze + E):
                mp.face([(s["x0"] - E, H, w - rec), (s["x1"] + E, H, w - rec), (xc, alto - 0.2, w - rec)],
                        (0, 0, sg if w != ze - sg * E else -sg))
            mtr = malha(nome, "detalhe", guarnicao(s))
            for xb in (X0, X1):
                varrer(mtr, [(xb + (0.3 if xb == X0 else -0.3), H + 0.15, ze), (xc, alto + 0.12, ze)],
                       ((-E - 0.15, 0.0), (E + 0.15, 0.0), (E + 0.15, -0.25), (-E - 0.15, -0.25)), cima=(0, 1, 0))
        caixa(mt, (xc, alto + 0.08, (Z0 + Z1) / 2), (0.42, 0.22, Z1 - Z0))
    PLANO[nome]["telhado"] = "duas_aguas"


# ------------------------------------------------------------------ escadas
def _escada(s, x0, x1, z0, z1, grupo):
    m = malha(s["nome"], grupo, "lajeado")
    # nas pontas a escada encosta no piso vizinho: sem recuo ao longo do eixo
    if s["eixo"] == "x":
        degraus(m, s["x0"], s["x1"], z0, z1, "x", s["a"], s["b"])
    else:
        degraus(m, x0, x1, s["z0"], s["z1"], "z", s["a"], s["b"])


# ------------------------------------------------------------------ paredes
def quadro_face(p, lado, sgn):
    """Referencial da face de uma caixa de parede: u ao longo dela, w para fora da face."""
    if lado in ("norte", "sul"):
        return (1.0, 0.0, 0.0), (0.0, 0.0, float(sgn))
    return (0.0, 0.0, 1.0), (float(sgn), 0.0, 0.0)


def _parede_repetida(pw, feitas):
    """Duas salas fechadas lado a lado levantam cada uma a sua parede na MESMA linha (mesmo plano,
    mesma espessura): vestir as duas põe face sobre face (z-fighting). Vale a primeira que cobre."""
    ao_x = pw["lado"] in ("norte", "sul")
    cx, cy, cz = pw["pos"]
    tx, ty, tz = pw["tam"]
    plano = cz if ao_x else cx
    esp = tz if ao_x else tx
    u0, u1 = ((cx - tx / 2, cx + tx / 2) if ao_x else (cz - tz / 2, cz + tz / 2))
    y0, y1 = cy - ty / 2, cy + ty / 2
    for (bx, bp, be, a0, a1, b0, b1) in feitas:
        if bx == ao_x and abs(bp - plano) < 0.05 and abs(be - esp) < 0.05 \
                and a0 - 0.05 <= u0 and u1 <= a1 + 0.05 and b0 - 0.05 <= y0 and y1 <= b1 + 0.05:
            return True
    feitas.append((ao_x, plano, esp, u0, u1, y0, y1))
    return False


def vestir_paredes():
    feitas = []
    # as mais altas primeiro: a parede que fica é a que cobre a outra
    for pw in sorted(D["paredes"], key=lambda p: -p["tam"][1]):
        if pw["tipo"] == "parede":
            if _parede_repetida(pw, feitas):
                continue
            _vestir_parede(pw)
        elif pw["tipo"] == "perna":
            _vestir_perna(pw)


def _vestir_perna(pw):
    """Fundação aparente: um cordão marca onde a sala de cima começa."""
    cx, cy, cz = pw["pos"]
    tx, ty, tz = pw["tam"]
    y1 = cy + ty / 2
    s = SET[pw["setor"]]
    m = malha(pw["setor"], "detalhe", guarnicao(s))
    for eixo, sg in (("x", -1), ("x", 1), ("z", -1), ("z", 1)):
        if eixo == "x":
            fz = cz + sg * tz / 2
            cat, _ = classificar(cx, fz + sg * 0.6, y1 - 1.0)
            if cat == "sala":
                continue
            prisma(m, [(0, 0), (0.16, 0.05), (0.16, 0.25), (0, 0.3)], (cx - tx / 2, y1 - 0.6, fz), (cx + tx / 2, y1 - 0.6, fz), (0, 0, sg))
        else:
            fx = cx + sg * tx / 2
            cat, _ = classificar(fx + sg * 0.6, cz, y1 - 1.0)
            if cat == "sala":
                continue
            prisma(m, [(0, 0), (0.16, 0.05), (0.16, 0.25), (0, 0.3)], (fx, y1 - 0.6, cz - tz / 2), (fx, y1 - 0.6, cz + tz / 2), (sg, 0, 0))


def toca_portaria(pw):
    """A caixa de parede encosta numa portaria? Ali o flanco é das torres: sem arcada nem contraforte."""
    cx, cy, cz = pw["pos"]
    tx, ty, tz = pw["tam"]
    for o in D["setores"]:
        if o["prog"]["tipo"] != "portaria":
            continue
        if cx + tx / 2 > o["x0"] - 1.1 and cx - tx / 2 < o["x1"] + 1.1 and cz + tz / 2 > o["z0"] - 1.1 and cz - tz / 2 < o["z1"] + 1.1:
            return True
    return False


def _vestir_parede(pw):
    s = SET[pw["setor"]]
    portaria_perto = toca_portaria(pw)
    nome = s["nome"]
    lado = pw["lado"]
    cx, cy, cz = pw["pos"]
    tx, ty, tz = pw["tam"]
    y0, y1 = cy - ty / 2, cy + ty / 2
    ao_x = lado in ("norte", "sul")
    comp = tx if ao_x else tz
    esp = tz if ao_x else tx
    linha = linha_do_lado(s, lado)
    topo_lado = s["lados"][lado][1]
    eh_topo = abs(y1 - topo_lado) < 0.06
    tr = guarnicao(s)
    faces = []
    for sgn in (-1, 1):
        plano = (cz if ao_x else cx) + sgn * esp / 2
        if pw.get("encostado") and abs(plano - linha) < 0.05:
            continue      # a face colada na meia-parede da vizinha: ninguém vê
        u_dir, w_dir = quadro_face(pw, lado, sgn)
        origem = (cx, 0.0, plano) if ao_x else (plano, 0.0, cz)
        q = Quadro(origem, u_dir, w_dir)
        amostra = q.p(0, y0 + 1.3, 0.7)
        cat, quem = classificar(amostra[0], amostra[2], amostra[1])
        # o chão diante da face, no meio dela
        chao_f = chao(amostra[0], amostra[2], y0 + 1.3) if cat != "fora" else 0.0
        if cat == "fora" and quem is not None:
            chao_f = topo_sala(quem)
        faces.append((sgn, q, cat, quem, chao_f))
    if pw.get("parapeito"):
        # mureta do adarve: só a pedra de cobertura (lajeta saliente)
        for sgn, q, cat, quem, chao_f in faces:
            prisma(malha(nome, "detalhe", tr), [(-0.1, 0), (0.06, 0), (0.06, 0.12), (-0.1, 0.12)],
                   q.p(-comp / 2, y1, 0), q.p(comp / 2, y1, 0), q.w)
        return
    contrafortes = {}
    for sgn, q, cat, quem, chao_f in faces:
        dono = (quem is s) or (cat == "sala" and quem and quem["nome"] == nome)
        alt_vista = y1 - max(y0, chao_f)
        if alt_vista < 0.5:
            continue
        md = malha(nome, "detalhe", tr)
        mc = malha(nome, "casca", "parede")
        base_no_chao = abs(y0 - chao_f) < 0.7 or (chao_f > y0 and chao_f < y1 - 1)
        yb = max(y0, chao_f)
        if cat in ("fora", "patio"):
            # EMBASAMENTO: talude contra o campo; soco com chanfro para dentro do pátio
            if base_no_chao:
                if cat == "fora":
                    prisma(mc, [(0, 0), (0.75, 0), (0.0, 2.2)], q.p(-comp / 2, yb, 0), q.p(comp / 2, yb, 0), q.w)
                else:
                    prisma(md, [(0, 0), (0.14, 0), (0.14, 0.5), (0, 0.66)], q.p(-comp / 2, yb, 0), q.p(comp / 2, yb, 0), q.w)
            if alt_vista >= 7.0:
                yc = yb + alt_vista * 0.55
                prisma(md, [(0, 0), (0.1, 0.03), (0.13, 0.1), (0.1, 0.18), (0, 0.21)], q.p(-comp / 2, yc, 0), q.p(comp / 2, yc, 0), q.w)
            # CONTRAFORTES nas paredes altas, longe das pontas (é ali que ficam os vãos)
            us = []
            if alt_vista >= 4.5 and comp >= 5.0 and s["prog"]["tipo"] not in ("adarve",) and not portaria_perto:
                n = max(1, int(comp // CONTRAFORTE_PASSO))
                for i in range(n):
                    u = -comp / 2 + comp * (i + 0.5) / n
                    if abs(u) > comp / 2 - 1.6:
                        continue
                    prof = 1.3 if cat == "fora" else 0.9
                    pa = q.p(u - 0.7, 0, 0)
                    pb = q.p(u + 0.7, 0, prof)
                    # folga de 1,7 m: entre contraforte e casa não pode sobrar fresta de 0,7–1,6 m (a
                    # cápsula passa ou não passa? — vila_test); ou cabe uma pessoa folgada, ou nada
                    if obstruido(min(pa[0], pb[0]), max(pa[0], pb[0]), min(pa[2], pb[2]), max(pa[2], pb[2]), 1.7):
                        continue
                    if not base_no_chao:
                        continue
                    contraforte(mc, q, u, yb, y1 - (0.9 if eh_topo else 0.0), 1.3, prof, 2 if alt_vista > 8 else 1)
                    cpos = q.p(u, (yb + y1) / 2, prof / 2)
                    colisao(nome, cpos, (1.3 if ao_x else prof, y1 - yb, prof if ao_x else 1.3))
                    us.append(u)
            contrafortes[sgn] = us
            # ARCADA CEGA: na face que o pátio vê, pilastras e arcos em relevo quebram o pano liso
            if cat == "patio" and quem is not None and quem["aberto"] and base_no_chao and alt_vista >= 4.0 and not portaria_perto:
                arcada_cega(md, q, -comp / 2, comp / 2, yb, min(alt_vista * 0.62, 5.2), us)
            # COROAMENTO
            if eh_topo:
                LADO_ATUAL[0] = lado
                _coroar(s, q, comp, y1, cat, md, mc)
        elif cat == "sala":
            # BANCO de pedra corrido e IMPOSTA na nascença da abóbada
            mi = malha(nome if dono else quem["nome"], "interior", guarnicao(quem))
            if base_no_chao:
                prisma(mi, [(0, 0), (0.24, 0), (0.24, 0.42), (0.0, 0.5)], q.p(-comp / 2, yb, 0), q.p(comp / 2, yb, 0), q.w)
            pl = PLANO.get(quem["nome"])
            if pl and pl["teto"] != "vigas":
                yi = min(quem["a"], quem["b"]) + pl["nasc"] - 0.22
                if y0 < yi < y1 and not quem["eixo"]:
                    prisma(mi, [(0, 0), (0.08, 0.0), (0.16, 0.12), (0.16, 0.22), (0, 0.22)], q.p(-comp / 2, yi, 0), q.p(comp / 2, yi, 0), q.w)
    _janelas(s, pw, faces, comp, y0, y1, contrafortes)


def _coroar(s, q, comp, y1, cat, md, mc):
    """O alto da parede: ameias onde a parede dá para fora (ou é muralha de pátio), cachorrada sob
    o beiral das salas de telhado. Entre dois pátios, nada: ninguém defende um quintal do outro."""
    nome = s["nome"]
    tel = s["prog"].get("telhado", "")
    pl = PLANO.get(nome, {})
    tem_telhado = pl.get("telhado") == "duas_aguas"
    if tem_telhado:
        cachorrada(md, q, -comp / 2, comp / 2, y1 - 0.1, 0.0, lado=1)
        return
    if s["prog"]["tipo"] == "portaria" and cat in ("fora", "patio") and \
            any(v["lado"] == LADO_ATUAL[0] for v in s["vaos"]):
        mata_caes(mc, q, -comp / 2, comp / 2, y1, 0.0, lado=1)
        return
    eh_muralha = s["aberto"] and cat == "fora"
    eh_terraco = (not s["aberto"]) and tel in ("ameado", "") and cat in ("fora", "patio")
    if s["prog"]["tipo"] == "adarve":
        eh_muralha = cat == "fora"
    if eh_muralha or eh_terraco:
        prisma(md, [(0, 0), (0.18, 0.0), (0.18, 0.2), (0, 0.28)], q.p(-comp / 2, y1 - 0.45, 0), q.p(comp / 2, y1 - 0.45, 0), q.w)
        ameias(mc, q, -comp / 2, comp / 2, y1, 0.0, lado=1, parapeito=0.0 if s["prog"]["tipo"] == "adarve" else 0.9)
    elif not s["aberto"]:
        cachorrada(md, q, -comp / 2, comp / 2, y1 - 0.1, 0.0, lado=1, beiral=True)


def _janelas(s, pw, faces, comp, y0, y1, contrafortes):
    """Janelas nas paredes de sala fechada que dão para fora: moldura por fora e esbarro por dentro,
    na mesma posição ao longo da parede."""
    if s["aberto"] or s["eixo"]:
        return
    tipo = s["prog"].get("janelas", "")
    if not tipo:
        return
    dentro = [f for f in faces if f[2] == "sala" and f[3] is s]
    fora = [f for f in faces if f[2] in ("fora", "patio")]
    if not dentro or not fora:
        return
    pl = PLANO.get(s["nome"])
    if not pl:
        return
    piso = s["a"]
    _, qi, _, _, _ = dentro[0]
    sgn_o, qo, cat_o, _, chao_o = fora[0]
    if chao_o > piso + 2.0:
        return       # há terra ou telhado encostado do lado de fora
    nasc = pl["nasc"] if pl["teto"] != "vigas" else pl["pe"]
    if tipo == "lanceta":
        larg, peit = 1.25, 2.4
    elif tipo == "seteira":
        larg, peit = 0.24, 1.6
    else:
        larg, peit = 1.0, 2.3
    arco_h = flecha_de("ogival" if tipo == "lanceta" else "romanico", larg)
    reto = nasc - 0.6 - peit - arco_h
    if tipo == "seteira":
        reto = min(reto, 1.3)
    if tipo == "gradeada":
        reto = min(reto, 1.1)
    if reto < 0.5:
        if tipo == "lanceta":
            larg, peit = 0.8, 1.8
            arco_h = flecha_de("ogival", larg)
            reto = nasc - 0.5 - peit - arco_h
        if reto < 0.4:
            return
    reto = min(reto, 7.0)
    passo = JANELA_PASSO[tipo]
    n = int(comp // passo)
    cs = contrafortes.get(sgn_o, [])
    tr = guarnicao(s)
    vidro = "vitral" if (tipo == "lanceta" and s["prog"]["tipo"] in ("capela", "salao")) else "luz"
    for i in range(n):
        u = -comp / 2 + comp * (i + 0.5) / n
        if abs(u) > comp / 2 - 1.5:
            continue
        if any(abs(u - c) < 1.3 for c in cs):
            continue
        # u é medido no quadro de fora; no de dentro o sentido de u pode ser o mesmo (os dois quadros
        # usam o mesmo eixo u), então a posição casa
        md = malha(s["nome"], "detalhe", tr)
        mi = malha(s["nome"], "interior", tr)
        janela(md, malha(s["nome"], "detalhe", "vidro"), qo, u, piso + peit, larg, reto, 0.0, 1,
               "lanceta" if tipo == "lanceta" else "seteira")
        larg_i = larg if tipo != "seteira" else 0.9
        janela(mi, malha(s["nome"], "interior", vidro), qi, u, piso + peit - (0.3 if tipo == "seteira" else 0.0),
               larg_i, reto + (0.3 if tipo == "seteira" else 0), 0.0, 1, "lanceta" if tipo == "lanceta" else "seteira", interna=True)
        if tipo == "gradeada":
            mf = malha(s["nome"], "detalhe", "ferro")
            for q_, lado in ((qo, 1),):
                for k in range(4):
                    uu = u - larg / 2 + larg * (k + 0.5) / 4
                    caixa_q(mf, q_, uu, piso + peit + (reto + arco_h * 0.6) / 2, 0.08, 0.05, reto + arco_h * 0.6, 0.05)


# ------------------------------------------------------------------ portais
PRIORIDADE = {"fortificado": 3, "ogival": 2, "romanico": 1, "segmental": 0}


def construir_portais():
    for v in D["vaos"]:
        _portal(v)


def _teto_junto_parede(info, centro, eixo_vao):
    """Até que altura a porta pode subir do lado de uma sala fechada, sem furar a abóbada."""
    s = SET[info["setor"]]
    pl = PLANO.get(s["nome"])
    piso = info["piso"]
    if not pl:
        return piso + s["pe"] - 0.3
    if pl["teto"] == "vigas":
        return piso + pl["pe"] - 0.5
    if pl["teto"] == "berco":
        lado_ponta = (pl["eixo"] == "x") == (info["lado"] in ("leste", "oeste"))
        if lado_ponta:
            return piso + pl["pe"] - 0.45
        return piso + pl["nasc"] - 0.12
    return piso + pl["nasc"] + pl["flecha"] * 0.55


def _portal(v):
    cx, cz = v["c"]
    larg0 = v["larg"]
    vao = larg0 + 2 * VAO_FOLGA
    lados = v["lados"]
    piso = min(l["piso"] for l in lados)
    topo = max(l["topo"] for l in lados)
    if len(lados) == 1:
        # vão para fora do mapa (não há): ignora
        return
    # vão num parapeito ou numa mureta (adarve, mirante, patamar ao ar livre): não há parede onde
    # apoiar um arco; o portal ficaria com a verga a meio metro do chão, trancando a passagem
    if any(l["aberto"] and l["topo"] - l["piso"] < PE_LIVRE_PORTA + 0.6 for l in lados):
        return
    # vão de poço helicoidal: a casca da torre (massas.py) já abre a porta na cota certa; o setor
    # lógico tem piso na cota de baixo, e o portal sairia da base até a porta de cima
    if any(SET[l["setor"]].get("logico") for l in lados):
        return
    limite = 1e9
    for l in lados:
        if l["aberto"]:
            limite = min(limite, l["topo"] - 0.7)
        else:
            limite = min(limite, _teto_junto_parede(l, (cx, cz), v["eixo"]))
    arco = max((l["arco"] for l in lados), key=lambda a: PRIORIDADE.get(a, 0))
    nasc_pref = NASCENCA_PORTA.get(arco, 3.0)
    tipo = "ogival" if arco == "ogival" else ("segmental" if arco == "segmental" else "romanico")
    flecha = flecha_de(tipo, vao) if tipo != "segmental" else vao * 0.22
    fecho = min(limite, piso + nasc_pref + flecha)
    nasc = fecho - flecha
    if nasc - piso < PE_LIVRE_PORTA:
        # não cabe o arco inteiro: vira segmental com a flecha que couber
        tipo = "segmental"
        flecha = max(0.35, fecho - piso - PE_LIVRE_PORTA)
        flecha = min(flecha, vao / 2)
        nasc = fecho - flecha
    if topo - fecho < 0.25:
        topo = fecho + 0.5
    ao_x = v["eixo"] == "x"
    q = Quadro((cx, 0.0, cz), (1, 0, 0) if ao_x else (0, 0, 1), (0, 0, 1) if ao_x else (1, 0, 0))
    # de quem é o portal: do setor mais nobre (a cantaria dele)
    dono = max(lados, key=lambda l: PRIORIDADE.get(l["arco"], 0))
    s = SET[dono["setor"]]
    mp = malha(s["nome"], "casca", "parede")
    mt = malha(s["nome"], "detalhe", guarnicao(s))
    portal(mp, mt, q, vao, piso, nasc, tipo, flecha, 2 * E, topo, profundo=(arco == "fortificado"))
    colisao(s["nome"], q.p(0, (fecho + topo) / 2, 0), (vao if ao_x else 2 * E, topo - fecho, 2 * E if ao_x else vao))
    if arco == "fortificado":
        # Rastrilho (grade levadiça) erguido, preso no arco do lado de FORA da portaria, e o
        # mata-cães por cima do portão, na face que dá para quem chega.
        fora = [l for l in lados if SET[l["setor"]]["prog"]["tipo"] != "portaria"]
        sg = 1
        if fora:
            o = SET[fora[0]["setor"]]
            ocx = (o["x0"] + o["x1"]) / 2
            ocz = (o["z0"] + o["z1"]) / 2
            sg = 1 if ((ocz - cz) if ao_x else (ocx - cx)) > 0 else -1
        mf = malha(s["nome"], "detalhe", "ferro")
        curva = perfil_arco(tipo, vao, flecha, 14)
        baixo = piso + 3.05
        for k in range(int(vao / 0.4)):
            u = -vao / 2 + 0.2 + 0.4 * k
            alto = nasc + max(y for (uu, y) in curva if abs(uu) <= abs(u) + 0.3) if True else fecho
            alto = nasc + _altura_no_arco(curva, u)
            caixa_q(mf, q, u, (baixo + alto) / 2, sg * (E - 0.45), 0.09, alto - baixo, 0.09)
            cilindro(mf, q.p(u, 0, sg * (E - 0.45)), 0.045, baixo - 0.25, baixo, lados=4, raio_topo=0.0, tampa=False)
        y = baixo + 0.2
        while y < fecho:
            meia = max(0.0, _meia_largura_no_arco(curva, y - nasc)) if y > nasc else vao / 2
            if meia > 0.2:
                caixa_q(mf, q, 0, y, sg * (E - 0.45), 2 * meia - 0.05, 0.07, 0.11)
            y += 0.5
        mc = malha(s["nome"], "casca", "parede")
        mata_caes(mc, Quadro(q.p(0, 0, sg * E), q.u, mul(q.w, sg)), -vao / 2, vao / 2, topo, 0.0, lado=1, pontas=False)


def _altura_no_arco(curva, u):
    for i in range(len(curva) - 1):
        a, b = curva[i], curva[i + 1]
        if min(a[0], b[0]) <= u <= max(a[0], b[0]):
            f = (u - a[0]) / ((b[0] - a[0]) or 1e-6)
            return lerp(a[1], b[1], f)
    return 0.0


def _meia_largura_no_arco(curva, y):
    m = 0.0
    for (u, yy) in curva:
        if yy >= y:
            m = max(m, abs(u))
    return m


# ------------------------------------------------------------------ pátios, rampas abertas, torres
def construir_aberto(s):
    if s["eixo"]:
        x0 = s["x0"] + (0 if "oeste" in s["beirada"] else E)
        x1 = s["x1"] - (0 if "leste" in s["beirada"] else E)
        z0 = s["z0"] + (0 if "norte" in s["beirada"] else E)
        z1 = s["z1"] - (0 if "sul" in s["beirada"] else E)
        _escada(s, x0, x1, z0, z1, "casca")


def construir_torres():
    for i, t in enumerate(D["torres"]):
        nome = "torres"
        mp = malha(nome, "casca", "parede")
        mt = malha(nome, "detalhe", "granito")
        ml = malha(nome, "detalhe", "vidro")
        ma = malha(nome, "casca", "ardosia")
        torre_redonda(mp, mt, ml, ma, t["x"], t["z"], t["r"], t["base"], t["topo"], 20, t.get("cone", False))
        # seteiras voltadas para fora (para longe do centro do castelo)
        ang0 = math.atan2(t["z"] - 40.0, t["x"] - 0.0)
        for k, da in enumerate((-0.9, 0.0, 0.9)):
            a = ang0 + da
            for yy in (t["base"] + 6.5 + (k % 2) * 2.2, t["topo"] - 4.0):
                u_dir = (-math.sin(a), 0.0, math.cos(a))
                w_dir = (math.cos(a), 0.0, math.sin(a))
                q = Quadro((t["x"] + t["r"] * math.cos(a), 0.0, t["z"] + t["r"] * math.sin(a)), u_dir, w_dir)
                janela(mt, ml, q, 0.0, yy, 0.22, 1.2, 0.02, 1, "seteira")
        COLISOES.append({"setor": nome, "tipo": "cilindro", "pos": [t["x"], (t["base"] + t["topo"]) / 2, t["z"]],
                         "raio": t["r"] + 0.3, "altura": t["topo"] - t["base"]})


def construir_rosaceas():
    """ROSÁCEA: círculo de vitral com rendilhado radial: x = r cos t, y = r sin t, raios a cada
    2π/12, e um anel de cantaria. Por dentro brilha; por fora é vidro escuro."""
    for nome, (lado, desl, alt, raio) in ROSACEAS.items():
        s = SET[nome]
        linha = linha_do_lado(s, lado)
        ao_x = lado in ("norte", "sul")
        cx = (s["x0"] + s["x1"]) / 2 + (desl if ao_x else 0)
        cz = (s["z0"] + s["z1"]) / 2 + (0 if ao_x else desl)
        if ao_x:
            cz = linha
        else:
            cx = linha
        y = s["a"] + alt
        for sgn in (-1, 1):
            u_dir = (1, 0, 0) if ao_x else (0, 0, 1)
            w_dir = (0, 0, sgn) if ao_x else (sgn, 0, 0)
            q = Quadro((cx, 0, cz), u_dir, w_dir)
            dentro = (sgn > 0) == (((s["z0"] + s["z1"]) / 2 > cz) if ao_x else ((s["x0"] + s["x1"]) / 2 > cx))
            grupo = "interior" if dentro else "detalhe"
            mv = malha(nome, grupo, "vitral" if dentro else "vidro")
            mt = malha(nome, grupo, guarnicao(s))
            n = 24
            circ = [q.p(raio * math.cos(2 * math.pi * i / n), y + raio * math.sin(2 * math.pi * i / n), E + 0.012) for i in range(n)]
            mv.face(circ, w_dir)
            anel_i = [q.p(raio * math.cos(2 * math.pi * i / n), y + raio * math.sin(2 * math.pi * i / n), E) for i in range(n + 1)]
            anel_e = [q.p((raio + 0.35) * math.cos(2 * math.pi * i / n), y + (raio + 0.35) * math.sin(2 * math.pi * i / n), E + 0.25) for i in range(n + 1)]
            mt.grade([anel_i, anel_e], lambda p: w_dir, suave=False)
            for k in range(12):
                a = 2 * math.pi * k / 12
                caixa_q(mt, q, raio * 0.5 * math.cos(a), y + raio * 0.5 * math.sin(a), E + 0.08, 0.12, 0.12, 0.16)
                pts = [q.p(0.35 * math.cos(a), y + 0.35 * math.sin(a), E + 0.1), q.p(raio * math.cos(a), y + raio * math.sin(a), E + 0.1)]
                varrer(mt, pts, ((-0.05, 0), (0.05, 0), (0.05, 0.1), (-0.05, 0.1)), cima=w_dir)
            cilindro(mt, q.p(0, y, E + 0.1), 0.38, 0, 0, lados=8, tampa=False) if False else None


# ------------------------------------------------------------------ Blender: criação e exportação
def para_blender(p):
    return (p[0], -p[2], p[1])


def criar_objetos():
    import bpy
    for c in list(bpy.data.collections):
        if c.name.startswith("Castelo"):
            for o in list(c.objects):
                bpy.data.objects.remove(o, do_unlink=True)
            bpy.data.collections.remove(c)
    for me in list(bpy.data.meshes):
        if "__" in me.name and me.users == 0:
            bpy.data.meshes.remove(me)
    raiz = bpy.data.collections.new("Castelo")
    bpy.context.scene.collection.children.link(raiz)
    cols = {}
    mats = {}
    criados = []
    for (setor, grupo, mat), m in MALHAS.items():
        if not m.f:
            continue
        if setor not in cols:
            c = bpy.data.collections.new("Castelo_" + setor)
            raiz.children.link(c)
            cols[setor] = c
        nome = "%s__%s__%s" % (setor, grupo, mat)
        me = bpy.data.meshes.new(nome)
        me.from_pydata([para_blender(p) for p in m.v], [], m.f)
        for i, poly in enumerate(me.polygons):
            poly.use_smooth = m.suave[i]
        at = me.color_attributes.new("Color", "FLOAT_COLOR", "POINT")
        flat = []
        for c4 in m.c:
            flat.extend(c4)
        at.data.foreach_set("color", flat)
        me.color_attributes.active_color = at
        if mat not in mats:
            mats[mat] = bpy.data.materials.get(mat) or bpy.data.materials.new(mat)
        me.materials.append(mats[mat])
        me.validate(clean_customdata=False)
        ob = bpy.data.objects.new(nome, me)
        cols[setor].objects.link(ob)
        criados.append(ob)
    return cols


def exportar(cols):
    import bpy
    pasta = os.path.join(PASTA_SAIDA, "setores")
    os.makedirs(pasta, exist_ok=True)
    for f in os.listdir(pasta):
        if f.endswith(".glb"):
            os.remove(os.path.join(pasta, f))
    import logging
    logging.disable(logging.WARNING)
    for setor, c in cols.items():
        bpy.ops.object.select_all(action="DESELECT")
        for o in c.objects:
            o.select_set(True)
        bpy.context.view_layer.objects.active = c.objects[0]
        bpy.ops.export_scene.gltf(filepath=os.path.join(pasta, setor + ".glb"), export_format="GLB",
                                  use_selection=True, export_vertex_color="ACTIVE", export_all_vertex_colors=False,
                                  export_materials="EXPORT", export_normals=True, export_yup=True,
                                  export_apply=False, export_animations=False, export_skins=False,
                                  export_morph=False, export_cameras=False, export_lights=False)
    logging.disable(logging.NOTSET)
    with open(os.path.join(PASTA_SAIDA, "colisoes.json"), "w", encoding="utf-8") as f:
        json.dump(COLISOES, f)


def montar():
    MALHAS.clear()
    COLISOES.clear()
    PLANO.clear()
    t0 = time.time()
    # o poço helicoidal (logico) vem pronto de tools/cidadela/massas.py
    fechadas = [s for s in D["setores"] if not s["aberto"] and s["pe"] > 0 and not s.get("logico")]
    for s in fechadas:
        planejar(s)
    for s in fechadas:
        construir_sala(s)
    for s in D["setores"]:
        if s["aberto"] and not s.get("logico"):
            construir_aberto(s)
    vestir_paredes()
    construir_portais()
    construir_torres()
    construir_rosaceas()
    tris = {}
    for (setor, grupo, mat), m in MALHAS.items():
        tris[setor] = tris.get(setor, 0) + m.tris()
    return time.time() - t0, tris


def carregar_referencia():
    """O blockout (já com o pé-direito novo) e o terreno em cinza, numa coleção que NÃO é exportada:
    é o que permite julgar a arquitetura no lugar dela."""
    import bpy
    for o in list(bpy.data.objects):
        if o.name.startswith(("Castelo_ref", "Blockout_ref")):
            bpy.data.objects.remove(o, do_unlink=True)
    c = bpy.data.collections.get("Referencia") or bpy.data.collections.new("Referencia")
    if c.name not in bpy.context.scene.collection.children:
        bpy.context.scene.collection.children.link(c)
    antes = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=os.path.join(_AQUI, "blockout_ref.glb"))
    for o in set(bpy.data.objects) - antes:
        for u in list(o.users_collection):
            u.objects.unlink(o)
        c.objects.link(o)
        if o.type == "MESH":
            o.color = (0.5, 0.5, 0.5, 1)


if globals().get("EXECUTAR", True):
    dt, tris = montar()
    cols = criar_objetos()
    if globals().get("REFERENCIA", True):
        carregar_referencia()
    if globals().get("EXPORTAR", True):
        exportar(cols)
    total = sum(tris.values())
    print("montado em %.1fs, %d triângulos, %d colisões" % (dt, total, len(COLISOES)))
    for k in sorted(tris, key=lambda k: -tris[k])[:12]:
        print("  %-16s %7d" % (k, tris[k]))
