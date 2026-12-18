extends SceneTree
## Leva a PLANTA do castelo para o Blender. Rode quando CasteloMapa mudar, antes de remodelar o terreno:
##   godot --headless --path . --script tools/terreno/exportar_castelo.gd
## Grava setores.json (de onde modelar_terreno.py tira os contornos) e castelo_ref.glb (o castelo em
## cinza, só para ter o que olhar no Blender).
func _initialize() -> void:
	var pasta: String = ProjectSettings.globalize_path("res://tools/terreno")
	var setores := CasteloMapa.setores()
	var raiz := Node3D.new()
	root.add_child(raiz)
	for n in ["jogador_mundo", "revelar_raio"]:
		RenderingServer.global_shader_parameter_add(n, RenderingServer.GLOBAL_VAR_TYPE_VEC3 if n == "jogador_mundo" else RenderingServer.GLOBAL_VAR_TYPE_FLOAT, Vector3.ZERO if n == "jogador_mundo" else 0.0)
	CasteloBlockout.construir(raiz, setores)
	var l := []
	for s in setores:
		var a: Vector2 = s.alturas()
		l.append({"nome": s.nome, "x0": s.x0(), "x1": s.x1(), "z0": s.z0(), "z1": s.z1(), "a": a.x, "b": a.y,
			"eixo": s.rampa.get("eixo", ""), "aberto": s.aberto, "muros": s.muros, "parapeito": s.parapeito})
	FileAccess.open(pasta + "/setores.json", FileAccess.WRITE).store_string(JSON.stringify(l))
	# malha única sem material: só para servir de referência no Blender
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for mi in raiz.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			if mi.mesh.surface_get_primitive_type(i) == Mesh.PRIMITIVE_TRIANGLES and mi.mesh is ArrayMesh:
				st.append_from(mi.mesh, i, mi.global_transform)
	var m := st.commit()
	var a := m.surface_get_arrays(0)
	var r := Node3D.new()
	var n2 := MeshInstance3D.new()
	n2.name = "Castelo_ref"
	var m2 := ArrayMesh.new()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = a[Mesh.ARRAY_VERTEX]
	arr[Mesh.ARRAY_INDEX] = a[Mesh.ARRAY_INDEX]
	arr[Mesh.ARRAY_NORMAL] = a[Mesh.ARRAY_NORMAL]
	m2.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	n2.mesh = m2
	r.add_child(n2)
	n2.owner = r
	var doc := GLTFDocument.new()
	var est := GLTFState.new()
	print(doc.append_from_scene(r, est), " ", doc.write_to_filesystem(est, pasta + "/castelo_ref.glb"))
	quit()
