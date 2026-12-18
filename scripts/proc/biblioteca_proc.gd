class_name BibliotecaProc
extends RefCounted
## Guarda e lê os assets procedurais aprovados (padrão do terreno assado: gera uma vez, o jogo só lê).
## Arquivos: res://assets/proc/<categoria>/<nome>.res (AssetProc, comprimido).
##
## A malha gravada não tem material: um material por arquivo duplicaria o material e a textura em
## cada .res. `instanciar` aplica o material COMPARTILHADO do gerador (o mesmo da cena), então todas
## as pedras usam um só material e a mesma textura.

## Onde ficam os arquivos. Os testes trocam por user:// para não sujar o projeto.
static var raiz := "res://assets/proc"

## Material por gerador: textura e rugosidade passadas a LevelBuilder.material_fundido (textura
## triplanar no espaço do mundo, cor vinda dos vértices).
## A chave é o NOME DA SUPERFÍCIE da malha (ver MalhaProc.para_array_mesh_superficies): uma casa tem
## superfícies "pedra", "madeira" e "telha", e cada uma recebe o material compartilhado da sua chave.
## Superfície sem nome (as pedras) usa "pedra". "textura": "" = só a cor dos vértices.
const MATERIAIS := {
	"pedra": {"textura": "res://assets/environment/lapa_Lapa_pedra.png", "rugosidade": 0.92},
	"madeira": {"textura": "res://assets/environment/lapa_Lapa_wood.png", "rugosidade": 0.9},
	"telha": {"textura": "res://assets/environment/lapa_Lapa_roof.png", "rugosidade": 0.88},
	"reboco": {"textura": "res://assets/environment/lapa_Lapa_cimento.png", "rugosidade": 0.95},
	"folhagem": {"textura": "", "rugosidade": 1.0},
	"ferro": {"textura": "", "rugosidade": 0.6},
	# A brasa ACENDE: emissão pela própria cor de vértice, então ela aparece mesmo num corredor
	# sem luz nenhuma. É o que faz o braseiro ser visto de longe na masmorra.
	"brasa": {"textura": "", "rugosidade": 1.0, "emissao": 2.2},
}


static func caminho(categoria: String, nome: String) -> String:
	return raiz.path_join(categoria).path_join(nome + ".res")


## Nome seguro para arquivo: minúsculas, dígitos, "_" e "-" (o resto vira "_").
static func nome_valido(nome: String) -> String:
	var r := ""
	for ch in nome.strip_edges().to_lower():
		r += ch if (ch >= "a" and ch <= "z") or (ch >= "0" and ch <= "9") or ch == "_" or ch == "-" else "_"
	return r


static func salvar(categoria: String, nome: String, gerador: String, parametros: Dictionary, malha: ArrayMesh, colisor: Shape3D) -> Error:
	nome = nome_valido(nome)
	if nome == "" or malha == null:
		return ERR_INVALID_PARAMETER
	DirAccess.make_dir_recursive_absolute(raiz.path_join(categoria))
	var a := AssetProc.new()
	a.gerador = gerador
	a.nome = nome
	a.parametros = parametros.duplicate(true)
	a.malha = malha
	a.colisor = colisor
	a.triangulos = triangulos(malha)
	return ResourceSaver.save(a, caminho(categoria, nome), ResourceSaver.FLAG_COMPRESS)


## Lê um asset gravado (null se não existir). Ignora o cache: reler após salvar traz o arquivo novo.
static func carregar(categoria: String, nome: String) -> AssetProc:
	var arq := caminho(categoria, nome)
	if not FileAccess.file_exists(arq):
		return null
	return ResourceLoader.load(arq, "", ResourceLoader.CACHE_MODE_IGNORE) as AssetProc


## Nomes (sem extensão, em ordem) dos assets de uma categoria.
static func listar(categoria: String) -> PackedStringArray:
	var nomes := PackedStringArray()
	if not DirAccess.dir_exists_absolute(raiz.path_join(categoria)):
		return nomes
	for arq in DirAccess.get_files_at(raiz.path_join(categoria)):
		if arq.ends_with(".res"):
			nomes.append(arq.get_basename())
	nomes.sort()
	return nomes


