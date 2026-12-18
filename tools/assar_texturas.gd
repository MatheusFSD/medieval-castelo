extends SceneTree
## Gera as poucas imagens que o castelo ainda carrega, em assets/proc/texturas/*.png.
##   godot --headless --path . --script res://tools/assar_texturas.gd
## Depois rode --import uma vez, para o Godot reconhecer os PNG novos.
##
## Isto já assou 92 texturas de superfície — tijolo, silhar, rocha, reboco, lajota, terra, quatro
## variantes de cada. Nenhuma é mais usada: pedra, calçamento e terra batida passaram a ser
## GERADOS no shader, em coordenadas do mundo (ver shaders/castelo.gdshader). Sobraram três coisas,
## e nenhuma delas é textura de superfície:
##   mascara   ruído de frequência bem baixa: diz em que parte do castelo o ar é pesado
##   colonia   o desenho do musgo, de reação-difusão (ver ReacaoDifusao)
##   sangue    manchas soltas, que vão em quadrado avulso e não na parede


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(EstiloCastelo.PASTA)
	var total := 0
	var t0 := Time.get_ticks_msec()
	_mascara()
	_colonia()
	total += 2
	for k in range(1, EstiloCastelo.DECALQUES + 1):
		var forma: Dictionary = EstiloCastelo.DECALQUE[k - 1]
		var d := TexturaSujeira.decalque({"tam": 128, "seed": 400 + k * 17,
			"tipo": forma.tipo, "cor": EstiloCastelo.SANGUE})
		d.save_png(ProjectSettings.globalize_path("%s/sangue_%d.png" % [EstiloCastelo.PASTA, k]))
		total += 1
	print("decalque     sangue   %d manchas: poça, arrasto e escorrido de parede" % EstiloCastelo.DECALQUES)
	print("\n%d imagens em %s  (%.1f s)" % [total, EstiloCastelo.PASTA, (Time.get_ticks_msec() - t0) / 1000.0])
	quit(0)


## A colônia de musgo. Não é ruído: é reação-difusão (Gray-Scott), que é o modelo de como colônia
## cresce de verdade — nasce num ponto, come o que tem em volta, esbarra na vizinha e para. Sai
## ladrilhável de nascença, porque a difusão dá a volta pelas bordas.
func _colonia() -> void:
	var tam := 160
	var t0 := Time.get_ticks_msec()
	var v := ReacaoDifusao.gerar("liquen", tam, 3000, 20250)
	var img := Image.create_empty(tam, tam, false, Image.FORMAT_L8)
	for y in tam:
		for x in tam:
			var g: float = v[y * tam + x]
			img.set_pixel(x, y, Color(g, g, g))
	img.save_png(ProjectSettings.globalize_path(EstiloCastelo.caminho_colonia()))
	print("colonia      musgo    reacao-difusao %dx%d, 3000 passos (%.1f s)" % [
		tam, tam, (Time.get_ticks_msec() - t0) / 1000.0])


## A máscara que o shader usa para misturar duas variantes: ruído largo, uma só para o castelo todo.
func _mascara() -> void:
	var tam := 256
	var dados := TexturaProc.ruido(4242, 0.011, 3, tam)
	var img := Image.create_empty(tam, tam, false, Image.FORMAT_L8)
	for y in tam:
		for x in tam:
			var g := TexturaProc.em(dados, x, y, tam)
			img.set_pixel(x, y, Color(g, g, g))
	img.save_png(ProjectSettings.globalize_path(EstiloCastelo.caminho_mascara()))
