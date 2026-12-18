class_name HUD
extends Control
## HUD desenhado em código: barras de estado, contadores, caixa de texto com
## efeito de máquina de escrever (narrativa estilo Fear & Hunger) e telas de título,
## morte e fim de capítulo.

signal texto_concluido

var fonte_titulo: Font
var fonte_texto: Font
var _fila: Array = []           # parágrafos pendentes
var _atual := ""
var _visivel := 0.0
var _velocidade := 42.0         # caracteres por segundo
var _ativo := false
var _tempo := 0.0
var titulo := ""
var subtitulo := ""
var titulo_morte := "CAÍ NA PRAÇA"
var modo := "jogo"              # jogo | titulo | morte | fim | pausa
var mensagem := ""               # aviso curto no topo (ex.: "O portão range")
var _mensagem_ate := 0.0
var com_placar := true           # contagem de famintos e lembrete das teclas, no canto direito

# --- Vida e stamina ------------------------------------------------------------------------
const BARRA_LARGURA := 280.0
const COR_VIDA := Color(0.66, 0.1, 0.08)
const COR_STAMINA := Color(0.5, 0.62, 0.24)
const COR_RASTRO := Color(0.93, 0.83, 0.6)      # o pedaço que acabou de ser perdido
const RASTRO_ESPERA := 0.35           # s que o pedaço perdido fica à vista antes de encolher
const RASTRO_VELOCIDADE := 0.7        # frações da barra por segundo
const VIDA_BAIXA := 0.3               # abaixo disto a barra pulsa
const STAMINA_BAIXA := 0.2            # menos que isto não paga nem o rolamento

## Pedaço claro atrás da barra: mostra quanto o último golpe (ou esforço) custou.
class Rastro:
	var valor := 1.0
	var espera := 0.0
	var anterior := 1.0

	func seguir(atual: float, delta: float) -> void:
		# Só uma perda brusca segura o rastro: correndo, a stamina cai aos poucos e ele acompanha.
		if anterior - atual > 0.03:
			espera = RASTRO_ESPERA
		anterior = atual
		espera = maxf(0.0, espera - delta)
		if atual >= valor:
			valor = atual
		elif espera <= 0.0:
			valor = maxf(atual, valor - RASTRO_VELOCIDADE * delta)

var _rastro_vida := Rastro.new()
var _rastro_stamina := Rastro.new()

# --- Números de dano -----------------------------------------------------------------------
## Cada golpe que acerta um faminto solta o dano sobre a cabeça dele: o número surge com um "pop" de
## escala, salta como uma bola (quica na altura da cabeça) e some subindo. Vive em pixels de tela, com a
## posição projetada da câmera a cada quadro, então acompanha o faminto, o tremor e o zoom. Conta em
## tempo REAL (não em Engine.time_scale): o hitstop não congela o número no meio do pop.
const ALTURA_CABECA := 2.0            # m acima dos pés do faminto
const DURACAO_NUMERO := 1.0           # s
const SOME_EM := 0.35                 # o fade ocupa o fim da vida
const GRAVIDADE_NUMERO := 2100.0      # px/s²
const MAX_NUMEROS := 24

class NumeroDano:
	var alvo: Node3D
	var pos := Vector3.ZERO           # de onde sai no mundo (acompanha o faminto enquanto vivo)
	var texto := ""
	var tamanho := 26
	var cor := Color.WHITE
	var idade := 0.0
	var x := 0.0                      # deslocamento na tela, em px (y negativo = para cima)
	var y := 0.0
	var vx := 0.0
	var vy := 0.0
	var sobe := 0.0                   # subida final, já sem quicar
	var giro := 0.0                   # inclinação inicial (rad), some em ~0,3 s

var _numeros: Array[NumeroDano] = []
var _ultimo_us := 0


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	fonte_titulo = load("res://assets/fonts/Bungee-Regular.ttf")
	fonte_texto = load("res://assets/fonts/VT323-Regular.ttf")
	Jogo.dano_causado.connect(_ao_dano_causado)
	_ultimo_us = Time.get_ticks_usec()


