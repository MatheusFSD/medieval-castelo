extends SceneTree
## Monta a biblioteca de espada e escudo do herói (assets/animations/espada_escudo.res) a partir dos
## FBX "Sword And Shield ..." do Mixamo guardados em tools/mixamo_espada_escudo/ (fora do projeto:
## .gdignore). Lê os FBX direto do disco, então não precisa importar nada antes.
##
##   godot --headless --path . --script res://tools/importar_mixamo.gd
##
## Rode de novo depois de mexer em CLIPES ou MISTURAS. O recorte e o ritmo de cada golpe moram aqui:
## o player lê a duração do próprio clipe.

const Redirecionar := preload("res://tools/redirecionar.gd")
const PASTA := "res://tools/mixamo_espada_escudo/"
const ALVO := "res://assets/characters/hero.glb"
const UAL := "res://assets/animations/combate_clips_mixamo.res"   # só o passo: o pacote não tem caminhada
const DESTINO := "res://assets/animations/espada_escudo.res"
const CAMINHO_ALVO := "Mixamo/Skeleton3D"
const QUADRIL := "mixamorig_Hips"
const COLUNA := "mixamorig_Spine"                                  # o primeiro osso do tronco

## O que fazer com o quadril quando ele anda pelo chão no clipe:
##   "fica"    não mexe (o clipe não sai do lugar);
##   "esteira" tira só a deriva média: quem anda é o CharacterBody3D. A velocidade do passo vira o
##             metadado "velocidade" (m/s), para o player acertar o ritmo das pernas;
##   "avanca"  tira o deslocamento todo e o guarda no metadado "avanco" (posição no chão a cada 1/30 s):
##             o player anda o corpo por ele, com colisão, e o pé não patina;
##   "avanca_so" igual, mas só para a frente: o que o clipe recua fica no quadril (golpe não dá ré).
## fonte: o FBX, sem "Sword And Shield ". de/ate: recorte em segundos do original. ritmo: 1.2 = 20% mais
## rápido. Nos golpes o recorte corta a preparação longa do Mixamo, que atrasaria a resposta ao botão.
const CLIPES := {
	"Parado": {"fonte": "Idle (1)", "quadril": "fica", "laco": true},
	"Parado_Olha": {"fonte": "Idle", "quadril": "fica"},
	"Parado_Alonga": {"fonte": "Idle (2)", "quadril": "fica"},
	"Parado_Treina": {"fonte": "Idle (3)", "quadril": "fica"},
	# O corpo encara o cursor e anda para qualquer lado: uma corrida para cada direção.
	"Correr": {"fonte": "Run", "quadril": "esteira", "laco": true},
	"Correr_Costas": {"fonte": "Run (1)", "quadril": "esteira", "laco": true},
	"Correr_Esq": {"fonte": "Strafe (3)", "quadril": "esteira", "laco": true},
	"Correr_Dir": {"fonte": "Strafe (2)", "quadril": "esteira", "laco": true},
	"Guarda": {"fonte": "Block Idle", "quadril": "fica", "laco": true},
	"Passo_Esq": {"fonte": "Strafe (1)", "quadril": "esteira", "laco": true},
	"Passo_Dir": {"fonte": "Strafe", "quadril": "esteira", "laco": true},
	"Impacto": {"fonte": "Impact (1)", "quadril": "fica"},
	"Guarda_Impacto": {"fonte": "Impact", "quadril": "fica"},
	"Golpe_A": {"fonte": "Slash (1)", "quadril": "avanca_so", "de": 0.40, "ate": 1.08, "ritmo": 1.15},
	"Golpe_B": {"fonte": "Slash (4)", "quadril": "avanca_so", "de": 0.58, "ate": 1.20},
	"Golpe_C": {"fonte": "Slash (3)", "quadril": "avanca_so", "de": 0.42, "ate": 1.12, "ritmo": 0.95},
	"Golpe_Pesado": {"fonte": "Slash", "quadril": "avanca_so", "de": 0.35, "ate": 2.30, "ritmo": 1.1},
	"Morte_Frente": {"fonte": "Death", "quadril": "avanca"},
	"Morte_Costas": {"fonte": "Falling Forward Death", "quadril": "avanca"},
	"Morte_Fome": {"fonte": "Death (1)", "quadril": "avanca"},
}
## Pernas de um clipe com o tronco de outro. O tronco mantém a orientação que tinha no clipe dele, não a
## do quadril novo: assim o escudo continua cobrindo a frente enquanto as pernas andam.
const MISTURAS := {
	"Andar": {"pernas": "ual:Walk_Loop", "tronco": "Parado"},
	"Guarda_Frente": {"pernas": "ual:Walk_Loop", "tronco": "Guarda"},
	"Guarda_Esq": {"pernas": "Passo_Esq", "tronco": "Guarda"},
	"Guarda_Dir": {"pernas": "Passo_Dir", "tronco": "Guarda"},
}
const SO_PARA_MISTURA := ["Passo_Esq", "Passo_Dir"]                # não vão para a biblioteca

