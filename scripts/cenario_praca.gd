class_name CenarioPraca
extends RefCounted
## As tabelas de colocação da praça de Vaelmoor: posições FIXAS, escritas à mão, editáveis.
## Nada é sorteado em tempo de execução; CenarioProc só lê estes dicionários e instancia os
## arquivos de assets/proc/. Para mover ou trocar uma peça, mude a linha e rode o jogo.
##
## Campos: cat = pasta em assets/proc; a = nome do arquivo; x/z = metros no mundo; giro = graus em Y;
## escala (perto de 1); afundar = quanto a base desce abaixo do chão; pegada = raio (m) em que o chão
## é consultado para a peça não flutuar em declive (padrão: metade da peça, no máximo 2,5 m).
##
## Mapa: praça de 80 x 80 m, muros em +-40, portão no norte (0, -40), início do jogador em (0, 28).
## O corredor |x| < 2,5 entre o início e o portão fica livre (é por onde o jogador anda e sai).
## Fora do muro norte (z de -42 a -49) há chão até z = -50: ali fica a rua do bairro que se vê
## quando o portão abre. tests/cenario_test.gd confere que nada invade construção, ponto de jogo,
## corredor ou outra peça.

## Árvores, arbustos e tocos. As árvores grandes ficam nos cantos e junto aos muros: a silhueta
## fecha o horizonte sem atrapalhar o combate no meio da praça.
const VEGETACAO := [
	# Bosque morto do sudoeste, em volta do cemitério
	{"cat": "vegetacao", "a": "arvore_morta_01", "x": -31.5, "z": 12.0, "giro": 20, "escala": 1.0, "afundar": 0.1, "pegada": 0.8},
	{"cat": "vegetacao", "a": "arvore_retorcida_01", "x": -22.5, "z": 19.5, "giro": 160, "escala": 0.95, "afundar": 0.1, "pegada": 0.8},
	{"cat": "vegetacao", "a": "arvore_morta_03", "x": -33.0, "z": 26.5, "giro": 70, "escala": 1.0, "afundar": 0.1, "pegada": 0.8},
	{"cat": "vegetacao", "a": "toco_01", "x": -27.5, "z": 12.5, "giro": 30, "escala": 1.0, "afundar": 0.06, "pegada": 0.7},
	{"cat": "vegetacao", "a": "arbusto_seco_01", "x": -30.0, "z": 9.5, "giro": 0, "escala": 1.0, "afundar": 0.05, "pegada": 0.7},
	{"cat": "vegetacao", "a": "arbusto_02", "x": -34.5, "z": 18.5, "giro": 120, "escala": 1.0, "afundar": 0.05, "pegada": 0.6},
	# Bosque do sudeste (atrás da casa de (24, 10))
	{"cat": "vegetacao", "a": "arvore_viva_01", "x": 23.0, "z": 30.0, "giro": 0, "escala": 1.0, "afundar": 0.1, "pegada": 0.8},
	{"cat": "vegetacao", "a": "arvore_retorcida_02", "x": 29.5, "z": 25.5, "giro": 220, "escala": 0.95, "afundar": 0.1, "pegada": 0.8},
	{"cat": "vegetacao", "a": "arvore_viva_02", "x": 35.0, "z": 31.5, "giro": 90, "escala": 1.0, "afundar": 0.1, "pegada": 0.8},
	{"cat": "vegetacao", "a": "arvore_morta_02", "x": 20.0, "z": 35.0, "giro": 140, "escala": 1.0, "afundar": 0.1, "pegada": 0.8},
	{"cat": "vegetacao", "a": "arbusto_01", "x": 27.0, "z": 34.5, "giro": 40, "escala": 1.0, "afundar": 0.05, "pegada": 0.6},
	{"cat": "vegetacao", "a": "toco_02", "x": 31.0, "z": 20.0, "giro": 200, "escala": 1.0, "afundar": 0.06, "pegada": 0.7},
	# Muro oeste
	{"cat": "vegetacao", "a": "arvore_morta_01", "x": -32.5, "z": -13.0, "giro": 250, "escala": 1.0, "afundar": 0.1, "pegada": 0.8},
	{"cat": "vegetacao", "a": "arvore_retorcida_01", "x": -31.0, "z": -27.5, "giro": 40, "escala": 0.9, "afundar": 0.1, "pegada": 0.8},
	{"cat": "vegetacao", "a": "arbusto_seco_02", "x": -34.0, "z": -22.0, "giro": 300, "escala": 1.0, "afundar": 0.05, "pegada": 0.7},
	{"cat": "vegetacao", "a": "arbusto_02", "x": -29.0, "z": -34.0, "giro": 15, "escala": 1.0, "afundar": 0.05, "pegada": 0.6},
	# Sul, perto do início: uma árvore viva e arbustos (o jogador começa à sombra dela)
	{"cat": "vegetacao", "a": "arvore_viva_02", "x": 9.5, "z": 31.5, "giro": 60, "escala": 1.0, "afundar": 0.1, "pegada": 0.8},
	{"cat": "vegetacao", "a": "arbusto_01", "x": 5.0, "z": 34.0, "giro": 180, "escala": 1.0, "afundar": 0.05, "pegada": 0.6},
	{"cat": "vegetacao", "a": "arbusto_seco_01", "x": -9.5, "z": 34.5, "giro": 90, "escala": 1.0, "afundar": 0.05, "pegada": 0.7},
	{"cat": "vegetacao", "a": "toco_01", "x": -13.5, "z": 29.0, "giro": 110, "escala": 1.0, "afundar": 0.06, "pegada": 0.7},
	# Norte, dentro do muro, nos cantos
	{"cat": "vegetacao", "a": "arvore_morta_03", "x": 31.0, "z": -34.0, "giro": 190, "escala": 0.95, "afundar": 0.1, "pegada": 0.8},
	{"cat": "vegetacao", "a": "arbusto_seco_02", "x": -16.5, "z": -34.0, "giro": 60, "escala": 1.0, "afundar": 0.05, "pegada": 0.7},
]

