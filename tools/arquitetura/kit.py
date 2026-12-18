# KIT ARQUITETÔNICO — a biblioteca de módulos paramétricos do castelo.
#
# Cada função aqui é um MÓDULO: recebe medidas (largura, altura, espessura, raio, número de
# segmentos, desgaste) e escreve geometria num acumulador `Malha`. Não há modelagem à mão: toda
# forma sai de uma fórmula (ver o cabeçalho de cada módulo). castelo.py usa o kit para montar os 41
# compartimentos; kit_amostras() monta uma peça de cada para olhar e exportar avulsa.
#
# COORDENADAS: tudo é escrito em coordenadas da GODOT (Y para cima, metros). A conversão para o
# Blender (Z para cima) acontece só na hora de criar a malha, em `para_blender`, e é uma rotação
# pura: o sentido das faces se conserva.
#
# SENTIDO DAS FACES: toda face é passada com a normal que ela DEVE ter, e `face()` inverte a ordem
# dos vértices se for preciso. É mais robusto que acertar o winding de cabeça em cada módulo.
#
# COR DE VÉRTICE (o shader shaders/arquitetura.gdshader lê assim):
#   R  oclusão de forma: 1 aberto, menor em reentrâncias (pé de coluna, fundo de nicho, sob cornija)
#   G  limpeza: 1 limpo, 0 sujo (canto de chão, base de parede)
#   B  desgaste por uso/tempo: 0 intacto, 1 gasto (centro de degrau, topo de merlão, soleira)
#   A  altura acima do chão daquele ponto ÷ 9 m (o shader sobe a umidade e o musgo do pé)
import math

ALTURA_REF = 9.0


def v3(x, y, z):
    return (float(x), float(y), float(z))


def sub(a, b):
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def add(a, b):
    return (a[0] + b[0], a[1] + b[1], a[2] + b[2])


def mul(a, k):
    return (a[0] * k, a[1] * k, a[2] * k)


def dot(a, b):
    return a[0] * b[0] + a[1] * b[1] + a[2] * b[2]


def cross(a, b):
    return (a[1] * b[2] - a[2] * b[1], a[2] * b[0] - a[0] * b[2], a[0] * b[1] - a[1] * b[0])


def norm(a):
    l = math.sqrt(dot(a, a)) or 1.0
    return (a[0] / l, a[1] / l, a[2] / l)


def lerp(a, b, t):
    return a + (b - a) * t


UP = (0.0, 1.0, 0.0)


class Malha:
    """Acumulador de geometria de UM material. `chao` é a função (x, z, y) -> cota do chão ali,
    usada no canal A da cor de vértice."""

    def __init__(self, chao=None):
        self.v = []
        self.f = []
        self.c = []
        self.suave = []
        self.chao = chao or (lambda x, z, y: 0.0)
        self.r = 1.0     # cor "corrente" (os módulos trocam antes de escrever)
        self.g = 1.0
        self.b = 0.0

    def ponto(self, p, r=None, g=None, b=None):
        h = (p[1] - self.chao(p[0], p[2], p[1])) / ALTURA_REF
        self.v.append(p)
        self.c.append((self.r if r is None else r, self.g if g is None else g,
                       self.b if b is None else b, min(1.0, max(0.0, h))))
        return len(self.v) - 1

    def face(self, pts, n, suave=False, cores=None):
        """Polígono convexo com normal desejada n (vértices próprios: sombreamento plano)."""
        if len(pts) < 3:
            return
        e = cross(sub(pts[1], pts[0]), sub(pts[2], pts[0]))
        if dot(e, e) < 1e-14 and len(pts) > 3:
            e = cross(sub(pts[2], pts[0]), sub(pts[3], pts[0]))
        if dot(e, n) < 0:
            pts = list(reversed(pts))
            if cores:
                cores = list(reversed(cores))
        ids = [self.ponto(p, *(cores[i] if cores else (None, None, None))) for i, p in enumerate(pts)]
        self.f.append(ids)
        self.suave.append(suave)

    def grade(self, linhas, n_fn, suave=True, cores=None):
        """Faixa de quadriláteros com vértices COMPARTILHADOS (sombreamento suave): linhas[i][j].
        n_fn(p) dá a normal desejada num ponto (para orientar cada quad)."""
        ids = []
        for i, linha in enumerate(linhas):
            ids.append([self.ponto(p, *(cores[i][j] if cores else (None, None, None)))
                        for j, p in enumerate(linha)])
        for i in range(len(linhas) - 1):
            for j in range(len(linhas[i]) - 1):
                a, b, c, d = ids[i][j], ids[i][j + 1], ids[i + 1][j + 1], ids[i + 1][j]
                pa, pb, pc = self.v[a], self.v[b], self.v[c]
                quad = [a, b, c, d]
                # quad degenerado (linha que converge num ponto) vira triângulo
                if self.v[a] == self.v[b]:
                    quad = [a, c, d]
                elif self.v[c] == self.v[d]:
                    quad = [a, b, c]
                pts = [self.v[k] for k in quad]
                e = cross(sub(pts[1], pts[0]), sub(pts[2], pts[0]))
                centro = mul(add(add(pts[0], pts[1]), pts[2]), 1.0 / 3.0)
                if dot(e, n_fn(centro)) < 0:
                    quad = list(reversed(quad))
                self.f.append(quad)
                self.suave.append(suave)

    def tris(self):
        return sum(len(f) - 2 for f in self.f)


