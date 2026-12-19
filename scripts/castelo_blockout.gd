class_name CasteloBlockout
extends RefCounted
## Monta o castelo a partir de CasteloMapa: piso (plano ou em rampa) e paredes com os vãos abertos.
## A geometria é LOW-POLY de propósito — caixas, sem subdivisão — e quem faz a ambientação é a
## TEXTURA (EstiloCastelo): tijolo, pedra bruta, musgo, umidade e sangue vêm pintados nela.
##
## Cada setor vira UMA malha com duas superfícies (piso e parede), material compartilhado por
## estilo, e UM corpo de colisão com uma caixa por peça. Como os materiais são triplanares no
## espaço do mundo, a pedra corre de uma parede para a vizinha sem emenda e sem UV na malha.
##
## PAREDE NASCE DA DIVISA, NÃO DO RETÂNGULO. Antes cada setor encostava as suas quatro paredes por
## dentro do próprio retângulo. Onde duas salas se tocavam davam duas lajes costas com costas (2 m
## de pedra, metade dela com uma face que ninguém vê); onde uma sala dava para o vazio, sobrava uma
## laje fina de 1 m. Essa mistura de grosso e fino é que produzia aquele degrau em L nas quinas.
##
## Agora cada lado é medido contra a VIZINHANÇA:
##  - onde existe outra sala encostada, cada uma põe a sua meia-parede de 1 m e a face que fica
##    contra a vizinha nem chega a ser gerada — as duas metades somam a mesma parede de 2 m;
##  - onde não existe, a parede sai INTEIRA, de 2 m, montada em cima da linha da divisa.
## Assim toda parede do castelo tem a mesma espessura, que é como pedra é de verdade, e a quina
## fecha como massa sólida.
##
## O QUE CONTA COMO VIZINHA: não basta a sala do lado existir — ela tem que CONSTRUIR parede
## naquele pedaço. Medir pelo retângulo dela foi o erro da primeira tentativa: onde a vizinha
## tinha um vão, esta sala punha meia-parede contando com uma metade que não vinha, e sobrava
## parede de 1 m no meio de um trecho de 2 m (degrau na quina). Por isso aqui se calculam os
## SEGMENTOS da vizinha, já descontados os vãos dela. E nenhuma face é omitida: omitir a face que
## encosta na vizinha abria buraco de ver através exatamente nesses mesmos pontos.
##
## ATÉ QUE ALTURA a vizinha acompanha também conta. Onde um pátio de muralha de 8 m divide com uma
## sala de 5 m, os 2 m de pedra só existem até os 5 m — acima sobrava a meia-parede do pátio
## sozinha, recuada 1 m, e era esse o degrau que aparecia nas quinas. Então a parede sobe em duas
## peças: meia-parede até onde a vizinha acompanha, parede inteira daí para cima.
##
## PÉ ÚMIDO: a cor de vértice escurece perto do chão, como se a umidade subisse pela pedra. A
## altura é medida do PISO DAQUELE PONTO DO MAPA, não do piso da sala dona da caixa. Parece
## detalhe e não é: onde duas salas de pés diferentes se encostam, cada parede media de uma base
## diferente e a faixa de limo dava um salto na junta — a emenda vertical que aparecia na quina.
## Medindo do chão em que a pessoa pisa ali, as duas chegam ao mesmo número e a faixa corre
## inteira. De brinde, uma parede que atravessa dois níveis ganha limo nos dois pés.

const MARGEM_VAO := 0.1        # folga para o vão não encostar na quina
const RAMPA_DEGRAUS_MIN := 3.0  # (cidadela) rampa ao ar livre que sobe mais que isto: lados em degraus
const PASSO_DEGRAU_PAREDE := 4.0 # comprimento de cada degrau da parede ao longo da rampa
const FOLGA_QUINA := 0.04      # o quanto a ponta da parede para ANTES do plano da perpendicular
## A cor de vértice é um pacote de dados, não uma tinta. O shader lê assim:
##   R  0 = este é o topo cortado da parede (preenchimento de planta);  1 = superfície normal
##   G  1 = chão aberto;  0 = chão encostado na parede (é o que faz a sujeira de canto)
##   A  altura acima do chão daquele ponto, dividida por ALTURA_REF
## Guardar a altura em metros (e não já convertida em degradê) deixa o shader usá-la para três
## coisas diferentes: o pé úmido, a fuligem que sobe e o escorrido que desce.
const ALTURA_REF := 9.0        # a parede mais alta do castelo; é a escala do canal A
const RECUO_LAJE := 0.02     # a laje do piso para 2 cm ANTES da linha da divisa. Acabando nela,
                             # a borda da laje divide plano com as faces das paredes que nascem na
                             # mesma linha (a meia-parede e as pontas das perpendiculares). Em sala
                             # plana não briga, porque as alturas não se cruzam; numa RAMPA a laje é
                             # inclinada e varre a altura inteira — metros de plano disputado. Era
                             # esse o z-fighting das escadas da torre e do adarve.
const ORLA := 1.2              # faixa do chão rente à parede que junta sujeira

## GANCHOS DA ARQUITETURA (ArquiteturaCastelo). Desligados, o blockout é exatamente o de antes.
##  material_de  Callable(estilo, parte, lugar) -> Material: troca a fórmula antiga pelos materiais PBR
##  sem_corte    o topo da parede deixa de ser pintado de preto (em terceira pessoa ele é visto)
##  rampa_oculta a laje inclinada da rampa vira só colisão: quem se vê são os degraus de pedra
##  registro     cada caixa de parede/piso/perna, com o setor e o lado, para o exportador do Blender
static var material_de := Callable()
static var sem_corte := false
static var rampa_oculta := false
static var registro: Array = []
## Onde a fundação de um setor (a "saia") encontra a terra. Sem nada, é SAIA_BASE (o castelo antigo,
## todo plantado em y = 0). Na cidadela, o chão varia 140 m e quem responde é o terreno.
static var base_saia := Callable()


