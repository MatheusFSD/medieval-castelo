extends SceneTree
## Gera a biblioteca inicial de pedras e grava em res://assets/proc/pedras/*.res. O jogo só LÊ estes
## arquivos (CenarioProc); nada é gerado no carregamento. Padrão do terreno assado.
##   godot --headless --path . --script res://tools/assar_pedras.gd
##
## A TABELA é a fonte da verdade e se edita à mão: cada linha é uma variante escolhida olhando as
## capturas (tests/capture_pedras.gd). "base" é uma predefinição de GeradorPedra; "ajustes" sobrescreve
## parâmetros dela (seed, dimensões, paleta...). Rode de novo depois de mexer: os .res antigos são apagados.

const CATEGORIA := "pedras"

const TABELA := [
	# Pedras pequenas (sem colisor: o personagem passa por cima)
	{"nome": "pedra_01", "base": "pedra_pequena", "ajustes": {"seed": 3, "largura": 0.46, "altura": 0.30, "profundidade": 0.38}},
	{"nome": "pedra_02", "base": "pedra_pequena", "ajustes": {"seed": 11, "largura": 0.34, "altura": 0.22, "profundidade": 0.30, "paleta": "ardosia"}},
	{"nome": "pedra_03", "base": "pedra_pequena", "ajustes": {"seed": 24, "largura": 0.60, "altura": 0.32, "profundidade": 0.46}},
	{"nome": "pedra_04", "base": "pedra_pequena", "ajustes": {"seed": 37, "largura": 0.28, "altura": 0.20, "profundidade": 0.26, "paleta": "musgo"}},
	{"nome": "pedra_05", "base": "pedra_pequena", "ajustes": {"seed": 58, "largura": 0.52, "altura": 0.28, "profundidade": 0.40, "paleta": "ardosia"}},
	# Rochas grandes (colisor convexo): abrigo e pontos de referência
	{"nome": "rocha_01", "base": "rocha_grande", "ajustes": {"seed": 5, "largura": 2.2, "altura": 1.5, "profundidade": 1.7}},
	{"nome": "rocha_02", "base": "rocha_grande", "ajustes": {"seed": 14, "largura": 1.7, "altura": 1.1, "profundidade": 1.4, "paleta": "ardosia"}},
	{"nome": "rocha_03", "base": "rocha_grande", "ajustes": {"seed": 22, "largura": 2.6, "altura": 1.2, "profundidade": 1.8, "paleta": "musgo", "desgaste": 0.4}},
	{"nome": "rocha_04", "base": "rocha_grande", "ajustes": {"seed": 31, "largura": 1.4, "altura": 1.6, "profundidade": 1.2, "irregularidade": 0.6}},
	# Entulho (várias peças numa malha só)
	{"nome": "entulho_01", "base": "entulho", "ajustes": {"seed": 2, "largura": 2.2, "altura": 0.35, "profundidade": 1.8}},
	{"nome": "entulho_02", "base": "entulho", "ajustes": {"seed": 9, "largura": 3.0, "altura": 0.45, "profundidade": 2.4, "detalhes": 16, "paleta": "granito"}},
	{"nome": "entulho_03", "base": "entulho", "ajustes": {"seed": 17, "largura": 1.6, "altura": 0.30, "profundidade": 1.4, "detalhes": 9}},
	# Fragmentos de alvenaria
	{"nome": "fragmento_01", "base": "fragmento_construcao", "ajustes": {"seed": 1, "largura": 0.8, "altura": 0.4, "profundidade": 0.45}},
	{"nome": "fragmento_02", "base": "fragmento_construcao", "ajustes": {"seed": 5, "largura": 1.0, "altura": 0.5, "profundidade": 0.5, "paleta": "granito"}},
	{"nome": "fragmento_03", "base": "fragmento_construcao", "ajustes": {"seed": 8, "largura": 0.6, "altura": 0.35, "profundidade": 0.4, "detalhes": 2}},
]


func _initialize() -> void:
	var pasta := BibliotecaProc.raiz.path_join(CATEGORIA)
	DirAccess.make_dir_recursive_absolute(pasta)
	for arq in DirAccess.get_files_at(pasta):
		if arq.ends_with(".res"):
			DirAccess.remove_absolute(pasta.path_join(arq))
	var pre := GeradorPedra.predefinicoes()
	var total_tris := 0
	var falhas := 0
	for linha in TABELA:
		var p: Dictionary = (pre[linha.base] as Dictionary).duplicate()
		p.merge(linha.ajustes, true)
		p = GeradorPedra.normalizar(p)
		var r := GeradorPedra.gerar_completo(p)
		var erro := BibliotecaProc.salvar(CATEGORIA, linha.nome, "pedra", p, r.malha, r.colisor)
		var tris := MalhaProc.contar_triangulos(r.malha)
		total_tris += tris
		print("%-14s %4d triângulos  %s  colisor: %s%s" % [linha.nome, tris, r.malha.get_aabb().size,
			"sim" if r.colisor != null else "não", "" if erro == OK else "   FALHA ao gravar (erro %d)" % erro])
		if erro != OK:
			falhas += 1
	print("Gravados %d assets em %s (%d triângulos no total)" % [TABELA.size() - falhas, pasta, total_tris])
	quit(1 if falhas > 0 else 0)
