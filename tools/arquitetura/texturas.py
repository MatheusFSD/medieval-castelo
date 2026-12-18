# TEXTURAS PBR DA ARQUITETURA — roda DENTRO do Blender (numpy vem com ele).
#
#   pelo MCP:  exec(open(r".../tools/arquitetura/texturas.py").read(), {"__file__": r".../texturas.py"})
#   em lote:   blender -b --python tools/arquitetura/texturas.py
#
# Grava em assets/arquitetura/texturas/:  <nome>_cor.png (albedo sRGB), <nome>_nor.png (normal OpenGL),
# <nome>_orm.png (R = oclusão, G = rugosidade, B = ALTURA) e clima.png (o que o shader usa para
# envelhecer: R escorrido, G sujeira, B colônia de musgo, A rachadura).
#
# TUDO É LADRILHÁVEL POR CONSTRUÇÃO: ruído, Voronoi e assentamento são calculados em coordenadas
# periódicas (o vizinho da última coluna é a primeira), então não há costura a esconder depois.
#
# A ALTURA É A FONTE DE TUDO. Cada textura começa como um mapa de altura em METROS (pedra, junta,
# bisel, lasca, almofada); a normal é a derivada dele, a oclusão é o quanto o ponto está abaixo da
# vizinhança e a sujeira/musgo do shader usam o próprio canal B. Por isso a junta escurece, junta
# musgo e tem relevo sempre no mesmo lugar — as três coisas vêm do mesmo número.
import numpy as np, os, zlib, struct, math, time

try:
    _AQUI = os.path.dirname(os.path.abspath(__file__))
except NameError:
    _AQUI = r"C:\Users\Matheus\medieval\tools\arquitetura"
PROJETO = os.path.abspath(os.path.join(_AQUI, "..", ".."))
SAIDA = os.path.join(PROJETO, "assets", "arquitetura", "texturas")

F = np.float32


# ---------------------------------------------------------------- utilidades
def grava_png(caminho, img):
    """img: HxWx{3,4} float 0..1 (linha 0 = topo)."""
    a = (np.clip(img, 0, 1) * 255 + 0.5).astype(np.uint8)
    h, w, c = a.shape
    tipo = 6 if c == 4 else 2
    cru = b"".join(b"\x00" + a[y].tobytes() for y in range(h))
    def bloco(t, d):
        return struct.pack(">I", len(d)) + t + d + struct.pack(">I", zlib.crc32(t + d) & 0xffffffff)
    with open(caminho, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n" + bloco(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, tipo, 0, 0, 0))
                + bloco(b"IDAT", zlib.compress(cru, 6)) + bloco(b"IEND", b""))


def grava_import(caminho_png, normal):
    rel = "res://" + os.path.relpath(caminho_png, PROJETO).replace("\\", "/")
    with open(caminho_png + ".import", "w", encoding="utf-8") as f:
        f.write('[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[deps]\n\nsource_file="%s"\n\n'
                '[params]\n\ncompress/mode=2\ncompress/high_quality=false\ncompress/lossy_quality=0.7\n'
                'compress/normal_map=%d\ncompress/channel_pack=0\nmipmaps/generate=true\nmipmaps/limit=-1\n'
                'roughness/mode=0\nprocess/fix_alpha_border=true\nprocess/premult_alpha=false\n'
                'process/normal_map_invert_y=false\nprocess/size_limit=0\ndetect_3d/compress_to=0\n'
                % (rel, 1 if normal else 2))


def smooth(t):
    return t * t * (3 - 2 * t)


def sstep(a, b, x):
    return smooth(np.clip((x - a) / (b - a), 0, 1))


def grade(n):
    v, u = np.mgrid[0:n, 0:n].astype(F)
    return (u + 0.5) / n, (v + 0.5) / n


