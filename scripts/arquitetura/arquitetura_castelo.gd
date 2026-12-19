class_name ArquiteturaCastelo
extends RefCounted
## A ARQUITETURA do castelo dentro do jogo: carrega o que tools/arquitetura/castelo.py gerou no
## Blender (um GLB por setor) e dá a cada peça o material PBR certo.
##
## Separação de responsabilidades (o que mexe em quê):
##   CasteloMapa          onde fica cada sala, por onde se passa          (level design)
##   ArquiteturaMapa      como cada sala é construída                       (programa arquitetônico)
##   CasteloBlockout      piso, paredes e COLISÃO de navegação               (não mudou de lógica)
##   tools/arquitetura/   a geometria (Blender) e as texturas (numpy)       (arte)
##   ArquiteturaCastelo   materiais, corte por distância, colisões extras   (este arquivo)
## A arquitetura nova pode ser refeita inteira sem tocar em personagem, combate ou IA.
##
## RESTAURAR O CASTELO ANTIGO: `castelo.gd` → ARQUITETURA = false. Nada aqui é chamado e o blockout
## volta a ser exatamente o de antes (paredes de 5 m, fórmula antiga, corte de planta).
##
## O blockout continua sendo quem SEGURA o jogador: piso, paredes e rampas são as mesmas caixas de
## sempre. Ele só ganha o pé-direito novo (as paredes sobem até a cobertura), o material novo, e a
## rampa passa a ser só colisão — quem se vê são os degraus de pedra.

const PASTA := "res://assets/arquitetura"
## As peças montadas (GLB por setor + colisoes.json): as do castelo antigo ficam em PASTA; as da
## cidadela, à parte, para o castelo antigo continuar inteiro com CasteloMapa.CIDADELA = false.
const PASTA_CIDADELA := "res://assets/cidadela/arquitetura"


static func pasta_pecas() -> String:
	return PASTA_CIDADELA if CasteloMapa.CIDADELA else PASTA
const SHADER := "res://shaders/arquitetura.gdshader"
const SHADER_VIDRO := "res://shaders/vitral.gdshader"

## Corte por distância (m, da câmera à caixa da malha). A CASCA dá a silhueta e fica sempre; o
## DETALHE só conta de perto; o INTERIOR só existe para quem está dentro ou na porta.
const ALCANCE := {"casca": 0.0, "detalhe": 85.0, "interior": 55.0}
## Margem em que a peça some em degradê (dither) em vez de sumir de uma vez.
const ALCANCE_MARGEM := 8.0

## TEXTURA de cada material: [nome do conjunto em assets/arquitetura/texturas, metros por repetição]
const CONJUNTO := {
	"silhar": ["silhar", 4.0], "cantaria": ["cantaria", 3.0], "granito": ["silhar", 2.6],
	"alvenaria": ["alvenaria", 3.0], "reboco": ["reboco", 5.0], "lajeado": ["lajeado", 4.0],
	"calcada": ["calcada", 3.0], "terra": ["terra", 3.0], "madeira": ["madeira", 2.0],
	"ardosia": ["ardosia", 2.0], "ferro": ["ferro", 1.0],
}

## Que pedra cada ESTILO (CasteloMapa.ESTILO) usa na parede e no piso, e a tinta por cima dela.
## A tinta é o que separa a pedra fria da torre da pedra queimada do trono sem textura nova.
const PEDRA := {
	"muralha": {"parede": "silhar", "piso": "calcada", "tinta": Color(1.0, 1.0, 1.0)},
	"torre": {"parede": "silhar", "piso": "lajeado", "tinta": Color(0.82, 0.83, 0.86)},
	"rua": {"parede": "alvenaria", "piso": "terra", "tinta": Color(1.02, 0.98, 0.92)},
	"jardim": {"parede": "silhar", "piso": "terra", "tinta": Color(0.95, 1.0, 0.92)},
	"salao": {"parede": "reboco", "piso": "lajeado", "tinta": Color(0.96, 0.92, 0.86)},
	"trono": {"parede": "cantaria", "piso": "lajeado", "tinta": Color(0.86, 0.80, 0.70)},
	"servico": {"parede": "alvenaria", "piso": "lajeado", "tinta": Color(1.0, 0.92, 0.84)},
	"masmorra": {"parede": "alvenaria", "piso": "terra", "tinta": Color(0.72, 0.72, 0.70)},
	"tortura": {"parede": "alvenaria", "piso": "terra", "tinta": Color(0.74, 0.66, 0.62)},
	"cripta": {"parede": "alvenaria", "piso": "lajeado", "tinta": Color(0.70, 0.76, 0.72)},
	"enfermaria": {"parede": "reboco", "piso": "lajeado", "tinta": Color(0.98, 1.02, 0.96)},
}
## Quanto cada receita de EstiloCastelo vira força no shader novo
const UMIDO := 0.85
const MUSGO := 0.9
const ESCORRIDO := 0.9

## Grupo dos corpos de colisão das abóbadas (ver _carregar_colisoes)
const GRUPO_TETO := "teto_arquitetura"

