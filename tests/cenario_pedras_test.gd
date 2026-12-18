extends SceneTree
## O cenário procedural da praça (CenarioProc + CenarioPraca: pedras, vegetação, cemitério, objetos
## e o bairro além do muro norte): posições fixas, sem construção nem lama por baixo, sem colisão
## perto do início, dos famintos, da comida e dos braseiros, corredor livre até o portão, tudo
## dentro dos limites do chão, bases no chão (nem flutuando nem muito enterradas), malha e material
## compartilhados e o terreno assado continuando valendo (nada foi registrado em _ocupados).
##
## godot --headless --path . --script res://tests/cenario_pedras_test.gd

const INICIO := Vector2(0, 28)
const PORTAO := Vector2(0, -40)
const FAMINTOS := [Vector2(-10, -6), Vector2(9, -6), Vector2(-14, 8), Vector2(13, 6), Vector2(-4, -22), Vector2(4, -16)]
const COMIDA := [Vector2(-12, 14), Vector2(11, -4), Vector2(-6, -20), Vector2(18, 24)]
const BRASEIROS := [Vector2(-16, 0), Vector2(16, 0), Vector2(0, -14), Vector2(-2, 30)]
const DISTANCIA_COLISOR := 2.5       # do ponto ao limite da pedra com colisor
const CORREDOR := 2.0                # meia largura do corredor livre dentro da praça (4 m)
const CORREDOR_FORA := 4.0           # fora do muro: por onde Aldric sai no fim
const FIM_CHAO := 49.0               # a malha do Terreno vai até 50 m: nada pode passar daqui

var _frames := 0
var _main: Node
var _falhas := 0


func _initialize() -> void:
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)


func _checar(nome: String, condicao: bool, detalhe := "") -> void:
	print(("OK    " if condicao else "FALHA ") + nome + ("  " + detalhe if detalhe != "" else ""))
	if not condicao:
		_falhas += 1


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 3:
		_rodar()
		print("RESULTADO: ", "APROVADO" if _falhas == 0 else "REPROVADO (%d falhas)" % _falhas)
		quit(0 if _falhas == 0 else 1)
	return false


