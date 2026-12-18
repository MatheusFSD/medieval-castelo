class_name ConstrucaoUtil
extends RefCounted
## Utilitários de construção para os geradores de casas e muralhas. Tudo escreve em uma
## `MalhaProc.Malha` (v, i, c) e CADA primitiva cria vértices próprios (sem soldar): a malha final já é
## de sombreamento plano, então não há o que compartilhar. Convenção de faces: o Godot quer o sentido
## HORÁRIO visto de fora. Para não errar sinal, as primitivas recebem `fora` (a direção para onde a
## face deve olhar) e viram a ordem sozinhas; sem `fora`, a ordem dada já é a frente.
##
## Paredes (`painel`): origem `o` = canto inferior ESQUERDO visto de fora, `u` = direção para a direita
## (u = UP x normal), `n` = normal para fora. Ponto (uu, vv) da parede = o + u*uu + UP*vv.

const BAIXO := 1
const CIMA := 2
const FRENTE := 4        # +Z local
const TRAS := 8          # -Z local
const DIREITA := 16      # +X local
const ESQUERDA := 32     # -X local
const _FLAGS := [32, 16, 1, 2, 8, 4]       # [-x, +x, -y, +y, -z, +z]
const AREA_MIN := 1e-5                      # |cruz| mínimo (dobro da área): evita triângulo degenerado


static func nova() -> MalhaProc.Malha:
	return MalhaProc.Malha.new()


## Cor com variação aleatória de brilho (±q) e leve deriva de matiz, para as peças não ficarem iguais.
static func variar(c: Color, r: RandomNumberGenerator, q := 0.08) -> Color:
	var f := 1.0 + r.randf_range(-q, q)
	return Color(c.r * f * (1.0 + r.randf_range(-q, q) * 0.3), c.g * f, c.b * f * (1.0 + r.randf_range(-q, q) * 0.3))


static func tri(m: MalhaProc.Malha, a: Vector3, b: Vector3, c: Vector3, cor: Color, fora := Vector3.ZERO) -> void:
	var n := (c - a).cross(b - a)
	if n.length() < AREA_MIN:
		return
	if fora != Vector3.ZERO and n.dot(fora) < 0.0:
		var t := b
		b = c
		c = t
	var k := m.v.size()
	m.v.append(a)
	m.v.append(b)
	m.v.append(c)
	for _e in 3:
		m.c.append(cor)
	m.i.append(k)
	m.i.append(k + 1)
	m.i.append(k + 2)


## Quadrilátero a-b-c-d (pontos em sequência pelo contorno, qualquer sentido).
static func quad(m: MalhaProc.Malha, a: Vector3, b: Vector3, c: Vector3, d: Vector3, cor: Color, fora := Vector3.ZERO) -> void:
	if fora != Vector3.ZERO and (c - a).cross(d - b).dot(fora) > 0.0:
		tri(m, a, c, b, cor)
		tri(m, a, d, c, cor)
	else:
		tri(m, a, b, c, cor)
		tri(m, a, c, d, cor)


## Polígono convexo (leque a partir do primeiro ponto) olhando para `fora`.
static func poligono(m: MalhaProc.Malha, pts: Array, cor: Color, fora: Vector3) -> void:
	for k in range(1, pts.size() - 1):
		tri(m, pts[0], pts[k], pts[k + 1], cor, fora)


## Caixa centrada na origem de `xf`, com `tam` (x, y, z locais). `omitir` = soma de flags de faces a pular.
static func caixa(m: MalhaProc.Malha, xf: Transform3D, tam: Vector3, cor: Color, omitir := 0) -> void:
	var h := tam * 0.5
	for eixo in 3:
		for lado in [-1.0, 1.0]:
			if omitir & _FLAGS[eixo * 2 + (1 if lado > 0.0 else 0)]:
				continue
			var nl := Vector3.ZERO
			nl[eixo] = lado
			var u := Vector3.ZERO
			u[(eixo + 1) % 3] = h[(eixo + 1) % 3]
			var w := Vector3.ZERO
			w[(eixo + 2) % 3] = h[(eixo + 2) % 3]
			var c := nl * h[eixo]
			quad(m, xf * (c - u - w), xf * (c + u - w), xf * (c + u + w), xf * (c - u + w), cor, xf.basis * nl)