static var _cache := {}
static var _colisoes: Array = []


## Liga os ganchos do blockout. Chame ANTES de CasteloBlockout.construir.
static func ativar(setores: Array) -> void:
	ArquiteturaMapa.aplicar(setores)
	CasteloBlockout.material_de = material_blockout
	CasteloBlockout.sem_corte = true
	CasteloBlockout.rampa_oculta = true


## Desliga (volta ao castelo antigo). Os testes que montam o blockout cru chamam isto.
static func desativar() -> void:
	CasteloBlockout.material_de = Callable()
	CasteloBlockout.sem_corte = false
	CasteloBlockout.rampa_oculta = false


## O material do blockout (piso, parede e perna) na linguagem nova.
static func material_blockout(estilo: String, parte: String, lugar: String) -> Material:
	if lugar == "perna":
		return material("alvenaria_perna", "muralha")
	return material(parte, estilo)


## Material compartilhado de um tipo de peça num estilo. Peças de pedra usam a receita de clima do
## estilo (umidade, musgo, fuligem); vidro, luz e vitral usam o shader de janela.
static func material(nome: String, estilo: String) -> Material:
	var chave := nome + "/" + estilo
	if _cache.has(chave):
		return _cache[chave]
	var mat: Material
	match nome:
		"vidro", "luz", "vitral":
			var sm := ShaderMaterial.new()
			sm.shader = load(SHADER_VIDRO)
			sm.set_shader_parameter("modo", {"vidro": 0, "luz": 1, "vitral": 2}[nome])
			sm.set_shader_parameter("intensidade", 1.5 if nome == "luz" else 2.2)
			mat = sm
		_:
			mat = _pedra(nome, estilo)
	_cache[chave] = mat
	return mat


static func _pedra(nome: String, estilo: String) -> ShaderMaterial:
	var p: Dictionary = PEDRA.get(estilo, PEDRA["muralha"])
	var conjunto := nome
	var tinta := Color(1, 1, 1)
	var receita := {}
	match nome:
		"parede":
			conjunto = p.parede
			tinta = p.tinta
			receita = EstiloCastelo.receita(estilo, "parede")
		"piso":
			conjunto = p.piso
			tinta = p.tinta.lerp(Color.WHITE, 0.5)
			receita = EstiloCastelo.receita(estilo, "piso")
		"alvenaria_perna":
			conjunto = "alvenaria"
			tinta = Color(0.92, 0.92, 0.9)
			receita = EstiloCastelo.receita("muralha", "parede")
		"granito", "cantaria":
			tinta = p.tinta.lerp(Color(1.08, 1.06, 1.02), 0.6)
			receita = EstiloCastelo.receita(estilo, "parede")
		"lajeado", "terra":
			receita = EstiloCastelo.receita(estilo, "piso")
	var c: Array = CONJUNTO.get(conjunto, CONJUNTO["silhar"])
	var m := ShaderMaterial.new()
	m.shader = load(SHADER)
	var base: String = "%s/texturas/%s" % [PASTA, c[0]]
	m.set_shader_parameter("tex_cor", load(base + "_cor.png"))
	m.set_shader_parameter("tex_nor", load(base + "_nor.png"))
	m.set_shader_parameter("tex_orm", load(base + "_orm.png"))
	m.set_shader_parameter("tex_clima", load(PASTA + "/texturas/clima.png"))
	m.set_shader_parameter("ladrilho", float(c[1]))
	m.set_shader_parameter("tinta", tinta)
	# As receitas de EstiloCastelo já foram divididas para a fórmula antiga (musgo × 0,35,
	# umidade × 0,40); aqui voltam à escala do estilo.
	var umid := float(receita.get("umidade", 0.0)) / 0.40
	var musgo := float(receita.get("musgo", 0.0)) / 0.35
	var ao_ar := estilo in ["muralha", "rua", "jardim", "torre"]
	m.set_shader_parameter("forca_umido", clampf(umid * UMIDO, 0.0, 1.0))
	m.set_shader_parameter("forca_musgo", clampf(musgo * MUSGO, 0.0, 1.0))
	m.set_shader_parameter("forca_escorrido", clampf(umid * ESCORRIDO, 0.0, 1.0) if ao_ar else 0.0)
	m.set_shader_parameter("ao_ar_livre", ao_ar)
	m.set_shader_parameter("forca_fuligem", float(receita.get("fuligem", 0.0)) * 0.7)
	m.set_shader_parameter("cor_musgo", receita.get("cor_musgo", EstiloCastelo.MUSGO))
	m.set_shader_parameter("cor_umido", receita.get("cor_umido", EstiloCastelo.UMIDO))
	match nome:
		"madeira":
			m.set_shader_parameter("forca_musgo", 0.0)
			m.set_shader_parameter("forca_normal", 0.8)
		"ferro":
			m.set_shader_parameter("metalico", 0.7)
			m.set_shader_parameter("forca_musgo", 0.0)
			m.set_shader_parameter("forca_umido", 0.0)
		"ardosia":
			m.set_shader_parameter("forca_umido", 0.0)
			m.set_shader_parameter("forca_escorrido", 0.0)
			m.set_shader_parameter("forca_musgo", 0.35)
		"piso", "lajeado", "terra":
			m.set_shader_parameter("forca_escorrido", 0.0)
	return m


