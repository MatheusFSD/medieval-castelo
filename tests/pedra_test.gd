extends SceneTree
## Gerador procedural de pedras: determinismo, seeds que mudam a forma de verdade, malha sem faces
## degeneradas nem invertidas, base no chão, dimensões, orçamento de triângulos, cada parâmetro
## altera a malha, colisor, ida e volta de salvar/carregar e tempo de geração.
##
## godot --headless --path . --script res://tests/pedra_test.gd

const SEEDS := 20
const ORCAMENTO := {"pedra_pequena": 80, "rocha_grande": 320, "entulho": 600, "fragmento_construcao": 160}
const TEMP := "user://proc_teste"

var _falhas := 0
var _checagens := 0


func _checar(nome: String, condicao: bool, detalhe := "") -> void:
	_checagens += 1
	print(("OK    " if condicao else "FALHA ") + nome + ("  " + detalhe if detalhe != "" else ""))
	if not condicao:
		_falhas += 1


func _initialize() -> void:
	_convencao_das_faces()
	_primitivas()
	_validador_enxerga_defeitos()
	var pre := GeradorPedra.predefinicoes()
	_esquema(pre)
	for nome in pre:
		_preset(nome, pre[nome])
	_parametros(pre)
	_colisores(pre)
	_biblioteca(pre)
	print("RESULTADO: ", "APROVADO" if _falhas == 0 else "REPROVADO (%d falhas)" % _falhas, "  (%d checagens)" % _checagens)
	quit(0 if _falhas == 0 else 1)


func _com(p: Dictionary, mudancas: Dictionary) -> Dictionary:
	var q := p.duplicate()
	q.merge(mudancas, true)
	return q


func _vertices(m: ArrayMesh) -> PackedVector3Array:
	return m.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]


## O que a malha enxerga do lado de fora: extensão horizontal máxima em 8 setores de azimute e em
## 5 faixas de altura, mais a fração do volume da caixa. Duas silhuetas iguais dariam o mesmo vetor.
func _silhueta(m: ArrayMesh) -> PackedFloat32Array:
	var vs := _vertices(m)
	var caixa := m.get_aabb()
	var c := caixa.get_center()
	var d := PackedFloat32Array()
	d.resize(13)
	var escala := maxf(caixa.size.x, maxf(caixa.size.y, caixa.size.z)) * 0.5
	for v in vs:
		var h := Vector2(v.x - c.x, v.z - c.z)
		var setor := int(fposmod(h.angle(), TAU) / TAU * 8.0) % 8
		d[setor] = maxf(d[setor], h.length() / escala)
		var faixa := clampi(int((v.y - caixa.position.y) / maxf(caixa.size.y, 1e-6) * 5.0), 0, 4)
		d[8 + faixa] = maxf(d[8 + faixa], h.length() / escala)
	return d


func _distancia(a: PackedFloat32Array, b: PackedFloat32Array) -> float:
	var s := 0.0
	for k in a.size():
		s += absf(a[k] - b[k])
	return s / a.size()


# ---------------------------------------------------------------------------------------------

## O motor é a referência: caixa e esfera do próprio Godot têm que sair "para fora" e com volume
## positivo na convenção de `validar`. Se isto falhar, o resto dos testes de faces não vale nada.
func _convencao_das_faces() -> void:
	for par in [["BoxMesh", BoxMesh.new()], ["SphereMesh", SphereMesh.new()]]:
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, (par[1] as Mesh).get_mesh_arrays())
		var v := MalhaProc.validar(am)
		_checar("convenção horária: %s do motor sai para fora" % par[0], v.para_dentro == 0 and v.dobradas == 0 and v.normal_incoerente == 0 and v.volume > 0.0,
			"volume %.3f" % v.volume)


