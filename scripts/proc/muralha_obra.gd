class_name MuralhaObra
extends RefCounted
## Estado de UM módulo de muralha em construção (usado por GeradorMuralha e muralha_*.gd): parâmetros normalizados,
## as quatro malhas (pedra, madeira, telha, ferro), medidas derivadas da SEÇÃO PADRÃO e sorteios.
##
## SEÇÃO PADRÃO (x = comprimento ao longo do módulo; q = lateral, + = lado de FORA (+Z), - = lado da cidade; y = altura):
## 11 pontos de baixo-dentro até baixo-fora: base interna, meio e topo do talude interno, adarve (passarela) interno, pé do
## parapeito, topo do parapeito (dentro e fora), meio da face externa, topo e meio do talude externo, base externa.
## Em cima do parapeito vêm os merlões (altura `merl_h`): a altura total `alt` é a do topo dos merlões.

const PALETAS := {
	"cinza_frio": {"pedra": Color(0.27, 0.28, 0.30), "madeira": Color(0.13, 0.10, 0.075), "telha": Color(0.20, 0.17, 0.14),
		"ferro": Color(0.15, 0.13, 0.12), "vao": Color(0.015, 0.015, 0.018), "umido": Color(0.19, 0.22, 0.20)},
	"esverdeada": {"pedra": Color(0.24, 0.28, 0.22), "madeira": Color(0.12, 0.10, 0.07), "telha": Color(0.19, 0.18, 0.13),
		"ferro": Color(0.14, 0.12, 0.10), "vao": Color(0.012, 0.018, 0.012), "umido": Color(0.13, 0.22, 0.11)},
	"enegrecida": {"pedra": Color(0.21, 0.205, 0.20), "madeira": Color(0.10, 0.08, 0.06), "telha": Color(0.16, 0.14, 0.12),
		"ferro": Color(0.11, 0.10, 0.09), "vao": Color(0.01, 0.01, 0.01), "umido": Color(0.09, 0.10, 0.09)},
}
const TEX := {"pedra": Color(0.80, 0.78, 0.73), "madeira": Color(0.352, 0.20, 0.112), "telha": Color(0.525, 0.262, 0.151)}

var p: Dictionary
var pedra := ConstrucaoUtil.nova()
var madeira := ConstrucaoUtil.nova()
var telha := ConstrucaoUtil.nova()
var ferro := ConstrucaoUtil.nova()
var pal: Dictionary
var rc: RandomNumberGenerator
var re: RandomNumberGenerator
var ruido: FastNoiseLite
var comp: float
var alt: float
var esp: float
var t: float                 # meia espessura
var pt := 0.55               # espessura do parapeito
var merl_h := 0.9
var merl_w := 1.1
var y_p: float               # topo do parapeito (base dos merlões)
var y_w: float               # piso do adarve
var y_t: float               # topo do talude
var y_m: float               # meio da face externa (faixa das manchas escorridas)
var ti: float
var to: float
var irr: float
var d: float
var det: int
var cpx: int
var perfil: Array = []


func _init(q: Dictionary) -> void:
	p = q
	comp = q.comprimento
	alt = q.altura
	esp = q.espessura
	t = esp * 0.5
	irr = q.irregularidade
	d = q.desgaste
	det = q.detalhes
	cpx = q.complexidade
	y_p = alt - merl_h
	y_w = y_p - 1.0
	y_t = minf(1.4, 0.28 * alt)
	y_m = lerpf(y_t, y_p, 0.62)
	ti = 0.3
	to = 0.1 * alt
	perfil = [Vector2(-t - ti, 0.0), Vector2(-t - ti * 0.5, y_t * 0.5), Vector2(-t, y_t), Vector2(-t, y_w), Vector2(t - pt, y_w),
		Vector2(t - pt, y_p), Vector2(t, y_p), Vector2(t, y_m), Vector2(t, y_t), Vector2(t + to * 0.5, y_t * 0.5), Vector2(t + to, 0.0)]
	var alvo: Dictionary = PALETAS.get(q.paleta, PALETAS["cinza_frio"])
	pal = {}
	for k in ["pedra", "madeira", "telha"]:
		pal[k] = _vert(alvo[k], TEX[k])
	pal["vao"] = _vert(alvo.vao, TEX["pedra"])
	pal["ferro"] = alvo.ferro
	pal["umido"] = alvo.umido
	rc = RuidoProc.rng(q.seed, 801)
	re = RuidoProc.rng(q.seed, 802)
	ruido = RuidoProc.fbm(q.seed, 803, 0.5, 2)


static func _vert(alvo: Color, tex: Color) -> Color:
	return Color(minf(alvo.r / tex.r, 1.0), minf(alvo.g / tex.g, 1.0), minf(alvo.b / tex.b, 1.0))


static func nomes_paleta() -> Array:
	return PALETAS.keys()


func malhas() -> Array:
	return [pedra, madeira, telha, ferro]


func cor(chave: String, q := 0.07) -> Color:
	return ConstrucaoUtil.variar(pal[chave], rc, q)


func tom(pos: Vector3, escala := 1.0) -> float:
	return clampf(ruido.get_noise_3dv(pos * escala) * 0.8 + 0.5, 0.0, 1.0)
