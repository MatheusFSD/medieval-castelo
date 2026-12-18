class_name CenarioProc
extends RefCounted
## Pedras, rochas, entulho e fragmentos de alvenaria na praça, em posições FIXAS escritas à mão
## (nada é sorteado em tempo de execução). Os assets vêm de assets/proc/pedras/*.res (gerados por
## tools/assar_pedras.gd): o jogo só lê arquivos, não gera malha.
##
## Cada colocação: a = asset, x/z = posição no mundo (m), giro = graus em Y, escala = perto de 1
## (variação pequena), afundar = quanto a base desce abaixo do chão (m). A pedra assenta no MENOR y
## do chão sob a sua base e afunda mais um pouco, então em declive nada flutua.
## Só tem colisão o que o asset tem (peça alta o bastante para barrar o personagem).
##
## Intenção de level design (praça de 80 x 80 m, muros em +-40; início em (0, 28), portão em (0, -40)):
##  - rochas grandes em grupos de 2-3 nos cantos e junto aos muros (a muralha deixa de ser uma parede lisa);
##  - dois grupos no meio do campo, longe do corredor do jogador: cobertura e pontos de referência;
##  - entulho e fragmentos encostados nas casas e ao pé da muralha (obra velha, ruína);
##  - pedras pequenas soltas em volta dos grupos e nas bordas das poças de lama (sem colisão).
## Regras (conferidas por tests/cenario_pedras_test.gd): nada dentro de construção nem da lama, nada
## com colisão a menos de 2,5 m do início, famintos, comida e braseiros, corredor de 4 m até o portão livre.

const CATEGORIA := "pedras"