# ======================================================================== primitivas
def caixa(m, centro, tam, giro=0.0, topo_b=None, base_g=None):
    """Caixa orientada (giro em Y, radianos). 6 faces planas. `topo_b`: desgaste no topo;
    `base_g`: sujeira na base."""
    cx, cy, cz = centro
    hx, hy, hz = tam[0] * 0.5, tam[1] * 0.5, tam[2] * 0.5
    co, si = math.cos(giro), math.sin(giro)

    def P(x, y, z):
        return (cx + x * co + z * si, cy + y, cz - x * si + z * co)

    def N(x, y, z):
        return (x * co + z * si, y, -x * si + z * co)
    for eixo in range(3):
        for lado in (-1, 1):
            n = [0, 0, 0]
            n[eixo] = lado
            u = [0, 0, 0]
            w = [0, 0, 0]
            u[(eixo + 1) % 3] = 1
            w[(eixo + 2) % 3] = 1
            h = (hx, hy, hz)
            pts = []
            cores = []
            for a, b in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                q = [n[k] * h[k] + u[k] * a * h[k] + w[k] * b * h[k] for k in range(3)]
                pts.append(P(*q))
                yb = q[1] > 0
                cores.append((None, (base_g if (base_g is not None and not yb) else None),
                               (topo_b if (topo_b is not None and yb) else None)))
            m.face(pts, N(*n), cores=cores)


def prisma(m, perfil, ini, fim, lateral, tampas=True, suave=False):
    """EXTRUSÃO de um perfil 2D ao longo de um segmento reto: é como se faz cornija, embasamento,
    cordão e parapeito. perfil = [(w, y)]: w para FORA da face (ao longo de `lateral`), y para cima,
    ambos relativos à reta ini->fim (que corre na base da face). Perfil em sentido anti-horário."""
    d = norm(sub(fim, ini))
    lat = norm(lateral)
    secoes = []
    for base in (ini, fim):
        secoes.append([add(add(base, mul(lat, w)), (0.0, y, 0.0)) for (w, y) in perfil])
    k = len(perfil)
    cen = (sum(p[0] for p in perfil) / k, sum(p[1] for p in perfil) / k)
    for i in range(k):
        j = (i + 1) % k
        a0, b0 = secoes[0][i], secoes[0][j]
        a1, b1 = secoes[1][i], secoes[1][j]
        # normal da aresta do perfil, apontando para fora do centro do perfil
        mw = (perfil[i][0] + perfil[j][0]) * 0.5 - cen[0]
        my = (perfil[i][1] + perfil[j][1]) * 0.5 - cen[1]
        tw = perfil[j][0] - perfil[i][0]
        ty = perfil[j][1] - perfil[i][1]
        nw, ny = ty, -tw
        if nw * mw + ny * my < 0:
            nw, ny = -nw, -ny
        # A aresta do perfil que fica DEITADA na face (w = 0 nas duas pontas) e olha para dentro da
        # parede está enterrada: não se vê, pesa e briga com a face de trás da peça vizinha.
        if abs(perfil[i][0]) < 1e-6 and abs(perfil[j][0]) < 1e-6 and nw < 0:
            continue
        n = add(mul(lat, nw), (0.0, ny, 0.0))
        m.face([a0, b0, b1, a1], n, suave=suave)
    if tampas:
        m.face(secoes[0], mul(d, -1.0))
        m.face(secoes[1], d)


def varrer(m, caminho, perfil, cima=UP, fechar=False, suave=True):
    """Varre um perfil 2D (x lateral, y "para baixo/para fora") ao longo de uma polilinha 3D. É a
    NERVURA: o perfil de pedra que acompanha a aresta da abóbada. O plano do perfil é
    perpendicular à tangente; `cima` orienta qual lado do perfil aponta para fora da curva."""
    secoes = []
    for i, p in enumerate(caminho):
        a = caminho[max(i - 1, 0)]
        b = caminho[min(i + 1, len(caminho) - 1)]
        t = norm(sub(b, a))
        lado = norm(cross(t, cima))
        if dot(lado, lado) < 0.5:
            lado = norm(cross(t, (1.0, 0.0, 0.0)))
        baixo = norm(cross(lado, t))
        if dot(baixo, cima) > 0:
            baixo = mul(baixo, -1.0)
        secoes.append([add(p, add(mul(lado, x), mul(baixo, y))) for (x, y) in perfil])
    k = len(perfil)
    cen = (sum(p[0] for p in perfil) / k, sum(p[1] for p in perfil) / k)
    linhas = []
    for j in range(k + 1):
        linhas.append([secoes[i][j % k] for i in range(len(caminho))])
    for j in range(k):
        for i in range(len(caminho) - 1):
            a, b = linhas[j][i], linhas[j][i + 1]
            c, d = linhas[j + 1][i + 1], linhas[j + 1][i]
            meio = mul(add(add(a, b), add(c, d)), 0.25)
            eixo = mul(add(caminho[i], caminho[i + 1]), 0.5)
            m.face([a, b, c, d], sub(meio, eixo), suave=suave)


def cilindro(m, centro, raio, y0, y1, lados=10, raio_topo=None, tampa=True, suave=True, giro=0.0):
    """Tronco de cone/cilindro em coordenadas POLARES: x = r cos t, z = r sin t."""
    rt = raio if raio_topo is None else raio_topo
    a0 = [(centro[0] + raio * math.cos(giro + 2 * math.pi * i / lados), y0,
           centro[2] + raio * math.sin(giro + 2 * math.pi * i / lados)) for i in range(lados + 1)]
    a1 = [(centro[0] + rt * math.cos(giro + 2 * math.pi * i / lados), y1,
           centro[2] + rt * math.sin(giro + 2 * math.pi * i / lados)) for i in range(lados + 1)]
    m.grade([a0, a1], lambda p: (p[0] - centro[0], 0.0, p[2] - centro[2]), suave=suave)
    if tampa:
        m.face(a1[:-1], UP)


