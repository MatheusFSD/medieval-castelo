class_name CenarioCastelo
extends RefCounted
## O que ENCHE o castelo: objetos, luzes e sujeira, posto à mão, setor por setor.
##
## Nada aqui é sorteado em tempo de jogo. Level design é decisão, não ruído: cada peça está numa
## coordenada escrita, e mexer nela é mexer no jogo. O gerador procedural foi a FERRAMENTA que fez
## as peças (assets/proc/*.res); a composição é manual, como em CenarioPraca.
##
## Começa pelos três primeiros setores — ponte, barbacã e pátio de entrada —, que é o caminho que
## todo mundo faz na primeira vez e, portanto, o que ensina o tom do jogo. Depois vem a vila.
##
## AS REGRAS DE COMPOSIÇÃO, que valem para tudo que vier depois:
##  - MIOLO LIVRE, BEIRADA CHEIA. Anda-se no meio; o objeto conta história na borda. Entulho no
##    meio da sala não é ambientação, é obstáculo.
##  - COISA ALTA VAI NO LADO -X / -Z. A câmera olha do +X/+Z: o que é alto desse lado tapa o
##    jogador. Desde a vila a janela pontilhada abre também os assets (shaders/asset_janela.gdshader),
##    então nada esconde Aldric para sempre — mas janela aberta é tela pontilhada, e quanto menos
##    ela abrir, melhor se lê a cena. A regra continua; a vila é a exceção que ela permite.
##  - UM MARCO DE SILHUETA POR SETOR, para o jogador saber onde está na quinta morte sem ler o
##    nome: a gaiola na ponte, o fogo na barbacã, a árvore morta no pátio.
##  - NADA SOZINHO. Peça solta parece colocada; em grupo de três parece largada.
##  - O OBJETO APONTA A SAÍDA: a carroça virada para os estábulos diz por onde se vai antes de o
##    jogador ver a porta.
##
## As paredes têm 2 m e avançam 1 m para dentro do retângulo do setor, então nenhuma peça fica a
## menos de 1,5 m da linha da divisa — é daí que vêm as coordenadas apertadas das bordas. A ponte
## é a exceção: lá não há parede, e a beirada do tabuleiro é o guarda-corpo de madeira.

const CAT := {
	"objetos": ["barricada_01", "barril_01", "barril_02", "barril_tombado", "caixote_01", "caixote_02",
		"carroca_01", "carroca_tombada", "cerca_01", "cerca_02", "estaca_01", "estrutura_danificada",
		"gaiola_01", "pelourinho_01", "pilha_caixotes", "pira_01", "poco_01", "roda_01", "tabuas_01",
		"viga_01", "forca_01", "palicada_01",
		"guarda_corpo_01", "guarda_corpo_02", "guarda_corpo_03"],
	"vegetacao": ["arbusto_01", "arbusto_02", "arbusto_seco_01", "arbusto_seco_02",
		"arvore_morta_01", "arvore_morta_02", "arvore_morta_03",
		"arvore_retorcida_01", "arvore_retorcida_02", "toco_01", "toco_02"],
	"pedras": ["entulho_01", "entulho_02", "entulho_03", "fragmento_01", "fragmento_02", "fragmento_03",
		"pedra_01", "pedra_02", "pedra_03", "pedra_04", "pedra_05", "rocha_02"],
	"casas": ["casebre_01", "casebre_02", "casebre_03", "casebre_04", "casebre_05", "casebre_06",
		"casebre_07", "taverna_01", "casa_abandonada_01", "ruina_01", "ruina_02"],
	"muralhas": ["muro_reto_01", "muro_arruinado_01", "torre_quadrada_01", "torre_redonda_01", "portao_01"],
}

