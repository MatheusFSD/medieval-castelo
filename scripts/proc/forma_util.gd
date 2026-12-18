class_name FormaUtil
extends RefCounted
## Utilitários de malha das árvores e dos objetos: tubo ao longo de polilinha (raio variável, N lados),
## caixa orientada, cilindro/prisma, disco, tábua empenada, blob de folhagem, poliedro pintado...
## Tudo escreve numa `MalhaProc.Malha` (vértices compartilhados + uma cor por vértice) e segue a convenção
## do Godot: frente = sentido HORÁRIO visto de fora.
##
## Sólidos por seções ("anéis"): o eixo é +Y local e cada anel anda no sentido anti-horário visto de cima
## (ponto k = (sin a·rx, y, cos a·rz), a crescente). Anéis consecutivos viram uma faixa de quadrados; um anel
## de UM ponto vira a ponta (pirâmide/cone); as tampas são leques. Para o eixo seguir outra direção, passe
## uma Transform3D (sem espelhamento: determinante positivo).


# ---------- helpers de transformação ----------

static func xf(pos := Vector3.ZERO, euler := Vector3.ZERO) -> Transform3D:
	return Transform3D(Basis.from_euler(euler), pos)


## Base com o eixo Y apontando para `dir` (o X sai perpendicular a `ref`, normalmente a vertical).
static func base_eixo(dir: Vector3, ref := Vector3.UP) -> Basis:
	var y := dir.normalized()
	if absf(y.dot(ref)) > 0.97:
		ref = Vector3.RIGHT if absf(y.x) < 0.9 else Vector3.BACK
	var x := ref.cross(y).normalized()
	return Basis(x, y, x.cross(y))


## Transform que leva o eixo +Y local de `a` até `b` (origem em `a`); devolve também o comprimento em `.length`.
static func xf_entre(a: Vector3, b: Vector3, ref := Vector3.UP) -> Transform3D:
	return Transform3D(base_eixo(b - a, ref), a)


# ---------- anéis ----------

## Polígono regular (elíptico) de `lados` lados na altura y, com deslocamento (ox, oz) e giro `rot`.
static func anel_poly(y: float, lados: int, rx: float, rz: float, rot := 0.0, ox := 0.0, oz := 0.0) -> PackedVector3Array:
	var a := PackedVector3Array()
	for k in lados:
		var ang := rot + TAU * float(k) / float(lados)
		a.append(Vector3(ox + sin(ang) * rx, y, oz + cos(ang) * rz))
	return a


## Retângulo (4 cantos) de meia largura hx / meia profundidade hz.
static func anel_rect(y: float, hx: float, hz: float, ox := 0.0, oz := 0.0) -> PackedVector3Array:
	return PackedVector3Array([Vector3(ox + hx, y, oz + hz), Vector3(ox + hx, y, oz - hz),
		Vector3(ox - hx, y, oz - hz), Vector3(ox - hx, y, oz + hz)])


## Cor por anel: uma Color (igual em todos) ou Array de Color.
static func solido(m: MalhaProc.Malha, aneis: Array, cores, tampa_ini := true, tampa_fim := true,
		xf_ := Transform3D.IDENTITY, fechar := false) -> void:
	var ids: Array = []
	for j in aneis.size():
		var cor: Color = cores if cores is Color else cores[j]
		var fila := PackedInt32Array()
		for p in (aneis[j] as PackedVector3Array):
			fila.append(m.v.size())
			m.v.append(xf_ * p)
			m.c.append(cor)
		ids.append(fila)
	for j in aneis.size() - (0 if fechar else 1):
		var a: PackedInt32Array = ids[j]
		var b: PackedInt32Array = ids[(j + 1) % ids.size()]
		if a.size() == 1:
			for k in b.size():
				m.i.append_array([a[0], b[k], b[(k + 1) % b.size()]])
		elif b.size() == 1:
			for k in a.size():
				m.i.append_array([a[k], b[0], a[(k + 1) % a.size()]])
		else:
			var n := mini(a.size(), b.size())
			for k in n:
				var k2 := (k + 1) % n
				m.i.append_array([a[k], b[k], a[k2], a[k2], b[k], b[k2]])
	var primeiro: PackedInt32Array = ids[0]
	var ultimo: PackedInt32Array = ids[ids.size() - 1]
	if fechar:
		return
	if tampa_ini and primeiro.size() >= 3:
		for k in range(1, primeiro.size() - 1):
			m.i.append_array([primeiro[0], primeiro[k], primeiro[k + 1]])
	if tampa_fim and ultimo.size() >= 3:
		for k in range(1, ultimo.size() - 1):
			m.i.append_array([ultimo[0], ultimo[k + 1], ultimo[k]])


