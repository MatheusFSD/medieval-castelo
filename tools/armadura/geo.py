"""Geometria da armadura (só numpy): ajuste das placas à nuvem de poses e verificação de atravessamento.

Cada segmento é uma casca rígida presa a UM osso. Trabalhamos no "espaço de repouso do osso":
um ponto p da pose f vai para RB[b] @ inv(B[f,b]) @ p. Nesse espaço a casca não se mexe e o corpo
"respira" em volta dela; a casca precisa envolver a nuvem de todas as poses.
"""
import numpy as np

TAU = 2 * np.pi
EXTREMOS = {"Roll", "Death01", "LayToIdle", "Hit_Knockback"}
TOL_EXTREMO = 0.02
# poses em que o personagem passa a maior parte do tempo: nelas nada pode atravessar (braço caído
# encostando no peitoral, lâminas que precisam ficar uma por cima da outra)
CALMOS = {"Idle_Loop", "Walk_Loop", "Jog_Fwd_Loop", "Sprint_Loop", "Idle_Shield_Loop", "Escudo_Andar",
          "Sword_Idle"}
FOLGA_OBSTACULO = 0.006


class Poses:
    def __init__(self, caminho):
        d = np.load(caminho)
        self.V, self.B, self.nomes = d["V"], d["B"], list(d["nomes"])
        self.R, self.W, self.RB, self.faces = d["repouso"], d["W"], d["rest_B"], d["faces"]
        self.clipes = d["clipes"]
        self.jogo = np.array([c != "repouso" for c in self.clipes])  # T-pose nunca aparece no jogo
        # poses extremas e rápidas: a casca pode deixar o corpo encostar um pouco (TOL_EXTREMO)
        self.extremo = np.array([c.split("+")[0] in EXTREMOS for c in self.clipes])
        self.calmo = np.array([c.split("+")[0] in CALMOS for c in self.clipes])
        e = np.concatenate([self.faces[:, [0, 1]], self.faces[:, [1, 2]], self.faces[:, [2, 0]]])
        e.sort(axis=1)
        self.arestas = np.unique(e, axis=0)
        self.Binv = np.linalg.inv(self.B)

    def osso(self, nome):
        return self.nomes.index(nome)

    def rel(self, b):
        """F x 4 x 4: leva um ponto da pose f para o espaço de repouso do osso b."""
        return self.RB[b][None] @ self.Binv[:, b]

    def mov(self, b):
        """F x 4 x 4: leva um ponto preso ao osso b (em repouso) para a pose f."""
        return self.B[:, b] @ np.linalg.inv(self.RB[b])[None]

    def no_osso(self, b, pts_fn3, sel=None):
        """pts por pose (F x n x 3) -> espaço de repouso do osso b."""
        M = self.rel(b) if sel is None else self.rel(b)[sel]
        return np.einsum('fij,fnj->fni', M[:, :3, :3], pts_fn3) + M[:, None, :3, 3]

    def peso(self, *nomes):
        return sum(self.W[:, self.osso(n)] for n in nomes)


def cos_interp(F, S1, Bk, S2):
    """Valor que varia com o ângulo: frente (0), lado +s (90°), trás (180°), lado -s (270°)."""
    c0 = (F + S1 + Bk + S2) / 4.0
    c1 = (F - Bk) / 2.0
    c2 = (S1 - S2) / 2.0
    c3 = (F + Bk - S1 - S2) / 4.0
    return lambda th: c0 + c1 * np.cos(th) + c2 * np.sin(th) + c3 * np.cos(2 * th)


