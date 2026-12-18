class_name MalhaValida
extends RefCounted
## Conferência de malhas prontas (ArrayMesh): é o que os testes usam para provar que não há
## triângulos degenerados nem faces invertidas, e o hash do conteúdo para provar determinismo.
## Chamado por MalhaProc.validar / hash_malha / contar_triangulos. Mesma convenção de MalhaProc:
## faces horárias vistas de fora (o motor é a referência: caixa e esfera dele saem "para fora").

const EPS_AREA := 1e-7        # triângulo com área menor que isto (m²) é degenerado
const COS_DENTRO := -0.1      # a normal aponta "para dentro" se o cosseno com a direção centro->face é menor que isto
const COS_DOBRA := -0.4       # dois triângulos vizinhos com cosseno menor que isto estão dobrados um sobre o outro (arestas vivas chegam a ~-0.2)


## Vértices, índices (se não houver, sequenciais), normais e cores da primeira superfície.
static func ler(malha: ArrayMesh) -> Dictionary:
	if malha.get_surface_count() == 0:
		return {"v": PackedVector3Array(), "i": PackedInt32Array(), "n": PackedVector3Array(), "c": PackedColorArray()}
	var a := malha.surface_get_arrays(0)
	var vs: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	if ix.is_empty():
		ix.resize(vs.size())
		for k in vs.size():
			ix[k] = k
	var ns: PackedVector3Array = a[Mesh.ARRAY_NORMAL] if a[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
	var cs: PackedColorArray = a[Mesh.ARRAY_COLOR] if a[Mesh.ARRAY_COLOR] != null else PackedColorArray()
	return {"v": vs, "i": ix, "n": ns, "c": cs}


static func contar_triangulos(malha: ArrayMesh) -> int:
	return (ler(malha).i as PackedInt32Array).size() / 3


## Devolve:
##   triangulos, degenerados (área ~0), para_dentro (normal apontando para o centro da própria peça;
##   `triangulos_para_dentro` diz quais), dobradas (normal contrária à de pelo menos 2 vizinhos de aresta:
##   triângulo virado do avesso), normal_incoerente (a normal gravada discorda do sentido dos vértices),
##   pecas (partes conectadas), volume (com sinal: positivo quando as faces apontam para fora), aabb, y_min.
static func validar(malha: ArrayMesh) -> Dictionary:
	var d := ler(malha)
	var vs: PackedVector3Array = d.v
	var ix: PackedInt32Array = d.i
	var ns: PackedVector3Array = d.n
	var n_tri := ix.size() / 3
	# Peças: triângulos que dividem uma posição (quantizada a 1 mm) pertencem à mesma peça.
	var pai := PackedInt32Array()
	pai.resize(n_tri)
	for k in n_tri:
		pai[k] = k
	var dono := {}
	var ids := PackedInt32Array()          # id da posição de cada índice
	ids.resize(ix.size())
	for k in ix.size():
		var chave := Vector3i((vs[ix[k]] * 1000.0).round())
		if not dono.has(chave):
			dono[chave] = [k / 3, dono.size()]
		else:
			pai[_raiz(pai, k / 3)] = _raiz(pai, dono[chave][0])
		ids[k] = dono[chave][1]
	var soma := {}      # raiz -> [soma dos vértices, quantidade]
	for k in ix.size():
		var r := _raiz(pai, k / 3)
		var s: Array = soma.get(r, [Vector3.ZERO, 0])
		s[0] += vs[ix[k]]
		s[1] += 1
		soma[r] = s
	var normais := PackedVector3Array()
	normais.resize(n_tri)
	var arestas := {}                       # aresta (par de ids) -> triângulos que a usam
	var degenerados := 0
	var para_dentro := 0
	var ruins := PackedInt32Array()
	var incoerente := 0
	var volume := 0.0
	var caixa := AABB(vs[0], Vector3.ZERO) if vs.size() > 0 else AABB()
	for p in vs:
		caixa = caixa.expand(p)
	for k in n_tri:
		var a := vs[ix[k * 3]]
		var b := vs[ix[k * 3 + 1]]
		var c := vs[ix[k * 3 + 2]]
		var cruz := (c - a).cross(b - a)
		volume += a.dot(c.cross(b)) / 6.0
		for e in 3:
			var ia := ids[k * 3 + e]
			var ib := ids[k * 3 + (e + 1) % 3]
			var chave := mini(ia, ib) * 1000003 + maxi(ia, ib)
			var lista: Array = arestas.get(chave, [])
			lista.append(k)
			arestas[chave] = lista
		if cruz.length() * 0.5 < EPS_AREA:
			degenerados += 1
			continue
		normais[k] = cruz.normalized()
		var s: Array = soma[_raiz(pai, k)]
		var centro: Vector3 = s[0] / float(s[1])
		var radial := ((a + b + c) / 3.0 - centro).normalized()
		if normais[k].dot(radial) < COS_DENTRO:
			para_dentro += 1
			ruins.append(k)
		if ns.size() == vs.size() and normais[k].dot(ns[ix[k * 3]]) < 0.5:
			incoerente += 1
	var dobradas := 0
	for k in n_tri:
		if normais[k] == Vector3.ZERO:
			continue
		var contra := 0
		for e in 3:
			var ia := ids[k * 3 + e]
			var ib := ids[k * 3 + (e + 1) % 3]
			for t in arestas[mini(ia, ib) * 1000003 + maxi(ia, ib)]:
				if t != k and normais[t] != Vector3.ZERO and normais[t].dot(normais[k]) < COS_DOBRA:
					contra += 1
		if contra >= 2:
			dobradas += 1
	return {"triangulos": n_tri, "degenerados": degenerados, "para_dentro": para_dentro, "triangulos_para_dentro": ruins,
		"dobradas": dobradas, "normal_incoerente": incoerente, "pecas": soma.size(), "volume": volume, "aabb": caixa,
		"y_min": caixa.position.y}


static func _raiz(pai: PackedInt32Array, k: int) -> int:
	while pai[k] != k:
		pai[k] = pai[pai[k]]
		k = pai[k]
	return k


## Hash do conteúdo (posições a 0,1 mm e, se pedido, as cores a 8 bits): igual para malhas iguais.
static func hash_malha(malha: ArrayMesh, com_cor := true) -> int:
	var d := ler(malha)
	var q := PackedInt32Array()
	for p in (d.v as PackedVector3Array):
		q.append(roundi(p.x * 10000.0))
		q.append(roundi(p.y * 10000.0))
		q.append(roundi(p.z * 10000.0))
	if com_cor:
		for col in (d.c as PackedColorArray):
			q.append(col.to_rgba32())
	return hash(q)
