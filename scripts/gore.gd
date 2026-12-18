class_name Gore
extends Node3D
## Desmembramento e sangue (portado e simplificado de hard boyled/scripts/combat_effects.gd).
## Os pedaços vêm de BodyParts (malha original dividida por região); aqui eles voam com
## gravidade, giram, quicam, deitam no chão e ficam lá.
##
## O SANGUE veio do "fall guys round 6" (combat_effects.gd e os dois shaders): gotas que esticam na
## direção do voo, manchas de borda orgânica e molhada, poça que se abre sob o corpo, tocos que bombeiam
## cada vez mais fraco. O que mudou aqui: a parede. Lá se testava cada gota contra os blocos da pista a
## cada quadro; aqui é UM raio por gota, no lançamento. No plano ela anda sempre em linha reta, então
## basta saber a que distância está a primeira parede.

const BodyParts = preload("res://scripts/body_parts.gd")

const SHADER_GOTA := preload("res://shaders/gota_sangue.gdshader")
const SHADER_MANCHA := preload("res://shaders/mancha_sangue.gdshader")

const MAX_PEDACOS := 160
const MAX_GOTAS := 320
const MAX_MANCHAS := 2000        # cheio, a mais antiga é sobrescrita
const GOTA_GRAVIDADE := 11.5     # m/s²: um pouco acima da real, o sangue pesa
const GOTA_VIDA := 2.2           # s
const SANGUE_POCA := Color("8a0814")     # a poça do morto
const SANGUE_GOLPE := Color("a10a18")    # a manchinha do golpe que não mata
const SANGUE_MOLHADO := Color("940c18")  # o que cada gota deixa no chão
const TRIPAS := [Color("480a10"), Color("6e2a28")]
const TRIPA_VIDA := 30.0         # s até os pedacinhos do corte ao meio sumirem
const ESCALA_MANCHA := 3.4       # no shader a borda média fica a 0,3 da escala do quad
const RECORTE_GOTA := 0.4        # a manchinha de uma gota é quase redonda; a poça (1) tem a borda recortada
const BORDA_MAX := 1.3           # até onde a borda recortada chega, em raios da poça
const ACIMA_DO_CHAO := 0.02      # m: folga para a mancha não brigar com o piso
const RAIO_POCA := 0.62          # m
const POCA_ABRE := 0.9           # s para a poça se espalhar
const POCA_NASCE := 0.25         # fração do tamanho com que ela começa
const POCA_ESPERA := 0.5         # s entre a morte e a poça: o corpo ainda desliza com o golpe
const JATO_INTERVALO := 0.045    # s entre duas gotas de um toco
const DEVOLVE := -0.2            # quanto da velocidade sobra, ao contrário, ao bater na parede

## De onde vêm a altura e a inclinação do chão. O padrão é o relevo da praça; o castelo, que tem sala em
## cima de sala, põe a dele antes de o nó entrar na cena. Recebem a posição inteira (Vector3).
var altura_do_chao := func(p: Vector3) -> float: return Terreno.altura_em(p.x, p.z)
var normal_do_chao := func(p: Vector3) -> Vector3: return Terreno.normal_em(p.x, p.z)
var area := AABB(Vector3(-60, -3, -60), Vector3(120, 10, 120))      # o mapa todo

var _pedacos: Array[Dictionary] = []   # só membros arrancados (cada um é uma malha própria)
var _jatos: Array[Dictionary] = []
var _pocas: Array[Dictionary] = []     # as que ainda vão nascer ou estão se abrindo
## Gotas e manchas de sangue são MultiMeshes: uma chamada de desenho cada, não importa quantas.
var _gotas: Array[Dictionary] = []     # {pos, v, tam, idade, livre}; livre = metros até a parede
var _gotas_mm: MultiMesh
var _manchas_mm: MultiMesh
var _manchas_n := 0                    # manchas desenhadas (até MAX_MANCHAS)
var _manchas_prox := 0                 # próximo índice: sobrescreve a mais antiga ao encher
var _rng := RandomNumberGenerator.new()
var _cubo := BoxMesh.new()
var _materiais := {}
var _raio := PhysicsRayQueryParameters3D.new()


