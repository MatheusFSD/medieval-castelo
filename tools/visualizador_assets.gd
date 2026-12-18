extends Node
## Visualizador de assets procedurais (ferramenta de criação; o jogo nunca carrega esta cena).
##   godot --path . res://tools/visualizador_assets.tscn
## O painel é montado a partir do `esquema()` do gerador, então um gerador novo entra só com uma
## linha em GERADORES. A malha é regenerada SÓ quando um parâmetro muda (nunca por quadro).
## Mouse: arrastar = girar, roda = zoom. "Salvar" grava em assets/proc/<categoria>/<nome>.res.

## nome do gerador -> script (esquema, predefinicoes, gerar_completo) e a pasta onde salva em assets/proc
const GERADORES := {
	"pedra": {"script": "res://scripts/proc/gerador_pedra.gd", "categoria": "pedras"},
	"arvore": {"script": "res://scripts/proc/gerador_arvore.gd", "categoria": "vegetacao"},
	"casa": {"script": "res://scripts/proc/gerador_casa.gd", "categoria": "casas"},
	"muralha": {"script": "res://scripts/proc/gerador_muralha.gd", "categoria": "muralhas"},
	"objeto": {"script": "res://scripts/proc/gerador_objeto.gd", "categoria": "objetos"},
}

## Gerador escolhido: trocar recarrega a cena (o painel é remontado pelo esquema do novo gerador).
static var _escolhido := "pedra"
var _nome := "pedra"
var _gerador                         # o script do gerador atual (chamadas estáticas)
var _params := {}
var _controles := {}                 # parâmetro -> controle da interface
var _historico: Array[int] = []      # seeds anteriores (botão "Anterior")
var _pendente := false               # há uma regeneração agendada
var _reenquadrar := true             # a próxima malha muda o zoom (peça nova: predefinição ou carregada)
var _ultimo := {}                    # {"malha": ArrayMesh, "colisor": Shape3D}

var _mundo := Node3D.new()
var _camera := Camera3D.new()
var _peca := MeshInstance3D.new()
var _forma_debug := MeshInstance3D.new()
var _regua := MeshInstance3D.new()
var _yaw := 0.6
var _pitch := 0.45
var _distancia := 4.0
var _alvo := Vector3(0, 0.4, 0)
var _lbl_info := Label.new()
var _lbl_estado := Label.new()
var _campo_nome := LineEdit.new()
var _lista := ItemList.new()
var _ver_colisor := CheckBox.new()


func _ready() -> void:
	_nome = _escolhido
	_gerador = load(GERADORES[_nome].script)
	_montar_palco()
	_montar_painel()
	_aplicar(_gerador.predefinicoes().values()[0])
	_atualizar_lista()


# --- palco 3D ---------------------------------------------------------------------------------

func _montar_palco() -> void:
	add_child(_mundo)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.1, 0.095, 0.09)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.42, 0.36, 0.3)
	env.ambient_light_energy = 0.75
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var mundo := WorldEnvironment.new()
	mundo.environment = env
	_mundo.add_child(mundo)
	var sol := DirectionalLight3D.new()
	sol.rotation_degrees = Vector3(-52, 35, 0)
	sol.light_color = Color(1.0, 0.93, 0.82)
	sol.light_energy = 0.8
	sol.shadow_enabled = true
	_mundo.add_child(sol)
	var chao := MeshInstance3D.new()
	var disco := CylinderMesh.new()
	disco.top_radius = 6.0
	disco.bottom_radius = 6.0
	disco.height = 0.1
	chao.mesh = disco
	chao.position.y = -0.05
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.2, 0.185, 0.15)
	chao.material_override = mat
	_mundo.add_child(chao)
	var capsula := CapsuleMesh.new()          # régua: o personagem (1,8 m x 0,4 m de raio)
	capsula.height = 1.8
	capsula.radius = 0.4
	_regua.mesh = capsula
	var mat_regua := StandardMaterial3D.new()
	mat_regua.albedo_color = Color(0.55, 0.2, 0.18)
	_regua.material_override = mat_regua
	_regua.position = Vector3(-1.5, 0.9, 0.0)
	_mundo.add_child(_regua)
	_mundo.add_child(_peca)
	var mat_col := StandardMaterial3D.new()
	mat_col.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat_col.albedo_color = Color(0.2, 0.9, 1.0, 0.35)      # translúcido e sem teste de profundidade: dá para ver o casco por dentro da pedra
	mat_col.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_col.no_depth_test = true
	_forma_debug.material_override = mat_col
	_mundo.add_child(_forma_debug)
	_camera.fov = 40.0
	_mundo.add_child(_camera)
	_enquadrar()


func _enquadrar() -> void:
	var dir := Vector3(sin(_yaw) * cos(_pitch), sin(_pitch), cos(_yaw) * cos(_pitch))
	_camera.position = _alvo + dir * _distancia
	_camera.look_at(_alvo)


