"""Espada e escudo de cavaleiro (low poly com textura assada). Roda dentro do Blender:

  blender -b --factory-startup --python tools/armas/modelar_armas.py

Gera assets/weapons/espada.glb e escudo.glb e salva a cena em tools/armas/espada_escudo.blend.

Eixos no Blender (metros); no Godot, Y vira -Z e Z vira +Y:
- Espada: origem na mão, lâmina em +Y, largura em X, espessura em Z. A ponta fica em y = 0,95:
  o alcance do golpe no jogo (scripts/player.gd) foi medido com ela.
- Escudo: origem onde o antebraço cruza por trás, face em -Y, alto em +Z. O antebraço corre em X,
  com a mão em -X e o cotovelo em +X (EMPUNHADURA_ESCUDO em scripts/player.gd).
"""
import math
import os
import shutil
import bpy
import bmesh

RAIZ = globals().get("RAIZ_PROJETO") or os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
SAIDA = os.path.join(RAIZ, "assets", "weapons")
TRABALHO = os.path.join(RAIZ, "tools", "armas")

AMOSTRAS = 16
TEXTURA = {"Espada": (1024, 512), "Escudo": (1024, 1024)}

# Cores em sRGB. Escuras de propósito: o sol do jogo estoura qualquer aço claro.
ACO = (0.50, 0.51, 0.53)
ACO_FIO = (0.74, 0.75, 0.76)
FERRUGEM = (0.27, 0.17, 0.11)
LATAO = (0.55, 0.42, 0.21)
COURO = (0.27, 0.16, 0.10)
COURO_GASTO = (0.44, 0.29, 0.19)
MADEIRA = (0.36, 0.25, 0.16)
MADEIRA_ESCURA = (0.20, 0.13, 0.08)
CAMPO = (0.60, 0.13, 0.11)           # o vermelho do brasão
PECA = (0.84, 0.78, 0.64)            # a faixa em V (asna), cor de osso


# ---------------------------------------------------------------------------- malha
class Malha:
    """Junta peças numa malha só, cada face com material e UV."""

    def __init__(self, nome, materiais):
        self.nome, self.materiais = nome, materiais
        self.v, self.f, self.mat, self.uv, self.borda = [], [], [], [], []

    def vert(self, co, borda=0.0):
        self.v.append(co)
        self.borda.append(borda)
        return len(self.v) - 1

    def face(self, vs, uvs, mat):
        self.f.append(list(vs))
        self.uv.append(list(uvs))
        self.mat.append(self.materiais.index(mat))

    def grade(self, linhas, ret, mat, fechado=False, passo_u=None):
        """Superfície por linhas de pontos. ret = (u0, v0, u1, v1) no atlas: linhas em u, pontos em v."""
        n, m = len(linhas), len(linhas[0])
        ids = [[self.vert(p) for p in linha] for linha in linhas]
        passo_u = passo_u or [i / (n - 1) for i in range(n)]
        k = m + 1 if fechado else m
        u0, v0, u1, v1 = ret

        def uv(i, j):
            return (u0 + (u1 - u0) * passo_u[i], v0 + (v1 - v0) * j / (k - 1))
        for i in range(n - 1):
            for j in range(k - 1):
                q = (j + 1) % m
                self.face([ids[i][j], ids[i + 1][j], ids[i + 1][q], ids[i][q]],
                          [uv(i, j), uv(i + 1, j), uv(i + 1, j + 1), uv(i, j + 1)], mat)
        return ids

    def tampa(self, ids, ret, mat, eixos=(0, 2)):
        """Fecha um anel com um polígono, UV projetada nos dois eixos dados."""
        a, b = eixos
        xs, ys = [self.v[i][a] for i in ids], [self.v[i][b] for i in ids]
        esc = max(max(xs) - min(xs), max(ys) - min(ys)) or 1.0
        u0, v0, u1, v1 = ret
        self.face(ids, [(u0 + (u1 - u0) * (self.v[i][a] - min(xs)) / esc,
                         v0 + (v1 - v0) * (self.v[i][b] - min(ys)) / esc) for i in ids], mat)

    def construir(self, angulo):
        """`angulo` (graus): aresta mais aberta que isto fica viva; o resto é suavizado."""
        me = bpy.data.meshes.new(self.nome)
        me.from_pydata(self.v, [], self.f)
        for m in self.materiais:
            me.materials.append(bpy.data.materials[m])
        camada = me.uv_layers.new(name="UV")
        for p, uvs, m in zip(me.polygons, self.uv, self.mat):
            p.material_index = m
            for canto, uv in zip(p.loop_indices, uvs):
                camada.data[canto].uv = uv
        at = me.attributes.new("borda", "FLOAT", "POINT")
        for i, b in enumerate(self.borda):
            at.data[i].value = b
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.00002)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        for f in bm.faces:
            f.smooth = True
        for e in bm.edges:
            e.smooth = len(e.link_faces) == 2 and e.calc_face_angle(0.0) < math.radians(angulo)
        bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 4])
        bm.to_mesh(me)
        bm.free()
        ob = bpy.data.objects.new(self.nome, me)
        bpy.context.scene.collection.objects.link(ob)
        return ob