static func _material(estilo: String, parte: String, lugar: String) -> Material:
	if material_de.is_valid():
		return material_de.call(estilo, parte, lugar)
	return EstiloCastelo.material(estilo, parte, lugar)


## Junta caixas de um mesmo material numa malha só. Guarda também as caixas para a colisão.
class Lote extends RefCounted:
	var _por_material := {}     # Material -> {v, n, c, i}
	var _colisoes: Array = []   # [{pos, tam}]

	# `corte_topo`: a face de CIMA sai preenchida de preto, como a seção de uma planta de
	# arquiteto. É o que se faz com o topo de parede: o desenho de alvenaria dali é outra seção da
	# pedra e não tem como encontrar com o das faces verticais — forçar só produz tijolo partido.
	# `orla`: só no chão. A face de cima sai repartida numa grade de 3x3 com um anel da largura da
	# orla rente à borda, e o anel vai marcado em COLOR.g. É o que permite ao shader escurecer o
	# chão onde ele encontra a parede — a sujeira que se junta no canto, que é o que faz um cômodo
	# parecer cômodo em vez de caixas encostadas. Sem a grade não há onde pôr essa informação: uma
	# face de quatro cantos só sabe interpolar de parede a parede.
	func caixa(pos: Vector3, tam: Vector3, mat: Material, cor: Color, chao: float, solido := true,
			giro := Basis.IDENTITY, corte_topo := false, orla := 0.0, visivel := true) -> void:
		if not visivel:
			_colisoes.append({"pos": pos, "tam": tam, "giro": giro})
			return
		if not _por_material.has(mat):
			_por_material[mat] = {"v": PackedVector3Array(), "n": PackedVector3Array(),
				"c": PackedColorArray(), "i": PackedInt32Array()}
		var b: Dictionary = _por_material[mat]
		var h := tam * 0.5
		# 6 faces, cada uma com 4 vértices próprios (sombreamento plano, normal da face)
		for eixo in 3:
			for lado in [-1.0, 1.0]:
				var n := Vector3.ZERO
				n[eixo] = lado
				var u := Vector3.ZERO
				var w := Vector3.ZERO
				u[(eixo + 1) % 3] = h[(eixo + 1) % 3]
				w[(eixo + 2) % 3] = h[(eixo + 2) % 3]
				# u e w já são meio-tamanho; os cortes abaixo vêm em fração de -1 a 1
				var centro := n * h[eixo]
				# Arquitetura nova: o FUNDO de uma caixa assentada no próprio chão está enterrado na laje
				# — ninguém o vê e ele empata com o fundo da caixa vizinha. (No castelo antigo o corte de
				# planta pintava essas faces de preto, e quem as ignorava era o pixel igual.)
				if CasteloBlockout.sem_corte and eixo == 1 and lado < 0.0 and giro == Basis.IDENTITY \
						and absf(pos.y - h.y - chao) < 0.05:
					continue
				var corte: bool = corte_topo and eixo == 1 and lado > 0.0
				var face_de_cima: bool = eixo == 1 and lado > 0.0
				# Cortes ao longo de cada eixo da face: um só quadrado, ou o anel da orla no chão
				var cu := [-1.0, 1.0]
				var cw := [-1.0, 1.0]
				var tu: float = h[(eixo + 1) % 3]
				var tw: float = h[(eixo + 2) % 3]
				if face_de_cima and orla > 0.005 and orla < minf(tu, tw) - 0.05:
					cu = [-1.0, -1.0 + orla / tu, 1.0 - orla / tu, 1.0]
					cw = [-1.0, -1.0 + orla / tw, 1.0 - orla / tw, 1.0]
				for iu in cu.size() - 1:
					for iw in cw.size() - 1:
						var base2: int = b.v.size()
						for par in [[cu[iu], cw[iw]], [cu[iu + 1], cw[iw]],
								[cu[iu + 1], cw[iw + 1]], [cu[iu], cw[iw + 1]]]:
							var q: Vector3 = centro + u * par[0] + w * par[1]
							var p: Vector3 = pos + giro * q
							# Aberto = longe da parede. Nas pontas (-1 e 1) está encostado.
							var aberto := 1.0
							if cu.size() > 2:
								# Encostado na parede = QUALQUER das duas coordenadas na ponta (nao as duas)
								aberto = 0.0 if maxf(absf(par[0]), absf(par[1])) > 0.999 else 1.0
							b.v.append(p)
							b.n.append(giro * n)
							b.c.append(CasteloBlockout.tingir(corte, aberto,
								p.y - CasteloBlockout.chao_em(p, chao)))
						# Sentido das faces: no Godot a normal que aponta para FORA é (c - a) x (b - a) —
						# conferido contra a BoxMesh do motor. Trocar isto deixa a parede invisível de um lado.
						if lado > 0.0:
							b.i.append_array([base2, base2 + 2, base2 + 1, base2, base2 + 3, base2 + 2])
						else:
							b.i.append_array([base2, base2 + 1, base2 + 2, base2, base2 + 2, base2 + 3])
		if solido:
			_colisoes.append({"pos": pos, "tam": tam, "giro": giro})

	func construir(raiz: Node3D, nome: String) -> void:
		var malha := ArrayMesh.new()
		for mat in _por_material:
			var b: Dictionary = _por_material[mat]
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = b.v
			arrays[Mesh.ARRAY_NORMAL] = b.n
			arrays[Mesh.ARRAY_COLOR] = b.c
			arrays[Mesh.ARRAY_INDEX] = b.i
			malha.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			malha.surface_set_material(malha.get_surface_count() - 1, mat)
		var mi := MeshInstance3D.new()
		mi.name = "Visual" + nome
		mi.mesh = malha
		raiz.add_child(mi)
		var corpo := StaticBody3D.new()
		corpo.name = "Solido" + nome
		raiz.add_child(corpo)
		for c in _colisoes:
			var cs := CollisionShape3D.new()
			var forma := BoxShape3D.new()
			forma.size = c.tam
			cs.shape = forma
			cs.transform = Transform3D(c.giro, c.pos)
			corpo.add_child(cs)