func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventMouseMotion and ev.button_mask != 0:
		_yaw -= ev.relative.x * 0.008
		_pitch = clampf(_pitch + ev.relative.y * 0.008, 0.02, 1.5)
		_enquadrar()
	elif ev is InputEventMouseButton and ev.pressed:
		if ev.button_index == MOUSE_BUTTON_WHEEL_UP:
			_distancia = maxf(_distancia * 0.9, 0.5)
		elif ev.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_distancia = minf(_distancia * 1.1, 30.0)
		_enquadrar()


# --- painel -----------------------------------------------------------------------------------

func _montar_painel() -> void:
	var camada := CanvasLayer.new()
	add_child(camada)
	var painel := PanelContainer.new()
	painel.set_anchors_and_offsets_preset(Control.PRESET_LEFT_WIDE)
	painel.custom_minimum_size.x = 330
	camada.add_child(painel)
	var rolagem := ScrollContainer.new()
	rolagem.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	painel.add_child(rolagem)
	var caixa := VBoxContainer.new()
	caixa.custom_minimum_size.x = 310
	rolagem.add_child(caixa)
	_rotulo(caixa, "Gerador")
	var ger := OptionButton.new()
	for nome in GERADORES:
		if ResourceLoader.exists(GERADORES[nome].script):
			ger.add_item(nome)
			if nome == _nome:
				ger.select(ger.item_count - 1)
	ger.item_selected.connect(func(i):
		_escolhido = ger.get_item_text(i)
		get_tree().reload_current_scene.call_deferred())
	caixa.add_child(ger)
	_rotulo(caixa, "Predefinição")
	var pre := OptionButton.new()
	for nome in _gerador.predefinicoes():
		pre.add_item(nome)
	pre.item_selected.connect(func(i): _aplicar(_gerador.predefinicoes()[pre.get_item_text(i)]))
	caixa.add_child(pre)
	for campo in _gerador.esquema():
		_montar_controle(caixa, campo)
	var linha := HBoxContainer.new()
	caixa.add_child(linha)
	_botao(linha, "Nova seed", _nova_seed)
	_botao(linha, "Anterior", _seed_anterior)
	_ver_colisor.text = "Mostrar colisor"
	_ver_colisor.toggled.connect(func(_v): _mostrar_colisor())
	caixa.add_child(_ver_colisor)
	var ver_regua := CheckBox.new()
	ver_regua.text = "Régua (personagem de 1,8 m)"
	ver_regua.button_pressed = true
	ver_regua.toggled.connect(func(v): _regua.visible = v)
	caixa.add_child(ver_regua)
	_lbl_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	caixa.add_child(_lbl_info)
	caixa.add_child(HSeparator.new())
	_campo_nome.placeholder_text = "nome do asset (ex.: rocha_praca_01)"
	caixa.add_child(_campo_nome)
	_botao(caixa, "Salvar", _salvar)
	_lbl_estado.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	caixa.add_child(_lbl_estado)
	_rotulo(caixa, "Salvos (assets/proc/%s/)" % GERADORES[_nome].categoria)
	_lista.custom_minimum_size.y = 130
	caixa.add_child(_lista)
	var linha2 := HBoxContainer.new()
	caixa.add_child(linha2)
	_botao(linha2, "Carregar", _carregar)
	_botao(linha2, "Atualizar lista", _atualizar_lista)


func _rotulo(pai: Control, texto: String) -> Label:
	var l := Label.new()
	l.text = texto
	pai.add_child(l)
	return l


func _botao(pai: Control, texto: String, acao: Callable) -> Button:
	var b := Button.new()
	b.text = texto
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.pressed.connect(acao)
	pai.add_child(b)
	return b


## Um controle por parâmetro do esquema: HSlider (float), SpinBox (int) ou OptionButton (opção).
func _montar_controle(pai: Control, campo: Dictionary) -> void:
	var nome: String = campo.nome
	var linha := HBoxContainer.new()
	pai.add_child(linha)
	var rot := Label.new()
	rot.text = campo.rotulo
	rot.custom_minimum_size.x = 120
	linha.add_child(rot)
	match campo.tipo:
		"float":
			var s := HSlider.new()
			s.min_value = campo.min
			s.max_value = campo.max
			s.step = campo.passo
			s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var valor := Label.new()
			valor.custom_minimum_size.x = 42
			s.value_changed.connect(func(v):
				valor.text = "%.2f" % v
				_params[nome] = v
				_agendar())
			linha.add_child(s)
			linha.add_child(valor)
			_controles[nome] = {"c": s, "rotulo": valor}
		"int":
			var sp := SpinBox.new()
			sp.min_value = campo.min
			sp.max_value = campo.max
			sp.step = campo.passo
			sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			sp.value_changed.connect(func(v):
				_params[nome] = int(v)
				_agendar())
			linha.add_child(sp)
			_controles[nome] = {"c": sp}
		_:
			var op := OptionButton.new()
			for o in campo.opcoes:
				op.add_item(str(o))
			op.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			op.item_selected.connect(func(i):
				_params[nome] = campo.opcoes[i]
				_agendar())
			linha.add_child(op)
			_controles[nome] = {"c": op, "opcoes": campo.opcoes}