## Cemitério do sudoeste, aos pés da torre do sino: lápides tortas, túmulos, cerca caída e a
## árvore dos enforcados com a gaiola. É o canto que dá o tom do jogo.
const CEMITERIO := [
	{"cat": "vegetacao", "a": "arvore_enforcados", "x": -28.5, "z": 22.0, "giro": 30, "escala": 1.0, "afundar": 0.1, "pegada": 0.8},
	{"cat": "objetos", "a": "gaiola_01", "x": -25.0, "z": 25.5, "giro": 200, "escala": 1.0, "afundar": 0.05, "pegada": 0.6},
	{"cat": "objetos", "a": "lapide_01", "x": -31.0, "z": 16.5, "giro": 10, "escala": 1.0, "afundar": 0.08, "pegada": 0.4},
	{"cat": "objetos", "a": "lapide_02", "x": -29.0, "z": 15.0, "giro": 350, "escala": 1.0, "afundar": 0.08, "pegada": 0.4},
	{"cat": "objetos", "a": "lapide_03", "x": -32.5, "z": 19.0, "giro": 25, "escala": 1.0, "afundar": 0.08, "pegada": 0.4},
	{"cat": "objetos", "a": "lapide_04", "x": -30.0, "z": 20.5, "giro": 340, "escala": 1.0, "afundar": 0.08, "pegada": 0.4},
	{"cat": "objetos", "a": "lapide_02", "x": -26.5, "z": 17.0, "giro": 60, "escala": 0.9, "afundar": 0.08, "pegada": 0.4},
	{"cat": "objetos", "a": "lapide_01", "x": -34.0, "z": 23.5, "giro": 15, "escala": 1.0, "afundar": 0.08, "pegada": 0.4},
	{"cat": "objetos", "a": "tumulo_01", "x": -27.5, "z": 27.0, "giro": 100, "escala": 1.0, "afundar": 0.05, "pegada": 0.9},
	{"cat": "objetos", "a": "tumulo_02", "x": -33.5, "z": 29.5, "giro": 80, "escala": 1.0, "afundar": 0.05, "pegada": 0.9},
	{"cat": "objetos", "a": "cerca_01", "x": -24.0, "z": 13.0, "giro": 100, "escala": 1.0, "afundar": 0.05, "pegada": 0.9},
	{"cat": "objetos", "a": "cerca_02", "x": -24.3, "z": 16.0, "giro": 95, "escala": 1.0, "afundar": 0.05, "pegada": 1.1},
	{"cat": "objetos", "a": "estaca_01", "x": -22.0, "z": 24.0, "giro": 150, "escala": 1.0, "afundar": 0.06, "pegada": 0.5},
]

