extends SceneTree
## A CIDADELA (Cinza e Aço) no MODO EXPLORAÇÃO: só o essencial, medido na cena montada
## (castelo.tscn, só o protagonista, portões abertos):
##   1. dá para atravessar: uma cápsula do tamanho do jogador anda por TODA porta, nos dois sentidos,
##      e sobe e desce TODA escada/rampa reta de ponta a ponta (física Jolt de verdade);
##   2. todo setor é alcançável da ponte (pelos vãos, com os atalhos fechados);
##   3. nenhum muro tranca escada ou passagem (é o item 1: a cápsula para se algo fechar o caminho)
##      e nenhuma MALHA visual tapa uma porta (raios contra a geometria que se vê, não só a colisão);
##   4. o chão das áreas construídas é horizontal (raio na colisão: cota e normal);
##   5. a terra não invade os setores (a terra fica abaixo do piso em todo setor de superfície);
##   6. as estruturas apoiam: a base de muralha, torre e arrimo fica dentro da terra;
##   7. desempenho: memória depois de carregar.
## As escadas helicoidais (setores "logico") entram no item 1 pelo traçado da espiral (massas.py).
##   godot --headless --path . --script res://tests/cidadela_test.gd

const RAIO := 0.35                 # a cápsula do jogador (player.gd)
const ALTURA := 1.8
const VEL := 4.5                   # m/s
const GRAVIDADE := 24.0
const ENTRA := 2.6                 # m: quanto a cápsula anda para dentro de cada lado da porta
const CHEGOU := 0.45
const PISO_TOL := 0.12             # m: o chão medido na colisão fica a isto da cota do setor
const NORMAL_MIN := 0.995          # cos ~5,7°
const TERRA_FOLGA := 0.25          # m: a terra fica pelo menos isto abaixo do piso
const MEMORIA_MAX_MB := 2048.0
const QUADROS_MAX := 60 * 60
const RESUMO := "res://tools/cidadela/resumo_blender.json"
const CAMADA_VISUAL := 1 << 19     # camada temporária: a malha visual vira colisão só para o item 3b
const ALTURAS_VAO := [0.3, 1.0, 1.7]    # a cápsula tem 1,8 m

var _falhas := 0
var _frames := 0
var _cena: Node
var _andantes: Array = []
var _fase := 0
var _quadros_andando := 0
var _corpos_visuais: Array = []


func _checar(nome: String, ok: bool, detalhe := "") -> void:
	print(("OK    " if ok else "FALHA ") + nome + ("  " + detalhe if detalhe != "" else ""))
	if not ok:
		_falhas += 1


func _initialize() -> void:
	if not CasteloMapa.CIDADELA:
		print("CasteloMapa.CIDADELA = false: nada a conferir")
		print("RESULTADO: APROVADO")
		quit(0)
		return
	load("res://scripts/castelo.gd").modo_exploracao = true
	_alcance()
	_cena = load("res://scenes/castelo.tscn").instantiate()
	root.add_child(_cena)


func _process(_delta: float) -> bool:
	_frames += 1
	if _fase == 0 and _frames >= 6:
		_fase = 3
		_estatico()
		_vestir_colisao_visual()
	elif _fase == 3 and _frames >= 9:
		_portas_visuais()
		_fase = 1
		_soltar_andantes()
	return false


func _physics_process(delta: float) -> bool:
	if _fase != 1 or _andantes.is_empty():
		return false
	_quadros_andando += 1
	var vivos := 0
	for a in _andantes:
		if a.fim:
			continue
		vivos += 1
		_passo(a, delta)
	if vivos == 0 or _quadros_andando > QUADROS_MAX:
		_fase = 2
		_concluir()
	return false


# ------------------------------------------------------------------ 2. alcance (dados)
func _ponto_vao(s: Setor, v: Dictionary) -> Vector2:
	var pos := float(v.pos)
	match String(v.lado):
		"norte": return Vector2(s.x + pos, s.z0())
		"sul": return Vector2(s.x + pos, s.z1())
		"leste": return Vector2(s.x1(), s.z + pos)
		_: return Vector2(s.x0(), s.z + pos)


func _dentro_dir(lado: String) -> Vector2:
	match lado:
		"norte": return Vector2(0, 1)
		"sul": return Vector2(0, -1)
		"leste": return Vector2(-1, 0)
		_: return Vector2(1, 0)