# ---------- tubo ao longo de uma polilinha ----------

## Tubo de `lados` lados pela polilinha `pts` com raio por ponto. Se o último raio for ~0 o tubo fecha em ponta
## (um vértice só); senão ganha tampa (galho partido). Opções: rng + jitter (raio de cada vértice varia),
## rot (giro inicial), tampa_ini (default false: o galho nasce DENTRO do pai), tampa_fim (default true).
## Quadros por transporte paralelo (sem torcer) e mitra nas curvas (sem estrangular o tubo).
static func tubo(m: MalhaProc.Malha, pts: PackedVector3Array, raios: PackedFloat32Array, lados: int,
		cor_a: Color, cor_b: Color, op := {}) -> void:
	var n := pts.size()
	if n < 2:
		return
	var rng: RandomNumberGenerator = op.get("rng")
	var jit: float = op.get("jitter", 0.0)
	var aneis: Array = []
	var cores: Array = []
	var u := Vector3.ZERO
	for j in n:
		var t := (pts[mini(j + 1, n - 1)] - pts[maxi(j - 1, 0)]).normalized()
		var esc := 1.0
		if j > 0 and j < n - 1:
			esc = 1.0 / clampf((pts[j] - pts[j - 1]).normalized().dot(t), 0.7, 1.0)
		if j == 0:
			var ref := Vector3.UP if absf(t.y) < 0.9 else Vector3.RIGHT
			u = (ref - t * ref.dot(t)).normalized().rotated(t, float(op.get("rot", 0.0)))
		else:
			u = (u - t * u.dot(t)).normalized()
		var w := t.cross(u)
		cores.append(cor_a.lerp(cor_b, float(j) / float(n - 1)))
		if j == n - 1 and raios[j] < 0.003:
			aneis.append(PackedVector3Array([pts[j]]))
			continue
		var anel := PackedVector3Array()
		for k in lados:
			var ang := TAU * float(k) / float(lados)
			var r := raios[j] * esc
			if rng != null and jit > 0.0:
				r *= 1.0 + rng.randf_range(-jit, jit)
			anel.append(pts[j] + (u * cos(ang) + w * sin(ang)) * r)
		aneis.append(anel)
	solido(m, aneis, cores, bool(op.get("tampa_ini", false)), bool(op.get("tampa_fim", true)))


## Raios que afinam de r0 até r1 com expoente `exp` (1 = linear) em n pontos.
static func raios_afilando(n: int, r0: float, r1 := 0.0, exp := 1.0) -> PackedFloat32Array:
	var rs := PackedFloat32Array()
	for j in n:
		rs.append(lerpf(r0, r1, pow(float(j) / float(maxi(n - 1, 1)), exp)))
	return rs


# ---------- primitivas orientadas ----------

## Caixa centrada na origem de `xf_`, com tamanho `tam`. Opções: cor_topo, rng + jitter (fração do tamanho
## que cada canto pode se deslocar: pedra/tábua tosca).
static func caixa(m: MalhaProc.Malha, xf_: Transform3D, tam: Vector3, cor: Color, op := {}) -> void:
	var h := tam * 0.5
	var aneis := [anel_rect(-h.y, h.x, h.z), anel_rect(h.y, h.x, h.z)]
	var rng: RandomNumberGenerator = op.get("rng")
	var jit: float = op.get("jitter", 0.0)
	if rng != null and jit > 0.0:
		for j in aneis.size():
			var a: PackedVector3Array = aneis[j]
			for k in a.size():
				a[k] = a[k] + Vector3(rng.randf_range(-jit, jit) * tam.x, rng.randf_range(-jit, jit) * tam.y, rng.randf_range(-jit, jit) * tam.z)
			aneis[j] = a
	solido(m, aneis, [cor, op.get("cor_topo", cor)], true, true, xf_)


