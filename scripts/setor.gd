class_name Setor
extends RefCounted
## Um compartimento do castelo: um retângulo do mundo com piso próprio (plano ou em rampa), as suas
## paredes, a sua cor de ambiente e os seus vãos de passagem.
##
## É o que substitui a ideia de "o mapa é UM terreno". O castelo tem salas em alturas diferentes e
## umas por cima das outras, o que um heightmap não faz. Cada setor sabe a altura do seu piso em
## qualquer ponto (`altura_em`), e `Setor.em` encontra o setor onde um ponto está.
##
## Convenção da câmera (isométrica fixa, giro de 45°): a câmera fica do lado +X / +Z do alvo.
## TODAS as paredes são inteiras — meia-parede cortada em planta baixa confunde a leitura. Quem
## deixa ver dentro da sala é o shader (shaders/castelo.gdshader): o que fica entre a câmera e
## Aldric, num cilindro em volta dele, some em pontilhado.
##
## `aberto` = pátio, rua, praça, horta, adarve: AO AR LIVRE, com luz de céu aberto. A ALTURA de
## cada lado é escolhida a dedo, porque é ela que diz o que o lugar é:
##   padrão      ALTURA_PAREDE (5 m) — fecha a vista; a sala parece sala
##   `muros`     ALTURA_MURALHA (8 m) — a muralha do castelo: o pátio parece preso dentro dele
##   `parapeito` ALTURA_MURETA (1,3 m) — só contém o jogador. Vê-se POR CIMA, e é isso que faz um
##               adarve parecer o alto de uma muralha. Use só onde o que aparece além valha a pena:
##               num beco, o mesmo parapeito só mostra o vazio.
##   `beirada`   NADA. O piso acaba e acabou. Não há parede nem colisão: quem segura o jogador
##               passa a ser o CENÁRIO (o guarda-corpo de madeira da ponte). Nunca marque um lado
##               assim sem pôr algo no lugar — sem isso o jogador cai do mapa.

const ALTURA_PAREDE := 5.0      # paredes do fundo (oeste e norte)
const ALTURA_MURETA := 1.3      # parapeito: contém o jogador e deixa ver o que há além (ver `parapeito`)
const ALTURA_MURALHA := 8.0     # muralha do castelo em volta de um pátio aberto
const ESPESSURA := 1.0
const LAJE := 0.5               # espessura do piso

var nome := ""
var rotulo := ""
var x := 0.0                    # centro
var z := 0.0
var largura := 8.0              # em X
var profundidade := 8.0         # em Z
var piso := 0.0                 # altura do piso (no começo da rampa, se houver)
var rampa := {}                 # {} = plano; {"eixo": "x"|"z", "para": float} = sobe/desce até `para`
var ambiente := Color(0.42, 0.36, 0.3)
var cor := Color(0.45, 0.44, 0.42)      # tinta das caixas do blockout
var estilo := "masmorra"                 # receita de ambientação (ver EstiloCastelo)
var aberto := false                     # ao ar livre: luz de céu e muralha onde `muros` pedir
var muros: Array = []                   # lados que levam muralha inteira mesmo num setor aberto
var parapeito: Array = []               # lados que levam PARAPEITO baixo: vê-se por cima, e o vão além
var beirada: Array = []                 # lados SEM PAREDE: o piso acaba. Quem segura o jogador é o cenário
var energia := 0.75
var vaos: Array = []            # [{"lado": "norte"|"sul"|"leste"|"oeste", "pos": float, "larg": float}]
var nota := ""
var raiz: Node3D
## ARQUITETURA (ver ArquiteturaMapa): pé-direito da sala fechada, do piso até o teto. 0 = o castelo
## antigo, de paredes de 5 m sem teto. Quem preenche é ArquiteturaMapa.aplicar(), nunca o mapa.
var pe_direito := 0.0
## CIDADELA (ver CasteloMapa.CIDADELA). Na planta antiga ficam todos no padrão.
var logico := false             # não vira caixa no blockout: a geometria vem pronta (escada helicoidal)
var helice := {}                # {"y0", "y1"}: o poço helicoidal vai de y0 a y1
var cinturao := 1               # 1 cidade baixa, 2 fortaleza, 3 castelo de cima, 0 subterrâneo, 9 travessia
var tipo := "sala"              # sala, rua, escada, helice, adarve, mirante, ponte
var sub := false                # escavado na montanha (a encosta passa por cima)
var sem_saia := false           # não leva fundação até o chão (a ponte tem os arcos dela)
var modelo := ""                # de que setor da planta antiga herda luz, cor e programa
const LAJE_TETO := 0.8          # espessura da cobertura por cima do teto (abóbada + enchimento)


