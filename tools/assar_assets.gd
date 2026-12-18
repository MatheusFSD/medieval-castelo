extends SceneTree
## Assa a biblioteca de assets procedurais que o jogo usa (árvores, objetos, casas e muralhas).
##   godot --headless --path . --script res://tools/assar_assets.gd
## Grava assets/proc/<categoria>/<nome>.res; o jogo só LÊ esses arquivos (nada é gerado em
## tempo de execução). As pedras têm a sua própria ferramenta: tools/assar_pedras.gd.
##
## A TABELA abaixo é a lista de variantes aprovadas: cada linha é {nome, predefinição, mudanças}.
## Para trocar uma variante, mude a seed ou um parâmetro aqui e rode de novo. Para experimentar
## antes, use o visualizador (tools/visualizador_assets.tscn), que salva com o mesmo formato.

const GERADORES := {
	"vegetacao": "res://scripts/proc/gerador_arvore.gd",
	"objetos": "res://scripts/proc/gerador_objeto.gd",
	"casas": "res://scripts/proc/gerador_casa.gd",
	"muralhas": "res://scripts/proc/gerador_muralha.gd",
}

## categoria -> [[nome do arquivo, predefinição, {parâmetros trocados}], ...]
const TABELA := {
	"vegetacao": [
		["arvore_morta_01", "arvore_morta", {"seed": 4, "altura": 6.4}],
		["arvore_morta_02", "arvore_morta", {"seed": 19, "altura": 7.2, "inclinacao": 0.22}],
		["arvore_morta_03", "arvore_morta", {"seed": 33, "altura": 5.6}],
		["arvore_retorcida_01", "arvore_retorcida", {"seed": 7, "altura": 5.8}],
		["arvore_retorcida_02", "arvore_retorcida", {"seed": 52, "altura": 6.6, "torcao": 0.8}],
		["arvore_viva_01", "arvore_saudavel", {"seed": 11, "altura": 7.0}],
		["arvore_viva_02", "arvore_saudavel", {"seed": 28, "altura": 6.2, "copa": 0.8}],
		["arvore_enforcados", "arvore_enforcados", {"seed": 13, "altura": 6.0}],
		["arbusto_01", "arbusto", {"seed": 3}],
		["arbusto_02", "arbusto", {"seed": 21}],
		["arbusto_seco_01", "arbusto_seco", {"seed": 9}],
		["arbusto_seco_02", "arbusto_seco", {"seed": 44}],
		["toco_01", "toco", {"seed": 5}],
		["toco_02", "toco", {"seed": 17}],
	],
	"objetos": [
		["barril_01", "barril", {"seed": 2}],
		["barril_02", "barril", {"seed": 23, "desgaste": 0.7}],
		["barril_tombado", "barril", {"seed": 41, "desgaste": 0.9}],
		["caixote_01", "caixote", {"seed": 6}],
		["caixote_02", "caixote", {"seed": 31, "desgaste": 0.6}],
		["pilha_caixotes", "pilha_caixotes", {"seed": 14}],
		["cerca_01", "cerca", {"seed": 8}],
		["cerca_02", "cerca", {"seed": 27, "desgaste": 0.7}],
		# Guarda-corpo da ponte: três variantes para a fileira não parecer um carimbo. A _03 é a que
		# tem o rombo; use pouco, uma ou duas na ponte inteira, senão o buraco vira padrão.
		["guarda_corpo_01", "guarda_corpo", {"seed": 3}],
		["guarda_corpo_02", "guarda_corpo", {"seed": 44, "desgaste": 0.55}],
		["guarda_corpo_03", "guarda_corpo", {"seed": 61, "desgaste": 0.9, "irregularidade": 0.55}],
		["barricada_01", "barricada", {"seed": 12}],
		["palicada_01", "palicada", {"seed": 35}],
		["carroca_01", "carroca", {"seed": 10}],
		["carroca_tombada", "carroca", {"seed": 48, "desgaste": 0.85}],
		["roda_01", "roda", {"seed": 16}],
		["poco_01", "poco", {"seed": 22}],
		["tabuas_01", "tabuas", {"seed": 18}],
		["viga_01", "viga", {"seed": 25}],
		["lapide_01", "lapide", {"seed": 1}],
		["lapide_02", "lapide", {"seed": 29}],
		["lapide_03", "lapide", {"seed": 37}],
		["lapide_04", "lapide", {"seed": 53}],
		["tumulo_01", "tumulo", {"seed": 15}],
		["tumulo_02", "tumulo", {"seed": 39}],
		["estrutura_danificada", "estrutura_danificada", {"seed": 20}],
		["forca_01", "forca", {"seed": 3}],
		["gaiola_01", "gaiola", {"seed": 7}],
		["estaca_01", "estaca", {"seed": 11}],
		["pelourinho_01", "pelourinho", {"seed": 26}],
		["pira_01", "pira", {"seed": 30}],
		["braseiro_01", "braseiro", {"seed": 4}],
		["braseiro_02", "braseiro", {"seed": 19, "desgaste": 0.7}],
		["braseiro_apagado", "braseiro", {"seed": 33, "desgaste": 0.95, "complexidade": 1}],
	],
	"casas": [
		["casebre_01", "casebre", {"seed": 2}],
		["casa_estreita_01", "casa_estreita", {"seed": 5}],
		["casa_larga_01", "casa_larga", {"seed": 9}],
		["casa_em_L_01", "casa_em_L", {"seed": 14}],
		["casa_com_anexo_01", "casa_com_anexo", {"seed": 21}],
		["casa_torre_01", "casa_torre", {"seed": 6}],
		["casa_abandonada_01", "casa_abandonada", {"seed": 17}],
		["ruina_01", "ruina", {"seed": 4}],
		["ruina_02", "ruina", {"seed": 33}],
		["capela_01", "capela", {"seed": 8}],
		# A VILA DOS CASEBRES. No casebre a seed sorteia o telhado e o puxado, então cada seed abaixo
		# foi escolhida pela forma (varredura de 40), e a paleta trocada é o que separa duas vizinhas
		# de mesma forma. Desgaste fica em 0,4 (o da predefinição): é ele que paga os triângulos —
		# o mesmo casebre sai com 388 tris a 0,1 e com 865 a 0,8.
		["casebre_02", "casebre", {"seed": 8, "paleta": "cinza_umido"}],        # meia-água, 290
		["casebre_03", "casebre", {"seed": 14, "paleta": "esverdeada"}],        # duas águas, 356
		["casebre_04", "casebre", {"seed": 6, "paleta": "enegrecida"}],         # quatro águas, 332
		["casebre_05", "casebre", {"seed": 22}],                                # meia-água + puxado: 7 m de parede de beco
		["casebre_06", "casebre", {"seed": 27, "paleta": "cinza_umido"}],       # duas águas + puxado para trás
		# quatro águas, 328. Era "esverdeada", e no fim do bloco do meio ficava colado no casebre_03,
		# também verde: duas casas da mesma cor encostadas leem como uma só, comprida.
		["casebre_07", "casebre", {"seed": 39, "paleta": "cinza_umido"}],
		# O marco da vila: a única coisa de dois andares e telhado de mansarda no setor.
		["taverna_01", "taverna", {"seed": 1}],
	],
	"muralhas": [
		["muro_reto_01", "muro_reto", {"seed": 3}],
		["muro_arruinado_01", "muro_arruinado", {"seed": 12}],
		["torre_redonda_01", "torre_redonda", {"seed": 5}],
		["torre_quadrada_01", "torre_quadrada", {"seed": 18}],
		["portao_01", "portao_com_grade", {"seed": 7}],
	],
}


