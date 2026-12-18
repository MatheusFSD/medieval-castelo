extends SceneTree
## Otimizações por frame: malhas do cenário agrupadas, corpos dos famintos divididos só no gore,
## famintos distantes dormindo, sangue em MultiMesh e grama/chão em blocos com nível de detalhe.
##
## godot --headless --path . --script res://tests/otimizacao_test.gd
##
## Em --headless o renderizador é um dummy: contar chamadas de desenho ou ler dados de volta de um
## MultiMesh não funciona aqui. Este teste confere a ESTRUTURA (quantas malhas, quem dorme, que dados
## o jogo guarda); os números de chamadas de desenho saem de tests/capture_terreno.gd (janela real)
## e de tools/medir_web.js.

var _frames := 0
var _main: Node
var _falhas := 0
var _gore: Gore
var _t_sangue := 0
var _fez_sono := false


func _initialize() -> void:
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)


func _checar(nome: String, condicao: bool, detalhe := "") -> void:
	print(("OK    " if condicao else "FALHA ") + nome + ("  " + detalhe if detalhe != "" else ""))
	if not condicao:
		_falhas += 1


func _famintos() -> Array:
	return get_nodes_in_group("famintos")


func _todos_no_chao() -> bool:
	for e in _famintos():
		if not e.is_on_floor():
			return false
	return true


