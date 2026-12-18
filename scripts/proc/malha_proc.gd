class_name MalhaProc
extends RefCounted
## Utilitários de malha para os geradores procedurais (pedras hoje; árvores, casas... depois).
##
## O formato de trabalho é a `Malha`: vértices COMPARTILHADOS, índices e uma cor por vértice. É assim
## que se suaviza, se desloca e se corta (vizinhos precisam existir). Só no fim a malha vira um
## ArrayMesh de sombreamento PLANO: cada triângulo ganha vértices próprios, a normal da face e a cor
## média dos três cantos (com leve variação de brilho por face, para as facetas se destacarem), o que dá o visual facetado ("low-poly") sem depender de normais suaves.
##
## ATENÇÃO ao sentido das faces: no Godot a frente do triângulo é a de vértices em sentido HORÁRIO
## vista de fora. Por isso a normal que aponta para fora é (c - a) x (b - a) (ver `normal_cara`).
## Todo o código daqui e `validar` (MalhaValida) seguem essa convenção; `validar` confere com malhas do próprio motor.

## Malha indexada, o que os geradores manipulam antes de virar ArrayMesh.
class Malha extends RefCounted:
	var v := PackedVector3Array()
	var i := PackedInt32Array()
	var c := PackedColorArray()

	func triangulos() -> int:
		return i.size() / 3

	func copiar() -> Malha:
		var m := Malha.new()
		m.v = v.duplicate()
		m.i = i.duplicate()
		m.c = c.duplicate()
		return m

	func aabb() -> AABB:
		var caixa := AABB(v[0], Vector3.ZERO) if v.size() > 0 else AABB()
		for p in v:
			caixa = caixa.expand(p)
		return caixa

	func transformar(xf: Transform3D) -> void:
		for k in v.size():
			v[k] = xf * v[k]


## Normal da face (a, b, c) apontando PARA FORA, na convenção horária do Godot.
static func normal_cara(a: Vector3, b: Vector3, c: Vector3) -> Vector3:
	return (c - a).cross(b - a).normalized()


## Icosfera de raio 1: 0 subdivisões = 20 triângulos, 1 = 80, 2 = 320.
static func icosfera(subdivisoes: int) -> Malha:
	var m := Malha.new()
	var t := (1.0 + sqrt(5.0)) / 2.0
	for p in [Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0),
			Vector3(0, -1, t), Vector3(0, 1, t), Vector3(0, -1, -t), Vector3(0, 1, -t),
			Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)]:
		m.v.append((p as Vector3).normalized())
	# Lista clássica (anti-horária vista de fora); trocar b por c deixa no sentido do Godot.
	var faces := [0, 11, 5, 0, 5, 1, 0, 1, 7, 0, 7, 10, 0, 10, 11, 1, 5, 9, 5, 11, 4, 11, 10, 2, 10, 7, 6, 7, 1, 8,
		3, 9, 4, 3, 4, 2, 3, 2, 6, 3, 6, 8, 3, 8, 9, 4, 9, 5, 2, 4, 11, 6, 2, 10, 8, 6, 7, 9, 8, 1]
	for k in range(0, faces.size(), 3):
		m.i.append_array([faces[k], faces[k + 2], faces[k + 1]])
	subdividir(m, subdivisoes, true)
	return m


static func _meio(m: Malha, cache: Dictionary, a: int, b: int, na_esfera: bool) -> int:
	var chave := mini(a, b) * 100000 + maxi(a, b)
	if not cache.has(chave):
		var meio := (m.v[a] + m.v[b]) * 0.5
		m.v.append(meio.normalized() if na_esfera else meio)
		cache[chave] = m.v.size() - 1
	return cache[chave]


