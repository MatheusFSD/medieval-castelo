"""Especificação das peças (lado esquerdo; o direito é espelhado) e ajuste à nuvem de poses."""
import numpy as np, copy
from geo import Segmento, Casca, cos_interp, TAU, grade_nas_poses

C = cos_interp

# Comprimento (m) dos ossos do corpo em que as medidas abaixo foram desenhadas. Onde o osso do herói de
# agora é mais curto ou mais comprido, a faixa coberta acompanha (ver escala()).
OSSO_REF = {"upperarm": 0.274, "lowerarm": 0.273, "thigh": 0.400, "calf": 0.429}
CABECA_REF = 1.569   # altura (m) da junta da cabeça naquele corpo


def junta(P, nome):
    return P.RB[P.osso(nome)][:3, 3]


def escala(P, osso, filho):
    return np.linalg.norm(junta(P, osso + "_l") - junta(P, filho + "_l")) / OSSO_REF[osso]


def regioes(P, sx=1.0):
    x, y, z = P.R[:, 0] * sx, P.R[:, 1], P.R[:, 2]
    lado = "l" if sx > 0 else "r"
    w = P.peso
    ombro, cotovelo, punho = (junta(P, n)[0] for n in ("upperarm_l", "lowerarm_l", "hand_l"))
    quadril, joelho, tornozelo = (junta(P, n)[2] for n in ("thigh_l", "calf_l", "foot_l"))
    bracos = w("upperarm_l", "upperarm_r", "lowerarm_l", "lowerarm_r", "hand_l", "hand_r")
    # o peito sobe até a base do pescoço (a parte que anda com a clavícula entra), mas o alto do
    # ombro fica para a ombreira
    torso = (bracos < 0.5) & (np.abs(x) < 0.21) & (w("neck_01", "Head") < 0.3) & \
        (w("thigh_l", "thigh_r") < 0.65) & ~((z > 1.36) & (np.abs(x) > 0.13))
    return {
        "cinta": torso & (z > 0.98) & (z < 1.17),
        "barriga": torso & (z > 1.11) & (z < 1.30),
        "peito": torso & (z > 1.23) & (z < 1.49),
        "tronco": torso & (z > 0.97) & (z < 1.49),
        "ombro": (x > ombro - 0.07) & (x < ombro + 0.15) & (w("upperarm_" + lado) > 0.5),
        "braco": (x > ombro + 0.07) & (x < cotovelo + 0.004) & (w("upperarm_" + lado, "lowerarm_" + lado) > 0.5),
        "antebraco": (x > cotovelo - 0.006) & (x < punho + 0.006) & (w("lowerarm_" + lado, "hand_" + lado) > 0.5),
        "coxa": (x > 0.0) & (z > joelho + 0.018) & (z < quadril) & (w("thigh_" + lado, "calf_" + lado, "pelvis") > 0.5),
        "joelho": (x > 0.0) & (z > joelho - 0.112) & (z < joelho + 0.108) & (w("thigh_" + lado, "calf_" + lado) > 0.5),
        "canela": (x > 0.0) & (z > tornozelo) & (z < joelho - 0.042) & (w("calf_" + lado, "foot_" + lado) > 0.5),
        "cabeca": (w("Head") > 0.5) & (z > 1.59),
    }