## Braseiros: a barbacã é coberta e é lá que a luz importa mais — é o primeiro lugar do jogo onde
## não se enxerga sem fogo. A luz não vem no asset; quem põe na cena é que decide o alcance.
const BRASEIROS := [
	{"p": Vector3(-7.5, 0, 88.0), "asset": "braseiro_01", "alcance": 9.0, "energia": 1.7},
	{"p": Vector3(7.5, 0, 88.0), "asset": "braseiro_02", "alcance": 8.0, "energia": 1.4},
	{"p": Vector3(-7.5, 0, 96.0), "asset": "braseiro_02", "alcance": 8.5, "energia": 1.5},
	# o quarto está apagado: o posto não é mais mantido como era
	{"p": Vector3(7.5, 0, 96.0), "asset": "braseiro_apagado", "alcance": 2.5, "energia": 0.25},
	# pátio: dois ladeando o portão interno, ao norte
	{"p": Vector3(-5.5, 0, 55.5), "asset": "braseiro_01", "alcance": 10.0, "energia": 1.5},
	{"p": Vector3(5.5, 0, 55.5), "asset": "braseiro_01", "alcance": 10.0, "energia": 1.5},
]

## Cada peça: a = asset, x/z = posição, g = giro em Y (graus), t = tombo em Z (graus), y = ajuste.
## O tombo é o que tira o ar de vitrine: coisa velha não fica em pé reta.
const PECAS := [
	# ===== PONTE SOBRE O FOSSO (x -10..10, z 100..136; o jogador nasce em z 131) =============
	# A primeira tela não tem que ser cheia, tem que ser ERRADA. O vazio aqui é o efeito, e agora
	# o vazio é de verdade: o setor não tem parede nenhuma a sul, leste e oeste (`beirada`), então
	# o TABULEIRO ACABA no ar. O que segura o jogador é esta fileira de madeira, e só ela — se uma
	# peça sair daqui, abre-se um buraco por onde se cai do mapa.
	# --- O GUARDA-CORPO. Módulo de 4 m (ver a predefinição "guarda_corpo"), prumos para FORA e
	# corrimão para dentro, por isso o giro é 270 a oeste, 90 a leste e 0 ao sul. Dois rombos na
	# ponte inteira, e só dois: o buraco conta uma história uma vez; repetido vira padrão.
	{"a": "guarda_corpo_01", "x": -9.55, "z": 102.0, "g": 270},
	{"a": "guarda_corpo_02", "x": -9.55, "z": 106.0, "g": 270},
	{"a": "guarda_corpo_01", "x": -9.55, "z": 110.0, "g": 270},
	{"a": "guarda_corpo_02", "x": -9.55, "z": 114.0, "g": 270},
	{"a": "guarda_corpo_01", "x": -9.55, "z": 118.0, "g": 270},
	{"a": "guarda_corpo_03", "x": -9.55, "z": 122.0, "g": 270},
	{"a": "guarda_corpo_02", "x": -9.55, "z": 126.0, "g": 270},
	{"a": "guarda_corpo_02", "x": 9.55, "z": 102.0, "g": 90},
	{"a": "guarda_corpo_01", "x": 9.55, "z": 106.0, "g": 90},
	{"a": "guarda_corpo_02", "x": 9.55, "z": 110.0, "g": 90},
	{"a": "guarda_corpo_01", "x": 9.55, "z": 114.0, "g": 90},
	{"a": "guarda_corpo_02", "x": 9.55, "z": 118.0, "g": 90},
	{"a": "guarda_corpo_01", "x": 9.55, "z": 122.0, "g": 90},
	{"a": "guarda_corpo_02", "x": 9.55, "z": 126.0, "g": 90},
	# OS ÚLTIMOS OITO METROS NÃO TÊM GUARDA-CORPO: de z 128 a 136 a ponte já está em cima da margem, e
	# cerca onde não há queda só trava o passo. Quem impede de cair dali em diante é a Barreira do
	# terreno, que segue o lábio do fosso (tests/terreno_castelo_test.gd confere).

	# --- O que se atravessa. Rala de propósito: 36 m com quinze coisas é menos por metro do que
	# antes. Lidas de sul (onde se nasce) para norte (o portão), contam a mesma sequência.
	{"a": "gaiola_01", "x": -7.6, "z": 130.5, "g": 24},        # marco: a primeira silhueta do jogo
	{"a": "pedra_01", "x": 6.4, "z": 128.2, "g": 0},
	{"a": "estaca_01", "x": -5.2, "z": 126.2, "g": 15, "t": 6},
	{"a": "tabuas_01", "x": 7.2, "z": 123.5, "g": 34},
	{"a": "fragmento_02", "x": -8.2, "z": 121.8, "g": 50},
	{"a": "carroca_tombada", "x": 1.8, "z": 119.0, "g": 68},   # alguém tentou sair e não saiu
	{"a": "roda_01", "x": 4.4, "z": 117.2, "g": 12},
	{"a": "estaca_01", "x": 5.6, "z": 115.0, "g": -40, "t": -9},
	{"a": "pedra_05", "x": -8.0, "z": 112.4, "g": 80},
	{"a": "entulho_03", "x": 7.6, "z": 110.0, "g": 20},
	{"a": "estaca_01", "x": -6.0, "z": 108.2, "g": 70, "t": 4},
	{"a": "barricada_01", "x": -3.6, "z": 105.6, "g": 104},    # o posto já foi vencido
	{"a": "pedra_03", "x": -8.4, "z": 104.0, "g": 10},
	{"a": "arbusto_seco_02", "x": 8.2, "z": 103.0, "g": 30},
	{"a": "fragmento_03", "x": 2.6, "z": 102.8, "g": 0},

	# ===== BARBACÃ (x -12..12, z 84..100; portas em x -3..3 nas duas pontas) =================
	# Apertada de propósito: é o contraste com ela que faz o pátio respirar logo depois.
	{"a": "pilha_caixotes", "x": -9.6, "z": 92.5, "g": 12},
	{"a": "caixote_01", "x": -9.0, "z": 90.9, "g": 40},
	{"a": "barril_01", "x": -10.0, "z": 94.3, "g": 0},
	{"a": "barril_02", "x": 9.8, "z": 93.0, "g": 25},
	{"a": "barril_tombado", "x": 9.2, "z": 91.0, "g": 70},
	{"a": "caixote_02", "x": 10.0, "z": 94.8, "g": 15},
	{"a": "barricada_01", "x": -3.4, "z": 93.6, "g": 14},      # estreita a passagem por um lado só
	{"a": "estaca_01", "x": -10.3, "z": 87.2, "g": 10, "t": 17, "y": -0.12},   # encostada na parede
	{"a": "viga_01", "x": 5.4, "z": 86.3, "g": 118},           # desabou do teto que não se vê
	{"a": "tabuas_01", "x": -6.2, "z": 85.9, "g": 55},
	{"a": "entulho_01", "x": 6.1, "z": 85.8, "g": 35},
	{"a": "entulho_03", "x": -7.0, "z": 97.5, "g": 70},
	{"a": "fragmento_01", "x": -5.4, "z": 96.9, "g": 25},
	{"a": "pedra_02", "x": 7.4, "z": 97.8, "g": 0},

	# ===== PÁTIO DE ENTRADA (x -24..24, z 52..84; saídas S, O, L e N) =======================
	# Primeiro espaço grande e primeiro ENTRONCAMENTO: precisa de marco e de setas.
	{"a": "arvore_morta_01", "x": -13.5, "z": 73.0, "g": 25},  # marco: passa da muralha, vê-se de fora
	{"a": "toco_01", "x": -16.8, "z": 68.8, "g": 60},
	{"a": "pelourinho_01", "x": 3.0, "z": 69.6, "g": 115},
	{"a": "poco_01", "x": -17.0, "z": 58.6, "g": 20},
	{"a": "pira_01", "x": 12.9, "z": 77.1, "g": 0},
	{"a": "carroca_01", "x": 17.4, "z": 64.0, "g": 96},        # aponta a saída leste (estábulos)
	{"a": "roda_01", "x": 19.8, "z": 67.1, "g": 22},
	{"a": "cerca_01", "x": 19.4, "z": 71.8, "g": 4},
	{"a": "cerca_02", "x": 19.2, "z": 74.4, "g": 9},
	{"a": "estrutura_danificada", "x": -8.4, "z": 80.6, "g": 184},
	{"a": "pilha_caixotes", "x": -20.3, "z": 78.0, "g": 20},
	{"a": "caixote_02", "x": -18.8, "z": 79.4, "g": 50},
	{"a": "barril_01", "x": -21.0, "z": 75.4, "g": 0},
	{"a": "barril_02", "x": 21.2, "z": 79.8, "g": 30},
	{"a": "caixote_01", "x": 20.0, "z": 78.5, "g": 10},
	{"a": "entulho_01", "x": 8.4, "z": 81.2, "g": 15},
	{"a": "entulho_02", "x": -16.0, "z": 81.1, "g": 60},
	{"a": "entulho_03", "x": 16.4, "z": 81.3, "g": 95},
	{"a": "rocha_02", "x": -21.4, "z": 62.0, "g": 40},
	{"a": "arbusto_seco_01", "x": -21.6, "z": 59.6, "g": 15},
	{"a": "arbusto_seco_02", "x": 21.6, "z": 54.6, "g": 50},
	{"a": "pedra_01", "x": -6.0, "z": 77.2, "g": 0},
	{"a": "pedra_03", "x": 9.1, "z": 60.2, "g": 30},
	{"a": "pedra_04", "x": 6.4, "z": 79.4, "g": 0},
	{"a": "pedra_05", "x": -10.4, "z": 57.6, "g": 70},
	{"a": "fragmento_02", "x": 14.1, "z": 70.2, "g": 45},
	{"a": "fragmento_03", "x": -3.6, "z": 62.1, "g": 0},

	# ===== VILA DOS CASEBRES (x -80..-24, z 44..92; entra a leste em z 65..71, sai ao norte em x -55..-49)
	# LABIRINTO: o vão norte fica a 41 m do vão leste em linha reta, e a vila não deixa ir reto. A
	# rota é Rua da Entrada -> Rua Torta (beco, para o sul) -> Rua de Baixo (para oeste) -> Largo da
	# Taverna (para o norte) -> em volta da taverna pelo oeste -> Beco do Muro -> vão norte.
	# O Pátio do Poço, a nordeste, é o beco sem saída: o caminho curto para o vão norte corria junto
	# à muralha e foi barricado. (A captura mostra que o vão em si NÃO se vê dali — fica atrás do
	# casebre do canto e da taverna. Quem conta a história é a barricada, não a vista.)
	# Casa ENCOSTADA na muralha deixa fresta: o beiral passa 0,2-0,5 m do colisor e a peça não pode
	# chegar a menos de 0,5 m da face da parede, então sobra 0,7-1,0 m — a cápsula passa, o olho lê
	# parede. Ou a casa fica a 2 m ou mais (viela) ou o vão leva tampão. tests/vila_test.gd confere.
	# --- Rua da Entrada: portas viradas para a rua
	{"a": "casebre_05", "x": -30.7, "z": 61.8, "g": 0},
	{"a": "casebre_03", "x": -39.4, "z": 61.4, "g": 3},
	{"a": "casebre_04", "x": -29.6, "z": 74.4, "g": 180},
	{"a": "casebre_01", "x": -37.9, "z": 75.0, "g": 182},
	# --- O BLOCO DO MEIO: a fileira que separa a entrada do largo, da muralha norte até a Rua de
	# Baixo. Sem nenhuma fresta: um vão aqui é o atalho que desmancha o labirinto.
	{"a": "barricada_01", "x": -46.3, "z": 46.6, "g": 90},     # o caminho curto, fechado
	# As juntas são apertadas de propósito (colisores a menos de 0,6 m ou sobrepostos): o colisor do
	# casebre com puxado é o casco das duas caixas e AFINA nas pontas, então a junta abre mais na
	# quina do que no meio. Foi por uma dessas, de 0,99 m, que a primeira versão vazava o largo.
	{"a": "casebre_04", "x": -46.0, "z": 50.8, "g": 90},
	{"a": "casebre_05", "x": -46.0, "z": 57.2, "g": 90},
	{"a": "palicada_01", "x": -46.0, "z": 62.16, "g": 90},     # vê-se o largo por cima e não se passa
	{"a": "casebre_01", "x": -46.0, "z": 67.1, "g": 90},
	{"a": "casebre_07", "x": -46.0, "z": 72.4, "g": 0},
	{"a": "casebre_03", "x": -49.0, "z": 76.5, "g": 180},
	# --- A TAVERNA, marco da vila: a única coisa de dois andares, encostada no bloco do meio. Fecha
	# o norte do largo e esconde atrás dela o vão norte — que fica a 6 m e não se vê.
	{"a": "taverna_01", "x": -53.3, "z": 54.5, "g": 0},
	# --- O OESTE: casas com viela de 2 m ou mais até a muralha. O Beco da Taverna (2,9 m) é o
	# caminho do largo até o Beco do Muro; a viela de trás é a volta longa, para quem foi cercado.
	{"a": "casebre_04", "x": -63.4, "z": 52.0, "g": 90},
	{"a": "casebre_02", "x": -74.0, "z": 55.5, "g": 0},
	{"a": "casebre_07", "x": -68.5, "z": 66.0, "g": 90},
	{"a": "casebre_03", "x": -74.5, "z": 73.5, "g": 270},
	# --- Sul do largo: a boca larga para a Rua de Baixo fica entre estas duas
	{"a": "casebre_05", "x": -62.0, "z": 76.5, "g": 0},
	# --- Rua de Baixo, lado sul: viela de 2 m ou mais entre as casas e a muralha
	{"a": "casebre_07", "x": -70.0, "z": 86.3, "g": 0},
	{"a": "casebre_02", "x": -58.5, "z": 86.8, "g": 180},
	# --- Os objetos. Poucos: as casas levaram o orçamento, e numa vila de inimigos fracos o chão
	# livre é onde a luta acontece. Cada um está onde conta alguma coisa.
	{"a": "carroca_01", "x": -38.6, "z": 70.2, "g": 209},      # o eixo aponta a boca da Rua Torta
	{"a": "poco_01", "x": -35.0, "z": 52.0, "g": 20},          # o fundo do beco sem saída
	{"a": "barril_02", "x": -32.6, "z": 50.6, "g": 35},
	{"a": "pira_01", "x": -36.0, "z": 84.5, "g": 15},          # o que se vê ao sair da Rua Torta

	# ===== O CAMPO DE FORA (z > 136, fora de todo setor; altura vem de TerrenoCastelo) ======
	# Não é um nível, é o fundo que impede o castelo de flutuar. Árvores longe da calçada e,
	# sobretudo, longe do lado +X/+Z de quem anda na ponte: ali elas ficariam ENTRE a câmera e o
	# jogador, e a ponte inteira seria vista por uma janela pontilhada aberta na copa.
	{"a": "arvore_morta_02", "x": -17.5, "z": 146.0, "g": 20},
	{"a": "arvore_retorcida_01", "x": -25.0, "z": 152.5, "g": 70},
	{"a": "arvore_morta_01", "x": -15.0, "z": 160.0, "g": 140},
	{"a": "arvore_morta_03", "x": -31.0, "z": 141.5, "g": 35},
	{"a": "arvore_retorcida_02", "x": -34.0, "z": 165.0, "g": 10},
	{"a": "toco_01", "x": -12.5, "z": 152.0, "g": 60},
	{"a": "toco_02", "x": -21.0, "z": 171.0, "g": 15},
	{"a": "arvore_morta_02", "x": 19.5, "z": 155.0, "g": 95},
	{"a": "arvore_morta_03", "x": 28.0, "z": 143.5, "g": 50},
	{"a": "arvore_retorcida_01", "x": 34.0, "z": 162.0, "g": 120},
	{"a": "arvore_morta_01", "x": 16.5, "z": 174.0, "g": 25},
	{"a": "arvore_morta_02", "x": -4.0, "z": 178.0, "g": 80},
	{"a": "arvore_retorcida_02", "x": 7.0, "z": 181.0, "g": 160},
	# A "grama": moita viva onde o chão ainda guarda água, seca onde não guarda. É o verde que
	# diz que isto é fora — a pedra do castelo não tem nenhum.
	{"a": "arbusto_01", "x": -12.4, "z": 140.5, "g": 0},
	{"a": "arbusto_02", "x": -13.8, "z": 143.0, "g": 40},
	{"a": "arbusto_01", "x": 12.9, "z": 141.5, "g": 70},
	{"a": "arbusto_02", "x": 14.4, "z": 147.0, "g": 20},
	{"a": "arbusto_seco_01", "x": -9.0, "z": 153.5, "g": 30},
	{"a": "arbusto_01", "x": 5.5, "z": 158.0, "g": 50},
	{"a": "arbusto_02", "x": -6.5, "z": 165.0, "g": 10},
	{"a": "arbusto_seco_02", "x": 10.5, "z": 168.5, "g": 90},
	{"a": "arbusto_01", "x": -20.0, "z": 157.0, "g": 0},
	{"a": "arbusto_02", "x": 23.0, "z": 150.0, "g": 60},
	{"a": "arbusto_seco_01", "x": 30.5, "z": 172.0, "g": 45},
	{"a": "arbusto_01", "x": -28.0, "z": 146.5, "g": 25},

	# ===== A FAIXA DEPOIS DO FOSSO (z < 100): o colarinho de terra do pé da muralha ==========
	# Pouca coisa, e só perto da entrada: mais ao norte a faixa estreita até sumir e não há onde pôr.
	{"a": "arbusto_seco_02", "x": 14.2, "z": 95.0, "g": 20},
	{"a": "arvore_morta_03", "x": 15.0, "z": 87.0, "g": 60},
	{"a": "arbusto_01", "x": -14.3, "z": 96.5, "g": 40},
	{"a": "arbusto_seco_01", "x": -15.2, "z": 87.4, "g": 75},
]


