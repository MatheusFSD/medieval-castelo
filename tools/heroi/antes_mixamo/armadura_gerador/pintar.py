"""Textura da armadura em pixel art: detalhe (luz e sombra, cinza) + regiões (R = índice * 16).
Mesma convenção do camponês: o shader faz cor * detalhe * 2 (linear); detalhe = 0.5 * f^2.2 dá um
multiplicador f na tela. Regiões: 0 placa | 1 rebite/fivela | 2 couro | 3 forro (acolchoado)."""
import numpy as np
from malha import FRISO_UV, LARG_FRISO_M

PLACA, REBITE, COURO, FORRO = 0, 1, 2, 3


def tela(f):
    return np.clip(0.5 * np.asarray(f, float) ** 2.2, 0.0, 1.0)


class Tela:
    """Pinta numa peça usando coordenadas locais em metros (u ao redor, v ao longo)."""

    def __init__(self, det, reg, m, tam):
        self.det, self.reg, self.m, self.tam = det, reg, m, tam
        ox, oy, (w, h) = m.caixa_px
        self.ox, self.oy, self.esc = ox, oy, m.px_por_m
        self.w, self.h = int(np.ceil(w)), int(np.ceil(h))

    def px(self, u, v):
        x = int(np.floor(self.ox + (u - self.m.uv_min[0]) * self.esc))
        y = int(np.floor(self.oy + (v - self.m.uv_min[1]) * self.esc))
        return x, y

    def ponto(self, u, v, f, regiao=None):
        x, y = self.px(u, v)
        if 0 <= x < self.tam and 0 <= y < self.tam:
            self.det[y, x] = tela(f)
            if regiao is not None:
                self.reg[y, x] = regiao

    def rebite(self, u, v):
        """2x2: brilho em cima à esquerda, sombra embaixo à direita."""
        x, y = self.px(u, v)
        for dx, dy, f in [(0, 0, 1.45), (1, 0, 1.15), (0, 1, 1.15), (1, 1, 0.8)]:
            if 0 <= x + dx < self.tam and 0 <= y + dy < self.tam:
                self.det[y + dy, x + dx] = tela(f)
                self.reg[y + dy, x + dx] = REBITE
        for dx, dy in [(2, 1), (1, 2), (2, 2)]:
            if 0 <= x + dx < self.tam and 0 <= y + dy < self.tam and self.reg[y + dy, x + dx] == PLACA:
                self.det[y + dy, x + dx] = tela(0.62)


