class_name CasaCor
extends RefCounted
## Paletas e pintura final das casas. Tudo escuro, dessaturado e sujo (Fear & Hunger).
## As paletas guardam a cor FINAL desejada de cada material; como o material multiplica a cor do vértice
## pela textura (média em TEX), `paleta()` devolve alvo / textura (a textura de telha é vermelha: sem essa
## divisão o telhado sai vermelho vivo). Chaves: pedra, reboco, madeira, telha, vao (interior negro),
## umido (tinta da base molhada, multiplicativa).

const TEX := {"pedra": Color(0.80, 0.78, 0.73), "reboco": Color(0.587, 0.59, 0.565), "madeira": Color(0.352, 0.20, 0.112),
	"telha": Color(0.525, 0.262, 0.151)}

const PALETAS := {
	"ocre_mofado": {"pedra": Color(0.35, 0.34, 0.30), "reboco": Color(0.47, 0.42, 0.31), "madeira": Color(0.15, 0.105, 0.07),
		"telha": Color(0.23, 0.17, 0.13), "vao": Color(0.02, 0.016, 0.012), "umido": Color(0.20, 0.22, 0.14)},
	"cinza_umido": {"pedra": Color(0.30, 0.31, 0.32), "reboco": Color(0.40, 0.40, 0.37), "madeira": Color(0.12, 0.10, 0.09),
		"telha": Color(0.20, 0.18, 0.15), "vao": Color(0.015, 0.018, 0.02), "umido": Color(0.16, 0.20, 0.17)},
	"esverdeada": {"pedra": Color(0.29, 0.33, 0.28), "reboco": Color(0.38, 0.40, 0.30), "madeira": Color(0.12, 0.11, 0.075),
		"telha": Color(0.19, 0.19, 0.13), "vao": Color(0.015, 0.02, 0.014), "umido": Color(0.14, 0.22, 0.12)},
	"enegrecida": {"pedra": Color(0.22, 0.22, 0.21), "reboco": Color(0.31, 0.29, 0.26), "madeira": Color(0.10, 0.08, 0.06),
		"telha": Color(0.17, 0.14, 0.12), "vao": Color(0.012, 0.01, 0.01), "umido": Color(0.10, 0.11, 0.09)},
}


static func nomes() -> Array:
	return PALETAS.keys()


static func _vertice(alvo: Color, tex: Color) -> Color:
	return Color(minf(alvo.r / tex.r, 1.0), minf(alvo.g / tex.g, 1.0), minf(alvo.b / tex.b, 1.0))


## Cores de VÉRTICE (alvo / textura) da paleta.
static func paleta(nome: String) -> Dictionary:
	var alvo: Dictionary = PALETAS.get(nome, PALETAS["ocre_mofado"])
	var r := {}
	for k in ["pedra", "reboco", "madeira", "telha"]:
		r[k] = _vertice(alvo[k], TEX[k])
	r["vao"] = _vertice(alvo.vao, TEX["madeira"])
	r["umido"] = alvo.umido
	return r


## Umidade subindo da base, manchas de sujeira de baixa frequência e fuligem, por vértice.
static func pintar(o: CasaObra) -> void:
	var ruido := RuidoProc.fbm(o.p.seed, 905, 0.8, 2)
	var umido: Color = o.pal.umido
	var forca := 0.55 + 0.4 * o.d
	ConstrucaoUtil.repintar(o.malhas(), func(pos: Vector3, c: Color) -> Color:
		var manchas := 0.5 + 0.5 * ruido.get_noise_3dv(pos * 0.9)
		var k := 1.0 - (0.10 + 0.22 * o.d) * manchas
		var cor := Color(c.r * k, c.g * k, c.b * k)
		var g := (1.0 - smoothstep(0.1, 1.25, pos.y)) * forca
		cor = cor.lerp(Color(c.r * umido.r * 2.4, c.g * umido.g * 2.4, c.b * umido.b * 2.4), g)
		return cor)