func _primitivas() -> void:
	for n in 3:
		var ico := MalhaProc.para_array_mesh(MalhaProc.icosfera(n))
		var v := MalhaProc.validar(ico)
		_checar("icosfera %d subdivisões: %d triângulos, fechada e para fora" % [n, 20 * int(pow(4, n))],
			v.triangulos == 20 * int(pow(4, n)) and v.degenerados == 0 and v.para_dentro == 0 and v.volume > 0.0)
		var cubo := MalhaProc.validar(MalhaProc.para_array_mesh(MalhaProc.cubo(n + 1)))
		_checar("cubo %d divisões: %d triângulos, volume 1, para fora" % [n + 1, 12 * (n + 1) * (n + 1)],
			cubo.triangulos == 12 * (n + 1) * (n + 1) and cubo.para_dentro == 0 and absf(cubo.volume - 1.0) < 1e-4)
	var planos: Array[Plane] = [Plane(Vector3.RIGHT, 1), Plane(Vector3.LEFT, 1), Plane(Vector3.UP, 1), Plane(Vector3.DOWN, 1),
		Plane(Vector3.BACK, 1), Plane(Vector3.FORWARD, 1)]
	var pol := MalhaProc.validar(MalhaProc.para_array_mesh(MalhaProc.poliedro(planos)))
	_checar("poliedro de 6 planos é um cubo 2x2x2 (12 triângulos, volume 8)", pol.triangulos == 12 and absf(pol.volume - 8.0) < 1e-3 and pol.para_dentro == 0)


## O validador também tem que ENXERGAR os defeitos: uma malha de propósito errada tem que ser reprovada.
func _validador_enxerga_defeitos() -> void:
	var ico := MalhaProc.icosfera(2)
	var v_ok := MalhaProc.validar(MalhaProc.para_array_mesh(ico))
	var virada := ico.copiar()
	for k in range(0, virada.i.size(), 3):
		var t: int = virada.i[k + 1]
		virada.i[k + 1] = virada.i[k + 2]
		virada.i[k + 2] = t
	var v_virada := MalhaProc.validar(MalhaProc.para_array_mesh(virada))
	_checar("validar reprova uma esfera inteira com as faces viradas (para dentro e volume negativo)",
		v_ok.para_dentro == 0 and v_virada.para_dentro == v_virada.triangulos and v_virada.volume < 0.0)
	var uma := ico.copiar()      # só UM triângulo virado
	var t1: int = uma.i[300]
	uma.i[300] = uma.i[301]
	uma.i[301] = t1
	var v_uma := MalhaProc.validar(MalhaProc.para_array_mesh(uma))
	_checar("validar acha um único triângulo virado do avesso", v_uma.para_dentro >= 1 and v_uma.dobradas >= 1,
		"%d para dentro, %d dobrados" % [v_uma.para_dentro, v_uma.dobradas])
	var degenerada := ico.copiar()
	degenerada.i.append_array([0, 0, 1])
	_checar("validar acha triângulo degenerado", MalhaProc.validar(MalhaProc.para_array_mesh(degenerada)).degenerados == 1)


func _esquema(pre: Dictionary) -> void:
	var esq := GeradorPedra.esquema()
	var completo := true
	for nome in pre:
		for campo in esq:
			completo = completo and pre[nome].has(campo.nome)
		var n := GeradorPedra.normalizar(pre[nome])
		for k in n:
			completo = completo and n[k] == pre[nome][k]
	_checar("as predefinições cobrem o esquema inteiro e já estão dentro das faixas", completo)
	var n := GeradorPedra.normalizar({"altura": 99.0, "complexidade": 7, "tipo": "lixo", "seed": -4})
	_checar("normalizar limita faixas, opções inválidas e completa o que falta",
		n.altura == 4.0 and n.complexidade == 2 and n.tipo == "pedra" and n.seed == 0 and n.has("paleta"))