func _exit_tree() -> void:
	if Jogo.dano_causado.is_connected(_ao_dano_causado):
		Jogo.dano_causado.disconnect(_ao_dano_causado)


func _process(delta: float) -> void:
	_tempo += delta
	size = get_viewport_rect().size
	if _ativo and _visivel < _atual.length():
		_visivel = min(_atual.length(), _visivel + _velocidade * delta)
	_rastro_vida.seguir(clampf(Jogo.vida_jogador / Jogador.VIDA_MAX, 0.0, 1.0), delta)
	_rastro_stamina.seguir(clampf(Jogo.resistencia_jogador / Jogador.RESISTENCIA_MAX, 0.0, 1.0), delta)
	_atualizar_numeros()
	queue_redraw()


## `valor` é o dano. O tamanho e a cor seguem o peso do golpe: 6 (empurrão de escudo) cinza e pequeno,
## 24 (golpe comum) creme, 46 (golpe pesado) âmbar e grande; o golpe que derruba fica vermelho e maior.
func _ao_dano_causado(alvo: Node3D, valor: float, letal: bool) -> void:
	var peso := clampf((valor - 6.0) / 40.0, 0.0, 1.0)
	var n := NumeroDano.new()
	n.alvo = alvo
	n.pos = alvo.global_position
	n.texto = str(int(roundf(valor)))
	n.tamanho = int(lerpf(20.0, 32.0, peso) * (1.12 if letal else 1.0))
	if letal:
		n.cor = Color(0.95, 0.24, 0.18)
	else:
		n.cor = Color(0.86, 0.85, 0.8).lerp(Color(1.0, 0.92, 0.7), clampf(peso * 2.0, 0.0, 1.0)) \
			.lerp(Color(1.0, 0.55, 0.16), clampf(peso * 2.0 - 1.0, 0.0, 1.0))
	n.x = randf_range(-12.0, 12.0)
	n.vx = randf_range(-40.0, 40.0)
	n.vy = -randf_range(400.0, 470.0)
	n.giro = randf_range(-0.22, 0.22)
	_numeros.append(n)
	if _numeros.size() > MAX_NUMEROS:
		_numeros.pop_front()


func _atualizar_numeros() -> void:
	var agora := Time.get_ticks_usec()
	var dt := minf((agora - _ultimo_us) / 1000000.0, 0.05)
	_ultimo_us = agora
	if get_tree().paused:
		return
	for i in range(_numeros.size() - 1, -1, -1):
		var n := _numeros[i]
		n.idade += dt
		if n.idade >= DURACAO_NUMERO:
			_numeros.remove_at(i)
			continue
		if is_instance_valid(n.alvo):
			var faminto := n.alvo as Faminto
			if faminto != null and not faminto.morto:
				n.pos = faminto.global_position
		n.vy += GRAVIDADE_NUMERO * dt
		n.y += n.vy * dt
		n.x += n.vx * dt
		if n.y > 0.0:                      # voltou à altura da cabeça: quica, cada vez mais baixo
			n.y = 0.0
			if n.vy > 140.0:
				n.vy = -n.vy * 0.4
				n.vx *= 0.55
			else:
				n.vy = 0.0
				n.vx = 0.0
		if n.idade > 0.55:
			n.sobe += 70.0 * dt


## "Pop": entra pequeno, estoura até 1,5× e assenta em 1×.
static func _escala_numero(idade: float) -> float:
	if idade < 0.08:
		var t := idade / 0.08
		return lerpf(0.3, 1.5, 1.0 - pow(1.0 - t, 3.0))
	if idade < 0.2:
		return lerpf(1.5, 1.0, smoothstep(0.0, 1.0, (idade - 0.08) / 0.12))
	return 1.0