class Segmento:
    """Casca em forma de tubo (ou arco) em volta de um eixo, presa a um osso.
    h: ponto do eixo; a: direção do eixo; f: direção 'frente' (theta = 0); s = a x f (theta = 90°).
    t0(th), t1(th): começo e fim ao longo do eixo; arco: None (tubo fechado) ou (th_a, th_b)."""

    def __init__(self, nome, osso, h, a, f, t0, t1, n_ang=10, n_anel=4, arco=None, folga=0.012,
                 quilha=0.0, topo=None, regiao=None, item=""):
        self.nome, self.osso, self.item = nome, osso, item
        self.h = np.asarray(h, float)
        self.a = np.asarray(a, float) / np.linalg.norm(a)
        f = np.asarray(f, float)
        f = f - self.a * (f @ self.a)
        self.f = f / np.linalg.norm(f)
        self.s = np.cross(self.a, self.f)
        self.t0, self.t1 = t0, t1
        self.n_ang, self.n_anel, self.arco = n_ang, n_anel, arco
        self.folga, self.quilha, self.topo = folga, quilha, topo
        self.regiao = regiao     # índices dos vértices do corpo que a peça cobre
        self.extra = None        # pontos extras (F x m x 3, já no espaço do osso) a envolver
        self.obst = None         # pontos (n x 3) que a casca deve evitar (poses calmas)
        self.piso = None         # pontos da região na pose de ligação (a casca nunca entra neles)

    # ---- coordenadas cilíndricas -------------------------------------------------------------
    def cil(self, p):
        d = p - self.h
        t = d @ self.a
        x, y = d @ self.f, d @ self.s
        return t, x, y

    def angulos(self):
        if self.arco is None:
            # começa nas costas (pi): a costura do UV fica atrás e a frente cai no meio da textura
            return np.pi + np.arange(self.n_ang) * TAU / self.n_ang
        a, b = self.arco
        return np.linspace(a, b, self.n_ang + 1)

    def ajustar(self, nuvem, extremo=None):
        """nuvem: P x 3 (espaço de repouso do osso); extremo: P bools (ponto de pose extrema, que
        pode ficar até TOL_EXTREMO para fora). Gera self.grade: J x K x 3 (pontos 3D)."""
        if extremo is None:
            extremo = np.zeros(len(nuvem), bool)
        th = self.angulos()
        J, K = len(th), self.n_anel
        t, x, y = self.cil(nuvem)
        d_ang = (th[1] - th[0])
        T = np.zeros((J, K))
        for j in range(J):
            a0, a1 = self.t0(th[j]), self.t1(th[j])
            T[j] = np.linspace(a0, a1, K)
        P2 = np.zeros((J, K, 2))
        vazio = np.zeros((J, K), bool)
        phi = np.arctan2(y, x)
        for j in range(J):
            passo = (T[j, -1] - T[j, 0]) / max(K - 1, 1)
            perto = np.abs(np.angle(np.exp(1j * (phi - th[j])))) < 1.3
            for k in range(K):
                lo = T[j, k] - (passo if k > 0 else 0.015)
                hi = T[j, k] + (passo if k < K - 1 else 0.015)
                m = (t >= lo) & (t <= hi)
                if self.topo is not None and k == K - 1:
                    m = t >= lo          # capacete: o último anel cobre tudo o que está acima
                m &= perto
                if m.sum() < 3:
                    vazio[j, k] = True
                    continue
                px, py, ex = x[m], y[m], extremo[m]
                # duas retas de apoio (direções th -+ meio passo); o vértice é a interseção delas
                us = [th[j] - d_ang / 2, th[j] + d_ang / 2]
                hs = []
                for u in us:
                    proj = px * np.cos(u) + py * np.sin(u)
                    hc = proj[~ex].max() if (~ex).any() else -1.0
                    he = proj[ex].max() - TOL_EXTREMO if ex.any() else -1.0
                    hs.append(max(hc, he))
                A = np.array([[np.cos(u), np.sin(u)] for u in us])
                P2[j, k] = np.linalg.solve(A, hs)
        if vazio.any():
            for j, k in zip(*np.where(vazio)):
                viz = [P2[jj, k] for jj in (j - 1, (j + 1) % J) if 0 <= jj < J and not vazio[jj, k]]
                viz += [P2[j, kk] for kk in (k - 1, k + 1) if 0 <= kk < K and not vazio[j, kk]]
                P2[j, k] = np.mean(viz, axis=0) if viz else np.array([np.cos(th[j]), np.sin(th[j])]) * 0.05
        # raio em cada ângulo (o ponto pode sair um pouco do raio th[j]; projeta no raio)
        r = np.einsum('jkc,jc->jk', P2, np.stack([np.cos(th), np.sin(th)], 1))
        r = np.maximum(r, np.linalg.norm(P2, axis=2) * 0.98)
        # envelope superior suave: só cresce, nunca encolhe (continua envolvendo a nuvem)
        for _ in range(3):
            rk = r.copy()
            rk[:, 1:-1] = np.maximum(r[:, 1:-1], 0.5 * r[:, 1:-1] + 0.25 * (r[:, :-2] + r[:, 2:]))
            if self.arco is None:
                rj = 0.5 * rk + 0.25 * (np.roll(rk, 1, 0) + np.roll(rk, -1, 0))
            else:
                rj = rk.copy()
                rj[1:-1] = 0.5 * rk[1:-1] + 0.25 * (rk[:-2] + rk[2:])
            r = np.maximum(rk, rj * 0.995)
        r = r + self.folga
        r = self._obstaculos(r, T, th)
        if self.topo is not None:
            # cúpula (elmo): meio elipsoide sobre o último anel, alto o bastante para conter a nuvem
            Tl = T[:, -1].mean()
            jj = np.round(np.mod(phi - th[0], TAU) / d_ang).astype(int) % J
            R = r[jj, -1]
            rho = np.hypot(x, y)
            acima = t > Tl
            q = np.minimum(rho[acima] / R[acima], 0.97)
            Hd = np.max((t[acima] - Tl) / np.sqrt(1 - q ** 2)) + self.folga if acima.any() else 0.05
            fr = np.array([0.5, 0.82])
            T = np.concatenate([T, Tl + Hd * fr[None].repeat(J, 0)], 1)
            r = np.concatenate([r, r[:, -1:] * np.sqrt(1 - fr ** 2)[None]], 1)
            self.n_anel = T.shape[1]
            self.altura_cupula = Hd
        if self.quilha:
            j0 = int(np.argmin(np.abs(np.angle(np.exp(1j * th)))))
            r[j0] += self.quilha
        self.T, self.r, self.th = T, r, th
        self._grade()

    def _obstaculos(self, r, T, th):
        """Encolhe a casca onde um obstáculo (braço caído, outra peça) passaria por ela nas poses
        calmas; nunca abaixo do corpo em repouso (self.piso: pontos da região na pose de ligação)."""
        if self.obst is None or not len(self.obst):
            return r
        to, xo, yo = self.cil(self.obst)
        phio, rhoo = np.arctan2(yo, xo), np.hypot(xo, yo)
        tp, xp, yp = self.cil(self.piso)
        phip, rhop = np.arctan2(yp, xp), np.hypot(xp, yp)
        J, K = r.shape
        d_ang = th[1] - th[0]
        r2 = r.copy()
        pisos = np.zeros_like(r)
        for j in range(J):
            passo = (T[j, -1] - T[j, 0]) / max(K - 1, 1)
            for k in range(K):
                da = np.abs(np.angle(np.exp(1j * (phio - th[j]))))
                m = (da < d_ang * 0.6) & (np.abs(to - T[j, k]) < passo * 0.6)
                if not m.any():
                    continue
                lim = rhoo[m].min() - FOLGA_OBSTACULO
                dp = np.angle(np.exp(1j * (phip - th[j])))
                mp = (np.abs(dp) < d_ang * 0.6) & (np.abs(tp - T[j, k]) < passo * 0.6)
                piso = (rhop[mp] * np.cos(dp[mp])).max() + 0.004 if mp.any() else 0.0
                r2[j, k] = max(min(r[j, k], lim), piso)
                pisos[j, k] = piso
        # alisa os dentes que o recorte deixou (sem voltar a crescer onde foi recortado)
        for _ in range(2):
            viz = r2.copy()
            if self.arco is None:
                viz = 0.5 * r2 + 0.25 * (np.roll(r2, 1, 0) + np.roll(r2, -1, 0))
            else:
                viz[1:-1] = 0.5 * r2[1:-1] + 0.25 * (r2[:-2] + r2[2:])
            r2 = np.maximum(np.minimum(r2, viz + 0.002), pisos)
        return r2

    def _grade(self):
        th, r, T = self.th, self.r, self.T
        dirs = np.cos(th)[:, None, None] * self.f + np.sin(th)[:, None, None] * self.s
        self.grade = self.h + T[..., None] * self.a + r[..., None] * dirs
        if self.topo is not None:
            # ápice do elmo (a pontinha do bacinete), acima do último anel da cúpula
            Tl = T[:, -1].max()
            topo_c = Tl + self.altura_cupula * (1 - 0.82) + self.topo
            self.apice = self.h + self.a * topo_c + np.mean(r[:, -1, None] * dirs[:, -1], axis=0)

    # ---- tabela densa para testes de dentro/fora ----------------------------------------------
    def tabela(self, A=360):
        phi = np.arange(A) * TAU / A
        J, K = self.r.shape
        th = self.th
        Rt = np.full((K, A), np.nan)
        Tt = np.full((K, A), np.nan)
        for k in range(K):
            x = self.r[:, k] * np.cos(th)
            y = self.r[:, k] * np.sin(th)
            tt = self.T[:, k]
            arestas = [(j, (j + 1) % J) for j in range(J if self.arco is None else J - 1)]
            for (i0, i1) in arestas:
                # interseção do raio phi com a aresta (i0,i1)
                ex, ey = x[i1] - x[i0], y[i1] - y[i0]
                dx, dy = np.cos(phi), np.sin(phi)
                den = dx * ey - dy * ex
                with np.errstate(divide='ignore', invalid='ignore'):
                    u = (x[i0] * ey - y[i0] * ex) / den       # distância no raio
                    v = (x[i0] * dy - y[i0] * dx) / den        # parâmetro na aresta
                ok = (u > 0) & (v >= -1e-9) & (v <= 1 + 1e-9) & np.isnan(Rt[k])
                Rt[k, ok] = u[ok]
                Tt[k, ok] = tt[i0] + v[ok] * (tt[i1] - tt[i0])
        self.tab_R, self.tab_T, self.tab_A = Rt, Tt, A

    def distancia(self, p):
        """Para pontos p (... x 3): (d, dentro_do_trecho, t_rel). d = raio da casca - raio do ponto
        (positivo = dentro). dentro_do_trecho: o ponto está na faixa coberta (ângulo e altura)."""
        t, x, y = self.cil(p)
        phi = np.mod(np.arctan2(y, x), TAU)
        idx = np.round(phi / TAU * self.tab_A).astype(int) % self.tab_A
        R, T = self.tab_R[:, idx], self.tab_T[:, idx]       # K x ...
        rho = np.hypot(x, y)
        K = R.shape[0]
        rr = np.full(t.shape, np.nan)
        cob = np.zeros(t.shape, bool)
        borda = np.full(t.shape, np.inf)
        for k in range(K - 1):
            lo, hi = T[k], T[k + 1]
            m = (t >= lo) & (t <= hi) & ~np.isnan(R[k])
            w = np.where(m, (t - lo) / np.where(hi - lo == 0, 1, hi - lo), 0)
            rr = np.where(m, R[k] * (1 - w) + R[k + 1] * w, rr)
            cob |= m
        if self.topo is not None:
            ta = (self.apice - self.h) @ self.a
            m = (t > T[-1]) & (t <= ta) & ~np.isnan(R[-1])
            w = np.where(m, (t - T[-1]) / np.maximum(ta - T[-1], 1e-6), 0)
            rr = np.where(m, R[-1] * (1 - w), rr)
            cob |= m
            borda = np.where(cob, t - T[0], np.inf)
        else:
            borda = np.where(cob, np.minimum(t - T[0], T[-1] - t), np.inf)
        d = rr - rho
        return d, cob, borda


