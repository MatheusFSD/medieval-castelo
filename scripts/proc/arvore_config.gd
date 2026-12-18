class_name ArvoreConfig
extends RefCounted
## Receita de ramificação de cada tipo de árvore. Cada NÍVEL descreve como o galho daquele nível é desenhado
## (passo, curvatura fBm, tropismo, garra) e como nascem os filhos dele (quantidade, abertura, comprimento e
## raio relativos ao pai, onde começam). Nível 0 = tronco (ou haste, nos arbustos).
##   passo   metros por segmento (mais curto = mais curvo e mais triângulos)
##   afila   expoente do afilamento (raio cai até a ponta; menor = fica grosso mais tempo)
##   curv    força do ruído fBm que entorta o galho (por metro)
##   trop    gravitropismo (por metro): > 0 sobe (vivo), < 0 pende (morto)
##   garra   giro por segmento (rad) que enrola a ponta como garra
##   n       filhos "base" (escalam com `detalhes`)  a0/a1  abertura (graus) em relação ao pai: a1 embaixo, a0 no alto
##   c0/c1   comprimento do filho / comprimento do pai    rf  raio do filho / raio do pai no ponto de saída
##   ini     fração do pai onde os filhos começam a nascer
##   fork    filhos na PONTA do galho (bifurcação: a ponta fica grossa, rfim = raio da ponta / raio da base,
##           e `fang` é a abertura em graus); 0 = o galho afina até virar ponta


static func _nv(passo: float, max_seg: int, afila: float, curv: float, trop: float, garra: float,
		n: float, a0: float, a1: float, c0: float, c1: float, rf: float, ini: float, fork := 0, rfim := 0.0, fang := 30.0) -> Dictionary:
	return {"passo": passo, "max_seg": max_seg, "afila": afila, "curv": curv, "trop": trop, "garra": garra,
		"n": n, "a0": deg_to_rad(a0), "a1": deg_to_rad(a1), "c0": c0, "c1": c1, "rf": rf, "ini": ini,
		"fork": fork, "rfim": rfim, "fang": deg_to_rad(fang)}