static func de(d: Dictionary) -> Setor:
	var s := Setor.new()
	s.nome = d.nome
	s.rotulo = d.get("rotulo", d.nome)
	s.x = d.x
	s.z = d.z
	s.largura = d.w
	s.profundidade = d.d
	s.piso = d.get("piso", 0.0)
	s.rampa = d.get("rampa", {})
	s.ambiente = d.get("ambiente", Color(0.42, 0.36, 0.3))
	s.energia = d.get("energia", 0.75)
	s.cor = d.get("cor", Color(0.45, 0.44, 0.42))
	s.estilo = d.get("estilo", "masmorra")
	s.aberto = d.get("aberto", false)
	s.muros = d.get("muros", [])
	s.parapeito = d.get("parapeito", [])
	s.beirada = d.get("beirada", [])
	s.vaos = d.get("vaos", [])
	s.nota = d.get("nota", "")
	s.logico = d.get("logico", false)
	s.helice = d.get("helice", {})
	s.cinturao = int(d.get("cinturao", 1))
	s.tipo = d.get("tipo", "sala")
	s.sub = d.get("sub", false)
	s.sem_saia = d.get("sem_saia", false)
	s.modelo = d.get("modelo", s.nome)
	return s


func x0() -> float:
	return x - largura * 0.5


func x1() -> float:
	return x + largura * 0.5


func z0() -> float:
	return z - profundidade * 0.5


func z1() -> float:
	return z + profundidade * 0.5


## O ponto está dentro do retângulo deste setor? `margem` alarga (para contar quem está no vão).
func contem(px: float, pz: float, margem := 0.0) -> bool:
	return px >= x0() - margem and px <= x1() + margem and pz >= z0() - margem and pz <= z1() + margem


## Altura do piso em (px, pz): constante, ou interpolada ao longo do eixo da rampa.
func altura_em(px: float, pz: float) -> float:
	if rampa.is_empty():
		return piso
	var t := 0.0
	if rampa.eixo == "x":
		t = clampf((px - x0()) / largura, 0.0, 1.0)
	else:
		t = clampf((pz - z0()) / profundidade, 0.0, 1.0)
	return lerpf(piso, float(rampa.para), t)


## A altura dos dois extremos do piso (iguais se for plano).
func alturas() -> Vector2:
	return Vector2(piso, piso if rampa.is_empty() else float(rampa.para))


## O menor e o maior piso do setor.
func faixa_y() -> Vector2:
	var a := alturas()
	return Vector2(minf(a.x, a.y), maxf(a.x, a.y))


## Em qual setor da lista está o ponto (null se nenhum). Com vários empilhados, vence o de piso mais
## alto que ainda esteja abaixo de `y` (é o chão em que a pessoa está pisando).
static func em(setores: Array, px: float, pz: float, y := 1e9) -> Setor:
	var melhor: Setor = null
	for s in setores:
		if not s.contem(px, pz):
			continue
		var h: float = s.altura_em(px, pz)
		if h > y + 1.0:
			continue
		if melhor == null or h > melhor.altura_em(px, pz):
			melhor = s
	return melhor
