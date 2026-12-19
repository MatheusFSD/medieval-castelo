extends SceneTree
## Confere o grafo do castelo (CasteloMapa): todo vão tem par do outro lado, tudo é alcançável a
## partir da entrada, nenhum setor invade outro no mesmo nível e nenhuma rampa é íngreme demais.
##   godot --headless --path . --script res://tests/castelo_test.gd

const INCLINACAO_MAX := 0.6      # tangente (~31°): acima disso o personagem não sobe


func _initialize() -> void:
	var setores: Array = CasteloMapa.setores()
	var falhas := 0
	var portas := []
	for s in setores:
		for v in s.vaos:
			var p: Vector2
			match v.lado:
				"norte": p = Vector2(s.x + float(v.pos), s.z0())
				"sul": p = Vector2(s.x + float(v.pos), s.z1())
				"oeste": p = Vector2(s.x0(), s.z + float(v.pos))
				_: p = Vector2(s.x1(), s.z + float(v.pos))
			# a escada helicoidal (logico) não tem piso plano: a altura do vão vem no próprio vão
			var y: float = float(v.y) if s.logico and v.has("y") else s.altura_em(p.x, p.y)
			portas.append({"s": s, "v": v, "p": p, "y": y})

	# 1. Todo vão tem par
	var viz := {}
	for s in setores:
		viz[s.nome] = []
	var soltas := []
	for i in portas.size():
		var a: Dictionary = portas[i]
		var achou := false
		for j in portas.size():
			var b: Dictionary = portas[j]
			if i == j or a.s == b.s:
				continue
			if a.p.distance_to(b.p) < 1.6 and absf(a.y - b.y) < 0.8:
				achou = true
				if not viz[a.s.nome].has(b.s.nome):
					viz[a.s.nome].append(b.s.nome)
		# a ponta sul da ponte na cidadela é a CHEGADA: dá para a esplanada, não para outro setor
		if not achou and CasteloMapa.CIDADELA and a.s.nome == "ponte" and a.v.lado == "sul":
			achou = true
		if not achou:
			soltas.append("%s/%s em (%.0f, %.0f) y %.1f" % [a.s.nome, a.v.lado, a.p.x, a.p.y, a.y])
	falhas += _checar("todo vão tem par do outro lado", soltas.is_empty(), str(soltas))

	# 2. Tudo alcançável a partir da entrada
	var vistos := {"ponte": true}
	var fila := ["ponte"]
	while not fila.is_empty():
		for m in viz[fila.pop_front()]:
			if not vistos.has(m):
				vistos[m] = true
				fila.append(m)
	var ilhados := []
	for s in setores:
		if not vistos.has(s.nome):
			ilhados.append(s.nome)
	falhas += _checar("tudo alcançável a partir da ponte", ilhados.is_empty(), str(ilhados))

	# 3. Nenhum setor invade outro no mesmo nível (a menos de 3 m de altura entre eles)
	var invasoes := []
	for i in setores.size():
		for j in range(i + 1, setores.size()):
			var a: Setor = setores[i]
			var b: Setor = setores[j]
			var sx := minf(a.x1(), b.x1()) - maxf(a.x0(), b.x0())
			var sz := minf(a.z1(), b.z1()) - maxf(a.z0(), b.z0())
			if sx <= 0.5 or sz <= 0.5:
				continue
			var fa := a.faixa_y()
			var fb := b.faixa_y()
			if minf(fa.y, fb.y) - maxf(fa.x, fb.x) > -3.0:
				invasoes.append("%s x %s (%.0f x %.0f m)" % [a.nome, b.nome, sx, sz])
	falhas += _checar("nenhum setor invade outro no mesmo nível", invasoes.is_empty(), str(invasoes))

	# 4. Rampas subíveis
	var ingremes := []
	for s in setores:
		if s.rampa.is_empty():
			continue
		var vao: float = s.largura if s.rampa.eixo == "x" else s.profundidade
		var inc: float = absf(float(s.rampa.para) - s.piso) / vao
		if inc > INCLINACAO_MAX:
			ingremes.append("%s (%.0f%%)" % [s.nome, inc * 100.0])
	falhas += _checar("nenhuma rampa íngreme demais", ingremes.is_empty(), str(ingremes))

	# 5. Sentido das faces: uma parede com o lado de fora invertido some da tela (já aconteceu).
	# A referência é a BoxMesh do próprio motor, não uma convenção decorada.
	var bm := BoxMesh.new()
	var ab := bm.get_mesh_arrays()
	var cb_vence := _concordam(ab[Mesh.ARRAY_VERTEX], ab[Mesh.ARRAY_NORMAL], ab[Mesh.ARRAY_INDEX], true)
	var lote := CasteloBlockout.Lote.new()
	lote.caixa(Vector3.ZERO, Vector3(2, 2, 2), StandardMaterial3D.new(), Color.WHITE, -1.0)
	var raiz := Node3D.new()
	root.add_child(raiz)
	lote.construir(raiz, "Teste")
	var ar := ((raiz.get_node("VisualTeste") as MeshInstance3D).mesh as ArrayMesh).surface_get_arrays(0)
	var certos := _concordam(ar[Mesh.ARRAY_VERTEX], ar[Mesh.ARRAY_NORMAL], ar[Mesh.ARRAY_INDEX], cb_vence == 12)
	falhas += _checar("as faces das caixas apontam para fora (nada invisível de um lado)",
		certos == 12, "%d de 12" % certos)
	raiz.queue_free()

	# 6. As texturas têm que FECHAR nas extremidades: se a coluna da direita não combina com a da
	# esquerda, a emenda aparece como linha a cada ladrilho e denuncia a repetição. O critério é
	# comparar o salto na borda com o salto médio de dentro da imagem: numa textura contínua eles
	# são parecidos; numa quebrada, a borda salta muito mais.
	var quebradas := []
	for arq in [EstiloCastelo.caminho_mascara(), EstiloCastelo.caminho_colonia()]:
		if not ResourceLoader.exists(arq):
			continue
		var img: Image = (load(arq) as Texture2D).get_image()
		var r := _emenda(img)
		if r > 2.5:
			quebradas.append("%s (%.1fx)" % [arq.get_file(), r])
	falhas += _checar("as texturas fecham nas quatro bordas (ladrilham sem linha de emenda)",
		quebradas.is_empty(), str(quebradas))

	# Resumo do mapa, para o level design
	var abertos := 0
	var area := 0.0
	var caixa := Rect2(Vector2(setores[0].x0(), setores[0].z0()), Vector2.ZERO)
	for s in setores:
		if s.aberto:
			abertos += 1
		area += s.largura * s.profundidade
		caixa = caixa.expand(Vector2(s.x0(), s.z0())).expand(Vector2(s.x1(), s.z1()))
	print("      %d setores (%d ao ar livre), %.0f m2 de chão, mapa de %.0f x %.0f m" % [
		setores.size(), abertos, area, caixa.size.x, caixa.size.y])
	print("RESULTADO: ", "APROVADO" if falhas == 0 else "REPROVADO (%d falhas)" % falhas)
	quit(1 if falhas > 0 else 0)