var _alvo: Redirecionar.Esqueleto


func _initialize() -> void:
	var cena := _abrir(ALVO, GLTFDocument.new(), GLTFState.new())
	_alvo = Redirecionar.Esqueleto.new(cena.find_children("*", "Skeleton3D", true, false)[0])
	var ual := load(UAL) as AnimationLibrary
	var prontos := {}
	for nome: String in CLIPES:
		var anim := _importar(nome, CLIPES[nome])
		if anim == null:
			quit(1)
			return
		prontos[nome] = anim
	for nome: String in MISTURAS:
		var m: Dictionary = MISTURAS[nome]
		var pernas: Animation = ual.get_animation(m.pernas.trim_prefix("ual:")) if m.pernas.begins_with("ual:") else prontos[m.pernas]
		prontos[nome] = Redirecionar.misturar(pernas, prontos[m.tronco], CAMINHO_ALVO, QUADRIL, COLUNA)
	var biblioteca := AnimationLibrary.new()
	for nome: String in prontos:
		if SO_PARA_MISTURA.has(nome):
			continue
		var anim: Animation = prontos[nome]
		if anim.loop_mode != Animation.LOOP_NONE and not anim.has_meta("velocidade"):
			anim.set_meta("velocidade", _velocidade_do_pe(anim))
		if anim.get_meta("velocidade", 0.0) > 0.5:
			anim.set_meta("fase", _fase_do_passo(anim))
		biblioteca.add_animation(nome, anim)
		var avanco: PackedVector2Array = anim.get_meta("avanco", PackedVector2Array())
		print("%-16s %.2f s  velocidade %.2f m/s  avanço %s" % [nome, anim.length, anim.get_meta("velocidade", 0.0),
			str(avanco[-1]) if not avanco.is_empty() else "-"])
	var erro := ResourceSaver.save(biblioteca, DESTINO, ResourceSaver.FLAG_COMPRESS)
	print("IMPORTADOS ", biblioteca.get_animation_list().size(), " -> ", DESTINO, " erro=", erro)
	cena.free()
	quit(0 if erro == OK else 1)


func _abrir(caminho: String, doc: GLTFDocument, estado: GLTFState) -> Node:
	if doc.append_from_file(ProjectSettings.globalize_path(caminho), estado) != OK:
		push_error("Não foi possível ler " + caminho)
		return null
	return doc.generate_scene(estado)


func _importar(nome: String, c: Dictionary) -> Animation:
	var arquivo: String = c.fonte + ".fbx"
	if not FileAccess.file_exists(PASTA + arquivo):
		arquivo = "Sword And Shield " + arquivo
	var cena := _abrir(PASTA + arquivo, FBXDocument.new(), FBXState.new())
	if cena == null:
		return null
	var fonte := Redirecionar.Esqueleto.new(cena.find_children("*", "Skeleton3D", true, false)[0])
	# O FBX do Mixamo traz dois takes; o "Take 001" é vazio (T-pose parada).
	var animador := cena.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	var original := animador.get_animation("mixamo_com")
	var mapa := {}
	for i in _alvo.no.get_bone_count():
		var osso := _alvo.no.get_bone_name(i)
		if fonte.no.find_bone(osso) >= 0:
			mapa[osso] = osso
	var anim := Redirecionar.converter(original, fonte, _alvo, mapa, {}, QUADRIL, QUADRIL, CAMINHO_ALVO)
	cena.free()
	anim = _recortar(anim, c.get("de", 0.0), c.get("ate", anim.length), c.get("ritmo", 1.0))
	anim.loop_mode = Animation.LOOP_LINEAR if c.get("laco", false) else Animation.LOOP_NONE
	match c.quadril:
		"esteira":
			_tirar_deriva(anim)
		"avanca":
			_separar_avanco(anim, false)
		"avanca_so":
			_separar_avanco(anim, true)
	return anim


## Cópia do trecho [de, ate], reamostrada a 30 quadros por segundo já no ritmo novo.
func _recortar(anim: Animation, de: float, ate: float, ritmo: float) -> Animation:
	var nova := Animation.new()
	nova.length = (ate - de) / ritmo
	var quadros := int(ceil(nova.length * Redirecionar.QPS - 0.001))
	for t in anim.get_track_count():
		var tipo := anim.track_get_type(t)
		var n := nova.add_track(tipo)
		nova.track_set_path(n, anim.track_get_path(t))
		for q in quadros + 1:
			var tempo := minf(q / Redirecionar.QPS, nova.length)
			if tipo == Animation.TYPE_ROTATION_3D:
				nova.rotation_track_insert_key(n, tempo, anim.rotation_track_interpolate(t, de + tempo * ritmo))
			else:
				nova.position_track_insert_key(n, tempo, anim.position_track_interpolate(t, de + tempo * ritmo))
	return nova