func _preset(nome: String, base: Dictionary) -> void:
	var tipo: String = base.tipo
	var hashes := {}
	var sils := []
	var deg := 0
	var dentro := 0
	var dobradas := 0
	var incoer := 0
	var vol_neg := 0
	var tris_max := 0
	var y_ruim := 0
	var dim_ruim := 0
	var nao_det := 0
	var ms_total := 0.0
	var pior_dim := 0.0
	for s in SEEDS:
		var p := _com(base, {"seed": 100 + s * 37})
		var t0 := Time.get_ticks_usec()
		var m := GeradorPedra.gerar(p)
		ms_total += (Time.get_ticks_usec() - t0) / 1000.0
		hashes[MalhaProc.hash_malha(m)] = true
		if MalhaProc.hash_malha(GeradorPedra.gerar(p)) != MalhaProc.hash_malha(m):
			nao_det += 1
		var v := MalhaProc.validar(m)
		sils.append(_silhueta(m))
		deg += v.degenerados
		dentro += v.para_dentro
		dobradas += v.dobradas
		incoer += v.normal_incoerente
		if v.volume <= 0.0:
			vol_neg += 1
		tris_max = maxi(tris_max, v.triangulos)
		var tam: Vector3 = v.aabb.size
		var alvo := Vector3(p.largura, p.altura, p.profundidade)
		if tipo == "entulho":
			var ok_dim := tam.x > alvo.x * 0.4 and tam.x < alvo.x * 1.35 and tam.z > alvo.z * 0.4 and tam.z < alvo.z * 1.35 \
				and tam.y > alvo.y * 0.6 and tam.y < alvo.y * 2.2
			dim_ruim += 0 if ok_dim else 1
			if not ok_dim:
				print("      dimensão fora: seed %d  %s  (alvo %s)" % [p.seed, tam, alvo])
			if absf(v.y_min) > 0.002:
				y_ruim += 1
		else:
			var erro := maxf(absf(tam.x / alvo.x - 1.0), maxf(absf(tam.y / alvo.y - 1.0), absf(tam.z / alvo.z - 1.0)))
			pior_dim = maxf(pior_dim, erro)
			dim_ruim += 0 if erro < 0.01 else 1
			# a pedra assenta no chão, no máximo 6 % da altura enterrada (nada flutua)
			if v.y_min > 0.002 or v.y_min < -0.06 * alvo.y:
				y_ruim += 1
	_checar("%s: geração determinística (mesmos parâmetros, mesma malha) em %d seeds" % [nome, SEEDS], nao_det == 0)
	_checar("%s: seeds diferentes dão malhas diferentes" % nome, hashes.size() == SEEDS, "%d hashes distintos de %d" % [hashes.size(), SEEDS])
	var soma := 0.0
	var minimo := 1e9
	var pares := 0
	for i in SEEDS:
		for j in range(i + 1, SEEDS):
			var d := _distancia(sils[i], sils[j])
			soma += d
			minimo = minf(minimo, d)
			pares += 1
	_checar("%s: a silhueta muda de verdade entre seeds (média %.3f, mínima %.3f do tamanho)" % [nome, soma / pares, minimo],
		soma / pares > 0.04 and minimo > 0.004)
	_checar("%s: nenhum triângulo degenerado" % nome, deg == 0, "%d" % deg)
	_checar("%s: nenhuma face invertida (normal para o centro, triângulo virado do avesso ou contra o sentido dos vértices)" % nome,
		dentro == 0 and incoer == 0 and dobradas == 0, "%d + %d + %d" % [dentro, dobradas, incoer])
	_checar("%s: volume com sinal positivo (convenção do motor)" % nome, vol_neg == 0)
	_checar("%s: base no chão (y mínimo ≈ 0, nada flutua nem afunda demais)" % nome, y_ruim == 0, "%d fora" % y_ruim)
	_checar("%s: dimensões dentro da tolerância dos parâmetros" % nome, dim_ruim == 0, "pior erro %.2f %%" % (pior_dim * 100.0) if tipo != "entulho" else "")
	_checar("%s: orçamento de triângulos (%d <= %d)" % [nome, tris_max, ORCAMENTO[nome]], tris_max <= ORCAMENTO[nome])
	print("      tempo médio de geração de %s: %.2f ms (malha), %d triângulos no máximo" % [nome, ms_total / SEEDS, tris_max])
	if tipo == "entulho":
		_entulho_apoiado(base)


