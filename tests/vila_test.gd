extends SceneTree
## A VILA DOS CASEBRES, por medida: caminho, becos, frestas, limites e triângulos.
##   godot --headless --path . --script res://tests/vila_test.gd [-- planta.png]
##
## POR QUE EXISTE. A vila é um labirinto de casas com colisor, e "dá para passar" não se confere
## por captura: o beiral tapa o chão, a câmera encurta o fundo, e um vão de 0,8 m parece rua na
## foto e é parede para a cápsula. Aqui o chão é amostrado de 10 em 10 cm contra os colisores, e
## a largura de cada passagem sai de uma transformada de distância exata — não de olho.
##
## O QUE ELE CONFERE
##  1. A ROTA: do vão leste (vem do Pátio de Entrada) ao vão norte (vai para os Becos) existe, e o
##     ponto mais estreito dela tem pelo menos BECO_MIN. Imprime onde fica esse ponto e quanto se
##     anda — numa vila-labirinto o percurso tem que ser bem mais longo que a linha reta.
##  2. FRESTAS AMBÍGUAS: vão entre duas peças grandes (casa, muro) que a cápsula atravessa mas que
##     não chega a ser beco. É o pior dos dois mundos: o jogador acha que é parede e o inimigo
##     passa, ou acha que é rua e entala. Vão de casa é ou beco (>= BECO_MIN) ou fechado (< CAPSULA).
##  3. LIMITES: nenhuma malha passa de LIMITE (a parede tem 2 m e avança 1 m para dentro).
##  4. ORÇAMENTO: a soma dos triângulos das peças da vila não passa de TETO_TRIS.
##
## Com um caminho .png no fim, grava a planta medida: preto = colisor, cinza = folga, vermelho = a
## rota, amarelo = fresta ambígua.

const TETO_TRIS := 9000                      # orçamento da vila inteira (casas + objetos)
const LIMITE_LEGADO := Rect2(-78.5, 45.5, 53.0, 45.0)   # x -78,5..-25,5  z 45,5..90,5
const AREA_LEGADO := Rect2(-81.0, 39.0, 61.0, 55.0)     # o que se amostra: a vila e um pouco além dos vãos
const PASSO := 0.1                           # metros por célula
const ALTURAS := [0.4, 1.0]                  # pega barril (0,9 m) e cerca (1,1 m), passa sob o beiral
const ENTRADA_LEGADO := Vector2(-21.0, 68.0)        # no Pátio de Entrada, diante do vão leste
const SAIDA_LEGADO := Vector2(-52.0, 41.0)          # nos Becos, depois do vão norte
const CAPSULA := 0.70                        # diâmetro da cápsula de Aldric (raio 0,35 em player.gd)
const BECO_MIN := 2.0                        # a rota principal não estreita abaixo disto
const FRESTA_MAX := 1.6                      # acima disto um vão já lê como passagem
const PECA_GRANDE := ["casas", "muralhas"]   # só vão ENTRE estas é que precisa ser decidido

var _cena: Node
var _f := 0
var _nx := 0
var _nz := 0
var _bloq := PackedByteArray()
var _dono := PackedInt32Array()              # que colisor ocupa a célula (índice em _nomes)
var _nomes: Array[String] = []
var _dist := PackedFloat32Array()            # metros até o colisor mais próximo
var _falhas := 0


# Na cidadela a vila mudou de lugar e virou rampa (0 -> 6 m): os mesmos recortes saem do setor
var _limite := LIMITE_LEGADO
var _area := AREA_LEGADO
var _entrada := ENTRADA_LEGADO
var _saida := SAIDA_LEGADO


func _initialize() -> void:
	if CasteloMapa.CIDADELA:
		for s in CasteloMapa.setores():
			if s.nome != "vila":
				continue
			_limite = Rect2(s.x0() + 1.5, s.z0() + 1.5, s.largura - 3.0, s.profundidade - 3.0)
			_area = Rect2(s.x0() - 1.0, s.z0() - 5.0, s.largura + 5.0, s.profundidade + 7.0)
			for v in s.vaos:
				if v.lado == "leste":
					_entrada = Vector2(s.x1() + 3.0, s.z + float(v.pos))
				elif v.lado == "norte":
					_saida = Vector2(s.x + float(v.pos), s.z0() - 3.0)
	_cena = load("res://scenes/castelo.tscn").instantiate()
	root.add_child(_cena)


