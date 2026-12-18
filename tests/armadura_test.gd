extends SceneTree
## Sistema de armadura: o GLB traz todas as placas com pele ligada aos ossos do herói (nomes e pose
## de ligação iguais às do esqueleto do herói, então a placa senta onde foi ajustada), as texturas
## chegam íntegras, vestir pendura as malhas no esqueleto do jogador, não veste duas vezes, a defesa
## soma e reduz o dano, e a peça do chão some quando o jogador encosta.
##   godot --headless --path . --script res://tests/armadura_test.gd

var _falhas := 0


func _checar(nome: String, ok: bool, detalhe := "") -> void:
	print(("OK    " if ok else "FALHA ") + nome + ("  " + detalhe if detalhe != "" else ""))
	if not ok:
		_falhas += 1


func _initialize() -> void:
	_rodar()


func _rodar() -> void:
	# --- texturas ---
	var regioes := (Armadura.TEXTURA_REGIOES as Texture2D).get_image()
	var detalhe := (Armadura.TEXTURA_DETALHE as Texture2D).get_image()
	_checar("texturas 256x256", regioes.get_size() == Vector2i(256, 256) and detalhe.get_size() == Vector2i(256, 256))
	_checar("regiões sem mipmap nem compressão", not regioes.has_mipmaps() and not regioes.is_compressed())
	var achadas := {}
	var fora := 0
	for y in 256:
		for x in 256:
			var r8 := regioes.get_pixel(x, y).r8
			if r8 % 16 != 0:
				fora += 1
			achadas[r8 / 16] = true
	var lista := achadas.keys()
	lista.sort()
	_checar("regiões exatas (placa, rebite, couro, forro)", fora == 0 and lista == [0, 1, 2, 3], str(lista))

	# --- GLB: toda placa existe, tem pele e liga nos ossos certos do herói ---
	var heroi: Node3D = load("res://assets/characters/hero.glb").instantiate()
	root.add_child(heroi)
	var esq := heroi.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	var faltando := []
	var binds_ruins := []
	for item in Armadura.ORDEM:
		for nome in Armadura.ITENS[item]["malhas"]:
			var mi := Armadura._placa(nome)
			if mi == null or mi.skin == null or mi.mesh == null:
				faltando.append(nome)
				continue
			var skin := mi.skin
			for b in skin.get_bind_count():
				var osso := esq.find_bone(skin.get_bind_name(b))
				if osso < 0:
					binds_ruins.append("%s:%s" % [nome, skin.get_bind_name(b)])
					continue
				# pose de ligação = inverso do repouso do osso no esqueleto do herói
				var esperado := esq.get_bone_global_rest(osso).affine_inverse()
				var bp := skin.get_bind_pose(b)
				if (bp.origin - esperado.origin).length() > 0.002 or not bp.basis.is_equal_approx(esperado.basis):
					binds_ruins.append("%s:%s pose" % [nome, skin.get_bind_name(b)])
	_checar("todas as placas do GLB existem com pele", faltando.is_empty(), str(faltando))
	_checar("peles ligam nos ossos do herói pelo nome, na pose de repouso dele", binds_ruins.is_empty(), str(binds_ruins.slice(0, 6)))
	heroi.free()

	# --- jogador vestindo ---
	# (scripts carregados em tempo de execução: player.gd usa o autoload Jogo, que não existe na
	# hora de compilar um script --script)
	var jogador = load("res://scripts/player.gd").new()
	var PecaScript = load("res://scripts/peca_armadura.gd")
	root.add_child(jogador)
	await process_frame
	var esq_j := (jogador.modelo as Node).find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	jogador.aparencia["corte"] = "afro"      # o mais volumoso
	Aparencia.aplicar(jogador.modelo, jogador.aparencia)
	var antes := esq_j.get_child_count()
	var todas := 0
	for item in Armadura.ORDEM:
		_checar("veste " + item, jogador.vestir(item))
		todas += (Armadura.ITENS[item]["malhas"] as Array).size()
	var penduradas := 0
	var pele_ok := true
	for n in esq_j.get_children():
		if n is MeshInstance3D and String(n.name).begins_with("Armadura_"):
			penduradas += 1
			var mi := n as MeshInstance3D
			if mi.skin == null or mi.get_node_or_null(mi.skeleton) != esq_j:
				pele_ok = false
	_checar("placas penduradas no esqueleto do jogador", penduradas == todas and esq_j.get_child_count() == antes + todas, "%d de %d" % [penduradas, todas])
	_checar("cada placa usa o esqueleto do jogador", pele_ok)
	var cabelo := esq_j.get_node(Cabelo.NOME_NO) as Node3D
	_checar("o elmo esconde o cabelo", not cabelo.visible)
	_checar("não veste a mesma peça duas vezes", not jogador.vestir("elmo"))
	_checar("defesa da armadura completa = soma (até o teto)", is_equal_approx(jogador.defesa_armadura(),
		minf(0.08 + 0.18 + 0.07 + 0.05 + 0.06 + 0.06, Armadura.DEFESA_MAX)), str(jogador.defesa_armadura()))
	var vida: float = jogador.vida
	jogador.receber_dano(20.0, jogador.global_position + Vector3(0, 0, -3))
	var tirou: float = vida - jogador.vida
	_checar("armadura reduz o dano", absf(tirou - 20.0 * (1.0 - jogador.defesa_armadura())) < 0.01, "tirou %.2f de 20" % tirou)
	jogador.tirar("elmo")
	await process_frame
	_checar("tirar remove as placas do item", esq_j.find_child("Armadura_Elmo", false, false) == null and not jogador.armadura.has("elmo"))

	_checar("sem o elmo o cabelo volta", cabelo.visible)

	# --- peça no chão ---
	var peca = PecaScript.criar("elmo")
	peca.position = Vector3(40, 0, 40)      # longe: senão o jogador encosta nela sozinho
	root.add_child(peca)
	await process_frame
	var malhas: Array = (peca as Node).find_children("*", "MeshInstance3D", true, false)
	_checar("peça no chão mostra as placas", malhas.size() == 1)
	_checar("peça no chão tem o nome em cima", (peca as Node).find_children("*", "Label3D", true, false).size() == 1)
	peca._ao_encostar(jogador)
	await process_frame
	_checar("encostar veste e a peça some", jogador.armadura.has("elmo") and not is_instance_valid(peca))
	var outra = PecaScript.criar("elmo")
	outra.position = Vector3(40, 0, 40)
	root.add_child(outra)
	await process_frame
	outra._ao_encostar(jogador)
	await process_frame
	_checar("peça repetida fica no chão", is_instance_valid(outra))

	print("RESULTADO: ", "APROVADO" if _falhas == 0 else "REPROVADO (%d falhas)" % _falhas)
	quit(0 if _falhas == 0 else 1)