## Monta a cor de vértice de um ponto. Ver o quadro de canais lá em cima.
static func tingir(corte: bool, aberto: float, altura_acima_do_chao: float) -> Color:
	# Com a arquitetura ligada o canal B passa a ser DESGASTE (shaders/arquitetura.gdshader): zero aqui.
	return Color(0.0 if corte and not sem_corte else 1.0, aberto, 0.0 if sem_corte else 1.0,
		clampf(maxf(altura_acima_do_chao, 0.0) / ALTURA_REF, 0.0, 1.0))


## Os setores ficam à mão enquanto se constrói: a cor de vértice precisa saber o piso em cada ponto.
static var _setores: Array = []


## Altura do chão em que se pisa neste ponto. O padrão vale quando o ponto está fora de todo setor
## (acontece no metro de parede que avança para fora do mapa).
static func chao_em(p: Vector3, padrao: float) -> float:
	var s: Setor = Setor.em(_setores, p.x, p.z, p.y)
	return s.altura_em(p.x, p.z) if s != null else padrao


static func construir(pai: Node3D, setores: Array) -> Dictionary:
	_setores = setores
	var por_nome := {}
	for s in setores:
		s.raiz = Node3D.new()
		s.raiz.name = s.nome
		pai.add_child(s.raiz)
		_montar(s, setores)
		por_nome[s.nome] = s
	return por_nome


static func _montar(s: Setor, setores: Array) -> void:
	if s.logico:
		return      # a geometria do poço helicoidal vem pronta da arquitetura
	var lote := Lote.new()
	_piso(s, lote)
	_saia(s, lote, setores)
	for lado in ["norte", "sul", "leste", "oeste"]:
		_parede(s, lado, lote, setores)
	lote.construir(s.raiz, s.nome)
	_manchas(s)


## Manchas de sangue soltas: quadrados avulsos, não textura ladrilhada (uma mancha que se repete
## a cada 2 m vira papel de parede). As posições saem do nome do setor, então são sempre as mesmas.
##
## Cada variante tem o seu formato (ver EstiloCastelo.DECALQUE): poça vai quase quadrada no chão,
## ARRASTO vai comprida e deitada na direção em que o corpo foi puxado, e ESCORRIDO vai de pé na
## parede, correndo para baixo. É a diferença entre "tem sangue aqui" e "aconteceu alguma coisa
## aqui" — a forma conta o que foi, a poça sozinha não conta nada.
static func _manchas(s: Setor) -> void:
	var quantas := EstiloCastelo.decalques(s.estilo)
	if quantas <= 0:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = abs(hash(s.nome))
	# Um decalque de PAREDE precisa de parede. Onde o setor tem `beirada` aquele lado não existe, e
	# a mancha ficaria pendurada no ar sobre o vazio — então só se sorteia entre os lados que há.
	var com_parede: Array = []
	for l in 4:
		if not s.beirada.has(LADOS[l]):
			com_parede.append(l)
	var por_variante := {}
	for k in quantas:
		var i := 1 + rng.randi() % EstiloCastelo.DECALQUES
		var forma: Dictionary = EstiloCastelo.DECALQUE[i - 1]
		if not por_variante.has(i):
			por_variante[i] = {"v": PackedVector3Array(), "n": PackedVector3Array(),
				"u": PackedVector2Array(), "idx": PackedInt32Array()}
		var b: Dictionary = por_variante[i]
		var r := rng.randf_range(0.6, 1.9)
		var o: Vector3
		var nor: Vector3
		var du: Vector3
		var dv: Vector3
		if forma.parede and not com_parede.is_empty():
			# De pé, encostada numa das paredes que existem, escorrendo para baixo
			var lado: int = com_parede[rng.randi() % com_parede.size()]
			var ao_longo_de_x := lado < 2
			var dentro := Vector3(0, 0, 1) if lado == 0 else (Vector3(0, 0, -1) if lado == 1 else
				(Vector3(1, 0, 0) if lado == 2 else Vector3(-1, 0, 0)))
			# A face que a sala VÊ fica a ESPESSURA inteira da linha da divisa, não a meia: a parede
			# vai de `linha` até `linha + dentro * ESPESSURA`. Errar isso enterra a mancha na pedra.
			var linha: float = (s.z0() if lado == 0 else s.z1()) if ao_longo_de_x 				else (s.x0() if lado == 2 else s.x1())
			var meio := rng.randf_range(-0.40, 0.40)
			# nunca sobre um vão: ali não há parede, e a mancha ficaria boiando no meio da porta
			var comp: float = s.largura if ao_longo_de_x else s.profundidade
			if _sobre_vao(s, LADOS[lado], meio * comp, r * float(forma.aspecto)):
				continue
			var pe: float = s.faixa_y().x
			var alto := pe + rng.randf_range(1.2, 3.2)
			if ao_longo_de_x:
				o = Vector3(s.x + meio * s.largura, alto, linha) + dentro * (Setor.ESPESSURA + 0.03)
				du = Vector3(1, 0, 0) * r * float(forma.aspecto)
			else:
				o = Vector3(linha, alto, s.z + meio * s.profundidade) + dentro * (Setor.ESPESSURA + 0.03)
				du = Vector3(0, 0, 1) * r * float(forma.aspecto)
			# dv aponta para BAIXO: assim a fonte da mancha (topo da imagem) fica em cima
			dv = Vector3(0, -1, 0) * r
			nor = dentro
		else:
			# Deitada no chão, longe das paredes
			var x := s.x + rng.randf_range(-0.40, 0.40) * s.largura
			var z := s.z + rng.randf_range(-0.40, 0.40) * s.profundidade
			var ang := rng.randf() * TAU
			o = Vector3(x, s.altura_em(x, z) + 0.015 + 0.004 * k, z)
			du = Vector3(cos(ang), 0, sin(ang)) * r * float(forma.aspecto)
			dv = Vector3(-sin(ang), 0, cos(ang)) * r
			nor = Vector3.UP
		var base: int = b.v.size()
		for q in [[o - du - dv, Vector2(0, 0)], [o + du - dv, Vector2(1, 0)],
				[o + du + dv, Vector2(1, 1)], [o - du + dv, Vector2(0, 1)]]:
			b.v.append(q[0])
			b.n.append(nor)
			b.u.append(q[1])
		b.idx.append_array([base, base + 1, base + 2, base, base + 2, base + 3])
	for i in por_variante:
		var b: Dictionary = por_variante[i]
		if b.idx.is_empty():
			continue        # todas as manchas desta variante caíram sobre vãos e foram puladas
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = b.v
		arrays[Mesh.ARRAY_NORMAL] = b.n
		arrays[Mesh.ARRAY_TEX_UV] = b.u
		arrays[Mesh.ARRAY_INDEX] = b.idx
		var malha := ArrayMesh.new()
		malha.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		malha.surface_set_material(0, EstiloCastelo.material_decalque(i))
		var mi := MeshInstance3D.new()
		mi.name = "Manchas%d" % i
		mi.mesh = malha
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		s.raiz.add_child(mi)