def pintar(malhas, tam=256, semente=11):
    det = np.full((tam, tam), tela(1.0))
    reg = np.zeros((tam, tam), np.uint8)
    rng = np.random.default_rng(semente)
    for m in malhas:
        if hasattr(m, "fonte"):
            continue
        T = Tela(det, reg, m, tam)
        L = LARG_FRISO_M
        larg, alt = m.larg, m.alt
        topo_v = alt + (0.05 if m.cupula else 0.0)
        # ---- cada pixel da caixa (com 2 px de sangria) ------------------------------------------
        for y in range(T.oy - 2, T.oy + T.h + 2):
            for x in range(T.ox - 2, T.ox + T.w + 2):
                if not (0 <= x < tam and 0 <= y < tam):
                    continue
                u = m.uv_min[0] + (x + 0.5 - T.ox) / T.esc
                v = m.uv_min[1] + (y + 0.5 - T.oy) / T.esc
                u = min(max(u, m.uv_min[0]), m.uv_max[0])
                v = min(max(v, m.uv_min[1]), m.uv_max[1])
                # distância para fora da placa (faixa do friso)
                d = 0.0
                if v < 0:
                    d = max(d, -v)
                if v > alt and not m.cupula:
                    d = max(d, v - alt)
                if not m.fechado:
                    d = max(d, -u, u - larg)
                if d > 0:
                    q = d / L
                    if q < FRISO_UV[1]:
                        f, r = 1.32, PLACA            # rolo da borda: pega luz
                    elif q < FRISO_UV[2]:
                        f, r = 0.78, PLACA            # lábio, já virando para dentro
                    else:
                        f, r = 0.85, FORRO            # por dentro: o acolchoado aparece
                    det[y, x], reg[y, x] = tela(f), r
                    continue
                # placa: martelado discreto (3 tons) e um friso escuro junto da borda
                e = min(v, alt - v) if not m.cupula else v
                if not m.fechado:
                    e = min(e, u, larg - u)
                f = [0.97, 1.0, 1.0, 1.0, 1.03][rng.integers(5)]
                if e < 0.6 / T.esc:
                    f = 0.66                          # vinco junto do rolo da borda
                elif e < 1.6 / T.esc:
                    f = 0.9
                det[y, x], reg[y, x] = tela(f), PLACA
        nome = m.nome
        meio = larg / 2 if m.fechado else larg / 2
        # ---- detalhes por peça ------------------------------------------------------------------
        def ranhura(v0):
            """Linha de lâmina: sombra embaixo da sobreposição, brilho na beirada de cima."""
            u = 0.0
            while u <= larg:
                T.ponto(u, v0, 0.6)
                T.ponto(u, v0 + 1.0 / T.esc, 1.22)
                u += 0.5 / T.esc
        def rebites_linha(v0, passo, margem=0.012):
            n = max(int((larg - 2 * margem) / passo), 1)
            for i in range(n + 1):
                T.rebite(margem + i * (larg - 2 * margem) / n, v0)
        def crista(u0, v0, v1):
            v = v0
            while v <= v1:
                T.ponto(u0, v, 1.28)
                T.ponto(u0 + 1.0 / T.esc, v, 0.8)
                v += 0.5 / T.esc
        def correia(v0, u0, u1, fivela=True):
            larg_c = 3.0 / T.esc
            u = u0
            while u <= u1:
                for k in range(3):
                    vv = v0 + k / T.esc
                    T.ponto(u, vv, [0.9, 1.05, 0.8][k], COURO)
                u += 0.5 / T.esc
            # pontos de costura
            u = u0 + 1.0 / T.esc
            while u < u1:
                T.ponto(u, v0 + 1.0 / T.esc, 0.72, COURO)
                u += 3.0 / T.esc
            if fivela:
                x, y = T.px(u1, v0)
                for dx in range(3):
                    for dy in range(3):
                        borda = dx in (0, 2) or dy in (0, 2)
                        if borda and 0 <= x + dx < tam and 0 <= y + dy < tam:
                            det[y + dy, x + dx] = tela(1.3 if dy == 0 else 0.95)
                            reg[y + dy, x + dx] = REBITE
        if nome == "Peitoral":
            crista(meio, 0.012, alt - 0.03)
            for vl in (0.075, 0.15):        # lâminas da fralda (barriga)
                ranhura(vl)
                for du in (-0.13, -0.065, 0.065, 0.13):
                    T.rebite(meio + du, vl + 2.0 / T.esc)
            rebites_linha(alt - 0.012, 0.05, margem=0.02)
            rebites_linha(0.012, 0.06, margem=0.02)
            # correias das costas (o peitoral fecha atrás: u ~ 0 e u ~ larg)
            for vv in (0.2, 0.31):
                correia(vv, 0.0, 0.045)
                correia(vv, larg - 0.05, larg, fivela=False)
        elif nome == "Ombreira_E":
            for k in (1, 2):
                ranhura(alt * k / 3)
            rebites_linha(alt * 0.5 / 3, 0.045)
            T.rebite(meio, alt - 0.012)
        elif nome == "Bracal_E":
            rebites_linha(0.012, 0.04)
            correia(alt * 0.5, 0.0, 0.03)
            correia(alt * 0.5, larg - 0.03, larg, fivela=False)
        elif nome == "Bracadeira_E":
            for vv in (alt * 0.25, alt * 0.7):
                correia(vv, 0.0, 0.035)
                correia(vv, larg - 0.035, larg, fivela=False)
            T.rebite(meio, 0.012); T.rebite(meio, alt - 0.014)
            crista(meio, 0.02, alt - 0.02)
        elif nome == "Coxote_E":
            ranhura(alt * 0.33)
            for vv in (alt * 0.2, alt * 0.62):
                correia(vv, 0.0, 0.03)
            rebites_linha(alt * 0.33 + 2.0 / T.esc, 0.05)
        elif nome == "Greva_E":
            crista(meio, 0.015, alt - 0.015)
            for vv in (alt * 0.2, alt * 0.75):
                correia(vv, 0.0, 0.04)
                correia(vv, larg - 0.04, larg, fivela=False)
            rebites_linha(0.012, 0.05)
        elif nome == "Joelheira_E":
            cu, cv, raio = meio, alt * 0.5, 0.024   # roseta no centro da joelheira
            x0, y0 = T.px(cu, cv)
            rp = raio * T.esc
            for dy in range(-int(rp) - 1, int(rp) + 2):
                for dx in range(-int(rp) - 1, int(rp) + 2):
                    dd = np.hypot(dx, dy)
                    if abs(dd - rp) < 0.6 and 0 <= x0 + dx < tam and 0 <= y0 + dy < tam:
                        det[y0 + dy, x0 + dx] = tela(1.3 if dy < 0 else 0.7)
            T.rebite(cu - 0.5 / T.esc, cv - 0.5 / T.esc)
            T.rebite(0.012, cv); T.rebite(larg - 0.016, cv)
        elif nome == "Elmo":
            # faixa da testa com rebites, crista da frente até o topo e atrás
            for vv in np.arange(0.006, 0.022, 0.5 / T.esc):
                u = 0.0
                while u <= larg:
                    x, y = T.px(u, vv)
                    if 0 <= x < tam and 0 <= y < tam:
                        det[y, x] = tela(0.88)
                    u += 0.5 / T.esc
            ranhura(0.022)
            rebites_linha(0.012, 0.04, margem=0.01)
            crista(meio, 0.024, alt + 0.045)
            crista(0.0, 0.024, alt + 0.045)
        # ---- desgaste: riscos curtos e manchas -------------------------------------------------
        area_px = T.w * T.h
        for _ in range(int(area_px * 0.0025)):
            u = rng.uniform(0.01, larg - 0.01)
            v = rng.uniform(0.01, max(topo_v - 0.01, 0.011))
            dx, dy = rng.choice([-1, 1]), rng.choice([-1, 1])
            for k in range(rng.integers(2, 4)):
                x, y = T.px(u, v)
                x, y = x + dx * k, y + dy * k
                if 0 <= x < tam and 0 <= y < tam and reg[y, x] == PLACA:
                    det[y, x] = tela(1.18)
        for _ in range(int(area_px * 0.003)):
            x, y = T.px(rng.uniform(0, larg), rng.uniform(0, topo_v))
            if 0 <= x < tam and 0 <= y < tam and reg[y, x] == PLACA:
                det[y, x] = tela(0.86)
    return det, reg
