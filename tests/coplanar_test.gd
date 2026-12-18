extends SceneTree
## CAÇA Z-FIGHTING no castelo, por medida e não por olho.
##   godot --headless --path . --script res://tests/coplanar_test.gd
##
## Percorre os TRIÂNGULOS DESENHADOS — não as caixas de colisão — e não pula face nenhuma na
## coleta. Agrupa por plano e acusa pares que se sobrepõem em área.
##
## POR QUE ASSIM. A primeira versão deste verificador lia colisores e ignorava faces horizontais
## acima de 4,9 m (os topos de parede, que são pretos dos dois lados). As duas exceções juntas o
## deixavam cego exatamente onde o bug estava: no adarve, a 7 m, e na torre, a 21. Ele dizia que o
## castelo estava limpo enquanto o chão inteiro dos setores altos piscava.
##   REGRA: um detector não pode ter exceção nenhuma. Filtre NA LEITURA, nunca na coleta.
##
## O QUE É INOFENSIVO. Duas faces no mesmo plano só brigam de forma visível se pintarem pixels
## diferentes. Como tudo no castelo é calculado em coordenadas do MUNDO, mesmo material + mesma
## tinta de vértice = mesmo pixel = briga que ninguém vê. Topo de corte de planta (R < 0,5) é preto
## dos dois lados, qualquer que seja o material. Esses dois casos são contados e não reprovam.
##
## A normal vem da MALHA, não do winding: `Lote.caixa` grava a normal de cada face e não inverte a
## ordem dos vértices do lado negativo, então derivar do winding juntava o fundo de uma caixa com o
## topo de outra — falso positivo.

const LIMITE_M2 := 300.0     # área total tolerada. Hoje são ~185 m², quase tudo fundo de parede
                             # enterrado sob o piso; o pior item isolado tem 3,5 m². (Até 13/12 a
                             # conta era pela CAIXA de cada triângulo e dava 740 para a mesma cena.)
const LIMITE_M2_CIDADELA := 400.0   # a cidadela: 60 setores, ~960 mil triângulos (1,7x o castelo antigo);
                                    # em 18/12/2026 eram 341 m², pior par 5,5 m² (faces dentro de parede)
const PIOR_M2 := 8.0         # nenhum par isolado pode passar disto
const GRUPO_MAX := 400       # plano com mais faces que isto é malha de terreno, não briga

var _cena: Node
var _f := 0


func _initialize() -> void:
	_cena = load("res://scenes/castelo.tscn").instantiate()
	root.add_child(_cena)


func _process(_d: float) -> bool:
	_f += 1
	if _f < 5:
		return false
	var tris := []
	_colher(_cena, tris)
	var planos := {}
	for t in tris:
		var k: String = t.k
		if not planos.has(k):
			planos[k] = []
		(planos[k] as Array).append(t)
	var achados := []
	var invisiveis := 0
	var soma := 0.0
	for k in planos:
		var g: Array = planos[k]
		if g.size() < 2 or g.size() > GRUPO_MAX:
			continue
		for i in g.size():
			for j in range(i + 1, g.size()):
				var a: Dictionary = g[i]
				var b: Dictionary = g[j]
				var ou: float = minf(a.u1, b.u1) - maxf(a.u0, b.u0)
				var ov: float = minf(a.v1, b.v1) - maxf(a.v0, b.v0)
				if ou < 0.03 or ov < 0.03:
					continue
				var corte: bool = (a.cor as Color).r < 0.5 and (b.cor as Color).r < 0.5
				if corte or (a.mat == b.mat and (a.cor as Color).is_equal_approx(b.cor)):
					invisiveis += 1
					continue
				# A caixa só descarta rápido; quem decide é a sobreposição REAL dos dois triângulos. Vizinhos
				# de uma malha em diagonal (o terreno) têm caixas que se cruzam sem eles se tocarem.
				var area := _sobrepoe(a.p, b.p)
				if area < 0.001:
					continue
				soma += area
				achados.append([area, "%s x %s | plano %s | %.2f x %.2f m"
					% [a.no, b.no, k, ou, ov]])
	achados.sort_custom(func(p, q): return p[0] > q[0])
	var pior: float = achados[0][0] if achados.size() > 0 else 0.0
	for n in mini(achados.size(), 6):
		print("  %6.2f m2  %s" % [achados[n][0], achados[n][1]])
	print("%d triângulos · %d pares invisíveis · %d que se veem · %.1f m2 em briga (pior %.2f m2)"
		% [tris.size(), invisiveis, achados.size(), soma, pior])
	var limite := LIMITE_M2_CIDADELA if CasteloMapa.CIDADELA else LIMITE_M2
	var ok: bool = soma <= limite and pior <= PIOR_M2
	print("RESULTADO: ", "APROVADO" if ok else "REPROVADO")
	quit(0 if ok else 1)
	return true


## Área comum a dois triângulos do mesmo plano, em m2.
func _sobrepoe(p: PackedVector2Array, q: PackedVector2Array) -> float:
	var total := 0.0
	for r: PackedVector2Array in Geometry2D.intersect_polygons(p, q):
		var s := 0.0
		for i in r.size():
			s += r[i].cross(r[(i + 1) % r.size()])
		total += absf(s) * 0.5
	return total


func _colher(n: Node, fora: Array) -> void:
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		var mi := n as MeshInstance3D
		var m: Mesh = mi.mesh
		var g := mi.global_transform
		for s in m.get_surface_count():
			var arr := m.surface_get_arrays(s)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null \
				else PackedInt32Array()
			var cs: PackedColorArray = arr[Mesh.ARRAY_COLOR] if arr[Mesh.ARRAY_COLOR] != null \
				else PackedColorArray()
			var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL] if arr[Mesh.ARRAY_NORMAL] != null \
				else PackedVector3Array()
			var mt: Material = m.surface_get_material(s)
			var nome: String = str(mt.get_instance_id()) if mt != null else "-"
			var qtd: int = idx.size() if idx.size() > 0 else vs.size()
			var q := 0
			while q + 2 < qtd:
				var i0: int = idx[q] if idx.size() > 0 else q
				var i1: int = idx[q + 1] if idx.size() > 0 else q + 1
				var i2: int = idx[q + 2] if idx.size() > 0 else q + 2
				q += 3
				var a := g * vs[i0]
				var b := g * vs[i1]
				var c := g * vs[i2]
				var nor: Vector3 = (g.basis * ns[i0]) if ns.size() > i0 else (b - a).cross(c - a)
				if nor.length() < 1e-6:
					continue
				nor = nor.normalized()
				var eixo := 0
				if absf(nor.y) >= absf(nor.x) and absf(nor.y) >= absf(nor.z):
					eixo = 1
				elif absf(nor.z) > absf(nor.x):
					eixo = 2
				var u := (eixo + 1) % 3
				var v := (eixo + 2) % 3
				fora.append({
					"k": "%.2f,%.2f,%.2f|%.3f" % [nor.x, nor.y, nor.z, nor.dot(a)],
					"no": String(mi.name).substr(0, 22), "mat": nome,
					"cor": cs[i0] if cs.size() > i0 else Color.WHITE,
					"p": PackedVector2Array([Vector2(a[u], a[v]), Vector2(b[u], b[v]), Vector2(c[u], c[v])]),
					"u0": minf(minf(a[u], b[u]), c[u]), "u1": maxf(maxf(a[u], b[u]), c[u]),
					"v0": minf(minf(a[v], b[v]), c[v]), "v1": maxf(maxf(a[v], b[v]), c[v])})
	for f in n.get_children():
		_colher(f, fora)