class Casca(Segmento):
    """Casca com pesos de osso tirados do corpo (deforma junto com ele, como uma brigantina).
    O raio começa no corpo em repouso + folga e cresce onde a simulação de todas as poses mostra o
    corpo encostando; encolhe onde o braço caído entraria nela nas poses calmas."""

    OSSOS = ("pelvis", "spine_01", "spine_02", "spine_03", "clavicle_l", "clavicle_r",
             "upperarm_l", "upperarm_r")

    def pesos_do_corpo(self, P, regiao):
        g = self.grade.reshape(-1, 3)
        Rr = P.R[regiao]
        D = np.linalg.norm(g[:, None] - Rr[None], axis=2)
        viz = np.argsort(D, axis=1)[:, :10]
        dv = np.take_along_axis(D, viz, 1)
        w = np.exp(-(dv / 0.04) ** 2)[..., None] * P.W[regiao][viz]      # n x 10 x ossos
        W = w.sum(1)
        ok = np.array([n in self.OSSOS for n in P.nomes])
        W[:, ~ok] = 0
        J, K = self.grade.shape[:2]
        W = W.reshape(J, K, -1)
        for _ in range(2):   # suaviza na grade: placa não deve mudar de osso de um vértice ao outro
            Wl = np.roll(W, 1, 0) + np.roll(W, -1, 0)
            Wk = W.copy(); Wk[:, 1:-1] = W[:, :-2] + W[:, 2:]; Wk[:, 0] = 2 * W[:, 1]; Wk[:, -1] = 2 * W[:, -2]
            W = 0.5 * W + 0.125 * Wl + 0.125 * Wk
        W = W.reshape(J * K, -1)
        W /= W.sum(1, keepdims=True)
        W[W < 0.02] = 0
        self.W = W / W.sum(1, keepdims=True)

    def deformar(self, P, sel, pts=None, W=None):
        """LBS dos pontos (n x 3, repouso) com pesos W (n x ossos) em cada pose de sel -> F x n x 3."""
        pts = self.grade.reshape(-1, 3) if pts is None else pts
        W = self.W if W is None else W
        usados = np.where(W.sum(0) > 0)[0]
        S = P.B[sel][:, usados] @ np.linalg.inv(P.RB[usados])[None]      # F x u x 4 x 4
        M = np.einsum('nu,fuij->fnij', W[:, usados], S)
        return np.einsum('fnij,nj->fni', M[..., :3, :3], pts) + M[..., :3, 3]

    def normais(self, G):
        """G: F x J x K x 3 -> normais para fora por vértice."""
        dj = np.roll(G, -1, 1) - np.roll(G, 1, 1)
        dk = np.zeros_like(G)
        dk[:, :, 1:-1] = G[:, :, 2:] - G[:, :, :-2]
        dk[:, :, 0] = G[:, :, 1] - G[:, :, 0]
        dk[:, :, -1] = G[:, :, -1] - G[:, :, -2]
        n = np.cross(dj, dk)   # volta (sentido de th) x eixo = para fora
        n /= np.linalg.norm(n, axis=-1, keepdims=True)
        return n

    def distancias(self, P, sel, pts_corpo):
        """Para pontos do corpo (F x m x 3, já deformados): distância assinada até a casca
        (positivo = fora) e o vértice da grade mais perto, e se ele está numa borda."""
        J, K = self.grade.shape[:2]
        G = self.deformar(P, sel).reshape(-1, J, K, 3)
        Nn = self.normais(G).reshape(len(G), J * K, 3)
        G = G.reshape(len(G), J * K, 3)
        out_s = np.empty(pts_corpo.shape[:2]); out_i = np.empty(pts_corpo.shape[:2], int)
        for f in range(len(G)):
            D = np.linalg.norm(pts_corpo[f][:, None] - G[f][None], axis=2)
            i = np.argmin(D, 1)
            out_i[f] = i
            out_s[f] = np.einsum('mc,mc->m', pts_corpo[f] - G[f][i], Nn[f][i])
        k = out_i % K
        borda = (k == 0) | (k == K - 1)
        return out_s, out_i, borda

    def ajustar_simulando(self, P, regiao, obst_idx, iter=10, folga=0.014):
        th = self.angulos()
        J, K = len(th), self.n_anel
        T = np.array([np.linspace(self.t0(a), self.t1(a), K) for a in th])
        self.th, self.T = th, T
        # raio inicial: corpo em repouso (piso) + folga, com o polígono de apoio
        t, x, y = self.cil(self.piso)
        phi = np.arctan2(y, x)
        d_ang = th[1] - th[0]
        r = np.full((J, K), np.nan)
        for j in range(J):
            passo = (T[j, -1] - T[j, 0]) / max(K - 1, 1)
            perto = np.abs(np.angle(np.exp(1j * (phi - th[j])))) < 1.2
            for k in range(K):
                m = (np.abs(t - T[j, k]) <= passo) & perto
                if m.sum() < 3:
                    continue
                us = [th[j] - d_ang / 2, th[j] + d_ang / 2]
                hs = [np.max(x[m] * np.cos(u) + y[m] * np.sin(u)) for u in us]
                A = np.array([[np.cos(u), np.sin(u)] for u in us])
                p2 = np.linalg.solve(A, hs)
                r[j, k] = p2 @ np.array([np.cos(th[j]), np.sin(th[j])])
        for k in range(K):   # anéis sem pontos (beira do decote): copia o anel de baixo
            vaz = np.isnan(r[:, k])
            if vaz.any():
                r[vaz, k] = r[vaz, k - 1] if k > 0 else np.nanmean(r[:, k])
        self.r_piso = r + 0.004
        self.r = r + folga
        self._grade()
        self.pesos_do_corpo(P, regiao)
        sel = P.jogo
        corpo = P.V[sel][:, regiao]
        calmo = P.calmo[sel]
        extremo = P.extremo[sel]
        # pontos do corpo dentro da faixa coberta (em repouso), para não contar os da boca do tubo
        tr, xr, yr = self.cil(P.R[regiao])
        phr = np.mod(np.arctan2(yr, xr) - th[0], TAU)
        jr = np.round(phr / d_ang).astype(int) % J
        dentro = (tr > T[jr, 0] + 0.012) & (tr < T[jr, -1] - 0.012)
        bracos = P.V[sel & P.calmo][:, obst_idx]
        for it in range(iter):
            s, i, borda = self.distancias(P, sel, corpo)
            s = s - np.where(extremo, TOL_EXTREMO, 0.0)[:, None]
            viol = np.zeros(J * K)
            # (a faixa coberta já é decidida pela posição em repouso; o anel da borda também conta)
            ok = np.broadcast_to(dentro[None], s.shape)
            np.maximum.at(viol, i[ok], s[ok] + 0.004)
            # braços (poses calmas): onde entram na casca, encolhe
            so, io, bo = self.distancias(P, sel & P.calmo, bracos)
            enc = np.zeros(J * K)
            ok2 = ~bo & (so < FOLGA_OBSTACULO)
            np.maximum.at(enc, io[ok2], FOLGA_OBSTACULO - so[ok2])
            # crescer e encolher disputam os mesmos vértices na axila: o desvio do braço perde força a
            # cada volta e some nas últimas, senão a casca nunca assenta e a camisa vaza por ela
            enc *= max(0.0, 0.5 - 0.125 * it)
            viol, enc = viol.reshape(J, K), enc.reshape(J, K)
            n_v, n_e = int((viol > 0.0005).sum()), int((enc > 0.0005).sum())
            print("   %s iter %d: crescer %d vértices (máx %.3f), encolher %d (máx %.3f)" % (
                self.nome, it, n_v, viol.max(), n_e, enc.max()))
            if n_v == 0 and n_e == 0:
                break
            # cobrir o corpo vem antes de desviar do braço (o braço encosta, mas o peito não vaza)
            self.r = np.maximum(self.r + np.where(viol > 0, viol, -enc), self.r_piso)
            # as poses não são simétricas (a espada está na direita), mas a couraça é: vale o lado maior
            self.r = np.maximum(self.r, self.r[-np.arange(J) % J])
            self._grade()
        if self.quilha:
            self.r[self.indice_frente()] += self.quilha
            self._grade()

    def indice_frente(self):
        return int(np.argmin(np.abs(np.angle(np.exp(1j * self.th)))))


