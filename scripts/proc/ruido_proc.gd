class_name RuidoProc
extends RefCounted
## Ruído e sorteios DETERMINÍSTICOS para os geradores procedurais: o mesmo (semente, canal) dá
## sempre o mesmo resultado, em qualquer máquina. Cada etapa do gerador usa o seu próprio canal,
## então mexer num parâmetro de uma etapa não embaralha o sorteio das outras.

const EPS_VORONOI := 0.02    # abaixo disto o plano "está de costas" para a direção e não corta


## Mistura (semente, canal) numa semente de 31 bits (inteiros, sem depender de ponto flutuante).
static func semente(base: int, canal: int) -> int:
	var x := base * 0x9E3779B1 + canal * 0x85EBCA6B + 0x27D4EB2F
	x = (x ^ (x >> 15)) * 0x2C1B3C6D
	x = (x ^ (x >> 12)) * 0x297A2D39
	x = x ^ (x >> 15)
	return x & 0x7FFFFFFF


## Gerador de números aleatórios próprio do canal.
static func rng(base: int, canal: int) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = semente(base, canal)
	return r


## fBm 3D (nativo, determinístico). `frequencia` em ciclos por unidade; valores em [-1, 1].
static func fbm(base: int, canal: int, frequencia: float, oitavas := 3, ganho := 0.5) -> FastNoiseLite:
	var n := FastNoiseLite.new()
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.fractal_type = FastNoiseLite.FRACTAL_FBM
	n.fractal_octaves = oitavas
	n.fractal_gain = ganho
	n.fractal_lacunarity = 2.0
	n.frequency = frequencia
	n.seed = semente(base, canal)
	return n


## Domain warping: desloca o ponto pelo próprio ruído (três cópias deslocadas, uma por eixo),
## para que o ruído "amasse" em vez de formar manchas regulares.
static func deformar(n: FastNoiseLite, p: Vector3, amplitude: float) -> Vector3:
	return p + amplitude * Vector3(n.get_noise_3dv(p), n.get_noise_3dv(p + Vector3(31.4, 17.1, 5.3)),
		n.get_noise_3dv(p + Vector3(7.7, 43.2, 23.9)))


## Direção uniforme na esfera.
static func direcao_aleatoria(r: RandomNumberGenerator) -> Vector3:
	var z := r.randf_range(-1.0, 1.0)
	var fi := r.randf() * TAU
	var s := sqrt(1.0 - z * z)
	return Vector3(s * cos(fi), z, s * sin(fi))


## Ponto uniforme no VOLUME da esfera de raio `raio`.
static func ponto_na_esfera(r: RandomNumberGenerator, raio := 1.0) -> Vector3:
	return direcao_aleatoria(r) * raio * pow(r.randf(), 1.0 / 3.0)


## Planos de corte de uma célula de Voronoi em torno da origem: cada plano é o "meio do caminho"
## até um vizinho sorteado (normal = direção do vizinho, distância entre `d_min` e `d_max`).
## As normais são espalhadas pelo melhor-candidato (cada nova direção fica o mais longe possível das
## anteriores), para as facetas cobrirem a forma toda em vez de se amontoarem.
static func planos_voronoi(r: RandomNumberGenerator, quantidade: int, d_min: float, d_max: float) -> Array[Plane]:
	var planos: Array[Plane] = []
	for _k in quantidade:
		var melhor := direcao_aleatoria(r)
		var menor_cosseno := 2.0
		for _t in 6:
			var cand := direcao_aleatoria(r)
			var maximo := -2.0        # cosseno ao plano MAIS PRÓXIMO; o melhor candidato é o de menor
			for pl in planos:
				maximo = maxf(maximo, cand.dot(pl.normal))
			if maximo < menor_cosseno:
				menor_cosseno = maximo
				melhor = cand
		planos.append(Plane(melhor, r.randf_range(d_min, d_max)))
	return planos


## Raio da célula de Voronoi na direção `dir`: min_i( d_i / max(dir·n_i, eps) ), limitado por `raio_max`
## (a esfera). É convexa, então dá facetas planas e arestas vivas. Com `suavidade` > 0 o mínimo
## duro vira um mínimo suave (norma-p com p = suavidade): as arestas arredondam, como pedra gasta.
static func raio_voronoi(dir: Vector3, planos: Array[Plane], suavidade := 0.0, raio_max := 1.0) -> float:
	if suavidade <= 0.0:
		var r := raio_max
		for pl in planos:
			r = minf(r, pl.d / maxf(dir.dot(pl.normal), EPS_VORONOI))
		return r
	var soma := pow(raio_max, -suavidade)
	for pl in planos:
		soma += pow(pl.d / maxf(dir.dot(pl.normal), EPS_VORONOI), -suavidade)
	return pow(soma, -1.0 / suavidade)


## Ponto da célula de Voronoi (mínimo duro) na direção `dir`, com as ARESTAS vivas: se o ponto cai
## a menos de `encaixe` de uma aresta (a interseção com o segundo plano mais próximo), ele escorrega
## sobre a face até a aresta. Assim as dobras ficam exatamente sobre a interseção dos planos mesmo
## com poucos vértices, em vez de serrilhadas pela malha. Não encaixa se o ponto sairia do sólido.
static func ponto_voronoi(dir: Vector3, planos: Array[Plane], encaixe: float, raio_max := 1.0) -> Vector3:
	var r1 := raio_max
	var i1 := -1
	for k in planos.size():
		var r := planos[k].d / maxf(dir.dot(planos[k].normal), EPS_VORONOI)
		if r < r1:
			r1 = r
			i1 = k
	var p := dir * r1
	if i1 < 0:
		return p
	var n1 := planos[i1].normal
	var melhor := encaixe
	var alvo := p
	for k in planos.size():
		if k == i1:
			continue
		var s := planos[k].distance_to(p)         # <= 0: dentro; perto de 0: perto da aresta
		var w := planos[k].normal - n1 * planos[k].normal.dot(n1)
		var cw := w.length()
		if cw < 0.15 or -s >= melhor:
			continue
		var q := p + w / cw * (-s / cw)           # anda sobre a face 1 até cruzar o plano k
		var cabe := true
		for j in planos.size():
			if j != k and j != i1 and planos[j].distance_to(q) > 1e-4:
				cabe = false
				break
		if cabe and q.length() <= raio_max:
			melhor = -s
			alvo = q
	return alvo