## Cada peça do entulho repousa no chão (y mínimo 0) ou sobre outra: a base fica dentro da peça de baixo.
func _entulho_apoiado(base: Dictionary) -> void:
	var soltas := 0
	var empilhadas := 0
	var ruins := 0
	var q := GeradorPedra.normalizar(base)
	for s in SEEDS:
		q["seed"] = 100 + s * 37
		var pecas := PedraForma.entulho_pecas(q)
		for peca in pecas:
			var caixa: AABB = peca.malha.aabb()
			if peca.apoio < 0:
				soltas += 1
				if absf(caixa.position.y) > 0.002:
					ruins += 1
			else:
				empilhadas += 1
				var sup: AABB = pecas[peca.apoio].malha.aabb()
				var centro := Vector2(caixa.get_center().x, caixa.get_center().z)
				var dentro_xz := centro.x > sup.position.x and centro.x < sup.end.x and centro.y > sup.position.z and centro.y < sup.end.z
				if caixa.position.y < -0.002 or caixa.position.y > sup.end.y or not dentro_xz:
					ruins += 1
	_checar("entulho: cada peça repousa no chão ou apoiada em outra (nada flutua)", ruins == 0 and soltas > 0,
		"%d no chão, %d empilhadas, %d ruins" % [soltas, empilhadas, ruins])


func _parametros(pre: Dictionary) -> void:
	var mudancas := {
		"irregularidade": [0.0, 1.0], "desgaste": [0.0, 1.0], "complexidade": [0, 2], "detalhes": [4, 16],
		"largura": [0.6, 1.4], "altura": [0.6, 1.5], "profundidade": [0.6, 1.4],
	}
	for nome in pre:
		var base: Dictionary = pre[nome]
		var h0 := MalhaProc.hash_malha(GeradorPedra.gerar(base))
		var falhou := []
		for param in mudancas:
			for valor in mudancas[param]:
				var q := _com(base, {param: valor})
				if param in ["largura", "altura", "profundidade"]:      # relativas ao tamanho da predefinição
					q[param] = float(base[param]) * float(valor)
				elif valor == base[param]:
					continue
				if MalhaProc.hash_malha(GeradorPedra.gerar(q)) == h0:
					falhou.append("%s=%s" % [param, valor])
		_checar("%s: irregularidade, desgaste, complexidade, detalhes e dimensões alteram a malha" % nome, falhou.is_empty(), str(falhou))
		var geo := {}
		var cor := {}
		for pal in PedraCor.nomes():
			var m := GeradorPedra.gerar(_com(base, {"paleta": pal}))
			geo[MalhaProc.hash_malha(m, false)] = true
			cor[MalhaProc.hash_malha(m, true)] = true
		_checar("%s: a paleta muda só as cores (mesma geometria, %d cores diferentes)" % [nome, PedraCor.nomes().size()],
			geo.size() == 1 and cor.size() == PedraCor.nomes().size())
	# Cores escuras e dessaturadas (combinam com a praça)
	var ok := true
	for pal in PedraCor.PALETAS.values():
		for c in [pal.base, pal.variacao, pal.umido]:
			ok = ok and c.v < 0.6 and c.s < 0.25
		if pal.musgo != null:
			ok = ok and pal.musgo.v < 0.45 and pal.musgo.s < 0.5
	_checar("todas as paletas são escuras e dessaturadas", ok)