def arestas_grade(seg):
    J, K = seg.grade.shape[:2]
    ids = np.arange(J * K).reshape(J, K)
    e = [np.stack([ids[:, :-1].ravel(), ids[:, 1:].ravel()], 1)]
    jj = list(range(J)) + ([0] if seg.arco is None else [])
    e.append(np.stack([ids[jj[:-1]].ravel(), ids[jj[1:]].ravel()], 1))
    return np.concatenate(e)


def grade_nas_poses(P, A, sel):
    """Vértices da grade de A em cada pose de sel (F x n x 3, espaço do mundo)."""
    if isinstance(A, Casca):
        return A.deformar(P, sel)
    M = P.mov(P.osso(A.osso))[sel]
    g = A.grade.reshape(-1, 3)
    return np.einsum('fij,nj->fni', M[:, :3, :3], g) + M[:, None, :3, 3]


def checar_pecas(P, A, Bseg, margem_borda=0.012):
    """Arestas da casca A atravessando a parede da casca B. Devolve (poses calmas, todas, prof máx calma)."""
    sel = P.jogo
    mundo = grade_nas_poses(P, A, sel)
    calmo = P.calmo[sel]
    if isinstance(Bseg, Casca):
        s, i, borda = Bseg.distancias(P, sel, mundo)
        prof = np.where(~borda & (s < -0.003), -s, 0).max(axis=1)
        return int((prof[calmo] > 0.003).sum()), int((prof > 0.003).sum()), float(prof[calmo].max())
    M = P.rel(P.osso(Bseg.osso))[sel]
    pts = np.einsum('fij,fnj->fni', M[:, :3, :3], mundo) + M[:, None, :3, 3]
    d, cob, borda = Bseg.distancia(pts)
    e = arestas_grade(A)
    cr = cob[:, e[:, 0]] & cob[:, e[:, 1]] & (np.sign(d[:, e[:, 0]]) != np.sign(d[:, e[:, 1]])) & \
        (np.minimum(borda[:, e[:, 0]], borda[:, e[:, 1]]) > margem_borda)
    prof = np.where(cr, np.minimum(np.abs(d[:, e[:, 0]]), np.abs(d[:, e[:, 1]])), 0).max(axis=1)
    return int((prof[calmo] > 0.003).sum()), int((prof > 0.003).sum()), float(prof[calmo].max() if calmo.any() else 0)


