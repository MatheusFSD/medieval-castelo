extends RefCounted
## Passa uma animação de um esqueleto para outro (usado por converter_animacoes.gd e importar_mixamo.gd).
##
## Para cada osso mapeado, o osso do alvo faz, no mundo, o mesmo giro que o osso da fonte faz a partir
## do repouso dele:
##
##     giro_alvo(t) = giro_fonte(t) * repouso_fonte^-1 * ENCAIXE * repouso_alvo
##
## ENCAIXE diz que pose do alvo corresponde ao repouso da fonte. Com dois esqueletos em T-pose, ele é a
## identidade. Para a UAL, é o giro que o encaixe antigo (build_characters.py) aplicava em cada pedaço
## do corpo, lido de tools/heroi/encaixe_rio.json: assim cada clipe faz no boneco novo a mesma pose que
## fazia no antigo. Sem o arquivo, ele sai do alinhamento dos ossos dos dois repousos (o caminho para
## clipes do Mixamo baixados para outro personagem).
##
## Postura: braço mais junto do corpo, alguns graus (o vão da axila, ver aducao()).
##
## O quadril também anda: o deslocamento dele a partir do repouso, escalado pela razão entre as alturas
## do quadril dos dois esqueletos. Ossos sem par (pontas de dedo, topo da cabeça) ficam no repouso.

const QPS := 30.0   # quadros por segundo da amostragem
## graus: braço mais junto do corpo em todos os clipes. Com 0, o braço abaixado do Character_01 deixa
## um vão entre o braço e o peito (o dono reclamou); com 9 ele fecha, e nada atravessa o tronco
## (conferido na corrida e nos braços cruzados).
const ADUCAO_BRACO := 0.0


class Esqueleto:
	var no: Skeleton3D
	var mundo: Transform3D          # do esqueleto para o mundo
	var repouso: Array[Transform3D] = []   # repouso global de cada osso, no mundo
	var pais: PackedInt32Array

	func _init(esq: Skeleton3D) -> void:
		no = esq
		mundo = _mundo_de(esq)
		pais.resize(esq.get_bone_count())
		for i in esq.get_bone_count():
			pais[i] = esq.get_bone_parent(i)
			repouso.append(mundo * esq.get_bone_global_rest(i))

	static func _mundo_de(n: Node) -> Transform3D:
		# Sem depender de estar na árvore.
		var t := Transform3D.IDENTITY
		var atual: Node = n
		while atual != null:
			if atual is Node3D:
				t = (atual as Node3D).transform * t
			atual = atual.get_parent()
		return t

	func giro_repouso(i: int) -> Quaternion:
		return repouso[i].basis.orthonormalized().get_rotation_quaternion()