def acumular(pontos):
    d = [0.0]
    for a, b in zip(pontos, pontos[1:]):
        d.append(d[-1] + math.dist(a, b))
    return [x / d[-1] for x in d]


def voltas(n, fase=0.0):
    return [2 * math.pi * (k + fase) / n for k in range(n)]


# ---------------------------------------------------------------------------- espada
def modelar_espada():
    m = Malha("Espada", ["aco", "couro", "latao"])

    # Lâmina: (y, meia largura, meia espessura, fundo do canal). Acima de 1 o canal vira aresta central.
    estacoes = [(0.128, 0.0262, 0.0052, 0.40), (0.30, 0.0240, 0.0050, 0.40), (0.50, 0.0214, 0.0046, 0.42),
                (0.64, 0.0192, 0.0043, 0.55), (0.70, 0.0180, 0.0042, 1.10), (0.85, 0.0138, 0.0036, 1.10),
                (0.915, 0.0090, 0.0028, 1.10)]
    ponta = 0.95
    us = [(e[0] - estacoes[0][0]) / (ponta - estacoes[0][0]) for e in estacoes]
    for lado, ret in ((1, (0.01, 0.80, 0.99, 0.985)), (-1, (0.01, 0.60, 0.99, 0.785))):
        linhas = []
        for y, w, t, fundo_canal in estacoes:
            secao = ((-1, 0), (-0.62, t * 0.86), (-0.28, t), (0, t * fundo_canal), (0.28, t), (0.62, t * 0.86), (1, 0))
            linhas.append([(x * w, y, lado * z) for x, z in secao])
        ids = m.grade(linhas, ret, "aco", passo_u=us)
        bico = m.vert((0, ponta, 0))
        u0, v0, u1, v1 = ret
        for j in range(6):
            base = [(u0 + (u1 - u0) * us[-1], v0 + (v1 - v0) * k / 6) for k in (j, j + 1)]
            m.face([ids[-1][j], bico, ids[-1][j + 1]], [base[0], (u1, (v0 + v1) / 2), base[1]], "aco")

    # Guarda: barra de seção chanfrada, braços caindo de leve para a lâmina e pontas alargadas.
    def anel_guarda(x, y, hy, hz):
        c = 0.35
        return [(x, y + sy * hy, sz * hz) for sy, sz in (
            (-1, -c), (-1, c), (-c, 1), (c, 1), (1, c), (1, -c), (c, -1), (-c, -1))]
    perfil = [(0.098, 0.0165, 0.0075, 0.0062), (0.091, 0.0150, 0.0100, 0.0075), (0.078, 0.0110, 0.0070, 0.0068),
              (0.045, 0.0040, 0.0075, 0.0080), (0.020, 0.0000, 0.0100, 0.0120)]
    lados = [(-x, d, a, b) for x, d, a, b in perfil] + [(x, d, a, b) for x, d, a, b in reversed(perfil)]
    ids = m.grade([anel_guarda(x, 0.126 + d, a, b) for x, d, a, b in lados], (0.52, 0.30, 0.99, 0.58), "aco",
                  fechado=True, passo_u=acumular([(x, d) for x, d, _a, _b in lados]))
    m.tampa(ids[0], (0.445, 0.30, 0.50, 0.40), "aco", (1, 2))
    m.tampa(ids[-1], (0.445, 0.42, 0.50, 0.52), "aco", (1, 2))

    # Cabo: oval, engrossa no meio, com um friso de couro no centro e outro no pomo. Perto da guarda é fino: ali
    # o indicador fecha e um friso furaria o dedo.
    cabo = [(0.118, 0.90), (0.110, 0.92), (0.107, 0.86), (0.065, 0.98), (0.034, 1.04), (0.031, 1.17),
            (0.023, 1.17), (0.020, 1.04), (-0.020, 0.95), (-0.050, 0.86), (-0.053, 1.03), (-0.062, 1.01)]
    m.grade([[(math.cos(a) * 0.0165 * f, y, math.sin(a) * 0.0135 * f) for a in voltas(10)] for y, f in cabo],
            (0.01, 0.30, 0.43, 0.58), "couro", fechado=True, passo_u=acumular([(y, 0.017 * f) for y, f in cabo]))

    # Pomo: roda de 14 lados com o miolo saltado em latão, e o botão em que a espiga é rebatida.
    cy, n = -0.0845, 14

    def roda(r, z):
        return [(math.sin(a) * r, cy + math.cos(a) * r, z) for a in voltas(n, 0.5)]
    m.grade([roda(0.0225, -0.0105), roda(0.0275, -0.0060), roda(0.0275, 0.0060), roda(0.0225, 0.0105)],
            (0.62, 0.02, 0.99, 0.27), "aco", fechado=True)
    aneis = [(0.0225, 0.0105, "aco"), (0.0155, 0.0092, "latao"), (0.0125, 0.0128, "latao")]
    raio = [0.068, 0.050, 0.036, 0.0]
    for s, u in ((1, 0.01), (-1, 0.31)):
        ids = [[m.vert(p) for p in roda(r, s * z)] for r, z, _m in aneis]
        meio = m.vert((0, cy, s * 0.0140))

        def uvp(i, k):                                  # UV polar: o rosto do pomo é um círculo no atlas
            a = 2 * math.pi * (k + 0.5) / n
            return (u + 0.07 + math.sin(a) * raio[i], 0.145 + math.cos(a) * raio[i] * 1.75)
        for k in range(n):
            q = (k + 1) % n
            for i in range(2):
                m.face([ids[i][k], ids[i + 1][k], ids[i + 1][q], ids[i][q]],
                       [uvp(i, k), uvp(i + 1, k), uvp(i + 1, k + 1), uvp(i, k + 1)], aneis[i][2])
            m.face([ids[2][k], meio, ids[2][q]], [uvp(2, k), uvp(3, k), uvp(2, k + 1)], "latao")
    ids = m.grade([[(math.cos(a) * r, y, math.sin(a) * r) for a in voltas(6, 0.5)]
                   for y, r in ((-0.108, 0.0085), (-0.1145, 0.0080), (-0.1185, 0.0045))],
                  (0.445, 0.54, 0.50, 0.585), "aco", fechado=True)
    m.tampa(ids[-1], (0.46, 0.555, 0.48, 0.575), "aco")
    return m.construir(32)


