"""PLANTA DO CASTELO — desenha a planta e o corte, do castelo ATUAL e da PROPOSTA, em SVG.

    python3 tools/planta/planta.py

Lê o atual de tools/arquitetura/programa.json (que sai de exportar_programa.gd) e a proposta da
tabela PROPOSTA abaixo. Escreve em docs/planta/. Coordenadas do Godot: x para leste, z para o sul
(o norte, −z, fica no alto do desenho), em metros. A proposta está numa grade de 4 m e é o ponto
de partida para reescrever scripts/castelo_mapa.gd — os números são de estudo, não definitivos.
"""
import json
import os

AQUI = os.path.dirname(os.path.abspath(__file__))
RAIZ = os.path.dirname(os.path.dirname(AQUI))
SAIDA = os.path.join(RAIZ, "docs", "planta")

# ------------------------------------------------------------------ a proposta
# nome: (x0, x1, z0, z1, piso_a, piso_b, tipo)
#   piso_a -> piso_b: rampa ao longo do eixo maior (a = ponta sul/leste... ver EIXO)
#   tipo: sala | patio | circ (circulação: corredor, escada, adarve) | sub (subterrâneo) | novo
# Os 41 lugares de hoje, com o mesmo nome, mais a circulação NOVA (marcada "novo") que a muralha
# contínua e as torres ocas exigem.
PROPOSTA = {
    # BURGO (cerca exterior), +0 a +4
    "ponte":           (-6, 6, 144, 180, 0, 0, "patio"),
    "barbaca":         (-16, 16, 120, 144, 0, 0, "sala"),
    "patio_entrada":   (-32, 32, 76, 120, 0, 0, "patio"),
    "vila":            (-132, -32, 52, 120, 0, 0, "patio"),
    "becos":           (-132, -48, 20, 52, 0, 4, "patio"),
    "estabulos":       (32, 76, 84, 120, 0, 0, "sala"),
    "cocheira":        (76, 128, 88, 120, 0, 0, "patio"),
    "c_mercado":       (-8, 8, 52, 76, 0, 4, "circ"),
    "mercado":         (-48, 48, -12, 52, 4, 4, "patio"),
    "horta":           (48, 112, -12, 40, 4, 4, "patio"),
    "c_capela":        (-68, -48, 0, 12, 4, 4, "circ"),
    "capela":          (-112, -68, -44, 20, 4, 4, "sala"),
    # CERCA DO MEIO, +4 a +8
    "portao_interno":  (-12, 12, -40, -12, 4, 8, "sala"),
    "patio_armas":     (-44, 44, -96, -40, 8, 8, "patio"),
    "cozinha":         (-96, -44, -92, -48, 8, 8, "sala"),
    "armaria":         (44, 92, -92, -48, 8, 8, "sala"),
    "escadaria":       (-16, 16, -120, -96, 8, 16, "novo"),
    # PAÇO (cerca de cima), +16
    "salao":           (-32, 32, -188, -120, 16, 16, "sala"),
    "c_enfermaria":    (32, 52, -160, -150, 16, 16, "circ"),
    "enfermaria":      (52, 104, -184, -128, 16, 16, "sala"),
    "c_biblioteca":    (-52, -32, -160, -150, 16, 16, "circ"),
    "biblioteca":      (-100, -52, -180, -130, 16, 16, "sala"),
    "c_pomar":         (-128, -100, -158, -150, 12, 16, "circ"),
    "pomar":           (-180, -128, -184, -124, 12, 12, "patio"),
    # MASMORRA, cavada na colina (desenhada tracejada: fica POR BAIXO)
    "escada_masmorra": (-136, -112, -8, 8, -2, 4, "sub"),
    "celas":           (-184, -136, -16, 32, -2, -2, "sub"),
    "tortura":         (-184, -136, -72, -16, -2, -2, "sub"),
    "c_criptas":       (-136, -112, -32, -24, -8, -2, "sub"),
    "criptas":         (-112, -68, -40, 8, -8, -8, "sub"),
    "c_pomar_sobe":    (-172, -148, -124, -72, 12, -2, "sub"),
    # MURALHA EXTERIOR: o anel inteiro, andável
    "adarve_sul_o":    (-188, -30, 120, 132, 8, 8, "novo"),
    "adarve_sul_l":    (30, 140, 120, 132, 8, 8, "novo"),
    "adarve_oeste":    (-196, -184, -124, 120, 12, 8, "novo"),
    "escada_adarve":   (112, 136, 8, 24, 4, 10, "circ"),
    "adarve_leste":    (136, 148, -240, 112, 16, 8, "circ"),
    "c_atalho":        (128, 136, 88, 112, 0, 8, "circ"),
    "adarve_norte":    (28, 140, -252, -240, 24, 24, "circ"),
    # TORRE DE MENAGEM, +16 a +32, na beira do penhasco norte
    "torre_base":      (-16, 16, -208, -188, 16, 16, "sala"),
    "escada_t1":       (-16, 16, -236, -208, 24, 16, "circ"),
    "patamar":         (-28, 28, -256, -236, 24, 24, "sala"),
    "c_jardim":        (-48, -28, -250, -242, 24, 24, "circ"),
    "jardim_alto":     (-112, -48, -276, -220, 24, 24, "patio"),
    "escada_t2":       (-16, 16, -284, -256, 32, 24, "circ"),
    "antecamara":      (-32, 32, -316, -284, 32, 32, "sala"),
    "trono":           (-44, 44, -376, -316, 32, 32, "sala"),
}

