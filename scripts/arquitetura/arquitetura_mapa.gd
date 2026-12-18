class_name ArquiteturaMapa
extends RefCounted
## O PROGRAMA ARQUITETÔNICO do castelo: o que cada compartimento de CasteloMapa É como construção.
##
## CasteloMapa continua sendo o documento de level design (onde fica cada sala, por onde se passa).
## Este arquivo diz COMO cada sala é construída: pé-direito, que abóbada a cobre, que arco abre as
## portas, que telhado fica por cima e que janelas ela tem. Mudar aqui não mexe em navegação nem em
## colisão de piso: só na arquitetura que o Blender gera (tools/arquitetura/).
##
## Campos de cada linha:
##   tipo     portaria | patio | salao | capela | corredor | masmorra | torre | servico | adarve | ponte
##   pe       pé-direito DESEJADO (m). O efetivo pode ser menor: se outra sala passa POR CIMA desta
##            (a torre e o adarve sobre o Grande Salão), o teto desce para caber embaixo dela.
##   teto     berco (abóbada de berço) | aresta (de aresta, românica) | nervurada (gótica, com nervuras
##            e colunas) | vigas (madeira) | "" (ao ar livre)
##   arco     romanico | ogival | segmental | fortificado — o arco das portas que esta sala abre
##   telhado  duas_aguas (ardósia) | ameado (terraço com ameias) | terra (enterrada) | ""
##   janelas  seteira | lanceta | gradeada | ""
##   fase     0 núcleo românico (granito) · 1 ampliação gótica · 2 remendos tardios. Só muda a pedra
##            dos acabamentos e a variação de cor: é o que faz o castelo parecer ter crescido.
##
## A HIERARQUIA É A DA FUNÇÃO: o trono e a capela são os únicos espaços altos de verdade; o salão
## é largo e baixo (está embaixo da torre), sustentado por uma floresta de colunas; corredor é
## estreito e de berço; masmorra é baixa, de berço e aresta, em pedra bruta.

const PROGRAMA := {
	"ponte": {"tipo": "ponte", "fase": 0},
	"barbaca": {"tipo": "portaria", "pe": 9.5, "teto": "berco", "arco": "fortificado",
		"telhado": "ameado", "janelas": "seteira", "fase": 0},
	"patio_entrada": {"tipo": "patio", "arco": "romanico", "fase": 0},
	"vila": {"tipo": "patio", "arco": "segmental", "fase": 2},
	"becos": {"tipo": "patio", "arco": "segmental", "fase": 2},
	"estabulos": {"tipo": "servico", "pe": 6.0, "teto": "vigas", "arco": "segmental",
		"telhado": "duas_aguas", "janelas": "gradeada", "fase": 2},
	"cocheira": {"tipo": "patio", "arco": "segmental", "fase": 2},
	"c_mercado": {"tipo": "patio", "arco": "romanico", "fase": 0},
	"mercado": {"tipo": "patio", "arco": "romanico", "fase": 0},
	"horta": {"tipo": "patio", "arco": "segmental", "fase": 2},
	"c_capela": {"tipo": "patio", "arco": "ogival", "fase": 1},
	"capela": {"tipo": "capela", "pe": 14.0, "teto": "nervurada", "arco": "ogival",
		"telhado": "duas_aguas", "janelas": "lanceta", "fase": 1},
	"portao_interno": {"tipo": "portaria", "pe": 9.0, "teto": "berco", "arco": "fortificado",
		"telhado": "ameado", "janelas": "seteira", "fase": 0},
	"patio_armas": {"tipo": "patio", "arco": "romanico", "fase": 0},
	"cozinha": {"tipo": "servico", "pe": 7.0, "teto": "aresta", "arco": "segmental",
		"telhado": "duas_aguas", "janelas": "gradeada", "fase": 2},
	"armaria": {"tipo": "servico", "pe": 6.5, "teto": "aresta", "arco": "romanico",
		"telhado": "ameado", "janelas": "seteira", "fase": 0},
	"salao": {"tipo": "salao", "pe": 9.0, "teto": "nervurada", "arco": "ogival",
		"telhado": "ameado", "janelas": "lanceta", "fase": 1},
	"c_enfermaria": {"tipo": "corredor", "pe": 5.0, "teto": "berco", "arco": "segmental",
		"telhado": "ameado", "fase": 2},
	"enfermaria": {"tipo": "servico", "pe": 7.0, "teto": "aresta", "arco": "segmental",
		"telhado": "duas_aguas", "janelas": "gradeada", "fase": 2},
	"c_biblioteca": {"tipo": "corredor", "pe": 5.0, "teto": "berco", "arco": "romanico",
		"telhado": "ameado", "fase": 0},
	"biblioteca": {"tipo": "salao", "pe": 8.0, "teto": "nervurada", "arco": "ogival",
		"telhado": "duas_aguas", "janelas": "lanceta", "fase": 1},
	"escada_masmorra": {"tipo": "masmorra", "pe": 3.8, "teto": "berco", "arco": "romanico",
		"telhado": "terra", "fase": 0},
	"celas": {"tipo": "masmorra", "pe": 3.8, "teto": "aresta", "arco": "romanico",
		"telhado": "terra", "fase": 0},
	"tortura": {"tipo": "masmorra", "pe": 4.2, "teto": "aresta", "arco": "romanico",
		"telhado": "terra", "fase": 0},
	"c_criptas": {"tipo": "masmorra", "pe": 3.6, "teto": "berco", "arco": "romanico",
		"telhado": "terra", "fase": 0},
	"criptas": {"tipo": "masmorra", "pe": 4.4, "teto": "aresta", "arco": "romanico",
		"telhado": "terra", "fase": 0},
	"c_pomar_sobe": {"tipo": "masmorra", "pe": 3.8, "teto": "berco", "arco": "romanico",
		"telhado": "terra", "fase": 0},
	"pomar": {"tipo": "patio", "arco": "segmental", "fase": 2},
	"c_pomar": {"tipo": "corredor", "pe": 5.0, "teto": "berco", "arco": "segmental",
		"telhado": "ameado", "fase": 2},
	"escada_adarve": {"tipo": "adarve", "arco": "romanico", "fase": 0},
	"adarve_leste": {"tipo": "adarve", "arco": "romanico", "fase": 0},
	"c_atalho": {"tipo": "adarve", "arco": "romanico", "fase": 0},
	"adarve_norte": {"tipo": "adarve", "arco": "romanico", "fase": 0},
	"torre_base": {"tipo": "torre", "pe": 5.6, "teto": "berco", "arco": "romanico",
		"telhado": "ameado", "janelas": "seteira", "fase": 0},
	"escada_t1": {"tipo": "torre", "pe": 4.8, "teto": "berco", "arco": "romanico",
		"telhado": "ameado", "janelas": "seteira", "fase": 0},
	"patamar": {"tipo": "torre", "pe": 6.0, "teto": "aresta", "arco": "romanico",
		"telhado": "ameado", "janelas": "seteira", "fase": 0},
	"c_jardim": {"tipo": "corredor", "pe": 5.0, "teto": "berco", "arco": "ogival",
		"telhado": "ameado", "fase": 1},
	"jardim_alto": {"tipo": "patio", "arco": "ogival", "fase": 1},
	"escada_t2": {"tipo": "torre", "pe": 4.8, "teto": "berco", "arco": "romanico",
		"telhado": "ameado", "janelas": "seteira", "fase": 0},
	"antecamara": {"tipo": "salao", "pe": 9.0, "teto": "nervurada", "arco": "ogival",
		"telhado": "ameado", "janelas": "lanceta", "fase": 1},
	"trono": {"tipo": "salao", "pe": 14.0, "teto": "nervurada", "arco": "ogival",
		"telhado": "duas_aguas", "janelas": "lanceta", "fase": 1},
}

