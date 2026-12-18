class_name CasteloMapa
extends RefCounted
## O MAPA DO CASTELO — este arquivo é o documento de level design. Editar aqui muda o jogo.
##
## O castelo do rei tirano: pátios e ruas AO AR LIVRE por fora, a torre de menagem fechada por
## dentro, e a masmorra escavada embaixo. 41 compartimentos em cinco níveis de altura
## (-8, -4, 0, +7, +14, +21), pensados para umas cinco corridas até a morte, cerca de uma hora.
##
## Cada linha é um compartimento (ver Setor):
##   nome       chave interna (usada nos vãos e pelo conferidor)
##   rotulo     o nome que aparece na tela ao entrar
##   x, z       centro do retângulo, em metros;  w, d  largura (X) e profundidade (Z)
##   piso       altura do chão; com "rampa" o chão sobe/desce até `para` ao longo do eixo
##   aberto     true = AO AR LIVRE: luz de céu
##   muros      lados que levam muralha de 8 m (é o que prende o pátio dentro do castelo)
##   parapeito  lados que levam mureta de 1,3 m: vê-se POR CIMA. Só onde o que aparece além valha
##              a pena (a ponte sobre o vão, o adarve olhando o castelo de cima)
##   ambiente   cor e energia da luz ambiente: é o que dá o clima de cada lugar
##   vaos       aberturas: lado (norte=-Z, sul=+Z, leste=+X, oeste=-X), pos = deslocamento ao longo
##              da parede a partir do centro, larg = largura do vão
##
## Tudo numa grade de 4 m, e os setores SE TOCAM onde há passagem: dois vãos no mesmo ponto formam
## a porta. `tests/castelo_test.gd` confere que todo vão tem par e que tudo é alcançável da ponte.
##
## MEDIDA QUE DIMENSIONA TUDO: a câmera mostra ~26 x 26 m de chão (CAMERA_TAMANHO em player.gd).
## Sala apertada 10-16 m · sala normal 16-24 m · pátio ou arena 30 m+, de propósito maior que a tela.
##
## PERCURSO
##   Ar livre:  ponte -> barbacã -> pátio de entrada -> vila dos casebres -> becos -> MERCADO
##              -> horta -> pátio de armas -> pomar morto -> adarve (topo da muralha) -> jardim alto
##   Fechado:   estábulos, capela, cozinha, armaria, grande salão, biblioteca, enfermaria,
##              torre (três lances), antecâmara, trono
##   Embaixo:   escada da masmorra -> celas -> sala de tortura -> criptas
## Dois atalhos fecham o mapa em anel: o pomar devolve a masmorra à biblioteca, e o adarve desce
## da muralha direto nas cocheiras, ao lado da entrada.

# Cores de ambiente reaproveitadas (céu frio por fora, tocha por dentro, podridão embaixo)
const CEU := Color(0.52, 0.56, 0.62)
const CEU_BAIXO := Color(0.44, 0.46, 0.50)
const TOCHA := Color(0.46, 0.36, 0.24)
const PEDRA_FRIA := Color(0.34, 0.35, 0.38)
const PODRE := Color(0.26, 0.28, 0.24)

## AMBIENTAÇÃO: que receita de pedra, musgo, umidade e sangue cada compartimento usa.
## As receitas estão em scripts/proc/estilo_castelo.gd e as texturas saem de tools/assar_texturas.gd.
const ESTILO := {
	"ponte": "muralha", "barbaca": "torre", "patio_entrada": "muralha",
	"vila": "rua", "becos": "rua", "estabulos": "servico", "cocheira": "muralha",
	"c_mercado": "rua", "mercado": "muralha", "horta": "jardim",
	"c_capela": "muralha", "capela": "salao",
	"portao_interno": "torre", "patio_armas": "muralha", "cozinha": "servico", "armaria": "servico",
	"salao": "salao", "c_enfermaria": "enfermaria", "enfermaria": "enfermaria",
	"c_biblioteca": "servico", "biblioteca": "salao",
	"escada_masmorra": "masmorra", "celas": "masmorra", "tortura": "tortura",
	"c_criptas": "cripta", "criptas": "cripta",
	"c_pomar_sobe": "masmorra", "pomar": "jardim", "c_pomar": "servico",
	"escada_adarve": "muralha", "adarve_leste": "muralha", "c_atalho": "muralha",
	"adarve_norte": "muralha",
	"torre_base": "torre", "escada_t1": "torre", "patamar": "torre", "escada_t2": "torre",
	"c_jardim": "torre", "jardim_alto": "jardim",
	"antecamara": "salao", "trono": "trono",
}

