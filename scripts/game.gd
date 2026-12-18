extends Node
## Autoload "Jogo": controles, estado global (fome, progresso) e efeitos de impacto.
## Os números de combate ficam aqui no topo para facilitar o ajuste de "game feel".

# --- Estado do jogador -------------------------------------------------------
## Sistema de fome DESLIGADO. O código fica todo aqui, dormente: pôr true devolve a barra na tela,
## a queda com o tempo, o dano com a fome em zero, as rações pelo mapa e a tecla F.
const FOME_ATIVA := false
const FOME_MAX := 100.0
const FOME_QUEDA_POR_SEG := 0.85       # ~2 min até a fome zerar
const FOME_POR_RACAO := 38.0
const DANO_POR_FOME_ZERADA := 2.2      # HP/s quando a fome está em zero
var fome := FOME_MAX
var racoes := 1
var abates := 0
var capitulo := 0                      # 0 = título, 1 = praça, 2 = fim

# Espelhos lidos pelo HUD (atualizados pelo jogador e pela cena principal)
var vida_jogador := 100.0
var resistencia_jogador := 100.0
var famintos_restantes := 0

func reiniciar() -> void:
	fome = FOME_MAX
	racoes = 1
	abates = 0
	vida_jogador = 100.0
	resistencia_jogador = 100.0
	famintos_restantes = 0
	tremor = 0.0
	zoom_impacto = 0.0
	Engine.time_scale = 1.0

# --- Combate -----------------------------------------------------------------
const DANO_GOLPE := 24.0
const DANO_GOLPE_PESADO := 46.0
const DANO_FAMINTO := 13.0
const RESISTENCIA_BLOQUEIO := 0.18      # fração do dano que passa pelo escudo
const CUSTO_BLOQUEIO := 1.6             # resistência consumida por ponto de dano bloqueado

# --- Game juice (impacto de golpe) -------------------------------------------
## Um golpe que acerta um faminto emite este sinal: o HUD desenha o número sobre a cabeça dele.
## `valor` é o dano; `letal` marca o golpe que derrubou o faminto.
signal dano_causado(alvo: Node3D, valor: float, letal: bool)

const TREMOR_ESCALA := 0.4              # deslocamento máximo da câmera (m) por ponto de tremor
const ZOOM_GOLPE := 0.035               # aproximação da câmera num golpe comum (3,5 %)
const ZOOM_GOLPE_PESADO := 0.06
const ZOOM_ABATE := 0.055               # golpe que derruba o faminto
const ZOOM_ABATE_GORE := 0.085          # abate com membro arrancado
const ZOOM_VOLTA := 14.0                # velocidade com que a câmera volta ao normal (1/s)

# Sinais de tela: tremor da câmera e aproximação (zoom) momentânea nos impactos
var tremor := 0.0
var zoom_impacto := 0.0                 # fração que a câmera "entra" na cena; decai sozinha


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_configurar_controles()


func _configurar_controles() -> void:
	var mapa := {
		"andar_frente": [KEY_W, KEY_UP],
		"andar_tras": [KEY_S, KEY_DOWN],
		"andar_esq": [KEY_A, KEY_LEFT],
		"andar_dir": [KEY_D, KEY_RIGHT],
		"correr": [KEY_SHIFT],
		"golpe_pesado": [KEY_Q],
		"empurrao": [KEY_E],
		"comer": [KEY_F],
		"rolar": [KEY_SPACE],
		"pausa": [KEY_ESCAPE],
		"confirmar": [KEY_ENTER, KEY_KP_ENTER],
	}
	for acao in mapa:
		if not InputMap.has_action(acao):
			InputMap.add_action(acao)
		for tecla in mapa[acao]:
			var ev := InputEventKey.new()
			ev.physical_keycode = tecla
			InputMap.action_add_event(acao, ev)
	for acao in ["golpe", "bloquear"]:
		if not InputMap.has_action(acao):
			InputMap.add_action(acao)
	var clique_esq := InputEventMouseButton.new()
	clique_esq.button_index = MOUSE_BUTTON_LEFT
	InputMap.action_add_event("golpe", clique_esq)
	var clique_dir := InputEventMouseButton.new()
	clique_dir.button_index = MOUSE_BUTTON_RIGHT
	InputMap.action_add_event("bloquear", clique_dir)


## Pausa breve do tempo (hitstop). Dá peso a cada golpe que acerta.
func hitstop(duracao: float, escala: float = 0.06) -> void:
	Engine.time_scale = escala
	await get_tree().create_timer(duracao, true, false, true).timeout
	Engine.time_scale = 1.0


func abalar(quantidade: float) -> void:
	tremor = max(tremor, quantidade)


## Aproxima a câmera de uma vez e a solta em seguida (soco de zoom). Fica retida durante o hitstop,
## porque o delta de _process já vem reduzido pelo time_scale.
func dar_zoom(quantidade: float) -> void:
	zoom_impacto = max(zoom_impacto, quantidade)


func _process(delta: float) -> void:
	tremor = move_toward(tremor, 0.0, delta * 2.5)
	zoom_impacto = lerpf(zoom_impacto, 0.0, 1.0 - exp(-ZOOM_VOLTA * delta))
	if zoom_impacto < 0.0004:
		zoom_impacto = 0.0


## Tinge todos os materiais de um modelo (multiplica a textura pela cor).
func tingir(raiz: Node, cor: Color) -> void:
	for malha in raiz.find_children("*", "MeshInstance3D", true, false):
		var m := malha as MeshInstance3D
		if m.mesh == null:
			continue
		for i in m.mesh.get_surface_count():
			var base := m.mesh.surface_get_material(i) as StandardMaterial3D
			if base == null:
				continue
			var copia := base.duplicate() as StandardMaterial3D
			copia.albedo_color = cor
			m.set_surface_override_material(i, copia)


## Sangue de um golpe, no sentido `direcao`. Quem desenha é o nó Gore da cena; sem ele, nada acontece.
func sangue(posicao: Vector3, direcao: Vector3, quantidade: int, pesado := false) -> void:
	var gore := get_tree().get_first_node_in_group("gore") as Gore
	if gore != null:
		gore.respingar(posicao, direcao, quantidade, pesado)