# ======================================================================== arcos
def perfil_arco(tipo, vao, flecha, n=12, agudo=1.55):
    """Curva do INTRADORSO de um arco de vão `vao`, da nascença esquerda à direita, como lista de
    (u, y) com y medido a partir da linha de nascença.
      romanico   semicírculo:  u = r cos t,  y = r sin t,  r = vão/2
      segmental  arco de círculo pela flecha f:  R = (v²/4 + f²) / 2f, centro abaixo da nascença
      ogival     dois arcos de raio R = agudo · vão/2, centros na linha de nascença deslocados
                 (u_c = ±(R − vão/2)); a ponta é a interseção deles. agudo = 1 dá o semicírculo,
                 2 dá o arco equilátero gótico."""
    h = vao * 0.5
    pts = []
    if tipo == "ogival":
        R = agudo * h
        for i in range(n + 1):
            u = -h + vao * i / n
            if u <= 0:
                uc = -h + R
            else:
                uc = h - R
            y = math.sqrt(max(R * R - (u - uc) ** 2, 0.0))
            pts.append((u, y))
        return pts
    if tipo == "segmental" and flecha < h - 1e-3:
        R = (h * h + flecha * flecha) / (2 * flecha)
        yc = flecha - R
        a0 = math.atan2(-yc, -h)
        a1 = math.atan2(-yc, h)
        for i in range(n + 1):
            a = a0 + (a1 - a0) * i / n
            pts.append((R * math.cos(a), yc + R * math.sin(a)))
        return pts
    for i in range(n + 1):
        t = math.pi - math.pi * i / n
        pts.append((h * math.cos(t), h * math.sin(t)))
    return pts


def flecha_de(tipo, vao, agudo=1.55):
    h = vao * 0.5
    if tipo == "ogival":
        return h * math.sqrt(2 * agudo - 1)
    return h


class Quadro:
    """Referencial de uma face/vão: origem, `u` ao longo da parede, `w` para fora da face, y para
    cima. Converte (u, y, w) local em ponto do mundo."""

    def __init__(self, origem, u, w):
        self.o = origem
        self.u = norm(u)
        self.w = norm(w)

    def p(self, u, y, w=0.0):
        return add(add(self.o, mul(self.u, u)), add((0.0, y, 0.0), mul(self.w, w)))

    def d(self, u, y, w):
        return add(add(mul(self.u, u), (0.0, y, 0.0)), mul(self.w, w))