static func _piso(s: Setor, lote: Lote) -> void:
	var mat := _material(s.estilo, "piso", s.nome)
	var a := s.alturas()
	var dy := a.y - a.x
	var chao := minf(a.x, a.y)
	if is_zero_approx(dy):
		var r := RECUO_LAJE * 2.0
		lote.caixa(Vector3(s.x, s.piso - Setor.LAJE * 0.5, s.z),
			Vector3(s.largura - r, Setor.LAJE, s.profundidade - r), mat, Color.WHITE,
			s.piso - Setor.LAJE, true, Basis.IDENTITY, false, ORLA)
		return
	# Rampa: UM plano inclinado, não degraus. Degrau de 25 cm o personagem não sobe (o corpo é um
	# CharacterBody3D, que escorrega em ladeira mas trava em degrau), e era isso que deixava as
	# escadas do castelo intransponíveis. A laje gira em torno do eixo perpendicular à subida e o
	# topo dela encosta exatamente na altura do piso vizinho nas duas pontas.
	var eixo_x: bool = s.rampa.eixo == "x"
	var vao: float = s.largura if eixo_x else s.profundidade
	var comp := sqrt(vao * vao + dy * dy)
	var ang := atan2(dy, vao)
	var giro := Basis(Vector3(0, 0, 1), ang) if eixo_x else Basis(Vector3(1, 0, 0), -ang)
	# Na rampa só encolhe o lado TRANSVERSAL: no sentido da subida as pontas são tortas (a laje
	# está girada), não dividem plano com parede nenhuma, e encurtá-las mudaria a cota das pontas.
	var rc := RECUO_LAJE * 2.0
	var tam := Vector3(comp, Setor.LAJE, s.profundidade - rc) if eixo_x else Vector3(s.largura - rc, Setor.LAJE, comp)
	lote.caixa(Vector3(s.x, (a.x + a.y) * 0.5 - Setor.LAJE * 0.5 / cos(ang), s.z), tam, mat,
		Color.WHITE, chao - Setor.LAJE, true, giro, false, 0.0, not rampa_oculta)


