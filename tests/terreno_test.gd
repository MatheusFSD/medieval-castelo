extends SceneTree
## Terreno com Perlin noise: cobertura de grama e lama, folhas só onde devem, um único
## MultiMesh, geração determinística e a função de áreas ocupadas.
##
## godot --headless --path . --script res://tests/terreno_test.gd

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


func _fracao(img: Image, corte: float) -> float:
	var dados := img.get_data()
	var acima := 0
	for b in dados:
		if float(b) / 255.0 >= corte:
			acima += 1
	return float(acima) / dados.size()


func _process(_delta: float) -> bool:
	_frames += 1
	if _frames == 3:
		var t: Terreno = _main.praca["terreno"]
		_checar("terreno criado", t != null)
		var fg := _fracao(t.img_grama, t.corte_grama)
		var fl := _fracao(t.img_lama, t.corte_lama)
		_checar("grama cobre ~32 % do mapa", absf(fg - Terreno.COBERTURA_GRAMA) < 0.06, "%.1f %%" % (fg * 100.0))
		_checar("lama cobre ~9 % do mapa", absf(fl - Terreno.COBERTURA_LAMA) < 0.05, "%.1f %%" % (fl * 100.0))
		_checar("há folhas de grama (milhares, não zero nem exagero)", t.tufos > 1000 and t.tufos < 30000, "%d tufos" % t.tufos)

		# A grama é um MultiMesh por bloco de 16 m (o motor descarta os blocos fora da tela). Os blocos
		# somam um tufo por instância.
		var blocos_grama := _main.find_children("Grama_*", "MultiMeshInstance3D", true, false)
		_checar("a grama é dividida em blocos", blocos_grama.size() >= 4 and blocos_grama.size() <= 25, "%d blocos" % blocos_grama.size())
		var instancias := 0
		for b in blocos_grama:
			instancias += (b as MultiMeshInstance3D).multimesh.instance_count
		_checar("os blocos somam uma instância por tufo", instancias == t.tufos, "%d de %d" % [instancias, t.tufos])
		# As posições vêm do buffer que o Terreno guarda: em --headless o renderizador é um dummy e
		# get_instance_transform() devolve tudo na origem, o que fazia estas checagens passarem sem provar nada.
		var buf := t._buffer_grama
		_checar("o buffer tem 16 floats por tufo", buf.size() == t.tufos * Terreno.FLOATS_TUFO)

		var em_lama := 0
		var fora_do_verde := 0
		var em_construcao := 0
		var fora_dos_muros := 0
		var fora_do_chao := 0
		for i in t.tufos:
			var p := Vector3(buf[i * Terreno.FLOATS_TUFO + 3], buf[i * Terreno.FLOATS_TUFO + 7], buf[i * Terreno.FLOATS_TUFO + 11])
			if t.em_lama(p.x, p.z):
				em_lama += 1
			if t.grama_em(p.x, p.z) < t.corte_grama:
				fora_do_verde += 1
			if LevelBuilder.ocupado(p.x, p.z, 0.0):
				em_construcao += 1
			if absf(p.y - t.altura(p.x, p.z)) > 0.001:
				fora_do_chao += 1
			if absf(p.x) > Terreno.LIMITE or absf(p.z) > Terreno.LIMITE:
				fora_dos_muros += 1
		_checar("nenhuma folha dentro de poça de lama", em_lama == 0, "%d" % em_lama)
		_checar("nenhuma folha fora da mancha de grama", fora_do_verde == 0, "%d" % fora_do_verde)
		_checar("nenhuma folha dentro de casa, torre, poço, barril ou caixote", em_construcao == 0, "%d" % em_construcao)
		_checar("nenhuma folha fora dos muros", fora_dos_muros == 0, "%d" % fora_dos_muros)
		_checar("toda folha nasce na altura do relevo (não flutua nem afunda)", fora_do_chao == 0, "%d" % fora_do_chao)

		# Mesma semente, mesmo resultado
		var t2 := Terreno.new()
		t2.construir(Node3D.new(), Callable(LevelBuilder, "ocupado"))
		_checar("geração determinística (mesma semente, mesma grama)", t2.tufos == t.tufos, "%d vs %d" % [t.tufos, t2.tufos])

		# Áreas ocupadas
		_checar("centro da casa (24, 10) está ocupado", LevelBuilder.ocupado(24.0, 10.0))
		_checar("praça aberta (0, 0) está livre", not LevelBuilder.ocupado(0.0, 0.0))
		var th := 0.12     # casa girada em (-6, -30), 6 x 5
		var dentro := Vector2(-6.0 + 2.8 * cos(th) + 2.3 * sin(th), -30.0 - 2.8 * sin(th) + 2.3 * cos(th))
		var fora := Vector2(-6.0 + 3.8 * cos(th), -30.0 - 3.8 * sin(th))
		_checar("canto da casa girada conta como ocupado", LevelBuilder.ocupado(dentro.x, dentro.y, 0.0))
		_checar("ao lado da casa girada (a 1,3 m da parede) está livre", not LevelBuilder.ocupado(fora.x, fora.y, 0.0))

		var chao := _main.find_child("ChaoVisual", true, false)
		var blocos_chao: Array[Node] = chao.get_children() if chao else []
		_checar("o chão é dividido em blocos de 25 m (4 x 4)", blocos_chao.size() == 16, "%d blocos" % blocos_chao.size())
		var mat: ShaderMaterial = null
		var mesmo_material := true
		var uniao := AABB()
		for k in blocos_chao.size():
			var bm := (blocos_chao[k] as MeshInstance3D).mesh
			var m := bm.surface_get_material(0) as ShaderMaterial
			if k == 0:
				mat = m
				uniao = bm.get_aabb()
			else:
				mesmo_material = mesmo_material and m == mat
				uniao = uniao.merge(bm.get_aabb())
		_checar("todos os blocos do chão compartilham um material", mesmo_material)
		_checar("os blocos cobrem a malha inteira (100 x 100 m)", absf(uniao.size.x - Terreno.MALHA) < 0.01 and absf(uniao.size.z - Terreno.MALHA) < 0.01,
			"%.2f x %.2f" % [uniao.size.x, uniao.size.z])
		var emenda := 0.0
		for bj in 4:
			for bi in 3:   # cada bloco termina onde o da direita começa (sem fresta nem sobreposição)
				var esq := (blocos_chao[bj * 4 + bi] as MeshInstance3D).mesh.get_aabb()
				var dir := (blocos_chao[bj * 4 + bi + 1] as MeshInstance3D).mesh.get_aabb()
				emenda = maxf(emenda, absf(esq.end.x - dir.position.x))
		_checar("blocos vizinhos se encontram na borda", emenda < 0.001, "%.5f m" % emenda)
		_checar("o chão usa o shader do terreno", mat != null and mat.shader.resource_path.ends_with("terreno.gdshader"))
		_checar("o shader recebe os mesmos cortes da máscara", mat != null and is_equal_approx(mat.get_shader_parameter("corte_lama"), t.corte_lama))
		_checar("o chão antigo (colisão) continua existindo", _main.find_child("Chao", true, false) != null)
		print("RESULTADO: ", "APROVADO" if _falhas == 0 else "REPROVADO (%d falhas)" % _falhas)
		quit(0 if _falhas == 0 else 1)
	return false