func _ready() -> void:
	add_to_group("gore")
	_rng.randomize()
	_cubo.size = Vector3.ONE
	_raio.collision_mask = 1          # só o mundo: gente não segura sangue
	var quad := QuadMesh.new()        # virado para a câmera e esticado no shader
	quad.size = Vector2.ONE
	_gotas_mm = _criar_multimesh("GotasDeSangue", quad, MAX_GOTAS, false, SHADER_GOTA)
	var plano := PlaneMesh.new()      # deitado; a forma vem toda do shader
	plano.size = Vector2.ONE
	_manchas_mm = _criar_multimesh("ManchasDeSangue", plano, MAX_MANCHAS, true, SHADER_MANCHA)


## MultiMesh que cobre o mapa todo (a caixa de culling não precisa ser recalculada a cada gota).
func _criar_multimesh(nome: String, malha: Mesh, capacidade: int, com_cores: bool, shader: Shader) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = com_cores
	mm.use_custom_data = true
	mm.mesh = malha
	mm.instance_count = capacidade
	mm.visible_instance_count = 0
	mm.custom_aabb = area
	var no := MultiMeshInstance3D.new()
	no.name = nome
	no.multimesh = mm
	var material := ShaderMaterial.new()
	material.shader = shader
	no.material_override = material
	no.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(no)
	return mm


func _material(cor: Color) -> StandardMaterial3D:
	if not _materiais.has(cor):
		var m := StandardMaterial3D.new()
		m.albedo_color = cor
		m.roughness = 0.35
		_materiais[cor] = m
	return _materiais[cor]


## Arranca uma região ("head", "arm_l", "arm_r", "leg_l", "leg_r") e a joga na direção do golpe.
func desmembrar(corpo, regiao: String, direcao: Vector3) -> void:
	var fragmentos: Array[MeshInstance3D] = corpo.detach(regiao)
	if fragmentos.is_empty():
		return
	var impulso := Vector3(direcao.x, 0, direcao.z).normalized()
	var centro := Vector3.ZERO
	for f in fragmentos:
		centro += f.position
		_abrir_espaco()
		add_child(f)
		var v: Vector3
		var giro: Vector3
		if regiao == "head":
			# Decapitação: a cabeça sai inteira num arco baixo e rola na direção do golpe.
			v = impulso * _rng.randf_range(1.2, 2.4) + Vector3(_rng.randf_range(-0.5, 0.5), _rng.randf_range(1.4, 2.6), _rng.randf_range(-0.5, 0.5))
			giro = Vector3.UP.cross(impulso).normalized() * _rng.randf_range(5.0, 8.0)
		else:
			v = impulso * _rng.randf_range(1.6, 3.7) + Vector3(_rng.randf_range(-1.6, 1.6), _rng.randf_range(2.2, 4.8), _rng.randf_range(-1.6, 1.6))
			giro = Vector3(_rng.randf_range(-6, 6), _rng.randf_range(-6, 6), _rng.randf_range(-6, 6))
		_pedacos.append({"no": f, "v": v, "vida": INF, "pousou": false, "sangue": false, "membro": true, "giro": giro, "rastro": 0.5, "livre": _ate_a_parede(f.position, v)})
	centro /= fragmentos.size()
	for i in (14 if regiao == "head" else 8):
		var v := impulso * _rng.randf_range(1, 3) + Vector3(_rng.randf_range(-2, 2), _rng.randf_range(1, 3.8), _rng.randf_range(-2, 2))
		gota(centro, v, _rng.randf_range(0.045, 0.1))
	# O toco jorra por um instante; o pescoço jorra mais.
	if not corpo.wounds.is_empty():
		_jatos.append({"no": corpo.wounds[-1], "cima": true, "tempo": 1.5 if regiao == "head" else 0.8, "relogio": 0.0})


