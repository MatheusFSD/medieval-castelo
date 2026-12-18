extends SceneTree
## O TERRENO DE FORA por medida: fosso, ponte, campo e orçamento de polígonos.
##   godot --headless --path . --script res://tests/terreno_castelo_test.gd
##
## O que reprova: a ponte sem terra nas duas pontas, o fosso raso ou largo demais, um ponto do campo
## de onde se caia no fosso, peça do cenário plantada no barranco, e triângulo acima do teto.

const TETO_TRIS := 4500          # o terreno em grade que existia antes tinha 4.506, sem os vãos entre
                                 # as salas nem a margem de fora
const PASSO := 0.25              # grade da varredura de alcance
const RAIO := 0.35               # a cápsula do jogador (player.gd)
const ALTURA := 1.8
const DEGRAU := 0.45             # quanto ele sobe de uma célula para a outra
const QUEDA := 1.2               # descer mais que isto de um passo para o outro é cair

var _cena: Node3D
var _f := 0
var _ok := true
var _corpo: CharacterBody3D
var _trechos := [                # caminhadas de verdade, com física: [de, para]
	[Vector3(0, 1, 146), Vector3(0, 0, 128), "do campo para a ponte, de frente"],
	[Vector3(15, 1, 133.5), Vector3(6, 0, 133.5), "do campo para a ponte, pelo lado leste"],
	[Vector3(-15, 1, 133.5), Vector3(-6, 0, 133.5), "do campo para a ponte, pelo lado oeste"],
	[Vector3(26, 1, 134), Vector3(26, 0, 112), "contra o fosso, a leste"],
	[Vector3(-26, 1, 134), Vector3(-26, 0, 112), "contra o fosso, a oeste"],
]
var _t := -1
var _passos := 0


func _initialize() -> void:
	# O fosso, a ponte e o campo deste teste são os do castelo antigo (coordenadas fixas). Na cidadela
	# a terra é outra (tools/cidadela) e quem a confere é o cidadela_test.
	if CasteloMapa.CIDADELA:
		print("RESULTADO: PULADO (CasteloMapa.CIDADELA: a terra da cidadela é conferida em cidadela_test)")
		quit(0)
		return
	_cena = load("res://scenes/castelo.tscn").instantiate()
	root.add_child(_cena)


func _confere(nome: String, passou: bool, detalhe := "") -> void:
	print("OK    " if passou else "FALHA ", nome, "  ", detalhe)
	_ok = _ok and passou


func _physics_process(delta: float) -> bool:
	_f += 1
	if _f < 5:
		return false
	if _f == 5:
		_medir()
		return false
	return _andar(delta)


func _chao(x: float, z: float) -> float:
	var s: Setor = Setor.em(_cena.setores, x, z)
	return s.altura_em(x, z) if s != null else TerrenoCastelo.altura_em(x, z)


func _medir() -> void:
	var tris := 0
	for mi: MeshInstance3D in _cena.get_node("TerrenoExterno").find_children("*", "MeshInstance3D", true, false):
		var n := mi.mesh.get_faces().size() / 3
		print("      ", mi.name, ": ", n, " triângulos")
		tris += n
	_confere("cabe no orçamento", tris <= TETO_TRIS, "%d de %d" % [tris, TETO_TRIS])

	# A PONTE: terra encostada nas duas pontas, água no meio
	var pontas := true
	for x: float in [-10.6, 10.6]:
		for z: float in [101.5, 102.5, 129.5, 132.0, 135.5]:
			pontas = pontas and TerrenoCastelo.altura_em(x, z) > -0.7
	_confere("a ponte pousa em terra nas duas pontas", pontas)
	for x: float in [-11.0, 11.0]:
		var ini := INF
		var fim := -INF
		var fundo := 0.0
		for i in 137:
			var z := 101.5 + i * 0.25         # antes disto é o pé da muralha da barbacã
			var h := TerrenoCastelo.altura_em(x, z)
			fundo = minf(fundo, h)
			if h < -1.0:
				ini = minf(ini, z)
				fim = maxf(fim, z)
		_confere("o fosso sob a ponte, em x %.0f" % x, fim - ini > 14.0 and fim - ini < 26.0 and fundo < -6.0,
			"z %.1f a %.1f: %.1f m de boca, %.1f m de fundo" % [ini, fim, fim - ini, -fundo])

	# NENHUM VÃO SEM CHÃO: todo ponto em volta das salas, até 40 m da muralha, tem terra
	var buracos := []
	for iz in range(-270, 110, 2):
		for ix in range(-205, 136, 2):
			var perto := INF
			for s: Setor in _cena.setores:
				var dx := maxf(maxf(s.x0() - ix, ix - s.x1()), 0.0)
				var dz := maxf(maxf(s.z0() - iz, iz - s.z1()), 0.0)
				perto = minf(perto, sqrt(dx * dx + dz * dz))
			if perto > 1.0 and perto < 40.0 and not TerrenoCastelo.tem_chao(ix, iz):
				buracos.append("(%d, %d)" % [ix, iz])
	_confere("nenhum vão sem chão em volta das salas", buracos.is_empty(),
		"%d pontos %s" % [buracos.size(), str(buracos.slice(0, 6))])

	# O CENÁRIO DE FORA: nada plantado no barranco
	var tortas := []
	for c: Dictionary in CenarioCastelo.PECAS:
		if Setor.em(_cena.setores, c.x, c.z) != null:
			continue
		var h := TerrenoCastelo.altura_em(c.x, c.z)
		var pior := 0.0
		for a in 8:
			var d := Vector2.from_angle(TAU * a / 8.0) * 0.5
			pior = maxf(pior, absf(TerrenoCastelo.altura_em(c.x + d.x, c.z + d.y) - h))
		if pior > 0.5 or h < -4.0:
			tortas.append("%s (%.1f, %.1f) y %.1f, desnível %.1f" % [c.a, c.x, c.z, h, pior])
	_confere("nenhuma peça no barranco", tortas.is_empty(), str(tortas))
	_varrer()