## Coloca os valores nos controles (sem disparar regeneração a cada um) e regenera UMA vez.
func _aplicar(p: Dictionary) -> void:
	_reenquadrar = true
	for campo in _gerador.esquema():
		var nome: String = campo.nome
		var v = p.get(nome, campo.padrao)
		_params[nome] = v
		var c: Dictionary = _controles[nome]
		match campo.tipo:
			"float":
				(c.c as HSlider).set_value_no_signal(v)
				(c.rotulo as Label).text = "%.2f" % float(v)
			"int":
				(c.c as SpinBox).set_value_no_signal(v)
			_:
				(c.c as OptionButton).select((c.opcoes as Array).find(v))
	_agendar()


# --- geração ----------------------------------------------------------------------------------

## Agenda UMA regeneração ao fim do quadro, não importa quantos parâmetros mudaram.
func _agendar() -> void:
	if not _pendente:
		_pendente = true
		_regenerar.call_deferred()


func _regenerar() -> void:
	_pendente = false
	var t0 := Time.get_ticks_usec()
	_ultimo = _gerador.gerar_completo(_params)
	var ms := (Time.get_ticks_usec() - t0) / 1000.0
	var malha: ArrayMesh = _ultimo.malha
	_peca.mesh = malha
	BibliotecaProc.aplicar_materiais(_peca)
	var caixa := malha.get_aabb()
	_alvo = Vector3(0, caixa.end.y * 0.5, 0)
	if _reenquadrar:
		_reenquadrar = false
		_distancia = maxf(caixa.size.length() * 1.7, 1.2)
	_regua.position.x = -(caixa.size.x * 0.5 + 0.8)
	_mostrar_colisor()
	_lbl_info.text = "%d triângulos   %.2f x %.2f x %.2f m   (%.1f ms)\nColisor: %s" % [MalhaProc.contar_triangulos(malha),
		caixa.size.x, caixa.size.y, caixa.size.z, ms, _descrever_colisor()]
	_enquadrar()


func _descrever_colisor() -> String:
	var forma: Shape3D = _ultimo.get("colisor")
	if forma == null:
		return "nenhum (peça baixa, o personagem passa por cima)"
	return "convexo com %d pontos" % (forma as ConvexPolygonShape3D).points.size() if forma is ConvexPolygonShape3D else str(forma)


func _mostrar_colisor() -> void:
	var forma: Shape3D = _ultimo.get("colisor")
	_forma_debug.mesh = forma.get_debug_mesh() if forma != null and _ver_colisor.button_pressed else null


func _nova_seed() -> void:
	_historico.append(int(_params.seed))
	var nova := randi() % 1000000
	(_controles["seed"].c as SpinBox).set_value_no_signal(nova)
	_params["seed"] = nova
	_agendar()


func _seed_anterior() -> void:
	if _historico.is_empty():
		return
	var s: int = _historico.pop_back()
	(_controles["seed"].c as SpinBox).set_value_no_signal(s)
	_params["seed"] = s
	_agendar()


# --- biblioteca -------------------------------------------------------------------------------

func _salvar() -> void:
	var nome := BibliotecaProc.nome_valido(_campo_nome.text)
	if nome == "":
		_lbl_estado.text = "Dê um nome ao asset."
		return
	var erro := BibliotecaProc.salvar(GERADORES[_nome].categoria, nome, _nome, _params, _ultimo.malha, _ultimo.colisor)
	_lbl_estado.text = "Salvo: %s" % BibliotecaProc.caminho(GERADORES[_nome].categoria, nome) if erro == OK else "Falha ao salvar (erro %d)" % erro
	_atualizar_lista()


func _atualizar_lista() -> void:
	_lista.clear()
	for nome in BibliotecaProc.listar(GERADORES[_nome].categoria):
		_lista.add_item(nome)


func _carregar() -> void:
	var sel := _lista.get_selected_items()
	if sel.is_empty():
		return
	var nome := _lista.get_item_text(sel[0])
	var asset := BibliotecaProc.carregar(GERADORES[_nome].categoria, nome)
	if asset == null:
		_lbl_estado.text = "Não consegui ler " + nome
		return
	_campo_nome.text = nome
	_aplicar(asset.parametros)
	_lbl_estado.text = "Carregado: %s (%d triângulos)" % [nome, asset.triangulos]