## Corte na cintura: a parte de cima voa tombando; as pernas ficam em pé um instante e caem.
func cortar_ao_meio(corpo, direcao: Vector3) -> bool:
	var corte: Dictionary = corpo.cut_in_half()
	if corte.is_empty():
		return false
	var superior: MeshInstance3D = corte.upper
	var impulso := Vector3(direcao.x, 0, direcao.z).normalized()
	_abrir_espaco()
	add_child(superior)
	var v := impulso * _rng.randf_range(2.2, 3.4) + Vector3(0, _rng.randf_range(2.6, 3.6), 0)
	_pedacos.append({"no": superior, "v": v, "vida": INF, "pousou": false, "sangue": false, "membro": true,
		"tombo": Vector3.UP.cross(impulso).normalized() * _rng.randf_range(6.5, 9.0), "giro": Vector3.ZERO,
		"rastro": 0.8, "livre": _ate_a_parede(superior.position, v)})
	var cintura: Vector3 = (corte.stump as Node3D).global_position
	for i in 26:
		gota(cintura, impulso * _rng.randf_range(0.5, 2.6) + Vector3(_rng.randf_range(-2, 2), _rng.randf_range(1.5, 4.5), _rng.randf_range(-2, 2)),
			_rng.randf_range(0.045, 0.105))
	for i in 6:
		_tripa(cintura, impulso * _rng.randf_range(0.8, 2.4) + Vector3(_rng.randf_range(-1.4, 1.4), _rng.randf_range(1.4, 3.2), _rng.randf_range(-1.4, 1.4)), i)
	_jatos.append({"no": corte.stump, "cima": true, "tempo": 1.3, "relogio": 0.0})
	_jatos.append({"no": superior.get_node("Cut"), "cima": false, "tempo": 0.9, "relogio": 0.0})
	return true


## Pedacinho solto do corte na cintura: cai, fica um tempo e some encolhendo.
func _tripa(pos: Vector3, v: Vector3, i: int) -> void:
	var no := MeshInstance3D.new()
	no.mesh = _cubo
	no.material_override = _material(TRIPAS[i % TRIPAS.size()])
	_abrir_espaco()
	add_child(no)
	no.scale = Vector3(_rng.randf_range(0.07, 0.12), 0.06, _rng.randf_range(0.12, 0.24))
	no.position = pos
	_pedacos.append({"no": no, "v": v, "vida": TRIPA_VIDA, "pousou": false, "membro": false, "tamanho": no.scale,
		"giro": Vector3(9, 0, 7), "livre": _ate_a_parede(pos, v)})


## Golpe que acerta a carne: o sangue sai no sentido do golpe. Um golpe `pesado` já deixa a sua mancha.
func respingar(ponto: Vector3, direcao: Vector3, quantas: int, pesado := false) -> void:
	var d := Vector3(direcao.x, 0, direcao.z).normalized()
	for i in quantas:
		gota(ponto, d * _rng.randf_range(1.5, 3.6) + Vector3(_rng.randf_range(-1.2, 1.2), _rng.randf_range(1.0, 2.6), _rng.randf_range(-1.2, 1.2)),
			_rng.randf_range(0.04, 0.075))
	if pesado and _ate_a_parede(ponto, d) > 0.6:
		_abrir_poca(ponto + d * 0.45, 0.18, SANGUE_GOLPE, 0.35)


## Morte que corta: jorro no sentido do golpe, respingos no chão e a poça que se abre sob o corpo.
func sangrar(corpo: Node3D, direcao: Vector3) -> void:
	var d := Vector3(direcao.x, 0, direcao.z).normalized()
	var peito := corpo.global_position + Vector3(0, 1.05, 0)
	for i in 14:
		var lado := Vector3.RIGHT.rotated(Vector3.UP, _rng.randf() * TAU) * _rng.randf_range(0.3, 2.1)
		gota(peito, d * _rng.randf_range(1.1, 3.5) + lado + Vector3(0, _rng.randf_range(1, 3.3), 0), _rng.randf_range(0.045, 0.085))
	for i in 7:
		var longe := d * _rng.randf_range(0.35, 1.45) + Vector3.RIGHT.rotated(Vector3.UP, _rng.randf() * TAU) * 0.35
		if _ate_a_parede(peito, longe) > longe.length() + 0.1:
			mancha(corpo.global_position + longe, _rng.randf_range(0.045, 0.15))
	_pocas.append({"corpo": corpo, "espera": POCA_ESPERA})