## Enche os setores. `por_nome` é o que CasteloBlockout.construir devolve.
static func construir(pai: Node3D, por_nome: Dictionary) -> void:
	var raiz := Node3D.new()
	raiz.name = "Cenario"
	pai.add_child(raiz)
	for b in BRASEIROS:
		var bp: Vector3 = b.p
		if CasteloMapa.CIDADELA:
			bp = CasteloMapa.remapear3(bp.x, bp.z, bp.y)
		Braseiro.por(raiz, bp, {"asset": b.get("asset", "braseiro_01"),
			"alcance": b.get("alcance", Braseiro.ALCANCE), "energia": b.get("energia", Braseiro.ENERGIA)})
	var faltando := {}
	for i in PECAS.size():
		if not _por(raiz, PECAS[i], i, por_nome):
			faltando[PECAS[i].a] = true
	if not faltando.is_empty():
		push_warning("CenarioCastelo: assets que não existem (rode tools/assar_assets.gd): %s"
			% ", ".join(faltando.keys()))


## Em que categoria mora cada asset. Fica numa tabela e não num scan de pasta porque o cenário
## tem que quebrar alto se alguém renomear uma peça, em vez de calar e deixar o buraco na cena.
static func _categoria(nome: String) -> String:
	for cat in CAT:
		if (CAT[cat] as Array).has(nome):
			return cat
	return ""


