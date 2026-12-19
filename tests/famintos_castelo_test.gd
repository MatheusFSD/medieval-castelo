extends SceneTree
## Famintos no castelo: nascem em chão livre, quem está fora da tela está desligado de verdade, acordam,
## enxergam (e não através de parede), atacam, morrem e o sangue cai no piso do setor.
##
## godot --headless --fixed-fps 60 --path . --script res://tests/famintos_castelo_test.gd

var _c: Node
var _f := 0
var _falhas := 0
var _alvo
var _vida := 0.0
var _por_setor := {}
var _cego


func _initialize() -> void:
	load("res://scripts/castelo.gd").modo_exploracao = false   # este teste precisa do combate
	_c = load("res://scenes/castelo.tscn").instantiate()
	root.add_child(_c)


func _checar(nome: String, condicao: bool, detalhe := "") -> void:
	print(("OK    " if condicao else "FALHA ") + nome + ("  " + detalhe if detalhe != "" else ""))
	if not condicao:
		_falhas += 1


## Os pontos do teste foram escritos na planta antiga; na cidadela vão para o mesmo lugar do setor
## de mesmo nome (o mesmo reposicionamento que leva os famintos e o cenário).
func _m(v: Vector3) -> Vector3:
	return CasteloMapa.remapear3(v.x, v.z, v.y)


func _todos() -> Array:
	return get_nodes_in_group("famintos")


func _por(p: Vector3) -> void:
	_c.jogador.global_position = p
	_c.jogador.velocity = Vector3.ZERO
	_c.jogador.mira_roteirizada = p + Vector3(0, 0, -0.3)
	_c.jogador.camera.global_position = _c.jogador._alvo_camera()
	_c._atividade.atualizar()


func _physics_process(_d: float) -> bool:
	_f += 1
	var j = _c.jogador
	if _f == 5:
		_nascimento()
	if _f == 40:
		var ligados := _todos().filter(func(e): return e.can_process() or e.visible)
		_checar("na ponte, todos assentam e desligam", ligados.is_empty(), "%d ligados" % ligados.size())
	if _f == 45:
		# Barbacã: entra pela porta sul e para à vista dos dois.
		_por(_m(Vector3(0, 0.1, 97.0)))
		_alvo = _todos()[0]
		_checar("chegou perto, acorda", not _alvo.dormindo and _alvo.visible and _alvo.can_process())
	if _f == 95:
		_checar("viu o jogador e persegue", _alvo._alerta and _alvo.estado in ["perseguir", "aviso"], _alvo.estado)
		_vida = j.vida
	if _f > 95 and _f < 500 and j.vida < _vida and _vida > 0.0:
		_checar("chegou e acertou, com o arranhão tocando", "Zombie_Scratch" in _algum_clipe(), "quadro %d, vida %.0f" % [_f, j.vida])
		_vida = -1.0
	if _f == 500:
		_checar("o jogador levou golpe", _vida == -1.0)
		_alvo.receber_golpe(200.0, j.global_position, false, Vector3(0, 0, -1))
		_checar("morre", _alvo.morto)
	if _f == 505:
		# Um do pátio do outro lado da parede, a menos de 12 m: está na tela, mas não vê.
		_por(_m(Vector3(-13.5, 0.1, 49.0)))
		_cego = _do_ponto(CasteloMapa.remapear(-13.5, 56.5))
	if _f == 560:
		_checar("parede tapa a visão", not _cego.dormindo and not _cego._alerta, "a %.1f m" % _cego.global_position.distance_to(j.global_position))
		_por(CasteloMapa.inicio() + Vector3(0, 0.1, 0))
	if _f == 700:
		var acordados := _todos().filter(func(e): return not e.dormindo).size()
		_checar("voltou para a ponte: todos dormem", acordados == 0, "%d acordados" % acordados)
		var caiu := _todos().filter(func(e): return e.global_position.y < -0.5).size()
		_checar("ninguém caiu do mapa", caiu == 0)
		_checar("o chão do sangue é o piso do setor", absf(_c._altura_do_chao(_m(Vector3(88, 9, -34))) - _m(Vector3(88, 7, -34)).y) < 0.01 and absf(_c._altura_do_chao(_m(Vector3(0, 1, 92))) - _m(Vector3(0, 0, 92)).y) < 0.01)
		_sangue_e_parede()
		j.receber_dano(999.0, Vector3.ZERO)
		_checar("morrer mostra a tela de morte", _c._hud.modo == "morte")
		print("RESULTADO: ", "APROVADO" if _falhas == 0 else "REPROVADO (%d falhas)" % _falhas)
		quit(0 if _falhas == 0 else 1)
	return false


## Gotas jogadas com força contra a parede leste do pátio caem do lado de cá, e a poça não a atravessa.
func _sangue_e_parede() -> void:
	var gore = get_first_node_in_group("gore")
	# z 80 na planta antiga: longe da porta leste do pátio (na cidadela ela mudou de lugar)
	var o := _m(Vector3(-13.5, 1.0, 80 if CasteloMapa.CIDADELA else 72))
	var z := o.z
	var raio := PhysicsRayQueryParameters3D.create(o, o + Vector3(73.5, 0, 0), 1)
	var parede: float = root.get_world_3d().direct_space_state.intersect_ray(raio).position.x
	gore._gotas.clear()
	for i in 20:
		gore.gota(Vector3(parede - 0.8, o.y + 0.2, z), Vector3(6, 2, 0))
	var longe := -INF
	while not gore._gotas.is_empty():
		gore._atualizar_gotas(1.0 / 60.0)
		for g in gore._gotas:
			longe = maxf(longe, g.pos.x)
	_checar("o sangue não atravessa a parede", longe < parede and longe > parede - 0.3, "gota em %.2f, parede em %.2f" % [longe, parede])
	var cabe: Dictionary = gore._caber_no_piso(Vector3(parede - 0.3, o.y - 1.0, z), 0.8)
	_checar("a poça encosta na parede sem passar dela", cabe.pos.x + cabe.alcance < parede + 0.02 and cabe.alcance > 0.7, "borda em %.2f" % (cabe.pos.x + cabe.alcance))


func _algum_clipe() -> String:
	return " ".join(_todos().map(func(e): return e.anim.assigned_animation))


func _do_ponto(p: Vector2):
	for e in _todos():
		if Vector2(e._casa.x, e._casa.z).distance_to(p) < 0.1:
			return e
	return null


func _nascimento() -> void:
	var todos := _todos()
	_checar("há famintos nas primeiras salas", todos.size() >= 15, "%d" % todos.size())
	var espaco := root.get_world_3d().direct_space_state
	var ruins := []
	var forma := CapsuleShape3D.new()
	forma.radius = 0.45
	forma.height = 1.7
	for e in todos:
		var q := PhysicsShapeQueryParameters3D.new()
		q.shape = forma
		q.transform.origin = e.global_position + Vector3(0, 1.05, 0)
		q.collision_mask = 1
		for r in espaco.intersect_shape(q):
			ruins.append("(%.1f, %.1f) em %s" % [e.global_position.x, e.global_position.z, r.collider.name])
	_checar("todos nascem em chão livre", ruins.is_empty(), ", ".join(ruins))
