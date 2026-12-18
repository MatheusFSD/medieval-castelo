"""Modela o TERRENO do castelo (berma, barranco, fosso, campo e os arcos da ponte) no Blender.

COMO RODAR, com o Blender aberto:
    exec(open(r"...\\tools\\terreno\\modelar_terreno.py", encoding="utf-8").read())
Salva tools/terreno/terreno_castelo.blend e exporta assets/terreno/terreno_castelo.glb.
Se o MAPA mudar, refaça antes o setores.json (tools/terreno/exportar_castelo.gd).

A IDEIA. Nada de grade. Grade gasta o mesmo em todo lugar e, onde a forma corre atravessada a ela,
faz dente de serra: era o que se via no barranco. Aqui a malha nasce das LINHAS DA FORMA (pé da
muralha, lábio, prateleira, pé do barranco, margem de fora), tiradas da planta real do castelo, e a
triangulação só liga uma linha na outra.

ONDE VAI O POLÍGONO. A câmera olha sempre do +X/+Z, 35 graus para baixo. Barranco virado para norte
ou oeste fica atrás da muralha e nunca aparece: sai grosso. O detalhe vai para a entrada.

Coordenadas do JOGO em todo o arquivo (x, z no chão, y para cima); só `montar` converte.
"""
import bmesh, bpy, json, math, os
import numpy as np
from mathutils import Vector
from mathutils.geometry import delaunay_2d_cdt

RAIZ = r"C:\Users\Matheus\medieval"
PASTA = os.path.join(RAIZ, "tools", "terreno")
SAIDA = os.path.join(RAIZ, "assets", "terreno", "terreno_castelo.glb")

# --- Alturas -------------------------------------------------------------------------------------
Y_PE = -0.02          # a terra no pé da muralha: 2 cm sob a laje
Y_AGUA = -7.2         # o fundo do fosso
Y_CRIPTA = -3.7       # em volta das criptas (piso -8, parede até -3) a terra é mais baixa
Y_BOCA = -0.06        # a terra encostada na ponte
Y_SOB = -0.8          # a terra embaixo do tabuleiro: some sob a laje, que tem 0,5 m

# --- O barranco do castelo -----------------------------------------------------------------------
BERMA = 3.7           # faixa de chão entre a muralha e o lábio
BERMA_VAR = 1.5       # quanto o lábio vai e vem
QUEBRA = 0.8          # do lábio até onde a parede de pedra acaba e começa a prateleira
PE = 4.0              # do lábio até o pé do barranco
FORA_LARG = 24.0      # a que distância da muralha fica a margem de fora, onde a entrada não manda
FIM = 66.0            # até onde há terra, contado da muralha. Vem de medida: do trono (piso 21) a câmera
                      # alcança uns 60 m de chão lá embaixo (tests/capture_fundo.gd)

# --- A margem de fora, o campo ---------------------------------------------------------------------
# O lábio de fora em planta (x, z). No meio ele fica em 125,5: a ponte acaba em 136, então os seus
# últimos dez metros pousam em TERRA. Para os lados ele recua com o castelo: o fosso DÁ A VOLTA.
MARGEM = [(-120, 100), (-92, 110), (-70, 116.5), (-48, 120), (-30, 124), (-14, 125.6), (0, 125.5),
          (14, 127.2), (22, 127.0), (31, 121.5), (42, 111), (56, 102), (74, 95), (92, 91), (120, 86)]
MARGEM_PE = 2.8       # largura do barranco de fora (olha para norte: ninguém vê)
CAMPO_C = (0.0, 150.0)
CAMPO_R = (80.0, 52.0)      # meia-largura e meia-profundidade do campo, até o preto
ANDA_C = (0.0, 147.0)
ANDA_R = (43.0, 30.0)       # até onde se anda (a barreira)
PONTE = (-10.0, 10.0, 100.0, 136.0)

# --- Os blocos de pedra, postos à mão (x, z, raio, achatamento, giro). Em grupo, nunca sozinhos: um
# grande e o que se soltou dele. Saem com ~16 triângulos; o rochedo pronto do cenário tem 320.
BLOCOS = [
    # caídos do barranco, com o pé na água, dos dois lados da ponte
    (19.4, 103.2, 1.5, 0.8, 20), (21.7, 102.2, 0.8, 0.7, 70), (17.4, 104.8, 0.6, 0.7, 10),
    (33.5, 83.6, 1.7, 0.7, 45), (36.0, 82.4, 0.9, 0.8, 5),
    (-20.0, 104.3, 1.4, 0.8, 60), (-22.8, 103.0, 0.8, 0.7, 15), (-38.0, 101.0, 1.8, 0.7, 30),
    (-40.6, 101.6, 0.9, 0.8, 80),
    # na margem, um de cada lado da boca da ponte: marcam onde o chão acaba
    (13.8, 130.2, 1.1, 0.9, 25), (15.4, 131.0, 0.6, 0.8, 60),
    (-14.2, 128.9, 1.2, 0.9, 50), (-16.0, 129.9, 0.6, 0.8, 5),
    # no campo
    (-27.0, 138.6, 1.8, 0.8, 35), (-24.8, 139.6, 0.9, 0.8, 75), (-28.2, 136.4, 0.6, 0.8, 10),
    (23.5, 137.0, 1.5, 0.8, 15), (25.3, 138.2, 0.8, 0.7, 55),
    (10.2, 150.6, 1.0, 0.8, 40), (11.4, 151.9, 0.5, 0.8, 0),
    (-17.5, 166.0, 1.6, 0.7, 65), (-15.4, 167.0, 0.8, 0.8, 20), (31.0, 155.0, 1.3, 0.8, 30),
]

