extends SceneTree
## Calcula o terreno do zero e grava o resultado em assets/terreno/praca.res, para o jogo só LER
## o arquivo em vez de recalcular tudo a cada carregamento (no navegador, o que mais pesava).
##
## Rode de novo sempre que mudar uma semente, constante do Terreno ou construção do nível:
##   godot --headless --path . --script res://tools/assar_terreno.gd
## (se esquecer, o jogo percebe pelo hash, avisa e gera do zero: fica lento, mas correto)

func _initialize() -> void:
	Terreno.forcar_geracao = true
	var pai := Node3D.new()
	root.add_child(pai)
	var praca := LevelBuilder.construir(pai)
	var terreno: Terreno = praca["terreno"]
	print("Terreno gerado em %d ms (grade %dx%d, %d tufos de grama)" % [terreno.tempo_construcao_ms, terreno._n, terreno._n, terreno.tufos])
	var erro := terreno.assar(Terreno.ARQUIVO_ASSADO)
	if erro != OK:
		push_error("Falha ao gravar " + Terreno.ARQUIVO_ASSADO + " (erro %d)" % erro)
		quit(1)
		return
	var tamanho := FileAccess.get_file_as_bytes(Terreno.ARQUIVO_ASSADO).size()
	print("Gravado %s  (%.0f KB)  assinatura %s..." % [Terreno.ARQUIVO_ASSADO, tamanho / 1024.0, terreno.assinatura.left(12)])
	quit(0)