## Converte `anim` (trilhas da fonte) numa animação nova para o alvo.
## mapa: nome do osso do alvo -> nome do osso da fonte. encaixe: nome do osso da FONTE -> Quaternion
## (opcional, sem ele vale o alinhamento). quadril_alvo / quadril_fonte: os ossos que andam.
## caminho_alvo: o caminho do Skeleton3D do alvo, a partir da raiz do AnimationPlayer.
static func converter(anim: Animation, fonte: Esqueleto, alvo: Esqueleto, mapa: Dictionary, encaixe: Dictionary,
		quadril_alvo: String, quadril_fonte: String, caminho_alvo: String, ajuste := {}) -> Animation:
	## ajuste: nome do osso do ALVO -> Quaternion, um giro fixo (no mundo, no repouso do alvo) somado
	## em todos os quadros. Serve para acertar a postura (ver ADUCAO_BRACO).
	var esq_f := fonte.no
	var esq_a := alvo.no
	var n_f := esq_f.get_bone_count()
	var n_a := esq_a.get_bone_count()
	# trilhas da fonte por osso
	var trilha_giro := PackedInt32Array(); trilha_giro.resize(n_f); trilha_giro.fill(-1)
	var trilha_pos := PackedInt32Array(); trilha_pos.resize(n_f); trilha_pos.fill(-1)
	for t in anim.get_track_count():
		var partes := String(anim.track_get_path(t)).split(":")
		if partes.size() < 2:
			continue
		var osso := esq_f.find_bone(partes[1])
		if osso < 0:
			continue
		if anim.track_get_type(t) == Animation.TYPE_ROTATION_3D:
			trilha_giro[osso] = t
		elif anim.track_get_type(t) == Animation.TYPE_POSITION_3D:
			trilha_pos[osso] = t

	# par de cada osso do alvo e o encaixe dele
	var par := PackedInt32Array(); par.resize(n_a); par.fill(-1)
	var fixo: Array[Quaternion] = []   # repouso_fonte^-1 * ENCAIXE * repouso_alvo, por osso do alvo
	fixo.resize(n_a)
	for i in n_a:
		var nome := esq_a.get_bone_name(i)
		if not mapa.has(nome):
			continue
		var j := esq_f.find_bone(String(mapa[nome]))
		if j < 0:
			continue
		par[i] = j
	for i in n_a:
		if par[i] < 0:
			continue
		var j := par[i]
		var enc: Quaternion = encaixe[esq_f.get_bone_name(j)] if encaixe.has(esq_f.get_bone_name(j)) else _alinhar(fonte, alvo, i, par)
		var extra: Quaternion = ajuste.get(esq_a.get_bone_name(i), Quaternion())
		fixo[i] = fonte.giro_repouso(j).inverse() * enc * extra * alvo.giro_repouso(i)
	var qa := esq_a.find_bone(quadril_alvo)
	var qf := esq_f.find_bone(quadril_fonte)
	var razao := alvo.repouso[qa].origin.y / maxf(fonte.repouso[qf].origin.y, 0.0001)
	var giro_mundo_a := alvo.mundo.basis.orthonormalized().get_rotation_quaternion()

	var nova := Animation.new()
	nova.length = anim.length
	nova.loop_mode = anim.loop_mode
	var trilhas := PackedInt32Array(); trilhas.resize(n_a); trilhas.fill(-1)
	for i in n_a:
		if par[i] >= 0:
			trilhas[i] = nova.add_track(Animation.TYPE_ROTATION_3D)
			nova.track_set_path(trilhas[i], NodePath(caminho_alvo + ":" + esq_a.get_bone_name(i)))
	var trilha_quadril := nova.add_track(Animation.TYPE_POSITION_3D)
	nova.track_set_path(trilha_quadril, NodePath(caminho_alvo + ":" + quadril_alvo))

	var quadros := maxi(1, int(ceil(anim.length * QPS - 0.001)))
	var anterior: Array[Quaternion] = []
	anterior.resize(n_a)
	var global_f: Array[Transform3D] = []
	global_f.resize(n_f)
	var giro_a: Array[Quaternion] = []
	giro_a.resize(n_a)
	for q in quadros + 1:
		var tempo := minf(q / QPS, anim.length)
		# pose da fonte, no mundo
		for j in n_f:
			var local := esq_f.get_bone_rest(j)
			var giro := local.basis.get_rotation_quaternion()
			var escala := local.basis.get_scale()
			var pos := local.origin
			if trilha_giro[j] >= 0:
				giro = anim.rotation_track_interpolate(trilha_giro[j], tempo)
			if trilha_pos[j] >= 0:
				pos = anim.position_track_interpolate(trilha_pos[j], tempo)
			var t := Transform3D(Basis(giro).scaled(escala), pos)
			var pai := fonte.pais[j]
			global_f[j] = (global_f[pai] * t) if pai >= 0 else (fonte.mundo * t)
		# pose do alvo, do pai para o filho
		for i in n_a:
			var pai := alvo.pais[i]
			var giro_pai := giro_a[pai] if pai >= 0 else giro_mundo_a
			if par[i] >= 0:
				giro_a[i] = global_f[par[i]].basis.orthonormalized().get_rotation_quaternion() * fixo[i]
				var local := (giro_pai.inverse() * giro_a[i]).normalized()
				if anterior[i] != Quaternion() and anterior[i].dot(local) < 0.0:
					local = -local
				anterior[i] = local
				nova.rotation_track_insert_key(trilhas[i], tempo, local)
			else:
				giro_a[i] = giro_pai * esq_a.get_bone_rest(i).basis.get_rotation_quaternion()
		var anda := (global_f[qf].origin - fonte.repouso[qf].origin) * razao
		var mundo_q := alvo.repouso[qa].origin + anda
		var pai_q := alvo.pais[qa]
		var base := alvo.mundo
		if pai_q >= 0:
			base = alvo.mundo * esq_a.get_bone_global_rest(pai_q)   # o pai do quadril não anda
		nova.position_track_insert_key(trilha_quadril, tempo, base.affine_inverse() * mundo_q)
	return nova