## Objetos de cidade: o que se acumula junto às casas, aos muros e nas esquinas.
const OBJETOS := [
	# Casa noroeste (-22, -20)
	{"cat": "objetos", "a": "carroca_tombada", "x": -16.5, "z": -23.5, "giro": 120, "escala": 1.0, "afundar": 0.05, "pegada": 1.1},
	{"cat": "objetos", "a": "roda_01", "x": -14.0, "z": -21.5, "giro": 40, "escala": 1.0, "afundar": 0.02, "pegada": 0.5},
	{"cat": "objetos", "a": "caixote_01", "x": -26.5, "z": -17.0, "giro": 20, "escala": 1.0, "afundar": 0.04, "pegada": 0.5},
	{"cat": "objetos", "a": "barril_02", "x": -25.5, "z": -15.6, "giro": 0, "escala": 1.0, "afundar": 0.04, "pegada": 0.5},
	# Casa oeste (-22, 4)
	{"cat": "objetos", "a": "tabuas_01", "x": -17.0, "z": 1.5, "giro": 70, "escala": 1.0, "afundar": 0.02, "pegada": 1.0},
	{"cat": "objetos", "a": "pilha_caixotes", "x": -26.5, "z": 7.5, "giro": 160, "escala": 1.0, "afundar": 0.04, "pegada": 0.8},
	{"cat": "objetos", "a": "viga_01", "x": -19.5, "z": 9.0, "giro": 25, "escala": 1.0, "afundar": 0.02, "pegada": 1.2},
	# Casa nordeste (22, -22) e casa leste (24, 10)
	{"cat": "objetos", "a": "carroca_01", "x": 17.0, "z": -27.5, "giro": 200, "escala": 1.0, "afundar": 0.05, "pegada": 1.3},
	{"cat": "objetos", "a": "barril_01", "x": 27.5, "z": -18.5, "giro": 0, "escala": 1.0, "afundar": 0.04, "pegada": 0.5},
	{"cat": "objetos", "a": "barril_tombado", "x": 28.6, "z": -17.2, "giro": 70, "escala": 1.0, "afundar": 0.04, "pegada": 0.6},
	{"cat": "objetos", "a": "caixote_02", "x": 19.5, "z": 14.5, "giro": 340, "escala": 1.0, "afundar": 0.04, "pegada": 0.5},
	{"cat": "objetos", "a": "poco_01", "x": 29.0, "z": 5.0, "giro": 30, "escala": 1.0, "afundar": 0.06, "pegada": 1.2},
	# Casas do norte (-6, -30) e (13, -31)
	{"cat": "objetos", "a": "barricada_01", "x": -10.5, "z": -27.5, "giro": 80, "escala": 1.0, "afundar": 0.05, "pegada": 1.1},
	{"cat": "objetos", "a": "palicada_01", "x": 8.5, "z": -28.5, "giro": 95, "escala": 1.0, "afundar": 0.05, "pegada": 1.0},
	{"cat": "objetos", "a": "estrutura_danificada", "x": 19.0, "z": -33.0, "giro": 150, "escala": 1.0, "afundar": 0.05, "pegada": 1.5},
	{"cat": "objetos", "a": "pira_01", "x": -21.0, "z": -31.5, "giro": 0, "escala": 1.0, "afundar": 0.04, "pegada": 0.9},
	# Praça central e caminho do portão: o que o jogador passa perto
	{"cat": "objetos", "a": "forca_01", "x": -7.5, "z": 24.0, "giro": 210, "escala": 1.0, "afundar": 0.06, "pegada": 0.9},
	{"cat": "objetos", "a": "pelourinho_01", "x": 11.0, "z": 20.5, "giro": 40, "escala": 1.0, "afundar": 0.06, "pegada": 0.6},
	{"cat": "objetos", "a": "gaiola_01", "x": 6.5, "z": -33.5, "giro": 120, "escala": 1.0, "afundar": 0.05, "pegada": 0.6},
	{"cat": "objetos", "a": "estaca_01", "x": -6.5, "z": -36.5, "giro": 20, "escala": 1.0, "afundar": 0.06, "pegada": 0.5},
	{"cat": "objetos", "a": "cerca_01", "x": 15.0, "z": 26.5, "giro": 10, "escala": 1.0, "afundar": 0.05, "pegada": 0.9},
	{"cat": "objetos", "a": "tabuas_01", "x": 24.0, "z": 35.0, "giro": 130, "escala": 1.0, "afundar": 0.02, "pegada": 1.0},
	{"cat": "objetos", "a": "viga_01", "x": -35.5, "z": 32.0, "giro": 80, "escala": 1.0, "afundar": 0.02, "pegada": 1.2},
]