func _vizinho(setores: Array, s: Setor, p: Vector2, y: float) -> Setor:
	for o: Setor in setores:
		if o == s:
			continue
		for w in o.vaos:
			if _ponto_vao(o, w).distance_to(p) < 1.5 and absf(float(w.y) - y) < 0.6:
				return o
	return null


func _alcance() -> void:
	var setores: Array = CasteloMapa.setores()
	var ids_atalho := {}
	for a in CasteloMapa.atalhos():
		ids_atalho[String(a.setor)] = true
	var viz := {}
	for s: Setor in setores:
		viz[s.nome] = []
	for s: Setor in setores:
		for v in s.vaos:
			var o := _vizinho(setores, s, _ponto_vao(s, v), float(v.y))
			if o != null and not viz[s.nome].has(o.nome):
				viz[s.nome].append(o.nome)
	var visto := {"ponte": true}
	var fila := ["ponte"]
	while not fila.is_empty():
		var n: String = fila.pop_front()
		for m: String in viz[n]:
			if visto.has(m) or ids_atalho.has(m):
				continue
			visto[m] = true
			fila.append(m)
	var fora := []
	for s: Setor in setores:
		if not visto.has(s.nome) and not ids_atalho.has(s.nome):
			fora.append(s.nome)
	_checar("2. da ponte se chega a todo setor (atalhos fechados)", fora.is_empty(), str(fora))
	var faltam := []
	for s in CasteloMapa.setores_legado():
		if not viz.has(s.nome):
			faltam.append(s.nome)
	_checar("   os 41 ids continuam no mapa", faltam.is_empty(), str(faltam))


# ------------------------------------------------------------------ 4, 5, 6, 7 (cena parada)
func _raio_chao(x: float, z: float, y_alto: float, y_baixo: float, acima_max: float) -> Dictionary:
	var esp := root.get_world_3d().direct_space_state
	var fora: Array[RID] = []
	for _k in 6:
		var q := PhysicsRayQueryParameters3D.create(Vector3(x, y_alto, z), Vector3(x, y_baixo, z))
		q.collision_mask = 1
		q.exclude = fora
		var r := esp.intersect_ray(q)
		if r.is_empty():
			return r
		if r.position.y > acima_max:       # móvel, viga ou mesa por cima do chão: passa por ele
			fora.append(r.rid)
			continue
		return r
	return {}


func _estatico() -> void:
	var tortos := []
	var sem_chao := []
	var furos := []
	var medidos := 0
	for s: Setor in CasteloMapa.setores():
		if s.logico:
			continue
		var plano: bool = s.rampa.is_empty()
		for fx in [0.15, 0.5, 0.85]:
			for fz in [0.15, 0.5, 0.85]:
				var x: float = lerpf(s.x0() + 1.0, s.x1() - 1.0, fx)
				var z: float = lerpf(s.z0() + 1.0, s.z1() - 1.0, fz)
				var y := s.altura_em(x, z)
				# 5. a terra (o mesmo campo da colisão) fica abaixo do piso
				if not s.sub:
					var t := TerrenoCastelo.altura_em(x, z)
					if t > y - TERRA_FOLGA:
						furos.append("%s (%.0f,%.0f) terra %.2f piso %.2f" % [s.nome, x, z, t, y])
				if not plano:
					continue
				# 4. o chão de verdade (colisão) é horizontal e está na cota
				var r := _raio_chao(x, z, y + 2.4, y - 4.0, y + 0.3)
				medidos += 1
				if r.is_empty():
					sem_chao.append("%s (%.0f,%.0f)" % [s.nome, x, z])
				elif absf(r.position.y - y) > PISO_TOL or (r.normal as Vector3).y < NORMAL_MIN:
					tortos.append("%s (%.0f,%.0f) y=%.2f n=%.3f" % [s.nome, x, z, r.position.y, (r.normal as Vector3).y])
	_checar("4. chão horizontal e na cota nos setores construídos (%d pontos)" % medidos,
		tortos.is_empty() and sem_chao.is_empty(), "tortos %s  sem chão %s" % [str(tortos.slice(0, 5)), str(sem_chao.slice(0, 5))])
	_checar("5. a terra não invade nenhum setor de superfície", furos.is_empty(), "%d: %s" % [furos.size(), str(furos.slice(0, 5))])
	# 6. apoio: muralha, torre e arrimo com a base dentro da terra (nada flutuando)
	var soltos := []
	var doc := CasteloMapa.documento()
	for an in doc.muralhas:
		for t in an.trechos:
			for p in [t.a, t.b]:
				var h := TerrenoCastelo.altura_em(float(p[0]), float(p[1]))
				if float(t.base) > h + 0.05:
					soltos.append("muralha (%.0f,%.0f) base %.1f terra %.1f" % [p[0], p[1], t.base, h])
		for t in an.torres:
			var hmin := INF
			for k in 8:
				var ang := TAU * k / 8.0
				hmin = minf(hmin, TerrenoCastelo.altura_em(float(t.x) + cos(ang) * float(t.r), float(t.z) + sin(ang) * float(t.r)))
			if float(t.base) > hmin + 0.05:
				soltos.append("torre (%.0f,%.0f) base %.1f terra %.1f" % [t.x, t.z, t.base, hmin])
	for c in doc.contencoes:
		for p in [c.a, c.b]:
			var fx := float(p[0]) + float(c.fora[0]) * 1.6
			var fz := float(p[1]) + float(c.fora[1]) * 1.6
			var h := TerrenoCastelo.altura_em(fx, fz)
			if float(c.base) > h + 0.05:
				soltos.append("arrimo (%.0f,%.0f) base %.1f terra %.1f" % [p[0], p[1], c.base, h])
	_checar("6. muralhas, torres e arrimos apoiados na terra", soltos.is_empty(), "%d: %s" % [soltos.size(), str(soltos.slice(0, 5))])
	# 7. memória
	var mb := Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0
	_checar("7. memória estática depois de carregar < %.0f MB" % MEMORIA_MAX_MB, mb < MEMORIA_MAX_MB, "%.0f MB" % mb)
	var inimigos := get_nodes_in_group("famintos").size()
	_checar("   modo exploração: só o protagonista no mapa", inimigos == 0, "%d famintos" % inimigos)