const SETORES := [
	# ===== AR LIVRE: aproximação e cerco externo ==============================================
	{"nome": "ponte", "rotulo": "Ponte sobre o Fosso", "x": 0, "z": 118, "w": 20, "d": 36, "piso": 0.0,
		"aberto": true, "beirada": ["sul", "leste", "oeste"],
		"ambiente": CEU, "energia": 0.95, "cor": Color(0.46, 0.47, 0.48),
		# BEIRADA nos três lados soltos: o tabuleiro acaba no vazio e quem segura o jogador é o
		# guarda-corpo de madeira, posto em CenarioCastelo. Longa de propósito: a travessia é a
		# primeira coisa que o jogo faz o jogador sentir, antes de mostrar o que quer que seja.
		"nota": "o jogador nasce aqui; o tabuleiro acaba no vazio dos dois lados",
		"vaos": [{"lado": "norte", "pos": 0, "larg": 6}]},
	{"nome": "barbaca", "rotulo": "Barbacã", "x": 0, "z": 92, "w": 24, "d": 16, "piso": 0.0,
		"ambiente": PEDRA_FRIA, "energia": 0.5, "cor": Color(0.40, 0.41, 0.43),
		"nota": "casa do portão: coberta, seteiras, primeira ameaça",
		"vaos": [{"lado": "sul", "pos": 0, "larg": 6}, {"lado": "norte", "pos": 0, "larg": 6}]},
	{"nome": "patio_entrada", "rotulo": "Pátio de Entrada", "x": 0, "z": 68, "w": 48, "d": 32, "piso": 0.0,
		"aberto": true, "muros": ["sul"], "ambiente": CEU, "energia": 0.9, "cor": Color(0.48, 0.49, 0.47),
		"vaos": [{"lado": "sul", "pos": 0, "larg": 6}, {"lado": "oeste", "pos": 0, "larg": 6},
			{"lado": "leste", "pos": -8, "larg": 6}, {"lado": "norte", "pos": 0, "larg": 6}]},

	# ===== AR LIVRE: a vila dentro das muralhas ================================================
	{"nome": "vila", "rotulo": "Vila dos Casebres", "x": -52, "z": 68, "w": 56, "d": 48, "piso": 0.0,
		"aberto": true, "muros": ["oeste", "norte"], "ambiente": CEU, "energia": 0.85, "cor": Color(0.50, 0.46, 0.38),
		"nota": "labirinto de casebres a céu aberto; muitos inimigos fracos",
		"vaos": [{"lado": "leste", "pos": 0, "larg": 6}, {"lado": "norte", "pos": 0, "larg": 6}]},
	{"nome": "becos", "rotulo": "Becos da Vila", "x": -56, "z": 32, "w": 48, "d": 24, "piso": 0.0,
		"aberto": true, "muros": ["oeste"], "ambiente": CEU_BAIXO, "energia": 0.7, "cor": Color(0.46, 0.42, 0.35),
		"nota": "estreito e sem saída lateral: emboscada",
		"vaos": [{"lado": "sul", "pos": 4, "larg": 6}, {"lado": "leste", "pos": 0, "larg": 6}]},
	{"nome": "estabulos", "rotulo": "Estábulos", "x": 40, "z": 60, "w": 32, "d": 24, "piso": 0.0,
		"ambiente": TOCHA, "energia": 0.45, "cor": Color(0.44, 0.38, 0.30),
		"vaos": [{"lado": "oeste", "pos": 0, "larg": 6}, {"lado": "leste", "pos": 0, "larg": 6}]},
	{"nome": "cocheira", "rotulo": "Cocheira", "x": 76, "z": 60, "w": 40, "d": 16, "piso": 0.0,
		"aberto": true, "muros": ["sul"], "ambiente": CEU_BAIXO, "energia": 0.8, "cor": Color(0.47, 0.44, 0.38),
		"nota": "onde o ATALHO do adarve desemboca, ao lado da entrada",
		"vaos": [{"lado": "oeste", "pos": 0, "larg": 6}, {"lado": "norte", "pos": 12, "larg": 6}]},
	{"nome": "c_mercado", "rotulo": "Rua do Mercado", "x": 0, "z": 46, "w": 16, "d": 12, "piso": 0.0,
		"aberto": true, "ambiente": CEU, "energia": 0.85, "cor": Color(0.48, 0.46, 0.41),
		"vaos": [{"lado": "sul", "pos": 0, "larg": 6}, {"lado": "norte", "pos": 0, "larg": 6}]},

	# ===== AR LIVRE: a praça de mercado, encruzilhada do mapa ==================================
	{"nome": "mercado", "rotulo": "Praça de Mercado", "x": 0, "z": 16, "w": 64, "d": 48, "piso": 0.0,
		"aberto": true, "ambiente": CEU, "energia": 0.95, "cor": Color(0.52, 0.48, 0.40),
		"nota": "ENCRUZILHADA: tudo volta aqui; arena aberta, chefe de área",
		"vaos": [{"lado": "sul", "pos": 0, "larg": 6}, {"lado": "oeste", "pos": 16, "larg": 6},
			{"lado": "leste", "pos": 0, "larg": 6}, {"lado": "norte", "pos": 0, "larg": 6},
			{"lado": "oeste", "pos": -16, "larg": 6}]},
	{"nome": "horta", "rotulo": "Horta e Cisterna", "x": 48, "z": 16, "w": 32, "d": 32, "piso": 0.0,
		"aberto": true, "muros": ["norte"], "ambiente": CEU, "energia": 0.85, "cor": Color(0.44, 0.48, 0.38),
		"vaos": [{"lado": "oeste", "pos": 0, "larg": 6}, {"lado": "leste", "pos": 0, "larg": 6}]},
	{"nome": "c_capela", "rotulo": "Adro", "x": -40, "z": 0, "w": 16, "d": 8, "piso": 0.0,
		"aberto": true, "ambiente": CEU_BAIXO, "energia": 0.7, "cor": Color(0.45, 0.45, 0.42),
		"vaos": [{"lado": "leste", "pos": 0, "larg": 6}, {"lado": "oeste", "pos": 0, "larg": 6}]},
	{"nome": "capela", "rotulo": "Capela", "x": -62, "z": 0, "w": 28, "d": 32, "piso": 0.0,
		"ambiente": TOCHA, "energia": 0.5, "cor": Color(0.42, 0.40, 0.42),
		"nota": "silêncio; nave alta, descida para a masmorra atrás do altar",
		"vaos": [{"lado": "leste", "pos": 0, "larg": 6}, {"lado": "oeste", "pos": -4, "larg": 6}]},

	# ===== AR LIVRE: pátio de armas e serviços ==================================================
	{"nome": "portao_interno", "rotulo": "Portão Interno", "x": 0, "z": -16, "w": 16, "d": 16, "piso": 0.0,
		"ambiente": PEDRA_FRIA, "energia": 0.45, "cor": Color(0.40, 0.41, 0.43),
		"vaos": [{"lado": "sul", "pos": 0, "larg": 6}, {"lado": "norte", "pos": 0, "larg": 6}]},
	{"nome": "patio_armas", "rotulo": "Pátio de Armas", "x": 0, "z": -44, "w": 56, "d": 40, "piso": 0.0,
		"aberto": true, "muros": ["oeste"], "ambiente": CEU_BAIXO, "energia": 0.8, "cor": Color(0.48, 0.48, 0.47),
		"nota": "guardas de verdade; a torre de menagem aparece ao norte",
		"vaos": [{"lado": "sul", "pos": 0, "larg": 6}, {"lado": "oeste", "pos": 0, "larg": 6},
			{"lado": "leste", "pos": 0, "larg": 6}, {"lado": "norte", "pos": 0, "larg": 6}]},
	{"nome": "cozinha", "rotulo": "Cozinhas", "x": -44, "z": -46, "w": 32, "d": 28, "piso": 0.0,
		"ambiente": TOCHA, "energia": 0.55, "cor": Color(0.44, 0.39, 0.33),
		"vaos": [{"lado": "leste", "pos": 2, "larg": 6}]},
	{"nome": "armaria", "rotulo": "Armaria", "x": 42, "z": -46, "w": 28, "d": 28, "piso": 0.0,
		"ambiente": PEDRA_FRIA, "energia": 0.5, "cor": Color(0.42, 0.43, 0.45),
		"vaos": [{"lado": "oeste", "pos": 2, "larg": 6}]},

	# ===== FECHADO: a torre de menagem ==========================================================
	{"nome": "salao", "rotulo": "Grande Salão", "x": 0, "z": -84, "w": 48, "d": 40, "piso": 0.0,
		"ambiente": TOCHA, "energia": 0.6, "cor": Color(0.46, 0.42, 0.36),
		"nota": "refeitório do rei; mesas viradas, teto alto",
		"vaos": [{"lado": "sul", "pos": 0, "larg": 6}, {"lado": "oeste", "pos": 0, "larg": 6},
			{"lado": "leste", "pos": 0, "larg": 6}]},
	{"nome": "c_enfermaria", "rotulo": "Corredor dos Gritos", "x": 32, "z": -84, "w": 16, "d": 8, "piso": 0.0,
		"ambiente": PODRE, "energia": 0.4, "cor": Color(0.40, 0.43, 0.39),
		"vaos": [{"lado": "oeste", "pos": 0, "larg": 6}, {"lado": "leste", "pos": 0, "larg": 6}]},
	{"nome": "enfermaria", "rotulo": "Enfermaria", "x": 58, "z": -84, "w": 36, "d": 32, "piso": 0.0,
		"ambiente": Color(0.28, 0.44, 0.30), "energia": 0.55, "cor": Color(0.40, 0.47, 0.41),
		"nota": "experimentos; pessoas vivas; horror",
		"vaos": [{"lado": "oeste", "pos": 0, "larg": 6}]},
	{"nome": "c_biblioteca", "rotulo": "Passagem dos Livros", "x": -28, "z": -84, "w": 8, "d": 8, "piso": 0.0,
		"ambiente": TOCHA, "energia": 0.4, "cor": Color(0.42, 0.40, 0.36),
		"vaos": [{"lado": "leste", "pos": 0, "larg": 6}, {"lado": "oeste", "pos": 0, "larg": 6}]},
	{"nome": "biblioteca", "rotulo": "Biblioteca do Alquimista", "x": -48, "z": -84, "w": 32, "d": 32, "piso": 0.0,
		"ambiente": Color(0.36, 0.32, 0.40), "energia": 0.5, "cor": Color(0.42, 0.39, 0.44),
		"nota": "onde o atalho do pomar devolve o jogador",
		"vaos": [{"lado": "leste", "pos": 0, "larg": 6}, {"lado": "oeste", "pos": -4, "larg": 6}]},

	# ===== EMBAIXO: masmorra ====================================================================
	{"nome": "escada_masmorra", "rotulo": "Descida da Masmorra", "x": -84, "z": -4, "w": 16, "d": 16,
		"piso": -4.0, "rampa": {"eixo": "x", "para": 0.0},
		"ambiente": PODRE, "energia": 0.6, "cor": Color(0.38, 0.38, 0.36),
		"vaos": [{"lado": "leste", "pos": 0, "larg": 6}, {"lado": "oeste", "pos": 0, "larg": 6}]},
	{"nome": "celas", "rotulo": "Corredor das Celas", "x": -112, "z": -8, "w": 40, "d": 24, "piso": -4.0,
		"ambiente": PODRE, "energia": 0.6, "cor": Color(0.38, 0.37, 0.35),
		"nota": "estreito; os que ainda respiram atrás das grades",
		"vaos": [{"lado": "leste", "pos": 4, "larg": 6}, {"lado": "norte", "pos": 0, "larg": 6}]},
	{"nome": "tortura", "rotulo": "Sala de Tortura", "x": -116, "z": -36, "w": 32, "d": 32, "piso": -4.0,
		"ambiente": Color(0.52, 0.24, 0.17), "energia": 0.7, "cor": Color(0.42, 0.33, 0.31),
		"nota": "apertada de propósito: claustrofobia",
		"vaos": [{"lado": "sul", "pos": 4, "larg": 6}, {"lado": "oeste", "pos": 0, "larg": 6},
			{"lado": "norte", "pos": 8, "larg": 6}]},
	{"nome": "c_criptas", "rotulo": "Degraus das Criptas", "x": -140, "z": -36, "w": 16, "d": 8,
		"piso": -8.0, "rampa": {"eixo": "x", "para": -4.0},
		"ambiente": PODRE, "energia": 0.3, "cor": Color(0.36, 0.37, 0.36),
		"vaos": [{"lado": "leste", "pos": 0, "larg": 6}, {"lado": "oeste", "pos": 0, "larg": 6}]},
	{"nome": "criptas", "rotulo": "Criptas", "x": -166, "z": -36, "w": 36, "d": 32, "piso": -8.0,
		"ambiente": Color(0.20, 0.26, 0.24), "energia": 0.35, "cor": Color(0.36, 0.38, 0.37),
		"nota": "DESVIO opcional, com recompensa",
		"vaos": [{"lado": "leste", "pos": 0, "larg": 6}]},

	# ===== ATALHO 1: da masmorra de volta ao ar livre e à torre de menagem ======================
	{"nome": "c_pomar_sobe", "rotulo": "Saída dos Condenados", "x": -108, "z": -62, "w": 16, "d": 20,
		"piso": 0.0, "rampa": {"eixo": "z", "para": -4.0},
		"ambiente": PODRE, "energia": 0.45, "cor": Color(0.40, 0.40, 0.37),
		"vaos": [{"lado": "sul", "pos": 0, "larg": 6}, {"lado": "norte", "pos": 0, "larg": 6}]},
	{"nome": "pomar", "rotulo": "Pomar Morto", "x": -108, "z": -88, "w": 40, "d": 32, "piso": 0.0,
		"aberto": true, "muros": ["oeste", "norte"], "ambiente": CEU_BAIXO, "energia": 0.75, "cor": Color(0.44, 0.46, 0.38),
		"nota": "AR LIVRE outra vez depois da masmorra: alívio antes da torre",
		"vaos": [{"lado": "sul", "pos": 0, "larg": 6}, {"lado": "leste", "pos": 0, "larg": 6}]},
	{"nome": "c_pomar", "rotulo": "Porta dos Fundos", "x": -76, "z": -88, "w": 24, "d": 8, "piso": 0.0,
		"ambiente": TOCHA, "energia": 0.4, "cor": Color(0.42, 0.41, 0.38),
		"vaos": [{"lado": "oeste", "pos": 0, "larg": 6}, {"lado": "leste", "pos": 0, "larg": 6}]},

	# ===== AR LIVRE EM ALTURA: o adarve, o caminho no topo da muralha ===========================
	{"nome": "escada_adarve", "rotulo": "Escada da Muralha", "x": 72, "z": 16, "w": 16, "d": 24,
		"piso": 0.0, "rampa": {"eixo": "x", "para": 7.0},
		"aberto": true, "ambiente": CEU, "energia": 0.9, "cor": Color(0.46, 0.47, 0.46),
		"vaos": [{"lado": "oeste", "pos": 0, "larg": 6}, {"lado": "leste", "pos": 0, "larg": 6}]},
	{"nome": "adarve_leste", "rotulo": "Adarve Leste", "x": 88, "z": -34, "w": 16, "d": 124, "piso": 7.0,
		"aberto": true, "muros": ["leste"], "parapeito": ["oeste"],
		"ambiente": CEU, "energia": 1.0, "cor": Color(0.50, 0.50, 0.49),
		"nota": "8 m para fora, mureta para dentro, e o corpo da muralha descendo até o chão",
		"vaos": [{"lado": "oeste", "pos": 50, "larg": 6}, {"lado": "norte", "pos": 0, "larg": 6},
			{"lado": "sul", "pos": 0, "larg": 6}]},
	{"nome": "c_atalho", "rotulo": "Descida da Muralha", "x": 88, "z": 40, "w": 16, "d": 24,
		"piso": 7.0, "rampa": {"eixo": "z", "para": 0.0},
		"aberto": true, "ambiente": CEU, "energia": 0.9, "cor": Color(0.48, 0.47, 0.45),
		"nota": "ATALHO: desce do adarve direto ao lado da entrada",
		"vaos": [{"lado": "norte", "pos": 0, "larg": 6}, {"lado": "sul", "pos": 0, "larg": 6}]},
	{"nome": "adarve_norte", "rotulo": "Adarve Norte", "x": 40, "z": -104, "w": 112, "d": 16, "piso": 7.0,
		"aberto": true, "muros": ["norte"], "parapeito": ["sul"],
		"ambiente": CEU, "energia": 1.0, "cor": Color(0.50, 0.50, 0.49),
		"nota": "o adarve virando a esquina: o parapeito ao sul olha para a torre de menagem",
		"vaos": [{"lado": "sul", "pos": 48, "larg": 6}, {"lado": "oeste", "pos": 0, "larg": 6}]},

	# ===== A TORRE: três lances até o trono =====================================================
	{"nome": "torre_base", "rotulo": "Pé da Torre", "x": -24, "z": -104, "w": 16, "d": 16, "piso": 7.0,
		"ambiente": PEDRA_FRIA, "energia": 0.5, "cor": Color(0.42, 0.43, 0.45),
		"vaos": [{"lado": "leste", "pos": 0, "larg": 6}, {"lado": "norte", "pos": 0, "larg": 6}]},
	{"nome": "escada_t1", "rotulo": "Torre — primeiro lance", "x": -24, "z": -124, "w": 16, "d": 24,
		"piso": 14.0, "rampa": {"eixo": "z", "para": 7.0},
		"ambiente": PEDRA_FRIA, "energia": 0.45, "cor": Color(0.44, 0.44, 0.46),
		"vaos": [{"lado": "sul", "pos": 0, "larg": 6}, {"lado": "norte", "pos": 0, "larg": 6}]},
	{"nome": "patamar", "rotulo": "Torre — patamar", "x": -24, "z": -144, "w": 24, "d": 16, "piso": 14.0,
		"ambiente": PEDRA_FRIA, "energia": 0.55, "cor": Color(0.46, 0.46, 0.47),
		"vaos": [{"lado": "sul", "pos": 0, "larg": 6}, {"lado": "norte", "pos": 0, "larg": 6},
			{"lado": "oeste", "pos": 0, "larg": 6}]},
	{"nome": "c_jardim", "rotulo": "Passagem do Jardim", "x": -48, "z": -144, "w": 24, "d": 8, "piso": 14.0,
		"ambiente": CEU_BAIXO, "energia": 0.7, "cor": Color(0.46, 0.47, 0.44),
		"vaos": [{"lado": "leste", "pos": 0, "larg": 6}, {"lado": "oeste", "pos": 0, "larg": 6}]},
	{"nome": "jardim_alto", "rotulo": "Jardim Suspenso", "x": -80, "z": -144, "w": 40, "d": 40, "piso": 14.0,
		"aberto": true, "muros": ["oeste"], "ambiente": CEU, "energia": 0.9, "cor": Color(0.44, 0.49, 0.40),
		"nota": "AR LIVRE no alto: o jardim do rei, apodrecido",
		"vaos": [{"lado": "leste", "pos": 0, "larg": 6}]},
	{"nome": "escada_t2", "rotulo": "Torre — segundo lance", "x": -24, "z": -164, "w": 16, "d": 24,
		"piso": 21.0, "rampa": {"eixo": "z", "para": 14.0},
		"ambiente": PEDRA_FRIA, "energia": 0.45, "cor": Color(0.44, 0.44, 0.46),
		"vaos": [{"lado": "sul", "pos": 0, "larg": 6}, {"lado": "norte", "pos": 0, "larg": 6}]},
	{"nome": "antecamara", "rotulo": "Antecâmara", "x": -24, "z": -192, "w": 40, "d": 32, "piso": 21.0,
		"ambiente": TOCHA, "energia": 0.55, "cor": Color(0.47, 0.44, 0.38),
		"nota": "última parada antes do rei",
		"vaos": [{"lado": "sul", "pos": 0, "larg": 6}, {"lado": "norte", "pos": 0, "larg": 6}]},
	{"nome": "trono", "rotulo": "Salão do Trono", "x": -24, "z": -232, "w": 56, "d": 48, "piso": 21.0,
		"ambiente": Color(0.52, 0.44, 0.26), "energia": 0.7, "cor": Color(0.50, 0.46, 0.38),
		"nota": "o rei tirano",
		"vaos": [{"lado": "sul", "pos": 0, "larg": 8}]},
]