func _colisores(pre: Dictionary) -> void:
	var pedra: Dictionary = pre["pedra_pequena"]
	_checar("pedra baixa (0,30 m) não tem colisor: o personagem passa por cima", GeradorPedra.colisor(_com(pedra, {"altura": 0.30})) == null)
	var alta := GeradorPedra.colisor(_com(pedra, {"altura": 0.40}))
	_checar("pedra de 0,40 m tem colisor convexo", alta is ConvexPolygonShape3D)
	var ok := true
	var maxpts := 0
	for nome in pre:
		for s in 5:
			var p := _com(pre[nome], {"seed": 7 + s})
			var forma := GeradorPedra.colisor(p)
			var m := GeradorPedra.gerar(p)
			if m.get_aabb().size.y < GeradorPedra.ALTURA_MIN_COLISOR:
				ok = ok and forma == null
			else:
				ok = ok and forma is ConvexPolygonShape3D
				if forma != null:
					var pts: PackedVector3Array = (forma as ConvexPolygonShape3D).points
					maxpts = maxi(maxpts, pts.size())
					var caixa := m.get_aabb().grow(0.01)
					for q in pts:
						ok = ok and caixa.has_point(q)
					ok = ok and pts.size() >= 4 and pts.size() <= 14
	_checar("colisor só quando a peça é alta; poucos pontos (<= 14), todos sobre a malha (máx. %d)" % maxpts, ok)
	var entulho_baixo := GeradorPedra.colisor(_com(pre["entulho"], {"altura": 0.2}))
	_checar("entulho baixo não tem colisor", entulho_baixo == null)
	var grande := GeradorPedra.gerar_completo(pre["rocha_grande"])
	_checar("gerar_completo devolve malha e colisor", grande.malha is ArrayMesh and grande.colisor is ConvexPolygonShape3D)


func _biblioteca(pre: Dictionary) -> void:
	var raiz_original := BibliotecaProc.raiz
	BibliotecaProc.raiz = TEMP
	var ok_tudo := true
	var detalhe := ""
	for nome in pre:
		var p: Dictionary = pre[nome]
		var r := GeradorPedra.gerar_completo(p)
		var err := BibliotecaProc.salvar("teste", "peca_" + nome, "pedra", p, r.malha, r.colisor)
		var a := BibliotecaProc.carregar("teste", "peca_" + nome)
		var ok := err == OK and a != null
		if ok:
			ok = ok and MalhaProc.hash_malha(a.malha) == MalhaProc.hash_malha(r.malha)
			ok = ok and a.triangulos == MalhaProc.contar_triangulos(r.malha) and a.triangulos > 0
			ok = ok and a.parametros == p and a.gerador == "pedra" and a.nome == "peca_" + nome
			ok = ok and ((a.colisor == null) == (r.colisor == null))
			if r.colisor != null:
				ok = ok and a.colisor is ConvexPolygonShape3D and (a.colisor as ConvexPolygonShape3D).points.size() == (r.colisor as ConvexPolygonShape3D).points.size()
			ok = ok and a.malha.surface_get_material(0) == null     # a malha gravada não embute material
		if not ok:
			detalhe += " " + nome
		ok_tudo = ok_tudo and ok
	_checar("salvar e carregar em user:// devolve a mesma malha, colisor e parâmetros (sem material embutido)", ok_tudo, detalhe)
	var lista := BibliotecaProc.listar("teste")
	_checar("listar devolve os 4 salvos, em ordem", lista.size() == 4 and lista[0] == "peca_entulho", str(lista))
	var a1 := BibliotecaProc.carregar("teste", "peca_rocha_grande")
	var i1 := BibliotecaProc.instanciar(a1)
	var i2 := BibliotecaProc.instanciar(BibliotecaProc.carregar("teste", "peca_entulho"))
	_checar("instanciar aplica UM material compartilhado entre todos os assets", i1.get_surface_override_material(0) != null and i1.get_surface_override_material(0) == i2.get_surface_override_material(0))
	_checar("carregar um asset inexistente devolve null", BibliotecaProc.carregar("teste", "nao_existe") == null)
	_checar("nome inválido é recusado e caracteres estranhos são trocados",
		BibliotecaProc.salvar("teste", "  ", "pedra", {}, ArrayMesh.new(), null) != OK and BibliotecaProc.nome_valido("../Minha Pedra!") == "___minha_pedra_")
	for arq in DirAccess.get_files_at(TEMP.path_join("teste")):
		DirAccess.remove_absolute(TEMP.path_join("teste").path_join(arq))
	BibliotecaProc.raiz = raiz_original
	i1.free()
	i2.free()
