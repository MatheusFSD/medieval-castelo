class_name ReacaoDifusao
extends RefCounted
## Gray-Scott: duas substâncias que se espalham e reagem uma com a outra. É o modelo que explica
## mancha de onça, concha de molusco e — o que interessa aqui — COLÔNIA. Musgo, líquen e bolor não
## se distribuem como ruído: eles nascem num ponto, comem o que tem em volta, esbarram uns nos
## outros e param. Ruído de Perlin dá mancha; isto dá colônia, com borda viva e vazio entre elas.
##
##   u' = Du·∇²u − u·v²  + F·(1 − u)        u é o alimento: some onde a colônia come
##   v' = Dv·∇²v + u·v²  − (F + k)·v        v é a colônia: cresce comendo, morre de velha
##
## F (alimento) e k (mortalidade) decidem o desenho. Os que valem a pena aqui:
##   coral     F 0.0545  k 0.0620   manchas de borda recortada, que é cara de líquen em pedra
##   mitose    F 0.0367  k 0.0649   pontos que incham e se partem em dois: bolor
##   labirinto F 0.0290  k 0.0570   vermes e meandros, bom para veio e para trinca
##   buraco    F 0.0390  k 0.0580   negativo: o vazio é que vira mancha
##
## LADRILHÁVEL DE NASCENÇA: a difusão dá a volta pelas bordas (vizinhança periódica), então a
## imagem fecha consigo mesma sem emenda nenhuma — não é preciso costurar nada depois.
##
## É ferramenta de criação: roda em tools/assar_texturas.gd e grava PNG. O jogo só carrega.

const RECEITAS := {
	"coral": Vector2(0.0545, 0.0620),
	"mitose": Vector2(0.0367, 0.0649),
	"labirinto": Vector2(0.0290, 0.0570),
	"buraco": Vector2(0.0390, 0.0580),
	"caos": Vector2(0.0220, 0.0610),
	"crescimento": Vector2(0.0260, 0.0540),
	"amorfo": Vector2(0.0260, 0.0510),
	"liquen": Vector2(0.0180, 0.0510),
	"mistura": Vector2(0.0100, 0.0470),
}
const DU := 0.16
const DV := 0.08


## Roda a simulação e devolve a colônia (v) normalizada em 0..1, linha a linha.
static func gerar(receita: String, tam: int, passos: int, semente: int) -> PackedFloat32Array:
	var fk: Vector2 = RECEITAS.get(receita, RECEITAS["coral"])
	var f := fk.x
	var k := fk.y
	var n := tam * tam
	var u := PackedFloat32Array()
	var v := PackedFloat32Array()
	u.resize(n)
	v.resize(n)
	u.fill(1.0)
	v.fill(0.0)
	# Semeadura: alguns borrões de colônia. O resto do desenho é consequência da reação.
	var rng := RandomNumberGenerator.new()
	rng.seed = semente
	for _i in maxi(8, tam / 8):
		var cx := rng.randi() % tam
		var cy := rng.randi() % tam
		var r := 2 + rng.randi() % 4
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				if dx * dx + dy * dy > r * r:
					continue
				var idx := posmod(cy + dy, tam) * tam + posmod(cx + dx, tam)
				u[idx] = 0.5
				v[idx] = 0.25
	# Vizinhos pré-calculados: é aqui que o laço gastaria o tempo todo com posmod.
	var ant := PackedInt32Array()
	var pro := PackedInt32Array()
	ant.resize(tam)
	pro.resize(tam)
	for i in tam:
		ant[i] = (i - 1 + tam) % tam
		pro[i] = (i + 1) % tam
	var u2 := u.duplicate()
	var v2 := v.duplicate()
	for _passo in passos:
		for y in tam:
			var li := y * tam
			var lc := ant[y] * tam
			var lb := pro[y] * tam
			for x in tam:
				var e := ant[x]
				var d := pro[x]
				var i := li + x
				var uu := u[i]
				var vv := v[i]
				var lap_u := u[li + e] + u[li + d] + u[lc + x] + u[lb + x] - 4.0 * uu
				var lap_v := v[li + e] + v[li + d] + v[lc + x] + v[lb + x] - 4.0 * vv
				var reage := uu * vv * vv
				u2[i] = clampf(uu + DU * lap_u - reage + f * (1.0 - uu), 0.0, 1.0)
				v2[i] = clampf(vv + DV * lap_v + reage - (f + k) * vv, 0.0, 1.0)
		var t := u
		u = u2
		u2 = t
		t = v
		v = v2
		v2 = t
	# O que interessa é o CORPO da colônia, não a frente dela. `v` marca só a borda viva, onde a
	# reação está acontecendo; o corpo é onde o alimento já foi consumido, ou seja `1 - u`. Ler `v`
	# dá anel e verme; ler `1 - u` dá mancha cheia, que é o que musgo parece.
	var massa := PackedFloat32Array()
	massa.resize(n)
	var alto := 0.0
	for i in n:
		massa[i] = 1.0 - u[i]
		alto = maxf(alto, massa[i])
	if alto > 0.0001:
		for i in n:
			massa[i] = massa[i] / alto
	return massa
