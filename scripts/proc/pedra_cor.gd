class_name PedraCor
extends RefCounted
## Paletas e pintura por vértice das pedras. Todas as paletas são escuras e dessaturadas, para
## combinar com a praça (muros em Color(0.52, 0.5, 0.47) e Color(0.35, 0.33, 0.3)). A cor vai nos
## vértices (sRGB) e o material compartilhado a multiplica pela textura de pedra.

## base: cor do corpo; variacao: para onde as manchas de ruído puxam; umido: pé da pedra (mais
## escuro, molhado); musgo: cobre as faces voltadas para cima (null = sem musgo).
const PALETAS := {
	"granito": {"base": Color(0.48, 0.47, 0.45), "variacao": Color(0.36, 0.35, 0.34), "umido": Color(0.26, 0.25, 0.24),
		"musgo": null, "musgo_forca": 0.0},
	"ardosia": {"base": Color(0.37, 0.39, 0.42), "variacao": Color(0.27, 0.29, 0.32), "umido": Color(0.19, 0.20, 0.23),
		"musgo": null, "musgo_forca": 0.0},
	"musgo": {"base": Color(0.45, 0.44, 0.40), "variacao": Color(0.34, 0.34, 0.30), "umido": Color(0.24, 0.25, 0.20),
		"musgo": Color(0.32, 0.37, 0.22), "musgo_forca": 0.8},
	"arenito_sujo": {"base": Color(0.50, 0.46, 0.40), "variacao": Color(0.38, 0.35, 0.31), "umido": Color(0.26, 0.24, 0.21),
		"musgo": null, "musgo_forca": 0.0},
}


static func nomes() -> Array:
	return PALETAS.keys()


## Pinta `m.c`: cor base da paleta com manchas de ruído de baixa frequência, mais escura e úmida perto
## da base, musgo nas faces de cima (se a paleta pedir) e uma variação por vértice que quebra o chapado.
static func pintar(m: MalhaProc.Malha, paleta: String, semente: int) -> void:
	var pal: Dictionary = PALETAS.get(paleta, PALETAS["granito"])
	var caixa := m.aabb()
	var escala := 3.0 / maxf(caixa.size.length(), 0.05)      # o ruído acompanha o tamanho da peça
	var manchas := RuidoProc.fbm(semente, 20, 1.0, 2)
	var cobertura := RuidoProc.fbm(semente, 21, 1.8, 2)
	var rng := RuidoProc.rng(semente, 22)
	var normais := MalhaProc.normais_vertice(m)
	m.c.resize(m.v.size())
	for k in m.v.size():
		var q := m.v[k]
		var t := clampf(manchas.get_noise_3dv((q - caixa.position) * escala) * 0.7 + 0.5, 0.0, 1.0)
		var cor: Color = (pal.base as Color).lerp(pal.variacao, t)
		var h := (q.y - caixa.position.y) / maxf(caixa.size.y, 0.01)
		cor = cor.lerp(pal.umido, (1.0 - smoothstep(0.0, 0.4, h)) * 0.7)
		if pal.musgo != null:
			var topo := smoothstep(0.45, 0.85, normais[k].y) * smoothstep(-0.15, 0.3, cobertura.get_noise_3dv(q * escala))
			cor = cor.lerp(pal.musgo, topo * pal.musgo_forca)
		var f := 1.0 + rng.randf_range(-0.03, 0.03)
		m.c[k] = Color(cor.r * f, cor.g * f, cor.b * f)
