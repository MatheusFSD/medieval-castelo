class_name ArvoreCor
extends RefCounted
## Paletas das árvores e arbustos (Fear & Hunger: casca quase preta, copa verde-oliva escura, nada vivo).
## A cor vai nos vértices (sRGB); a superfície "madeira" ainda multiplica pela textura de madeira.

## casca: pé do tronco (úmido, escuro); casca_alta: pontas dos galhos (cinza-marrom seco);
## folha_baixo / folha_topo: de baixo para cima em cada blob.
const PALETAS := {
	"sombria": {"casca": Color(0.30, 0.25, 0.22), "casca_alta": Color(0.50, 0.45, 0.39),
		"folha_baixo": Color(0.025, 0.035, 0.018), "folha_topo": Color(0.085, 0.11, 0.04)},
	"doente": {"casca": Color(0.34, 0.29, 0.23), "casca_alta": Color(0.52, 0.47, 0.38),
		"folha_baixo": Color(0.06, 0.055, 0.025), "folha_topo": Color(0.15, 0.13, 0.055)},
	"carvao": {"casca": Color(0.17, 0.15, 0.14), "casca_alta": Color(0.30, 0.27, 0.24),
		"folha_baixo": Color(0.02, 0.025, 0.02), "folha_topo": Color(0.055, 0.065, 0.04)},
	"umida": {"casca": Color(0.26, 0.27, 0.22), "casca_alta": Color(0.42, 0.43, 0.35),
		"folha_baixo": Color(0.02, 0.04, 0.025), "folha_topo": Color(0.07, 0.12, 0.065)},
}


static func nomes() -> Array:
	return PALETAS.keys()


static func paleta(nome: String) -> Dictionary:
	return PALETAS.get(nome, PALETAS["sombria"])


## Escurece uma cor pelo desgaste (madeira morta/podre fica mais escura e mais acinzentada).
static func escurecer(c: Color, desgaste: float) -> Color:
	var cinza := (c.r + c.g + c.b) / 3.0
	return c.lerp(Color(cinza, cinza, cinza), desgaste * 0.35) * lerpf(1.0, 0.62, desgaste)