# Torres do anel: TODAS ocas — porta para o adarve dos dois lados e escada até o pátio. (x, z, raio)
TORRES_PROPOSTA = [
    ("torre da porta O", -24, 126, 8), ("torre da porta L", 24, 126, 8),
    ("torre SO", -190, 126, 9), ("torre SE", 142, 126, 9),
    ("torre O", -190, 60, 8), ("torre NO", -190, -124, 9),
    ("torre L", 142, -20, 8), ("torre NE", 142, -246, 10),
]
# O anel da muralha exterior, em ordem (polilinha fechada)
# Muralhas internas: a do meio (portão interno) e a do paço (escadaria)
CERCA_MEIO = [(-184, -46), (-66, -46), (-66, -12), (-12, -12), (12, -12), (136, -12)]
CERCA_PACO = [(-184, -110), (-16, -110), (16, -110), (136, -110)]

# Mirantes: (n, x, z, altura, nome, o que se vê)
MIRANTES = [
    (1, 0, 176, 0, "Ponte", "o castelo inteiro em degraus, a torre de menagem no alto"),
    (2, 0, 130, 12, "Teto da barbacã", "o burgo: telhados da vila, o mercado, o portão do meio"),
    (3, 142, 126, 14, "Torre SE", "o fosso por fora e a muralha leste subindo a colina"),
    (4, 0, -118, 16, "Alto da escadaria", "de costas para o salão: pátio de armas, mercado, barbacã"),
    (5, -176, -150, 12, "Pomar morto", "a vila lá embaixo e o jardim suspenso lá em cima"),
    (6, -100, -230, 24, "Jardim alto", "o panorama: as três cercas, o anel da muralha, o campo"),
    (7, 44, -340, 32, "Varanda do trono", "tudo o que foi percorrido, da ponte até aqui"),
]

ROTULO_NOVO = {"escadaria": "Escadaria do Paço", "adarve_sul_o": "Adarve Sul (O)",
               "adarve_sul_l": "Adarve Sul (L)", "adarve_oeste": "Adarve Oeste"}

CURTO = {
    "ponte": "Ponte", "barbaca": "Barbacã", "patio_entrada": "Pátio de Entrada", "vila": "Vila",
    "becos": "Becos", "estabulos": "Estábulos", "cocheira": "Cocheira", "c_mercado": "",
    "mercado": "Mercado", "horta": "Horta", "c_capela": "", "capela": "Capela",
    "portao_interno": "Portão", "patio_armas": "Pátio de Armas", "cozinha": "Cozinha",
    "armaria": "Armaria", "salao": "Grande Salão", "c_enfermaria": "", "enfermaria": "Enfermaria",
    "c_biblioteca": "", "biblioteca": "Biblioteca", "escada_masmorra": "Esc.", "celas": "Celas",
    "tortura": "Tortura", "c_criptas": "", "criptas": "Criptas", "c_pomar_sobe": "Sobe",
    "pomar": "Pomar", "c_pomar": "", "escada_adarve": "Esc.", "adarve_leste": "Adarve L",
    "c_atalho": "", "adarve_norte": "Adarve N", "torre_base": "Torre", "escada_t1": "Esc.",
    "patamar": "Patamar", "c_jardim": "", "jardim_alto": "Jardim Alto", "escada_t2": "Esc.",
    "antecamara": "Antecâmara", "trono": "TRONO", "escadaria": "Escadaria",
    "adarve_sul_o": "Adarve Sul", "adarve_sul_l": "Adarve Sul", "adarve_oeste": "Adarve O",
}


