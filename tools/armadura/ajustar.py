"""Ajusta todas as peças e mede atravessamentos (relatório no terminal). Importado pelo construir_blend.py;
sozinho serve para conferir as medidas depois de mexer em pecas.py:

  blender -b --factory-startup --python tools/armadura/ajustar.py
"""
import sys, os, time
AQUI = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, AQUI)
import numpy as np
import importlib, geo, pecas
importlib.reload(geo); importlib.reload(pecas)
from geo import Poses, checar_corpo, checar_pecas, checar_casca, Casca
from pecas import especificar, nuvem, espelhar, mover_para, obstaculos, piso, regioes, indices_grupo

ANINHAR = {  # peça de fora: (peça de dentro, anel da borda que entra por baixo dela) — telhas
    "Ombreira_E": [("Bracal_E", 0)],
    "Joelheira_E": [("Greva_E", 0)],
}
ORDEM = ["Peitoral", "Bracal_E", "Ombreira_E",
         "Bracadeira_E", "Coxote_E", "Greva_E", "Joelheira_E", "Elmo"]


def inflar(seg, anel, quanto=0.008):
    """Pontos de um anel da grade empurrados para fora do eixo (o friso da borda ocupa espaço)."""
    g = seg.grade[:, anel]
    t, x, y = seg.cil(g)
    rho = np.hypot(x, y)[:, None]
    radial = (g - seg.h - t[:, None] * seg.a) / np.maximum(rho, 1e-6)
    return g + radial * quanto


def ajustar_tudo(P, verbose=True):
    specs = {s.nome: (s, k, sim) for s, k, sim in especificar(P)}
    prontos = {}
    for nome in ORDEM:
        seg, chave, sim = specs[nome]
        seg.chave = chave
        if isinstance(seg, Casca):
            seg.regiao = np.where(regioes(P)[chave])[0]
            seg.piso = piso(P, seg, chave, False)
            seg.ajustar_simulando(P, seg.regiao, indices_grupo(P, "bracos"))
            prontos[nome] = seg
            continue
        extras = []
        calmo = P.calmo[P.jogo]
        for dentro, anel in ANINHAR.get(nome, []):
            d = prontos[dentro]
            extras.append(mover_para(P, d.osso, seg.osso, inflar(d, anel))[calmo])
            if sim:
                # o lado direito também (espelhado), para a peça servir dos dois lados
                dr = prontos[dentro + "_espelho"]
                pr = mover_para(P, dr.osso, seg.osso[:-1] + "r", inflar(dr, anel))[calmo]
                # leva do repouso do osso direito para o esquerdo por espelho
                pr = pr * np.array([-1.0, 1, 1])
                extras.append(pr)
        seg.extra = extras
        seg.obst = obstaculos(P, seg, sim, prontos)
        seg.piso = piso(P, seg, chave, sim)
        nuv, fl, reg = nuvem(P, seg, chave, sim)
        seg.regiao = reg
        seg.ajustar(nuv, fl)
        seg.tabela()
        prontos[nome] = seg
        if sim:
            prontos[nome + "_espelho"] = espelhar(seg, P)
    return prontos


if __name__ == "__main__":
    t0 = time.time()
    P = Poses(os.path.join(AQUI, "_cache", "poses.npz"))
    prontos = ajustar_tudo(P)
    print("ajuste em %.1fs" % (time.time() - t0))
    for nome, seg in prontos.items():
        if isinstance(seg, Casca):
            nf, mf, nc, mc, nt, piores = checar_casca(P, seg, indices_grupo(P, "bracos"))
            print("%-22s r=%.3f..%.3f  corpo_saindo=%d poses (máx %.3f)  braço_entrando calmas=%d (máx %.3f) todas=%d  %s" % (
                seg.nome, seg.r.min(), seg.r.max(), nf, mf, nc, mc, nt, ", ".join("%s %.3f" % kv for kv in piores)))
            for j in range(len(seg.th)):
                print("   th=%5.2f  " % seg.th[j] + " ".join("%.3f" % v for v in seg.r[j]))
            continue
        n, p95, mx, piores, nc, mc = checar_corpo(P, seg)
        print("%-22s r=%.3f..%.3f  poses_ruins=%3d (calmas %d, máx %.3f) p95=%.4f max=%.4f  %s" % (
            seg.nome, seg.r.min(), seg.r.max(), n, nc, mc, p95, mx,
            ", ".join("%s %.3f" % kv for kv in piores)))
    segs = [s for s in prontos.values()]
    print("PEÇA x PEÇA (poses calmas com atravessamento / todas / prof. calma)")
    for A in segs:
        for Bs in segs:
            if A is Bs or A.osso == Bs.osso:
                continue
            c, t, pr = checar_pecas(P, A, Bs)
            if t:
                print("   %-20s atravessa %-20s calmas=%3d todas=%3d prof=%.3f" % (A.nome, Bs.nome, c, t, pr))