static func _parede(s: Setor, lado: String, lote: Lote, setores: Array) -> void:
	if s.beirada.has(lado):
		return        # beirada: o piso acaba e nada sobe. Quem contém o jogador é o cenário.
	var mat := _material(s.estilo, "parede", s.nome)
	var ao_longo_de_x := lado == "norte" or lado == "sul"
	var comprimento: float = s.largura if ao_longo_de_x else s.profundidade
	# Quem abre a vista de uma parede inteira é a janela do shader em volta do jogador. A exceção é
	# o lado marcado `parapeito`: baixo de propósito, para que o que está ALÉM dele apareça — o vão
	# do fosso na ponte, o castelo inteiro visto do adarve. Ao ar livre, `muros` é a muralha de 8 m.
	var eh_parapeito: bool = s.parapeito.has(lado)
	var vertical := _vertical(s, lado)
	var base: float = vertical.x
	var altura: float = vertical.y
	var e := Setor.ESPESSURA
	# A linha da divisa e para que lado fica o lado de dentro da sala
	var linha: float = (s.z0() if lado == "norte" else s.z1()) if ao_longo_de_x \
		else (s.x0() if lado == "oeste" else s.x1())
	var dentro := Vector3(0, 0, 1) if lado == "norte" else (Vector3(0, 0, -1) if lado == "sul" else
		(Vector3(1, 0, 0) if lado == "oeste" else Vector3(-1, 0, 0)))
	var para_dentro: float = dentro.z if ao_longo_de_x else dentro.x
	var vizinhos := _vizinhanca(s, lado, setores)
	# QUINA: com a parede montada em cima da linha da divisa, cada lado para no canto do próprio
	# retângulo e o quadrante de fora da quina ficaria vazio — um buraco de 1x1 m. Por isso o
	# trecho que termina na ponta do lado corre um pouco mais e as quatro paredes se cruzam.
	#
	# O "um pouco" é `e - FOLGA`, não `e`, e a folga é o detalhe que importa. Com `e` exato a
	# ponta de uma parede cai no MESMO PLANO da face externa da perpendicular: duas faces
	# coplanares viradas para o mesmo lado, brigando pelo mesmo pixel — z-fighting. Parando 4 cm
	# antes, a ponta termina DENTRO da outra parede, onde nunca é vista, e nenhum plano é
	# disputado. Recuar em vez de avançar não resolve: só muda o plano em que a briga acontece.
	#
	# E só se estende onde a linha ACABA. Se outra sala continua a mesma linha de parede adiante,
	# avançar enfia esta ponta dentro da parede dela — as duas na mesma linha, uma meia e outra
	# inteira, dividindo o mesmo plano por quase um metro. Era essa a outra fonte de z-fighting.
	#
	# E a ponta corre o quanto a PERPENDICULAR é grossa, não um valor fixo: um parapeito tem metade
	# da espessura de uma parede, e a ponta que avançasse 1 m passaria por ele e ficaria de fora.
	var ponta := comprimento * 0.5
	var lado_ini := "oeste" if ao_longo_de_x else "norte"
	var lado_fim := "leste" if ao_longo_de_x else "sul"
	var sobra_ini := _meia_espessura(s, lado_ini) - FOLGA_QUINA
	var sobra_fim := _meia_espessura(s, lado_fim) - FOLGA_QUINA
	# E dois PARAPEITOS na mesma quina são outro caso. Os dois têm o topo na MESMA ALTURA e à vista
	# (não é preto de corte), então não podem se cruzar nem terminar no mesmo plano: seriam dois
	# topos disputando o mesmo metro quadrado. Aqui a quina tem dono — o lado que corre em X — e ele
	# passa 4 cm além da face externa do outro, que por sua vez para encostado nele, sem invadir.
	# Sobra uma saliência de 4 cm na quina em vez de uma fenda: ninguém vê uma pedra sobrando, mas
	# uma fenda nesta quina se veria contra o vazio do fosso.
	if eh_parapeito:
		if s.parapeito.has(lado_ini):
			var m := _meia_espessura(s, lado_ini)
			sobra_ini = (m + FOLGA_QUINA) if ao_longo_de_x else -m
		if s.parapeito.has(lado_fim):
			var m2 := _meia_espessura(s, lado_fim)
			sobra_fim = (m2 + FOLGA_QUINA) if ao_longo_de_x else -m2
	var centro_lado: float = s.x if ao_longo_de_x else s.z
	# RAMPA LONGA: o lado que corre junto com a subida não pode ser uma caixa só da cota de baixo até
	# a de cima mais a altura — num adarve de 180 m que sobe 22 m, a mureta de 1,3 m virava um muro de
	# 23 m dos dois lados e o caminho de ronda, uma vala. Ali a parede vai em degraus que acompanham o
	# piso (o escalonado das muralhas em encosta). Rampas curtas do castelo antigo não mudam.
	var faixa_r := s.faixa_y()
	var em_rampa: bool = CasteloMapa.CIDADELA and s.aberto and not s.rampa.is_empty() and (s.rampa.eixo == "x") == ao_longo_de_x \
		and faixa_r.y - faixa_r.x > RAMPA_DEGRAUS_MIN
	for seg in _segmentos(comprimento, _vaos_do_lado(s, lado)):
		for p in _cortar(seg[0], seg[1], vizinhos):
			var a0: float = p[0]
			var a1: float = p[1]
			if absf(p[0] + ponta) < 0.01 and not _linha_segue(s, ao_longo_de_x, linha,
					centro_lado + p[0] - sobra_ini * 0.5, setores):
				a0 -= sobra_ini
			if absf(p[1] - ponta) < 0.01 and not _linha_segue(s, ao_longo_de_x, linha,
					centro_lado + p[1] + sobra_fim * 0.5, setores):
				a1 += sobra_fim
			if a1 - a0 < 0.05:
				continue
			if em_rampa:
				# com a parede do vizinho na mesma linha, cada um fica com a METADE do seu lado (como as
				# faixas "encostadas" abaixo): as duas inteiras na mesma linha dividiriam o mesmo plano
				var viz_faixa: Vector2 = p[2]
				var encosta: bool = viz_faixa.y - viz_faixa.x > 0.05
				_parede_em_degraus(s, lado, lote, mat, a0, a1,
					linha + para_dentro * e * 0.5 if encosta else linha, centro_lado, ao_longo_de_x,
					e if eh_parapeito or encosta else e * 2.0, eh_parapeito, altura - (faixa_r.y - faixa_r.x))
				continue
			var meio: float = (a0 + a1) * 0.5
			var comp: float = a1 - a0
			# A parede sobe em até três peças: inteira enquanto a vizinha ainda não começou, meia
			# na faixa em que a vizinha levanta a outra metade, inteira de novo acima dela. Com
			# espessura igual nas três, não sobra degrau — e nenhuma peça divide plano com a
			# vizinha, porque meia e inteira nunca se sobrepõem na mesma altura.
			var topo: float = base + altura
			var pe_v: float = clampf((p[2] as Vector2).x, base, topo)
			var topo_v: float = clampf((p[2] as Vector2).y, pe_v, topo)
			var faixas := [[base, pe_v - base, false], [pe_v, topo_v - pe_v, true],
					[topo_v, topo - topo_v, false]]
			for k in faixas.size():
				var faixa_parede: Array = faixas[k]
				var y0: float = faixa_parede[0]
				var h: float = faixa_parede[1]
				if h < 0.05:
					continue
				# A FAIXA INVADE 4 cm A DE CIMA. As faixas se dividem na cota do PISO da sala
				# vizinha, então o topo da faixa de baixo cai exatamente no plano da laje dela — e
				# a parte dele que a faixa de cima (mais fina) não cobre fica disputando pixel com
				# aquele piso. Subindo 4 cm, o topo morre dentro da faixa de cima. O topo da última
				# faixa não sobe: ele é o corte de planta, e tem altura de projeto.
				for j in range(k + 1, faixas.size()):
					if float(faixas[j][1]) >= 0.05:
						h += FOLGA_QUINA
						break
				var encostado: bool = faixa_parede[2]
				# O parapeito é fino (uma espessura, não duas): grosso de 2 m e baixo de 1,3 m, viraria um
				# banco de pedra em volta da ponte. Fino, é a mureta que se vê por cima.
				var esp := e if encostado or eh_parapeito else e * 2.0
				var centro: float = linha + para_dentro * e * 0.5 if encostado else linha
				var pos: Vector3
				var tam: Vector3
				if ao_longo_de_x:
					pos = Vector3(s.x + meio, y0 + h * 0.5, centro)
					tam = Vector3(comp, h, esp)
				else:
					pos = Vector3(centro, y0 + h * 0.5, s.z + meio)
					tam = Vector3(esp, h, comp)
				# O preto de corte de planta vale para o que a câmera corta acima da vista. O topo de um
				# parapeito está ABAIXO dela: ali o que se vê é a pedra da coberta, não o corte.
				lote.caixa(pos, tam, mat, Color.WHITE, base, true, Basis.IDENTITY, not eh_parapeito)
				registro.append({"setor": s.nome, "tipo": "parede", "lado": lado, "pos": pos, "tam": tam,
					"encostado": encostado, "parapeito": eh_parapeito})