func _checar(nome: String, ok: bool, detalhe := "") -> void:
	print(("OK    " if ok else "FALHA ") + nome + ("  " + detalhe if detalhe != "" else ""))
	if not ok:
		_falhas += 1


func _process(_d: float) -> bool:
	_f += 1
	if _f < 5:
		return false
	# Aldric fica fora da área medida: o colisor dele não é parede.
	_cena.jogador.global_position = Vector3(0, 0.3, 120)
	_cena.jogador.set_physics_process(false)
	if _f < 8:
		return false
	var pecas := _pecas_da_vila()
	_conferir_limites_e_orcamento(pecas)
	_amostrar()
	_distancia()
	var rota := _rota()
	var frestas := _frestas()
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		_gravar(args[0], rota, frestas)
	print("RESULTADO: ", "APROVADO" if _falhas == 0 else "REPROVADO (%d)" % _falhas)
	quit(0 if _falhas == 0 else 1)
	return true


## As peças do cenário cujo pivô cai na vila.
func _pecas_da_vila() -> Array:
	var vila: Setor = null
	for s in _cena.setores:
		if s.nome == "vila":
			vila = s
	var r := []
	for c in _cena.get_node("Cenario").get_children():
		if vila.contem((c as Node3D).position.x, (c as Node3D).position.z):
			r.append(c)
	return r


func _conferir_limites_e_orcamento(pecas: Array) -> void:
	var tris := 0
	var por_asset := {}
	var fora := []
	for c in pecas:
		var malhas: Array = (c as Node).find_children("*", "MeshInstance3D", true, false)
		if c is MeshInstance3D:
			malhas.append(c)
		for mi in malhas:
			var t := BibliotecaProc.triangulos((mi as MeshInstance3D).mesh)
			tris += t
			var nome := String(mi.name)    # BibliotecaProc.instanciar dá à malha o nome do asset
			por_asset[nome] = por_asset.get(nome, 0) + t
			var caixa: AABB = (mi as MeshInstance3D).global_transform * (mi as MeshInstance3D).get_aabb()
			if caixa.position.x < _limite.position.x - 0.01 or caixa.end.x > _limite.end.x + 0.01 \
					or caixa.position.z < _limite.position.y - 0.01 or caixa.end.z > _limite.end.y + 0.01:
				fora.append("%s x %.2f..%.2f z %.2f..%.2f" % [c.name, caixa.position.x, caixa.end.x,
					caixa.position.z, caixa.end.z])
	var chaves := por_asset.keys()
	chaves.sort_custom(func(a, b): return por_asset[a] > por_asset[b])
	var linhas := []
	for k in chaves:
		linhas.append("%s %d" % [k, por_asset[k]])
	print("peças na vila: %d   triângulos: %d de %d" % [pecas.size(), tris, TETO_TRIS])
	print("   por asset: ", ", ".join(linhas))
	_checar("a vila cabe no orçamento", tris <= TETO_TRIS, "%d tris" % tris)
	_checar("nenhuma malha passa da parede", fora.is_empty(), str(fora))


func _amostrar() -> void:
	_nx = int(_area.size.x / PASSO)
	_nz = int(_area.size.y / PASSO)
	_bloq.resize(_nx * _nz)
	_dono.resize(_nx * _nz)
	var espaco: PhysicsDirectSpaceState3D = (_cena as Node3D).get_world_3d().direct_space_state
	var q := PhysicsPointQueryParameters3D.new()
	q.collide_with_areas = false
	var indice := {}
	for iz in _nz:
		for ix in _nx:
			var i := iz * _nx + ix
			_bloq[i] = 0
			_dono[i] = -1
			var p := _mundo(ix, iz)
			for h in ALTURAS:
				q.position = Vector3(p.x, _chao(p) + h, p.y)
				var r: Array[Dictionary] = espaco.intersect_point(q, 1)
				if not r.is_empty():
					var n := _nome_de(r[0].collider)
					if not indice.has(n):
						indice[n] = _nomes.size()
						_nomes.append(n)
					_bloq[i] = 1
					_dono[i] = indice[n]
					break