# ---------------------------------------------------------------------------- escudo
LARGURA = 0.29                # meia largura
TOPO, PONTA = 0.29, -0.49     # acima e abaixo do antebraço
RECUO = 0.085                 # quanto as laterais recuam para o corpo (a tábua é curva)
GROSSO = 0.007                # meia espessura da tábua


def meia_largura(z):
    """Contorno heater: lados retos até um pouco abaixo do braço e dali em arco até a ponta."""
    inicio = 0.06
    if z >= inicio:
        return LARGURA
    t = (inicio - z) / (inicio - PONTA)
    return LARGURA * (1.0 - t ** 2.1) ** 0.92


def fundo(x):
    return RECUO * (abs(x) / LARGURA) ** 1.8


def normal_tabua(x):
    """Para a frente (-Y), abrindo para o lado conforme a curva."""
    h = 0.001
    d = (fundo(x + h) - fundo(x - h)) / (2 * h)
    n = math.hypot(d, 1.0)
    return d / n, -1.0 / n


def ponto(x, z, frente):
    nx, ny = normal_tabua(x)
    return (x + nx * frente, fundo(x) + ny * frente, z)


def modelar_escudo():
    m = Malha("Escudo", ["pintura", "madeira", "aco_aro", "couro", "aco"])
    zs = [TOPO, 0.20, 0.06, -0.07, -0.19, -0.30, -0.39, -0.45, -0.48]
    cols = [-1.0, -0.78, -0.52, -0.26, 0.0, 0.26, 0.52, 0.78, 1.0]
    escala = 0.48 / (2 * LARGURA)
    for frente, u, mat in ((GROSSO, 0.01, "pintura"), (-GROSSO, 0.51, "madeira")):
        ids = [[m.vert(ponto(c * meia_largura(z), z, frente), 1.0 if abs(c) == 1.0 or z in (TOPO, zs[-1]) else 0.0)
                for c in cols] for z in zs]

        def uv(i, j):
            return (u + 0.24 + cols[j] * meia_largura(zs[i]) * escala, 0.355 + (zs[i] - PONTA) * escala * 0.98)
        for i in range(len(zs) - 1):
            for j in range(len(cols) - 1):
                m.face([ids[i][j], ids[i + 1][j], ids[i + 1][j + 1], ids[i][j + 1]],
                       [uv(i, j), uv(i + 1, j), uv(i + 1, j + 1), uv(i, j + 1)], mat)

    # Aro de aço: perfil em U que abraça a borda, dando a volta no contorno.
    volta = [(c * LARGURA, TOPO) for c in cols[:-1]] + [(meia_largura(z), z) for z in zs[:-1]] \
        + [(0.0, PONTA - 0.004)] + [(-meia_largura(z), z) for z in reversed(zs[1:-1])]
    n = len(volta)
    aneis = []
    for i, (x, z) in enumerate(volta):
        (ax, az), (bx, bz) = volta[i - 1], volta[(i + 1) % n]
        if abs(x) == LARGURA and z == TOPO:
            dx, dz = math.copysign(1.0, x), 1.0             # canto: a diagonal inteira, para o aro não afinar
        else:
            c = math.hypot(bx - ax, bz - az)
            dx, dz = -(bz - az) / c, (bx - ax) / c           # para fora (o contorno corre no sentido horário)
        dentro, fora = 0.017, 0.006
        perfil = [(-dentro, GROSSO + 0.0012), (-dentro * 0.75, GROSSO + 0.0045), (fora * 0.7, GROSSO + 0.0035),
                  (fora, 0.0), (fora * 0.7, -GROSSO - 0.0035), (-dentro * 0.75, -GROSSO - 0.0045),
                  (-dentro, -GROSSO - 0.0012)]
        aneis.append([ponto(x + dx * a, z + dz * a, b) for a, b in perfil])
    aneis.append(aneis[0])
    corte = [0, 8, 8 + (n - 8) // 2, n]                      # três tiras no atlas: topo, lado, lado
    for k in range(3):
        trecho = aneis[corte[k]:corte[k + 1] + 1]
        v = 0.215 + k * 0.046
        m.grade(trecho, (0.01, v, 0.99, v + 0.040), "aco_aro", passo_u=acumular([a[3] for a in trecho]))

    # Rebites: pirâmide truncada de 6 lados, só a cabeça.
    conta = [0]

    def rebite(x, z, r, frente):
        nx, ny = normal_tabua(x)
        o = ponto(x, z, frente)
        base = [(o[0] + math.cos(a) * r * -ny, o[1] + math.cos(a) * r * nx, o[2] + math.sin(a) * r) for a in voltas(6)]
        topo = [(o[0] + (p[0] - o[0]) * 0.6 + nx * r * 0.45, o[1] + (p[1] - o[1]) * 0.6 + ny * r * 0.45,
                 o[2] + (p[2] - o[2]) * 0.6) for p in base]
        u = 0.62 + (conta[0] % 12) * 0.031
        conta[0] += 1
        ids = m.grade([base, topo], (u, 0.02, u + 0.012, 0.045), "aco", fechado=True)
        m.tampa(ids[-1], (u + 0.014, 0.022, u + 0.026, 0.044), "aco")
    for x in (-0.20, -0.07, 0.07, 0.20):
        rebite(x, TOPO - 0.006, 0.0062, GROSSO + 0.004)
    for z in (0.16, 0.02, -0.12, -0.25, -0.36):
        for s in (-1, 1):
            rebite(s * (meia_largura(z) - 0.007), z, 0.0062, GROSSO + 0.004)

    # Almofada e tiras de couro: o antebraço passa na de trás (+X) e a mão fecha na da frente (-X).
    def tira(x, meia, pontos, ret, grosso=0.003):
        """Cinta de largura 2*meia em X, seguindo pontos (y, z) por fora e voltando por dentro."""
        linhas = []
        for i, (y, z) in enumerate(pontos):
            a, b = pontos[max(i - 1, 0)], pontos[min(i + 1, len(pontos) - 1)]
            ty, tz = b[0] - a[0], b[1] - a[1]
            c = math.hypot(ty, tz)
            ny, nz = tz / c * grosso, -ty / c * grosso
            linhas.append([(x - meia, y + ny, z + nz), (x + meia, y + ny, z + nz),
                           (x + meia, y - ny, z - nz), (x - meia, y - ny, z - nz)])
        m.grade(linhas, ret, "couro", fechado=True, passo_u=acumular(pontos))
    bx, mx = 0.055, -0.197                                    # onde ficam a cinta do braço e a pega
    y0 = fundo(bx) + GROSSO
    tira(bx, 0.020, [(y0 + 0.001, 0.115), (y0 + 0.004, 0.085), (0.060, 0.073), (0.118, 0.056), (0.148, 0.022),
                     (0.150, -0.022), (0.118, -0.058), (0.060, -0.075), (y0 + 0.004, -0.087), (y0 + 0.001, -0.117)],
         (0.01, 0.01, 0.58, 0.09))
    y1 = fundo(mx) + GROSSO
    tira(mx, 0.013, [(y1 + 0.001, 0.105), (y1 + 0.004, 0.080), (0.078, 0.060), (0.088, 0.030), (0.088, -0.030),
                     (0.078, -0.060), (y1 + 0.004, -0.080), (y1 + 0.001, -0.105)], (0.01, 0.10, 0.58, 0.155), 0.0035)
    almofada = []
    for x in (-0.10, -0.075, 0.0, 0.10, 0.175, 0.20):
        ponta = x in (-0.10, 0.20)
        h, e = (0.052, 0.004) if ponta else (0.066, 0.016)
        almofada.append([ponto(x, h, -GROSSO - 0.0005), ponto(x, h * 0.82, -GROSSO - e),
                         ponto(x, -h * 0.82, -GROSSO - e), ponto(x, -h, -GROSSO - 0.0005)])
    m.grade(almofada, (0.60, 0.06, 0.99, 0.195), "couro")
    for x, z in ((bx, 0.103), (bx, -0.105), (mx, 0.093), (mx, -0.093)):
        rebite(x, z, 0.0075, GROSSO - 0.0005)                # a ponta que atravessa, na frente
    return m.construir(38)


# ---------------------------------------------------------------------------- materiais de assar
def linear(c):
    return tuple((x / 12.92 if x <= 0.04045 else ((x + 0.055) / 1.055) ** 2.4) for x in c) + (1.0,)


def escurecer(c, f):
    return tuple(x * f for x in c)


class Nos:
    """Açúcar para montar nós: cada função devolve o soquete de saída."""

    def __init__(self, nome):
        self.mat = bpy.data.materials.new(nome)
        self.mat.use_nodes = True
        self.t = self.mat.node_tree
        self.t.nodes.clear()

    def no(self, tipo, **props):
        n = self.t.nodes.new(tipo)
        for k, v in props.items():
            setattr(n, k, v)
        return n

    def liga(self, valor, entrada):
        if isinstance(valor, bpy.types.NodeSocket):
            self.t.links.new(valor, entrada)
        else:
            entrada.default_value = valor

    def conta(self, op, a, b=0.0, limita=False):
        n = self.no("ShaderNodeMath", operation=op, use_clamp=limita)
        self.liga(a, n.inputs[0])
        self.liga(b, n.inputs[1])
        return n.outputs[0]

    def vezes(self, a, b):
        return self.conta("MULTIPLY", a, b)

    def mais(self, a, b):
        return self.conta("ADD", a, b)

    def faixa(self, x, a, b):
        """0 em a, 1 em b (a pode ser maior que b)."""
        return self.conta("DIVIDE", self.conta("SUBTRACT", x, a), b - a, True)

    def mistura(self, f, a, b):
        n = self.no("ShaderNodeMix", data_type="RGBA", blend_type="MIX")
        ent = [e for e in n.inputs if e.enabled]
        self.liga(f, ent[0])
        self.liga(a, ent[1])
        self.liga(b, ent[2])
        return next(s for s in n.outputs if s.enabled)

    def coord(self, escala=(1, 1, 1), giro=(0, 0, 0)):
        """Posição no objeto, girada e DEPOIS esticada (um Mapping só faria o contrário)."""
        c = self.no("ShaderNodeTexCoord")
        r = self.no("ShaderNodeMapping")
        r.inputs["Rotation"].default_value = giro
        p = self.no("ShaderNodeMapping")
        p.inputs["Scale"].default_value = escala
        self.t.links.new(c.outputs["Object"], r.inputs["Vector"])
        self.t.links.new(r.outputs[0], p.inputs["Vector"])
        return p.outputs[0]

    def ruido(self, vetor, escala, detalhe=6.0, aspero=0.6):
        n = self.no("ShaderNodeTexNoise")
        self.t.links.new(vetor, n.inputs["Vector"])
        n.inputs["Scale"].default_value = escala
        n.inputs["Detail"].default_value = detalhe
        n.inputs["Roughness"].default_value = aspero
        return n.outputs[0]

    def eixos(self):
        c = self.no("ShaderNodeTexCoord")
        s = self.no("ShaderNodeSeparateXYZ")
        self.t.links.new(c.outputs["Object"], s.inputs[0])
        return s.outputs[0], s.outputs[1], s.outputs[2]

    def oclusao(self, distancia):
        n = self.no("ShaderNodeAmbientOcclusion", samples=16)
        n.inputs["Distance"].default_value = distancia
        return n.outputs["AO"]

    def quina(self, raio):
        """0 no meio das faces, 1 nas arestas vivas: compara a normal com a da aresta arredondada."""
        b = self.no("ShaderNodeBevel", samples=8)
        b.inputs["Radius"].default_value = raio
        g = self.no("ShaderNodeNewGeometry")
        d = self.no("ShaderNodeVectorMath", operation="DOT_PRODUCT")
        self.t.links.new(b.outputs[0], d.inputs[0])
        self.t.links.new(g.outputs["Normal"], d.inputs[1])
        return self.faixa(d.outputs["Value"], 0.995, 0.86)

    def fim(self, cor, aspereza, metal, relevo, forca, raio=0.0015):
        """Guarda as três saídas que o assado liga, uma de cada vez."""
        p = self.no("ShaderNodeBsdfPrincipled", name="NORMAL")
        b = self.no("ShaderNodeBump")
        q = self.no("ShaderNodeBevel", samples=8)
        q.inputs["Radius"].default_value = raio
        b.inputs["Strength"].default_value = 1.0
        b.inputs["Distance"].default_value = forca
        self.liga(relevo, b.inputs["Height"])
        self.t.links.new(q.outputs[0], b.inputs["Normal"])
        self.t.links.new(b.outputs[0], p.inputs["Normal"])
        self.liga(cor, p.inputs["Base Color"])              # só para ver no Blender
        self.liga(aspereza, p.inputs["Roughness"])
        self.liga(metal, p.inputs["Metallic"])
        ec = self.no("ShaderNodeEmission", name="COR")
        self.liga(cor, ec.inputs[0])
        j = self.no("ShaderNodeCombineColor")
        self.liga(1.0, j.inputs[0])
        self.liga(aspereza, j.inputs[1])
        self.liga(metal, j.inputs[2])
        eo = self.no("ShaderNodeEmission", name="ORM")
        self.t.links.new(j.outputs[0], eo.inputs[0])
        s = self.no("ShaderNodeOutputMaterial", name="Saida")
        self.t.links.new(p.outputs[0], s.inputs["Surface"])


def material_aco(nome, eixo_risco, base=ACO, sujo=1.0):
    n = Nos(nome)
    manchas = n.ruido(n.coord(), 22.0, 8.0, 0.65)
    esc = [420.0, 420.0, 420.0]
    esc[eixo_risco] = 14.0
    riscos = n.ruido(n.coord(tuple(esc), (0.0, 0.0, 0.10)), 1.0, 3.0, 0.5)
    quina, ao = n.quina(0.0025), n.oclusao(0.03)
    cor = n.mistura(n.faixa(manchas, 0.35, 0.68), linear(escurecer(base, 0.74)), linear(base))
    cor = n.mistura(n.vezes(n.faixa(riscos, 0.60, 0.72), 0.45), cor, linear(ACO_FIO))
    ferrugem = n.vezes(n.faixa(n.ruido(n.coord(), 55.0, 8.0, 0.7), 0.60, 0.74), 0.55 * sujo)
    cor = n.mistura(ferrugem, cor, linear(FERRUGEM))
    cor = n.mistura(n.vezes(quina, 0.75), cor, linear(ACO_FIO))
    cor = n.mistura(n.vezes(n.faixa(ao, 0.95, 0.35), 0.8), cor, linear((0.12, 0.10, 0.09)))
    aspero = n.mais(n.mais(n.vezes(manchas, 0.35), n.vezes(ferrugem, 0.6)), 0.24)
    n.fim(cor, aspero, n.conta("SUBTRACT", 0.55, ferrugem, True), n.mais(riscos, manchas), 0.0004)


def material_couro():
    n = Nos("couro")
    _x, y, z = n.eixos()
    graos = n.ruido(n.coord(), 260.0, 5.0, 0.6)
    gasto = n.ruido(n.coord(), 30.0, 6.0, 0.6)
    # Tiras enroladas no cabo: só na espada (a propriedade "enrolado" do objeto liga).
    liga = n.no("ShaderNodeAttribute", attribute_type="OBJECT", attribute_name="enrolado").outputs["Fac"]
    onda = n.conta("FRACT", n.mais(n.mais(n.vezes(y, 110.0), n.vezes(z, 22.0)), 50.0))
    sulco = n.vezes(n.faixa(n.conta("ABSOLUTE", n.conta("SUBTRACT", onda, 0.5)), 0.34, 0.5), liga)
    quina, ao = n.quina(0.003), n.oclusao(0.02)
    cor = n.mistura(n.faixa(gasto, 0.38, 0.66), linear(COURO), linear(COURO_GASTO))
    cor = n.mistura(n.vezes(quina, 0.6), cor, linear((0.55, 0.39, 0.26)))
    cor = n.mistura(n.vezes(sulco, 0.85), cor, linear((0.08, 0.045, 0.03)))
    cor = n.mistura(n.vezes(n.faixa(ao, 0.95, 0.35), 0.75), cor, linear((0.06, 0.035, 0.025)))
    n.fim(cor, n.mais(n.vezes(gasto, 0.3), 0.55), 0.0, n.conta("SUBTRACT", n.vezes(graos, 0.25), sulco), 0.0012, 0.002)


def veio(n):
    """Tábuas na vertical (Z), com veio e frestas. Devolve cor e relevo."""
    x, _y, _z = n.eixos()
    grao = n.ruido(n.coord((90.0, 90.0, 5.0)), 1.0, 6.0, 0.65)
    tabua = n.vezes(n.mais(x, 0.048 + 0.97), 1.0 / 0.097)
    fresta = n.faixa(n.conta("ABSOLUTE", n.conta("SUBTRACT", n.conta("FRACT", tabua), 0.5)), 0.478, 0.496)
    sorte = n.no("ShaderNodeTexWhiteNoise", noise_dimensions="1D")
    n.t.links.new(n.conta("FLOOR", tabua), sorte.inputs["W"])
    cor = n.mistura(n.faixa(grao, 0.32, 0.68), linear(MADEIRA_ESCURA), linear(MADEIRA))
    cor = n.mistura(n.vezes(sorte.outputs["Value"], 0.45), cor, linear(MADEIRA_ESCURA))
    cor = n.mistura(fresta, cor, linear((0.05, 0.03, 0.02)))
    return cor, n.conta("SUBTRACT", n.vezes(grao, 0.35), fresta)


def material_madeira():
    n = Nos("madeira")
    cor, relevo = veio(n)
    cor = n.mistura(n.vezes(n.faixa(n.oclusao(0.06), 0.95, 0.35), 0.8), cor, linear((0.05, 0.03, 0.02)))
    n.fim(cor, 0.82, 0.0, relevo, 0.0012)


def material_pintura():
    """Tinta sobre a madeira: campo vermelho com a asna cor de osso, lascada nas bordas e riscada."""
    n = Nos("pintura")
    crua, relevo = veio(n)
    x, _y, z = n.eixos()
    tremor = n.vezes(n.conta("SUBTRACT", n.ruido(n.coord(), 35.0), 0.5), 0.010)       # pincel não faz reta
    alto = n.mais(n.mais(z, n.vezes(n.conta("ABSOLUTE", x), 0.95)), tremor)
    meio = n.conta("ABSOLUTE", n.conta("SUBTRACT", alto, 0.045))
    asna = n.faixa(meio, 0.056, 0.053)
    filete = n.vezes(n.faixa(meio, 0.065, 0.062), n.conta("SUBTRACT", 1.0, asna))
    tom = n.ruido(n.coord((1, 1, 0.35)), 14.0, 7.0, 0.65)
    campo = n.mistura(n.faixa(tom, 0.32, 0.70), linear(escurecer(CAMPO, 0.62)), linear(CAMPO))
    osso = n.mistura(n.faixa(tom, 0.32, 0.70), linear(escurecer(PECA, 0.72)), linear(PECA))
    tinta = n.mistura(asna, campo, osso)
    tinta = n.mistura(n.vezes(filete, 0.9), tinta, linear((0.10, 0.06, 0.05)))
    # Lascas, mais perto do aro; riscos de lâmina são ruído muito esticado, em duas direções.
    borda = n.no("ShaderNodeAttribute", attribute_name="borda").outputs["Fac"]
    lasca = n.ruido(n.coord(), 26.0, 9.0, 0.72)
    lasca = n.faixa(n.mais(lasca, n.vezes(n.conta("POWER", borda, 2.0), 0.17)), 0.635, 0.655)
    risco_a = n.faixa(n.ruido(n.coord((7.0, 7.0, 190.0), (0, 0.75, 0)), 1.0, 2.0, 0.4), 0.70, 0.73)
    risco_b = n.faixa(n.ruido(n.coord((5.0, 5.0, 170.0), (0, -0.5, 0)), 1.0, 2.0, 0.4), 0.72, 0.75)
    perdeu = n.conta("MAXIMUM", lasca, n.conta("MAXIMUM", risco_a, risco_b))
    cor = n.mistura(perdeu, tinta, crua)
    cor = n.mistura(n.vezes(n.faixa(n.oclusao(0.035), 0.98, 0.5), 0.75), cor, linear((0.07, 0.045, 0.035)))
    barro = n.vezes(n.faixa(z, -0.15, -0.50), n.faixa(tom, 0.35, 0.7))
    cor = n.mistura(n.vezes(barro, 0.6), cor, linear((0.15, 0.11, 0.08)))
    n.fim(cor, n.mais(n.vezes(perdeu, 0.25), 0.58), 0.0,
          n.mais(n.vezes(relevo, 0.35), n.vezes(perdeu, -0.8)), 0.0012)


# ---------------------------------------------------------------------------- assar e exportar
def assar(ob):
    cena = bpy.context.scene
    cena.render.engine = "CYCLES"
    cena.cycles.device = "CPU"
    cena.cycles.samples = AMOSTRAS
    cena.cycles.use_denoising = False
    cena.render.bake.margin = 8
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    imagens = {}
    for passe in ("COR", "ORM", "NORMAL"):
        larg, alt = TEXTURA[ob.name]
        nome = "%s_%s" % (ob.name.lower(), passe.lower())
        img = bpy.data.images.new(nome, larg, alt, alpha=False)
        img.colorspace_settings.name = "sRGB" if passe == "COR" else "Non-Color"
        for m in ob.data.materials:
            t = m.node_tree
            t.links.new(t.nodes[passe].outputs[0], t.nodes["Saida"].inputs["Surface"])
            alvo = t.nodes.get("Alvo")
            if alvo is None:
                alvo = t.nodes.new("ShaderNodeTexImage")
                alvo.name = "Alvo"
            alvo.image = img
            t.nodes.active = alvo
        bpy.ops.object.bake(type="NORMAL" if passe == "NORMAL" else "EMIT")
        if passe != "COR":
            img.scale(larg // 2, alt // 2)          # relevo e brilho aguentam metade da resolução
        img.filepath_raw = os.path.join(TRABALHO, nome + ".png")
        img.file_format = "PNG"
        img.save()
        # O Godot extrai as texturas do GLB com este nome e depois usa o arquivo, não o GLB: se ele
        # ficasse velho, o jogo mostraria a textura velha.
        shutil.copyfile(img.filepath_raw, os.path.join(SAIDA, "%s_%s.png" % (ob.name.lower(), nome)))
        imagens[passe] = img
    return imagens


def material_final(ob, imagens):
    m = bpy.data.materials.new(ob.name + "_Assada")
    m.use_nodes = True
    t = m.node_tree
    p = next(n for n in t.nodes if n.type == "BSDF_PRINCIPLED")
    tex = {}
    for k, img in imagens.items():
        tex[k] = t.nodes.new("ShaderNodeTexImage")
        tex[k].image = img
    t.links.new(tex["COR"].outputs[0], p.inputs["Base Color"])
    sep = t.nodes.new("ShaderNodeSeparateColor")
    t.links.new(tex["ORM"].outputs[0], sep.inputs[0])
    t.links.new(sep.outputs[1], p.inputs["Roughness"])
    t.links.new(sep.outputs[2], p.inputs["Metallic"])
    nm = t.nodes.new("ShaderNodeNormalMap")
    t.links.new(tex["NORMAL"].outputs[0], nm.inputs["Color"])
    t.links.new(nm.outputs[0], p.inputs["Normal"])
    return m


def exportar(ob, material):
    """Exporta uma cópia com o material único; o original fica na cena, escondido, para refazer o assado."""
    copia = ob.copy()
    copia.data = ob.data.copy()
    copia.name = ob.name + "_jogo"
    bpy.context.scene.collection.objects.link(copia)
    copia.data.materials.clear()
    copia.data.materials.append(material)
    for p in copia.data.polygons:
        p.material_index = 0
    copia.data.attributes.remove(copia.data.attributes["borda"])
    bpy.ops.object.select_all(action="DESELECT")
    copia.select_set(True)
    bpy.context.view_layer.objects.active = copia
    caminho = os.path.join(SAIDA, ob.name.lower() + ".glb")
    bpy.ops.export_scene.gltf(filepath=caminho, export_format="GLB", use_selection=True, export_apply=True,
                              export_yup=True, export_tangents=True, export_extras=False)
    tris = sum(len(p.vertices) - 2 for p in copia.data.polygons)
    print("EXPORTADO", caminho, tris, "triangulos", os.path.getsize(caminho) // 1024, "KB")
    ob.hide_render = True
    ob.hide_set(True)
    return copia


def limpar():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    for grupo in (bpy.data.meshes, bpy.data.materials, bpy.data.images):
        for d in list(grupo):
            grupo.remove(d)


def preparar():
    """Só a malha e os materiais de assar, sem assar (rápido, para conferir a forma)."""
    limpar()
    material_aco("aco", 1)
    material_aco("aco_aro", 2, escurecer(ACO, 0.85), 1.5)
    material_aco("latao", 1, LATAO, 0.6)
    material_couro()
    material_madeira()
    material_pintura()
    espada, escudo = modelar_espada(), modelar_escudo()
    espada["enrolado"] = 1.0
    escudo["enrolado"] = 0.0
    return espada, escudo


def tudo():
    os.makedirs(SAIDA, exist_ok=True)
    objetos = preparar()
    for ob in objetos:                 # um de cada vez: o outro não pode fazer sombra no assado
        for o in objetos:
            o.hide_render = o is not ob
        copia = exportar(ob, material_final(ob, assar(ob)))
        copia.hide_render = True


if not globals().get("SO_DEFINIR"):
    tudo()
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(TRABALHO, "espada_escudo.blend"))
