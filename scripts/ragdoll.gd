class_name Ragdoll
extends RefCounted
## O corpo mole na morte, trazido do "fall guys round 6". Quando um faminto morre (e não foi cortado ao
## meio), a animação larga o esqueleto e a física assume: onze corpos (quadril, peito, cabeça, braços,
## antebraços, coxas, canelas) presos por juntas cônicas, criados por código na pose daquele instante,
## com a velocidade que ele tinha e o impulso do golpe que o matou.
##
## Ficou de fora o que só servia lá: o derrubado vivo que se levanta, e a conversão da câmera lenta (aqui
## ela é Engine.time_scale, que a física já acompanha sozinha).
##
## Custo: os corpos só batem no mundo, não entre si nem em gente. No máximo MAX_ATIVOS ao mesmo tempo;
## cada um vira estátua (pose parada, sem física) depois de VIDA segundos, ou antes, se um mais novo
## precisa da vaga. Quem conta o tempo é o nó Gore, por passo().

const MAX_ATIVOS := 8
const VIDA := 5.0                # s de física antes de virar estátua
const NO_RESTO := 0.45           # fração do impulso que chega a quem não é peito nem cabeça: o corpo tomba
## Pancada num ponto (golpe): m/s no osso atingido, giro (rad/s) em volta da junta dele e quanto chega aos
## vizinhos do tronco. O resto do corpo fica para trás na mesma medida (a soma é zero): a pancada dobra o
## corpo sem mudar para onde ele vai.
const GOLPE_VEL := 1.6
const GOLPE_GIRO := 5.0
const GOLPE_QUEDA := [1.0, 0.35, 0.05]
const GOLPE_BRACOS := 0.5        # fração do peito
const GOLPE_PERNAS := 0.4        # fração do quadril
## Ossos com corpo: nome, raio (m), comprimento (m, no eixo Y do osso), massa (kg), abertura da junta
## (graus) e torção (graus). O quadril é a raiz (sem junta). Os três primeiros são o tronco.
const OSSOS := [
	["mixamorig_Hips", 0.14, 0.20, 12.0, 0.0, 0.0],
	["mixamorig_Spine1", 0.15, 0.34, 14.0, 24.0, 15.0],
	["mixamorig_Head", 0.11, 0.21, 5.0, 40.0, 30.0],
	["mixamorig_LeftArm", 0.055, 0.24, 2.5, 80.0, 30.0],
	["mixamorig_LeftForeArm", 0.045, 0.34, 1.8, 70.0, 10.0],
	["mixamorig_RightArm", 0.055, 0.24, 2.5, 80.0, 30.0],
	["mixamorig_RightForeArm", 0.045, 0.34, 1.8, 70.0, 10.0],
	["mixamorig_LeftUpLeg", 0.075, 0.44, 8.0, 55.0, 15.0],
	["mixamorig_LeftLeg", 0.06, 0.45, 4.5, 60.0, 5.0],
	["mixamorig_RightUpLeg", 0.075, 0.44, 8.0, 55.0, 15.0],
	["mixamorig_RightLeg", 0.06, 0.45, 4.5, 60.0, 5.0]]

static var ativos: Array[Ragdoll] = []

var esqueleto: Skeleton3D
var simulador: PhysicalBoneSimulator3D
var corpos: Array[PhysicalBone3D] = []
var idade := 0.0
var vivo := false                # ainda com física (não virou estátua)


## Cria os corpos na pose atual e solta: todos com a velocidade de quem morreu, e o impulso do golpe mais
## forte no peito e na cabeça (o tronco gira, os membros vão atrás).
static func soltar(sk: Skeleton3D, velocidade: Vector3, impulso: Vector3) -> Ragdoll:
	var r := Ragdoll.new()
	r.esqueleto = sk
	_desencostar(sk)
	r.simulador = PhysicalBoneSimulator3D.new()
	r.simulador.name = "Ragdoll"
	sk.add_child(r.simulador)
	for o in OSSOS:
		var osso := sk.find_bone(o[0])
		if osso >= 0:
			r._criar_corpo(osso, o)
	r.simulador.physical_bones_start_simulation()
	for i in r.corpos.size():
		r.corpos[i].linear_velocity = velocidade + impulso * (1.0 if i == 1 or i == 2 else NO_RESTO)
	r.vivo = true
	ativos.append(r)
	while ativos.size() > MAX_ATIVOS:
		(ativos.pop_front() as Ragdoll).congelar()
	return r