# ------------------------------------------------------------------ cores e desenho
def cor_nivel(h):
    """Do fundo da masmorra (−8, roxo frio) ao trono (+32, ouro velho)."""
    paleta = [(-8, (58, 52, 84)), (-2, (78, 84, 104)), (0, (112, 116, 112)), (4, (138, 132, 108)),
              (8, (160, 142, 100)), (16, (184, 150, 88)), (24, (204, 158, 74)), (32, (222, 170, 64))]
    if h <= paleta[0][0]:
        c = paleta[0][1]
    elif h >= paleta[-1][0]:
        c = paleta[-1][1]
    else:
        for (h0, c0), (h1, c1) in zip(paleta, paleta[1:]):
            if h0 <= h <= h1:
                t = (h - h0) / (h1 - h0)
                c = tuple(int(a + (b - a) * t) for a, b in zip(c0, c1))
                break
    return "rgb(%d,%d,%d)" % c


class Svg:
    def __init__(self, x0, x1, z0, z1, escala, margem=40, topo=90, rodape=150):
        self.x0, self.z0, self.e = x0, z0, escala
        self.m, self.topo = margem, topo
        self.w = int((x1 - x0) * escala + 2 * margem)
        self.h = int((z1 - z0) * escala + topo + rodape)
        self.partes = []

    def X(self, x):
        return self.m + (x - self.x0) * self.e

    def Y(self, z):
        return self.topo + (z - self.z0) * self.e

    def add(self, s):
        self.partes.append(s)

    def ret(self, x0, x1, z0, z1, **k):
        a = " ".join('%s="%s"' % (n.replace("_", "-"), v) for n, v in k.items())
        self.add('<rect x="%.1f" y="%.1f" width="%.1f" height="%.1f" %s/>'
                 % (self.X(x0), self.Y(z0), (x1 - x0) * self.e, (z1 - z0) * self.e, a))

    def linha(self, pts, **k):
        a = " ".join('%s="%s"' % (n.replace("_", "-"), v) for n, v in k.items())
        d = " ".join("%.1f,%.1f" % (self.X(x), self.Y(z)) for x, z in pts)
        self.add('<polyline points="%s" fill="none" %s/>' % (d, a))

    def circ(self, x, z, r, **k):
        a = " ".join('%s="%s"' % (n.replace("_", "-"), v) for n, v in k.items())
        self.add('<circle cx="%.1f" cy="%.1f" r="%.1f" %s/>' % (self.X(x), self.Y(z), r * self.e, a))

    def texto(self, px, py, t, tam=11, cor="#111", ancora="middle", peso="normal"):
        t = t.replace("&", "&amp;").replace("<", "&lt;")
        self.add('<text x="%.1f" y="%.1f" font-family="Segoe UI, Arial, sans-serif" font-size="%d" '
                 'fill="%s" text-anchor="%s" font-weight="%s">%s</text>' % (px, py, tam, cor, ancora, peso, t))

    def gravar(self, nome):
        os.makedirs(SAIDA, exist_ok=True)
        corpo = "\n".join(self.partes)
        with open(os.path.join(SAIDA, nome), "w", encoding="utf-8") as f:
            f.write('<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" viewBox="0 0 %d %d">\n'
                    '<rect width="100%%" height="100%%" fill="#f4f1ea"/>\n%s\n</svg>\n'
                    % (self.w, self.h, self.w, self.h, corpo))