const COLOCACOES := [
	# --- Canto noroeste (poça em (-34, -30): o grupo fica ao norte dela)
	{"a": "rocha_03", "x": -34.9, "z": -36.2, "giro": 20, "escala": 1.0, "afundar": 0.08},
	{"a": "rocha_02", "x": -27.2, "z": -35.4, "giro": 80, "escala": 0.95, "afundar": 0.06},
	{"a": "pedra_01", "x": -36.4, "z": -33.4, "giro": 0, "escala": 1.1, "afundar": 0.03},
	{"a": "fragmento_01", "x": -25.6, "z": -37.0, "giro": 35, "escala": 1.0, "afundar": 0.03},
	{"a": "entulho_01", "x": -22.9, "z": -36.6, "giro": 200, "escala": 1.0, "afundar": 0.03},
	# --- Muro norte, dos dois lados do portão
	{"a": "rocha_04", "x": -13.8, "z": -36.4, "giro": 100, "escala": 1.0, "afundar": 0.08},
	{"a": "entulho_03", "x": -10.4, "z": -34.6, "giro": 60, "escala": 1.0, "afundar": 0.03},
	{"a": "rocha_01", "x": 7.6, "z": -36.6, "giro": -30, "escala": 0.9, "afundar": 0.08},
	{"a": "entulho_02", "x": 18.0, "z": -36.6, "giro": 15, "escala": 0.9, "afundar": 0.03},
	{"a": "rocha_02", "x": 23.5, "z": -35.0, "giro": 150, "escala": 1.0, "afundar": 0.06},
	# --- Canto nordeste
	{"a": "rocha_01", "x": 34.2, "z": -36.0, "giro": 10, "escala": 1.0, "afundar": 0.08},
	{"a": "rocha_04", "x": 36.2, "z": -31.6, "giro": 200, "escala": 0.9, "afundar": 0.06},
	{"a": "pedra_05", "x": 32.4, "z": -32.0, "giro": 25, "escala": 1.0, "afundar": 0.03},
	# --- Muro leste
	{"a": "rocha_03", "x": 36.2, "z": -17.4, "giro": 70, "escala": 0.95, "afundar": 0.08},
	{"a": "rocha_02", "x": 36.8, "z": -7.0, "giro": 160, "escala": 1.0, "afundar": 0.06},
	{"a": "fragmento_02", "x": 36.4, "z": 8.6, "giro": 30, "escala": 1.0, "afundar": 0.03},
	{"a": "entulho_03", "x": 36.0, "z": 23.6, "giro": 120, "escala": 1.0, "afundar": 0.03},
	# --- Canto sudeste e muro sul
	{"a": "rocha_01", "x": 30.4, "z": 35.8, "giro": 220, "escala": 0.9, "afundar": 0.08},
	{"a": "rocha_04", "x": 36.4, "z": 37.0, "giro": 45, "escala": 0.9, "afundar": 0.06},
	{"a": "rocha_03", "x": 14.2, "z": 36.4, "giro": 5, "escala": 0.95, "afundar": 0.08},
	{"a": "rocha_02", "x": -14.2, "z": 36.6, "giro": 30, "escala": 1.0, "afundar": 0.06},
	{"a": "entulho_01", "x": -20.4, "z": 36.2, "giro": 90, "escala": 0.9, "afundar": 0.03},
	# --- Sudoeste, depois da torre, e muro oeste
	{"a": "rocha_03", "x": -35.2, "z": 21.6, "giro": 40, "escala": 0.9, "afundar": 0.08},
	{"a": "rocha_04", "x": -36.8, "z": 10.4, "giro": 10, "escala": 1.0, "afundar": 0.06},
	{"a": "fragmento_03", "x": -36.2, "z": 16.2, "giro": 90, "escala": 1.0, "afundar": 0.03},
	{"a": "rocha_02", "x": -36.8, "z": -8.4, "giro": 120, "escala": 1.0, "afundar": 0.06},
	{"a": "entulho_02", "x": -35.6, "z": -18.2, "giro": 50, "escala": 0.85, "afundar": 0.03},
	# --- Meio do campo: dois grupos de cobertura, fora do corredor do jogador
	{"a": "rocha_01", "x": -5.0, "z": -13.6, "giro": 40, "escala": 1.0, "afundar": 0.08},
	{"a": "rocha_02", "x": -9.4, "z": -14.2, "giro": 110, "escala": 0.9, "afundar": 0.06},
	{"a": "pedra_03", "x": -4.4, "z": -8.4, "giro": 200, "escala": 1.0, "afundar": 0.03},
	{"a": "rocha_03", "x": 10.0, "z": 12.2, "giro": 200, "escala": 0.95, "afundar": 0.08},
	{"a": "rocha_04", "x": 8.0, "z": 8.8, "giro": 330, "escala": 0.9, "afundar": 0.06},
	# --- Bordas de poça
	{"a": "pedra_02", "x": 7.2, "z": 3.2, "giro": 90, "escala": 1.0, "afundar": 0.03},
	{"a": "pedra_04", "x": 2.8, "z": -2.9, "giro": 40, "escala": 1.0, "afundar": 0.03},
	{"a": "pedra_05", "x": 13.8, "z": 19.8, "giro": 20, "escala": 0.9, "afundar": 0.03},
	{"a": "pedra_01", "x": -6.8, "z": 12.2, "giro": 180, "escala": 0.9, "afundar": 0.03},
	# --- Junto às casas (entulho e fragmentos de obra)
	{"a": "entulho_01", "x": -21.5, "z": -25.0, "giro": 90, "escala": 1.0, "afundar": 0.03},
	{"a": "fragmento_01", "x": -19.8, "z": -15.6, "giro": 20, "escala": 1.0, "afundar": 0.03},
	{"a": "fragmento_02", "x": -17.5, "z": 6.8, "giro": 330, "escala": 0.9, "afundar": 0.03},
	{"a": "entulho_02", "x": -23.8, "z": 10.2, "giro": 10, "escala": 0.9, "afundar": 0.03},
	{"a": "entulho_01", "x": 16.2, "z": -21.6, "giro": 280, "escala": 0.85, "afundar": 0.03},
	{"a": "entulho_03", "x": 24.4, "z": 16.4, "giro": 0, "escala": 1.0, "afundar": 0.03},
	{"a": "fragmento_01", "x": 20.2, "z": 5.2, "giro": 160, "escala": 1.0, "afundar": 0.03},
]


## Todas as colocações da praça: as pedras desta tabela mais as de CenarioPraca (vegetação,
## cemitério, objetos e o bairro além do muro).
static func colocacoes() -> Array:
	var r := COLOCACOES.duplicate()
	r.append_array(CenarioPraca.todas())
	return r