## Nome legível do colisor: o nó da peça (Pedra_<asset>_<i>) ou o do setor que levantou a parede.
func _nome_de(o: Object) -> String:
	var n := o as Node
	return String(n.name) if n != null else "?"


func _mundo(ix: int, iz: int) -> Vector2:
	return Vector2(_area.position.x + (ix + 0.5) * PASSO, _area.position.y + (iz + 0.5) * PASSO)


func _celula(p: Vector2) -> int:
	return int((p.y - _area.position.y) / PASSO) * _nx + int((p.x - _area.position.x) / PASSO)


## Distância euclidiana EXATA até a célula bloqueada mais próxima (Felzenszwalb, duas passadas).
## Aproximação de chanfro erraria até 8 % justamente na medida que decide beco ou parede.
func _distancia() -> void:
	var inf := 1e12
	var g := PackedFloat32Array()
	g.resize(_nx * _nz)
	for i in _nx * _nz:
		g[i] = 0.0 if _bloq[i] == 1 else inf
	var linha := PackedFloat32Array()
	for iz in _nz:
		linha.resize(_nx)
		for ix in _nx:
			linha[ix] = g[iz * _nx + ix]
		var r := _edt_1d(linha)
		for ix in _nx:
			g[iz * _nx + ix] = r[ix]
	var coluna := PackedFloat32Array()
	coluna.resize(_nz)
	_dist.resize(_nx * _nz)
	for ix in _nx:
		for iz in _nz:
			coluna[iz] = g[iz * _nx + ix]
		var r := _edt_1d(coluna)
		for iz in _nz:
			_dist[iz * _nx + ix] = sqrt(r[iz]) * PASSO


func _edt_1d(f: PackedFloat32Array) -> PackedFloat32Array:
	var n := f.size()
	var d := PackedFloat32Array()
	d.resize(n)
	var v := PackedInt32Array()
	v.resize(n)
	var z := PackedFloat32Array()
	z.resize(n + 1)
	var k := 0
	v[0] = 0
	z[0] = -1e20
	z[1] = 1e20
	for q in range(1, n):
		var s := ((f[q] + q * q) - (f[v[k]] + v[k] * v[k])) / (2.0 * q - 2.0 * v[k])
		while s <= z[k]:
			k -= 1
			s = ((f[q] + q * q) - (f[v[k]] + v[k] * v[k])) / (2.0 * q - 2.0 * v[k])
		k += 1
		v[k] = q
		z[k] = s
		z[k + 1] = 1e20
	k = 0
	for q in n:
		while z[k + 1] < q:
			k += 1
		d[q] = (q - v[k]) * (q - v[k]) + f[v[k]]
	return d


## Largura livre de uma passagem cuja linha do meio passa por esta célula.
func _largura(i: int) -> float:
	return 2.0 * _dist[i] - PASSO


## A rota de gargalo mais largo e o percurso mais curto que a cápsula consegue fazer. Imprime ONDE
## fica o ponto mais estreito: é lá que se mexe se reprovar.
func _rota() -> PackedInt32Array:
	var a := _celula(_entrada)
	var b := _celula(_saida)
	var curta := _bfs(a, b, CAPSULA * 0.5 + PASSO * 0.5)
	if curta.is_empty():
		_checar("a vila se atravessa do vão leste ao vão norte", false, "nem a cápsula passa")
		return PackedInt32Array()
	_pior = _mais_larga(a, b)
	var pior := _pior
	var p := _mundo(pior % _nx, pior / _nx)
	var reta := _entrada.distance_to(_saida)
	print("rota: gargalo de %.2f m em x %.1f z %.1f   ·   percurso mais curto %.0f m (linha reta %.0f m, %.1fx)"
		% [_largura(pior), p.x, p.y, _comprimento(curta), reta, _comprimento(curta) / reta])
	_checar("a rota principal não estreita abaixo de %.1f m" % BECO_MIN, _largura(pior) >= BECO_MIN - 0.001,
		"%.2f m" % _largura(pior))
	# O jogador não anda pela rota MAIS LARGA, anda pela mais curta. Se o mais curto exigindo becos
	# de BECO_MIN sai do mesmo tamanho que o mais curto livre, o caminho natural nunca aperta
	# abaixo disso; se sai bem mais longo, há um atalho estreito que o jogador vai preferir.
	var com_beco := _bfs(a, b, (BECO_MIN + PASSO) * 0.5)
	var razao := _comprimento(com_beco) / _comprimento(curta) if not com_beco.is_empty() else INF
	print("      exigindo becos de %.1f m o percurso tem %.0f m (%.2fx o mais curto)"
		% [BECO_MIN, _comprimento(com_beco), razao])
	_checar("o caminho natural não passa por aperto menor que %.1f m" % BECO_MIN, razao <= 1.1,
		"%.2fx" % razao)
	return curta