## Carrega a arquitetura de todos os setores (e as torres de flanco) e as colisões extras.
static func construir(pai: Node3D, setores: Array) -> Node3D:
	var raiz := Node3D.new()
	raiz.name = "Arquitetura"
	pai.add_child(raiz)
	var por_nome := {}
	for s: Setor in setores:
		por_nome[s.nome] = s
	var pasta := pasta_pecas() + "/setores"
	for arq in ResourceLoader.list_directory(pasta):
		if not arq.ends_with(".glb"):
			continue
		var nome := arq.get_basename()
		var cena := load(pasta + "/" + arq) as PackedScene
		if cena == null:
			continue
		var s: Setor = por_nome.get(nome)
		var no := cena.instantiate() as Node3D
		no.name = "Arq_" + nome
		# Fica DENTRO da raiz do setor: o F2 (só o setor atual) esconde junto
		(s.raiz if s != null and s.raiz != null else raiz).add_child(no)
		_vestir(no, s.estilo if s != null else "muralha")
	_carregar_colisoes(raiz, por_nome)
	return raiz


## Dá material e alcance a cada malha. O nome do objeto no Blender é setor__grupo__material.
static func _vestir(no: Node3D, estilo: String) -> void:
	for mi: MeshInstance3D in no.find_children("*", "MeshInstance3D", true, false):
		var partes := String(mi.name).split("__")
		if partes.size() < 3:
			continue
		var grupo := partes[1]
		var mat := partes[2].get_slice(".", 0).get_slice("_0", 0)
		mi.material_override = material(mat, estilo)
		var alcance: float = ALCANCE.get(grupo, 0.0)
		if alcance > 0.0:
			mi.visibility_range_end = alcance
			mi.visibility_range_end_margin = ALCANCE_MARGEM
			mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
		# Sombra: casca e interior projetam (abóbada e coluna fazem o clima); o detalhe miúdo não
		# muda a leitura da sombra e custaria o dobro dos triângulos no mapa de sombra.
		if grupo == "detalhe" or mat in ["vidro", "luz", "vitral"]:
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func _carregar_colisoes(raiz: Node3D, por_nome: Dictionary) -> void:
	var arq := pasta_pecas() + "/colisoes.json"
	if not FileAccess.file_exists(arq):
		return
	var dados = JSON.parse_string(FileAccess.get_file_as_string(arq))
	if not (dados is Array):
		return
	var corpos := {}
	for c in dados:
		var setor: String = c.get("setor", "torres")
		var teto: bool = c.get("teto", false)
		var chave := setor + ("#teto" if teto else "")
		if not corpos.has(chave):
			var corpo := StaticBody3D.new()
			corpo.name = ("TetoArq_" if teto else "SolidoArq_") + setor
			corpo.collision_layer = 1
			corpo.collision_mask = 0
			if teto:
				# o volume da abóbada: segura a câmera, mas quem sonda o CHÃO de cima o ignora
				corpo.add_to_group(GRUPO_TETO)
			var s: Setor = por_nome.get(setor)
			(s.raiz if s != null and s.raiz != null else raiz).add_child(corpo)
			corpos[chave] = corpo
		var cs := CollisionShape3D.new()
		var pos := Vector3(c.pos[0], c.pos[1], c.pos[2])
		if c.tipo == "malha":
			# superfície exata (o helicoide da escada em caracol): triângulos soltos em `tris`
			var t: Array = c.tris
			var faces := PackedVector3Array()
			faces.resize(t.size() / 3)
			for k in faces.size():
				faces[k] = Vector3(t[3 * k], t[3 * k + 1], t[3 * k + 2])
			var fm := ConcavePolygonShape3D.new()
			fm.backface_collision = true
			fm.set_faces(faces)
			cs.shape = fm
			cs.position = pos
		elif c.tipo == "cilindro":
			var f := CylinderShape3D.new()
			f.radius = c.raio
			f.height = c.altura
			cs.shape = f
			cs.position = pos
		else:
			var b := BoxShape3D.new()
			b.size = Vector3(c.tam[0], c.tam[1], c.tam[2])
			cs.shape = b
			var giro := Basis(Vector3.UP, float(c.get("giro", 0.0)))
			if c.get("eixo", "") == "q":
				# caixa girada em Y (`giro`) e depois inclinada no eixo Z local (`ang`): um degrau de
				# rampa de escada helicoidal, um trecho de muralha que sobe a encosta
				giro = Basis(Vector3.UP, float(c.get("giro", 0.0))) * Basis(Vector3(0, 0, 1), float(c.ang))
			elif c.get("eixo", "") == "x":
				giro = Basis(Vector3(0, 0, 1), float(c.ang))
			elif c.get("eixo", "") == "z":
				giro = Basis(Vector3(1, 0, 0), -float(c.ang))
			cs.transform = Transform3D(giro, pos)
		corpos[chave].add_child(cs)
