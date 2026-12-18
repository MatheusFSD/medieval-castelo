"""Malha das peças a partir das grades ajustadas: placa + friso dobrado nas bordas + UV num atlas."""
import numpy as np
from geo import Casca

# perfil do friso (metros): borda E -> rolo B (para fora) -> lábio L -> volta por dentro I
FRISO = [(0.0045, 0.0045), (0.0075, -0.002), (-0.010, -0.007)]   # (ao longo de "para fora da placa", normal)
FRISO_UV = [0.0, 0.32, 0.55, 1.0]         # posição de cada anel do friso na faixa de UV da borda
LARG_FRISO_M = 0.022                       # quanto a faixa do friso ocupa no atlas (em metros de textura)
TAMPA_M = 0.05                             # faixa do topo do elmo no atlas


class Malha:
    def __init__(self, nome, item, osso):
        self.nome, self.item, self.osso = nome, item, osso
        self.V = []      # posições
        self.F = []      # faces (listas de índices)
        self.UV = []     # por face: lista de (u, v) em coordenadas locais da peça (metros)
        self.tipo = []   # por face: "placa", "friso", "tampa"
        self.W = None    # pesos (n x ossos) se for casca com pesos

    def add_v(self, p):
        self.V.append(np.asarray(p, float))
        return len(self.V) - 1


def construir(seg):
    """Malha (em metros de UV locais; o atlas reescala depois)."""
    G = seg.grade
    J, K = G.shape[:2]
    fechado = seg.arco is None
    m = Malha(seg.nome, seg.item, seg.osso)
    m.fechado, m.cupula = fechado, seg.topo is not None
    ids = np.zeros((J, K), int)
    for j in range(J):
        for k in range(K):
            ids[j, k] = m.add_v(G[j, k])
    # coordenadas de UV (metros): u = comprimento ao longo da volta, v = ao longo do eixo
    Gc = np.concatenate([G, G[:1]], 0) if fechado else G
    du = np.linalg.norm(np.diff(Gc, axis=0), axis=2).mean(axis=1)        # por coluna
    u_col = np.concatenate([[0], np.cumsum(du)])
    dv = np.linalg.norm(np.diff(G, axis=1), axis=2).mean(axis=0)
    v_lin = np.concatenate([[0], np.cumsum(dv)])
    m.larg, m.alt = u_col[-1], v_lin[-1]
    m.u_col, m.v_lin = u_col, v_lin
    ncol = J if fechado else J - 1
    for j in range(ncol):
        j2 = (j + 1) % J
        for k in range(K - 1):
            m.F.append([ids[j, k], ids[j2, k], ids[j2, k + 1], ids[j, k + 1]])
            m.UV.append([(u_col[j], v_lin[k]), (u_col[j + 1], v_lin[k]), (u_col[j + 1], v_lin[k + 1]),
                         (u_col[j], v_lin[k + 1])])
            m.tipo.append("placa")
    # normais por vértice da grade (para fora) e direção "para fora da placa" nas bordas
    dj = (np.roll(G, -1, 0) - np.roll(G, 1, 0)) if fechado else np.gradient(G, axis=0)
    dk = np.gradient(G, axis=1)
    nrm = np.cross(dj, dk)
    nrm /= np.linalg.norm(nrm, axis=2, keepdims=True)
    tk = dk / np.linalg.norm(dk, axis=2, keepdims=True)
    tj = dj / np.linalg.norm(dj, axis=2, keepdims=True)
    # laços da borda na ordem do enrolamento das faces (ver comentário no topo do arquivo)
    lacos = []
    if fechado:
        # j vai até J (a costura): mesmo vértice do j = 0, mas com u no fim da faixa
        lacos.append([(j % J, 0, -tk[j % J, 0], (u_col[j], 0.0), (0, -1)) for j in range(J + 1)])
        if seg.topo is None:
            lacos.append([(j % J, K - 1, tk[j % J, K - 1], (u_col[j], v_lin[-1]), (0, 1))
                          for j in range(J, -1, -1)])
    else:
        laco = []
        for j in range(J):
            t = -tk[j, 0] + (-tj[j, 0] if j == 0 else tj[j, 0] if j == J - 1 else 0)
            laco.append((j, 0, t, (u_col[j], 0.0), (-1 if j == 0 else 1 if j == J - 1 else 0, -1)))
        for k in range(1, K):
            t = tj[J - 1, k] + (tk[J - 1, k] if k == K - 1 else 0)
            laco.append((J - 1, k, t, (u_col[J - 1], v_lin[k]), (1, 1 if k == K - 1 else 0)))
        for j in range(J - 2, -1, -1):
            t = tk[j, K - 1] + (-tj[j, K - 1] if j == 0 else 0)
            laco.append((j, K - 1, t, (u_col[j], v_lin[-1]), (-1 if j == 0 else 0, 1)))
        for k in range(K - 2, 0, -1):
            laco.append((0, k, -tj[0, k], (u_col[0], v_lin[k]), (-1, 0)))
        laco.append(laco[0])
        lacos.append(laco)
    for laco in lacos:
        anel_ant = [ids[j, k] for (j, k, _, _, _) in laco]
        uv_ant = [uv for (_, _, _, uv, _) in laco]
        for passo, (fora, normal) in enumerate(FRISO):
            novo, uv_novo = [], []
            cache = {}
            for (j, k, t, uv, lado) in laco:
                if (j, k) not in cache:
                    tt = t - nrm[j, k] * (t @ nrm[j, k])
                    tt /= max(np.linalg.norm(tt), 1e-9)
                    cache[(j, k)] = m.add_v(G[j, k] + tt * fora + nrm[j, k] * normal)
                novo.append(cache[(j, k)])
                f = FRISO_UV[passo + 1] * LARG_FRISO_M
                uv_novo.append((uv[0] + lado[0] * f, uv[1] + lado[1] * f))
            for i in range(len(laco) - 1):
                m.F.append([anel_ant[i + 1], anel_ant[i], novo[i], novo[i + 1]])
                m.UV.append([uv_ant[i + 1], uv_ant[i], uv_novo[i], uv_novo[i + 1]])
                m.tipo.append("friso")
            anel_ant, uv_ant = novo, uv_novo
    if seg.topo is not None:
        ap = m.add_v(seg.apice)
        for j in range(J):
            j2 = (j + 1) % J
            m.F.append([ids[j, K - 1], ids[j2, K - 1], ap])
            m.UV.append([(u_col[j], v_lin[-1]), (u_col[j + 1], v_lin[-1]),
                         ((u_col[j] + u_col[j + 1]) / 2, v_lin[-1] + TAMPA_M)])
            m.tipo.append("tampa")
    m.V = np.array(m.V)
    # caixa de UV local (com as faixas do friso e da tampa)
    todos = np.array([uv for f in m.UV for uv in f])
    m.uv_min, m.uv_max = todos.min(0), todos.max(0)
    if isinstance(seg, Casca):
        # pesos: os da grade; os vértices do friso herdam o peso do vértice da borda de onde saíram
        Wg = seg.W
        W = np.zeros((len(m.V), Wg.shape[1]))
        W[:J * K] = Wg
        # cada vértice novo: peso do vértice da grade mais perto (em repouso)
        g = seg.grade.reshape(-1, 3)
        for i in range(J * K, len(m.V)):
            W[i] = Wg[np.argmin(np.linalg.norm(g - m.V[i], axis=1))]
        m.W = W
    return m