func _desenhar_numeros() -> void:
	if _numeros.is_empty():
		return
	var camera := get_viewport().get_camera_3d()
	if camera == null:
		return
	for n in _numeros:
		var alfa := clampf((DURACAO_NUMERO - n.idade) / SOME_EM, 0.0, 1.0)
		var escala := _escala_numero(n.idade) * lerpf(0.85, 1.0, alfa)
		var giro := n.giro * clampf(1.0 - n.idade / 0.3, 0.0, 1.0)
		var ancora := camera.unproject_position(n.pos + Vector3(0, ALTURA_CABECA, 0))
		var largura := fonte_titulo.get_string_size(n.texto, HORIZONTAL_ALIGNMENT_LEFT, -1, n.tamanho).x
		var origem := Vector2(-largura * 0.5, n.tamanho * 0.36)   # centrado no ponto, com o meio da altura nele
		draw_set_transform(ancora + Vector2(n.x, n.y - n.sobe), giro, Vector2(escala, escala))
		draw_string_outline(fonte_titulo, origem, n.texto, HORIZONTAL_ALIGNMENT_LEFT, -1, n.tamanho,
			maxi(4, int(n.tamanho * 0.2)), Color(0.06, 0.03, 0.03, alfa))
		draw_string(fonte_titulo, origem, n.texto, HORIZONTAL_ALIGNMENT_LEFT, -1, n.tamanho, Color(n.cor, alfa))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Mostra uma sequência de parágrafos; emite texto_concluido ao final.
func narrar(paragrafos: Array) -> void:
	_fila = paragrafos.duplicate()
	_proximo()


func _proximo() -> void:
	if _fila.is_empty():
		_ativo = false
		_atual = ""
		texto_concluido.emit()
		return
	_atual = String(_fila.pop_front())
	_visivel = 0.0
	_ativo = true


func confirmar() -> void:
	if not _ativo:
		return
	if _visivel < _atual.length():
		_visivel = _atual.length()
	else:
		_proximo()


func esta_narrando() -> bool:
	return _ativo


func aviso(texto: String, duracao := 3.0) -> void:
	mensagem = texto
	_mensagem_ate = _tempo + duracao


func _draw() -> void:
	var tela := size
	_desenhar_numeros()   # primeiro: os fundos escuros de pausa e morte passam por cima
	match modo:
		"titulo":
			_fundo(Color(0, 0, 0, 0.72))
			_centro(titulo, tela.y * 0.22, 74, Color(0.92, 0.86, 0.72))
			_centro(subtitulo, tela.y * 0.22 + 70, 30, Color(0.7, 0.55, 0.4))
			_caixa_texto(tela)
		"morte":
			_fundo(Color(0.18, 0.0, 0.0, 0.78))
			_centro(titulo_morte, tela.y * 0.3, 64, Color(0.85, 0.2, 0.15))
			_centro("A fome venceu esta noite. Enter para recomeçar.", tela.y * 0.3 + 70, 30, Color(0.85, 0.75, 0.7))
		"fim":
			_fundo(Color(0, 0, 0, 0.8))
			_centro(titulo, tela.y * 0.2, 56, Color(0.92, 0.86, 0.72))
			_caixa_texto(tela)
		"pausa":
			_fundo(Color(0, 0, 0, 0.55))
			_centro("PAUSA", tela.y * 0.45, 56, Color(0.92, 0.86, 0.72))
			_centro("Esc para continuar", tela.y * 0.45 + 60, 28, Color(0.7, 0.66, 0.6))
		_:
			_desenhar_status()
			if _ativo:
				_caixa_texto(tela)
	if mensagem != "" and _tempo < _mensagem_ate and modo == "jogo":
		_centro(mensagem, 205, 30, Color(0.95, 0.9, 0.75))