## Cubo de lado 1 centrado na origem, com `n` divisões por aresta (n = 1 → 12 triângulos, 2 → 48, 3 → 108).
## Os vértices das arestas são compartilhados entre as faces: dá para deslocar sem abrir rachaduras.
static func cubo(n: int) -> Malha:
	n = maxi(n, 1)
	var m := Malha.new()
	var mapa := {}
	for eixo in 3:
		for lado in 2:
			var u := (eixo + 1) % 3
			var w := (eixo + 2) % 3
			var fora := Vector3.ZERO
			fora[eixo] = 1.0 if lado == 1 else -1.0
			for a in n:
				for b in n:
					var q := []
					for d in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
						var k := Vector3i.ZERO
						k[eixo] = n * lado
						k[u] = a + d.x
						k[w] = b + d.y
						if not mapa.has(k):
							mapa[k] = m.v.size()
							m.v.append(Vector3(k) / float(n) - Vector3(0.5, 0.5, 0.5))
						q.append(mapa[k])
					for tri in [[q[0], q[1], q[2]], [q[0], q[2], q[3]]]:
						var inverte := normal_cara(m.v[tri[0]], m.v[tri[1]], m.v[tri[2]]).dot(fora) < 0.0
						m.i.append_array([tri[0], tri[2] if inverte else tri[1], tri[1] if inverte else tri[2]])
	return m


## Poliedro convexo definido por semiespaços (cada plano deixa o ponto de dentro com n·p <= d).
## Parte de um cubo enorme e RECORTA cada face (polígono) por cada plano, fechando o corte com uma
## face nova; no fim cada polígono vira um leque de triângulos. Dá facetas e arestas exatas com poucos
## triângulos e é estável mesmo quando vários planos quase se cruzam num ponto (a montagem por trios
## de planos gerava arestas minúsculas e faces dobradas). O conjunto de planos precisa fechar o sólido.
static func poliedro(planos: Array[Plane], tolerancia := 1e-4) -> Malha:
	const R := 50.0
	var faces := []                  # {"n": normal para fora, "p": pontos do polígono em ordem}
	for eixo in 3:
		for lado in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[eixo] = lado
			var u := Vector3.ZERO
			u[(eixo + 1) % 3] = 1.0
			var w := Vector3.ZERO
			w[(eixo + 2) % 3] = 1.0
			var c := n * R
			faces.append({"n": n, "p": [c + (u + w) * R, c + (u - w) * R, c - (u + w) * R, c + (w - u) * R]})
	for pl in planos:
		var novas := []
		var corte := []
		for f in faces:
			var poly: Array = f.p
			var saida := []
			for i in poly.size():
				var a: Vector3 = poly[i]
				var b: Vector3 = poly[(i + 1) % poly.size()]
				var sa := pl.distance_to(a)
				var sb := pl.distance_to(b)
				if sa <= tolerancia:
					saida.append(a)
					if sa >= -tolerancia:
						corte.append(a)          # vértice sobre o plano
				if (sa < -tolerancia and sb > tolerancia) or (sa > tolerancia and sb < -tolerancia):
					var q := a + (b - a) * (sa / (sa - sb))
					saida.append(q)
					corte.append(q)
			if saida.size() >= 3:
				novas.append({"n": f.n, "p": saida})
		var tampa := _sem_repetidos(corte, tolerancia * 10.0)
		if tampa.size() >= 3:
			var centro := Vector3.ZERO
			for q in tampa:
				centro += q
			centro /= float(tampa.size())
			var u := pl.normal.cross(Vector3.UP if absf(pl.normal.y) < 0.9 else Vector3.RIGHT).normalized()
			var w := pl.normal.cross(u)
			tampa.sort_custom(func(x, y): return atan2((x - centro).dot(w), (x - centro).dot(u)) < atan2((y - centro).dot(w), (y - centro).dot(u)))
			novas.append({"n": pl.normal, "p": tampa})
		faces = novas
	var m := Malha.new()
	for f in faces:
		var pts: Array = _sem_repetidos(f.p, tolerancia * 10.0)
		if pts.size() < 3:
			continue
		var newell := Vector3.ZERO        # normal do polígono pela ordem dos pontos (sentido anti-horário)
		for i in pts.size():
			newell += (pts[i] as Vector3).cross(pts[(i + 1) % pts.size()])
		if newell.dot(f.n) > 0.0:         # o Godot quer horário visto de fora
			pts.reverse()
		var ids := []
		for q in pts:
			ids.append(_soldar(m, q, tolerancia * 10.0))
		for k in range(1, ids.size() - 1):
			if ids[0] != ids[k] and ids[k] != ids[k + 1] and ids[0] != ids[k + 1]:
				m.i.append_array([ids[0], ids[k], ids[k + 1]])
	return m


static func _sem_repetidos(pts: Array, tolerancia: float) -> Array:
	var r := []
	for q in pts:
		var repetido := false
		for p in r:
			if (p as Vector3).distance_to(q) < tolerancia:
				repetido = true
				break
		if not repetido:
			r.append(q)
	return r


