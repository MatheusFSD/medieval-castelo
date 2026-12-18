extends SceneTree
## Leva o castelo para o Blender: planta, programa arquitetônico, as caixas de parede que o blockout
## levanta, os vãos de porta e onde o cenário já pôs objetos (para contraforte não nascer dentro de
## casa). Rode sempre que CasteloMapa ou ArquiteturaMapa mudar, ANTES de gerar a arquitetura:
##   godot --headless --path . --script res://tools/arquitetura/exportar_programa.gd
## Grava tools/arquitetura/programa.json, que tools/arquitetura/castelo.py lê dentro do Blender.

func _v(v: Vector3) -> Array:
	return [snappedf(v.x, 0.001), snappedf(v.y, 0.001), snappedf(v.z, 0.001)]


var _feito := false


func _process(_delta: float) -> bool:
	if _feito:
		return true
	_feito = true
	_exportar()
	return false


func _exportar() -> void:
	for n in ["jogador_mundo", "revelar_raio"]:
		RenderingServer.global_shader_parameter_add(n, RenderingServer.GLOBAL_VAR_TYPE_VEC3 if n == "jogador_mundo"
			else RenderingServer.GLOBAL_VAR_TYPE_FLOAT, Vector3.ZERO if n == "jogador_mundo" else 0.0)
	var setores := CasteloMapa.setores()
	ArquiteturaMapa.aplicar(setores)
	var raiz := Node3D.new()
	root.add_child(raiz)
	CasteloBlockout.registro.clear()
	var por_nome := CasteloBlockout.construir(raiz, setores)
	TerrenoCastelo.construir(raiz, setores)
	CenarioCastelo.construir(raiz, por_nome)

	var l := []
	for s: Setor in setores:
		var a: Vector2 = s.alturas()
		var lados := {}
		for lado in ["norte", "sul", "leste", "oeste"]:
			var v: Vector2 = CasteloBlockout._vertical(s, lado)
			lados[lado] = [v.x, v.x + v.y]
		l.append({"nome": s.nome, "rotulo": s.rotulo, "x0": s.x0(), "x1": s.x1(), "z0": s.z0(), "z1": s.z1(),
			"a": a.x, "b": a.y, "eixo": s.rampa.get("eixo", ""), "aberto": s.aberto, "muros": s.muros,
			"parapeito": s.parapeito, "beirada": s.beirada, "estilo": s.estilo, "pe": s.pe_direito,
			"lados": lados, "prog": ArquiteturaMapa.programa(s.nome), "vaos": s.vaos,
			"logico": s.logico, "helice": s.helice, "sub": s.sub, "tipo": s.tipo, "cinturao": s.cinturao,
			"sem_saia": s.sem_saia})

	var paredes := []
	for r in CasteloBlockout.registro:
		var d: Dictionary = r.duplicate()
		d.pos = _v(r.pos)
		d.tam = _v(r.tam)
		paredes.append(d)

	# Vãos: um por porta (os dois setores declaram o mesmo; fica o primeiro)
	var vaos := {}
	for s: Setor in setores:
		for v in s.vaos:
			var c := Vector2.ZERO
			var ao_longo_x: bool = v.lado == "norte" or v.lado == "sul"
			match v.lado:
				"norte": c = Vector2(s.x + float(v.pos), s.z0())
				"sul": c = Vector2(s.x + float(v.pos), s.z1())
				"oeste": c = Vector2(s.x0(), s.z + float(v.pos))
				"leste": c = Vector2(s.x1(), s.z + float(v.pos))
			var chave := "%d_%d" % [roundi(c.x * 10), roundi(c.y * 10)]
			var dentro := Vector2(0, 0.6) if v.lado == "norte" else (Vector2(0, -0.6) if v.lado == "sul"
				else (Vector2(0.6, 0) if v.lado == "oeste" else Vector2(-0.6, 0)))
			var info := {"setor": s.nome, "lado": v.lado, "piso": s.altura_em(c.x + dentro.x, c.y + dentro.y),
				"topo": CasteloBlockout._vertical(s, v.lado).x + CasteloBlockout._vertical(s, v.lado).y,
				"pe": s.pe_direito, "aberto": s.aberto, "arco": ArquiteturaMapa.programa(s.nome).get("arco", "romanico")}
			if not vaos.has(chave):
				vaos[chave] = {"c": [c.x, c.y], "eixo": "x" if ao_longo_x else "z", "larg": float(v.larg), "lados": []}
			vaos[chave].lados.append(info)

	# Obstáculos: a planta (AABB) de cada peça do cenário
	var obst := []
	var cen := raiz.get_node_or_null("Cenario")
	if cen != null:
		for p in cen.get_children():
			var caixa := AABB()
			var tem := false
			for mi in p.find_children("*", "MeshInstance3D", true, false) + ([p] if p is MeshInstance3D else []):
				var g: AABB = (mi as MeshInstance3D).global_transform * (mi as MeshInstance3D).get_aabb()
				caixa = g if not tem else caixa.merge(g)
				tem = true
			if tem:
				obst.append({"nome": String(p.name), "x0": caixa.position.x, "x1": caixa.end.x,
					"z0": caixa.position.z, "z1": caixa.end.z, "y1": caixa.end.y})

	var doc := {"setores": l, "paredes": paredes, "vaos": vaos.values(), "obstaculos": obst,
		"torres": ArquiteturaMapa.torres(), "laje": Setor.LAJE, "laje_teto": Setor.LAJE_TETO,
		"espessura": Setor.ESPESSURA}
	# O blockout JÁ com o pé-direito novo (e o terreno), em cinza: a referência que castelo.py
	# carrega no Blender para julgar a arquitetura no lugar.
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for mi in raiz.find_children("*", "MeshInstance3D", true, false):
		if cen != null and cen.is_ancestor_of(mi):
			continue
		if (mi as MeshInstance3D).mesh is ArrayMesh:
			for i in mi.mesh.get_surface_count():
				if mi.mesh.surface_get_primitive_type(i) == Mesh.PRIMITIVE_TRIANGLES:
					st.append_from(mi.mesh, i, mi.global_transform)
	var ref := st.commit()
	var a := ref.surface_get_arrays(0)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	for k in [Mesh.ARRAY_VERTEX, Mesh.ARRAY_NORMAL, Mesh.ARRAY_INDEX]:
		arr[k] = a[k]
	var m2 := ArrayMesh.new()
	m2.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var cena := Node3D.new()
	var no := MeshInstance3D.new()
	no.name = "Blockout_ref"
	no.mesh = m2
	cena.add_child(no)
	no.owner = cena
	var gdoc := GLTFDocument.new()
	var gest := GLTFState.new()
	gdoc.append_from_scene(cena, gest)
	gdoc.write_to_filesystem(gest, ProjectSettings.globalize_path("res://tools/arquitetura/blockout_ref.glb"))

	var caminho := ProjectSettings.globalize_path("res://tools/arquitetura/programa.json")
	FileAccess.open(caminho, FileAccess.WRITE).store_string(JSON.stringify(doc, "", false))
	var fechadas := 0
	for s: Setor in setores:
		if s.pe_direito > 0.0:
			fechadas += 1
			print("  %-16s pé-direito %.2f (pedido %.1f)" % [s.nome, s.pe_direito, float(ArquiteturaMapa.programa(s.nome).get("pe", 0.0))])
	print("programa.json: %d setores (%d fechados), %d paredes, %d vãos, %d obstáculos" % [l.size(), fechadas,
		paredes.size(), vaos.size(), obst.size()])
	quit()