func _initialize() -> void:
	var total := 0
	var falhas := 0
	for categoria in TABELA:
		var gerador = load(GERADORES[categoria])
		var pre: Dictionary = gerador.predefinicoes()
		for linha in TABELA[categoria]:
			var nome: String = linha[0]
			if not pre.has(linha[1]):
				push_error("predefinição '%s' não existe em %s" % [linha[1], categoria])
				falhas += 1
				continue
			var p: Dictionary = (pre[linha[1]] as Dictionary).duplicate(true)
			for k in (linha[2] as Dictionary):
				p[k] = linha[2][k]
			var inicio := Time.get_ticks_msec()
			var r: Dictionary = gerador.gerar_completo(p)
			var erro: Error = BibliotecaProc.salvar(categoria, nome, categoria, p, r.malha, r.get("colisor"))
			if erro != OK:
				push_error("falha ao salvar %s/%s (erro %d)" % [categoria, nome, erro])
				falhas += 1
				continue
			total += 1
			var caixa: AABB = (r.malha as ArrayMesh).get_aabb()
			print("%-12s %-22s %5d tris  %.1f x %.1f x %.1f m  %s  (%d ms)" % [categoria, nome,
				BibliotecaProc.triangulos(r.malha), caixa.size.x, caixa.size.y, caixa.size.z,
				"colisor" if r.get("colisor") != null else "sem colisor", Time.get_ticks_msec() - inicio])
	print("\n%d assets gravados em assets/proc/, %d falhas" % [total, falhas])
	quit(1 if falhas > 0 else 0)