def legenda_niveis(s, y):
    s.texto(s.m, y, "altura do piso (m):", 11, ancora="start")
    x = s.m + 118
    for h in (-8, -2, 0, 4, 8, 16, 24, 32):
        s.add('<rect x="%d" y="%d" width="34" height="14" fill="%s" stroke="#333" stroke-width="0.5"/>'
              % (x, y - 11, cor_nivel(h)))
        s.texto(x + 17, y + 16, "%+d" % h, 10)
        x += 40


def setor(s, nome, x0, x1, z0, z1, a, b, tipo, mostra_nome=True):
    h = max(a, b)
    if tipo == "sub":
        s.ret(x0, x1, z0, z1, fill=cor_nivel(h), fill_opacity="0.35", stroke="#3a3550",
              stroke_width="1.2", stroke_dasharray="5,3")
    else:
        s.ret(x0, x1, z0, z1, fill=cor_nivel(h), fill_opacity="0.62" if tipo == "patio" else "0.95",
              stroke="#e0473c" if tipo == "novo" else "#2b2b2b",
              stroke_width="2.2" if tipo == "novo" else "1")
    if a != b:   # rampa: seta do baixo para o alto
        cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
        if (x1 - x0) >= (z1 - z0):
            p0, p1 = ((x1, cz), (x0, cz)) if a > b else ((x0, cz), (x1, cz))
        else:
            p0, p1 = ((cx, z0), (cx, z1)) if a > b else ((cx, z1), (cx, z0))
        s.linha([p0, p1], stroke="#222", stroke_width="1", stroke_dasharray="2,2")
        s.circ(p1[0], p1[1], 1.6, fill="#222")
    rot = CURTO.get(nome, nome)
    if mostra_nome and rot:
        tam = 12 if (x1 - x0) > 40 else 9
        cx, cy = s.X((x0 + x1) / 2), s.Y((z0 + z1) / 2)
        if tipo == "sub":   # embaixo de outra sala: o nome vai para a borda, longe do nome de cima
            cy = s.Y(z1) - 16
        s.texto(cx, cy, rot, tam, peso="bold" if tipo in ("sala", "patio") else "normal")
        s.texto(cx, cy + tam, ("%+d" % a) if a == b else ("%+d→%+d" % (min(a, b), max(a, b))), 9, "#333")


def estrela(s, n, x, z):
    px, py = s.X(x), s.Y(z)
    s.add('<circle cx="%.1f" cy="%.1f" r="10" fill="#1f5fae" stroke="#fff" stroke-width="2"/>' % (px, py))
    s.texto(px, py + 4, str(n), 11, "#fff", peso="bold")


# ------------------------------------------------------------------ planta atual
def planta_atual(d):
    s = Svg(-200, 112, -270, 150, 2.0)
    s.texto(s.m, 30, "CASTELO ATUAL — planta", 20, ancora="start", peso="bold")
    s.texto(s.m, 52, "%d setores · 25 deles no nível 0 · muralha andável só no leste e no norte"
            % len(d["setores"]), 12, "#444", ancora="start")
    subs = []
    for x in d["setores"]:
        tipo = "sub" if max(x["a"], x["b"]) < 0 else ("patio" if x["aberto"] else "sala")
        if x["prog"].get("tipo") in ("adarve",):
            tipo = "circ"
        if tipo == "sub":
            subs.append(x)
            continue
        setor(s, x["nome"], x["x0"], x["x1"], x["z0"], x["z1"], x["a"], x["b"], tipo)
    for x in subs:
        setor(s, x["nome"], x["x0"], x["x1"], x["z0"], x["z1"], x["a"], x["b"], "sub")
    # o que é muralha andável hoje
    for nome in ("escada_adarve", "adarve_leste", "c_atalho", "adarve_norte"):
        x = next(q for q in d["setores"] if q["nome"] == nome)
        s.ret(x["x0"], x["x1"], x["z0"], x["z1"], fill="none", stroke="#c0392b", stroke_width="3.5")
    for t in d["torres"]:
        s.circ(t["x"], t["z"], t["r"], fill="#555", stroke="#000", stroke_width="1")
    # os problemas, numerados
    probs = [
        (1, -100, 140, "sem muralha: oeste e sul são só paredes de sala"),
        (2, 88, -110, "o adarve passa por cima do salão (pé-direito 5,15 m)"),
        (3, -24, -250, "torre de menagem FORA do anel, 110 m além da muralha"),
        (4, 0, 108, "torres da ponte maciças, sem porta"),
        (5, 0, 0, "do pontão ao salão: 240 m planos, tudo em ±0"),
    ]
    for n, x, z, _ in probs:
        px, py = s.X(x), s.Y(z)
        s.add('<circle cx="%.1f" cy="%.1f" r="11" fill="#c0392b" stroke="#fff" stroke-width="2"/>' % (px, py))
        s.texto(px, py + 4, str(n), 12, "#fff", peso="bold")
    y = s.h - 120
    legenda_niveis(s, y)
    s.add('<rect x="%d" y="%d" width="30" height="12" fill="none" stroke="#c0392b" stroke-width="3.5"/>'
          % (s.m, y + 28))
    s.texto(s.m + 38, y + 38, "muralha em que se anda", 11, ancora="start")
    for i, (n, _, _, t) in enumerate(probs):
        s.texto(s.m + (0 if i < 3 else 330), y + 62 + 18 * (i % 3), "%d  %s" % (n, t), 11, "#7a1f16",
                ancora="start")
    s.gravar("planta_atual.svg")