func _trilha(anim: Animation, osso: String, tipo: Animation.TrackType) -> int:
	return anim.find_track(NodePath(CAMINHO_ALVO + ":" + osso), tipo)


func _tirar_deriva(anim: Animation) -> void:
	var t := _trilha(anim, QUADRIL, Animation.TYPE_POSITION_3D)
	var ultimo := anim.track_get_key_count(t) - 1
	var deriva: Vector3 = anim.track_get_key_value(t, ultimo) - anim.track_get_key_value(t, 0)
	deriva.y = 0.0
	for k in ultimo + 1:
		var p: Vector3 = anim.track_get_key_value(t, k)
		anim.track_set_key_value(t, k, p - deriva * (anim.track_get_key_time(t, k) / anim.length))
	anim.set_meta("velocidade", deriva.length() / anim.length)


## O caminho do quadril no chão vai para o metadado (x = esquerda, y = frente) e o que sobra fica nele.
func _separar_avanco(anim: Animation, so_frente: bool) -> void:
	var t := _trilha(anim, QUADRIL, Animation.TYPE_POSITION_3D)
	var inicio: Vector3 = anim.track_get_key_value(t, 0)
	var avanco := PackedVector2Array()
	for k in anim.track_get_key_count(t):
		var p: Vector3 = anim.track_get_key_value(t, k)
		var andou := Vector2(p.x - inicio.x, p.z - inicio.z)
		if so_frente:
			andou = Vector2(0.0, maxf(andou.y, avanco[-1].y if k > 0 else 0.0))
		avanco.append(andou)
		anim.track_set_key_value(t, k, Vector3(p.x - inicio.x - andou.x, p.y, p.z - inicio.z - andou.y))
	anim.set_meta("avanco", avanco)


## Clipe que já veio sem deslocamento: a velocidade do passo é a do pé que está no chão, para trás.
func _velocidade_do_pe(anim: Animation) -> float:
	var velocidades: Array[float] = []
	var passo := 1.0 / Redirecionar.QPS
	for lado in ["Left", "Right"]:
		var osso := _alvo.no.find_bone("mixamorig_%sToeBase" % lado)
		var alturas: Array[float] = []
		var pontos: Array[Vector3] = []
		for q in int(anim.length * Redirecionar.QPS) + 1:
			var p := _posicao(anim, osso, q * passo)
			pontos.append(p)
			alturas.append(p.y)
		var chao: float = alturas.min() + 0.03
		for q in pontos.size() - 1:
			if alturas[q] < chao and alturas[q + 1] < chao:
				velocidades.append(Vector2(pontos[q + 1].x - pontos[q].x, pontos[q + 1].z - pontos[q].z).length() / passo)
	if velocidades.is_empty():
		return 0.0
	velocidades.sort()
	return velocidades[velocidades.size() / 2]


## Em que fração do laço o pé esquerdo está mais alto que o direito (a primeira harmônica da diferença
## de altura). O player casa as fases ao trocar de direção: o pé que estava no ar continua no ar.
func _fase_do_passo(anim: Animation) -> float:
	var esq := _alvo.no.find_bone("mixamorig_LeftToeBase")
	var dir := _alvo.no.find_bone("mixamorig_RightToeBase")
	var soma := Vector2.ZERO
	for i in 32:
		var tempo := anim.length * i / 32.0
		soma += Vector2.from_angle(TAU * i / 32.0) * (_posicao(anim, esq, tempo).y - _posicao(anim, dir, tempo).y)
	return fposmod(soma.angle() / TAU, 1.0)


func _posicao(anim: Animation, osso: int, tempo: float) -> Vector3:
	var total := Transform3D.IDENTITY
	while osso >= 0:
		var local := _alvo.no.get_bone_rest(osso)
		var nome := _alvo.no.get_bone_name(osso)
		var giro := _trilha(anim, nome, Animation.TYPE_ROTATION_3D)
		var pos := _trilha(anim, nome, Animation.TYPE_POSITION_3D)
		if giro >= 0:
			local.basis = Basis(anim.rotation_track_interpolate(giro, tempo))
		if pos >= 0:
			local.origin = anim.position_track_interpolate(pos, tempo)
		total = local * total
		osso = _alvo.pais[osso]
	return (_alvo.mundo * total).origin