## A animação atravessa parede: um braço esticado entra na pedra. Solto assim, o corpo ficaria pendurado por
## ele. Antes de soltar, afasta o esqueleto o bastante para todos os ossos ficarem do lado de cá.
static func _desencostar(sk: Skeleton3D) -> void:
	var raio := PhysicsRayQueryParameters3D.new()
	raio.collision_mask = 1
	var eixo := sk.global_position
	var espaco := sk.get_world_3d().direct_space_state
	for passada in 2:                # duas: numa quina há duas paredes
		var empurra := Vector3.ZERO
		for o in OSSOS:
			var osso := sk.find_bone(o[0])
			if osso < 0:
				continue
			var pose := sk.global_transform * sk.get_bone_global_pose(osso)
			for ponta: Vector3 in [pose.origin, pose * Vector3(0, float(o[2]) / pose.basis.y.length(), 0)]:
				raio.from = Vector3(eixo.x, ponta.y, eixo.z)
				var fora := ponta - raio.from
				if fora.length_squared() < 0.0001:
					continue
				raio.to = ponta + fora.normalized() * (float(o[1]) + 0.02)
				var bateu := espaco.intersect_ray(raio)
				if bateu.is_empty() or absf((bateu.normal as Vector3).y) > 0.5:
					continue
				var n: Vector3 = bateu.normal
				var dentro := n.dot((bateu.position as Vector3) - ponta) + float(o[1]) + 0.02
				if dentro > empurra.length():
					empurra = n * dentro
		if empurra == Vector3.ZERO:
			return
		sk.global_position += Vector3(empurra.x, 0, empurra.z)


func _criar_corpo(osso: int, o: Array) -> void:
	var raio: float = o[1]
	var comprimento: float = o[2]
	var pb := PhysicalBone3D.new()
	pb.name = "Corpo_" + String(o[0])
	pb.bone_name = o[0]
	# O corpo no meio do osso; a junta na ponta de onde o osso sai, girada para que o eixo X dela (o da
	# torção na junta cônica) fique ao longo do osso (o Y).
	pb.body_offset = Transform3D(Basis.IDENTITY, Vector3(0, comprimento / 2.0, 0))
	pb.joint_offset = Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(0, -comprimento / 2.0, 0))
	pb.mass = o[3]
	pb.friction = 0.9
	pb.bounce = 0.05
	pb.linear_damp = 0.15
	pb.angular_damp = 1.5
	pb.can_sleep = true
	pb.collision_layer = 0       # ninguém tropeça no morto
	pb.collision_mask = 1        # só o mundo
	if float(o[4]) > 0.0:
		pb.joint_type = PhysicalBone3D.JOINT_TYPE_CONE
		pb.set("joint_constraints/swing_span", float(o[4]))
		pb.set("joint_constraints/twist_span", float(o[5]))
	var forma := CollisionShape3D.new()
	if corpos.size() == 2:       # a cabeça
		var esfera := SphereShape3D.new()
		esfera.radius = raio
		forma.shape = esfera
	else:
		var capsula := CapsuleShape3D.new()
		capsula.radius = raio
		capsula.height = maxf(comprimento, raio * 2.0 + 0.01)
		forma.shape = capsula
	pb.add_child(forma)
	simulador.add_child(pb)
	pb.global_transform = esqueleto.global_transform * esqueleto.get_bone_global_pose(osso) * pb.body_offset
	corpos.append(pb)