## Triângulos de TODAS as superfícies (uma casa tem pedra, madeira, telha...).
static func triangulos(malha: ArrayMesh) -> int:
	var total := 0
	for s in malha.get_surface_count():
		var a := malha.surface_get_arrays(s)
		var ind = a[Mesh.ARRAY_INDEX]
		total += (ind.size() if ind != null and ind.size() > 0 else (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()) / 3
	return total


## Material compartilhado do gerador (o mesmo objeto em todas as chamadas).
static func material(chave: String) -> Material:
	var m: Dictionary = MATERIAIS.get(chave, MATERIAIS["pedra"])
	var base := LevelBuilder.material_fundido(load(m.textura) if m.textura != "" else null, m.rugosidade)
	if not m.has("emissao"):
		return base
	if not _emissivos.has(chave):
		var mat: StandardMaterial3D = base.duplicate()
		mat.emission_enabled = true
		mat.emission = Color.WHITE
		mat.emission_energy_multiplier = float(m.emissao)
		# A emissão sai da COR DE VÉRTICE: cada tiço acende conforme o quanto ele está vivo, e o
		# carvão frio do mesmo braseiro continua apagado.
		mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
		_emissivos[chave] = mat
	return _emissivos[chave]


static var _emissivos := {}

## O shader que repete material_fundido e abre a mesma janela pontilhada das paredes do castelo.
const SHADER_JANELA := "res://shaders/asset_janela.gdshader"


## O mesmo material da chave, mas com a JANELA em volta de Aldric. Só o castelo usa: a vila é
## feita de casas, e sem janela qualquer casebre do lado +X/+Z da câmera tapa o jogador.
## A praça não usa porque lá quem resolve isso é o esmaecimento por alfa de player.gd, que só sabe
## copiar StandardMaterial3D. E o que acende (a brasa) fica de fora: é baixo e não tapa nada.
static func material_janela(chave: String) -> Material:
	var m: Dictionary = MATERIAIS.get(chave, MATERIAIS["pedra"])
	if m.has("emissao"):
		return material(chave)
	if not _janelas.has(chave):
		# O shader lê as globais jogador_mundo e revelar_raio, que castelo.gd registra ANTES de
		# construir o cenário. Não dá para conferir aqui: global_shader_parameter_get devolve null
		# no headless mesmo com a global registrada.
		var mat := ShaderMaterial.new()
		mat.shader = load(SHADER_JANELA)
		if m.textura != "":
			mat.set_shader_parameter("textura", load(m.textura))
		mat.set_shader_parameter("rugosidade", float(m.rugosidade))
		_janelas[chave] = mat
	return _janelas[chave]


static var _janelas := {}


## Aplica a cada superfície da malha de `mi` o material compartilhado da chave que dá nome à superfície.
static func aplicar_materiais(mi: MeshInstance3D, janela := false) -> void:
	if mi.mesh == null:
		return
	for s in mi.mesh.get_surface_count():
		var chave := (mi.mesh as ArrayMesh).surface_get_name(s) if mi.mesh is ArrayMesh else ""
		chave = chave if MATERIAIS.has(chave) else "pedra"
		mi.set_surface_override_material(s, material_janela(chave) if janela else material(chave))


## Malha do asset com o material compartilhado (o mesmo objeto em todos). O colisor (se houver) fica por conta de quem coloca.
## `janela`: o material que abre em volta do jogador (ver material_janela).
static func instanciar(asset: AssetProc, janela := false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = asset.nome
	mi.mesh = asset.malha
	# Material na SUPERFÍCIE (não material_override): o esmaecimento de oclusores do jogador (player.gd)
	# troca o material da superfície por uma cópia com alfa, e o material_override passaria por cima.
	aplicar_materiais(mi, janela)
	return mi