## Alguma OUTRA sala levanta parede nesta mesma linha, passando por este ponto? Se levanta, esta
## aqui não pode avançar a ponta para dentro dela: as duas ficariam no mesmo plano.
static func _linha_segue(s: Setor, ao_longo_de_x: bool, linha: float, ponto: float,
		setores: Array) -> bool:
	for o: Setor in setores:
		if o == s:
			continue
		var linhas: Array = [o.z0(), o.z1()] if ao_longo_de_x else [o.x0(), o.x1()]
		var ini: float = o.x0() if ao_longo_de_x else o.z0()
		var fim: float = o.x1() if ao_longo_de_x else o.z1()
		if ponto < ini - 0.05 or ponto > fim + 0.05:
			continue
		for l: float in linhas:
			if absf(l - linha) < 0.05:
				return true
	return false


## Um trecho [a0, a1] do lado de uma rampa longa, em degraus de PASSO_DEGRAU_PAREDE: cada peça vai
## da cota mais baixa do piso no trecho até a mais alta mais a altura do lado.
static func _parede_em_degraus(s: Setor, lado: String, lote: Lote, mat: Material, a0: float, a1: float,
		linha: float, centro_lado: float, ao_longo_de_x: bool, esp: float, eh_parapeito: bool,
		altura_lado: float) -> void:
	var n := maxi(1, ceili((a1 - a0) / PASSO_DEGRAU_PAREDE))
	var passo := (a1 - a0) / n
	for i in n:
		var u0 := a0 + passo * i
		var u1 := u0 + passo
		var y0: float
		var y1: float
		if ao_longo_de_x:
			y0 = s.altura_em(centro_lado + u0, s.z)
			y1 = s.altura_em(centro_lado + u1, s.z)
		else:
			y0 = s.altura_em(s.x, centro_lado + u0)
			y1 = s.altura_em(s.x, centro_lado + u1)
		var lo := minf(y0, y1) - Setor.LAJE
		var topo := maxf(y0, y1) + altura_lado
		# os degraus se sobrepõem 4 cm no sentido do comprimento: nenhuma fenda entre eles
		var comp := passo + (FOLGA_QUINA if i < n - 1 else 0.0)
		var meio := u0 + comp * 0.5
		var pos: Vector3
		var tam: Vector3
		if ao_longo_de_x:
			pos = Vector3(centro_lado + meio, (lo + topo) * 0.5, linha)
			tam = Vector3(comp, topo - lo, esp)
		else:
			pos = Vector3(linha, (lo + topo) * 0.5, centro_lado + meio)
			tam = Vector3(esp, topo - lo, comp)
		lote.caixa(pos, tam, mat, Color.WHITE, lo, true, Basis.IDENTITY, not eh_parapeito)
		registro.append({"setor": s.nome, "tipo": "parede", "lado": lado, "pos": pos, "tam": tam,
			"encostado": false, "parapeito": eh_parapeito})


## Da base e da altura da parede de um lado. Fica à parte porque a vizinhança precisa da mesma
## conta para saber se a parede da sala ao lado encosta nesta em altura.
static func _vertical(s: Setor, lado: String) -> Vector2:
	var altura := Setor.ALTURA_PAREDE
	if s.beirada.has(lado):
		altura = 0.0
	elif s.parapeito.has(lado):
		altura = Setor.ALTURA_MURETA
	elif s.aberto:
		altura = Setor.ALTURA_MURALHA if s.muros.has(lado) else Setor.ALTURA_PAREDE
	elif s.pe_direito > 0.0:
		altura = s.pe_direito + Setor.LAJE_TETO    # a sala fechada sobe até a cobertura
	var faixa := s.faixa_y()
	return Vector2(faixa.x, altura + faixa.y - faixa.x)   # numa rampa a parede acompanha o desnível


const OPOSTO := {"norte": "sul", "sul": "norte", "oeste": "leste", "leste": "oeste"}
## A mancha de parede centrada em `pos` (ao longo do lado), com meia largura `meia`, cai num vão?
static func _sobre_vao(s: Setor, lado: String, pos: float, meia: float) -> bool:
	for v in s.vaos:
		if String(v.lado) == lado and absf(float(v.pos) - pos) < float(v.larg) / 2.0 + meia + 0.2:
			return true
	return false


const LADOS := ["norte", "sul", "oeste", "leste"]   # a ordem que `_manchas` usa ao sortear