# --- Detalhe: (tolerância do contorno em m, lado máximo do segmento em m) --------------------------
FINO = (0.10, 2.3)
MEDIO = (0.45, 7.5)
GROSSO = (1.30, 22.0)

VARIANTE = 11          # semente do ruído


# ================================================================================ ferramentas
def suave(a, b, v):
    t = np.clip((v - a) / (b - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def ruido(x, z, onda, sem=0):
    """Perlin 2D em numpy, -1..1. `onda` em metros."""
    x = np.asarray(x, float) / onda + 31.7 * sem + VARIANTE * 7.13
    z = np.asarray(z, float) / onda - 17.3 * sem + VARIANTE * 3.71
    ix, iz = np.floor(x), np.floor(z)
    fx, fz = x - ix, z - iz

    def g(i, j, dx, dz):
        h = np.sin(i * 127.1 + j * 311.7) * 43758.5453
        a = (h - np.floor(h)) * 2 * np.pi
        return np.cos(a) * dx + np.sin(a) * dz
    u = fx * fx * fx * (fx * (fx * 6 - 15) + 10)
    v = fz * fz * fz * (fz * (fz * 6 - 15) + 10)
    a = g(ix, iz, fx, fz) * (1 - u) + g(ix + 1, iz, fx - 1, fz) * u
    b = g(ix, iz + 1, fx, fz - 1) * (1 - u) + g(ix + 1, iz + 1, fx - 1, fz - 1) * u
    return (a * (1 - v) + b * v) * 1.5


SETORES = [s for s in json.load(open(os.path.join(PASTA, "setores.json"), encoding="utf-8"))
           if s["nome"] != "ponte"]


def dist(x, z):
    """Distância até o castelo construído (0 dentro)."""
    x, z = np.asarray(x, float), np.asarray(z, float)
    m = np.full(x.shape, 1e9)
    for s in SETORES:
        dx = np.maximum(np.maximum(s["x0"] - x, x - s["x1"]), 0)
        dz = np.maximum(np.maximum(s["z0"] - z, z - s["z1"]), 0)
        m = np.minimum(m, np.hypot(dx, dz))
    return m


def dist_macia(x, z):
    """Como `dist`, mas arredondando a conta onde duas salas fazem canto para dentro. Na distância
    crua a curva de nível tem uma dobra seca ali, e o barranco saía com uma fenda de faca."""
    x, z = np.asarray(x, float), np.asarray(z, float)
    k = 1.5
    d = dist(x, z)
    soma = np.zeros(x.shape)
    for s in SETORES:
        dx = np.maximum(np.maximum(s["x0"] - x, x - s["x1"]), 0)
        dz = np.maximum(np.maximum(s["z0"] - z, z - s["z1"]), 0)
        soma += np.exp(-(np.hypot(dx, dz) - d) / k)
    return d - k * np.log(soma)


def labio(x, z):
    """A que distância da muralha fica o lábio do barranco neste ponto."""
    # junto da ponte ele é mais comportado: ali a pedra encosta nos arcos
    perto = 1 - suave(12, 20, np.abs(np.asarray(x, float))) * 1.0
    perto = perto * suave(90, 98, np.asarray(z, float))
    # A onda larga faz a planta do barranco ir e vir; a dobra curta (1 - |ruído|) faz CONTRAFORTE:
    # quina viva para fora, concha para dentro. Só com onda lisa ele saía em camadas de bolo.
    v = BERMA_VAR * (0.75 * ruido(x, z, 13.0, 1) + 0.9 * (0.35 - np.abs(ruido(x, z, 8.0, 2))))
    return BERMA + 1.0 * perto + v * (1 - 0.75 * perto)


def quebra(x, z):
    return QUEBRA + 0.45 * ruido(x, z, 5.0, 12)


def prateleira(x, z):
    # a prateleira vai de quase nada a 2,5 m: aparece e some, como camada de rocha de verdade
    return quebra(x, z) + np.clip(1.0 + 1.9 * ruido(x, z, 11.0, 11), 0.15, 2.5)


def pe(x, z):
    return prateleira(x, z) + PE - 1.9 + 1.0 * ruido(x, z, 5.5, 13) + 0.8 * np.abs(ruido(x, z, 9.0, 15))


def _margem_z(x):
    px, pz = zip(*MARGEM)
    # suavizada: a média de três leituras come a quina da linha quebrada
    return sum(np.interp(np.asarray(x, float) + k, px, pz) for k in (-5, 0, 5)) / 3.0


def margem(x, z):
    """Metros para dentro do campo contados do lábio de fora (negativo = sobre o fosso)."""
    x, z = np.asarray(x, float), np.asarray(z, float)
    lado = suave(11, 24, np.abs(x))
    sul = z - _margem_z(x) - lado * (1.5 * ruido(x, z, 15.0, 3) + 0.6 * ruido(x, z, 5.5, 4)) \
        - 0.35 * ruido(x, z, 5.5, 4)
    # Longe da entrada a margem acompanha a muralha: o fosso tem dois lados no castelo inteiro
    entrada = (1 - suave(62, 84, np.abs(x))) * suave(50, 80, z)
    volta = dist_macia(x, z) - FORA_LARG - 30 * entrada - 2.5 * ruido(x, z, 26.0, 18)
    return np.maximum(sul, volta)


def elipse(x, z, c, r):
    """1 no contorno, 0 no centro."""
    return np.hypot((np.asarray(x, float) - c[0]) / r[0], (np.asarray(z, float) - c[1]) / r[1])


def campo_borda(x, z):
    return elipse(x, z, CAMPO_C, CAMPO_R) + 0.07 * ruido(x, z, 24.0, 5)


def caminho_x(z):
    """O eixo do caminho que vem do sul até a ponte."""
    z = np.asarray(z, float)
    return 5.5 * np.sin((z - 136.0) / 13.0) * suave(137, 150, z)


def topo(x, z):
    """Altura do chão na berma do castelo. Só sobe das criptas para a masmorra DEPOIS da quina delas (x
    -147): a parede das criptas acaba em -3, e terra mais alta que ela abriria uma fresta por cima."""
    return Y_PE + (Y_CRIPTA - Y_PE) * (1 - suave(-144.5, -140.0, np.asarray(x, float)))


def altura_campo(x, z):
    x, z = np.asarray(x, float), np.asarray(z, float)
    # Plano perto da ponte, e daí a terra cai devagar para o sul, com morrotes
    ao_redor = np.hypot(np.maximum(np.abs(x) - 10.0, 0), np.maximum(z - 136.0, 0))
    solto = suave(1.0, 13.0, ao_redor)
    h = -0.95 + 1.7 * ruido(x, z, 19.0, 6) + 0.75 * ruido(x, z, 8.5, 7)
    # O horizonte do lado de lá da tela (-X) sobe: é a moldura. O lado de cá desce, para não tapar.
    h = h + 4.2 * suave(38, 66, -x) * (0.8 + 0.5 * ruido(x, z, 18.0, 8))
    h = h - 2.2 * suave(44, 74, x) - 2.0 * suave(176, 198, z)
    # O caminho: um rebaixo raso, gasto de roda
    cam = 1 - suave(1.8, 4.6, np.abs(x - caminho_x(z)))
    cam = cam * suave(138, 146, z)
    h = h - 0.38 * cam
    return Y_BOCA + (h - Y_BOCA) * solto


def altura(x, z):
    """A forma inteira, num lugar só."""
    x, z = np.asarray(x, float), np.asarray(z, float)
    d = dist(x, z)
    L = labio(x, z)
    t = topo(x, z)
    f = dist_macia(x, z) - L
    yl = t - 0.28 + 0.22 * ruido(x, z, 6.0, 9)              # o lábio cede um pouco
    # Três lances: parede de pedra, prateleira quase plana (é ela que pega luz), e o talude até a água
    q, p, b = quebra(x, z), prateleira(x, z), pe(x, z)
    yp = t + (Y_AGUA - t) * (0.44 + 0.24 * ruido(x, z, 9.0, 10))
    yq = yp + 0.45 + 0.25 * ruido(x, z, 5.0, 14)
    h = np.where(f < 0, t + (yl - t) * suave(0.35, 1.0, d / np.maximum(L, 0.1)),
        np.where(f < q, yl + (yq - yl) * np.clip(f / q, 0, 1),
        np.where(f < p, yq + (yp - yq) * np.clip((f - q) / (p - q), 0, 1),
                 yp + (Y_AGUA - yp) * np.clip((f - p) / (b - p), 0, 1))))
    m = margem(x, z)
    hc = altura_campo(x, z)
    yb = hc + (Y_AGUA - hc) * np.clip(-m / MARGEM_PE, 0, 1)
    h = np.where(m > -MARGEM_PE, np.maximum(yb, Y_AGUA), h)
    # MIOLO: os vãos entre as salas. Chão batido quase plano, que nasce rente ao pé das paredes
    h = np.where(no_miolo(x, z), t + 0.45 * (ruido(x, z, 8.0, 19) + 0.2) * suave(1.4, 4.5, d), h)
    # Sob o tabuleiro a terra se recolhe: lá em cima quem manda é a laje
    sob = (np.abs(x) < 9.5) & (z > 100.2) & (z < 135.6)
    return np.where(sob, np.minimum(h, Y_SOB), h)


def aceso(x, z):
    """1 = aceso, 0 = a cor do fundo da tela. É onde a terra acaba sem corte."""
    a = 1 - suave(FIM - 16.0, FIM - 3.0, dist(x, z))
    b = 1 - suave(0.80, 0.97, campo_borda(x, z))
    return np.where(no_miolo(x, z), 1.0, np.maximum(a, b))


# ================================================================================ domínio e contornos
PASSO = 1.0
GX = np.arange(-256.0, 168.0, PASSO)
GZ = np.arange(-328.0, 210.0, PASSO)
XX, ZZ = np.meshgrid(GX, GZ)


def alcance():
    """Duas grades: onde se chega vindo de fora sem atravessar sala, e o MIOLO, que são os vãos
    fechados entre salas. Os dois levam terra, mas só o de fora tem barranco e fosso."""
    livre = dist(XX, ZZ) > 1.3
    v = np.zeros_like(livre)
    v[0, :] = v[-1, :] = True
    v[:, 0] = v[:, -1] = True
    v &= livre
    while True:
        n = v.copy()
        n[1:, :] |= v[:-1, :]
        n[:-1, :] |= v[1:, :]
        n[:, 1:] |= v[:, :-1]
        n[:, :-1] |= v[:, 1:]
        n &= livre
        if (n == v).all():
            break
        v = n
    def engorda(v):
        """2 m, para alcançar o pé da muralha por baixo da parede."""
        for _ in range(2):
            n = v.copy()
            n[1:, :] |= v[:-1, :]
            n[:-1, :] |= v[1:, :]
            n[:, 1:] |= v[:, :-1]
            n[:, :-1] |= v[:, 1:]
            v = n
        return v
    fora = engorda(v)
    return fora, engorda(livre & ~v) & ~fora


ALCANCE = None
MIOLO = None


def _ler(grade, x, z):
    i = np.clip(np.round((np.asarray(x) - GX[0]) / PASSO).astype(int), 0, len(GX) - 1)
    j = np.clip(np.round((np.asarray(z) - GZ[0]) / PASSO).astype(int), 0, len(GZ) - 1)
    return grade[j, i]


def no_miolo(x, z):
    """Vão fechado entre salas: não se chega nele vindo de fora do castelo."""
    return _ler(MIOLO, x, z)


def no_dominio(x, z):
    """Há terra aqui? Em todo lugar que não é sala, até a beirada."""
    d = dist(x, z)
    return (d > 0.45) & (no_miolo(x, z) | (d < FIM) | (campo_borda(x, z) < 1.0))


def contorno(F, mascara=None):
    """Marching squares: as linhas F = 0, como listas de pontos."""
    s = F > 0
    arestas = {}

    def corte(j, i, dj, di):
        a, b = F[j, i], F[j + dj, i + di]
        t = a / (a - b)
        return (GX[i] + di * t * PASSO, GZ[j] + dj * t * PASSO)
    cel = np.argwhere((s[:-1, :-1] != s[1:, :-1]) | (s[:-1, :-1] != s[:-1, 1:]) | (s[:-1, :-1] != s[1:, 1:]))
    viz = {}
    pts = {}
    for j, i in cel:
        e = []
        for k, (a, b, dj, di) in {("h", j, i): (j, i, 0, 1), ("h", j + 1, i): (j + 1, i, 0, 1),
                                  ("v", j, i): (j, i, 1, 0), ("v", j, i + 1): (j, i + 1, 1, 0)}.items():
            if s[a, b] != s[a + dj, b + di]:
                if k not in pts:
                    pts[k] = corte(a, b, dj, di)
                e.append(k)
        if mascara is not None and not mascara[j, i]:
            continue
        pares = [(e[0], e[1])] if len(e) == 2 else ([(e[0], e[2]), (e[1], e[3])] if len(e) == 4 else [])
        for a, b in pares:
            viz.setdefault(a, []).append(b)
            viz.setdefault(b, []).append(a)
    linhas, visto = [], set()
    inicio = [k for k in viz if len(viz[k]) == 1] + list(viz)
    for k in inicio:
        if k in visto:
            continue
        l, at, ant = [k], k, None
        visto.add(k)
        while True:
            px = [q for q in viz[at] if q != ant and q not in visto]
            if not px:
                if len(l) > 2 and l[0] in viz[at]:
                    l.append(l[0])
                break
            ant, at = at, px[0]
            visto.add(at)
            l.append(at)
        if len(l) > 3:
            linhas.append(np.array([pts[q] for q in l]))
    return linhas


def importancia(x, z):
    """Onde a câmera chega perto: 2 entrada, 1 lados que olham para ela, 0 fundo."""
    x, z = np.asarray(x, float), np.asarray(z, float)
    entrada = (np.abs(x) < 46) & (z > 80) & (z < 172)
    # Olha para a câmera quem tem o castelo do lado -X/-Z
    e = 1.5
    gx = dist(x + e, z) - dist(x - e, z)
    gz = dist(x, z + e) - dist(x, z - e)
    frente = (gx + gz) > 0.4
    return np.where(entrada, 2, np.where(frente & (x > -98), 1, 0))


def simplificar(p, teto=9.0, lado_max=0.0):
    """Douglas-Peucker com tolerância que muda de lugar para lugar, e lado máximo. `teto` limita a
    tolerância: o pé da muralha não pode sair de baixo da parede, que só avança 1 m."""
    niveis = [GROSSO, MEDIO, FINO]
    imp = importancia(p[:, 0], p[:, 1])
    tol = np.minimum(np.array([niveis[k][0] for k in imp]), teto)
    lado = np.maximum(np.array([niveis[k][1] for k in imp]), lado_max)
    fechado = np.hypot(*(p[0] - p[-1])) < 1e-6
    guarda = {0, len(p) - 1}
    if fechado:
        guarda.add(len(p) // 2)
    base = sorted(guarda)
    pilha = list(zip(base[:-1], base[1:]))
    while pilha:
        a, b = pilha.pop()
        if b - a < 2:
            continue
        ab = p[b] - p[a]
        c = np.hypot(*ab)
        m = p[a + 1:b] - p[a]
        dv = np.abs(m[:, 0] * ab[1] - m[:, 1] * ab[0]) / c if c > 1e-6 else np.hypot(m[:, 0], m[:, 1])
        r = dv / tol[a + 1:b]
        k = int(np.argmax(r))
        if r[k] > 1.0:
            k = a + 1 + k
        elif c > lado[a:b + 1].min():
            k = (a + b) // 2
        else:
            continue
        guarda.add(k)
        pilha += [(a, k), (k, b)]
    return p[sorted(guarda)]


def espalhar(teste, espaco, sem, caixa=(-90, 90, 84, 206), n=9000):
    """Pontos soltos a uma distância mínima que muda de lugar (dardos, com semente fixa)."""
    rng = np.random.default_rng(sem)
    c = np.column_stack([rng.uniform(caixa[0], caixa[1], n), rng.uniform(caixa[2], caixa[3], n)])
    c = c[teste(c[:, 0], c[:, 1])]
    r = espaco(c[:, 0], c[:, 1])
    fica = np.zeros((0, 3))
    for k in range(len(c)):
        if (np.hypot(fica[:, 0] - c[k, 0], fica[:, 1] - c[k, 1]) > np.maximum(r[k], fica[:, 2])).all():
            fica = np.vstack([fica, (c[k, 0], c[k, 1], r[k])])
    return fica[:, :2]


# ================================================================================ montagem
def linhas_da_forma():
    d = dist(XX, ZZ)
    f = dist_macia(XX, ZZ) - labio(XX, ZZ)
    alc = ALCANCE & ~MIOLO
    m = margem(XX, ZZ)
    dom = no_dominio(XX, ZZ)
    fora_do_campo = m < -MARGEM_PE
    L = []
    L += [("pe", l) for l in contorno(d - 0.5)]
    L += [("labio", l) for l in contorno(f, alc & dom & fora_do_campo)]
    # A prateleira só existe onde se vê: no resto o barranco é uma rampa só
    visto = importancia(XX, ZZ) >= 1
    L += [("quebra", l) for l in contorno(f - quebra(XX, ZZ), alc & dom & fora_do_campo & (importancia(XX, ZZ) == 2))]
    L += [("prateleira", l) for l in contorno(f - prateleira(XX, ZZ), alc & dom & fora_do_campo & visto)]
    L += [("pe_barranco", l) for l in contorno(f - pe(XX, ZZ), alc & dom & fora_do_campo)]
    L += [("margem", l) for l in contorno(m, alc & dom)]
    L += [("margem_pe", l) for l in contorno(m + MARGEM_PE, alc & dom)]
    L += [("fim", l) for l in contorno(np.where(dom, 1.0, -1.0) * 1.0, None)
          if dist(l[:, 0], l[:, 1]).min() > 6]
    return L


def construir_malha():
    global ALCANCE, MIOLO
    ALCANCE, MIOLO = alcance()
    P, E = [], []

    def linha(p, fecha=False):
        n = len(P)
        P.extend([tuple(q) for q in p])
        E.extend([(n + i, n + i + 1) for i in range(len(p) - 1)])
        if fecha:
            E.append((n + len(p) - 1, n))
    for nome, l in linhas_da_forma():
        if nome == "fim":
            # o fim é preto: 1 ponto a cada 12 m sobra
            l = l[::20] if len(l) > 80 else l[::4]
            linha(l)
            continue
        # O pé da muralha corre reto por dezenas de metros e ninguém vê a linha: só as quinas contam
        s = simplificar(l, 0.4, 40.0) if nome == "pe" else simplificar(l)
        if len(s) >= 2:
            linha(s)
    # As duas beiradas do caminho: dão à mancha de terra batida uma borda que a malha acompanha
    zs = np.arange(138.5, 190, 5.5)
    for lado in (-2.6, 2.6):
        linha(np.column_stack([caminho_x(zs) + lado + 0.5 * ruido(zs, zs * 0 + lado, 7.0, 16), zs]))
    # A ponte: dentro do retângulo menor a terra some sob a laje
    linha([(-9.92, 100.4), (-9.92, 135.9), (9.92, 135.9), (9.92, 100.4)])
    linha([(-9.4, 100.4), (-9.4, 135.5), (9.4, 135.5), (9.4, 100.4)])
    # Campo: pontos soltos, finos perto da boca e grossos longe
    campo = espalhar(lambda x, z: (margem(x, z) > 1.6) & (campo_borda(x, z) < 0.97)
                     & ~((np.abs(x) < 11.2) & (z < 137.2)),
                     lambda x, z: 2.3 + 4.7 * suave(6, 50, np.hypot(x, z - 140)), 5)
    P.extend([tuple(q) for q in campo])
    tudo = (GX[0], GX[-1], GZ[0], GZ[-1])
    agua = espalhar(lambda x, z: (margem(x, z) < -MARGEM_PE - 1.5) & ~no_miolo(x, z)
                    & (dist_macia(x, z) - labio(x, z) > PE + 2.5) & no_dominio(x, z),
                    lambda x, z: 9.0 + 17.0 * (1 - suave(70, 100, z)), 6, tudo, 20000)
    P.extend([tuple(q) for q in agua])
    # A terra do outro lado do fosso, que só se vê do alto: grossa
    longe = espalhar(lambda x, z: (margem(x, z) > 5) & ~no_miolo(x, z) & (campo_borda(x, z) > 1.05)
                     & (dist(x, z) < FIM - 5), lambda x, z: 19.0 + 0 * x, 7, tudo, 20000)
    P.extend([tuple(q) for q in longe])
    # Os vãos entre as salas
    vao = espalhar(lambda x, z: no_miolo(x, z) & (dist(x, z) > 2.2), lambda x, z: 8.5 + 0 * x, 8,
                   tudo, 60000)
    P.extend([tuple(q) for q in vao])

    vs, _, fs, *_ = delaunay_2d_cdt([Vector(p) for p in P], E, [], 0, 0.12)
    V = np.array([(v.x, v.y) for v in vs])
    T = np.array([f for f in fs if len(f) == 3])
    c = V[T].mean(axis=1)
    fica = no_dominio(c[:, 0], c[:, 1])
    T = T[fica]
    a = V[T]
    area = 0.5 * np.abs((a[:, 1, 0] - a[:, 0, 0]) * (a[:, 2, 1] - a[:, 0, 1])
                        - (a[:, 2, 0] - a[:, 0, 0]) * (a[:, 1, 1] - a[:, 0, 1]))
    T = T[area > 0.004]
    usa = np.unique(T)
    novo = -np.ones(len(V), int)
    novo[usa] = np.arange(len(usa))
    V, T = V[usa], novo[T]
    Y = altura(V[:, 0], V[:, 1])
    A = aceso(V[:, 0], V[:, 1])
    return V, Y, A, T


def classificar(V, Y, T):
    """0 campo (terra), 1 barranco (rocha), 2 fosso (lama e água)."""
    p = np.column_stack([V[:, 0], Y, V[:, 1]])[T]
    n = np.cross(p[:, 1] - p[:, 0], p[:, 2] - p[:, 0])
    n /= np.linalg.norm(n, axis=1)[:, None] + 1e-12
    incl = np.abs(n[:, 1])
    ymax = p[:, :, 1].max(axis=1)
    return np.where(ymax < Y_AGUA + 0.25, 2, np.where(incl < 0.80, 1, 0))


def blocos():
    """Cada bloco é um icosaedro torto, meio enterrado, sem as faces que ficariam debaixo da terra."""
    f = (1 + 5 ** 0.5) / 2
    ico = np.array([(-1, f, 0), (1, f, 0), (-1, -f, 0), (1, -f, 0), (0, -1, f), (0, 1, f), (0, -1, -f),
                    (0, 1, -f), (f, 0, -1), (f, 0, 1), (-f, 0, -1), (-f, 0, 1)], float)
    ico /= np.linalg.norm(ico, axis=1)[:, None]
    tri = [(0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11), (1, 5, 9), (5, 11, 4), (11, 10, 2),
           (10, 7, 6), (7, 1, 8), (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9), (4, 9, 5),
           (2, 4, 11), (6, 2, 10), (8, 6, 7), (9, 8, 1)]
    v, t = [], []
    for k, (x, z, r, chato, giro) in enumerate(BLOCOS):
        rng = np.random.default_rng(100 + k)
        p = ico * (1 + rng.uniform(-0.26, 0.26, (12, 1))) * np.array([1.25, chato, 0.9]) * r
        a = math.radians(giro)
        p = np.column_stack([p[:, 0] * math.cos(a) + p[:, 2] * math.sin(a), p[:, 1],
                             -p[:, 0] * math.sin(a) + p[:, 2] * math.cos(a)])
        chao = float(altura(x, z))
        p += np.array([x, chao + 0.28 * r * chato, z])
        solo = altura(p[:, 0], p[:, 2])
        for q in tri:
            if any(p[i, 1] > solo[i] - 0.02 for i in q):
                t.append([len(v) + i for i in range(3)])
                v.extend([p[i] for i in q])
    return np.array(v), np.array(t)


def arcos():
    """Os arcos da ponte. Só as faces que a câmera alcança: leste e sul. O tabuleiro é do blockout."""
    v, f = [], []

    def quad(a, b, c, d):
        n = len(v)
        v.extend([a, b, c, d])
        f.extend([(n, n + 1, n + 2), (n, n + 2, n + 3)])
    X = 9.86                         # recuado 14 cm da laje: a laje vira cornija
    Y0, MOLA, CHAVE = Y_AGUA - 0.3, -4.1, -1.15
    TETO = -0.46
    pilares = [(110.9, 112.7), (118.1, 119.9)]
    vaos = [(104.6, 110.9), (112.7, 118.1), (119.9, 126.2)]
    N = 6
    for z0, z1 in vaos:
        c, r = (z0 + z1) / 2, (z1 - z0) / 2
        arco = [(c - r * math.cos(math.pi * k / N), MOLA + (CHAVE - MOLA) * math.sin(math.pi * k / N))
                for k in range(N + 1)]
        for (za, ya), (zb, yb) in zip(arco[:-1], arco[1:]):
            quad((X, ya, za), (X, TETO, za), (X, TETO, zb), (X, yb, zb))
        # a metade do arco que olha para o sul (+Z): a volta que se vê por dentro do vão
        for (za, ya), (zb, yb) in list(zip(arco[:-1], arco[1:]))[:N // 2 - 1]:
            quad((X, ya, za), (X, yb, zb), (-9.0, yb, zb), (-9.0, ya, za))
    for z0, z1 in pilares:
        zc = (z0 + z1) / 2
        quad((X, Y0, z0), (X, TETO, z0), (X, TETO, z1), (X, Y0, z1))
        quad((X, Y0, z1), (X, MOLA, z1), (-9.0, MOLA, z1), (-9.0, Y0, z1))
        # talha-mar: a cunha que corta a água
        b, t = X + 1.7, -3.3
        quad((X, Y0, z0 - .12), (X, t, z0 - .12), (b, t - .5, zc), (b, Y0, zc))
        quad((b, Y0, zc), (b, t - .5, zc), (X, t, z1 + .12), (X, Y0, z1 + .12))
        n = len(v)
        v.extend([(X, t, z0 - .12), (X, t + .75, zc), (b, t - .5, zc), (X, t, z1 + .12)])
        f.extend([(n, n + 1, n + 2), (n + 1, n + 3, n + 2)])
    # encontros: o muro que segura a terra nas duas pontas
    quad((X, Y0, 103.4), (X, TETO, 103.4), (X, TETO, 104.6), (X, Y0, 104.6))
    quad((X, Y0, 126.2), (X, TETO, 126.2), (X, TETO, 127.2), (X, Y0, 127.2))
    quad((X, Y0, 104.6), (X, MOLA, 104.6), (-9.0, MOLA, 104.6), (-9.0, Y0, 104.6))
    return np.array(v), np.array(f)


def barreira():
    """A linha até onde se anda no campo. Vai para o jogo só como colisão."""
    ang = np.linspace(0, 2 * np.pi, 400, endpoint=False)
    p = []
    for a in ang:
        x, z = ANDA_C[0] + ANDA_R[0] * math.cos(a), ANDA_C[1] + ANDA_R[1] * math.sin(a)
        # no lado do fosso, a barreira é o lábio, 70 cm para dentro
        while float(margem(x, z)) < 0.7:
            z += 0.1
        p.append((x, z))
    p = np.array(p)
    k = np.argmin(np.abs(p[:, 0] - 9.9) + np.where(p[:, 1] > 140, 99, 0))
    p = np.roll(p, -k, axis=0)
    p = p[~((np.abs(p[:, 0]) < 9.9) & (p[:, 1] < 135))]
    g = [p[0]]
    for q in p[1:]:
        if np.hypot(*(q - g[-1])) > 3.0:
            g.append(q)
    g = [np.array([9.75, g[0][1]])] + g + [np.array([-9.75, g[-1][1]])]
    v, f = [], []
    for q in g:
        v += [(q[0], -6.0, q[1]), (q[0], 6.0, q[1])]
    for i in range(len(g) - 1):
        a = 2 * i
        f += [(a, a + 1, a + 3), (a, a + 3, a + 2)]
    return np.array(v), np.array(f)


CORES = {"campo": (0.23, 0.20, 0.10, 1), "barranco": (0.20, 0.18, 0.15, 1),
         "fosso": (0.03, 0.045, 0.04, 1), "ponte": (0.36, 0.35, 0.33, 1)}


def material(nome):
    m = bpy.data.materials.get(nome) or bpy.data.materials.new(nome)
    m.use_nodes = True
    nt = m.node_tree
    b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value = CORES[nome]
    b.inputs["Roughness"].default_value = 0.95
    m.diffuse_color = CORES[nome]
    return m


def objeto(nome, v, f, cor=None, mats=None, mat_i=None, liso=None):
    """Cria (ou troca) um objeto a partir de vértices (x, y, z) do jogo."""
    velho = bpy.data.objects.get(nome)
    if velho:
        bpy.data.objects.remove(velho, do_unlink=True)
    me = bpy.data.meshes.new(nome)
    b = np.column_stack([v[:, 0], -v[:, 2], v[:, 1]])
    me.from_pydata(b.tolist(), [], [tuple(int(i) for i in t) for t in f])
    for m in (mats or []):
        me.materials.append(material(m))
    if mat_i is not None:
        me.polygons.foreach_set("material_index", np.asarray(mat_i, np.int32))
    if liso is not None:
        me.polygons.foreach_set("use_smooth", np.asarray(liso, bool))
    if cor is not None:
        at = me.color_attributes.new("Dados", "FLOAT_COLOR", "POINT")
        at.data.foreach_set("color", np.asarray(cor, np.float32).ravel())
        me.color_attributes.active_color = at
    me.update()
    o = bpy.data.objects.new(nome, me)
    bpy.context.scene.collection.objects.link(o)
    return o


def montar():
    V, Y, A, T = construir_malha()
    v = np.column_stack([V[:, 0], Y, V[:, 1]])
    p = v[T]
    n = np.cross(p[:, 1] - p[:, 0], p[:, 2] - p[:, 0])
    vira = n[:, 1] < 0
    T[vira] = T[vira][:, ::-1]
    cls = classificar(V, Y, T)
    bv, bt = blocos()
    T = np.vstack([T, bt + len(v)])
    v = np.vstack([v, bv])
    V, Y = v[:, [0, 2]], v[:, 1]
    A = np.concatenate([A, aceso(bv[:, 0], bv[:, 2])])
    cls = np.concatenate([cls, np.ones(len(bt), int)])
    # COR = DADOS para o shader (ver docs/castelo.md 2.6): R face inteira, G chão aberto, B aceso,
    # A altura acima da água / 9 m: é o que põe umidade e limo no pé do barranco.
    cor = np.column_stack([np.ones(len(v)), np.ones(len(v)), A, np.clip((Y - Y_AGUA) / 9.0, 0, 1)])
    ter = objeto("Terreno", v, T, cor, ["campo", "barranco", "fosso"], cls, cls != 1)
    # a divisa de dois materiais é quina viva; no resto, terra lisa e rocha facetada
    me = ter.data
    donos = {}
    for q in me.polygons:
        for ek in q.edge_keys:
            donos.setdefault(ek, []).append(q.index)
    for e in me.edges:
        d = donos.get(tuple(sorted(e.vertices)), [])
        e.use_edge_sharp = bool(len(d) == 2 and cls[d[0]] != cls[d[1]])
    av, af = arcos()
    acor = np.column_stack([np.ones(len(av)), np.ones(len(av)), np.ones(len(av)),
                            np.clip((av[:, 1] - Y_AGUA) / 9.0, 0, 1)])
    arc = objeto("Arcos", av, af, acor, ["ponte"])
    bv, bf = barreira()
    bar = objeto("Barreira", bv, bf)
    bar.display_type = "WIRE"
    bar.hide_render = True
    print("terreno %d tris (campo %d, barranco %d, fosso %d) · %d vertices · arcos %d · barreira %d"
          % (len(T), (cls == 0).sum(), (cls == 1).sum(), (cls == 2).sum(), len(v), len(af), len(bf)))
    for nome, caixa in {"entrada": (-46, 46, 80, 172)}.items():
        c = V[T].mean(axis=1)
        k = (c[:, 0] > caixa[0]) & (c[:, 0] < caixa[1]) & (c[:, 1] > caixa[2]) & (c[:, 1] < caixa[3])
        print("  na %s: %d" % (nome, k.sum()))
    return ter, arc, bar


def pintar_campo(bm):
    """No chão de terra os canais G e A têm outro uso: o caminho é pisado (G baixo escurece) e seco
    (A alto), e o resto pega limo em manchas (A baixo)."""
    cam = bm.verts.layers.float_color["Dados"]
    for v in bm.verts:
        x, z = v.co.x, -v.co.y
        c = 1 - float(suave(1.6, 4.4, abs(x - float(caminho_x(z))))) if z > 134 else 0.0
        limo = float(suave(-0.25, 0.35, ruido(x, z, 17.0, 17)))
        b = v[cam][2]
        # Nos vãos entre salas o sol mal entra: escuro no pé da parede, e mais limo
        canto = 0.0
        if bool(no_miolo(x, z)):
            canto = 1.0 - 0.75 * float(suave(0.6, 3.5, dist(x, z)))
            limo = max(limo, 0.8 * canto)
        v[cam] = (1.0, 1.0 - max(0.85 * c, canto), b, max(c, 1.0 - limo))


def separar(ter):
    """Uma peça por material. O exportador glTF do Blender 5.2 só manda a cor de vértice do PRIMEIRO
    material de cada malha; nas outras superfícies ela chega branca e o degradê da beirada some."""
    partes = []
    for i, m in enumerate(ter.data.materials):
        o = ter.copy()
        o.data = ter.data.copy()
        o.name = "Terreno_" + m.name
        bpy.context.scene.collection.objects.link(o)
        bm = bmesh.new()
        bm.from_mesh(o.data)
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.material_index != i], context="FACES")
        if m.name == "campo":
            pintar_campo(bm)
        for f in bm.faces:
            f.material_index = 0
        bm.to_mesh(o.data)
        bm.free()
        o.data.materials.clear()
        o.data.materials.append(m)
        o.data.color_attributes.active_color = o.data.color_attributes["Dados"]
        partes.append(o)
    return partes


def exportar(objs):
    partes = separar(objs[0])
    objs = partes + list(objs[1:])
    for o in bpy.data.objects:
        o.select_set(o in objs)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.export_scene.gltf(filepath=SAIDA, export_format="GLB", use_selection=True, export_yup=True,
                              export_normals=True, export_texcoords=False, export_tangents=False,
                              export_vertex_color="NAME", export_vertex_color_name="Dados",
                              export_materials="EXPORT", export_animations=False, export_apply=False)
    for o in partes:
        bpy.data.objects.remove(o, do_unlink=True)
    print("exportado", os.path.getsize(SAIDA), "bytes")