## Bloco irregular: caixa centrada em `xf` cujo TOPO tem os quatro cantos deslocados em y
## (`topo` = [(-x,-z), (+x,-z), (+x,+z), (-x,+z)]): merlão quebrado, pedra lascada, degrau de ruína.
static func bloco(m: MalhaProc.Malha, xf: Transform3D, tam: Vector3, cor: Color, topo: Array) -> void:
	var h := tam * 0.5
	var b := [Vector3(-h.x, -h.y, -h.z), Vector3(h.x, -h.y, -h.z), Vector3(h.x, -h.y, h.z), Vector3(-h.x, -h.y, h.z)]
	var c := []
	for k in 4:
		c.append(Vector3(b[k].x, h.y + float(topo[k]), b[k].z))
	for k in 4:
		var k2 := (k + 1) % 4
		var lado: Vector3 = (b[k] + b[k2]) * 0.5
		lado.y = 0.0
		quad(m, xf * b[k], xf * b[k2], xf * c[k2], xf * c[k], cor, xf.basis * lado)
	quad(m, xf * c[0], xf * c[1], xf * c[2], xf * c[3], cor, xf.basis * Vector3.UP)


## Caixa apoiada em `pos` (centro da base), girada `yaw` em torno de Y. `inclina` gira antes em X (peça tombada).
static func caixa_base(m: MalhaProc.Malha, pos: Vector3, tam: Vector3, yaw: float, cor: Color, omitir := 0, inclina := Vector3.ZERO) -> void:
	var b := Basis(Vector3.UP, yaw) * Basis.from_euler(inclina)
	caixa(m, Transform3D(b, pos + Vector3(0, tam.y * 0.5, 0)), tam, cor, omitir)


## Prisma: `perfil` (convexo, x e y locais) extrudado em Z de -comp/2 a +comp/2, posto por `xf`.
static func prisma(m: MalhaProc.Malha, perfil: PackedVector2Array, xf: Transform3D, comp: float, cor: Color, tampas := true) -> void:
	var centro := Vector2.ZERO
	for p in perfil:
		centro += p
	centro /= float(perfil.size())
	var z0 := -comp * 0.5
	var z1 := comp * 0.5
	for k in perfil.size():
		var a := perfil[k]
		var b := perfil[(k + 1) % perfil.size()]
		var d := ((a + b) * 0.5 - centro)
		quad(m, xf * Vector3(a.x, a.y, z0), xf * Vector3(b.x, b.y, z0), xf * Vector3(b.x, b.y, z1), xf * Vector3(a.x, a.y, z1),
			cor, xf.basis * Vector3(d.x, d.y, 0.0))
	if tampas:
		for lado in [-1.0, 1.0]:
			var pts := []
			for p in perfil:
				pts.append(xf * Vector3(p.x, p.y, comp * 0.5 * lado))
			poligono(m, pts, cor, xf.basis * Vector3(0, 0, lado))


## Viga/tábua colada numa superfície: de `p0` a `p1` (ambos NA superfície), `largura` no plano, `relevo`
## para fora (normal `n`). Frente + (se `flancos`) as duas laterais; as pontas e o fundo não aparecem.
static func viga(m: MalhaProc.Malha, p0: Vector3, p1: Vector3, n: Vector3, largura: float, relevo: float, cor: Color, flancos := true,
		so_topo := false) -> void:
	var t := (p1 - p0).normalized()
	var s := n.cross(t).normalized() * (largura * 0.5)
	var r := n * relevo
	quad(m, p0 - s + r, p1 - s + r, p1 + s + r, p0 + s + r, cor, n)
	if flancos and relevo > 0.01:
		# so_topo: peça horizontal só mostra a lateral que olha para cima (a de baixo não aparece na câmera do jogo)
		var horiz := so_topo and absf(s.normalized().y) > 0.5
		if not horiz or s.y > 0.0:
			quad(m, p0 + s, p1 + s, p1 + s + r, p0 + s + r, cor, s)
		if not horiz or s.y < 0.0:
			quad(m, p0 - s, p1 - s, p1 - s + r, p0 - s + r, cor, -s)


## Barra de seção quadrada solta no espaço (caibro, escora, viga caída): `largura` x `altura`, de p0 a p1.
static func barra(m: MalhaProc.Malha, p0: Vector3, p1: Vector3, largura: float, altura: float, cor: Color, pontas := false) -> void:
	var t := (p1 - p0)
	if t.length() < 0.02:
		return
	t = t.normalized()
	var ref := Vector3.UP if absf(t.y) < 0.9 else Vector3.RIGHT
	var a := ref.cross(t).normalized()          # lado horizontal da barra
	var b := t.cross(a).normalized()            # lado "vertical"
	var xf := Transform3D(Basis(a, b, t), (p0 + p1) * 0.5)
	caixa(m, xf, Vector3(largura, altura, p0.distance_to(p1)), cor, 0 if pontas else (FRENTE | TRAS))