## Em que trechos deste lado a sala vizinha REALMENTE levanta a outra metade da parede. Devolve
## intervalos na mesma coordenada local que `_segmentos` usa (de -comprimento/2 a +comprimento/2).
static func _vizinhanca(s: Setor, lado: String, setores: Array) -> Array:
	var ao_longo_de_x := lado == "norte" or lado == "sul"
	var linha: float = (s.z0() if lado == "norte" else s.z1()) if ao_longo_de_x 		else (s.x0() if lado == "oeste" else s.x1())
	var contra: String = OPOSTO[lado]
	var meu := _vertical(s, lado)
	var centro: float = s.x if ao_longo_de_x else s.z
	var r := []
	for o: Setor in setores:
		if o == s or o.logico:
			continue     # o poço helicoidal não levanta parede de blockout: não divide meia-parede
		# A divisa tem que ser a MESMA linha: encostada de raspão não vira meia-parede
		var dela: float = (o.z0() if contra == "norte" else o.z1()) if ao_longo_de_x 			else (o.x0() if contra == "oeste" else o.x1())
		if absf(dela - linha) > 0.05:
			continue
		# Tem que se cruzar em altura: uma sala pode passar por cima de outra sem se tocarem.
		# O teste é SIMÉTRICO de propósito. Antes eu exigia que a vizinha começasse no mesmo pé ou
		# mais abaixo, e com isso a sala funda achava que não tinha vizinha enquanto a rasa achava
		# que tinha: uma levantava parede inteira, a outra meia, as duas no mesmo plano. Era essa
		# a briga de pixel que aparecia como rachadura vertical na parede.
		var seu := _vertical(o, contra)
		if seu.x + seu.y < meu.x + 0.1 or seu.x > meu.x + meu.y - 0.1:
			continue
		# Os segmentos DELA, já sem os vãos dela: é o que de fato vai virar pedra
		var comp_o: float = o.largura if ao_longo_de_x else o.profundidade
		var centro_o: float = o.x if ao_longo_de_x else o.z
		for seg in _segmentos(comp_o, _vaos_do_lado(o, contra)):
			r.append([centro_o + seg[0] - centro, centro_o + seg[1] - centro, seu.x, seu.x + seu.y])
	return r


## Parte um trecho de parede nos pedaços que têm vizinho encostado e nos que não têm.
## Devolve [[ini, fim, pe_da_vizinha, topo_da_vizinha], ...]; faixa vazia onde não há vizinha.
static func _cortar(ini: float, fim: float, vizinhos: Array) -> Array:
	var cortes := [ini, fim]

	for v in vizinhos:
		for k in 2:
			var t: float = v[k]
			if t > ini + 0.01 and t < fim - 0.01:
				cortes.append(t)
	var r := []
	cortes.sort()
	for i in cortes.size() - 1:
		var a: float = cortes[i]
		var b: float = cortes[i + 1]
		if b - a < 0.05:
			continue
		var meio := (a + b) * 0.5
		# Com mais de uma vizinha no mesmo trecho vale a que cobre a maior faixa de altura.
		var faixa := Vector2.ZERO
		for v in vizinhos:
			if meio > v[0] and meio < v[1] and v[3] - v[2] > faixa.y - faixa.x:
				faixa = Vector2(v[2], v[3])
		r.append([a, b, faixa])
	return r


static func _vaos_do_lado(s: Setor, lado: String) -> Array:
	var r := []
	for v in s.vaos:
		if v.lado == lado:
			r.append(v)
	return r


## Parte um comprimento (de -c/2 a +c/2) nos vãos, devolvendo os trechos cheios.
static func _segmentos(comprimento: float, vaos: Array) -> Array:
	var buracos := []
	for v in vaos:
		buracos.append([float(v.pos) - float(v.larg) * 0.5 - MARGEM_VAO,
			float(v.pos) + float(v.larg) * 0.5 + MARGEM_VAO])
	buracos.sort_custom(func(a, b): return a[0] < b[0])
	var segs := []
	var cursor := -comprimento * 0.5
	for b in buracos:
		var ini: float = maxf(b[0], -comprimento * 0.5)
		var fim: float = minf(b[1], comprimento * 0.5)
		if ini > cursor:
			segs.append([cursor, ini])
		cursor = maxf(cursor, fim)
	if cursor < comprimento * 0.5:
		segs.append([cursor, comprimento * 0.5])
	return segs


## Quanto a parede de um lado avança para FORA da linha da divisa. É a metade da espessura: uma
## parede inteira tem 2 m e avança 1 m, um parapeito tem 1 m e avança 0,5 m. Quem termina numa
## quina precisa desta medida do lado PERPENDICULAR, para a ponta parar dentro dele.
static func _meia_espessura(s: Setor, lado: String) -> float:
	if s.beirada.has(lado):
		return 0.0   # não há parede perpendicular: avançar a ponta seria deixá-la sobrando no vazio
	return Setor.ESPESSURA * (0.5 if s.parapeito.has(lado) else 1.0)


## PERNA: o corpo de pedra que faltava EMBAIXO do que está no alto.
##
## O blockout só constrói do piso de cada setor para cima, então o adarve (7 m), a torre (7, 14,
## 21) e o jardim suspenso ficavam pendurados no ar. Enquanto não havia chão lá fora isso passava
## despercebido — nada no vazio parece flutuar. Com terra em volta o vão virou medível, e o
## castelo ficou de pernas para o ar.
##
## É UMA CAIXA, não uma parede: doze triângulos por trecho, e ninguém entra ali dentro. Mas ela
## NÃO DESCE ONDE JÁ HÁ SALA EMBAIXO — ali atravessaria o teto da sala e apareceria no meio dela,
## como uma coluna que ninguém pediu. Por isso a planta é recortada pelos setores mais baixos
## antes de virar caixa: a torre apoia no salão onde passa por cima dele, e só desce no resto.
const SAIA_BASE := -1.6          # a perna entra na terra, para não sobrar fresta com o relevo
const SAIA_MIN := 1.2            # desnível a partir do qual vale a pena dar perna
const SAIA_FOLGA := 1.5          # apoio menor que isto é esquina de raspão, não é apoio

