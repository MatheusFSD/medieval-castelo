extends SceneTree
## Fotos de PONTOS ESCOLHIDOS de um setor, na câmera do jogo seguindo Aldric (requer janela):
##   godot --path . --script res://tests/capture_vila.gd -- <pasta_de_saida>
##
## capture_castelo.gd tira uma foto por setor, do centro. Num setor de 2 x 2 telas como a vila isso
## não mostra nada do que importa: o beco, a boca da rua, o que se vê do fundo do beco sem saída.
## Aqui cada ponto é escrito à mão, como a composição.
##
## O par "janela_*" é a prova do material de asset: Aldric atrás da taverna, uma vez com a janela
## pontilhada e outra com o raio zerado — a segunda é como a vila seria sem ela.

const PONTOS := [
	{"n": "01_entrada", "p": Vector3(-27.5, 0, 68.0)},
	{"n": "02_rua_torta", "p": Vector3(-42.6, 0, 73.5)},
	{"n": "03_terreiro", "p": Vector3(-41.0, 0, 82.0)},
	{"n": "04_largo", "p": Vector3(-57.0, 0, 66.0)},
	{"n": "05_beco_taverna", "p": Vector3(-60.2, 0, 56.0)},
	{"n": "06_beco_do_muro", "p": Vector3(-58.0, 0, 47.5)},
	{"n": "07_patio_do_poco", "p": Vector3(-40.0, 0, 50.0)},
	{"n": "07b_barricada", "p": Vector3(-43.6, 0, 47.2)},
	{"n": "08_viela_oeste", "p": Vector3(-77.2, 0, 64.0)},
	{"n": "janela_com", "p": Vector3(-53.5, 0, 48.2), "raio": -1.0},
	{"n": "janela_sem", "p": Vector3(-53.5, 0, 48.2), "raio": 0.001},
]
## A vista alta: a vila inteira de uma vez, na mesma inclinação do jogo.
const ALTA_CENTRO := Vector3(-52, 0, 68)
const ALTA_TAMANHO := 58.0
const ESPERA := 45          # quadros até a câmera alcançar Aldric e a luz assentar

var _cena: Node
var _saida := ""
var _f := 0
var _i := 0
var _t0 := 0
var _alta: Camera3D


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	_saida = args[0] if args.size() > 0 else "user://vila"
	DirAccess.make_dir_recursive_absolute(_saida)
	get_root().size = Vector2i(1280, 720)
	_cena = load("res://scenes/castelo.tscn").instantiate()
	root.add_child(_cena)


func _process(_d: float) -> bool:
	_f += 1
	if _f < 20:
		return false
	if _f == 20:
		_posicionar()
		return false
	if _f - _t0 < ESPERA:
		_cena.aplicar_ambiente_agora()
		return false
	var nome: String = PONTOS[_i].n if _i < PONTOS.size() else "00_vista_alta"
	root.get_texture().get_image().save_png(_saida.path_join(nome + ".png"))
	print("CAPTURA ", nome)
	_i += 1
	if _i > PONTOS.size():
		quit(0)
		return true
	_posicionar()
	return false


func _posicionar() -> void:
	_t0 = _f
	RenderingServer.global_shader_parameter_set("revelar_raio", _cena.REVELAR_RAIO)
	if _i >= PONTOS.size():
		# Aldric fora da vila, para a janela não abrir um buraco no meio da vista alta.
		_cena.jogador.position = Vector3(0, 0.3, 120)
		_alta = Camera3D.new()
		_alta.projection = Camera3D.PROJECTION_ORTHOGONAL
		_alta.rotation = Vector3(deg_to_rad(-35.264), deg_to_rad(45.0), 0)
		_alta.size = ALTA_TAMANHO
		_alta.far = 400.0
		_cena.add_child(_alta)
		_alta.position = ALTA_CENTRO + _alta.basis.z * 120.0
		_alta.current = true
		return
	var ponto: Dictionary = PONTOS[_i]
	_cena.jogador.position = (ponto.p as Vector3) + Vector3(0, 0.3, 0)
	_cena.jogador.velocity = Vector3.ZERO
	var raio: float = ponto.get("raio", -1.0)
	if raio >= 0.0:
		# O _process de castelo.gd não mexe no raio; só _registrar_globais, uma vez.
		RenderingServer.global_shader_parameter_set("revelar_raio", raio)