## Onde o jogador começa na planta ANTIGA (a ponte sobre o fosso). Use `inicio()`.
const INICIO := Vector3(0, 0, 131)

## CIDADELA: a planta nova (tools/cidadela/cidadela.py gera assets/cidadela/cidadela.json). Os 41
## compartimentos de SETORES continuam sendo o INVENTÁRIO: nome, rótulo, luz, cor, nota e estilo vêm
## daqui; posição, altura e portas vêm do JSON. false = volta o castelo antigo, inteiro.
const CIDADELA := true
const ARQUIVO_CIDADELA := "res://assets/cidadela/cidadela.json"

static var _doc := {}
static var _legado: Array = []
static var _novos := {}


static func setores() -> Array:
	if CIDADELA:
		return _setores_cidadela()
	return setores_legado()


## A planta antiga, intacta (também é a referência para reposicionar cenário e inimigos).
static func setores_legado() -> Array:
	var r := []
	for d in SETORES:
		var q: Dictionary = d.duplicate()
		q["estilo"] = ESTILO.get(d.nome, "masmorra")
		r.append(Setor.de(q))
	return r


static func inicio() -> Vector3:
	if not CIDADELA:
		return INICIO
	var i: Array = documento().inicio
	return Vector3(i[0], i[1], i[2])