def checar_casca(P, seg, obst_idx):
    """Casca com pesos: corpo da região saindo por ela (todas as poses) e braços entrando (calmas)."""
    sel = P.jogo
    reg = seg.regiao
    s, i, borda = seg.distancias(P, sel, P.V[sel][:, reg])
    J, K = seg.grade.shape[:2]
    tr, xr, yr = seg.cil(P.R[reg])
    jr = np.round(np.mod(np.arctan2(yr, xr) - seg.th[0], TAU) / (seg.th[1] - seg.th[0])).astype(int) % J
    dentro = (tr > seg.T[jr, 0] + 0.012) & (tr < seg.T[jr, -1] - 0.012)
    fora = np.where(dentro[None], s, 0).max(axis=1) - np.where(P.extremo[sel], TOL_EXTREMO, 0)
    so, io, bo = seg.distancias(P, sel, P.V[sel][:, obst_idx])
    entra = np.where(~bo & (so < 0), -so, 0).max(axis=1)
    calmo = P.calmo[sel]
    clipes = P.clipes[sel]
    ruins = {}
    for c, v in zip(clipes, np.maximum(fora, np.where(calmo, entra, 0))):
        if v > 0.004:
            ruins[c] = max(ruins.get(c, 0), v)
    return (int((fora > 0.004).sum()), float(fora.max()), int((entra[calmo] > 0.004).sum()),
            float(entra[calmo].max()), int((entra > 0.004).sum()), sorted(ruins.items(), key=lambda kv: -kv[1])[:4])