def portal(mp, mt, q, vao, piso, nascenca, tipo, flecha, espessura, topo, aduelas=True,
           ombreiras=True, profundo=False):
    """PORTAL: fecha o vão da parede acima do arco e desenha o arco.
      mp  malha da parede (enchimento acima do arco e intradorso)
      mt  malha de cantaria (aduelas, impostas, ombreiras)
    q é o referencial no centro do vão, na linha da divisa (w = 0 no meio da espessura).
    As ADUELAS são distribuídas radialmente: cada uma é um setor do anel entre o intradorso e o
    extradorso, com uma fresta de 1 cm entre elas, e a do meio (o fecho) um pouco mais saliente."""
    curva = perfil_arco(tipo, vao, flecha, 14)
    e2 = espessura * 0.5
    y0 = nascenca
    # Enchimento: faixa entre o intradorso e o topo, frente e verso, e o intradorso (soffit)
    for lado in (-1, 1):
        linhas = [[q.p(u, y0 + y, lado * e2) for (u, y) in curva],
                  [q.p(u, topo, lado * e2) for (u, y) in curva]]
        mp.grade(linhas, lambda p, l=lado: q.d(0, 0, l), suave=False)
    soffit = [[q.p(u, y0 + y, -e2) for (u, y) in curva], [q.p(u, y0 + y, e2) for (u, y) in curva]]
    mp.r = 0.75
    mp.grade(soffit, lambda p: sub(q.p(0, y0, 0), p) if True else UP, suave=True)
    mp.r = 1.0
    # topo do enchimento (visto de cima, do adarve ou do telhado)
    mp.face([q.p(-vao / 2, topo, -e2), q.p(vao / 2, topo, -e2), q.p(vao / 2, topo, e2), q.p(-vao / 2, topo, e2)], UP)
    if aduelas:
        n_ad = max(7, int(round(len(curva) * 0.9)) | 1)
        prof = 0.55 if not profundo else 0.75
        sali = 0.07
        for lado in (-1, 1):
            for k in range(n_ad):
                t0 = k / n_ad + 0.004
                t1 = (k + 1) / n_ad - 0.004
                pts_in = []
                pts_out = []
                for t in (t0, (t0 + t1) / 2, t1):
                    u, y, nu, ny = _no_arco(curva, t)
                    fecho = 0.12 if k == n_ad // 2 else 0.0
                    pts_in.append((u, y))
                    pts_out.append((u + nu * (prof + fecho), y + ny * (prof + fecho)))
                s = sali + (0.03 if k == n_ad // 2 else 0.0)
                frente = [q.p(u, y0 + y, lado * (e2 + s)) for (u, y) in pts_in + list(reversed(pts_out))]
                tras = [q.p(u, y0 + y, lado * e2) for (u, y) in pts_in + list(reversed(pts_out))]
                mt.face(frente, q.d(0, 0, lado))
                n_ = len(frente)
                for i in range(n_):
                    j = (i + 1) % n_
                    a, b = frente[i], frente[j]
                    c, d = tras[j], tras[i]
                    meio = mul(add(a, b), 0.5)
                    cen = mul(add(frente[0], frente[n_ // 2]), 0.5)
                    mt.face([a, b, c, d], sub(meio, cen))
    if ombreiras:
        # OMBREIRAS EM DENTE: pedras de quina alternando comprida e curta, saindo 4 cm da face.
        # É o que diz "vão aparelhado" e não "buraco na parede".
        alt = 0.45
        k = 0
        y = piso
        while y < y0 - 0.05:
            h = min(alt, y0 - y)
            larg = 0.75 if k % 2 == 0 else 0.42
            for su in (-1, 1):
                for lado in (-1, 1):
                    u = su * (vao / 2 + larg / 2)
                    _bloco_face(mt, q, u, y + h / 2, lado * e2, larg, h - 0.012, 0.045, lado)
                    # a face de dentro do vão (o jambo) também é de cantaria
                _bloco_jambo(mt, q, su * vao / 2, y, h - 0.012, espessura, su)
            y += h
            k += 1
        for su in (-1, 1):
            for lado in (-1, 1):
                _bloco_face(mt, q, su * (vao / 2 + 0.35), y0 - 0.12, lado * e2, 0.9, 0.24, 0.09, lado)


def _bloco_face(m, q, u, y, w_face, larg, alt, sali, lado):
    c = q.p(u, y, w_face + lado * sali * 0.5)
    # caixa alinhada ao quadro: monta pelas 8 quinas
    hu, hy, hw = larg / 2, alt / 2, sali / 2
    _caixa_quadro(m, q, c, hu, hy, hw)


def _bloco_jambo(m, q, u_borda, y, h, espessura, su):
    # placa fina cobrindo o jambo (a face de dentro do vão), 2 cm para dentro do vão
    c = q.p(u_borda - su * 0.01, y + h / 2, 0)
    _caixa_quadro(m, q, c, 0.012, h / 2, espessura / 2 + 0.03)


def _caixa_quadro(m, q, c, hu, hy, hw):
    for eixo, (a, b, n) in enumerate(((hu, None, q.u), (hy, None, UP), (hw, None, q.w))):
        pass
    U, W = q.u, q.w
    for sinal in (-1, 1):
        # faces ±u
        n = mul(U, sinal)
        base = add(c, mul(U, sinal * hu))
        m.face([add(base, add(mul(W, -hw), (0, -hy, 0))), add(base, add(mul(W, hw), (0, -hy, 0))),
                add(base, add(mul(W, hw), (0, hy, 0))), add(base, add(mul(W, -hw), (0, hy, 0)))], n)
        # faces ±y
        n = (0.0, float(sinal), 0.0)
        base = add(c, (0, sinal * hy, 0))
        m.face([add(base, add(mul(U, -hu), mul(W, -hw))), add(base, add(mul(U, hu), mul(W, -hw))),
                add(base, add(mul(U, hu), mul(W, hw))), add(base, add(mul(U, -hu), mul(W, hw)))], n)
        # faces ±w (a de trás some quando encosta na face do Quadro: está enterrada na parede)
        if sinal < 0 and abs(dot(sub(c, q.o), W) - hw) < 0.005:
            continue
        n = mul(W, sinal)
        base = add(c, mul(W, sinal * hw))
        m.face([add(base, add(mul(U, -hu), (0, -hy, 0))), add(base, add(mul(U, hu), (0, -hy, 0))),
                add(base, add(mul(U, hu), (0, hy, 0))), add(base, add(mul(U, -hu), (0, hy, 0)))], n)


def caixa_q(m, q, u, y, w, tu, ty, tw):
    """Caixa alinhada a um Quadro, centro em (u, y, w) local."""
    _caixa_quadro(m, q, q.p(u, y, w), tu / 2, ty / 2, tw / 2)


def _no_arco(curva, t):
    """Ponto e normal (para fora do arco) na fração t do comprimento da curva."""
    L = [0.0]
    for i in range(1, len(curva)):
        L.append(L[-1] + math.dist(curva[i - 1], curva[i]))
    alvo = t * L[-1]
    i = 1
    while i < len(L) - 1 and L[i] < alvo:
        i += 1
    a, b = curva[i - 1], curva[i]
    f = (alvo - L[i - 1]) / max(L[i] - L[i - 1], 1e-6)
    u = lerp(a[0], b[0], f)
    y = lerp(a[1], b[1], f)
    tu, ty = b[0] - a[0], b[1] - a[1]
    l = math.hypot(tu, ty) or 1.0
    nu, ny = -ty / l, tu / l
    if ny < 0 or (abs(ny) < 1e-6 and nu * u < 0):
        nu, ny = -nu, -ny
    if nu * u < -1e-6 and ny < 0.2:
        nu, ny = -nu, -ny
    return u, y, nu, ny


# ======================================================================== abóbadas
def perfil_normal(tipo, t, agudo=1.55):
    """Altura normalizada (0 na nascença, 1 no fecho) a uma fração t (0 = centro, 1 = parede) do
    meio-vão. Elíptico/redondo: sqrt(1 − t²). Ogival: arco de raio R (em meios-vãos) centrado do
    lado oposto, normalizado pela altura do fecho sqrt(2R − 1)."""
    t = min(max(t, 0.0), 1.0)
    if tipo == "ogival":
        R = agudo
        xc = 1.0 - R
        return math.sqrt(max(R * R - (t - xc) ** 2, 0.0)) / math.sqrt(2 * R - 1)
    return math.sqrt(max(1.0 - t * t, 0.0))


def abobada_berco(m, x0, x1, z0, z1, eixo, nascenca, fecho, y_ramp=None, n=14, tipo="redondo"):
    """ABÓBADA DE BERÇO: a seção de um arco (`perfil_normal`) extrudada ao longo do eixo. Numa
    rampa, `y_ramp(t)` sobe a abóbada inteira junto (é um cisalhamento linear, então um único
    lance de quads continua exato)."""
    flecha = fecho - nascenca
    if eixo == "x":
        L0, L1, A0, A1 = x0, x1, z0, z1
    else:
        L0, L1, A0, A1 = z0, z1, x0, x1
    h = (A1 - A0) / 2
    ac = (A0 + A1) / 2
    linhas = []
    for k, L in enumerate((L0, L1)):
        dy = y_ramp(k) if y_ramp else 0.0
        linha = []
        for i in range(n + 1):
            s = -1 + 2 * i / n
            a = ac + s * h
            y = nascenca + dy + flecha * perfil_normal(tipo, abs(s))
            linha.append((L, y, a) if eixo == "x" else (a, y, L))
        linhas.append(linha)
    def normal(p):
        a = p[2] if eixo == "x" else p[0]
        return norm(((0 if eixo == "x" else ac - a), 0.6, (ac - a) if eixo == "x" else 0))
    m.grade(linhas, lambda p: (0.0, -1.0, 0.0) if False else _para_dentro(p, eixo, ac, nascenca), suave=True)


def _para_dentro(p, eixo, ac, nascenca):
    a = p[2] if eixo == "x" else p[0]
    d = ac - a
    return (0.0 if eixo == "x" else d, -(p[1] - nascenca + 0.5), d if eixo == "x" else 0.0)


def abobada_aresta(m, cx, cz, hx, hz, nascenca, fecho, tipo="redondo", n=6, k=4):
    """ABÓBADA DE ARESTA de um tramo: a interseção de dois berços perpendiculares. O teto é o MAIS
    ALTO dos dois, max(a(z), b(x)); a aresta (o vinco) cai exatamente na diagonal porque os dois
    perfis são o mesmo normalizado pelo meio-vão. Cada um dos quatro panos é uma grade em
    (tx, tz): tx vai do centro (0) à parede (1), tz corre de −tx a +tx, e a altura só depende de
    |tz| — é o berço que governa aquele pano."""
    flecha = fecho - nascenca
    for eixo in ("x", "z"):
        for sinal in (-1, 1):
            linhas = []
            for i in range(n + 1):
                tx = i / n
                linha = []
                for j in range(2 * k + 1):
                    tz = tx * (-1 + 2 * j / (2 * k))
                    y = nascenca + flecha * perfil_normal(tipo, abs(tz))
                    if eixo == "x":
                        linha.append((cx + sinal * tx * hx, y, cz + tz * hz))
                    else:
                        linha.append((cx + tz * hx, y, cz + sinal * tx * hz))
                linhas.append(linha)
            m.grade(linhas, lambda p: (0.0, -1.0, 0.0), suave=True)


def nervuras_tramo(m, cx, cz, hx, hz, nascenca, fecho, tipo, bordas=(True, True, True, True), n=8,
                   perfil=((-0.1, 0.0), (0.1, 0.0), (0.1, 0.08), (0.05, 0.2), (-0.05, 0.2), (-0.1, 0.08))):
    """NERVURAS: o perfil de pedra varrido ao longo das curvas estruturais do tramo. Diagonais
    (os ogivos, sobre os vincos) e, onde pedido, os arcos de borda (torais e formeiros)."""
    flecha = fecho - nascenca
    for sx in (-1, 1):
        for sz in (-1, 1):
            cam = []
            for i in range(n + 1):
                t = i / n
                cam.append((cx + sx * t * hx, nascenca + flecha * perfil_normal(tipo, t) - 0.01, cz + sz * t * hz))
            varrer(m, cam, perfil)
    # bordas: (x−, x+, z−, z+)
    for idx, (ex, sinal) in enumerate((("x", -1), ("x", 1), ("z", -1), ("z", 1))):
        if not bordas[idx]:
            continue
        cam = []
        for i in range(2 * n + 1):
            s = -1 + 2 * i / (2 * n)
            y = nascenca + flecha * perfil_normal(tipo, abs(s)) - 0.01
            if ex == "x":
                cam.append((cx + sinal * hx, y, cz + s * hz))
            else:
                cam.append((cx + s * hx, y, cz + sinal * hz))
        varrer(m, cam, perfil)


# ======================================================================== suportes
def coluna(m, x, z, piso, nascenca, raio=0.38, lados=8, estilo="gotica"):
    """COLUNA: base (plinto + toro), fuste e capitel (tronco de cone invertido + ábaco). Gótica é
    redonda e esbelta; românica é um pilar quadrado com capitel de almofada."""
    c = (x, 0, z)
    if estilo == "romanica":
        m.g = 0.6
        caixa(m, (x, piso + 0.2, z), (raio * 2.7, 0.4, raio * 2.7))
        m.g = 1.0
        cilindro(m, c, raio * 1.25, piso + 0.4, nascenca - 0.55, lados=4, giro=math.pi / 4, suave=False, tampa=False)
        cilindro(m, c, raio * 1.25, nascenca - 0.55, nascenca - 0.2, lados=4, raio_topo=raio * 1.85,
                 giro=math.pi / 4, suave=False, tampa=False)
        caixa(m, (x, nascenca - 0.1, z), (raio * 2.8, 0.2, raio * 2.8))
        return
    m.g = 0.6
    caixa(m, (x, piso + 0.15, z), (raio * 2.6, 0.3, raio * 2.6))
    cilindro(m, c, raio * 1.15, piso + 0.3, piso + 0.48, lados=lados, raio_topo=raio, tampa=False)
    m.g = 1.0
    cilindro(m, c, raio, piso + 0.48, nascenca - 0.6, lados=lados, tampa=False)
    cilindro(m, c, raio, nascenca - 0.6, nascenca - 0.18, lados=lados, raio_topo=raio * 1.55, tampa=False)
    caixa(m, (x, nascenca - 0.09, z), (raio * 3.3, 0.18, raio * 3.3))


def contraforte(m, q, u, base, topo, larg, prof, recuos=2):
    """CONTRAFORTE escalonado: cada recuo diminui a projeção e termina num talude (topo inclinado
    que joga a água fora). Altura dividida em `recuos + 1` lances."""
    lances = recuos + 1
    alt = (topo - base) / lances
    for i in range(lances):
        y0 = base + i * alt
        p = prof * (1 - i / (lances + 0.5))
        y1 = y0 + alt
        # corpo do lance
        caixa_q(m, q, u, (y0 + y1 - 0.35) / 2, p / 2, larg - 0.04 * i, (y1 - 0.35) - y0, p)
        # talude: prisma triangular no alto do lance
        p2 = prof * (1 - (i + 1) / (lances + 0.5)) if i < lances - 1 else 0.0
        a = q.p(u - larg / 2, y1 - 0.35, 0)
        b = q.p(u + larg / 2, y1 - 0.35, 0)
        perfil = [(0.0, 0.0), (p, 0.0), (p2, 0.35), (0.0, 0.35)]
        prisma(m, perfil, a, b, q.w)


def ameias(m, q, u0, u1, y, w_face, merlao=1.0, seteira=0.75, alt=1.1, esp=0.55, parapeito=0.9,
           lado=1):
    """AMEIAS: um parapeito contínuo e, em cima dele, merlões de `merlao` m separados por vãos de
    `seteira` m. O ritmo começa centrado no trecho, para as pontas saírem iguais. O topo de cada
    merlão é marcado como gasto (B = 1): é onde a chuva e o gelo comem a pedra primeiro."""
    comp = u1 - u0
    if comp < 0.8:
        return
    w = w_face - lado * esp / 2
    caixa_q(m, q, (u0 + u1) / 2, y + parapeito / 2, w, comp, parapeito, esp)
    passo = merlao + seteira
    n = max(1, int((comp + seteira) // passo))
    sobra = comp - (n * merlao + (n - 1) * seteira)
    u = u0 + sobra / 2 + merlao / 2
    m.b = 0.8
    for i in range(n):
        caixa_q(m, q, u, y + parapeito + alt / 2, w, merlao, alt, esp)
        u += passo
    m.b = 0.0


def cachorrada(m, q, u0, u1, y, w_face, lado=1, passo=0.85, sali=0.38, alt=0.42, beiral=True):
    """CACHORRADA: a fila de mísulas sob a cornija românica. Cada cachorro é um bloco com a face de
    baixo inclinada (perfil em quarto de círculo aproximado por dois segmentos)."""
    n = int((u1 - u0) // passo)
    if n < 1:
        return
    sobra = (u1 - u0) - n * passo
    m.r = 0.8
    for i in range(n):
        u = u0 + sobra / 2 + passo * (i + 0.5)
        a = q.p(u - 0.13, y, w_face)
        b = q.p(u + 0.13, y, w_face)
        perfil = [(0.0, 0.0), (lado * 0.0, -alt), (lado * sali * 0.45, -alt * 0.85), (lado * sali, -0.12), (lado * sali, 0.0)]
        perfil = [(abs(pw), py) for (pw, py) in perfil]
        prisma(m, perfil, a, b, mul(q.w, lado))
    m.r = 1.0
    if beiral:
        a = q.p(u0, y, w_face)
        b = q.p(u1, y, w_face)
        prisma(m, [(0.0, 0.0), (sali + 0.1, 0.0), (sali + 0.1, 0.22), (0.0, 0.22)], a, b, mul(q.w, lado))


def mata_caes(m, q, u0, u1, y, w_face, lado=1, sali=0.85, pontas=True):
    """MATA-CÃES: mísulas de três degraus que seguram um parapeito em balanço; entre elas fica o
    buraco por onde se jogava pedra e óleo. O parapeito em cima leva ameias."""
    passo = 1.25
    n = max(2, int((u1 - u0) // passo))
    sobra = (u1 - u0) - n * passo
    for i in range(n + 1):
        u = u0 + sobra / 2 + passo * i
        if not pontas and i in (0, n):
            continue
        for k in range(3):
            p = sali * (k + 1) / 3
            caixa_q(m, q, u, y - 1.2 + 0.4 * k + 0.2, w_face + lado * p / 2, 0.38, 0.4, p)
    caixa_q(m, q, (u0 + u1) / 2, y + 0.5, w_face + lado * (sali - 0.2), u1 - u0, 1.0, 0.4)
    ameias(m, q, u0, u1, y + 1.0, w_face + lado * (sali + 0.0), merlao=0.9, seteira=0.6, alt=0.9,
           esp=0.4, parapeito=0.0, lado=lado)


def janela(mt, ml, q, u, y0, larg, alt, w_face, lado, tipo="lanceta", interna=False, me=None):
    """JANELA sem furar a parede (o blockout é maciço): uma moldura funda de cantaria saindo da
    face e, dentro dela, o pano de luz (ml) recuado — vitral colorido na capela, luz fria nas
    outras, quase preto na seteira vista de fora. Por dentro a moldura vira ESBARRO (os lados se
    abrem em leque para dentro da sala), que é o que faz a parede parecer grossa."""
    mol = 0.18 if tipo != "seteira" or interna else 0.11
    prof = 0.32 if not interna else 0.55
    curva = perfil_arco("ogival" if tipo == "lanceta" else "romanico", larg, 0, 8)
    ytop = y0 + alt
    # pano: retângulo + arco no topo
    contorno = [(-larg / 2, y0), (larg / 2, y0)] + [(uu, ytop + yy) for (uu, yy) in reversed(curva)][0:0]
    contorno = [(-larg / 2, y0), (larg / 2, y0)] + [(uu, ytop + yy) for (uu, yy) in reversed(curva)]
    contorno = [(-larg / 2, y0), (larg / 2, y0)] + [(-uu, ytop + yy) for (uu, yy) in curva]
    pano = [q.p(u + cu, cy, w_face + lado * 0.012) for (cu, cy) in contorno]
    (me or ml).face(pano, mul(q.w, lado))
    # moldura: anel de blocos em volta do contorno, saindo `prof`
    abre = 0.35 if interna else 0.0
    for i in range(len(contorno)):
        a = contorno[i]
        b = contorno[(i + 1) % len(contorno)]
        if i == 0:
            # peitoril: bloco mais saliente
            caixa_q(mt, q, u, y0 - 0.1, w_face + lado * (prof + 0.06) / 2, larg + 2 * mol + 0.2, 0.2, prof + 0.06)
            continue
        ta = (a[0] * (1 + abre * 0.0), a[1])
        dx, dy = b[0] - a[0], b[1] - a[1]
        l = math.hypot(dx, dy) or 1.0
        nx, ny = dy / l, -dx / l
        if nx * (a[0] + b[0]) < 0 or (abs(nx) < 1e-3 and ny < 0):
            nx, ny = -nx, -ny
        quad_in = [q.p(u + a[0], a[1], w_face), q.p(u + b[0], b[1], w_face)]
        ext = [q.p(u + b[0] + nx * mol, b[1] + ny * mol, w_face), q.p(u + a[0] + nx * mol, a[1] + ny * mol, w_face)]
        frente_in = [q.p(u + a[0] * (1 + abre), a[1], w_face + lado * prof), q.p(u + b[0] * (1 + abre), b[1], w_face + lado * prof)]
        frente_ext = [q.p(u + b[0] * (1 + abre) + nx * mol, b[1] + ny * mol, w_face + lado * prof),
                      q.p(u + a[0] * (1 + abre) + nx * mol, a[1] + ny * mol, w_face + lado * prof)]
        mt.face([frente_in[0], frente_in[1], frente_ext[0], frente_ext[1]], mul(q.w, lado))
        mt.face([quad_in[0], quad_in[1], frente_in[1], frente_in[0]], (-nx * q.u[0], -ny, -nx * q.u[2]))
        mt.face([ext[1], ext[0], frente_ext[0], frente_ext[1]], (nx * q.u[0], ny, nx * q.u[2]))


def degraus(m, x0, x1, z0, z1, eixo, y_a, y_b, espelho=0.19, gasto=True):
    """ESCADA sobre uma rampa de colisão: o plano da rampa passa pelo MEIO de cada piso, então o pé
    fica a no máximo meio espelho (~10 cm) do degrau. Cada degrau é um bloco maciço até abaixo da
    rampa, para nunca abrir fresta. O centro de cada piso sai marcado como gasto (B), que é onde
    séculos de passos poliram a pedra."""
    dy = y_b - y_a
    n = max(2, int(round(abs(dy) / espelho)))
    L0, L1 = (x0, x1) if eixo == "x" else (z0, z1)
    A0, A1 = (z0, z1) if eixo == "x" else (x0, x1)
    piso = (L1 - L0) / n
    for i in range(n):
        l_ini = L0 + i * piso
        l_fim = l_ini + piso
        t = (i + 0.5) / n
        y = y_a + dy * t
        fundo = min(y_a, y_b) - 0.45
        cl = (l_ini + l_fim) / 2
        ca = (A0 + A1) / 2
        larg = A1 - A0
        # três faixas transversais: as das bordas intactas, a do meio gasta
        for k, (f0, f1, b) in enumerate(((0.0, 0.22, 0.1), (0.22, 0.78, 1.0 if gasto else 0.1), (0.78, 1.0, 0.1))):
            a0 = A0 + larg * f0
            a1 = A0 + larg * f1
            m.b = b
            if eixo == "x":
                caixa(m, (cl, (y + fundo) / 2, (a0 + a1) / 2), (piso + 0.002, y - fundo, a1 - a0))
            else:
                caixa(m, ((a0 + a1) / 2, (y + fundo) / 2, cl), (a1 - a0, y - fundo, piso + 0.002))
        m.b = 0.0


def escada_helicoidal(m, cx, cz, y0, altura, raio=1.6, nucleo=0.25, degraus_volta=16, espelho=0.19):
    """ESCADA HELICOIDAL de torre em coordenadas CILÍNDRICAS: o degrau k gira t = 2π k / n e sobe
    y = h · t / 2π. Cada degrau é uma cunha do núcleo (a coluna central, o 'pião') até o raio."""
    n = int(round(altura / espelho))
    passo_ang = 2 * math.pi / degraus_volta
    cilindro(m, (cx, 0, cz), nucleo, y0, y0 + altura + 0.4, lados=8, tampa=True)
    for k in range(n):
        t0 = k * passo_ang
        t1 = t0 + passo_ang * 1.08
        y = y0 + (k + 1) * espelho
        pts_base = []
        for t in (t0, t1):
            pts_base.append((cx + nucleo * math.cos(t), cz + nucleo * math.sin(t)))
            pts_base.append((cx + raio * math.cos(t), cz + raio * math.sin(t)))
        a, b, c, d = pts_base[0], pts_base[1], pts_base[3], pts_base[2]
        topo = [(p[0], y, p[1]) for p in (a, b, c, d)]
        fundo = [(p[0], y - espelho - 0.12, p[1]) for p in (a, b, c, d)]
        m.face(topo, UP)
        m.face(fundo, (0, -1, 0))
        for i in range(4):
            j = (i + 1) % 4
            cen = (sum(p[0] for p in topo) / 4, 0, sum(p[2] for p in topo) / 4)
            meio = mul(add(topo[i], topo[j]), 0.5)
            m.face([topo[i], topo[j], fundo[j], fundo[i]], (meio[0] - cen[0], 0, meio[2] - cen[2]))


def torre_redonda(mp, mt, ml, ma, cx, cz, raio, base, topo, lados=20, cone=False, seteiras=6):
    """TORRE de flanco em coordenadas POLARES: talude no pé (tronco de cone que alarga a base
    contra a escalada e a mina), fuste cilíndrico com cordões, seteiras voltadas para fora e o
    coroamento em mata-cães com ameias corridas em volta."""
    c = (cx, 0, cz)
    talude = min(4.0, (topo - base) * 0.3)
    mp.g = 0.5
    cilindro(mp, c, raio + 0.9, base, base + talude, lados=lados, raio_topo=raio, tampa=False)
    mp.g = 1.0
    cilindro(mp, c, raio, base + talude, topo, lados=lados, tampa=True)
    for yc in (base + talude, base + talude + (topo - base - talude) * 0.55):
        cilindro(mt, c, raio + 0.12, yc, yc + 0.25, lados=lados, tampa=False)
        mt.face([(cx + (raio + 0.12) * math.cos(2 * math.pi * i / lados), yc, cz + (raio + 0.12) * math.sin(2 * math.pi * i / lados))
                 for i in range(lados)], (0, -1, 0))
    # coroamento: anel de mísulas e parapeito em balanço
    passo = 2 * math.pi / lados
    for i in range(lados):
        a = i * passo
        for k in range(3):
            r = raio + 0.25 * (k + 1)
            px, pz = cx + r * math.cos(a), cz + r * math.sin(a)
            caixa(mt, (px, topo - 1.0 + 0.33 * k, pz), (0.4, 0.33, 0.3), giro=-a)
    rp = raio + 0.75
    cilindro(mp, c, rp, topo, topo + 1.0, lados=lados, tampa=False)
    cilindro(mp, c, rp - 0.45, topo + 1.0, topo + 0.2, lados=lados, tampa=False)
    anel = [(cx + rp * math.cos(i * passo), topo, cz + rp * math.sin(i * passo)) for i in range(lados)]
    mp.face(anel, (0, -1, 0))
    topo_anel_e = [(cx + rp * math.cos(i * passo), topo + 1.0, cz + rp * math.sin(i * passo)) for i in range(lados + 1)]
    topo_anel_i = [(cx + (rp - 0.45) * math.cos(i * passo), topo + 1.0, cz + (rp - 0.45) * math.sin(i * passo)) for i in range(lados + 1)]
    mp.grade([topo_anel_i, topo_anel_e], lambda p: UP, suave=False)
    mp.b = 0.8
    for i in range(0, lados, 2):
        a = (i + 0.5) * passo
        px, pz = cx + (rp - 0.22) * math.cos(a), cz + (rp - 0.22) * math.sin(a)
        caixa(mp, (px, topo + 1.55, pz), (2 * math.pi * rp / lados * 0.95, 1.1, 0.45), giro=-a + math.pi / 2)
    mp.b = 0.0
    if cone:
        cilindro(ma, c, rp + 0.2, topo + 1.0, topo + 1.0 + raio * 2.2, lados=lados, raio_topo=0.05, tampa=False)
    # seteiras: fendas escuras com moldura, viradas para fora (ângulos dados por quem chama)
    return passo


def arcada_cega(m, q, u0, u1, y0, altura, evitar=(), passo=3.6):
    """ARCADA CEGA: o que a arquitetura românica faz com um pano de muro comprido — pilastras rasas e
    arcos de meio ponto em relevo, sem abrir nada. Os arcos são semicírculos (x = r cos t, y = r sin t)
    varridos no plano da face. Pula os vãos onde há contraforte (`evitar`)."""
    comp = u1 - u0
    n = max(1, int(round(comp / passo)))
    larg = comp / n
    r = larg / 2 - 0.25
    nasc = y0 + altura - r
    if nasc - y0 < 1.6:
        return
    for i in range(n + 1):
        u = u0 + larg * i
        if any(abs(u - e) < 1.0 for e in evitar) or i in (0, n):
            continue
        caixa_q(m, q, u, (y0 + 0.66 + nasc) / 2, 0.07, 0.5, nasc - y0 - 0.66, 0.14)
        caixa_q(m, q, u, nasc - 0.1, 0.1, 0.66, 0.2, 0.2)
    for i in range(n):
        uc = u0 + larg * (i + 0.5)
        if any(abs(uc - e) < larg / 2 + 0.6 for e in evitar):
            continue
        cam = [q.p(uc + r * math.cos(math.pi * k / 10), nasc + r * math.sin(math.pi * k / 10), 0.0) for k in range(11)]
        varrer(m, cam, ((-0.17, 0.01), (0.17, 0.01), (0.17, -0.12), (-0.17, -0.12)), cima=q.w, suave=False)