## O ponto do contato decide a reação: na cabeça, ela vai para trás e o corpo tomba atrás; na barriga, o
## tronco recua e a cabeça e as pernas ficam (o corpo dobra).
func golpe(contato: Vector3, direcao: Vector3, forca: float) -> void:
	if not vivo or corpos.size() < OSSOS.size() or direcao.length_squared() < 0.0001:
		return
	var d := direcao.normalized()
	var perto := 0
	for i in 3:
		if corpos[i].global_position.distance_squared_to(contato) < corpos[perto].global_position.distance_squared_to(contato):
			perto = i
	var pesos: Array[float] = []
	var soma := 0.0
	var massa := 0.0
	for i in corpos.size():
		var w: float
		if i < 3:
			w = GOLPE_QUEDA[absi(i - perto)]
		elif "Arm" in String(corpos[i].bone_name):
			w = float(GOLPE_QUEDA[absi(1 - perto)]) * GOLPE_BRACOS
		else:
			w = float(GOLPE_QUEDA[perto]) * GOLPE_PERNAS
		pesos.append(w)
		soma += w * corpos[i].mass
		massa += corpos[i].mass
	for i in corpos.size():
		var pb := corpos[i]
		pb.linear_velocity += d * GOLPE_VEL * forca * (pesos[i] - soma / massa)
		if i < 3:
			var junta := (pb.global_transform * pb.body_offset.affine_inverse()).origin
			var r := contato - junta
			pb.angular_velocity += (r.cross(d) / maxf(r.length(), 0.05)) * GOLPE_GIRO * forca * pesos[i]


## Vira estátua: a pose em que a física deixou o corpo fica no esqueleto e a física desliga. A pose vem dos
## corpos físicos: get_bone_global_pose devolve a da animação, e a estátua ficaria de pé.
func congelar() -> void:
	if not vivo:
		return
	vivo = false
	if not is_instance_valid(esqueleto) or not is_instance_valid(simulador):
		return
	var sk := esqueleto
	var para_esqueleto := sk.global_transform.affine_inverse()
	var fisica := {}
	for pb in corpos:
		var osso := sk.find_bone(pb.bone_name)
		var t: Transform3D = para_esqueleto * pb.global_transform * pb.body_offset.affine_inverse()
		# O corpo físico não tem escala; a do osso volta.
		t.basis = t.basis.orthonormalized() * Basis.from_scale(sk.get_bone_global_pose(osso).basis.get_scale())
		fisica[osso] = t
	var globais: Array[Transform3D] = []
	globais.resize(sk.get_bone_count())
	var locais := globais.duplicate()
	var fila := Array(sk.get_parentless_bones())
	while not fila.is_empty():   # cada pai antes dos filhos
		var i: int = fila.pop_front()
		fila.append_array(Array(sk.get_bone_children(i)))
		var pai := sk.get_bone_parent(i)
		var do_pai := Transform3D.IDENTITY if pai < 0 else globais[pai]
		globais[i] = fisica[i] if fisica.has(i) else do_pai * sk.get_bone_pose(i)
		locais[i] = do_pai.affine_inverse() * globais[i]
	simulador.physical_bones_stop_simulation()
	simulador.queue_free()
	for i in sk.get_bone_count():
		sk.set_bone_pose(i, locais[i])
	corpos.clear()


## Onde o corpo está (o quadril): é ali que a poça se abre.
func centro() -> Vector3:
	if vivo and not corpos.is_empty() and is_instance_valid(corpos[0]):
		return corpos[0].global_position
	if not is_instance_valid(esqueleto):
		return Vector3.ZERO
	return esqueleto.global_transform * esqueleto.get_bone_global_pose(esqueleto.find_bone(OSSOS[0][0])).origin


static func passo(delta: float) -> void:
	for i in range(ativos.size() - 1, -1, -1):
		var r := ativos[i]
		if not r.vivo or not is_instance_valid(r.esqueleto) or not is_instance_valid(r.simulador):
			ativos.remove_at(i)      # a cena foi trocada
			continue
		r.idade += delta
		if r.idade > VIDA:
			r.congelar()
			ativos.remove_at(i)