## Cilindro/tronco de cone com a base em y = 0 local e o topo em y = h. r1 = 0 vira cone.
static func cilindro(m: MalhaProc.Malha, xf_: Transform3D, lados: int, r0: float, r1: float, h: float,
		cor_a: Color, cor_b: Color, tampa_ini := true, tampa_fim := true, rot := 0.0) -> void:
	var topo := PackedVector3Array([Vector3(0, h, 0)]) if r1 < 0.003 else anel_poly(h, lados, r1, r1, rot)
	solido(m, [anel_poly(0.0, lados, r0, r0, rot), topo], [cor_a, cor_b], tampa_ini, tampa_fim, xf_)


## Haste reta de `a` até `b` (cilindro de raio r0 em a e r1 em b).
static func haste(m: MalhaProc.Malha, a: Vector3, b: Vector3, r0: float, r1: float, lados: int,
		cor_a: Color, cor_b: Color, tampa := true) -> void:
	cilindro(m, xf_entre(a, b), lados, r0, r1, a.distance_to(b), cor_a, cor_b, tampa, tampa)


## Disco (leque) voltado para +Y local, no plano y = 0.
static func disco(m: MalhaProc.Malha, xf_: Transform3D, lados: int, raio: float, cor: Color, rot := 0.0) -> void:
	solido(m, [anel_poly(0.0, lados, raio, raio, rot)], [cor], false, true, xf_)


## Tábua/estaca/aduela: prisma retangular com a base em y = 0 local (centrada em x/z), `comp` de altura,
## `larg` (x) por `esp` (z). Opções: segs (≥2 deixa empenar), empeno (flecha em z no meio), torcao (rad no topo),
## ponta (altura da ponta afiada, 0 = topo reto), quebra (fração de `comp` que cada canto do topo pode perder:
## topo lascado), cor_topo, rng. `ponta` e `quebra` não se combinam: a quebra vence.
static func tabua(m: MalhaProc.Malha, xf_: Transform3D, comp: float, larg: float, esp: float, cor: Color, op := {}) -> void:
	var segs := maxi(int(op.get("segs", 1)), 1)
	var empeno: float = op.get("empeno", 0.0)
	var torcao: float = op.get("torcao", 0.0)
	var ponta: float = op.get("ponta", 0.0)
	var quebra: float = op.get("quebra", 0.0)
	var rng: RandomNumberGenerator = op.get("rng")
	var cor_topo: Color = op.get("cor_topo", cor)
	var larg_meio: float = op.get("larg_meio", 1.0)
	var corte := ponta if quebra <= 0.0 else 0.0
	var aneis: Array = []
	var cores: Array = []
	for s in segs + 1:
		var f := float(s) / float(segs)
		var y := (comp - corte) * f
		var anel := anel_rect(y, larg * lerpf(1.0, larg_meio, sin(PI * f)) * 0.5, esp * 0.5, 0.0, empeno * sin(PI * f))
		if torcao != 0.0:
			var giro := Basis(Vector3.UP, torcao * f)
			for k in anel.size():
				anel[k] = giro * anel[k]
		if quebra > 0.0 and rng != null and s == segs:
			for k in anel.size():
				anel[k] = anel[k] - Vector3(0, rng.randf() * quebra * comp, 0)
		aneis.append(anel)
		cores.append(cor.lerp(cor_topo, f))
	if corte > 0.0:
		aneis.append(PackedVector3Array([Vector3(0, comp, empeno * sin(PI))]))
		cores.append(cor_topo)
	solido(m, aneis, cores, bool(op.get("tampa_ini", true)), bool(op.get("tampa_fim", true)) and corte <= 0.0, xf_)


## Viga/tábua que vai do ponto `a` ao ponto `b` (larg em x local, esp em z local; nas horizontais z é vertical).
static func viga(m: MalhaProc.Malha, a: Vector3, b: Vector3, larg: float, esp: float, cor: Color, op := {}) -> void:
	tabua(m, xf_entre(a, b), a.distance_to(b), larg, esp, cor, op)


# ---------- folhagem ----------

