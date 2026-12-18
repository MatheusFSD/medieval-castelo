extends SceneTree
## Camponês recolorível: as duas texturas chegam íntegras (regiões com índice exato, sem compressão
## nem mipmap), o sorteio só usa cores das paletas, o herdeiro puxa a família e o material vai só
## para o corpo (espada e escudo ficam como estão). O corpo é o do esqueleto Mixamo, e o corte de
## cabelo vai pendurado na cabeça com a cor da família.
##   godot --headless --path . --script res://tests/aparencia_test.gd

var _falhas := 0


func _checar(nome: String, ok: bool, detalhe := "") -> void:
	print(("OK    " if ok else "FALHA ") + nome + ("  " + detalhe if detalhe != "" else ""))
	if not ok:
		_falhas += 1


func _initialize() -> void:
	# --- texturas ---
	var regioes := (Aparencia.TEXTURA_REGIOES as Texture2D).get_image()
	var detalhe := (Aparencia.TEXTURA_DETALHE as Texture2D).get_image()
	_checar("textura de regiões 256x256", regioes.get_size() == Vector2i(256, 256), str(regioes.get_size()))
	_checar("textura de detalhe 256x256", detalhe.get_size() == Vector2i(256, 256), str(detalhe.get_size()))
	_checar("regiões sem mipmap", not regioes.has_mipmaps())
	_checar("regiões sem compressão", not regioes.is_compressed())
	var contagem := {}
	var fora_da_grade := 0
	for y in regioes.get_height():
		for x in regioes.get_width():
			var r8 := regioes.get_pixel(x, y).r8
			if r8 % 16 != 0:
				fora_da_grade += 1
			contagem[r8 / 16] = contagem.get(r8 / 16, 0) + 1
	_checar("todo pixel de região é um índice exato (múltiplo de 16)", fora_da_grade == 0, "%d fora" % fora_da_grade)
	var indices := contagem.keys()
	indices.sort()
	_checar("as %d regiões aparecem no mapa" % Aparencia.REGIOES.size(), indices == range(Aparencia.REGIOES.size()), str(indices))
	var soma := 0.0
	for y in range(0, 256, 4):
		for x in range(0, 256, 4):
			soma += detalhe.get_pixel(x, y).r
	var media := soma / (64.0 * 64.0)
	_checar("detalhe gira em torno do neutro (0,5)", absf(media - 0.45) < 0.1, "média %.3f" % media)

	# --- sorteio e herança ---
	var rng := RandomNumberGenerator.new()
	rng.seed = 1234
	var paletas := {"pele": Aparencia.PELES, "camisa": Aparencia.CAMISAS, "calca": Aparencia.CALCAS,
		"cinto": Aparencia.CINTOS, "sapato": Aparencia.SAPATOS}
	var fora := 0
	var camisas := {}
	var estilos := {}
	var barba_errada := 0
	var cortes := {}
	for i in 400:
		var ap := Aparencia.sortear(rng)
		for k in paletas:
			if not (paletas[k] as Array).has(ap[k]):
				fora += 1
		if not (Aparencia.CABELOS.has(ap["cabelo"]) or ap["cabelo"] == Aparencia.CABELO_GRISALHO):
			fora += 1
		if not (ap["faixas"] == ap["calca"] or Aparencia.FAIXAS.has(ap["faixas"])):
			fora += 1
		camisas[ap["camisa"]] = true
		cortes[ap["corte"]] = true
		var estilo: String = ap["estilo_barba"]
		estilos[estilo] = estilos.get(estilo, 0) + 1
		# cada parte da barba tem a cor do cabelo se o estilo a usa, e a da pele se não usa
		for parte in ["barba", "queixo", "bigode"]:
			var usa := (Aparencia.PARTES_DO_ESTILO[estilo] as Array).has(parte)
			if ap[parte] != (ap["cabelo"] if usa else ap["pele"]):
				barba_errada += 1
	_checar("sorteio só usa cores das paletas", fora == 0, "%d fora" % fora)
	_checar("as camisas variam (todas as cores aparecem)", camisas.size() == Aparencia.CAMISAS.size(), "%d de %d" % [camisas.size(), Aparencia.CAMISAS.size()])
	_checar("cada estilo de barba pinta só as suas partes", barba_errada == 0, "%d erradas" % barba_errada)
	_checar("todos os cortes de cabelo saem no sorteio", cortes.size() == Cabelo.CORTES.size(), "%d de %d" % [cortes.size(), Cabelo.CORTES.size()])
	var total_pesos := 0.0
	for e in Aparencia.ESTILOS_BARBA:
		total_pesos += Aparencia.ESTILOS_BARBA[e]
	var desvio := 0.0
	for e in Aparencia.ESTILOS_BARBA:
		desvio = maxf(desvio, absf(estilos.get(e, 0) / 400.0 - Aparencia.ESTILOS_BARBA[e] / total_pesos))
	_checar("os 4 estilos de barba saem na proporção dos pesos", estilos.size() == 4 and desvio < 0.08, str(estilos))

	var longe := 0
	var pai := Aparencia.sortear(rng)
	for i in 200:
		var filho := Aparencia.herdar(pai, rng)
		var dp := absi(Aparencia.PELES.find(filho["pele"]) - Aparencia.PELES.find(pai["pele"]))
		if dp > 1:
			longe += 1
		if pai["cabelo"] != Aparencia.CABELO_GRISALHO:
			var dc := absi(Aparencia.CABELOS.find(filho["cabelo"]) - Aparencia.CABELOS.find(pai["cabelo"]))
			if dc > 1:
				longe += 1
		pai = filho
	_checar("herdeiro puxa a família (pele e cabelo no máximo um tom ao lado)", longe == 0, "%d saltos" % longe)

	# --- corpo e clipes ---
	var modelo: Node3D = CorpoHeroi.criar()
	root.add_child(modelo)
	var esq := CorpoHeroi.esqueleto(modelo)
	var anim := CorpoHeroi.animador(modelo)
	var sem_osso := []
	for clipe in anim.get_animation_list():
		var a := anim.get_animation(clipe)
		for t in a.get_track_count():
			var caminho := a.track_get_path(t)
			if modelo.get_node_or_null(NodePath(caminho.get_concatenated_names())) != esq \
					or esq.find_bone(caminho.get_concatenated_subnames()) < 0:
				sem_osso.append("%s %s" % [clipe, caminho])
	_checar("toda trilha dos clipes acha o osso no corpo", sem_osso.is_empty(), str(sem_osso.slice(0, 4)))
	_checar("o jogo tem os clipes de combate do herói", anim.has_animation("espada/Golpe_A") and anim.has_animation("espada/Guarda") and anim.has_animation("combate/Roll"))

	# --- cabelo ---
	var sem_malha := []
	for corte in Cabelo.CORTES:
		if Cabelo.malha(corte) == null:
			sem_malha.append(corte)
	_checar("só careca e raspado não têm malha", sem_malha == ["careca", "raspado"], str(sem_malha))
	var penteado := Aparencia.sortear(rng)
	penteado["corte"] = "coque"
	Aparencia.aplicar(modelo, penteado)
	Aparencia.aplicar(modelo, penteado)
	var penteados := esq.get_children().filter(func(n): return n is BoneAttachment3D)
	_checar("um corte só, mesmo aplicando duas vezes, preso na cabeça", penteados.size() == 1 and penteados[0].bone_name == CorpoHeroi.CABECA, str(penteados.size()))
	var fios := (penteados[0] as Node).get_child(0) as MeshInstance3D
	_checar("cabelo com a cor da família", (fios.material_override as ShaderMaterial).get_shader_parameter("cor_cabelo") == penteado["cabelo"])
	penteado["corte"] = "careca"
	Aparencia.aplicar(modelo, penteado)
	_checar("careca não tem malha de cabelo", esq.get_node_or_null(Cabelo.NOME_NO) == null)

	# --- material no modelo ---
	var espada: Node3D = load("res://assets/weapons/espada.glb").instantiate()
	modelo.add_child(espada)
	var ap := Aparencia.sortear(rng)
	ap["corte"] = "careca"          # só o corpo, para contar malhas
	var mat := Aparencia.aplicar(modelo, ap)
	var corpo := 0
	var outros_intocados := true
	for no in modelo.find_children("*", "MeshInstance3D", true, false):
		var mi := no as MeshInstance3D
		if mi.skin != null:
			corpo += 1
			_checar("corpo recebeu o material do camponês", mi.get_surface_override_material(0) == mat)
		elif mi.get_surface_override_material(0) != null:
			outros_intocados = false
	_checar("há uma malha de corpo", corpo == 1, str(corpo))
	_checar("espada não foi pintada", outros_intocados)
	_checar("cor da camisa chegou ao shader", mat.get_shader_parameter("cor_camisa") == ap["camisa"])
	_checar("shader recebeu as duas texturas", mat.get_shader_parameter("textura_regioes") != null and mat.get_shader_parameter("textura_detalhe") != null)
	var arrays := ((modelo.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D).mesh as Mesh).surface_get_arrays(0)
	var uv: PackedVector2Array = arrays[Mesh.ARRAY_TEX_UV]
	var dentro := true
	for p in uv:
		if p.x < 0.0 or p.x > 1.0 or p.y < 0.0 or p.y > 1.0:
			dentro = false
	_checar("UV novo dentro da textura (0..1)", dentro)
	modelo.free()

	print("RESULTADO: ", "APROVADO" if _falhas == 0 else "REPROVADO (%d falhas)" % _falhas)
	quit(0 if _falhas == 0 else 1)