## Tronco de cone/cilindro com `lados`, base em `base`, raios r0 (baixo) e r1 (cima; 0 = ponta). `giro` em rad.
static func cilindro(m: MalhaProc.Malha, base: Vector3, r0: float, r1: float, altura: float, lados: int, cor: Color,
		tampa_cima := true, giro := 0.0, tampa_baixo := false) -> void:
	var cima := base + Vector3(0, altura, 0)
	var topo := []
	var fundo := []
	for k in lados:
		var a := giro + TAU * float(k) / float(lados)
		var d := Vector3(cos(a), 0, sin(a))
		fundo.append(base + d * r0)
		topo.append(cima + d * r1)
	for k in lados:
		var k2 := (k + 1) % lados
		var fora: Vector3 = ((fundo[k] + fundo[k2]) * 0.5 - base) * Vector3(1, 0, 1)
		if r1 < 0.001:
			tri(m, fundo[k], fundo[k2], cima, cor, fora + Vector3.UP * 0.3)
		else:
			quad(m, fundo[k], fundo[k2], topo[k2], topo[k], cor, fora + Vector3.UP * 0.1 * (r0 - r1))
	if tampa_cima and r1 >= 0.001:
		poligono(m, topo, cor, Vector3.UP)
	if tampa_baixo:
		poligono(m, fundo, cor, Vector3.DOWN)


## Parede (retângulo larg x alt) com vãos retangulares recuados. Cada vão:
## {"u0","u1","v0","v1","prof","lado": Color,"fundo": Color, "malha_lado": Malha?, "malha_fundo": Malha?}.
## Os vãos não podem se sobrepor. `cortes_v` = alturas extras onde a parede é partida (para a cor de
## umidade variar por vértice). Vão raso (prof < 0.09) não tem batente: só um fundo maior que o buraco.
static func painel(m: MalhaProc.Malha, o: Vector3, u: Vector3, n: Vector3, larg: float, alt: float, vaos: Array, cor: Color,
		cortes_v: Array = []) -> void:
	var vs: Array = [0.0, alt]
	for c in cortes_v:
		if c > 0.01 and c < alt - 0.01:
			vs.append(c)
	for vao in vaos:
		vs.append(vao.v0)
		vs.append(vao.v1)
	vs.sort()
	var lim: Array = []
	for v in vs:
		if lim.is_empty() or v - float(lim[-1]) > 1e-3:
			lim.append(v)
	for j in lim.size() - 1:
		var lo: float = lim[j]
		var hi: float = lim[j + 1]
		var span: Array = []
		for vao in vaos:
			if vao.v0 <= lo + 1e-3 and vao.v1 >= hi - 1e-3:
				span.append(vao)
		span.sort_custom(func(a, b): return a.u0 < b.u0)
		var x := 0.0
		for vao in span:
			if vao.u0 > x + 1e-3:
				_retangulo(m, o, u, n, x, vao.u0, lo, hi, cor)
			x = maxf(x, vao.u1)
		if x < larg - 1e-3:
			_retangulo(m, o, u, n, x, larg, lo, hi, cor)
	for vao in vaos:
		_vao(m, o, u, n, vao)


static func ponto(o: Vector3, u: Vector3, uu: float, vv: float) -> Vector3:
	return o + u * uu + Vector3.UP * vv


static func _retangulo(m: MalhaProc.Malha, o: Vector3, u: Vector3, n: Vector3, u0: float, u1: float, v0: float, v1: float, cor: Color) -> void:
	quad(m, ponto(o, u, u0, v0), ponto(o, u, u0, v1), ponto(o, u, u1, v1), ponto(o, u, u1, v0), cor, n)