def checar_corpo(P, seg, arestas_extra=None, margem_borda=0.015, so_jogo=True):
    """Arestas do corpo que atravessam a PAREDE da casca (não a boca do tubo) em cada pose.
    Devolve (n_poses_com_problema, profundidade p95/máx em metros, clipes piores)."""
    b = P.osso(seg.osso)
    sel = P.jogo if so_jogo else np.ones(len(P.V), bool)
    pts = P.no_osso(b, P.V[sel], sel)                # F x N x 3
    d, cob, borda = seg.distancia(pts)
    e = P.arestas
    da, db = d[:, e[:, 0]], d[:, e[:, 1]]
    ca, cb = cob[:, e[:, 0]], cob[:, e[:, 1]]
    ba, bb = borda[:, e[:, 0]], borda[:, e[:, 1]]
    cruza = ca & cb & (np.sign(da) != np.sign(db)) & (np.minimum(ba, bb) > margem_borda)
    prof = np.where(cruza, np.maximum(-da, -db), 0.0)
    # vértice da região que ficou de fora (dentro do trecho, fora da casca)
    reg = seg.regiao
    fora = np.zeros(d.shape[0])
    if reg is not None and len(reg):
        dr = np.where(cob[:, reg] & (borda[:, reg] > margem_borda), -d[:, reg], 0)
        fora = np.max(np.maximum(dr, 0), axis=1)
    # nas poses extremas o corpo pode encostar até TOL_EXTREMO: conta só o que passa disso
    por_pose = np.maximum(prof.max(axis=1), fora) - np.where(P.extremo[sel], TOL_EXTREMO, 0.0)
    clipes = P.clipes[sel]
    ruins = {}
    for c, v in zip(clipes, por_pose):
        if v > 0.004:
            ruins[c] = max(ruins.get(c, 0), v)
    calmo = P.calmo[sel]
    return (int((por_pose > 0.004).sum()), float(np.percentile(np.maximum(por_pose, 0), 95)),
            float(por_pose.max()), sorted(ruins.items(), key=lambda kv: -kv[1])[:4],
            int((por_pose[calmo] > 0.004).sum()), float(por_pose[calmo].max()))
