extends SceneTree
## Com o jogo pausado nada do mundo se mexe: inimigo, animação e tempo de estado ficam congelados.
## Usa a tecla de pausa de verdade (Input.action_press) e confere que despausar volta a mexer.
## (Antes a raiz da cena era PROCESS_MODE_ALWAYS e todos os filhos herdavam: a pausa não parava nada.)
##
## O teste é conduzido por estado, não por contagem fixa de frames: quantos ticks de física cabem
## em cada frame varia com a carga da máquina.
##
## godot --headless --path . --script res://tests/pausa_test.gd

var _frames := 0
var _main: Node
var _falhas := 0
var _e
var _pos_inicial := Vector3.ZERO
var _fase := "esperar_andar"
var _desde := 0                  # frame em que a fase atual começou
var _anim_congelada := 0.0
var _tempo_congelado := 0.0
var _pos_congelada := Vector3.ZERO
var _toques := 0


func _initialize() -> void:
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)


func _checar(nome: String, condicao: bool, detalhe := "") -> void:
	print(("OK    " if condicao else "FALHA ") + nome + ("  " + detalhe if detalhe != "" else ""))
	if not condicao:
		_falhas += 1


func _ir(fase: String) -> void:
	_fase = fase
	_desde = _frames


func _fim() -> void:
	print("RESULTADO: ", "APROVADO" if _falhas == 0 else "REPROVADO (%d falhas)" % _falhas)
	quit(0 if _falhas == 0 else 1)


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames < 3:
		return false              # a cena ainda não montou o inimigo
	if _frames == 3:
		_main._iniciar_partida()
		_e = get_nodes_in_group("famintos")[0]
		_e.global_position = Vector3(5.0, Terreno.altura_em(5.0, 24.5) + 0.05, 24.5)    # a ~5 m do jogador: percebe e persegue
		_main.hud.confirmar()
		for c in _main.get_children():
			if c is Pausa:
				c.alternar.connect(func(): _toques += 1)
		_pos_inicial = _e.global_position
		_ir("esperar_andar")
		return false
	var passou := _frames - _desde
	match _fase:
		"esperar_andar":
			# Só pausa depois de o inimigo realmente ter andado (senão o teste não prova nada)
			if _e.global_position.distance_to(_pos_inicial) > 0.3:
				_checar("antes da pausa o inimigo anda (teste é significativo)", true, "%.2f m" % _e.global_position.distance_to(_pos_inicial))
				Input.action_press("pausa")               # Esc
				_ir("soltar")
			elif passou > 900:
				_checar("antes da pausa o inimigo anda (teste é significativo)", false, "não andou em %d frames" % passou)
				_fim()
		"soltar":
			if passou >= 3:
				Input.action_release("pausa")
				_ir("pausado")
		"pausado":
			if passou == 10:
				_checar("a tecla de pausa foi detectada", _toques >= 1, "%d toque(s)" % _toques)
				_checar("a árvore está pausada", paused)
				_checar("o HUD mostra a pausa", _main.hud.modo == "pausa", _main.hud.modo)
				_pos_congelada = _e.global_position
				_anim_congelada = _e.anim.current_animation_position
				_tempo_congelado = _e._tempo
			elif passou == 110:
				_checar("pausado: o inimigo não se mexe", _e.global_position.distance_to(_pos_congelada) < 0.001,
					"%.4f m" % _e.global_position.distance_to(_pos_congelada))
				_checar("pausado: a animação do inimigo não avança", is_equal_approx(_e.anim.current_animation_position, _anim_congelada),
					"%.3f -> %.3f" % [_anim_congelada, _e.anim.current_animation_position])
				_checar("pausado: o tempo de estado do inimigo não corre", is_equal_approx(_e._tempo, _tempo_congelado),
					"%.3f -> %.3f" % [_tempo_congelado, _e._tempo])
				Input.action_press("pausa")
				_ir("soltar2")
		"soltar2":
			if passou >= 3:
				Input.action_release("pausa")
				_ir("esperar_voltar")
		"esperar_voltar":
			var voltou: bool = _e.global_position.distance_to(_pos_congelada) > 0.05 \
				or _e.estado != "perseguir" \
				or not is_equal_approx(_e.anim.current_animation_position, _anim_congelada)
			if voltou or passou > 900:
				_checar("despausou", not paused)
				_checar("depois de despausar o inimigo volta a andar ou agir", voltou,
					"%.2f m" % _e.global_position.distance_to(_pos_congelada))
				_fim()
	return false