## Instancia tudo sob um nó "Cenario" e o devolve. O Terreno já precisa existir (as peças assentam
## sobre o relevo). Assets iguais compartilham a MESMA malha e o mesmo material.
static func construir(pai: Node3D) -> Node3D:
	var raiz := Node3D.new()
	raiz.name = "Cenario"
	pai.add_child(raiz)
	var assets := {}
	var lista := colocacoes()
	for i in lista.size():
		var c: Dictionary = lista[i]
		var cat: String = c.get("cat", CATEGORIA)
		var chave: String = cat + "/" + c.a
		if not assets.has(chave):
			assets[chave] = BibliotecaProc.carregar(cat, c.a)
			if assets[chave] == null:
				push_warning("CenarioProc: asset %s não encontrado (rode tools/assar_assets.gd)" % chave)
		if assets[chave] != null:
			_colocar(raiz, i, c, assets[chave])
	return raiz


## Raio da peça no chão: o campo `pegada` (uma árvore mede o tronco, não a copa) ou metade da peça,
## no máximo 2,5 m. Serve para espaçamento e para os limites, não para assentar.
static func pegada(asset: AssetProc, c: Dictionary) -> float:
	if c.has("pegada"):
		return float(c.pegada) * float(c.escala)
	var s := asset.malha.get_aabb().size
	return minf(0.5 * maxf(s.x, s.z) * float(c.escala), 2.5)


## Os nove pontos do chão sob a peça: o centro e oito em volta. Com `pegada` é um círculo desse
## raio (árvores, postes: só o pé importa); sem ele, a própria pegada retangular, já girada.
## y_base e os testes usam os MESMOS pontos, para o que é medido ser o que é construído.
static func pontos_base(asset: AssetProc, c: Dictionary) -> Array:
	var pts := [Vector2(c.x, c.z)]
	if c.has("pegada"):
		var r := float(c.pegada) * float(c.escala)
		for k in 8:
			pts.append(Vector2(c.x, c.z) + Vector2.from_angle(k * TAU / 8.0) * r)
		return pts
	var s := asset.malha.get_aabb().size * float(c.escala)
	var giro := deg_to_rad(c.giro)
	for dx in [-0.4, 0.0, 0.4]:
		for dz in [-0.4, 0.0, 0.4]:
			if dx == 0.0 and dz == 0.0:
				continue
			var l := Vector3(dx * s.x, 0.0, dz * s.z).rotated(Vector3.UP, giro)
			pts.append(Vector2(c.x + l.x, c.z + l.z))
	return pts


## y em que a origem do asset fica: o MENOR chão sob a base menos `afundar`. Com o menor, uma peça
## em declive enterra de um lado em vez de flutuar do outro.
static func y_base(asset: AssetProc, c: Dictionary) -> float:
	var menor := 1e9
	for q in pontos_base(asset, c):
		menor = minf(menor, Terreno.altura_em(q.x, q.y))
	return menor - float(c.afundar)


## Raio do círculo que contém a pegada do asset já com a escala e o giro (conservador).
static func raio(asset: AssetProc, c: Dictionary) -> float:
	var s := asset.malha.get_aabb().size
	return 0.5 * sqrt(s.x * s.x + s.z * s.z) * float(c.escala)


static func _colocar(raiz: Node3D, i: int, c: Dictionary, asset: AssetProc) -> void:
	var visual := BibliotecaProc.instanciar(asset)       # mesma malha e mesmo material em todas as colocações
	visual.scale = Vector3.ONE * float(c.escala)
	var pos := Vector3(c.x, y_base(asset, c), c.z)
	# O nome começa por "Pedra" porque é o que a detecção de paredes à frente do personagem procura.
	var nome := "Pedra_%s_%d" % [c.a, i]
	if asset.colisor == null:
		visual.name = nome
		visual.position = pos
		visual.rotation.y = deg_to_rad(c.giro)
		raiz.add_child(visual)
		return
	var corpo := StaticBody3D.new()
	corpo.name = nome
	corpo.position = pos
	corpo.rotation.y = deg_to_rad(c.giro)
	raiz.add_child(corpo)
	corpo.add_child(visual)
	var col := CollisionShape3D.new()
	col.shape = _forma(asset, float(c.escala))
	corpo.add_child(col)


## O colisor do asset na escala da colocação: os pontos escalados num convexo novo (o corpo não é
## escalado, o motor não gosta de escala em corpos de física).
static func _forma(asset: AssetProc, escala: float) -> Shape3D:
	if is_equal_approx(escala, 1.0):
		return asset.colisor
	var forma := ConvexPolygonShape3D.new()
	var pts := PackedVector3Array()
	for p in (asset.colisor as ConvexPolygonShape3D).points:
		pts.append(p * escala)
	forma.points = pts
	return forma
