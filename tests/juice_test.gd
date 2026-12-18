extends SceneTree
## Game juice do golpe: o faminto atingido PARA no lugar (animação congelada), pisca em branco e só
## depois é empurrado um pouco para trás, com reação curta e sem queda; o golpe solta o sinal do
## número de dano, aproxima a câmera (zoom) e treme a tela.
##
## godot --headless --path . --script res://tests/juice_test.gd

var _frames := 0
var _main: Node
var _jogo: Node
var _falhas := 0
var _casos: Array[Dictionary] = []
var _sinais: Array[Dictionary] = []
var _etapa := 0
var _t_etapa := 0          # ms em que a etapa atual começou (o headless roda quadros mais rápido que 60 Hz)


func _initialize() -> void:
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)


func _checar(nome: String, condicao: bool, detalhe := "") -> void:
	print(("OK    " if condicao else "FALHA ") + nome + ("  " + detalhe if detalhe != "" else ""))
	if not condicao:
		_falhas += 1


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 3 and _etapa == 0:
		_jogo = root.get_node("/root/Jogo")
		_jogo.dano_causado.connect(func(alvo, valor, letal): _sinais.append({"alvo": alvo, "valor": valor, "letal": letal}))
		_main._iniciar_partida()
		var j = _main.jogador
		j.set_physics_process(false)
		var vivos := get_nodes_in_group("famintos")
		for i in 2:
			var e = vivos[i]
			# Longe um do outro e do jogador (início em z=28): em alerta, mas fora do alcance de ataque.
			var x := 6.0 * i
			e.global_position = Vector3(x, Terreno.altura_em(x, 20.0) + 0.05, 20.0)
			e.set_physics_process(true)
			_casos.append({"nome": ["golpe comum", "golpe pesado"][i], "e": e, "pesado": i == 1,
				"parada_min": [0.10, 0.16][i], "empurrao": [[0.30, 0.60], [0.60, 1.10]][i],
				"inicio": e.global_position, "t0": 0, "parada_ms": -1, "pos_congelado": [],
				"reacao": "", "vel_anim": -1.0, "brilho_no_impacto": -1.0, "estado_no_impacto": ""})
	if _frames == 8 and _etapa == 0:
		for c in _casos:
			c.t0 = Time.get_ticks_msec()
			c.inicio = c.e.global_position
			c.e.receber_golpe(24.0, Vector3.ZERO, c.pesado, Vector3(0, 0, -1))
			c.brilho_no_impacto = c.e.brilho
			c.estado_no_impacto = c.e.estado
			c.vel_anim = c.e.anim.speed_scale
		_checar("sinal do número de dano emitido", _sinais.size() == 2, "%d" % _sinais.size())
		_checar("sinal traz o dano e se foi letal", _sinais.size() == 2 and _sinais[0].valor == 24.0 and not _sinais[0].letal)
		_checar("HUD cria um número por golpe", _main.hud._numeros.size() == 2, "%d" % _main.hud._numeros.size())
		_checar("texto do número é o dano", _main.hud._numeros[0].texto == "24", _main.hud._numeros[0].texto)
	if _etapa == 0 and _frames > 8:
		for c in _casos:
			var e = c.e
			if e._congelado:
				c.pos_congelado.append(e.global_position)
			elif c.parada_ms < 0:
				c.parada_ms = Time.get_ticks_msec() - c.t0
				c.reacao = e.anim.assigned_animation
				c.pos_depois = e.global_position
				c.vel_depois = Vector2(e.velocity.x, e.velocity.z).length()
				c.vel_anim_depois = e.anim.speed_scale
			if c.parada_ms >= 0 and not c.has("fim") and e.estado != "atordoado":
				c.fim = e.global_position
				c.t_fim = Time.get_ticks_msec() - c.t0
	if _etapa == 0 and _frames > 8 and Time.get_ticks_msec() - _casos[0].t0 > 1500:
		_etapa = 1
		for c in _casos:
			var e = c.e
			_checar(c.nome + ": estado atordoado no impacto", c.estado_no_impacto == "atordoado", c.estado_no_impacto)
			_checar(c.nome + ": pisca em branco no impacto", c.brilho_no_impacto > 0.95, "emissão %.2f" % c.brilho_no_impacto)
			_checar(c.nome + ": animação congelada no impacto", c.vel_anim == 0.0, "speed_scale %.1f" % c.vel_anim)
			var parado := true
			for p in c.pos_congelado:
				if p.distance_to(c.inicio) > 0.001:
					parado = false
			_checar(c.nome + ": não sai do lugar durante a parada", parado and c.pos_congelado.size() > 0,
				"%d quadros parado" % c.pos_congelado.size())
			_checar(c.nome + ": parada dura o esperado", c.parada_ms >= c.parada_min * 1000.0 - 5.0 and c.parada_ms < c.parada_min * 1000.0 + 120.0,
				"%d ms (mín %d)" % [c.parada_ms, int(c.parada_min * 1000.0)])
			_checar(c.nome + ": animação volta a andar depois da parada", c.vel_anim_depois == 1.0, "%.1f" % c.vel_anim_depois)
			_checar(c.nome + ": reação curta, sem a queda (Hit_Knockback)", c.reacao == "combate/" + ("Hit_Head" if c.pesado else "Hit_Chest"), c.reacao)
			var recuo: float = (c.fim - c.inicio).length() if c.has("fim") else -1.0
			_checar(c.nome + ": empurrado só um pouco para trás", recuo >= c.empurrao[0] and recuo <= c.empurrao[1], "%.2f m" % recuo)
			_checar(c.nome + ": o empurrão vai para trás (−Z, longe do jogador)", c.has("fim") and (c.fim - c.inicio).z < -0.2)
			_checar(c.nome + ": pico do empurrão abaixo de 6,5 m/s", c.vel_depois < 6.5, "%.2f m/s" % c.vel_depois)
			_checar(c.nome + ": o branco apaga depois", e.brilho < 0.01, "emissão %.2f" % e.brilho)
			_checar(c.nome + ": continua vivo", not e.morto)

		# Golpe que mata: sem parada, com o branco, número vermelho e animação solta.
		var alvo = get_nodes_in_group("famintos")[2]
		alvo.set_physics_process(true)
		alvo.vida = 10.0
		_sinais.clear()
		alvo.receber_golpe(24.0, Vector3.ZERO, false, Vector3(0, 0, -1))
		_checar("golpe letal: sinal marca letal", _sinais.size() == 1 and _sinais[0].letal)
		_checar("golpe letal: morreu e não fica congelado", alvo.morto and not alvo._congelado and alvo.anim.speed_scale == 1.0)
		_checar("golpe letal: pisca em branco", alvo.brilho > 0.9, "%.2f" % alvo.brilho)

		# Dois golpes seguidos antes do fim da parada, o segundo mata: a animação não pode ficar parada.
		var outro = get_nodes_in_group("famintos")[2]
		outro.set_physics_process(true)
		outro.receber_golpe(24.0, Vector3.ZERO, false, Vector3(0, 0, -1))
		outro.receber_golpe(100.0, Vector3.ZERO, false, Vector3(0, 0, -1))
		_checar("golpe letal durante a parada solta a animação", outro.morto and outro.anim.speed_scale == 1.0)

		# Golpe real do jogador: zoom e tremor.
		var j = _main.jogador
		var e = get_nodes_in_group("famintos")[2]
		e.global_position = j.global_position + Vector3(0, 0, -1.2)
		j.direcao_olhar = PI
		j.estado = "livre"
		j._mudar("ataque", 0.0)
		j.duracao_estado = 1.0
		j.tempo_estado = 0.3
		_jogo.tremor = 0.0
		_jogo.zoom_impacto = 0.0
		j._golpear(false)
		_checar("golpe do jogador aproxima a câmera", _jogo.zoom_impacto >= _jogo.ZOOM_GOLPE - 0.001, "%.3f" % _jogo.zoom_impacto)
		_checar("golpe do jogador treme a tela", _jogo.tremor >= 0.3, "%.2f" % _jogo.tremor)
		_etapa = 2
		_t_etapa = Time.get_ticks_msec()
		_frames = 0
	if _etapa == 2 and _frames == 3:
		var j = _main.jogador
		var cheio: float = j.CAMERA_TAMANHO * j._zoom_atual
		_checar("câmera ortográfica fecha com o zoom de impacto", j.camera.size < cheio - 0.05, "%.2f de %.2f" % [j.camera.size, cheio])
		_checar("a tela treme (deslocamento do enquadramento)", absf(j.camera.h_offset) + absf(j.camera.v_offset) > 0.0)
		_etapa = 3
		_t_etapa = Time.get_ticks_msec()
	if _etapa == 3 and Time.get_ticks_msec() - _t_etapa > 1200:
		_checar("zoom volta ao normal", _jogo.zoom_impacto == 0.0, "%.4f" % _jogo.zoom_impacto)
		# Segundo golpe no mesmo faminto, depois de a primeira reação (0,33 s) ter acabado: ela recomeça.
		var de_novo = _casos[0].e
		de_novo.receber_golpe(24.0, Vector3.ZERO, false, Vector3(0, 0, -1))
		# Empurrão de escudo: atordoa 1,45 s, bem mais que a reação de 0,43 s.
		var escudo = _casos[1].e
		escudo.receber_golpe(6.0, Vector3.ZERO, true, Vector3(0, 0, -1), 1.2)
		_etapa = 4
		_t_etapa = Time.get_ticks_msec()
	if _etapa == 4 and Time.get_ticks_msec() - _t_etapa > 260:
		var de_novo = _casos[0].e
		_checar("golpes seguidos: a reação recomeça", de_novo.anim.assigned_animation == "combate/Hit_Chest" and de_novo.anim.is_playing()
			and de_novo.anim.current_animation_position < 0.2, "%s @ %.2f s" % [de_novo.anim.assigned_animation, de_novo.anim.current_animation_position])
		_etapa = 5
		_t_etapa = Time.get_ticks_msec()
	if _etapa == 5 and Time.get_ticks_msec() - _t_etapa > 700:
		var escudo = _casos[1].e
		_checar("atordoamento longo: ainda atordoado", escudo.estado == "atordoado", escudo.estado)
		_checar("atordoamento longo: volta ao idle depois da reação, sem congelar na pose", escudo.anim.assigned_animation == "combate/Zombie_Idle_Loop"
			and escudo.anim.is_playing(), escudo.anim.assigned_animation)
		print("RESULTADO: ", "APROVADO" if _falhas == 0 else "REPROVADO (%d falhas)" % _falhas)
		quit(0 if _falhas == 0 else 1)
	return false
