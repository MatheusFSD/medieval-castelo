extends SceneTree
## O terreno assado (arquivo) é idêntico ao calculado do zero, carrega bem mais rápido e o jogo
## percebe quando o arquivo está desatualizado.
##
## godot --headless --path . --script res://tests/assado_test.gd

var _frames := 0
var _main: Node
var _falhas := 0


func _initialize() -> void:
	_main = load("res://scenes/main.tscn").instantiate()
	root.add_child(_main)


func _checar(nome: String, condicao: bool, detalhe := "") -> void:
	print(("OK    " if condicao else "FALHA ") + nome + ("  " + detalhe if detalhe != "" else ""))
	if not condicao:
		_falhas += 1


func _construir(pai: Node3D, assinatura: String) -> Terreno:
	var t := Terreno.new()
	t.construir(pai, Callable(LevelBuilder, "ocupado"), Callable(LevelBuilder, "distancia_ocupada"), assinatura)
	return t


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 3:
		var jogo_t: Terreno = _main.praca["terreno"]
		var pai := Node3D.new()
		root.add_child(pai)
		_checar("o jogo carrega o terreno do arquivo assado", jogo_t.origem_dados == "arquivo", jogo_t.origem_dados)
		_checar("o arquivo assado existe e é pequeno (< 500 KB)", FileAccess.get_file_as_bytes(Terreno.ARQUIVO_ASSADO).size() < 500 * 1024,
			"%.0f KB" % (FileAccess.get_file_as_bytes(Terreno.ARQUIVO_ASSADO).size() / 1024.0))

		var assado := _construir(pai, LevelBuilder.assinatura())
		Terreno.forcar_geracao = true
		var gerado := _construir(pai, LevelBuilder.assinatura())
		Terreno.forcar_geracao = false
		_checar("lido do arquivo", assado.origem_dados == "arquivo")
		_checar("calculado do zero", gerado.origem_dados == "gerado")

		# O assado tem que ser BIT A BIT o mesmo que o calculado: se divergir, o arquivo está velho
		_checar("alturas idênticas", assado._alturas == gerado._alturas, "%d valores" % assado._alturas.size())
		_checar("planura idêntica", assado._planos == gerado._planos)
		_checar("limiares idênticos", assado.corte_grama == gerado.corte_grama and assado.corte_lama == gerado.corte_lama
			and assado.corte_relevo == gerado.corte_relevo)
		_checar("inclinação máxima idêntica", is_equal_approx(assado.inclinacao_max, gerado.inclinacao_max))
		_checar("mesma quantidade de tufos", assado.tufos == gerado.tufos, "%d" % assado.tufos)
		# A grama: compara os DADOS que o Terreno guarda (em --headless o renderizador é um dummy e o
		# `multimesh.buffer` volta vazio dos dois lados, o que faria esta checagem passar sem provar nada;
		# foi assim que o arquivo assado sem grama passou batido uma vez).
		var buf := assado._buffer_grama
		_checar("grama idêntica (transformações e cores)", buf == gerado._buffer_grama and buf.size() > 0)
		_checar("o buffer tem 16 floats por tufo", buf.size() == assado.tufos * Terreno.FLOATS_TUFO, "%d floats" % buf.size())
		var min_x := INF
		var max_x := -INF
		var min_z := INF
		var max_z := -INF
		var erro_y := 0.0
		var fora_do_verde := 0
		for i in assado.tufos:
			var b := i * Terreno.FLOATS_TUFO
			var x := buf[b + 3]
			var y := buf[b + 7]
			var z := buf[b + 11]
			min_x = minf(min_x, x)
			max_x = maxf(max_x, x)
			min_z = minf(min_z, z)
			max_z = maxf(max_z, z)
			erro_y = maxf(erro_y, absf(y - assado.altura(x, z)))
			if assado.grama_em(x, z) < assado.corte_grama:
				fora_do_verde += 1
		_checar("os tufos se espalham pelo mapa (não estão todos na origem)", max_x - min_x > 60.0 and max_z - min_z > 60.0,
			"x %.0f..%.0f  z %.0f..%.0f" % [min_x, max_x, min_z, max_z])
		_checar("cada tufo nasce sobre o chão (y = altura do terreno)", erro_y < 0.001, "erro máx %.5f m" % erro_y)
		_checar("cada tufo nasce na mancha verde", fora_do_verde == 0, "%d fora" % fora_do_verde)
		var no_arquivo := load(Terreno.ARQUIVO_ASSADO) as TerrenoAssado
		_checar("o arquivo em disco guarda os mesmos tufos", no_arquivo.grama_buffer == gerado._buffer_grama and no_arquivo.tufos == gerado.tufos)
		var soma := 0
		for b in assado.grama.get_children():
			soma += ((b as MultiMeshInstance3D).multimesh as MultiMesh).instance_count
		_checar("os blocos de grama montados somam um MultiMesh por tufo", soma == assado.tufos, "%d de %d" % [soma, assado.tufos])
		_checar("os cortes por bloco batem (assado == gerado)", assado._grama_cortes == gerado._grama_cortes and gerado._grama_cortes.size() > 1)
		_checar("o arquivo guarda os mesmos cortes", no_arquivo.grama_cortes == gerado._grama_cortes)

		# Mais rápido
		_checar("assado constrói pelo menos 3x mais rápido", assado.tempo_construcao_ms * 3 <= gerado.tempo_construcao_ms,
			"assado %d ms, gerado %d ms" % [assado.tempo_construcao_ms, gerado.tempo_construcao_ms])

		# Arquivo velho: uma construção diferente muda a assinatura e o jogo ignora o arquivo
		var velho := _construir(pai, "construcoes-diferentes")
		_checar("arquivo desatualizado é detectado (gera do zero)", velho.origem_dados == "gerado", velho.origem_dados)
		_checar("e o resultado do zero continua correto", velho._alturas == gerado._alturas)

		Terreno.atual = jogo_t
		print("RESULTADO: ", "APROVADO" if _falhas == 0 else "REPROVADO (%d falhas)" % _falhas)
		quit(0 if _falhas == 0 else 1)
	return false