# ------------------------------------------------------------------ 3b. malha visual na porta
## A cápsula só esbarra na colisão; uma peça só visual (sem colisão) atravessada na porta passaria no
## item 1 e mesmo assim taparia a vista e a passagem. Aqui toda malha visual perto de uma porta vira
## um trimesh numa camada à parte, e raios cruzam cada vão em três alturas e três faixas.
func _raios_vaos() -> Array:
	var setores: Array = CasteloMapa.setores()
	var raios := []
	for s: Setor in setores:
		if s.logico:
			continue
		for v in s.vaos:
			var p := _ponto_vao(s, v)
			var o := _vizinho(setores, s, p, float(v.y))
			if o != null and o.logico:
				continue
			var d := _dentro_dir(String(v.lado))
			var t := Vector2(-d.y, d.x)
			var meia := float(v.larg) / 2.0 - 0.8
			for f in [-meia, 0.0, meia]:
				var c: Vector2 = p + t * float(f)
				var a2: Vector2 = c + d * ENTRA
				var b2: Vector2 = c - d * ENTRA
				var ya := s.altura_em(a2.x, a2.y)
				var yb := o.altura_em(b2.x, b2.y) if o != null else TerrenoCastelo.altura_em(b2.x, b2.y)
				for h in ALTURAS_VAO:
					raios.append({"n": "%s/%s" % [s.nome, v.lado], "pts": [Vector3(a2.x, ya + h, a2.y),
						Vector3(c.x, float(v.y) + h, c.y), Vector3(b2.x, yb + h, b2.y)]})
	return raios


func _vestir_colisao_visual() -> void:
	var caixas := []
	for r in _raios_vaos():
		var bb := AABB(r.pts[0], Vector3.ZERO)
		for q in r.pts:
			bb = bb.expand(q)
		caixas.append(bb.grow(0.5))
	var jog := get_first_node_in_group("jogador")
	for mi in _malhas(_cena):
		if mi.mesh == null or (jog != null and jog.is_ancestor_of(mi)):
			continue
		var bb: AABB = mi.global_transform * mi.get_aabb()
		var perto := false
		for c in caixas:
			if bb.intersects(c):
				perto = true
				break
		if not perto:
			continue
		var corpo := StaticBody3D.new()
		corpo.collision_layer = CAMADA_VISUAL
		corpo.collision_mask = 0
		corpo.set_meta("malha", mi.get_path())
		var forma := CollisionShape3D.new()
		var sh: ConcavePolygonShape3D = mi.mesh.create_trimesh_shape()
		if sh == null:
			continue
		sh.backface_collision = true
		forma.shape = sh
		corpo.add_child(forma)
		root.add_child(corpo)
		corpo.global_transform = mi.global_transform
		_corpos_visuais.append(corpo)