## TORRES de flanco da cortina externa: são o que dá a silhueta do castelo visto do campo. Ficam
## FORA dos setores (não se entra nelas: o jogo é dos 41 compartimentos), coladas na muralha onde
## ela muda de direção ou guarda uma porta. x, z centro · r raio · topo altura do coroamento ·
## base cota do pé (o fosso e o barranco descem abaixo de 0) · cone = telhado cônico de ardósia.
const TORRES := [
	# o par que flanqueia o portão da barbacã: a primeira coisa que o jogador vê da ponte
	{"x": -15.0, "z": 99.0, "r": 4.4, "topo": 18.5, "base": -4.0, "cone": false},
	{"x": 15.0, "z": 99.0, "r": 4.4, "topo": 18.5, "base": -4.0, "cone": false},
]

## Desce o teto de uma sala que tenha outra passando POR CIMA dela: o topo da cobertura tem que
## ficar abaixo da laje da de cima, com folga para a laje dela (0,5 m).
const FOLGA_CIMA := 0.55
const PE_MINIMO := 3.2


const CORREDOR := {"tipo": "corredor", "pe": 5.0, "teto": "berco", "arco": "romanico", "fase": 0}
## Na cidadela, setor novo herda o programa do `modelo` (o setor da planta antiga de que copia o
## clima) quando os dois são do mesmo tipo: aberto com aberto, fechado com fechado.
static var _modelo := {}
static var _aberto := {}


static func programa(nome: String) -> Dictionary:
	if PROGRAMA.has(nome):
		return PROGRAMA[nome]
	var m: String = _modelo.get(nome, "")
	if m != "" and PROGRAMA.has(m):
		var p: Dictionary = PROGRAMA[m]
		if bool(_aberto.get(nome, false)) == not p.has("pe"):
			return p
	return CORREDOR


static func torres() -> Array:
	return [] if CasteloMapa.CIDADELA else TORRES


## Preenche Setor.pe_direito de cada sala fechada, já descontado o que passa por cima dela.
static func aplicar(setores: Array) -> void:
	for s: Setor in setores:
		_modelo[s.nome] = s.modelo
		_aberto[s.nome] = s.aberto
	for s: Setor in setores:
		var p := programa(s.nome)
		if s.aberto or not p.has("pe"):
			s.pe_direito = 0.0
			continue
		s.pe_direito = maxf(PE_MINIMO, minf(float(p.pe), _teto_livre(s, setores)))


## Até que altura (acima do piso mais alto da sala) a cobertura pode subir sem invadir quem está
## em cima.
static func _teto_livre(s: Setor, setores: Array) -> float:
	var topo_piso: float = s.faixa_y().y
	var livre := INF
	for o: Setor in setores:
		if o == s:
			continue
		# sobreposição de PLANTA com área de verdade (encostar na divisa não conta)
		var sx := minf(s.x1(), o.x1()) - maxf(s.x0(), o.x0())
		var sz := minf(s.z1(), o.z1()) - maxf(s.z0(), o.z0())
		if sx <= 0.5 or sz <= 0.5:
			continue
		var pe_o: float = o.faixa_y().x
		if pe_o <= topo_piso + 1.0:
			continue
		livre = minf(livre, pe_o - Setor.LAJE - FOLGA_CIMA - Setor.LAJE_TETO - topo_piso)
	return livre