## Caminho de gargalo máximo (Dijkstra de max-min, fila por baldes de 1 cm). Cada célula guarda
## qual é a célula mais estreita do melhor caminho até ela; devolve a de `b`.
## POR QUE NÃO busca binária + BFS: ela acerta o VALOR do gargalo, mas o caminho que devolve é um
## qualquer acima do limiar, e o ponto onde ele encosta no limiar pode estar longe do gargalo real.
func _mais_larga(a: int, b: int) -> int:
	var val := PackedFloat32Array()
	val.resize(_nx * _nz)
	val.fill(-1.0)
	var onde := PackedInt32Array()
	onde.resize(_nx * _nz)
	var baldes: Array[PackedInt32Array] = []
	var nb := 700
	baldes.resize(nb)
	for k in nb:
		baldes[k] = PackedInt32Array()
	val[a] = _dist[a]
	onde[a] = a
	var topo := mini(int(_dist[a] * 100.0), nb - 1)
	baldes[topo].append(a)
	while topo >= 0:
		if baldes[topo].is_empty():
			topo -= 1
			continue
		var i: int = baldes[topo][baldes[topo].size() - 1]
		baldes[topo].remove_at(baldes[topo].size() - 1)
		if mini(int(val[i] * 100.0), nb - 1) != topo:
			continue      # entrada velha: a célula já saiu por um balde mais alto
		if i == b:
			return onde[b]
		var ix := i % _nx
		var iz := i / _nx
		for dz in [-1, 0, 1]:
			for dx in [-1, 0, 1]:
				var jx: int = ix + dx
				var jz: int = iz + dz
				if (dx == 0 and dz == 0) or jx < 0 or jz < 0 or jx >= _nx or jz >= _nz:
					continue
				var j := jz * _nx + jx
				var cand := minf(val[i], _dist[j])
				if cand > val[j]:
					val[j] = cand
					onde[j] = j if _dist[j] < val[i] else onde[i]
					baldes[mini(int(cand * 100.0), nb - 1)].append(j)
	return onde[b]


var _pior := -1


func _comprimento(cam: PackedInt32Array) -> float:
	var s := 0.0
	for k in range(1, cam.size()):
		var dx := absi(cam[k] % _nx - cam[k - 1] % _nx)
		var dz := absi(cam[k] / _nx - cam[k - 1] / _nx)
		s += PASSO * (1.41421 if dx + dz == 2 else 1.0)
	return s


## BFS em 8 vizinhos só por células com folga >= `folga`. Devolve o caminho (vazio se não liga).
func _bfs(a: int, b: int, folga: float) -> PackedInt32Array:
	if _dist[a] < folga or _dist[b] < folga:
		return PackedInt32Array()
	var pai := PackedInt32Array()
	pai.resize(_nx * _nz)
	pai.fill(-1)
	pai[a] = a
	var fila := PackedInt32Array([a])
	var cab := 0
	while cab < fila.size():
		var i := fila[cab]
		cab += 1
		if i == b:
			break
		var ix := i % _nx
		var iz := i / _nx
		for dz in [-1, 0, 1]:
			for dx in [-1, 0, 1]:
				if dx == 0 and dz == 0:
					continue
				var jx: int = ix + dx
				var jz: int = iz + dz
				if jx < 0 or jz < 0 or jx >= _nx or jz >= _nz:
					continue
				var j := jz * _nx + jx
				if pai[j] != -1 or _dist[j] < folga:
					continue
				pai[j] = i
				fila.append(j)
	if pai[b] == -1:
		return PackedInt32Array()
	var cam := PackedInt32Array()
	var c := b
	while c != a:
		cam.append(c)
		c = pai[c]
	cam.append(a)
	cam.reverse()
	return cam