def especificar(P):
    """Lista de (segmento, chave da região, lado_simetrico?)."""
    RB = P.RB
    cab = lambda n: RB[P.osso(n)][:3, 3]
    def eixo(n):
        b = P.osso(n)
        return RB[b][:3, 1]   # eixo Y do osso (ao longo do osso)
    reg = regioes(P)
    def centro_xy(mask, z0, z1):
        m = mask & (P.R[:, 2] > z0) & (P.R[:, 2] < z1)
        return P.R[m, 1].mean()
    S = []
    braco, ante, perna = escala(P, "upperarm", "lowerarm"), escala(P, "lowerarm", "hand"), escala(P, "calf", "foot")
    # o quadril Mixamo fica mais alto na bacia: o coxote é medido a partir dele, mas começa e acaba na
    # mesma altura da coxa
    desce = (escala(P, "thigh", "calf") - 1.0) * OSSO_REF["thigh"]
    sobe = CABECA_REF - cab("Head")[2]
    def CE(e, *v):      # faixa esticada com o osso
        return C(*(e * k for k in v))
    def CD(d, *v):      # faixa deslocada ao longo do osso
        return C(*(d + k for k in v))
    # --- peitoral: uma casca com os pesos do tronco (dobra e torce junto com a coluna) ----------
    cy = centro_xy(reg["tronco"], 0.98, 1.49)
    S.append((Casca("Peitoral", "spine_03", (0, cy, 1.0), (0, 0, 1), (0, -1, 0),
              C(0.035, 0.045, 0.035, 0.045), C(0.465, 0.35, 0.465, 0.35), n_ang=16, n_anel=8,
              quilha=0.007, item="peitoral"), "tronco", False))
    # --- ombreiras: arco sobre o ombro + tubo no braço (os dois no úmero) ----------------------
    S.append((Segmento("Ombreira_E", "upperarm_l", cab("upperarm_l"), eixo("upperarm_l"), (0, 0, 1),
              CE(braco, -0.035, -0.01, -0.03, -0.01), CE(braco, 0.13, 0.12, 0.12, 0.12), n_ang=8, n_anel=4,
              arco=(-1.75, 1.75), item="ombreiras"), "ombro", True))
    S.append((Segmento("Bracal_E", "upperarm_l", cab("upperarm_l"), eixo("upperarm_l"), (0, 0, 1),
              CE(braco, 0.11, 0.11, 0.11, 0.11), CE(braco, 0.222, 0.222, 0.222, 0.222), n_ang=10, n_anel=3,
              item="ombreiras"), "braco", True))
    # --- braçadeira (antebraço); o lado de trás sobe até a ponta do cotovelo ---------------------
    S.append((Segmento("Bracadeira_E", "lowerarm_l", cab("lowerarm_l"), eixo("lowerarm_l"), (0, 0, 1),
              CE(ante, 0.04, 0.065, 0.04, 0.01), CE(ante, 0.245, 0.245, 0.245, 0.245), n_ang=10, n_anel=4,
              item="bracadeiras"), "antebraco", True))
    # --- coxote; atrás e por dentro mais curto (nádega e virilha) ------------------------------
    S.append((Segmento("Coxote_E", "thigh_l", cab("thigh_l"), eixo("thigh_l"), (0, -1, 0),
              CD(desce, 0.09, 0.14, 0.17, 0.08), CD(desce, 0.335, 0.31, 0.28, 0.33), n_ang=8, n_anel=4,
              arco=(-2.6, 0.6), item="coxotes"), "coxa", True))   # aberto por dentro (coxas roçam)
    # --- greva + joelheira ---------------------------------------------------------------------
    S.append((Segmento("Greva_E", "calf_l", cab("calf_l"), eixo("calf_l"), (0, -1, 0),
              CE(perna, 0.075, 0.09, 0.13, 0.085), CE(perna, 0.385, 0.37, 0.355, 0.375), n_ang=10, n_anel=4,
              quilha=0.006, item="grevas"), "canela", True))
    S.append((Segmento("Joelheira_E", "calf_l", cab("calf_l"), eixo("calf_l"), (0, -1, 0),
              C(-0.06, -0.045, -0.06, -0.045), C(0.10, 0.10, 0.10, 0.10), n_ang=6, n_anel=4,
              arco=(-1.45, 1.45), item="grevas"), "joelho", True))
    # --- elmo: aba na testa, desce sobre as orelhas e a nuca -----------------------------------
    zmax = P.R[reg["cabeca"], 2].max()
    copa = zmax - cab("Head")[2] - 0.075      # até onde vai a parte reta; acima disso, cúpula
    S.append((Segmento("Elmo", "Head", cab("Head"), (0, 0, 1), (0, -1, 0),
              CD(sobe, 0.121, 0.072, 0.035, 0.072), C(copa, copa, copa, copa), n_ang=12, n_anel=3,
              topo=0.018, item="elmo"), "cabeca", False))
    return S


def nuvem(P, seg, chave, simetrico):
    """Pontos (P x 3) no espaço de repouso do osso, das poses do jogo; com o lado direito espelhado."""
    b = P.osso(seg.osso)
    V = P.V[P.jogo]
    reg = np.where(regioes(P)[chave])[0]
    ext = P.extremo[P.jogo]
    def flags(arr):   # arr: F' x n x 3 -> bandeira de pose extrema por ponto
        return np.repeat(ext, arr.shape[1])
    a0 = P.no_osso(b, V[:, reg], P.jogo)
    pts, fl = [a0.reshape(-1, 3)], [flags(a0)]
    if simetrico:
        bo = P.osso(seg.osso[:-1] + "r")
        reg_r = np.where(regioes(P, -1.0)[chave])[0]
        a1 = P.no_osso(bo, V[:, reg_r], P.jogo)
        pr = a1.reshape(-1, 3).copy()
        pr[:, 0] *= -1
        pts.append(pr)
        fl.append(flags(a1))
    for e in (seg.extra or []):   # já vêm só das poses calmas
        pts.append(e.reshape(-1, 3))
        fl.append(np.zeros(len(pts[-1]), bool))
    nuv, fl = np.concatenate(pts), np.concatenate(fl)
    if seg.arco is not None:
        t, x, y = seg.cil(nuv)
        phi = np.arctan2(y, x)
        a, b2 = seg.arco
        marg = (b2 - a) / seg.n_ang
        m = (phi >= a - marg) & (phi <= b2 + marg)
        nuv, fl = nuv[m], fl[m]
    return nuv, fl, reg