## O JSON inteiro da cidadela (atalhos, mirantes, muralhas, marcos, terreno), lido uma vez.
static func documento() -> Dictionary:
	if _doc.is_empty():
		var txt := FileAccess.get_file_as_string(ARQUIVO_CIDADELA)
		var d = JSON.parse_string(txt)
		assert(d is Dictionary, "CasteloMapa: %s não abriu" % ARQUIVO_CIDADELA)
		_doc = d
	return _doc


static func _setores_cidadela() -> Array:
	var antigos := {}
	for d in SETORES:
		antigos[d.nome] = d
	var r := []
	_novos.clear()
	for e: Dictionary in documento().setores:
		var base: Dictionary = antigos.get(e.get("modelo", e.nome), antigos.get(e.nome, {}))
		var q := {}
		# do inventário: o clima de cada lugar (luz, cor, rótulo, nota)
		for k in ["rotulo", "ambiente", "energia", "cor", "nota"]:
			if base.has(k):
				q[k] = base[k]
		if antigos.has(e.nome):
			q["rotulo"] = antigos[e.nome].get("rotulo", e.nome)
		elif e.has("rotulo"):
			q["rotulo"] = e.rotulo
		else:
			q["rotulo"] = String(e.nome).capitalize()
		if e.has("nota"):
			q["nota"] = e.nota
		elif not antigos.has(e.nome):
			q["nota"] = ""
		# da planta nova: onde, a que altura, por onde se passa
		for k in ["nome", "x", "z", "w", "d", "piso", "aberto", "muros", "parapeito", "beirada", "vaos",
				"logico", "helice", "cinturao", "tipo", "sub", "sem_saia", "modelo"]:
			if e.has(k):
				q[k] = e[k]
		if e.has("rampa"):
			q["rampa"] = e.rampa
		q["estilo"] = e.get("estilo", ESTILO.get(e.nome, ESTILO.get(e.get("modelo", ""), "masmorra")))
		var s := Setor.de(q)
		r.append(s)
		_novos[s.nome] = s
	return r