## Onde a cápsula chega partindo de `a` (1 = chega).
func _alcance(a: int, folga: float) -> PackedByteArray:
	var visto := PackedByteArray()
	visto.resize(_nx * _nz)
	visto[a] = 1
	var fila := PackedInt32Array([a])
	var cab := 0
	while cab < fila.size():
		var i := fila[cab]
		cab += 1
		var ix := i % _nx
		var iz := i / _nx
		for dz in [-1, 0, 1]:
			for dx in [-1, 0, 1]:
				var jx: int = ix + dx
				var jz: int = iz + dz
				if jx < 0 or jz < 0 or jx >= _nx or jz >= _nz:
					continue
				var j := jz * _nx + jx
				if visto[j] == 0 and _dist[j] >= folga:
					visto[j] = 1
					fila.append(j)
	return visto


## Passagem estreita entre DUAS peças grandes diferentes. A largura é medida DE FATO: de cada
## célula livre anda-se de través nos dois sentidos até bater, e o vão é a soma — na direção em
## que ele é menor, que é a perpendicular à passagem. Só vale se os dois lados batem perto (a
## pouco mais que a folga da célula): perto da quina de uma casa solta a folga é pequena, mas do
## outro lado não há nada, e isso não é fresta.
## Fresta só conta se a cápsula de fato passa, se ainda não é beco, e se Aldric CHEGA até ela: o
## vão entre a casa e a muralha tampado por barris não é problema de ninguém.
func _frestas() -> Array:
	var achadas := {}
	var chega := _alcance(_celula(_entrada), CAPSULA * 0.5 + PASSO * 0.5)
	var dirs := [Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1), Vector2i(1, -1)]
	for iz in range(1, _nz - 1):
		for ix in range(1, _nx - 1):
			var i := iz * _nx + ix
			if _bloq[i] == 1 or chega[i] == 0:
				continue
			if _dist[i] >= FRESTA_MAX * 0.5 + PASSO:
				continue
			var p := _mundo(ix, iz)
			if not _limite.has_point(p):
				continue
			var melhor := {}
			for d in dirs:
				var passo: float = PASSO * (1.41421 if d.x != 0 and d.y != 0 else 1.0)
				var alcance := int((_dist[i] * 1.4 + 0.2) / passo) + 1
				var lado1 := _bater(ix, iz, d, alcance)
				var lado2 := _bater(ix, iz, -d, alcance)
				if lado1.is_empty() or lado2.is_empty():
					continue
				var vao: float = (int(lado1[0]) + int(lado2[0]) - 1) * passo
				if melhor.is_empty() or vao < melhor.w:
					melhor = {"w": vao, "a": lado1[1], "b": lado2[1], "d": d}
			if melhor.is_empty() or melhor.w < CAPSULA or melhor.w >= FRESTA_MAX:
				continue
			# CANTO NÃO É PASSAGEM. No canto de dentro entre duas peças (a taverna encostada no
			# casebre) a medida de través acha os dois lados perto, mas ao longo da "passagem" o
			# canto fecha logo. Num vão de verdade há chão livre para os dois lados por pelo menos
			# meia largura; num canto de 90° a ponta fica exatamente a meia largura.
			var d0: Vector2i = melhor.d
			var ao_longo := Vector2i(-d0.y, d0.x)
			var passo_l: float = PASSO * (1.41421 if ao_longo.x != 0 and ao_longo.y != 0 else 1.0)
			var livre := int((melhor.w * 0.5 + 0.25) / passo_l) + 1
			if not _bater(ix, iz, ao_longo, livre).is_empty() or not _bater(ix, iz, -ao_longo, livre).is_empty():
				continue
			var na: String = melhor.a
			var nb: String = melhor.b
			if na == nb or not _grande(na) or not _grande(nb):
				continue
			var chave := "%s | %s" % ([na, nb] if na < nb else [nb, na])
			if not achadas.has(chave) or achadas[chave].w > melhor.w:
				achadas[chave] = {"w": melhor.w, "p": p, "i": i}
	var r := []
	for k in achadas:
		r.append({"par": k, "w": achadas[k].w, "p": achadas[k].p, "i": achadas[k].i})
	r.sort_custom(func(a, b): return a.w < b.w)
	for f in r:
		print("   fresta %.2f m em x %.1f z %.1f  entre %s" % [f.w, f.p.x, f.p.y, f.par])
	_checar("nenhuma fresta ambígua entre casas (%.1f a %.1f m)" % [CAPSULA, FRESTA_MAX], r.is_empty(),
		"%d frestas" % r.size())
	return r