## Blob de folhagem: icosfera (op.sub = 0 → 20 faces, 1 → 80) girada ao acaso, deformada por fBm (op.ruido) e por
## sorteio, achatada embaixo (op.achatar), pintada do `cor_baixo` ao `cor_topo`. Exige op.rng.
static func blob(m: MalhaProc.Malha, centro: Vector3, raios: Vector3, cor_baixo: Color, cor_topo: Color, op: Dictionary) -> void:
	var rng: RandomNumberGenerator = op.rng
	var ruido: FastNoiseLite = op.get("ruido")
	var amp: float = op.get("amp", 0.3)
	var chat: float = op.get("achatar", 0.6)
	var giro := Basis.from_euler(Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU))
	var ico := MalhaProc.icosfera(int(op.get("sub", 0)))
	var base := m.v.size()
	for q in ico.v:
		var d: Vector3 = giro * q
		var r := 1.0 + rng.randf_range(-amp, amp) * 0.7
		if ruido != null:
			r += amp * 0.8 * ruido.get_noise_3dv(d * 1.4 + centro)
		var p := d * raios * r
		if d.y < 0.0:
			p.y *= chat
		m.v.append(centro + p)
		m.c.append(cor_baixo.lerp(cor_topo, clampf(d.y * 0.5 + 0.5, 0.0, 1.0)))
	for k in ico.i:
		m.i.append(base + k)


# ---------- poliedros, fusão, pintura ----------

## `MalhaProc.poliedro` já posicionado por `xf_` e pintado (cor_base embaixo → cor_topo em cima, por altura local).
static func poliedro_cor(planos: Array[Plane], cor_base: Color, cor_topo: Color, xf_ := Transform3D.IDENTITY) -> MalhaProc.Malha:
	var p := MalhaProc.poliedro(planos)
	if p.v.is_empty():
		return p
	var caixa_ := p.aabb()
	for k in p.v.size():
		p.c.append(cor_base.lerp(cor_topo, clampf((p.v[k].y - caixa_.position.y) / maxf(caixa_.size.y, 0.001), 0.0, 1.0)))
	p.transformar(xf_)
	return p


## Anexa `outra` em `m` (preserva as cores; sem cor vira cinza).
static func anexar(m: MalhaProc.Malha, outra: MalhaProc.Malha) -> void:
	if outra == null or outra.v.is_empty():
		return
	var base := m.v.size()
	m.v.append_array(outra.v)
	for k in outra.i:
		m.i.append(base + k)
	if outra.c.size() == outra.v.size():
		m.c.append_array(outra.c)
	else:
		for _k in outra.v.size():
			m.c.append(Color(0.5, 0.5, 0.5))


## Brilho de cada vértice varia até ±`quanto` (determinístico pelo rng).
static func variar(m: MalhaProc.Malha, rng: RandomNumberGenerator, quanto: float) -> void:
	for k in m.c.size():
		var f := 1.0 + rng.randf_range(-quanto, quanto)
		m.c[k] = Color(m.c[k].r * f, m.c[k].g * f, m.c[k].b * f)


## Escurece de baixo para cima (úmido/sujo no pé): multiplica a cor por lerp(fator, 1, h) com h = altura relativa
## até `ate` metros acima da base da malha.
static func escurecer_pe(m: MalhaProc.Malha, fator: float, ate: float) -> void:
	if m.v.is_empty():
		return
	var y0 := m.aabb().position.y
	for k in m.c.size():
		var f := lerpf(fator, 1.0, clampf((m.v[k].y - y0) / maxf(ate, 0.01), 0.0, 1.0))
		m.c[k] = Color(m.c[k].r * f, m.c[k].g * f, m.c[k].b * f)


## Leque de triângulos (tampa) com vértice central; `puladas` = índices de triângulos que ficam de fora.
## `pts` anti-horário visto de cima (mesma convenção dos anéis); a face aponta para +Y.
static func leque(m: MalhaProc.Malha, centro: Vector3, pts: PackedVector3Array, cor: Color, puladas := []) -> void:
	var c0 := m.v.size()
	m.v.append(centro)
	m.c.append(cor)
	for p in pts:
		m.v.append(p)
		m.c.append(cor)
	for k in pts.size():
		if not puladas.has(k):
			m.i.append_array([c0, c0 + 1 + (k + 1) % pts.size(), c0 + 1 + k])