## ALCANCE: de onde o jogador nasce, espalha a cápsula pelo chão e vê se alguma célula cai no fosso.
func _varrer() -> void:
	var espaco: PhysicsDirectSpaceState3D = _cena.get_world_3d().direct_space_state
	var forma := CapsuleShape3D.new()
	forma.radius = RAIO
	forma.height = ALTURA
	var q := PhysicsShapeQueryParameters3D.new()
	q.shape = forma
	q.collision_mask = 1
	var ignora: Array[RID] = [(_cena.get_node("TerrenoExterno/SolidoTerreno") as StaticBody3D).get_rid()]
	q.exclude = ignora
	var inicio := Vector2i(0, roundi(CasteloMapa.INICIO.z / PASSO))
	var visto := {inicio: true}
	var fila: Array[Vector2i] = [inicio]
	var quedas := []
	var campo := 0
	var norte := false
	var i := 0
	while i < fila.size():
		var c := fila[i]
		i += 1
		var x := c.x * PASSO
		var z := c.y * PASSO
		var h := _chao(x, z)
		if z > 136.0:
			campo += 1
		if z < 98.0:
			norte = true
			continue                      # chegou na barbacã: dali em diante é outro assunto
		for p: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var v := c + p
			if visto.has(v):
				continue
			var nx := v.x * PASSO
			var nz := v.y * PASSO
			var nh := _chao(nx, nz)
			if nh - h > DEGRAU:
				continue
			q.transform = Transform3D(Basis(), Vector3(nx, nh + ALTURA * 0.5 + 0.12, nz))
			if not espaco.intersect_shape(q, 1).is_empty():
				continue
			visto[v] = true
			if h - nh > QUEDA or nh < -5.0:
				quedas.append("(%.2f, %.2f)" % [nx, nz])
				continue
			fila.append(v)
	_confere("de lugar nenhum se cai no fosso", quedas.is_empty(), str(quedas.slice(0, 6)))
	_confere("a ponte leva à barbacã", norte)
	_confere("há campo para andar", campo * PASSO * PASSO > 1500.0, "%.0f m2" % (campo * PASSO * PASSO))


## Caminhadas com move_and_slide, para o degrau da ponte e a barreira valerem com a física de verdade.
func _andar(delta: float) -> bool:
	if _corpo == null:
		_corpo = CharacterBody3D.new()
		var cs := CollisionShape3D.new()
		var forma := CapsuleShape3D.new()
		forma.radius = RAIO
		forma.height = ALTURA
		cs.shape = forma
		cs.position.y = ALTURA * 0.5
		_corpo.add_child(cs)
		_corpo.collision_layer = 0
		_corpo.collision_mask = 1
		_corpo.floor_snap_length = 0.5
		_cena.add_child(_corpo)
	if _t < 0 or _passos > 420:
		if _t >= 0:
			var fim := _corpo.global_position
			var alvo: Vector3 = _trechos[_t][1]
			var contra: bool = (_trechos[_t][2] as String).begins_with("contra")
			var chegou := Vector2(fim.x - alvo.x, fim.z - alvo.z).length() < 1.0
			_confere(_trechos[_t][2], (fim.y > -3.0 and not chegou) if contra else (chegou and fim.y > -0.2),
				"parou em (%.1f, %.1f, %.1f)" % [fim.x, fim.y, fim.z])
		_t += 1
		_passos = 0
		if _t >= _trechos.size():
			print("RESULTADO: ", "APROVADO" if _ok else "REPROVADO")
			quit(0 if _ok else 1)
			return true
		_corpo.global_position = _trechos[_t][0]
		_corpo.velocity = Vector3.ZERO
	_passos += 1
	var para: Vector3 = _trechos[_t][1] - _corpo.global_position
	var dir := Vector2(para.x, para.z)
	dir = dir.normalized() * minf(4.0, dir.length() * 8.0)
	_corpo.velocity = Vector3(dir.x, _corpo.velocity.y - 24.0 * delta, dir.y)
	_corpo.move_and_slide()
	return false