## Uma gota em voo. `tam` = escala no shader; o raio que se vê é ~0,72 dela.
func gota(pos: Vector3, v: Vector3, tam := 0.06) -> void:
	if _gotas.size() >= MAX_GOTAS:
		_gotas.pop_front()
	_gotas.append({"pos": pos, "v": v, "tam": tam, "idade": 0.0, "livre": _ate_a_parede(pos, v)})


## Metros livres no plano, a partir de `pos` no rumo de `v`, até a primeira parede (INF se não há).
func _ate_a_parede(pos: Vector3, v: Vector3) -> float:
	var rumo := Vector3(v.x, 0, v.z)
	if rumo.length_squared() < 0.0001 or not is_inside_tree():
		return INF
	_raio.from = pos
	_raio.to = pos + rumo.normalized() * maxf(rumo.length() * 1.5, 1.0)
	var bateu := get_world_3d().direct_space_state.intersect_ray(_raio)
	# Só parede: um degrau ou uma rampa no caminho é chão, e quem cuida do chão é altura_do_chao.
	if bateu.is_empty() or absf((bateu.normal as Vector3).y) > 0.5:
		return INF
	return pos.distance_to(bateu.position)


## Anda no plano até a parede; nela, volta de leve e escorre. Serve às gotas e aos pedaços.
func _andar(quem: Dictionary, pos: Vector3, delta: float, folga: float) -> Vector3:
	var depois: Vector3 = pos + quem.v * delta
	quem.livre -= Vector2(quem.v.x, quem.v.z).length() * delta
	if quem.livre <= folga:
		depois.x = pos.x
		depois.z = pos.z
		quem.v.x *= DEVOLVE
		quem.v.z *= DEVOLVE
		quem.livre = INF
	return depois


## Mancha no chão. `raio` = raio médio da borda (m). Devolve o índice dela no MultiMesh.
func mancha(pos: Vector3, raio: float, cor := SANGUE_MOLHADO, poca := false, abertura := 1.0) -> int:
	var i := _manchas_prox
	_manchas_mm.set_instance_color(i, cor)
	_manchas_mm.set_instance_custom_data(i, Color(_rng.randf() * 100.0, 1.0 if poca else 0.0, 1.0 if poca else RECORTE_GOTA, 0.0))
	_manchas_mm.set_instance_transform(i, _deitada(pos, raio * abertura, i))
	_manchas_prox = (_manchas_prox + 1) % MAX_MANCHAS
	_manchas_n = mini(_manchas_n + 1, MAX_MANCHAS)
	_manchas_mm.visible_instance_count = _manchas_n
	return i


## Deitada sobre o relevo: acompanha a inclinação do chão. O giro sai do índice, para a poça não rodar
## enquanto se abre; a altura também, para duas manchas sobrepostas não piscarem.
func _deitada(pos: Vector3, raio: float, i: int) -> Transform3D:
	var normal := normal_do_chao.call(pos) as Vector3
	var escala := raio * ESCALA_MANCHA
	var base := Basis(Quaternion(Vector3.UP, normal)) * Basis(Vector3.UP, i * 2.4) * Basis.from_scale(Vector3(escala, 1, escala))
	return Transform3D(base, Vector3(pos.x, altura_do_chao.call(pos) + ACIMA_DO_CHAO + (i % 24) * 0.0005, pos.z))