# ------------------------------------------------------------------ planta proposta
def planta_proposta():
    s = Svg(-210, 160, -392, 190, 1.7)
    s.texto(s.m, 30, "PROPOSTA — castelo em três cercas numa colina", 20, ancora="start", peso="bold")
    s.texto(s.m, 52, "burgo (±0) → cerca do meio (+8) → paço (+16) → torre de menagem (+32) · "
            "muralha contínua com torres ocas · 7 mirantes", 12, "#444", ancora="start")
    # penhasco norte e fosso
    s.ret(-210, 160, -392, -380, fill="#8b8378", stroke="none")
    s.texto(s.X(-25), s.Y(-384), "penhasco", 10, "#f4f1ea")
    s.ret(-210, 160, 136, 150, fill="#7d97a8", fill_opacity="0.6", stroke="none")
    s.texto(s.X(-120), s.Y(145), "fosso", 10, "#fff")
    # muralhas internas por baixo de tudo
    for cerca in (CERCA_MEIO, CERCA_PACO):
        s.linha(cerca, stroke="#4a4038", stroke_width="5", stroke_dasharray="10,4", opacity="0.75")
    subs = [(n, v) for n, v in PROPOSTA.items() if v[6] == "sub"]
    for n, v in PROPOSTA.items():
        if v[6] != "sub":
            setor(s, n, *v)
    for n, v in subs:
        setor(s, n, *v)
    # o anel
    s.linha([(-190, 126), (142, 126), (142, -246), (34, -246)], stroke="#2b2b2b", stroke_width="7",
            stroke_linejoin="round", opacity="0.85")
    s.linha([(-190, 126), (-190, -124), (-176, -186)], stroke="#2b2b2b", stroke_width="7",
            stroke_linejoin="round", opacity="0.85")
    s.linha([(-112, -276), (-112, -300), (-50, -380), (50, -380), (60, -300), (142, -246)],
            stroke="#2b2b2b", stroke_width="4", stroke_dasharray="3,3", opacity="0.6")
    for nome, x, z, r in TORRES_PROPOSTA:
        s.circ(x, z, r, fill="#f4f1ea", stroke="#2b2b2b", stroke_width="3")
        s.circ(x, z, r * 0.45, fill="none", stroke="#2b2b2b", stroke_width="1", stroke_dasharray="2,2")
    for n, x, z, _, _, _ in MIRANTES:
        estrela(s, n, x, z)
    y = s.h - 130
    legenda_niveis(s, y)
    yy = y + 36
    s.add('<line x1="%d" y1="%d" x2="%d" y2="%d" stroke="#2b2b2b" stroke-width="7"/>' % (s.m, yy, s.m + 30, yy))
    s.texto(s.m + 38, yy + 4, "muralha exterior, andável o anel todo", 11, ancora="start")
    s.add('<line x1="%d" y1="%d" x2="%d" y2="%d" stroke="#4a4038" stroke-width="5" stroke-dasharray="10,4"/>'
          % (s.m + 290, yy, s.m + 320, yy))
    s.texto(s.m + 328, yy + 4, "cercas internas", 11, ancora="start")
    yy += 22
    s.add('<circle cx="%d" cy="%d" r="8" fill="#f4f1ea" stroke="#2b2b2b" stroke-width="3"/>' % (s.m + 15, yy))
    s.texto(s.m + 38, yy + 4, "torre oca (porta nos dois adarves + escada ao pátio)", 11, ancora="start")
    yy += 22
    s.add('<rect x="%d" y="%d" width="30" height="12" fill="none" stroke="#e0473c" stroke-width="2.2"/>'
          % (s.m, yy - 8))
    s.texto(s.m + 38, yy + 2, "circulação nova", 11, ancora="start")
    s.add('<rect x="%d" y="%d" width="30" height="12" fill="none" stroke="#3a3550" stroke-dasharray="5,3"/>'
          % (s.m + 190, yy - 8))
    s.texto(s.m + 228, yy + 2, "subterrâneo (por baixo)", 11, ancora="start")
    estrela(s, "★", s.x0 + (s.m + 400 - s.m) / s.e, s.z0 + (yy - 2 - s.topo) / s.e)
    s.texto(s.m + 414, yy + 2, "mirante", 11, ancora="start")
    s.gravar("planta_proposta.svg")