def espelhar_malha(m, nome, osso):
    """Lado direito: x -> -x, enrolamento invertido; usa o MESMO UV (textura espelhada)."""
    e = Malha(nome, m.item, osso)
    e.V = m.V * np.array([-1.0, 1, 1])
    e.F = [f[::-1] for f in m.F]
    e.UV = [uv[::-1] for uv in m.UV]
    e.tipo = list(m.tipo)
    e.larg, e.alt, e.uv_min, e.uv_max = m.larg, m.alt, m.uv_min, m.uv_max
    e.u_col, e.v_lin = m.u_col, m.v_lin
    e.fechado, e.cupula = m.fechado, m.cupula
    e.fonte = m
    return e


def atlas(malhas, tamanho=256, margem_px=3):
    """Empacota as caixas de UV (só das peças que não são espelho) em prateleiras.
    Escolhe a maior escala (px por metro) que cabe. Grava m.uv_final (por face, 0..1)."""
    fontes = [m for m in malhas if not hasattr(m, "fonte")]
    caixas = [(m, (m.uv_max - m.uv_min)) for m in fontes]
    def cabe(esc):
        x = y = alt_prat = 0
        pos = {}
        for m, (w, h) in sorted(caixas, key=lambda c: -c[1][1]):
            wp, hp = int(np.ceil(w * esc)) + 2 * margem_px, int(np.ceil(h * esc)) + 2 * margem_px
            if wp > tamanho:
                return None
            if x + wp > tamanho:
                x, y = 0, y + alt_prat
                alt_prat = 0
            if y + hp > tamanho:
                return None
            pos[m.nome] = (x + margem_px, y + margem_px)
            x += wp
            alt_prat = max(alt_prat, hp)
        return pos
    lo, hi = 50.0, 2000.0
    for _ in range(40):
        mid = (lo + hi) / 2
        if cabe(mid):
            lo = mid
        else:
            hi = mid
    esc = lo
    pos = cabe(esc)
    for m in malhas:
        f = m.fonte if hasattr(m, "fonte") else m
        ox, oy = pos[f.nome]
        m.px_por_m = esc
        m.caixa_px = (ox, oy, (f.uv_max - f.uv_min) * esc)
        m.uv_final = [[((ox + (u - f.uv_min[0]) * esc) / tamanho, 1.0 - (oy + (v - f.uv_min[1]) * esc) / tamanho)
                       for (u, v) in face] for face in m.UV]
    return esc