def ruido(u, v, gx, gy, seed):
    """Ruído de valor PERIÓDICO (período 1 em u e v), gx x gy células."""
    r = np.random.default_rng(seed).random((gy, gx)).astype(F)
    x = (u % 1.0) * gx
    y = (v % 1.0) * gy
    x0 = np.floor(x).astype(np.int32)
    y0 = np.floor(y).astype(np.int32)
    fx = smooth(x - x0)
    fy = smooth(y - y0)
    x0 %= gx
    y0 %= gy
    x1 = (x0 + 1) % gx
    y1 = (y0 + 1) % gy
    a = r[y0, x0] * (1 - fx) + r[y0, x1] * fx
    b = r[y1, x0] * (1 - fx) + r[y1, x1] * fx
    return a * (1 - fy) + b * fy


def fbm(u, v, g, oitavas, seed, ganho=0.5, gy=None):
    """fBm: cada oitava com o dobro da frequência e `ganho` da amplitude. Resultado ~0..1."""
    gy = gy or g
    s = np.zeros_like(u)
    amp, tot = 1.0, 0.0
    for o in range(oitavas):
        s += amp * ruido(u, v, g << o, gy << o, seed + 17 * o)
        tot += amp
        amp *= ganho
    return s / tot


def voronoi(u, v, cx, cy, seed, jitter=0.9):
    """Voronoi PERIÓDICO (Worley). Devolve F1, F2 (em unidades de célula) e o id da célula."""
    rng = np.random.default_rng(seed)
    jit = (0.5 + (rng.random((cy, cx, 2)) - 0.5) * jitter).astype(F)
    x = (u % 1.0) * cx
    y = (v % 1.0) * cy
    ix = np.floor(x).astype(np.int32)
    iy = np.floor(y).astype(np.int32)
    f1 = np.full(u.shape, 9.0, F)
    f2 = np.full(u.shape, 9.0, F)
    ide = np.zeros(u.shape, np.int32)
    for dy in (-1, 0, 1):
        for dx in (-1, 0, 1):
            nx = ix + dx
            ny = iy + dy
            wx = nx % cx
            wy = ny % cy
            px = nx + jit[wy, wx, 0]
            py = ny + jit[wy, wx, 1]
            d = np.sqrt((px - x) ** 2 + (py - y) ** 2)
            menor = d < f1
            f2 = np.where(menor, f1, np.minimum(f2, d))
            ide = np.where(menor, wy * cx + wx, ide)
            f1 = np.where(menor, d, f1)
    return f1, f2, ide


def acaso(ide, seed):
    """Um número 0..1 fixo por id inteiro (cada pedra tem o seu)."""
    x = np.sin((ide.astype(np.float64) + seed * 7.13) * 12.9898) * 43758.5453
    return (x - np.floor(x)).astype(F)


def desfoca(img, sigma_px):
    """Gaussiano PERIÓDICO pela FFT: não cria borda."""
    n, m = img.shape
    fy = np.fft.fftfreq(n)[:, None]
    fx = np.fft.fftfreq(m)[None, :]
    k = np.exp(-2 * (math.pi ** 2) * (sigma_px ** 2) * (fx ** 2 + fy ** 2))
    return np.real(np.fft.ifft2(np.fft.fft2(img) * k)).astype(F)