static func atalhos() -> Array:
	return documento().get("atalhos", []) if CIDADELA else []


static func mirantes() -> Array:
	return documento().get("mirantes", []) if CIDADELA else []


static func muralhas() -> Array:
	return documento().get("muralhas", []) if CIDADELA else []


## REPOSICIONAMENTO do que foi posto à mão na planta antiga (cenário, braseiros, famintos, armadura):
## acha o setor antigo em que o ponto estava e leva o ponto para o MESMO lugar relativo no setor de
## mesmo nome da cidadela (o deslocamento até o centro, na escala da sala nova). Fora de todo setor
## antigo, o ponto estava no campo da chegada; vai para a esplanada ao sul da ponte.
static func remapear(x: float, z: float) -> Vector2:
	if not CIDADELA:
		return Vector2(x, z)
	if _legado.is_empty():
		_legado = setores_legado()
	if _novos.is_empty():
		_setores_cidadela()
	var velho := Setor.em(_legado, x, z)
	if velho == null or not _novos.has(velho.nome):
		var campo: Array = documento().terreno.campo
		var cx := (float(campo[0]) + float(campo[2])) * 0.5
		return Vector2(cx + x, float(campo[1]) + 6.0 + (z - 136.0))
	var novo: Setor = _novos[velho.nome]
	var sx := novo.largura / velho.largura
	var sz := novo.profundidade / velho.profundidade
	return Vector2(novo.x + (x - velho.x) * sx, novo.z + (z - velho.z) * sz)


## Como `remapear`, já com a altura: o piso do setor novo naquele ponto (ou a terra, no campo).
## `y_velho` é a altura absoluta na planta antiga: o que ela tinha ACIMA do piso antigo é mantido.
static func remapear3(x: float, z: float, y_velho := NAN) -> Vector3:
	if not CIDADELA:   # castelo antigo: identidade (sem altura dada, o piso do setor ali)
		if not is_nan(y_velho):
			return Vector3(x, y_velho, z)
		var s := Setor.em(setores(), x, z)
		return Vector3(x, s.altura_em(x, z) if s != null else TerrenoCastelo.altura_em(x, z), z)
	var p := remapear(x, z)
	var velho := Setor.em(_legado, x, z)
	var piso_novo := TerrenoCastelo.altura_em(p.x, p.y)
	if velho != null and _novos.has(velho.nome):
		piso_novo = (_novos[velho.nome] as Setor).altura_em(p.x, p.y)
	var acima := 0.0
	if not is_nan(y_velho):
		acima = y_velho - (velho.altura_em(x, z) if velho != null else 0.0)
	return Vector3(p.x, piso_novo + acima, p.y)