func _distancia_plana(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 3:
		_estrutura_do_cenario()
		_corpos_dos_famintos()
		_grama_e_chao()
		_preparar_sangue()
		_t_sangue = Time.get_ticks_msec()
	# O sono só vale para quem já assentou no chão (pode_dormir exige is_on_floor), então espera a
	# primeira física: sem isso o teste dependeria de quantos ticks rodaram até o frame 3.
	if _frames > 3 and not _fez_sono and _todos_no_chao():
		_fez_sono = true
		_sono_dos_famintos()
	# A física das gotas anda em tempo de jogo, não em frames: espera 4,5 s (jato de 1,5 s + vida de 2 s)
	if _t_sangue > 0 and Time.get_ticks_msec() - _t_sangue > 4500:
		_sangue_depois_de_cair()
		print("RESULTADO: ", "APROVADO" if _falhas == 0 else "REPROVADO (%d falhas)" % _falhas)
		quit(0 if _falhas == 0 else 1)
	return false


# --- Item 3: cenário agrupado --------------------------------------------------------------------

func _estrutura_do_cenario() -> void:
	var raiz: Node = _main.praca["raiz"]
	var sem_chao := 0
	var pedras := raiz.find_child("Cenario", false, false)     # cenário procedural (CenarioProc): tem orçamento próprio, abaixo
	for m in raiz.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if mi.is_visible_in_tree() and mi.mesh != null and not mi.name.begins_with("Bloco_") and not (pedras != null and pedras.is_ancestor_of(mi)):
			sem_chao += 1
	# Eram 87 malhas fora o chão (36 ameias, 30 peças de casa, 5 muros...).
	_checar("o cenário (fora o chão e as pedras) tem poucas malhas", sem_chao <= 40, "%d malhas (eram 87)" % sem_chao)
	# O cenário procedural (pedras, vegetação, objetos, casas e muralhas) é instância de poucas malhas,
	# compartilhadas entre as colocações do mesmo asset, com um punhado de materiais compartilhados.
	# cenario_pedras_test.gd confere o compartilhamento peça a peça; aqui fica só o teto de instâncias.
	var visuais_cen: Array = pedras.find_children("*", "MeshInstance3D", true, false) if pedras != null else []
	var malhas_cen := {}
	for v in visuais_cen:
		malhas_cen[(v as MeshInstance3D).mesh] = true
	_checar("o cenário procedural é instância de poucas malhas (<= 140 instâncias, <= 80 malhas)",
		visuais_cen.size() > 0 and visuais_cen.size() <= 140 and malhas_cen.size() <= 80,
		"%d instâncias de %d malhas" % [visuais_cen.size(), malhas_cen.size()])

	# Os nomes repetidos viram "@Casa@2": não dá para achar peças por nome. Agrupa pelo meta "visual".
	var por_visual := {}   # malha fundida -> corpos que apontam para ela
	for c in raiz.find_children("*", "StaticBody3D", true, false):
		if c.has_meta("visual"):
			var v: MeshInstance3D = c.get_meta("visual")
			if not por_visual.has(v):
				por_visual[v] = []
			por_visual[v].append(c)
	var casas: Array = []
	var fileiras: Array = []   # trechos de ameias (3 blocos cada)
	for v in por_visual:
		if (v as MeshInstance3D).mesh.get_surface_count() == 3:
			casas.append(v)
		elif (por_visual[v][0] as Node3D).position.y > 5.0:   # no topo do muro (os nomes repetidos viram @StaticBody3D@N)
			fileiras.append(v)
	_checar("há 6 casas, cada uma UMA malha com 3 superfícies (granito, madeira, telha)", casas.size() == 6, "%d" % casas.size())
	var cinco := true
	for v in casas:
		cinco = cinco and por_visual[v].size() == 5   # paredes, porta, janela e 2 águas do telhado
	_checar("cada casa mantém as 5 colisões (paredes, porta, janela, 2 telhados)", cinco)
	_checar("as 36 ameias formam 12 trechos de 3 blocos, cada um UMA malha", fileiras.size() == 12, "%d trechos" % fileiras.size())
	var corpos_ameia := 0
	var trechos_de_tres := true
	for v in fileiras:
		corpos_ameia += por_visual[v].size()
		trechos_de_tres = trechos_de_tres and por_visual[v].size() == 3
	_checar("cada trecho tem 3 ameias (esmaecer um trecho não esmaece a muralha toda)", trechos_de_tres)
	_checar("as 36 ameias continuam com colisão própria", corpos_ameia == 36)
	var todos_dentro := true
	for v in por_visual:
		todos_dentro = todos_dentro and (v as MeshInstance3D).is_inside_tree() and (v as MeshInstance3D).is_visible_in_tree()
	_checar("todas as malhas fundidas estão na cena e visíveis", todos_dentro)

	# Esmaecimento de uma casa fundida: uma cópia com alfa por superfície, e some ao voltar a 0
	var j = _main.jogador
	var visual: MeshInstance3D = casas[0]
	j._aplicar_fade(visual, 0.5)
	var todas_com_alfa := true
	for s in visual.mesh.get_surface_count():
		var m := visual.get_surface_override_material(s) as StandardMaterial3D
		todas_com_alfa = todas_com_alfa and m != null and m.transparency == BaseMaterial3D.TRANSPARENCY_ALPHA and absf(m.albedo_color.a - 0.5) < 0.001
	_checar("esmaecer a casa deixa TODAS as superfícies translúcidas", todas_com_alfa)
	j._aplicar_fade(visual, 0.0)
	var voltou := true
	for s in visual.mesh.get_surface_count():
		voltou = voltou and visual.get_surface_override_material(s) == null
	_checar("e ao terminar o esmaecimento as superfícies voltam ao material original", voltou)


# --- Item 3: corpos dos famintos -----------------------------------------------------------------

func _visiveis_com_pele(raiz: Node) -> int:
	var n := 0
	for m in raiz.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if mi.skin != null and mi.visible:
			n += 1
	return n


func _corpos_dos_famintos() -> void:
	var todos_inteiros := true
	var todos_sem_partes := true
	for e in _famintos():
		var f = e
		todos_inteiros = todos_inteiros and _visiveis_com_pele(f.modelo) == 1
		todos_sem_partes = todos_sem_partes and f.corpo != null and not f.corpo.active and f.corpo.parts.is_empty()
	_checar("vivos: cada faminto é UMA malha com pele (era 7)", todos_inteiros)
	_checar("a divisão por região só acontece quando um membro é arrancado", todos_sem_partes)

	var alvo = _famintos()[0]
	alvo._morrer("head", Vector3.FORWARD)
	_checar("arrancar a cabeça divide o corpo em regiões", alvo.corpo.active and alvo.corpo.parts.size() >= 5, "%d regiões" % alvo.corpo.parts.size())
	_checar("a cabeça sai (e o corpo continua sendo desenhado em partes)", alvo.corpo.removed.has("head") and _visiveis_com_pele(alvo.modelo) >= 4)
	var sem_gore = _famintos()[0]
	sem_gore._morrer("", Vector3.FORWARD)
	_checar("morrer sem gore não divide o corpo", not sem_gore.corpo.active and _visiveis_com_pele(sem_gore.modelo) == 1)


# --- Item 6: sono dos famintos distantes ---------------------------------------------------------

func _fora(f) -> float:
	return _main._atividade.fora_da_tela(_main.jogador.camera, f.global_position + Vector3(0, 0.9, 0))


## Leva a câmera para o faminto ficar `metros` além da borda de cima da tela.
func _deixar_fora(f, metros: float) -> void:
	var cam: Camera3D = _main.jogador.camera
	var meia: float = _main.jogador.CAMERA_TAMANHO * 0.5
	cam.global_position = f.global_position + Vector3(0, 0.9, 0) + cam.global_basis.z * 40.0 - cam.global_basis.y * (meia + metros)


func _sono_dos_famintos() -> void:
	var j = _main.jogador
	var atv = _main._atividade
	var vivos: Array = _famintos()
	_checar("há famintos vivos para testar", vivos.size() >= 4, "%d" % vivos.size())

	# Jogador no início (0, 28): quem está fora da tela dorme, os outros ficam acordados
	atv.atualizar()
	var errados := 0
	var dormem := 0
	for e in vivos:
		var f = e
		var longe: bool = _fora(f) > atv.MARGEM_DORME
		if f.dormindo != longe:
			errados += 1
		if f.dormindo:
			dormem += 1
	_checar("quem está fora da tela dorme, quem está nela fica acordado", errados == 0 and dormem >= 1,
		"%d dormindo de %d" % [dormem, vivos.size()])
	_checar("o contador de dormindo bate", atv.dormindo_agora == dormem)

	var dorminhoco = null
	for e in vivos:
		if e.dormindo:
			dorminhoco = e
			break
	if dorminhoco == null:
		_checar("existe um faminto dormindo", false)
		return
	_checar("dormir desliga física, IA e animação", not dorminhoco.can_process() and not dorminhoco.anim.can_process())
	_checar("dormir desliga o desenho", not dorminhoco.visible)

	# Histerese: entre as duas margens quem dorme continua dormindo
	_deixar_fora(dorminhoco, (atv.MARGEM_DORME + atv.MARGEM_ACORDA) * 0.5)
	atv.atualizar()
	_checar("entre as margens quem dorme continua dormindo", dorminhoco.dormindo, "%.1f m fora" % _fora(dorminhoco))
	# Vai entrar na tela: acorda antes de aparecer
	_deixar_fora(dorminhoco, atv.MARGEM_ACORDA - 1.0)
	atv.atualizar()
	_checar("a 2 m da borda da tela acorda", not dorminhoco.dormindo)
	_checar("acordar religa física, animação e desenho", dorminhoco.can_process() and dorminhoco.anim.can_process() and dorminhoco.visible)

	# Quem está no ar (caindo) não dorme, por longe que esteja: ficaria congelado no ar
	var no_ar = vivos[0]
	var y_antes: float = no_ar.global_position.y
	no_ar.velocity.y = 8.0
	no_ar.global_position.y += 3.0
	no_ar.move_and_slide()
	_checar("o teste preparou um faminto no ar", not no_ar.is_on_floor())
	no_ar.acordar()
	_deixar_fora(no_ar, 60.0)
	atv.atualizar()
	_checar("faminto caindo não dorme, mesmo a 60 m", not no_ar.dormindo)
	no_ar.global_position.y = y_antes
	no_ar.velocity = Vector3.ZERO

	# Quem persegue continua um pouco fora da tela; muito longe dela, esquece e dorme
	var alerta = vivos[0]
	if alerta.morto:
		alerta = vivos[1]
	alerta.acordar()
	alerta.move_and_slide()
	alerta._alerta = true
	alerta.estado = "perseguir"
	_deixar_fora(alerta, (atv.MARGEM_DORME + atv.MARGEM_DESISTE) * 0.5)
	atv.atualizar()
	_checar("quem persegue logo fora da tela não dorme, mas não anima", not alerta.dormindo and not alerta.anim.can_process())
	_deixar_fora(alerta, atv.MARGEM_DESISTE + 2.0)
	atv.atualizar()
	_checar("muito fora da tela, desiste e dorme", alerta.dormindo and not alerta._alerta)

	# Um golpe acorda quem dormia, e ele morre normalmente
	var outro = null
	for e in vivos:
		var f = e
		if f != alerta and not f.morto:
			outro = f
	_deixar_fora(outro, 60.0)
	atv.atualizar()
	var dormia: bool = outro.dormindo
	outro.receber_golpe(999.0, j.global_position, false, Vector3.FORWARD)
	_checar("um golpe acorda e mata quem dormia", dormia and not outro.dormindo and outro.morto and outro.ragdoll != null and outro.ragdoll.vivo)

	_main.jogador.global_position = _main.praca["inicio"]


# --- Item 5: grama e chão em blocos --------------------------------------------------------------

func _grama_e_chao() -> void:
	var t: Terreno = _main.praca["terreno"]
	var blocos := t._grama_celulas
	_checar("a grama tem blocos com nível de detalhe", blocos.size() >= 4, "%d blocos" % blocos.size())

	# Jogador no centro: o bloco sob ele mostra tudo; o mais distante mostra 1/4
	t.atualizar_lod(Vector3.ZERO)
	var sob_o_jogador := -1
	var mais_longe := -1
	var maior := -1.0
	for k in blocos.size():
		var c: Vector2 = blocos[k].centro
		if absf(c.x) <= Terreno.GRAMA_BLOCO * 0.5 and absf(c.y) <= Terreno.GRAMA_BLOCO * 0.5:
			sob_o_jogador = k
		if c.length() > maior:
			maior = c.length()
			mais_longe = k
	_checar("o bloco sob o jogador mostra todos os tufos", sob_o_jogador >= 0 and (blocos[sob_o_jogador].mm as MultiMesh).visible_instance_count == -1)
	var longe: Dictionary = blocos[mais_longe]
	var esperado := int(ceil(longe.total * Terreno.GRAMA_FRACAO_LONGE))
	_checar("o bloco mais distante mostra só 1/4", (longe.mm as MultiMesh).visible_instance_count == esperado,
		"%d de %d" % [(longe.mm as MultiMesh).visible_instance_count, longe.total])
	_checar("no total, desenha menos tufos que existem", t.tufos_visiveis() < t.tufos, "%d de %d" % [t.tufos_visiveis(), t.tufos])

	# Os tufos mostrados são uma amostra UNIFORME do bloco (a ordem foi embaralhada): o centro de massa
	# do prefixo fica perto do centro de massa do bloco inteiro, não colado num canto.
	var pior := 0.0
	for c in blocos:
		var visiveis: int = c.total if (c.mm as MultiMesh).visible_instance_count < 0 else (c.mm as MultiMesh).visible_instance_count
		if visiveis < 30 or visiveis == c.total:
			continue
		var buf := t._buffer_grama
		var inicio: int = _inicio_do_bloco(t, c)
		var todos := Vector2.ZERO
		var prefixo := Vector2.ZERO
		for i in c.total:
			var o: int = (inicio + i) * Terreno.FLOATS_TUFO
			var p := Vector2(buf[o + 3], buf[o + 11])
			todos += p
			if i < visiveis:
				prefixo += p
		pior = maxf(pior, (todos / c.total - prefixo / visiveis).length())
	_checar("os tufos mostrados são uma amostra uniforme do bloco", pior < 2.0, "desvio máx %.2f m (bloco de %.0f m)" % [pior, Terreno.GRAMA_BLOCO])

	# Jogador num canto: o bloco daquele canto passa de 1/4 para inteiro (o detalhe acompanha o jogador)
	var canto := 0
	var menor := INF
	for k in blocos.size():
		var d := (blocos[k].centro as Vector2).distance_to(Vector2(-36, -36))
		if d < menor:
			menor = d
			canto = k
	var no_centro: int = (blocos[canto].mm as MultiMesh).visible_instance_count
	t.atualizar_lod(Vector3(-36, 0, -36))
	var no_canto: int = (blocos[canto].mm as MultiMesh).visible_instance_count
	_checar("o detalhe acompanha o jogador", no_centro >= 0 and no_canto == -1, "bloco do canto: %d com o jogador no centro, %d (=todos) com ele no canto" % [no_centro, no_canto])
	t.atualizar_lod(Vector3.ZERO)


func _inicio_do_bloco(t: Terreno, c: Dictionary) -> int:
	var lado := t._grama_lado()
	var bi := int((c.centro.x + Terreno.LIMITE) / Terreno.GRAMA_BLOCO)
	var bj := int((c.centro.y + Terreno.LIMITE) / Terreno.GRAMA_BLOCO)
	return t._grama_cortes[bj * lado + bi]


# --- Item 3: sangue em MultiMesh -----------------------------------------------------------------

func _preparar_sangue() -> void:
	_gore = get_first_node_in_group("gore") as Gore
	var membros := _gore._pedacos.size()
	var filhos_antes := _gore.get_child_count()
	for i in Gore.MAX_GOTAS + 40:
		_gore.gota(Vector3(0, 2.0, 0), Vector3(randf_range(-1, 1), 1.0, randf_range(-1, 1)))
	_checar("centenas de gotas não criam nós (são instâncias de um MultiMesh)", _gore.get_child_count() == filhos_antes,
		"%d filhos antes e depois: %d" % [filhos_antes, _gore.get_child_count()])
	_checar("o excesso de gotas descarta as mais antigas", _gore._gotas.size() == Gore.MAX_GOTAS, "%d" % _gore._gotas.size())
	for i in Gore.MAX_MANCHAS + 40:
		_gore.mancha(Vector3(randf_range(-10, 10), 0, randf_range(-10, 10)), 0.2)
	_checar("milhares de manchas não criam nós", _gore.get_child_count() == filhos_antes)
	_checar("passou do limite: a mancha mais antiga é sobrescrita", _gore._manchas_n == Gore.MAX_MANCHAS and _gore._manchas_prox == 40,
		"n=%d prox=%d" % [_gore._manchas_n, _gore._manchas_prox])
	_checar("o MultiMesh das manchas mostra todas", _gore._manchas_mm.visible_instance_count == Gore.MAX_MANCHAS)
	var tipos_ok := true
	for no in _gore.get_children():
		if not (no is MultiMeshInstance3D) and not (no is MeshInstance3D and membros > 0):
			tipos_ok = false
	_checar("o Gore só tem 2 nós de desenho para sangue (gotas e manchas)", _gore.find_children("*", "MultiMeshInstance3D", false, false).size() == 2 and tipos_ok)


func _sangue_depois_de_cair() -> void:
	_checar("as gotas caem e viram manchas (acabam)", _gore._gotas.is_empty(), "%d no ar" % _gore._gotas.size())
	_checar("o MultiMesh das gotas esvazia", _gore._gotas_mm.visible_instance_count == 0)