## Giro que leva o osso, no repouso do alvo, à posição dele no repouso da fonte. As direções vêm dos
## filhos que têm par nos dois esqueletos (a ordem dos filhos muda de um arquivo para outro: no X Bot
## do site, o 1º filho do quadril é a coluna; no nosso, a coxa). Com dois filhos em direções
## diferentes (quadril, peito), o giro sai inteiro, com a torção; com um, só a inclinação.
static func _alinhar(fonte: Esqueleto, alvo: Esqueleto, i: int, par: PackedInt32Array) -> Quaternion:
	var j := par[i]
	var pares: Array[PackedVector3Array] = []   # [direção no alvo, direção na fonte]
	for c in alvo.no.get_bone_children(i):
		if par[c] < 0:
			continue
		var filho_f := par[c]
		# Na mão em luva do Character_01 só existe HandIndex1 (no centro da palma), enquanto no X Bot do
		# Mixamo o centro da palma é HandMiddle1 (HandIndex1 abre ~18° para o lado do indicador).
		if alvo.no.get_bone_name(i).ends_with("Hand"):
			var meio := fonte.no.find_bone(fonte.no.get_bone_name(filho_f).replace("HandIndex1", "HandMiddle1"))
			if meio >= 0:
				filho_f = meio
		var da := alvo.repouso[c].origin - alvo.repouso[i].origin
		var df := fonte.repouso[filho_f].origin - fonte.repouso[j].origin
		if da.length() > 0.0001 and df.length() > 0.0001:
			pares.append(PackedVector3Array([da.normalized(), df.normalized()]))
	if pares.is_empty():
		return Quaternion()
	var a1 := pares[0][0]
	var f1 := pares[0][1]
	for p in pares.slice(1):
		if absf(p[0].dot(a1)) < 0.95:
			var ba := _base(a1, p[0])
			var bf := _base(f1, p[1])
			return (bf * ba.transposed()).get_rotation_quaternion()
	return Quaternion(a1, f1)


static func _base(x: Vector3, outro: Vector3) -> Basis:
	var z := x.cross(outro).normalized()
	return Basis(x, z.cross(x).normalized(), z)


## Giro que fecha os braços N graus junto do corpo (no repouso do alvo, de frente para +z: o braço
## esquerdo fica em +x). Com o braço abaixado, a axila do Character_01 deixa um vão; com alguns graus
## a menos de abertura ele some, e os braços levantados quase não mudam.
static func aducao(graus: float) -> Dictionary:
	var a := deg_to_rad(graus)
	return {"mixamorig_LeftArm": Quaternion(Vector3.BACK, -a), "mixamorig_RightArm": Quaternion(Vector3.BACK, a)}


## Pernas (e quadril) de um clipe com o tronco de outro. O tronco mantém a orientação que tinha no clipe
## dele, não a do quadril novo: é o que deixa o escudo cobrir a frente enquanto as pernas andam.
static func misturar(pernas: Animation, tronco: Animation, caminho: String, quadril: String, coluna: String) -> Animation:
	var nova := Animation.new()
	nova.length = pernas.length
	nova.loop_mode = Animation.LOOP_LINEAR
	for t in pernas.get_track_count():
		if CorpoHeroi.osso_inferior(String(pernas.track_get_path(t)).get_slice(":", 1)):
			pernas.copy_track(t, nova)
	var osso_quadril := NodePath(caminho + ":" + quadril)
	var giro_p := pernas.find_track(osso_quadril, Animation.TYPE_ROTATION_3D)
	var giro_t := tronco.find_track(osso_quadril, Animation.TYPE_ROTATION_3D)
	# O ciclo do tronco é esticado ao do passo, para o laço não dar salto.
	var escala := tronco.length / nova.length
	var quadros := int(ceil(nova.length * QPS - 0.001))
	for t in tronco.get_track_count():
		var osso := String(tronco.track_get_path(t)).get_slice(":", 1)
		if CorpoHeroi.osso_inferior(osso):
			continue
		var n := nova.add_track(Animation.TYPE_ROTATION_3D)
		nova.track_set_path(n, tronco.track_get_path(t))
		for q in quadros + 1:
			var tempo := minf(q / QPS, nova.length)
			var giro := tronco.rotation_track_interpolate(t, tempo * escala)
			if osso == coluna:
				giro = pernas.rotation_track_interpolate(giro_p, tempo).inverse() \
					* tronco.rotation_track_interpolate(giro_t, tempo * escala) * giro
			nova.rotation_track_insert_key(n, tempo, giro.normalized())
	if pernas.has_meta("velocidade"):
		nova.set_meta("velocidade", pernas.get_meta("velocidade"))
	return nova