func _portas_visuais() -> void:
	var ss := (_cena as Node3D).get_world_3d().direct_space_state
	var tapadas := {}
	var n := 0
	for r in _raios_vaos():
		for i in 2:
			var q := PhysicsRayQueryParameters3D.create(r.pts[i], r.pts[i + 1], CAMADA_VISUAL)
			q.hit_back_faces = true
			var hit := ss.intersect_ray(q)
			n += 1
			if not hit.is_empty():
				var m := String((hit.collider as Node).get_meta("malha", ""))
				tapadas[r.n] = "%s em %s" % [m.get_file(), str(hit.position.snapped(Vector3.ONE * 0.1))]
	for c in _corpos_visuais:
		c.queue_free()
	_corpos_visuais.clear()
	_checar("3b. nenhuma malha visual tapa porta (%d raios)" % n, tapadas.is_empty(),
		"%d: %s" % [tapadas.size(), str(tapadas.values().slice(0, 8)) + "  " + str(tapadas.keys().slice(0, 8))])


func _malhas(n: Node) -> Array:
	var a := []
	if n is MeshInstance3D:
		a.append(n)
	for c in n.get_children():
		a.append_array(_malhas(c))
	return a


# ------------------------------------------------------------------ 1 e 3. a cápsula anda
func _novo_andante(nome: String, pontos: Array) -> void:
	var c := CharacterBody3D.new()
	c.collision_layer = 0
	c.collision_mask = 1
	c.floor_snap_length = 0.5
	c.floor_max_angle = deg_to_rad(46.0)
	var f := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = RAIO
	cap.height = ALTURA
	f.shape = cap
	f.position.y = ALTURA / 2.0
	c.add_child(f)
	root.add_child(c)
	c.global_position = pontos[0] + Vector3(0, 0.15, 0)
	_andantes.append({"corpo": c, "pontos": pontos, "i": 1, "nome": nome, "parado": 0.0,
		"melhor": INF, "fim": false, "ok": false})


func _soltar_andantes() -> void:
	var setores: Array = CasteloMapa.setores()
	var n_portas := 0
	var n_escadas := 0
	for s: Setor in setores:
		if s.logico:
			continue
		for v in s.vaos:
			var p := _ponto_vao(s, v)
			var o := _vizinho(setores, s, p, float(v.y))
			if o != null and o.logico:
				continue
			var d := _dentro_dir(String(v.lado))
			var a2 := p + d * ENTRA
			var b2 := p - d * ENTRA
			var ya := s.altura_em(a2.x, a2.y)
			var yb: float
			if o != null:
				yb = o.altura_em(b2.x, b2.y)
			else:      # a ponta sul da ponte: fora fica a esplanada (a terra)
				yb = TerrenoCastelo.altura_em(b2.x, b2.y)
			_novo_andante("porta %s -> %s" % [s.nome, o.nome if o != null else "fora"],
				[Vector3(a2.x, ya, a2.y), Vector3(p.x, float(v.y), p.y), Vector3(b2.x, yb, b2.y)])
			n_portas += 1
		# a escada/rampa reta inteira, de baixo a cima e de volta
		if not s.rampa.is_empty():
			var ini: Vector3
			var fim: Vector3
			if s.rampa.eixo == "x":
				ini = Vector3(s.x0() + 0.8, 0, s.z)
				fim = Vector3(s.x1() - 0.8, 0, s.z)
			else:
				ini = Vector3(s.x, 0, s.z0() + 0.8)
				fim = Vector3(s.x, 0, s.z1() - 0.8)
			ini.y = s.altura_em(ini.x, ini.z)
			fim.y = s.altura_em(fim.x, fim.z)
			_novo_andante("lance %s ida" % s.nome, [ini, fim])
			_novo_andante("lance %s volta" % s.nome, [fim, ini])
			n_escadas += 2
	# as escadas helicoidais: o mesmo traçado de tools/cidadela/massas.py (escada_helice), com o
	# número de voltas que o Blender escolheu (resumo_blender.json)
	var resumo = JSON.parse_string(FileAccess.get_file_as_string(RESUMO))
	var voltas := {}
	for h in resumo.helices:
		voltas[String(h.setor)] = float(h.voltas)
	var n_hel := 0
	for s: Setor in setores:
		if not s.logico or not voltas.has(s.nome):
			continue
		var pts := _caminho_helice(setores, s, float(voltas[s.nome]))
		_novo_andante("hélice %s sobe" % s.nome, pts)
		var volta := pts.duplicate()
		volta.reverse()
		_novo_andante("hélice %s desce" % s.nome, volta)
		n_hel += 2
	print("      %d travessias de porta, %d lances retos e %d hélices soltos" % [n_portas, n_escadas, n_hel])