static func _saia(s: Setor, lote: Lote, setores: Array) -> void:
	if s.sem_saia or s.logico:
		return
	var a := s.alturas()
	var topo: float = minf(a.x, a.y)
	var base := SAIA_BASE
	if base_saia.is_valid():
		base = float(base_saia.call(s))
		if topo - base < SAIA_MIN + 1.6:
			return
	# SÓ O QUE ESTÁ NO ALTO. A comparação tem que ser com o CHÃO (0), não com a base enterrada da
	# perna: comparando com SAIA_BASE, um setor de piso 0 passava no teste e ganhava uma caixa cujo
	# topo caía exatamente em y=0 — o mesmo plano da laje, no castelo inteiro. Era z-fighting em
	# todo piso do jogo.
	if not base_saia.is_valid() and topo < SAIA_MIN:
		return
	# A planta da perna é a do setor mais a espessura da parede, para a pedra descer no mesmo plano
	# da muralha que está em cima; recuada, apareceria um ressalto em toda a volta.
	var e := Setor.ESPESSURA
	var x0: float = s.x0() - e
	var x1: float = s.x1() + e
	var z0: float = s.z0() - e
	var z1: float = s.z1() + e
	# As bordas do próprio retângulo entram nos CORTES, não só nos apoios: sem corte em cima
	# delas, o recorte não tem onde seguir e a perna cobre o miolo assim mesmo.
	var cx := [x0, x1, s.x0(), s.x1()]
	var cz := [z0, z1, s.z0(), s.z1()]
	# A PRÓPRIA LAJE É UM APOIO. A perna não precisa do miolo: o piso do setor já cobre o
	# retângulo, e uma perna maciça teria o topo na MESMA COTA da laje — o chão inteiro da sala
	# disputando plano com ela. Carvando o retângulo, sobra só o anel que carrega as paredes, que
	# é o que uma fundação é. De quebra, gasta menos triângulo.
	var apoios := [[s.x0(), s.x1(), s.z0(), s.z1()]]
	for o: Setor in setores:
		if o == s:
			continue
		var ao := o.alturas()
		# Apoio é quem tem piso NESTA cota ou abaixo dela. O vizinho de mesmo nível conta: ele tem
			# laje própria ali, e a perna que avançasse por baixo dela teria o topo no mesmo plano
			# que ela. Só não apoia quem está ACIMA, que é quem não sustenta nada.
		if minf(ao.x, ao.y) > topo:
			continue
		var r := [maxf(x0, o.x0() - e), minf(x1, o.x1() + e),
			maxf(z0, o.z0() - e), minf(z1, o.z1() + e)]
		if r[1] - r[0] > SAIA_FOLGA and r[3] - r[2] > SAIA_FOLGA:
			# EMPATE. Entre dois setores de mesma cota cada um contava o outro como apoio, e a quina de
			# fora, que não é laje de nenhum, ficava sem dono: uma fenda de 7 m na muralha, onde os
			# dois adarves se encontram. Quem vem primeiro na lista assume: para ele, do vizinho só a
			# laje é apoio. O outro continua cedendo a quina, então as duas pernas não se sobrepõem.
			if is_equal_approx(minf(ao.x, ao.y), topo) and setores.find(s) < setores.find(o):
				r = [maxf(x0, o.x0()), minf(x1, o.x1()), maxf(z0, o.z0()), minf(z1, o.z1())]
			apoios.append(r)
			cz.append(r[2])
			cz.append(r[3])
			cx.append(r[0])
			cx.append(r[1])
	cz.sort()
	cx.sort()
	# UM SÓ MATERIAL PARA TODAS AS PERNAS. Onde duas pernas vizinhas se cruzam, as faces caem no
	# mesmo plano — e isso é inofensivo enquanto a fórmula que as pinta for a mesma: sendo tudo
	# calculado em coordenadas do MUNDO, as duas faces dão o mesmo pixel e a briga não se vê. Era
	# assim que as quinas do castelo já se cruzavam sem ninguém notar. Com material diferente dos
	# dois lados, a mesma briga vira flicker. E é verdade também na pedra: a base de um castelo é
	# uma massa só de alvenaria, não a receita de cada sala que ela sustenta.
	var mat := _material("muralha", "parede", "perna")
	for i in cz.size() - 1:
		var za: float = cz[i]
		var zb: float = cz[i + 1]
		if zb - za < 0.4:
			continue
		var zm: float = (za + zb) * 0.5
		# Dentro de uma faixa, os trechos livres vizinhos viram UMA caixa só: é o que mantém o
		# adarve inteiro, de 124 m, custando uma caixa em vez de trinta.
		var tem := false
		var ini := 0.0
		for j in cx.size() - 1:
			var xa: float = cx[j]
			var xb: float = cx[j + 1]
			var livre: bool = xb - xa >= 0.4 and not _apoiado(apoios, (xa + xb) * 0.5, zm)
			if livre and not tem:
				tem = true
				ini = xa
			if tem and (not livre or j == cx.size() - 2):
				var fim: float = xb if livre else xa
				lote.caixa(Vector3((ini + fim) * 0.5, (base + topo) * 0.5, zm),
					Vector3(fim - ini, topo - base, zb - za), mat, Color.WHITE, base)
				registro.append({"setor": s.nome, "tipo": "perna", "pos": Vector3((ini + fim) * 0.5, (base + topo) * 0.5, zm),
					"tam": Vector3(fim - ini, topo - base, zb - za)})
				tem = false


static func _apoiado(apoios: Array, x: float, z: float) -> bool:
	for r in apoios:
		if x > r[0] and x < r[1] and z > r[2] and z < r[3]:
			return true
	return false