func _abrir_poca(pos: Vector3, raio: float, cor: Color, tempo: float) -> void:
	var cabe := _caber_no_piso(pos, raio * BORDA_MAX)
	pos = cabe.pos
	raio = cabe.alcance / BORDA_MAX
	_pocas.append({"indice": mancha(pos, raio, cor, true, POCA_NASCE), "pos": pos, "raio": raio, "idade": 0.0, "tempo": tempo})


## Poça perto de parede, degrau ou beirada: chega para o lado livre até caber (e encolhe, se o lugar é
## estreito) em vez de atravessar a parede e aparecer na sala vizinha, ou boiar sobre o vazio.
func _caber_no_piso(pos: Vector3, alcance: float) -> Dictionary:
	var chao: float = altura_do_chao.call(pos)
	for eixo: Vector3 in [Vector3.RIGHT, Vector3.BACK]:
		var livre := [0.0, 0.0]      # chão livre para - e para +
		for k in 2:
			var rumo := eixo * (-1.0 if k == 0 else 1.0)
			var ate := minf(alcance * 2.0, _ate_a_parede(Vector3(pos.x, chao + 0.4, pos.z), rumo * alcance * 2.0))
			for n in range(1, 7):
				var d := alcance * 2.0 * n / 6.0
				var p := pos + rumo * minf(d, ate)
				p.y = chao + 0.3
				if absf((altura_do_chao.call(p) as float) - chao) > 0.15 + d * 0.5:   # uma rampa passa; um degrau, não
					break
				livre[k] = minf(d, ate)
				if d >= ate:
					break
		alcance = minf(alcance, (livre[0] + livre[1]) * 0.5)
		pos += eixo * (maxf(0.0, alcance - livre[0]) - maxf(0.0, alcance - livre[1]))
	return {"pos": pos, "alcance": maxf(alcance, 0.12)}


func _atualizar_pocas(delta: float) -> void:
	for i in range(_pocas.size() - 1, -1, -1):
		var p: Dictionary = _pocas[i]
		if p.has("espera"):
			p.espera -= delta
			if p.espera <= 0.0:
				_pocas.remove_at(i)
				if is_instance_valid(p.corpo):
					_abrir_poca(p.corpo.centro() if p.corpo.has_method("centro") else p.corpo.global_position, RAIO_POCA, SANGUE_POCA, POCA_ABRE)
			continue
		p.idade += delta
		var abertura := lerpf(POCA_NASCE, 1.0, minf(p.idade / p.tempo, 1.0))
		_manchas_mm.set_instance_transform(p.indice, _deitada(p.pos, p.raio * abertura, p.indice))
		if p.idade >= p.tempo:
			_pocas.remove_at(i)


func _abrir_espaco() -> void:
	# Membros arrancados ficam no chão para sempre; se passar do limite, o mais antigo some.
	if _pedacos.size() >= MAX_PEDACOS:
		var velho: Dictionary = _pedacos.pop_front()
		if is_instance_valid(velho.no):
			(velho.no as Node).queue_free()