## Config do tipo (parâmetros já normalizados). Campos fora dos níveis:
##   hastes      troncos paralelos saindo da base (arbustos); 1 = árvore
##   tronco_frac comprimento do tronco / altura        copa  se leva blobs de folhagem (raio em m, nível mínimo)
##   forca       força um galho horizontal grosso (árvore dos enforcados)
static func de(q: Dictionary) -> Dictionary:
	match q.tipo:
		"arvore_morta":
			return {"hastes": 1, "tronco_frac": 0.60, "zig": 0.35, "copa": false, "forca": false, "niveis": [
				_nv(1.1, 6, 0.5, 0.22, 0.05, 0.0, 4.0, 30.0, 65.0, 0.30, 0.55, 0.68, 0.45, 3, 0.42, 30.0),
				_nv(0.9, 4, 0.55, 0.8, -0.10, 0.0, 3.0, 30.0, 65.0, 0.40, 0.70, 0.68, 0.30, 2, 0.30, 35.0),
				_nv(0.6, 3, 0.6, 1.0, -0.18, 0.25, 2.0, 28.0, 60.0, 0.40, 0.75, 0.70, 0.30, 2, 0.25, 38.0),
				_nv(0.45, 2, 0.7, 1.2, -0.20, 0.35, 2.0, 28.0, 55.0, 0.45, 0.80, 0.70, 0.35),
				_nv(0.35, 1, 0.8, 1.2, -0.20, 0.35, 0.0, 28.0, 55.0, 0.45, 0.80, 0.70, 0.35)]}
		"arvore_enforcados":
			return {"hastes": 1, "tronco_frac": 0.72, "copa": false, "forca": true, "niveis": [
				_nv(1.2, 6, 0.5, 0.20, 0.05, 0.0, 3.0, 35.0, 70.0, 0.22, 0.45, 0.62, 0.30, 2, 0.42, 22.0),
				_nv(0.9, 5, 0.6, 0.5, -0.06, 0.0, 3.0, 30.0, 60.0, 0.40, 0.70, 0.68, 0.30, 1, 0.3, 30.0),
				_nv(0.55, 3, 0.7, 1.0, -0.18, 0.25, 2.0, 28.0, 60.0, 0.40, 0.75, 0.70, 0.30, 1, 0.25, 35.0),
				_nv(0.45, 2, 0.8, 1.2, -0.22, 0.35, 0.0, 28.0, 55.0, 0.45, 0.80, 0.70, 0.35),
				_nv(0.35, 1, 0.8, 1.2, -0.22, 0.35, 0.0, 28.0, 55.0, 0.45, 0.80, 0.70, 0.35)]}
		"arvore_retorcida":
			return {"hastes": 1, "tronco_frac": 0.55, "copa": true, "copa_raio": 0.95, "copa_nivel": 2, "forca": false, "niveis": [
				_nv(0.9, 8, 0.5, 0.35, 0.0, 0.0, 3.0, 45.0, 80.0, 0.40, 0.75, 0.68, 0.45, 2, 0.42, 40.0),
				_nv(0.75, 5, 0.6, 0.9, -0.08, 0.0, 2.0, 35.0, 70.0, 0.45, 0.80, 0.68, 0.30, 1, 0.3, 35.0),
				_nv(0.55, 3, 0.7, 1.1, -0.12, 0.15, 2.0, 30.0, 60.0, 0.45, 0.80, 0.70, 0.30),
				_nv(0.45, 2, 0.8, 1.2, -0.16, 0.30, 2.0, 30.0, 55.0, 0.50, 0.85, 0.70, 0.35),
				_nv(0.35, 1, 0.8, 1.2, -0.16, 0.30, 0.0, 30.0, 55.0, 0.50, 0.85, 0.70, 0.35)]}
		"toco":
			return {"hastes": 1, "tronco_frac": 1.0, "raiz_escala": 0.55, "raiz_grossura": 1.45, "copa": false, "forca": false, "niveis": [
				_nv(0.5, 2, 0.8, 0.5, 0.0, 0.0, 0.0, 30.0, 55.0, 0.4, 0.6, 0.6, 0.4)]}
		"arbusto":
			return {"hastes": 5, "tronco_frac": 0.7, "tilt0": 0.15, "tilt1": 0.65, "copa": true, "copa_raio": 0.5, "copa_nivel": 0, "blobs_base": 2, "forca": false, "niveis": [
				_nv(0.45, 3, 0.8, 0.5, 0.05, 0.0, 0.0, 30.0, 55.0, 0.35, 0.55, 0.60, 0.40),
				_nv(0.3, 2, 0.9, 0.7, 0.04, 0.0, 0.0, 30.0, 55.0, 0.45, 0.8, 0.6, 0.4),
				_nv(0.3, 2, 0.9, 0.7, 0.04, 0.0, 0.0, 30.0, 55.0, 0.45, 0.8, 0.6, 0.4)]}
		"arbusto_seco":
			return {"hastes": 8, "tronco_frac": 0.8, "zig": 1.6, "tilt0": 0.3, "tilt1": 1.1, "copa": false, "forca": false, "niveis": [
				_nv(0.28, 4, 0.8, 1.8, -0.15, 0.2, 2.0, 40.0, 85.0, 0.40, 0.70, 0.68, 0.25),
				_nv(0.24, 3, 0.85, 2.2, -0.15, 0.28, 2.0, 30.0, 80.0, 0.45, 0.75, 0.68, 0.30),
				_nv(0.2, 2, 0.9, 1.7, -0.10, 0.30, 0.0, 30.0, 80.0, 0.45, 0.75, 0.65, 0.30)]}
		_:   # arvore_saudavel
			return {"hastes": 1, "tronco_frac": 0.52, "copa": true, "copa_raio": 1.3, "copa_nivel": 2, "forca": false, "niveis": [
				_nv(1.1, 6, 0.5, 0.15, 0.06, 0.0, 4.0, 32.0, 62.0, 0.50, 0.85, 0.66, 0.45, 2, 0.38, 30.0),
				_nv(0.9, 4, 0.6, 0.7, 0.05, 0.0, 3.0, 28.0, 58.0, 0.45, 0.75, 0.68, 0.35, 1, 0.25, 30.0),
				_nv(0.65, 3, 0.7, 0.9, 0.05, 0.0, 2.0, 30.0, 58.0, 0.50, 0.80, 0.68, 0.35),
				_nv(0.5, 2, 0.8, 1.0, 0.04, 0.0, 2.0, 30.0, 58.0, 0.50, 0.80, 0.68, 0.35),
				_nv(0.4, 1, 0.8, 1.0, 0.04, 0.0, 0.0, 30.0, 58.0, 0.50, 0.80, 0.68, 0.35)]}