## Índice do vértice de `m` a menos de `tolerancia` de `q` (cria se não houver).
static func _soldar(m: Malha, q: Vector3, tolerancia: float) -> int:
	for k in m.v.size():
		if m.v[k].distance_to(q) < tolerancia:
			return k
	m.v.append(q)
	return m.v.size() - 1


## Menor aresta que toca cada vértice (limite para o ruído não dobrar triângulos).
static func menor_aresta_por_vertice(m: Malha) -> PackedFloat32Array:
	var menor := PackedFloat32Array()
	menor.resize(m.v.size())
	menor.fill(INF)
	for k in range(0, m.i.size(), 3):
		for e in 3:
			var a: int = m.i[k + e]
			var b: int = m.i[k + (e + 1) % 3]
			var d := m.v[a].distance_to(m.v[b])
			menor[a] = minf(menor[a], d)
			menor[b] = minf(menor[b], d)
	return menor


## Divide cada triângulo em 4 (pelos pontos médios) `vezes` vezes, sem mexer na forma: só dá
## vértices para o ruído deslocar (com `na_esfera`, projeta os novos pontos na esfera unitária). Os
## vértices das arestas são compartilhados.
static func subdividir(m: Malha, vezes: int, na_esfera := false) -> void:
	for _n in vezes:
		var meios := {}
		var novos := PackedInt32Array()
		for k in range(0, m.i.size(), 3):
			var a: int = m.i[k]
			var b: int = m.i[k + 1]
			var c: int = m.i[k + 2]
			var ab := _meio(m, meios, a, b, na_esfera)
			var bc := _meio(m, meios, b, c, na_esfera)
			var ca := _meio(m, meios, c, a, na_esfera)
			novos.append_array([a, ab, ca, b, bc, ab, c, ca, bc, ab, bc, ca])
		m.i = novos


## Lista de vizinhos (sem repetição) de cada vértice.
static func vizinhos(m: Malha) -> Array:
	var viz := []
	viz.resize(m.v.size())
	for k in viz.size():
		viz[k] = PackedInt32Array()
	for k in range(0, m.i.size(), 3):
		for e in 3:
			var a: int = m.i[k + e]
			var b: int = m.i[k + (e + 1) % 3]
			if not (viz[a] as PackedInt32Array).has(b):
				viz[a].append(b)
			if not (viz[b] as PackedInt32Array).has(a):
				viz[b].append(a)
	return viz


## Suavização laplaciana: cada passo leva o vértice `fator` do caminho até a média dos vizinhos.
## Arredonda arestas (é o "desgaste") e encolhe a forma um pouco: ajustar depois com `ajustar_caixa`.
static func suavizar(m: Malha, iteracoes: int, fator: float) -> void:
	if iteracoes <= 0:
		return
	var viz := vizinhos(m)
	for _n in iteracoes:
		var novo := m.v.duplicate()
		for k in m.v.size():
			var soma := Vector3.ZERO
			for j in viz[k]:
				soma += m.v[j]
			novo[k] = m.v[k].lerp(soma / float((viz[k] as PackedInt32Array).size()), fator)
		m.v = novo


## Normal suave de cada vértice (média das faces vizinhas, ponderada pela área), para pintar.
static func normais_vertice(m: Malha) -> PackedVector3Array:
	var ns := PackedVector3Array()
	ns.resize(m.v.size())
	for k in range(0, m.i.size(), 3):
		var a := m.v[m.i[k]]
		var b := m.v[m.i[k + 1]]
		var c := m.v[m.i[k + 2]]
		var n := (c - a).cross(b - a)    # o comprimento já é o dobro da área
		for e in 3:
			ns[m.i[k + e]] += n
	for k in ns.size():
		ns[k] = ns[k].normalized()
	return ns


## Escala (por eixo) para o AABB ficar com `tamanho`, centra em x/z e põe a base em y = -enterro.
static func ajustar_caixa(m: Malha, tamanho: Vector3, enterro := 0.0) -> void:
	var caixa := m.aabb()
	var esc := Vector3(tamanho.x / maxf(caixa.size.x, 1e-6), tamanho.y / maxf(caixa.size.y, 1e-6),
		tamanho.z / maxf(caixa.size.z, 1e-6))
	var centro := caixa.get_center()
	for k in m.v.size():
		var p := (m.v[k] - centro) * esc
		m.v[k] = Vector3(p.x, p.y + tamanho.y * 0.5 - enterro, p.z)