static func _por(raiz: Node3D, c: Dictionary, i: int, por_nome: Dictionary) -> bool:
	var cat := _categoria(String(c.a))
	if cat == "":
		return false
	var asset: AssetProc = BibliotecaProc.carregar(cat, String(c.a))
	if asset == null:
		return false
	# A altura vem do SETOR em que a peça caiu, não de um heightmap: no castelo há sala em cima de
	# sala, e `Terreno.altura_em` devolveria zero para todas.
	# Fora de todo setor a peça está no CAMPO, e aí quem manda na altura é o terreno externo.
	var s: Setor = Setor.em(por_nome.values(), float(c.x), float(c.z))
	var y: float = (s.altura_em(float(c.x), float(c.z)) if s != null
		else TerrenoCastelo.altura_em(float(c.x), float(c.z))) + float(c.get("y", 0.0))
	if CasteloMapa.CIDADELA:
		# a peça foi posta na planta antiga: vai para o mesmo lugar do setor de mesmo nome
		var novo := CasteloMapa.remapear3(float(c.x), float(c.z))
		c = c.duplicate()
		c.x = novo.x
		c.z = novo.z
		y = novo.y + float(c.get("y", 0.0))
	# Com janela: casa do lado +X/+Z de Aldric abre em pontilhado, como a parede.
	var visual := BibliotecaProc.instanciar(asset, true)
	# O nome começa por "Pedra" porque é o que a detecção de parede à frente do personagem procura.
	var nome := "Pedra_%s_%d" % [c.a, i]
	var giro := Basis(Vector3.UP, deg_to_rad(float(c.g))) * Basis(Vector3.FORWARD, deg_to_rad(float(c.get("t", 0.0))))
	if asset.colisor == null:
		visual.name = nome
		visual.transform = Transform3D(giro, Vector3(c.x, y, c.z))
		raiz.add_child(visual)
		return true
	var corpo := StaticBody3D.new()
	corpo.name = nome
	corpo.transform = Transform3D(giro, Vector3(c.x, y, c.z))
	raiz.add_child(corpo)
	corpo.add_child(visual)
	var col := CollisionShape3D.new()
	col.shape = asset.colisor
	corpo.add_child(col)
	return true