func _desenhar_status() -> void:
	var x := 24.0
	var y := 22.0
	var pct_vida := clampf(Jogo.vida_jogador / Jogador.VIDA_MAX, 0.0, 1.0)
	var pct_stamina := clampf(Jogo.resistencia_jogador / Jogador.RESISTENCIA_MAX, 0.0, 1.0)
	var pct_fome: float = clamp(Jogo.fome / Jogo.FOME_MAX, 0.0, 1.0)
	var pulso := 0.5 + 0.5 * sin(_tempo * 8.0)
	var cor_vida := COR_VIDA.lightened(0.35 * pulso) if pct_vida < VIDA_BAIXA else COR_VIDA
	var cor_stamina := COR_STAMINA.lerp(Color(0.8, 0.3, 0.1), pulso) if pct_stamina < STAMINA_BAIXA else COR_STAMINA
	_barra(Vector2(x, y), BARRA_LARGURA, 20, pct_vida, cor_vida, "VIDA", _rastro_vida.valor)
	_barra(Vector2(x, y + 34), BARRA_LARGURA, 14, pct_stamina, cor_stamina, "STAMINA", _rastro_stamina.valor)
	if Jogo.FOME_ATIVA:
		var pulsa := 0.0
		if Jogo.fome <= 20.0:
			pulsa = 0.5 + 0.5 * sin(_tempo * 7.0)
		_barra(Vector2(x, y + 62), 260, 10, pct_fome, Color(0.85 + 0.1 * pulsa, 0.45, 0.1), "")
		draw_string(fonte_texto, Vector2(x, y + 98), "Rações: %d   [F] comer" % Jogo.racoes,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color(0.9, 0.85, 0.75))
	if not com_placar:
		return
	var restantes := Jogo.famintos_restantes
	draw_string(fonte_texto, Vector2(size.x - 330, y + 22), "Famintos: %d    Abates: %d" % [restantes, Jogo.abates],
		HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color(0.9, 0.85, 0.75))
	draw_string(fonte_texto, Vector2(size.x - 330, y + 48), "Esc: pausa   Q: golpe pesado",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(0.6, 0.56, 0.5))
	draw_string(fonte_texto, Vector2(size.x - 330, y + 70), "E: empurrão  Espaço: rolar",
		HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(0.6, 0.56, 0.5))


func _barra(pos: Vector2, largura: float, altura: float, pct: float, cor: Color, rotulo: String, rastro := 0.0) -> void:
	draw_rect(Rect2(pos - Vector2(2, 2), Vector2(largura + 4, altura + 4)), Color(0, 0, 0, 0.7))
	if rastro > pct:
		draw_rect(Rect2(pos, Vector2(largura * rastro, altura)), COR_RASTRO)
	draw_rect(Rect2(pos, Vector2(largura * pct, altura)), cor)
	draw_rect(Rect2(pos, Vector2(largura * pct, altura * 0.35)), Color(1, 1, 1, 0.12))   # brilho no topo
	draw_rect(Rect2(pos, Vector2(largura, altura)), Color(0.8, 0.75, 0.6, 0.5), false, 1.5)
	if rotulo != "":
		var base := pos + Vector2(largura + 12, altura * 0.5 + 8.0)
		draw_string_outline(fonte_texto, base, rotulo, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, 6, Color(0, 0, 0, 0.7))
		draw_string(fonte_texto, base, rotulo, HORIZONTAL_ALIGNMENT_LEFT, -1, 24, Color(0.92, 0.87, 0.75))


func _fundo(cor: Color) -> void:
	draw_rect(Rect2(Vector2.ZERO, size), cor)


func _centro(texto: String, y: float, tamanho: int, cor: Color) -> void:
	var largura := size.x
	draw_string(fonte_titulo, Vector2(0, y), texto, HORIZONTAL_ALIGNMENT_CENTER, largura, tamanho, cor)


func _caixa_texto(tela: Vector2) -> void:
	var caixa := Rect2(tela.x * 0.1, tela.y * 0.7, tela.x * 0.8, tela.y * 0.25)
	draw_rect(caixa, Color(0.03, 0.025, 0.02, 0.9))
	draw_rect(caixa, Color(0.62, 0.5, 0.32, 0.8), false, 2.0)
	if _atual == "":
		return
	var parcial := _atual.substr(0, int(_visivel))
	draw_multiline_string(fonte_texto, caixa.position + Vector2(28, 52), parcial,
		HORIZONTAL_ALIGNMENT_LEFT, caixa.size.x - 56, 32, -1, Color(0.92, 0.87, 0.75))
	if _visivel >= _atual.length():
		var piscar := 0.5 + 0.5 * sin(_tempo * 6.0)
		draw_string(fonte_texto, caixa.position + Vector2(caixa.size.x - 150, caixa.size.y - 16),
			"▼ Enter", HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color(0.9, 0.8, 0.5, piscar))