## O bairro além do muro norte: a rua que aparece quando o portão abre. Fora dos muros (z de -42
## a -49), onde o chão ainda existe (a malha do Terreno vai até -50). O corredor |x| < 4 fica livre:
## é por ali que Aldric sai no fim do capítulo.
const BAIRRO := [
	{"cat": "casas", "a": "casa_estreita_01", "x": -27.0, "z": -45.5, "giro": 90, "escala": 1.0, "afundar": 0.12, "pegada": 2.6},
	{"cat": "casas", "a": "casebre_01", "x": -16.0, "z": -44.8, "giro": 4, "escala": 1.0, "afundar": 0.12, "pegada": 2.0},
	{"cat": "casas", "a": "casa_larga_01", "x": 14.5, "z": -45.6, "giro": 182, "escala": 1.0, "afundar": 0.12, "pegada": 2.6},
	{"cat": "casas", "a": "casa_torre_01", "x": 27.0, "z": -45.0, "giro": 175, "escala": 1.0, "afundar": 0.12, "pegada": 2.2},
	{"cat": "muralhas", "a": "torre_redonda_01", "x": -37.5, "z": -45.0, "giro": 0, "escala": 1.0, "afundar": 0.1, "pegada": 2.6},
	{"cat": "muralhas", "a": "muro_arruinado_01", "x": 37.0, "z": -45.0, "giro": 90, "escala": 1.0, "afundar": 0.1, "pegada": 1.4},
	{"cat": "vegetacao", "a": "arvore_morta_02", "x": -8.0, "z": -46.5, "giro": 40, "escala": 1.0, "afundar": 0.1, "pegada": 0.8},
	{"cat": "vegetacao", "a": "arvore_morta_01", "x": 7.5, "z": -47.0, "giro": 200, "escala": 1.0, "afundar": 0.1, "pegada": 0.8},
	{"cat": "objetos", "a": "carroca_01", "x": -21.0, "z": -42.5, "giro": 90, "escala": 1.0, "afundar": 0.05, "pegada": 1.3},
	{"cat": "objetos", "a": "pira_01", "x": 20.5, "z": -42.8, "giro": 0, "escala": 1.0, "afundar": 0.04, "pegada": 0.9},
]


## Todas as colocações desta praça, na ordem em que são montadas.
static func todas() -> Array:
	var r := []
	r.append_array(VEGETACAO)
	r.append_array(CEMITERIO)
	r.append_array(OBJETOS)
	r.append_array(BAIRRO)
	return r