## Quantas vezes o salto de cor na BORDA é maior que o salto médio dentro da imagem.
## 1.0 = a borda é tão suave quanto o resto (perfeitamente ladrilhável).
func _emenda(img: Image) -> float:
	var l := img.get_width()
	var a := img.get_height()
	var borda := 0.0
	var dentro := 0.0
	for y in a:
		borda += _dif(img.get_pixel(l - 1, y), img.get_pixel(0, y))
		dentro += _dif(img.get_pixel(l / 2 - 1, y), img.get_pixel(l / 2, y))
	for x in l:
		borda += _dif(img.get_pixel(x, a - 1), img.get_pixel(x, 0))
		dentro += _dif(img.get_pixel(x, a / 2 - 1), img.get_pixel(x, a / 2))
	return borda / maxf(dentro, 0.0001)


func _dif(a: Color, b: Color) -> float:
	return absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b)


## Quantos triângulos têm a normal gravada de acordo com o sentido dos vértices.
func _concordam(v: PackedVector3Array, n: PackedVector3Array, idx, usa_cb: bool) -> int:
	var k := 0
	for t in range(0, idx.size(), 3):
		var p0: Vector3 = v[idx[t]]
		var p1: Vector3 = v[idx[t + 1]]
		var p2: Vector3 = v[idx[t + 2]]
		var cruz := (p2 - p0).cross(p1 - p0) if usa_cb else (p1 - p0).cross(p2 - p0)
		if cruz.normalized().dot(n[idx[t]]) > 0.5:
			k += 1
	return k


func _checar(nome: String, ok: bool, detalhe := "") -> int:
	print(("OK    " if ok else "FALHA ") + nome + ("  " + detalhe if detalhe != "" else ""))
	return 0 if ok else 1