def normal_de(h, metros_por_px, forca=1.0):
    """Normal OpenGL (verde = para CIMA da imagem) a partir da altura em metros."""
    gx = (np.roll(h, -1, 1) - np.roll(h, 1, 1)) / (2 * metros_por_px)
    gy = (np.roll(h, 1, 0) - np.roll(h, -1, 0)) / (2 * metros_por_px)   # linha de cima menos a de baixo
    n = np.stack([-gx * forca, -gy * forca, np.ones_like(h)], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    return n * 0.5 + 0.5


def oclusao(h, metros_por_px, raio_m=0.06, forca=14.0):
    """Quanto o ponto está ABAIXO da média da vizinhança: junta e fresta escurecem."""
    media = desfoca(h, raio_m / metros_por_px)
    largo = desfoca(h, 3 * raio_m / metros_por_px)
    return np.clip(1.0 - forca * np.maximum(media - h, 0) - 0.5 * forca * np.maximum(largo - h, 0), 0.25, 1.0)


def cor(c):
    return np.array(c, F)


# ---------------------------------------------------------------- assentamentos
def fiadas(u, v, ladrilho, n_fiadas, cmin, cmax, seed, torto=0.004):
    """ASSENTAMENTO COM AMARRAÇÃO: fiadas horizontais de altura levemente variável; em cada fiada as
    pedras têm comprimento sorteado entre cmin e cmax (m) e a fiada começa num deslocamento próprio,
    então as juntas verticais nunca se alinham entre fiadas vizinhas. A grade passa por um domain warp
    fraco (pedra cortada à mão não é régua). Devolve distância à borda da pedra (m), id e a posição
    relativa dentro da pedra (0..1 em x e y), para a almofada e a inclinação de cada peça."""
    rng = np.random.default_rng(seed)
    uu = (u + (fbm(u, v, 3, 3, seed + 1) - 0.5) * torto * 1.5) % 1.0
    vv = (v + (fbm(u, v, 3, 3, seed + 2) - 0.5) * torto) % 1.0
    alt = rng.uniform(0.7, 1.3, n_fiadas)
    yb = np.concatenate([[0.0], np.cumsum(alt) / alt.sum()])
    linha = np.clip(np.searchsorted(yb, vv, side="right") - 1, 0, n_fiadas - 1)
    borda = np.zeros(u.shape, F)
    ide = np.zeros(u.shape, np.int32)
    rx = np.zeros(u.shape, F)
    ry = np.zeros(u.shape, F)
    for r in range(n_fiadas):
        m = linha == r
        L = []
        tot = 0.0
        while tot < 1.0:
            l = rng.uniform(cmin, cmax) / ladrilho
            L.append(l)
            tot += l
        L = np.array(L) / tot
        br = np.cumsum(L)
        off = rng.random()
        x = (uu[m] - off) % 1.0
        i = np.minimum(np.searchsorted(br, x, side="right"), len(br) - 1)
        esq = np.where(i > 0, br[np.maximum(i - 1, 0)], 0.0)
        dir_ = br[i]
        y = vv[m]
        dx = np.minimum(x - esq, dir_ - x) * ladrilho
        dy = np.minimum(y - yb[r], yb[r + 1] - y) * ladrilho
        borda[m] = np.minimum(dx, dy)
        ide[m] = r * 1000 + i
        rx[m] = (x - esq) / (dir_ - esq)
        ry[m] = (y - yb[r]) / (yb[r + 1] - yb[r])
    return borda, ide, rx, ry


def pedra_lavrada(n, ladrilho, nf, cmin, cmax, seed, base, junta_c, junta=0.014, bisel=0.035,
                  almofada=0.010, lasca=0.5, variacao=0.16, grao=0.5, marcas=0.0, rug=0.80, ferrugem=0.0,
                  rachas=0.22, cavas=0.0):
    """Silhar / cantaria / lajeado: pedra aparelhada em fiadas."""
    u, v = grade(n)
    mpp = ladrilho / n
    borda, ide, rx, ry = fiadas(u, v, ladrilho, nf, cmin, cmax, seed)
    ra = acaso(ide, seed)
    rb = acaso(ide, seed + 3)
    rc = acaso(ide, seed + 5)
    # BISEL LASCADO: a largura do chanfro varia com um ruído fino, então a quina da pedra sai comida
    # em uns pontos e viva em outros — é o que lê como pedra velha e não como azulejo.
    ruido_borda = fbm(u, v, 24, 3, seed + 7)
    # A borda em si também é comida: a distância até a junta passa por um ruído, e a pedra perde
    # a quina reta de régua (sem isto o silhar lê como tijolo).
    borda = borda + (fbm(u, v, 18, 4, seed + 19) - 0.5) * 0.045 * lasca + (ruido_borda - 0.5) * 0.012
    bw = bisel * (0.5 + 1.6 * lasca * ruido_borda)
    perfil = sstep(junta * 0.5, junta * 0.5 + bw, borda)
    # ALMOFADA (a face levemente abaulada) e INCLINAÇÃO de cada peça mal assentada
    cx = rx - 0.5
    cy = ry - 0.5
    alm = almofada * (1 - (cx * 2) ** 2) * (1 - (cy * 2) ** 2) * (0.5 + ra)
    incl = 0.006 * ((rb - 0.5) * cx + (rc - 0.5) * cy)
    rug_m = (fbm(u, v, 40, 4, seed + 11) - 0.5) * 0.004 + (fbm(u, v, 160, 2, seed + 12) - 0.5) * 0.0015
    # rachaduras (ridged Voronoi) só em algumas pedras
    f1, f2, _ = voronoi(u, v, 7, 7, seed + 13)
    racha = (1 - sstep(0.0, 0.035, f2 - f1)) * (acaso(ide, seed + 9) < rachas)
    face = 0.010 + alm + incl + rug_m - racha * 0.006
    cava = np.zeros_like(u)
    if cavas > 0:
        # ALVÉOLOS: a pedra exposta ao tempo perde grão em covas rasas (Worley pequeno, limiar
        # modulado por fBm: as covas se juntam em umas pedras e faltam em outras)
        g1, _, _ = voronoi(u, v, 46, 46, seed + 21, 1.0)
        zona = sstep(0.45, 0.75, fbm(u, v, 6, 3, seed + 22) + (ra - 0.5) * 0.5)
        cava = (1 - sstep(0.06, 0.22, g1)) * zona * cavas
        face = face - cava * 0.006
    if marcas > 0:   # marcas de ferramenta: estrias finas em diagonal, só na face lavrada
        face += marcas * 0.0012 * np.sin((u * 1.0 + v * 0.35) * n * 0.9 + ra * 30)
    argamassa = -0.008 + (fbm(u, v, 64, 3, seed + 14) - 0.5) * 0.004
    h = perfil * face + (1 - perfil) * argamassa
    # COR: tom por peça, grão mineral (pintas claras e escuras do granito), manchas largas de fBm
    tom = 1 + variacao * (ra - 0.5) * 2
    matiz = np.stack([1 + 0.04 * (rb - 0.5), np.ones_like(rb), 1 - 0.05 * (rb - 0.5)], -1)
    pinta = ruido(u, v, n // 3, n // 3, seed + 15)
    pintas = 1 - grao * 0.16 * sstep(0.78, 0.9, pinta) + grao * 0.08 * (1 - sstep(0.1, 0.22, pinta))
    mosqueado = 0.86 + 0.28 * fbm(u, v, 28, 4, seed + 20)
    mancha = (0.78 + 0.44 * fbm(u, v, 5, 5, seed + 16)) * mosqueado
    c = base[None, None, :] * (tom * pintas * mancha)[..., None] * matiz
    # quina gasta clareia; dentro da racha escurece
    gasto = sstep(0.15, 0.6, perfil) * (1 - sstep(0.6, 1.0, perfil))
    c *= (1 + 0.10 * gasto - 0.35 * racha - 0.08 * cava)[..., None]
    jc = junta_c[None, None, :] * (0.85 + 0.3 * fbm(u, v, 30, 3, seed + 17))[..., None]
    # a COR da argamassa só vai na fenda; o bisel continua sendo pedra (escurece um pouco, o resto
    # é relevo e AO) — bisel largo pintado de junta é o que faz o silhar ler como tijolo
    p_cor = sstep(junta * 0.5, junta * 0.5 + 0.008, borda)
    c *= (0.82 + 0.18 * perfil)[..., None]
    c = c * p_cor[..., None] + jc * (1 - p_cor[..., None])
    if ferrugem > 0:
        c *= 1 - ferrugem * 0.0
    ao = oclusao(h, mpp)
    r = np.clip(rug + 0.12 * (fbm(u, v, 12, 3, seed + 18) - 0.5) + 0.12 * (1 - perfil), 0, 1)
    return c, h, ao, r, mpp


def pedra_bruta(n, ladrilho, cx, cy, seed, base, junta_c, variacao=0.28, junta=0.022, abaulado=0.035):
    """Alvenaria de pedra bruta (ou calçada): Voronoi PERIÓDICO esticado na horizontal, que dá as
    fiadas irregulares de pedra de mão. A junta sai de F2−F1 (zero exatamente na fronteira entre
    duas células) e a pedra se abaula do centro para a borda."""
    u, v = grade(n)
    mpp = ladrilho / n
    wu = u + (fbm(u, v, 4, 3, seed + 1) - 0.5) * 0.03
    wv = v + (fbm(u, v, 4, 3, seed + 2) - 0.5) * 0.03
    f1, f2, ide = voronoi(wu, wv, cx, cy, seed, 0.85)
    cel = ladrilho / math.sqrt(cx * cy)
    borda = (f2 - f1) * 0.5 * cel                   # metros até a fronteira
    ra = acaso(ide, seed)
    perfil = sstep(junta * 0.5, junta * 0.5 + 0.05 * (0.6 + ra), borda)
    bolha = np.sqrt(np.clip(borda / (0.25 * cel + 1e-4), 0, 1))
    rug_m = (fbm(u, v, 48, 4, seed + 5) - 0.5) * 0.008
    h = perfil * (abaulado * bolha * (0.6 + 0.8 * ra) + rug_m) + (1 - perfil) * (-0.012 + rug_m * 0.5)
    tom = 1 + variacao * (ra - 0.5) * 2
    rb = acaso(ide, seed + 4)
    matiz = np.stack([1 + 0.10 * (rb - 0.5), np.ones_like(rb), 1 - 0.10 * (rb - 0.5)], -1)
    mancha = 0.78 + 0.44 * fbm(u, v, 6, 5, seed + 6)
    c = base[None, None, :] * (tom * mancha)[..., None] * matiz
    jc = junta_c[None, None, :] * (0.8 + 0.4 * fbm(u, v, 40, 3, seed + 7))[..., None]
    c = c * perfil[..., None] + jc * (1 - perfil[..., None])
    ao = oclusao(h, mpp, 0.05, 10.0)
    r = np.clip(0.86 + 0.1 * (fbm(u, v, 16, 3, seed + 8) - 0.5) + 0.08 * (1 - perfil), 0, 1)
    return c, h, ao, r, mpp


# ---------------------------------------------------------------- materiais
def silhar(n=1024):
    # granito em fiadas de ~40 cm, pedras de 55 cm a 1,4 m: o núcleo românico do castelo
    # (pedras gastas: quina comida, bisel largo, alvéolos; quase sem racha — racha em toda pedra
    #  lê como azulejo trincado; a junta escura e funda é o que separa silhar de bloco de concreto)
    return pedra_lavrada(n, 4.0, 8, 0.7, 1.8, 101, cor((0.42, 0.41, 0.395)), cor((0.33, 0.32, 0.30)),
                         grao=0.8, variacao=0.10, lasca=1.3, junta=0.010, bisel=0.06, almofada=0.016,
                         rachas=0.06, cavas=1.0)


def cantaria(n=1024):
    # calcário de cantaria fina (a fase gótica): blocos grandes, juntas finas, marcas de ferramenta
    return pedra_lavrada(n, 3.0, 6, 0.8, 1.6, 202, cor((0.56, 0.52, 0.45)), cor((0.44, 0.41, 0.36)),
                         junta=0.008, bisel=0.02, almofada=0.004, lasca=0.4, variacao=0.08, grao=0.15,
                         marcas=1.0, rug=0.74, rachas=0.07)


def lajeado(n=1024):
    # lajes de piso: retangulares, grandes, gastas e quase planas
    return pedra_lavrada(n, 4.0, 6, 0.6, 1.3, 303, cor((0.38, 0.37, 0.35)), cor((0.24, 0.23, 0.21)),
                         junta=0.012, bisel=0.05, almofada=0.003, lasca=0.9, variacao=0.18, grao=0.5, rug=0.70)


def alvenaria(n=1024):
    # pedra de mão em fiadas tortas: masmorra, serviço, fundações
    return pedra_bruta(n, 3.0, 7, 12, 404, cor((0.36, 0.345, 0.32)), cor((0.17, 0.16, 0.145)))


def calcada(n=1024):
    # calçada de pátio: seixos e pedras de rua quase isotrópicos
    c, h, ao, r, mpp = pedra_bruta(n, 3.0, 14, 14, 505, cor((0.37, 0.355, 0.33)), cor((0.20, 0.17, 0.13)),
                                   variacao=0.32, junta=0.03, abaulado=0.03)
    return c, h, ao, r, mpp


def terra(n=1024):
    u, v = grade(n)
    lad = 3.0
    mpp = lad / n
    base = fbm(u, v, 6, 6, 606)
    f1, f2, ide = voronoi(u, v, 46, 46, 607)
    ra = acaso(ide, 607)
    seixo = (f1 < 0.22 + 0.25 * ra) * (ra < 0.45)
    bolinha = np.sqrt(np.clip(1 - f1 / (0.22 + 0.25 * ra), 0, 1)) * seixo
    h = (base - 0.5) * 0.05 + bolinha * 0.012 + (fbm(u, v, 64, 3, 608) - 0.5) * 0.004
    c = cor((0.27, 0.225, 0.17))[None, None, :] * (0.75 + 0.5 * base)[..., None]
    pedra = cor((0.36, 0.35, 0.33))[None, None, :] * (0.8 + 0.4 * ra)[..., None]
    c = c * (1 - seixo[..., None]) + pedra * seixo[..., None]
    ao = oclusao(h, mpp, 0.05, 8.0)
    r = np.clip(0.93 - 0.1 * seixo, 0, 1)
    return c, h, ao, r, mpp


def reboco(n=1024):
    """Reboco caído: a massa cobre a alvenaria e despenca em placas. A máscara é um fBm com limiar,
    mas o limiar passa por domain warping para a placa não sair redonda."""
    cb, hb, aob, rb_, mpp = pedra_bruta(n, 3.0, 7, 12, 707, cor((0.40, 0.38, 0.34)), cor((0.28, 0.27, 0.24)))
    u, v = grade(n)
    wu = u + (fbm(u, v, 4, 4, 708) - 0.5) * 0.12
    wv = v + (fbm(u, v, 4, 4, 709) - 0.5) * 0.12
    m = fbm(wu, wv, 4, 5, 710)
    # ~12 % caído: a placa sai onde o fBm é baixo; a racha (ridged Voronoi) só aparece em zonas
    # (outro fBm), e mais perto da borda da placa caída — o reboco trinca antes de cair
    massa = sstep(0.285, 0.31, m)
    f1, f2, _ = voronoi(u, v, 9, 9, 711)
    zona = sstep(0.55, 0.72, fbm(u, v, 3, 3, 714) + (0.45 - m) * 0.8)
    racha = (1 - sstep(0.0, 0.010, f2 - f1)) * zona
    hp = 0.014 + (fbm(u, v, 30, 4, 712) - 0.5) * 0.003 - racha * 0.004
    h = massa * hp + (1 - massa) * hb
    cp = cor((0.50, 0.47, 0.41))[None, None, :] * (0.82 + 0.3 * fbm(u, v, 8, 5, 713))[..., None]
    cp *= (1 - 0.45 * racha)[..., None]
    c = cp * massa[..., None] + cb * (1 - massa[..., None])
    ao = oclusao(h, mpp)
    r = np.clip(massa * 0.9 + (1 - massa) * rb_, 0, 1)
    return c, h, ao, r, mpp


def madeira(n=512):
    """Tábuas e vigas: veio ao longo de U, tábuas de 25 cm em V, nós escuros."""
    u, v = grade(n)
    lad = 2.0
    mpp = lad / n
    tabuas = 8
    t = (v * tabuas) % 1.0
    idt = np.floor(v * tabuas).astype(np.int32)
    ra = acaso(idt, 801)
    junta = 1 - sstep(0.0, 0.04, np.minimum(t, 1 - t))
    w = fbm(u, v, 3, 3, 802, gy=12) * 6.0
    veio = 0.5 + 0.5 * np.sin((v * tabuas * 9.0 + w + ra * 10) * math.pi * 2)
    fibra = fbm(u, v, 2, 3, 803, gy=96)
    h = (veio * 0.002 + fibra * 0.002) * (1 - junta) - junta * 0.006
    tom = (0.7 + 0.25 * veio + 0.25 * (ra - 0.5) + 0.2 * (fibra - 0.5))
    c = cor((0.24, 0.17, 0.11))[None, None, :] * tom[..., None]
    c *= (1 - 0.6 * junta)[..., None]
    ao = oclusao(h, mpp, 0.02, 10.0)
    r = np.clip(0.82 + 0.1 * fibra, 0, 1)
    return c, h, ao, r, mpp


def ardosia(n=1024):
    """Ardósia em escamas: fiadas de 22 cm, placas desencontradas. Cada placa é mais grossa na borda
    de baixo (é onde ela se sobrepõe à de baixo), então o relevo é uma rampa por fiada."""
    u, v = grade(n)
    lad = 2.0
    mpp = lad / n
    borda, ide, rx, ry = fiadas(u, v, lad, 9, 0.22, 0.36, 901, torto=0.002)
    ra = acaso(ide, 901)
    lasca = fbm(u, v, 30, 3, 902)
    pe = sstep(0.0, 0.012 + 0.02 * lasca, borda)
    h = (ry * 0.010 + 0.004 * (ra - 0.5)) * pe - (1 - pe) * 0.004
    c = cor((0.17, 0.18, 0.20))[None, None, :] * (0.75 + 0.5 * ra)[..., None] * (0.85 + 0.3 * lasca)[..., None]
    liquen = (fbm(u, v, 12, 4, 903) > 0.68) * (ra > 0.5)
    c = c * (1 - liquen[..., None] * 0.6) + cor((0.36, 0.38, 0.27))[None, None, :] * liquen[..., None] * 0.6
    ao = oclusao(h, mpp, 0.03, 12.0)
    r = np.clip(0.62 + 0.2 * lasca, 0, 1)
    return c, h, ao, r, mpp


def ferro(n=512):
    u, v = grade(n)
    mpp = 1.0 / n
    f = fbm(u, v, 6, 6, 1001)
    ferrugem = sstep(0.45, 0.65, f)
    h = (fbm(u, v, 40, 3, 1002) - 0.5) * 0.002 + ferrugem * 0.0015
    c = cor((0.09, 0.09, 0.095))[None, None, :] * (1 - ferrugem[..., None]) \
        + cor((0.26, 0.13, 0.06))[None, None, :] * ferrugem[..., None] * (0.7 + 0.5 * f[..., None])
    ao = oclusao(h, mpp, 0.01, 6.0)
    r = np.clip(0.55 + 0.4 * ferrugem, 0, 1)
    return c, h, ao, r, mpp


def clima(n=512, colonia=None):
    """A folha de ENVELHECIMENTO, uma só para o castelo inteiro (4 m de lado no mundo):
       R  escorrido de chuva: faixas VERTICAIS — cada coluna sorteia força e comprimento
       G  sujeira em várias escalas (fBm com domain warping)
       B  colônia de musgo/líquen (reação-difusão de Gray-Scott, ver gray_scott)
       A  rachadura (ridged Voronoi: 1 − F2−F1 afinado)"""
    u, v = grade(n)
    coluna = ruido(u, np.zeros_like(v), n // 4, 1, 1101)
    forca = sstep(0.45, 0.85, coluna)
    comprimento = fbm(u * 1.0, v, n // 8, 2, 1102, gy=3)
    escorr = forca * sstep(0.25, 0.75, comprimento) * (0.6 + 0.4 * ruido(u, v, n // 2, 8, 1103))
    wu = u + (fbm(u, v, 3, 3, 1104) - 0.5) * 0.2
    wv = v + (fbm(u, v, 3, 3, 1105) - 0.5) * 0.2
    suj = fbm(wu, wv, 4, 6, 1106)
    musgo = colonia if colonia is not None else gray_scott(n)
    f1, f2, _ = voronoi(u, v, 6, 6, 1107)
    racha = (1 - sstep(0.0, 0.02, f2 - f1)) * sstep(0.55, 0.7, fbm(u, v, 5, 3, 1108))
    return np.stack([escorr, suj, musgo, racha], -1)


def gray_scott(n=512, passos=4000, f=0.0367, k=0.0649, semente=1201):
    """Reação-difusão de Gray-Scott (forma de Karl Sims, laplaciano 3x3 periódico). O corpo da
    colônia é 1 − A: manchas com borda de coisa que cresceu, não ruído. Roda em 256 e amplia."""
    m = 256
    rng = np.random.default_rng(semente)
    A = np.ones((m, m), F)
    B = np.zeros((m, m), F)
    for _ in range(90):
        y, x = rng.integers(0, m, 2)
        B[max(0, y - 3):y + 3, max(0, x - 3):x + 3] = 1.0
    def lap(Z):
        return (-Z + 0.2 * (np.roll(Z, 1, 0) + np.roll(Z, -1, 0) + np.roll(Z, 1, 1) + np.roll(Z, -1, 1))
                + 0.05 * (np.roll(np.roll(Z, 1, 0), 1, 1) + np.roll(np.roll(Z, 1, 0), -1, 1)
                          + np.roll(np.roll(Z, -1, 0), 1, 1) + np.roll(np.roll(Z, -1, 0), -1, 1)))
    for _ in range(passos):
        abb = A * B * B
        A += 1.0 * lap(A) - abb + f * (1 - A)
        B += 0.5 * lap(B) + abb - (k + f) * B
    corpo = np.clip(1 - A, 0, 1)
    corpo = (corpo - corpo.min()) / (corpo.max() - corpo.min() + 1e-6)
    # ampliação periódica bilinear até n
    u, v = grade(n)
    x = u * m - 0.5
    y = v * m - 0.5
    x0 = np.floor(x).astype(int)
    y0 = np.floor(y).astype(int)
    fx = x - x0
    fy = y - y0
    x0 %= m
    y0 %= m
    x1 = (x0 + 1) % m
    y1 = (y0 + 1) % m
    a = corpo[y0, x0] * (1 - fx) + corpo[y0, x1] * fx
    b = corpo[y1, x0] * (1 - fx) + corpo[y1, x1] * fx
    return desfoca((a * (1 - fy) + b * fy).astype(F), 1.2)


MATERIAIS = {
    "silhar": silhar, "cantaria": cantaria, "lajeado": lajeado, "alvenaria": alvenaria,
    "calcada": calcada, "terra": terra, "reboco": reboco, "madeira": madeira, "ardosia": ardosia,
    "ferro": ferro,
}
# Relevo do normal map: multiplicador da derivada da altura (1 = fiel ao relevo em metros)
FORCA_NORMAL = {"silhar": 1.6, "cantaria": 1.3, "lajeado": 1.2, "alvenaria": 1.4, "calcada": 1.3,
                "terra": 1.0, "reboco": 1.4, "madeira": 1.0, "ardosia": 1.5, "ferro": 0.8}


def gerar(nomes=None):
    os.makedirs(SAIDA, exist_ok=True)
    feitos = []
    for nome, fn in MATERIAIS.items():
        if nomes and nome not in nomes:
            continue
        t0 = time.time()
        c, h, ao, r, mpp = fn()
        nor = normal_de(h, mpp, FORCA_NORMAL.get(nome, 1.0))
        hn = (h - h.min()) / (h.max() - h.min() + 1e-6)
        orm = np.stack([ao, r, hn], -1)
        for suf, img, normal in (("cor", c, False), ("nor", nor, True), ("orm", orm, False)):
            p = os.path.join(SAIDA, "%s_%s.png" % (nome, suf))
            grava_png(p, img)
            grava_import(p, normal)
        feitos.append("%s %dpx %.1fs" % (nome, c.shape[0], time.time() - t0))
    if not nomes or "clima" in nomes:
        t0 = time.time()
        p = os.path.join(SAIDA, "clima.png")
        grava_png(p, clima())
        grava_import(p, False)
        feitos.append("clima %.1fs" % (time.time() - t0))
    return feitos


if __name__ == "__main__" or "bpy" in globals() or True:
    _NOMES = globals().get("SO_ESTES")
    print("\n".join(gerar(_NOMES)))