static func _vao(m: MalhaProc.Malha, o: Vector3, u: Vector3, n: Vector3, vao: Dictionary) -> void:
	var prof: float = vao.get("prof", 0.2)
	var ml: MalhaProc.Malha = vao.get("malha_lado", m)
	var mf: MalhaProc.Malha = vao.get("malha_fundo", m)
	var a := ponto(o, u, vao.u0, vao.v0)
	var b := ponto(o, u, vao.u1, vao.v0)
	var c := ponto(o, u, vao.u1, vao.v1)
	var d := ponto(o, u, vao.u0, vao.v1)
	var re := -n * prof
	if prof >= 0.09:
		quad(ml, a, d, d + re, a + re, vao.lado, u)
		quad(ml, b, c, c + re, b + re, vao.lado, -u)
		quad(ml, a, b, b + re, a + re, vao.lado, Vector3.UP)
		if not vao.get("sem_topo", false):
			quad(ml, d, c, c + re, d + re, vao.lado, Vector3.DOWN)
		quad(mf, a + re, b + re, c + re, d + re, vao.fundo, n)
	else:
		var g := 0.07
		var uu := u * g
		var vv := Vector3.UP * g
		quad(mf, a + re - uu - vv, b + re + uu - vv, c + re + uu + vv, d + re - uu + vv, vao.fundo, n)


## Polígono no plano da parede (pontos (u, v)), olhando para `n`: empenas, trapézios sob telhado de meia-água...
static func empena(m: MalhaProc.Malha, o: Vector3, u: Vector3, n: Vector3, pts: Array, cor: Color) -> void:
	var p3 := []
	for q in pts:
		p3.append(ponto(o, u, q.x, q.y))
	poligono(m, p3, cor, n)


## Parede com uma abertura em arco (poliedro de poucos segmentos) apoiada no chão: `arco` = pontos (u, v) do
## vão da esquerda para a direita, começando e terminando em v = 0. Acima do arco e nas laterais a parede é cheia.
static func parede_arco(m: MalhaProc.Malha, o: Vector3, u: Vector3, n: Vector3, larg: float, alt: float, arco: Array, cor: Color) -> void:
	var u_a: float = arco[0].x
	var u_b: float = arco[arco.size() - 1].x
	_retangulo(m, o, u, n, 0.0, u_a, 0.0, alt, cor)
	_retangulo(m, o, u, n, u_b, larg, 0.0, alt, cor)
	for k in arco.size() - 1:
		var p: Vector2 = arco[k]
		var q: Vector2 = arco[k + 1]
		quad(m, ponto(o, u, p.x, p.y), ponto(o, u, p.x, alt), ponto(o, u, q.x, alt), ponto(o, u, q.x, q.y), cor, n)


## Topo recortado (perfil quebrado): entre a altura-base `v_base` e a lista de alturas `hs` (em `us`),
## uma faixa de parede, a espessura do topo (`esp`, para trás) e, se `interno`, a face de dentro.
static func topo_quebrado(m: MalhaProc.Malha, o: Vector3, u: Vector3, n: Vector3, v_base: float, us: Array, hs: Array,
		esp: float, cor: Color, cor_topo: Color, interno := true) -> void:
	var re := -n * esp
	for k in us.size() - 1:
		var u0: float = us[k]
		var u1: float = us[k + 1]
		var h0: float = maxf(hs[k], v_base)
		var h1: float = maxf(hs[k + 1], v_base)
		var a := ponto(o, u, u0, v_base)
		var b := ponto(o, u, u1, v_base)
		var c := ponto(o, u, u1, h1)
		var d := ponto(o, u, u0, h0)
		quad(m, a, d, c, b, cor, n)
		quad(m, d, c, c + re, d + re, cor_topo, Vector3.UP + n * 0.2)
		if interno:
			quad(m, a + re, d + re, c + re, b + re, cor, -n)


## Aplica `f(posição) -> posição` a todos os vértices de várias malhas (campo contínuo: nunca abre fresta).
static func deformar(malhas: Array, f: Callable) -> void:
	for m in malhas:
		var mm: MalhaProc.Malha = m
		for k in mm.v.size():
			mm.v[k] = f.call(mm.v[k])


## Repinta: `f(posição, cor) -> cor` em cada vértice.
static func repintar(malhas: Array, f: Callable) -> void:
	for m in malhas:
		var mm: MalhaProc.Malha = m
		for k in mm.v.size():
			mm.c[k] = f.call(mm.v[k], mm.c[k])


## Soma `src` (já posicionada) em `dest`.
static func anexar(dest: MalhaProc.Malha, src: MalhaProc.Malha, xf := Transform3D.IDENTITY) -> void:
	var base := dest.v.size()
	for p in src.v:
		dest.v.append(xf * p)
	dest.c.append_array(src.c)
	for k in src.i:
		dest.i.append(base + k)