GRUPOS = {
    "bracos": ("upperarm", "lowerarm", "hand", "index", "middle", "ring", "pinky", "thumb"),
    "maos": ("hand", "index", "middle", "ring", "pinky", "thumb"),
    "tronco": ("spine_01", "spine_02", "spine_03", "neck_01", "Head"),
}
# peça: (grupos do corpo que ela não pode atravessar nas poses calmas, peças idem)
OBSTACULOS = {
    "Peitoral": (["bracos"], []),
    "Bracal_E": (["tronco"], []),
    "Ombreira_E": (["tronco"], []),
    "Coxote_E": (["maos"], []),
}


def indices_grupo(P, grupo):
    dom = np.array(P.nomes)[np.argmax(P.W, axis=1)]
    return np.where([d.startswith(GRUPOS[grupo]) for d in dom])[0]


def obstaculos(P, seg, simetrico, prontos):
    grupos, outras = OBSTACULOS.get(seg.nome, ([], []))
    calmo = P.calmo & P.jogo
    lados = [(seg.osso, 1.0)] + ([(seg.osso[:-1] + "r", -1.0)] if simetrico else [])
    pts = []
    for osso, sx in lados:
        b = P.osso(osso)
        for g in grupos:
            idx = indices_grupo(P, g)
            p = P.no_osso(b, P.V[calmo][:, idx], calmo).reshape(-1, 3).copy()
            p[:, 0] *= sx
            pts.append(p)
        for o in outras:
            mundo = grade_nas_poses(P, prontos[o], calmo)
            M = P.rel(b)[calmo]
            p = (np.einsum('fij,fnj->fni', M[:, :3, :3], mundo) + M[:, None, :3, 3]).reshape(-1, 3)
            p[:, 0] *= sx
            pts.append(p)
    return np.concatenate(pts) if pts else None


def piso(P, seg, chave, simetrico):
    pts = [P.R[regioes(P)[chave]]]
    if simetrico:
        pr = P.R[regioes(P, -1.0)[chave]].copy()
        pr[:, 0] *= -1
        pts.append(pr)
    return np.concatenate(pts)


def espelhar(seg, P):
    """Cópia do segmento para o lado direito (x -> -x)."""
    M = np.array([-1.0, 1, 1])
    e = copy.copy(seg)
    e.nome = seg.nome[:-2] + "_D"
    e.osso = seg.osso[:-1] + "r"
    e.h, e.a, e.f = seg.h * M, seg.a * M, seg.f * M
    e.s = np.cross(e.a, e.f)
    t0, t1 = seg.t0, seg.t1
    e.t0, e.t1 = (lambda th: t0(-th)), (lambda th: t1(-th))
    if seg.arco is None:
        J = len(seg.th)
        ordem = [(J - j) % J for j in range(J)]
        e.th = seg.th.copy()     # o vértice espelhado j' cai no mesmo ângulo th[j'] (módulo 2 pi)
    else:
        ordem = list(range(len(seg.th)))[::-1]
        e.th = -seg.th[ordem]
        e.arco = (-seg.arco[1], -seg.arco[0])
    e.r, e.T = seg.r[ordem], seg.T[ordem]
    e.regiao = np.where(regioes(P, -1.0)[e.chave])[0]
    e._grade()
    e.tabela()
    return e


def mover_para(P, de_osso, para_osso, pts):
    """Pontos presos a de_osso (repouso) -> espaço de repouso de para_osso, em cada pose do jogo."""
    a, b = P.osso(de_osso), P.osso(para_osso)
    M = P.rel(b)[P.jogo] @ P.mov(a)[P.jogo]
    return np.einsum('fij,nj->fni', M[:, :3, :3], pts) + M[:, None, :3, 3]