## Funde várias malhas numa só (cada parte já está posicionada). Cores faltando viram cinza.
static func fundir(partes: Array) -> Malha:
	var r := Malha.new()
	for parte in partes:
		var m: Malha = parte
		var base := r.v.size()
		r.v.append_array(m.v)
		for k in m.i:
			r.i.append(base + k)
		if m.c.size() == m.v.size():
			r.c.append_array(m.c)
		else:
			for _k in m.v.size():
				r.c.append(Color(0.5, 0.5, 0.5))
	return r


## Pontos extremos da malha (um por direção da lista), sem repetição: casco convexo grosseiro
## para colisão, feito só de vértices reais da própria forma.
static func pontos_extremos(m: Malha, direcoes: Array) -> PackedVector3Array:
	var pts := PackedVector3Array()
	for d in direcoes:
		var melhor := m.v[0]
		for p in m.v:
			if p.dot(d) > melhor.dot(d):
				melhor = p
		if not pts.has(melhor):
			pts.append(melhor)
	return pts


## 14 direções (6 faces + 8 cantos de um cubo) para `pontos_extremos`.
static func direcoes_casco() -> Array:
	var ds := [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD]
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				ds.append(Vector3(sx, sy, sz).normalized())
	return ds


## Malha indexada -> ArrayMesh de sombreamento plano (vértices duplicados por face). Sem material:
## quem instancia aplica o material compartilhado, para não gravar uma cópia dele em cada arquivo.
static func para_array_mesh(m: Malha, variacao_face := 0.0) -> ArrayMesh:
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var cs := PackedColorArray()
	var com_cor := m.c.size() == m.v.size()
	for k in range(0, m.i.size(), 3):
		var ia: int = m.i[k]
		var ib: int = m.i[k + 1]
		var ic: int = m.i[k + 2]
		var n := normal_cara(m.v[ia], m.v[ib], m.v[ic])
		var cor := Color(0.5, 0.5, 0.5)
		if com_cor:
			cor = Color((m.c[ia].r + m.c[ib].r + m.c[ic].r) / 3.0, (m.c[ia].g + m.c[ib].g + m.c[ic].g) / 3.0,
				(m.c[ia].b + m.c[ib].b + m.c[ic].b) / 3.0)
		if variacao_face > 0.0:     # claro/escuro por face (determinístico): faz as facetas se destacarem
			var f := 1.0 + variacao_face * (fposmod(sin(float(k) * 12.9898) * 43758.5453, 1.0) * 2.0 - 1.0)
			cor = Color(cor.r * f, cor.g * f, cor.b * f)
		for j in [ia, ib, ic]:
			vs.append(m.v[j])
			ns.append(n)
			cs.append(cor)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = vs
	arrays[Mesh.ARRAY_NORMAL] = ns
	arrays[Mesh.ARRAY_COLOR] = cs
	var malha := ArrayMesh.new()
	if vs.size() > 0:
		malha.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return malha




## Várias malhas, uma por material -> UM ArrayMesh com uma superfície por chave ({"pedra": Malha,
## "madeira": Malha...}). O nome de cada superfície é a chave; BibliotecaProc.aplicar_materiais usa
## esse nome para dar a cada superfície o material compartilhado certo.
static func para_array_mesh_superficies(partes: Dictionary, variacao_face := 0.0) -> ArrayMesh:
	var malha := ArrayMesh.new()
	for chave in partes:
		var parte: Malha = partes[chave]
		if parte == null or parte.i.size() == 0:
			continue
		var uma := para_array_mesh(parte, variacao_face)
		malha.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, uma.surface_get_arrays(0))
		malha.surface_set_name(malha.get_surface_count() - 1, chave)
	return malha


## Conferência e hash vivem em MalhaValida (arquivo próprio, para este ficar pequeno).
static func validar(malha: ArrayMesh) -> Dictionary:
	return MalhaValida.validar(malha)


static func hash_malha(malha: ArrayMesh, com_cor := true) -> int:
	return MalhaValida.hash_malha(malha, com_cor)


static func contar_triangulos(malha: ArrayMesh) -> int:
	return MalhaValida.contar_triangulos(malha)