# ------------------------------------------------------------------ cortes
EIXO_ATUAL = ["ponte", "barbaca", "patio_entrada", "c_mercado", "mercado", "portao_interno",
              "patio_armas", "salao", "adarve_norte", "torre_base", "escada_t1", "patamar",
              "escada_t2", "antecamara", "trono"]
EIXO_PROP = ["ponte", "barbaca", "patio_entrada", "c_mercado", "mercado", "portao_interno",
             "patio_armas", "escadaria", "salao", "torre_base", "escada_t1", "patamar",
             "escada_t2", "antecamara", "trono"]
PE_PROP = {"barbaca": 12, "portao_interno": 12, "salao": 16, "torre_base": 8, "escada_t1": 8,
           "patamar": 8, "escada_t2": 8, "antecamara": 12, "trono": 22}


def corte(d):
    e = 1.45
    z_ini, z_fim = 185, -385
    largura = int((z_ini - z_fim) * e + 120)
    alto_faixa = 150
    s = Svg(0, 1, 0, 1, 1.0)
    s.w, s.h = largura, 2 * alto_faixa * 2 + 120

    def px(z):
        return 60 + (z_ini - z) * e

    def faixa(y_base, titulo, setores, pe, terreno, mirantes):
        s.texto(20, y_base - 4 * 60 - 12, titulo, 15, ancora="start", peso="bold")
        for h in range(-8, 57, 8):
            yy = y_base - h * 4
            s.add('<line x1="50" y1="%.1f" x2="%d" y2="%.1f" stroke="#ccc" stroke-width="0.6"/>' % (yy, largura - 20, yy))
            s.texto(44, yy + 4, "%+d" % h, 9, "#777", ancora="end")
        # terreno (a colina)
        pts = " ".join("%.1f,%.1f" % (px(z), y_base - h * 4) for z, h in terreno)
        s.add('<polyline points="%s %.1f,%.1f %.1f,%.1f" fill="#cfc6b6" stroke="#8b8378" stroke-width="1"/>'
              % (pts, px(terreno[-1][0]), y_base + 40, px(terreno[0][0]), y_base + 40))
        for nome, z0, z1, a, b, p in setores:
            # piso (a no lado sul = z1, b no lado norte = z0)
            ya, yb = y_base - a * 4, y_base - b * 4
            s.add('<line x1="%.1f" y1="%.1f" x2="%.1f" y2="%.1f" stroke="%s" stroke-width="3"/>'
                  % (px(z1), ya, px(z0), yb, cor_nivel(max(a, b))))
            if p > 0:
                s.add('<polygon points="%.1f,%.1f %.1f,%.1f %.1f,%.1f %.1f,%.1f" fill="%s" fill-opacity="0.55" '
                      'stroke="#333" stroke-width="0.8"/>'
                      % (px(z1), ya, px(z0), yb, px(z0), yb - p * 4, px(z1), ya - p * 4, cor_nivel(max(a, b))))
            rot = CURTO.get(nome, "")
            if rot and (z1 - z0) >= 20:
                s.texto((px(z1) + px(z0)) / 2, min(ya, yb) - max(p, 0) * 4 - 5, rot, 9, "#222")
        for n, z, h in mirantes:
            estrela(s, n, 0, 0)
            s.partes[-2] = s.partes[-2].replace('cx="%.1f" cy="%.1f"' % (s.X(0), s.Y(0)),
                                                'cx="%.1f" cy="%.1f"' % (px(z), y_base - h * 4 - 14))
            s.partes[-1] = s.partes[-1].replace('x="%.1f" y="%.1f"' % (s.X(0), s.Y(0) + 4),
                                                'x="%.1f" y="%.1f"' % (px(z), y_base - h * 4 - 10))

    por = {x["nome"]: x for x in d["setores"]}
    atual = []
    for n in EIXO_ATUAL:
        x = por[n]
        atual.append((n, x["z0"], x["z1"], x["a"] if x["eixo"] != "z" else x["b"],
                      x["b"] if x["eixo"] != "z" else x["a"], x["pe"] if x["pe"] else 0))
    # no mapa atual a rampa em z sobe de b (sul) para a (norte)? — normaliza pelo nível maior ao norte
    atual = [(n, z0, z1, min(a, b) if n.startswith("escada") else a, max(a, b) if n.startswith("escada") else b, p)
             for n, z0, z1, a, b, p in atual]
    terreno_atual = [(185, -2), (140, -2), (136, -4), (100, -4), (100, 0), (-256, 0)]
    y1 = 4 * 60 + 40
    faixa(y1, "CORTE ATUAL (sul → norte)", atual, None, terreno_atual, [])

    prop = []
    for n in EIXO_PROP:
        v = PROPOSTA[n]
        a, b = v[4], v[5]
        prop.append((n, v[2], v[3], min(a, b), max(a, b), PE_PROP.get(n, 0)))
    terreno_prop = [(185, -2), (150, -2), (148, -6), (138, -6), (136, 0), (52, 0), (52, 4), (-12, 4),
                    (-40, 8), (-96, 8), (-120, 16), (-200, 16), (-236, 24), (-284, 26), (-284, 32),
                    (-380, 32), (-385, -8)]
    y2 = y1 + 4 * 66 + 90
    faixa(y2, "CORTE PROPOSTO (sul → norte)", prop, None, terreno_prop,
          [(m[0], m[2], m[3]) for m in MIRANTES if m[0] in (1, 2, 4, 7)])
    s.h = int(y2 + 60)
    s.gravar("corte.svg")


