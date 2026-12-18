class_name ObjetoCor
extends RefCounted
## Paletas e cores dos objetos (Fear & Hunger: madeira escura e podre, ferro enferrujado, pedra manchada).
## Cores em sRGB nos vértices; "madeira" e "pedra" ainda multiplicam pela textura, "ferro" é só a cor.

const PALETAS := {
	"podre": {"madeira": Color(0.38, 0.34, 0.31), "ferro": Color(0.15, 0.11, 0.09), "ferrugem": Color(0.30, 0.15, 0.07),
		"pedra": Color(0.34, 0.33, 0.31), "corda": Color(0.24, 0.20, 0.14), "terra": Color(0.26, 0.21, 0.16)},
	"carvao": {"madeira": Color(0.19, 0.17, 0.16), "ferro": Color(0.11, 0.10, 0.09), "ferrugem": Color(0.22, 0.12, 0.07),
		"pedra": Color(0.30, 0.29, 0.28), "corda": Color(0.22, 0.19, 0.14), "terra": Color(0.16, 0.14, 0.12)},
	"umido": {"madeira": Color(0.32, 0.34, 0.28), "ferro": Color(0.13, 0.12, 0.10), "ferrugem": Color(0.26, 0.15, 0.08),
		"pedra": Color(0.36, 0.40, 0.35), "corda": Color(0.27, 0.27, 0.19), "terra": Color(0.17, 0.17, 0.12)},
	"palido": {"madeira": Color(0.58, 0.53, 0.46), "ferro": Color(0.20, 0.16, 0.13), "ferrugem": Color(0.36, 0.20, 0.10),
		"pedra": Color(0.60, 0.58, 0.54), "corda": Color(0.50, 0.44, 0.32), "terra": Color(0.30, 0.25, 0.19)},
}


static func nomes() -> Array:
	return PALETAS.keys()


static func paleta(nome: String) -> Dictionary:
	return PALETAS.get(nome, PALETAS["podre"])


## Superfícies de um objeto: uma Malha por material. As vazias não viram superfície na malha
## final, então todo objeto pode declarar todas sem custo.
static func partes() -> Dictionary:
	return {"madeira": MalhaProc.Malha.new(), "ferro": MalhaProc.Malha.new(),
		"pedra": MalhaProc.Malha.new(), "brasa": MalhaProc.Malha.new()}


## Tom de madeira de UMA peça: sorteio de brilho, mais escuro e acinzentado com o desgaste.
static func madeira(pal: Dictionary, rng: RandomNumberGenerator, desgaste: float) -> Color:
	var c: Color = pal.madeira
	var g := (c.r + c.g + c.b) / 3.0
	c = c.lerp(Color(g, g, g), desgaste * 0.3) * lerpf(1.0, 0.66, desgaste)
	return c * rng.randf_range(0.8, 1.12)


## Ferro: de escuro a ferrugem.
static func ferro(pal: Dictionary, rng: RandomNumberGenerator, ferrugem := 0.4) -> Color:
	return (pal.ferro as Color).lerp(pal.ferrugem, rng.randf() * ferrugem + 0.1)


static func pedra(pal: Dictionary, rng: RandomNumberGenerator) -> Color:
	return (pal.pedra as Color) * rng.randf_range(0.8, 1.1)


## Brasa, de carvão frio (0) a tiço vivo (1). Não passa de laranja: brasa branca é forja, e aqui
## é fogo esquecido. A emissão de verdade está no material, esta é só a cor da peça.
static func brasa(vivo: float) -> Color:
	var frio := Color(0.085, 0.070, 0.062)
	var quente := Color(1.0, 0.42, 0.10)
	return frio.lerp(quente, clampf(vivo, 0.0, 1.0) * clampf(vivo, 0.0, 1.0))


## Cor de uma peça escurecida (carvão/queimado).
static func queimar(c: Color, quanto: float) -> Color:
	return c * lerpf(1.0, 0.3, quanto)