func _caminho_helice(setores: Array, s: Setor, n_voltas: float) -> Array:
	var portas := s.vaos.duplicate()
	portas.sort_custom(func(a, b): return float(a.y) < float(b.y))
	var v0: Dictionary = portas[0]
	var v1: Dictionary = portas[-1]
	var dir := {"norte": Vector2(0, -1), "sul": Vector2(0, 1), "oeste": Vector2(-1, 0), "leste": Vector2(1, 0)}
	var th0 := (dir[v0.lado] as Vector2).angle()
	var R := minf(s.largura, s.profundidade) / 2.0 - 0.9
	var rm := (0.55 + R) / 2.0
	var y0 := float(v0.y)
	var y1 := float(v1.y)
	var giro := n_voltas * TAU
	var pts := []
	var p0 := _ponto_vao(s, v0)
	var fora0 := p0 - _dentro_dir(String(v0.lado)) * ENTRA
	var o0 := _vizinho(setores, s, p0, y0)
	pts.append(Vector3(fora0.x, o0.altura_em(fora0.x, fora0.y) if o0 != null else y0, fora0.y))
	pts.append(Vector3(p0.x, y0, p0.y))
	var n := int(ceil(giro / deg_to_rad(15.0)))
	for i in n + 1:
		var f := float(i) / n
		var a := th0 + giro * f
		pts.append(Vector3(s.x + rm * cos(a), y0 + (y1 - y0) * f, s.z + rm * sin(a)))
	var p1 := _ponto_vao(s, v1)
	pts.append(Vector3(p1.x, y1, p1.y))
	var fora1 := p1 - _dentro_dir(String(v1.lado)) * ENTRA
	var o1 := _vizinho(setores, s, p1, y1)
	pts.append(Vector3(fora1.x, o1.altura_em(fora1.x, fora1.y) if o1 != null else y1, fora1.y))
	return pts


func _passo(a: Dictionary, delta: float) -> void:
	var c: CharacterBody3D = a.corpo
	var alvo: Vector3 = a.pontos[a.i]
	var d := Vector2(alvo.x - c.global_position.x, alvo.z - c.global_position.z)
	if d.length() < CHEGOU:
		a.i += 1
		a.melhor = INF
		a.parado = 0.0
		if a.i >= a.pontos.size():
			a.fim = true
			a.ok = absf(c.global_position.y - alvo.y) < 0.8
			if not a.ok:
				a.erro = "chegou em y %.2f, esperado %.2f" % [c.global_position.y, alvo.y]
			return
		alvo = a.pontos[a.i]
		d = Vector2(alvo.x - c.global_position.x, alvo.z - c.global_position.z)
	var h := d.normalized() * VEL
	c.velocity.x = h.x
	c.velocity.z = h.y
	if c.is_on_floor():
		c.velocity.y = -0.5
	else:
		c.velocity.y -= GRAVIDADE * delta
	c.move_and_slide()
	# travado: não chega mais perto em 2 s
	if d.length() < a.melhor - 0.05:
		a.melhor = d.length()
		a.parado = 0.0
	else:
		a.parado += delta
	if a.parado > 2.0 or c.global_position.y < -80.0:
		a.fim = true
		a.erro = "travou em (%.1f, %.1f, %.1f) indo para o ponto %d (%.1f, %.1f, %.1f)" % [
			c.global_position.x, c.global_position.y, c.global_position.z, a.i, alvo.x, alvo.y, alvo.z]


func _concluir() -> void:
	var ruins := []
	for a in _andantes:
		if not a.ok:
			ruins.append("%s: %s" % [a.nome, a.get("erro", "não terminou")])
	_checar("1/3. a cápsula do jogador atravessa toda porta, lance reto e hélice (%d percursos)" % _andantes.size(),
		ruins.is_empty(), "%d travaram" % ruins.size())
	for r in ruins.slice(0, 30):
		print("        " + r)
	print("RESULTADO: " + ("APROVADO" if _falhas == 0 else "REPROVADO (%d falhas)" % _falhas))
	quit(0 if _falhas == 0 else 1)