## Anda da célula na direção `d` até `limite` passos: [passos até bater, quem bateu], ou [] se não bateu.
func _bater(ix: int, iz: int, d: Vector2i, limite: int) -> Array:
	var x := ix
	var z := iz
	for k in range(1, limite + 1):
		x += d.x
		z += d.y
		if x < 0 or z < 0 or x >= _nx or z >= _nz:
			return []
		var j := z * _nx + x
		if _bloq[j] == 1:
			return [k, _nomes[_dono[j]]]
	return []


func _grande(nome: String) -> bool:
	for cat in PECA_GRANDE:
		for a in CenarioCastelo.CAT[cat]:
			if nome.begins_with("Pedra_%s_" % a):
				return true
	# A parede do próprio setor também é peça grande: vão entre casa e muralha conta igual.
	return not nome.begins_with("Pedra_")


func _gravar(caminho: String, rota: PackedInt32Array, frestas: Array) -> void:
	var img := Image.create(_nx, _nz, false, Image.FORMAT_RGB8)
	var chega := _alcance(_celula(_entrada), CAPSULA * 0.5 + PASSO * 0.5)
	for iz in _nz:
		for ix in _nx:
			var i := iz * _nx + ix
			if _bloq[i] == 1:
				img.set_pixel(ix, iz, Color(0.05, 0.05, 0.06))
			else:
				var w := _largura(i)
				var c := clampf(w / 6.0, 0.0, 1.0)
				var cor := Color(0.25 + 0.55 * c, 0.25 + 0.55 * c, 0.25 + 0.55 * c)
				if w < CAPSULA:
					cor = Color(0.35, 0.12, 0.10)
				elif chega[i] == 0:
					cor = Color(0.12, 0.16, 0.30)     # azul: livre, mas Aldric não chega
				img.set_pixel(ix, iz, cor)
	for i in rota:
		img.set_pixel(i % _nx, i / _nx, Color(0.95, 0.15, 0.1))
	if _pior >= 0:
		for dz in range(-5, 6):
			for dx in range(-5, 6):
				var x: int = _pior % _nx + dx
				var z: int = _pior / _nx + dz
				if x >= 0 and z >= 0 and x < _nx and z < _nz:
					img.set_pixel(x, z, Color(0.9, 0.1, 0.9))     # magenta: o gargalo da rota
	for f in frestas:
		var i: int = f.i
		for dz in range(-3, 4):
			for dx in range(-3, 4):
				var x: int = i % _nx + dx
				var z: int = i / _nx + dz
				if x >= 0 and z >= 0 and x < _nx and z < _nz:
					img.set_pixel(x, z, Color(1.0, 0.85, 0.1))
	img.save_png(caminho)
	print("planta medida gravada em ", caminho)


## O piso sob o ponto: o do setor (a vila da cidadela é rampa) ou o da terra lá fora.
func _chao(p: Vector2) -> float:
	var s: Setor = Setor.em(_cena.setores, p.x, p.y)
	return s.altura_em(p.x, p.y) if s != null else 0.0