func _physics_process(delta: float) -> void:
	Ragdoll.passo(delta)
	for i in range(_pedacos.size() - 1, -1, -1):
		var p: Dictionary = _pedacos[i]
		var no: Node3D = p.no
		if not is_instance_valid(no):
			_pedacos.remove_at(i)
			continue
		p.vida -= delta
		if p.vida <= 0.0:
			no.queue_free()
			_pedacos.remove_at(i)
			continue
		if p.pousou:
			if p.vida < 0.33:
				no.scale = p.tamanho * p.vida * 3.0
			continue
		p.v.y -= 9.8 * delta
		var depois := _andar(p, no.global_position, delta, 0.2)
		var solo: float = altura_do_chao.call(depois)   # altura do relevo neste ponto
		# Pedaço voando deixa um rastro de gotas.
		if p.has("rastro"):
			p.rastro -= delta
			if p.rastro > 0.0 and _rng.randf() < 0.5:
				gota(depois, p.v * 0.2 + Vector3(0, 0.5, 0), 0.05)
		if p.has("tombo"):
			no.rotate(p.tombo.normalized(), delta * p.tombo.length())
		no.rotate_x(delta * p.giro.x)
		no.rotate_y(delta * p.giro.y)
		no.rotate_z(delta * p.giro.z)
		var caixa: AABB = Transform3D(no.basis, Vector3.ZERO) * (no as MeshInstance3D).get_aabb()
		var chao := solo + 0.02 - caixa.position.y
		if depois.y <= chao:
			depois.y = chao
			if absf(p.v.y) > 0.8:
				p.v.y *= -0.22
				p.v.x *= 0.6
				p.v.z *= 0.6
			else:
				p.pousou = true
				if p.has("tamanho"):
					no.basis = Basis(Vector3.UP, no.rotation.y) * Basis.from_scale(p.tamanho)
				else:
					_deitar(no)
				var repouso: AABB = Transform3D(no.basis, Vector3.ZERO) * (no as MeshInstance3D).get_aabb()
				depois.y = solo + 0.02 - repouso.position.y
				mancha(depois, _rng.randf_range(0.06, 0.1) if p.has("tamanho") else _rng.randf_range(0.14, 0.24), SANGUE_POCA)
		no.global_position = depois
	_jorrar(delta)
	_atualizar_gotas(delta)
	_atualizar_pocas(delta)


## Física das gotas (cair, bater na parede, virar mancha no chão) e envio ao MultiMesh.
func _atualizar_gotas(delta: float) -> void:
	if _gotas.is_empty() and _gotas_mm.visible_instance_count == 0:
		return
	for i in range(_gotas.size() - 1, -1, -1):
		var g: Dictionary = _gotas[i]
		g.idade += delta
		if g.idade >= GOTA_VIDA:
			_gotas.remove_at(i)
			continue
		g.v.y -= GOTA_GRAVIDADE * delta
		g.pos = _andar(g, g.pos, delta, 0.04)
		# Só quem desce pergunta pelo chão: é a conta mais cara da gota.
		if g.v.y < 0.0 and g.pos.y <= (altura_do_chao.call(g.pos) as float) + 0.04:
			mancha(g.pos, g.tam * _rng.randf_range(0.7, 1.1))
			_gotas.remove_at(i)
	for k in _gotas.size():
		var g: Dictionary = _gotas[k]
		_gotas_mm.set_instance_transform(k, Transform3D(Basis.from_scale(Vector3.ONE * g.tam), g.pos))
		_gotas_mm.set_instance_custom_data(k, Color(g.v.x, g.v.y, g.v.z, g.idade / GOTA_VIDA))
	_gotas_mm.visible_instance_count = _gotas.size()


## Um membro deve deitar no chão, não ficar equilibrado em pé: o eixo mais longo fica na horizontal.
func _deitar(no: Node3D) -> void:
	var tamanho := (no as MeshInstance3D).get_aabb().size
	var base := Basis(Vector3.UP, _rng.randf() * TAU)
	if tamanho.y >= tamanho.x and tamanho.y >= tamanho.z:
		base = base * Basis(Vector3(1, 0, 0), PI * 0.5)
	no.basis = base


## As pontas cortadas bombeiam sangue, cada vez mais fraco.
func _jorrar(delta: float) -> void:
	for i in range(_jatos.size() - 1, -1, -1):
		var j: Dictionary = _jatos[i]
		j.tempo -= delta
		j.relogio += delta
		if j.tempo <= 0.0 or not is_instance_valid(j.no):
			_jatos.remove_at(i)
			continue
		var ponta: Node3D = j.no
		var rumo := Vector3.UP if j.cima else ponta.global_basis.orthonormalized() * Vector3.DOWN
		while j.relogio >= JATO_INTERVALO:
			j.relogio -= JATO_INTERVALO
			gota(ponta.global_position, rumo * _rng.randf_range(1.2, 2.6) * clampf(j.tempo, 0.3, 1.0)
				+ Vector3(_rng.randf_range(-0.6, 0.6), _rng.randf_range(0, 0.8), _rng.randf_range(-0.6, 0.6)), _rng.randf_range(0.04, 0.07))