func _rodar() -> void:
	var t: Terreno = _main.praca["terreno"]
	var raiz := _main.find_child("Cenario", true, false)
	_checar("o terreno veio do arquivo assado (as pedras não invalidaram a assinatura)", t.origem_dados == "arquivo", t.origem_dados)
	_checar("existe o nó Cenario", raiz != null)
	var col := CenarioProc.colocacoes()
	_checar("mais de 80 colocações", col.size() > 80, "%d" % col.size())
	_checar("uma instância por colocação", raiz.get_child_count() == col.size(), "%d de %d" % [raiz.get_child_count(), col.size()])

	var assets := {}
	for c in col:
		var chave: String = c.get("cat", CenarioProc.CATEGORIA) + "/" + c.a
		if not assets.has(chave):
			assets[chave] = BibliotecaProc.carregar(c.get("cat", CenarioProc.CATEGORIA), c.a)
	var ausentes := []
	for a in assets:
		if assets[a] == null:
			ausentes.append(a)
	_checar("todos os assets usados existem em assets/proc/", ausentes.is_empty(), str(ausentes))

	var fora := []
	var em_construcao := []
	var em_lama := []
	var colisor_perto := []
	var no_corredor := []
	var flutua := []
	var enterrada := []
	var sobrepostas := []
	var corpos := 0
	var raios := []
	for i in col.size():
		var c: Dictionary = col[i]
		var asset: AssetProc = assets[c.get("cat", CenarioProc.CATEGORIA) + "/" + c.a]
		var fora_do_muro: bool = c.z < -41.0
		var r := CenarioProc.pegada(asset, c)
		raios.append(r)
		var tem_colisor := asset.colisor != null
		var p := Vector2(c.x, c.z)
		# Dentro da praça: nada encostando no muro. Fora dele: dentro do chão que existe.
		var limite := FIM_CHAO if fora_do_muro else 38.0
		if absf(c.x) + r > limite or absf(c.z) + r > limite:
			fora.append(i)
		if LevelBuilder.ocupado(c.x, c.z, r):
			em_construcao.append(i)
		if t.em_lama(c.x, c.z):
			em_lama.append(i)
		elif tem_colisor:
			for k in 8:     # rochas: nem a borda da base dentro da poça
				var q := p + Vector2.from_angle(k * TAU / 8.0) * r * 0.6
				if t.em_lama(q.x, q.y):
					em_lama.append(i)
					break
		if tem_colisor:
			corpos += 1
			for ponto in [INICIO] + FAMINTOS + COMIDA + BRASEIROS:
				if p.distance_to(ponto) - r < DISTANCIA_COLISOR:
					colisor_perto.append("%d(%s)" % [i, ponto])
			# corredor livre do início ao portão e, fora do muro, dali para a saída
			if c.z + r > PORTAO.y and c.z - r < INICIO.y and absf(c.x) - r < CORREDOR:
				no_corredor.append(i)
			if fora_do_muro and absf(c.x) - r < CORREDOR_FORA:
				no_corredor.append(i)
		# base no chão: o y mínimo da malha no mundo (o giro em Y não muda o y)
		var caixa := asset.malha.get_aabb()
		var base: float = CenarioProc.y_base(asset, c)
		var y_min: float = base + caixa.position.y * float(c.escala)
		var chao := Terreno.altura_em(c.x, c.z)
		# Quanto do asset fica ACIMA da sua origem: é essa parte que o chão pode engolir. O que a peça
		# já traz enterrado por desenho (lápide, túmulo) não conta.
		var altura: float = caixa.end.y * float(c.escala)
		if y_min > chao + 0.02:
			flutua.append("%d(+%.2f)" % [i, y_min - chao])
		var sobe := chao - base   # o quanto o chão sobe acima da origem da peça (engole o lado alto)
		for q in CenarioProc.pontos_base(asset, c):
			sobe = maxf(sobe, Terreno.altura_em(q.x, q.y) - base)
		# Peça fina (tábua, roda) num declive sempre enterra uma ponta: vale o maior entre 35 % e 30 cm.
		if sobe > maxf(0.35 * altura, 0.30):
			enterrada.append("%d(%.0f%%)" % [i, sobe / altura * 100.0])
	# pedra dentro de outra: pares de pedras com colisor muito juntas, ou pedra no meio de rocha
	for i in col.size():
		for j in range(i + 1, col.size()):
			var a: Dictionary = col[i]
			var b: Dictionary = col[j]
			var d := Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z))
			var ca: bool = assets[a.get("cat", CenarioProc.CATEGORIA) + "/" + a.a].colisor != null
			var cb: bool = assets[b.get("cat", CenarioProc.CATEGORIA) + "/" + b.a].colisor != null
			if (ca and cb and d < 0.9 * (raios[i] + raios[j])) or (ca != cb and d < 0.6 * (raios[i] if ca else raios[j])):
				sobrepostas.append("%d-%d" % [i, j])
	_checar("tudo dentro dos limites (muros por dentro, chão por fora)", fora.is_empty(), str(fora))
	_checar("nada dentro de construção (LevelBuilder.ocupado com margem = raio)", em_construcao.is_empty(), str(em_construcao))
	_checar("nada dentro de poça de lama", em_lama.is_empty(), str(em_lama))
	_checar("nada com colisor a menos de 2,5 m do início, famintos, comida e braseiros", colisor_perto.is_empty(), str(colisor_perto))
	_checar("corredores (praça e saída) livres de colisores", no_corredor.is_empty(), str(no_corredor))
	_checar("bases no chão: nenhuma flutua (y mínimo <= chão + 2 cm)", flutua.is_empty(), str(flutua))
	_checar("nenhuma enterrada além de 35 % da altura (ou 30 cm)", enterrada.is_empty(), str(enterrada))
	_checar("nenhuma peça dentro de outra", sobrepostas.is_empty(), str(sobrepostas))

	# Colisão: um corpo "Pedra*" por asset com colisor, com o convexo dentro
	var corpos_cena := raiz.find_children("Pedra*", "StaticBody3D", false, false)
	_checar("um StaticBody3D 'Pedra...' para cada colocação com colisor", corpos_cena.size() == corpos, "%d de %d" % [corpos_cena.size(), corpos])
	var formas_ok := true
	for corpo in corpos_cena:
		var cs := corpo.find_children("*", "CollisionShape3D", false, false)
		formas_ok = formas_ok and cs.size() == 1 and (cs[0] as CollisionShape3D).shape is ConvexPolygonShape3D and corpo.scale == Vector3.ONE
	_checar("cada corpo tem um convexo e não é escalado (só a malha)", formas_ok)

	# Compartilhamento: mesma malha por asset, um material para todas
	var materiais := {}
	var malhas_ok := true
	var visuais := raiz.find_children("*", "MeshInstance3D", true, false)
	for v in visuais:
		var mi := v as MeshInstance3D
		malhas_ok = malhas_ok and mi.mesh != null
		for k in mi.mesh.get_surface_count():
			materiais[mi.get_surface_override_material(k)] = true
	_checar("poucos materiais, todos compartilhados (%d)" % materiais.size(), materiais.size() <= 6 and not materiais.has(null))
	var meshes := {}
	for v in visuais:
		meshes[(v as MeshInstance3D).mesh] = true
	_checar("malhas compartilhadas entre colocações do mesmo asset (%d malhas para %d instâncias)" % [meshes.size(), visuais.size()],
		meshes.size() == assets.size() and malhas_ok)
	var tris := 0
	for v in visuais:
		tris += BibliotecaProc.triangulos((v as MeshInstance3D).mesh)
	print("      %d MeshInstance3D (uma chamada de desenho cada, mais a sombra do sol), %d triângulos no total, %d com colisor" % [visuais.size(), tris, corpos])
