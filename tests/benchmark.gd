extends SceneTree
## Custo por frame no PC, numa janela de verdade (vsync desligado, 1280x720). Estaciona o jogador em
## alguns pontos e mede o tempo de frame, o tempo de CPU de processo/física e as contagens do motor.
##
##   godot --path . --script res://tests/benchmark.gd -- [opções]
##     --sem-sombra     desliga a sombra do sol
##     --sem-luzes      desliga todas as luzes omni (braseiros e rações)
##     --sem-tiltshift  desliga o shader de tilt-shift em tela cheia
##     --sombra=1024    tamanho do mapa de sombra do sol (padrão: o do projeto)
##     --rotulo=nome    nome da configuração, impresso em cada linha
##
## Cada linha "BENCH|..." tem: rótulo, ponto, ms por frame, fps, ms de processo, ms de física,
## chamadas de desenho, triângulos, objetos. O tempo de frame no PC (GPU rápida) mostra principalmente
## o custo de CPU; o que mais pesa no navegador (chamadas de desenho) vem junto, nas contagens.

const PONTOS := {
	"inicio (0,28)": Vector3(0, 0, 28),
	"centro (0,0)": Vector3(0, 0, 0),
	"casas (-20,-10)": Vector3(-20, 0, -10),
}
const AQUECER := 2.0     # s: deixa a câmera chegar e o motor estabilizar
const MEDIR := 4.0       # s

var _main: Node
var _args := OS.get_cmdline_user_args()
var _rotulo := "padrao"
var _nomes: Array = PONTOS.keys()
var _i := -1
var _t_fase := 0.0
var _medindo := false
var _soma_dt := 0.0
var _quadros := 0
var _soma_proc := 0.0
var _soma_fis := 0.0
var _soma_chamadas := 0.0
var _soma_tris := 0.0
var _soma_objetos := 0.0
var _frames := 0


func _initialize() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	root.size = Vector2i(1280, 720)
	for a in _args:
		if a.begins_with("--rotulo="):
			_rotulo = a.substr(9)
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)


func _aplicar_configuracao() -> void:
	for a in _args:
		if a == "--sem-sombra":
			for l in _main.find_children("*", "DirectionalLight3D", true, false):
				(l as DirectionalLight3D).shadow_enabled = false
		elif a == "--sem-tiltshift":
			_main.overlay.visible = false
		elif a == "--sem-luzes":
			for l in _main.find_children("*", "OmniLight3D", true, false):
				(l as OmniLight3D).visible = false
		elif a.begins_with("--sombra="):
			RenderingServer.directional_shadow_atlas_set_size(int(a.substr(9)), true)


func _process(delta: float) -> bool:
	_frames += 1
	if _frames == 10:
		_main._iniciar_partida()
		for k in 4:
			_main.hud.confirmar()
		_main.hud.modo = "jogo"
		_main.jogador.set_physics_process(false)   # o jogador fica parado; os famintos continuam vivos
		_aplicar_configuracao()
		_proximo_ponto()
		return false
	if _i < 0:
		return false
	_t_fase += delta
	if not _medindo:
		if _t_fase >= AQUECER:
			_medindo = true
			_t_fase = 0.0
			_zerar()
		return false
	_soma_dt += delta
	_quadros += 1
	_soma_proc += Performance.get_monitor(Performance.TIME_PROCESS)
	_soma_fis += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS)
	_soma_chamadas += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME)
	_soma_tris += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME)
	_soma_objetos += RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)
	if _t_fase >= MEDIR:
		var n := float(maxi(_quadros, 1))
		print("BENCH|%s|%s|%.3f ms|%.0f fps|proc %.3f ms|fis %.3f ms|%d chamadas|%d tri|%d objetos" % [
			_rotulo, _nomes[_i], _soma_dt / n * 1000.0, n / _soma_dt, _soma_proc / n * 1000.0, _soma_fis / n * 1000.0,
			int(_soma_chamadas / n), int(_soma_tris / n), int(_soma_objetos / n)])
		_proximo_ponto()
	return false


func _zerar() -> void:
	_soma_dt = 0.0
	_quadros = 0
	_soma_proc = 0.0
	_soma_fis = 0.0
	_soma_chamadas = 0.0
	_soma_tris = 0.0
	_soma_objetos = 0.0


func _proximo_ponto() -> void:
	_i += 1
	if _i >= _nomes.size():
		quit(0)
		return
	var p: Vector3 = PONTOS[_nomes[_i]]
	_main.jogador.global_position = Vector3(p.x, Terreno.altura_em(p.x, p.z) + 0.05, p.z)
	_t_fase = 0.0
	_medindo = false