def main():
    d = json.load(open(os.path.join(RAIZ, "tools", "arquitetura", "programa.json"), encoding="utf-8"))
    planta_atual(d)
    planta_proposta()
    corte(d)
    area_atual = sum((x["x1"] - x["x0"]) * (x["z1"] - x["z0"]) for x in d["setores"])
    area_prop = sum((v[1] - v[0]) * (v[3] - v[2]) for v in PROPOSTA.values())
    print("setores atuais %d, propostos %d (novos: %s)" % (
        len(d["setores"]), len(PROPOSTA), ", ".join(n for n, v in PROPOSTA.items() if v[6] == "novo")))
    faltam = {x["nome"] for x in d["setores"]} - set(PROPOSTA)
    print("faltando na proposta:", faltam or "nenhum")
    print("área de piso: atual %.0f m², proposta %.0f m² (×%.2f)" % (area_atual, area_prop, area_prop / area_atual))
    for n in ("vila", "mercado", "salao", "trono", "biblioteca", "capela", "enfermaria", "patio_armas"):
        x = next(q for q in d["setores"] if q["nome"] == n)
        v = PROPOSTA[n]
        print("  %-12s %3dx%-3d -> %3dx%-3d" % (n, x["x1"] - x["x0"], x["z1"] - x["z0"], v[1] - v[0], v[3] - v[2]))


if __name__ == "__main__":
    main()
