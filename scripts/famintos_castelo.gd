class_name FamintosCastelo
extends RefCounted
## QUEM ESPERA EM CADA SALA. Como o cenário, é decisão e não sorteio: cada faminto tem a sua coordenada,
## e mexer aqui é mexer na dificuldade. Por enquanto só as salas do começo, as que já têm cenário.
##
##  - A PONTE FICA VAZIA: é onde se nasce e onde se aprende a andar.
##  - A barbacã apresenta a ameaça: dois, com as duas portas livres.
##  - No pátio eles estão em duplas e sozinhos, longe um do outro: dá para escolher a briga.
##  - Na vila são muitos e fracos, e o labirinto faz com que apareçam de perto.
##
## Para povoar outra sala, é só pôr a lista dela aqui. Cada ponto é (x, z) no mundo e tem que estar em
## chão livre: tests/famintos_castelo_test.gd confere. Quem está fora da tela não custa nada (Atividade).

const POR_SETOR := {
	"barbaca": [Vector2(4.2, 90.5), Vector2(-4.6, 88.6)],
	"patio_entrada": [
		Vector2(-10.0, 69.5), Vector2(-12.0, 66.5),      # debaixo da árvore morta
		Vector2(13.0, 62.0),                              # junto da carroça
		Vector2(-13.5, 56.5),                             # o do poço
		Vector2(2.6, 57.0), Vector2(-2.4, 58.6),         # guardam o portão do norte
	],
	"vila": [
		Vector2(-33.5, 67.8), Vector2(-40.5, 67.0),      # Rua da Entrada
		Vector2(-38.5, 52.5), Vector2(-33.0, 55.5),      # Pátio do Poço, o beco sem saída
		Vector2(-42.3, 79.5),                             # boca da Rua Torta
		Vector2(-39.0, 81.8), Vector2(-51.5, 81.6), Vector2(-66.0, 81.5),      # Rua de Baixo
		Vector2(-53.0, 64.0), Vector2(-56.8, 66.5), Vector2(-52.8, 70.0),      # Largo da Taverna
		Vector2(-57.0, 47.6),                             # Beco do Muro, perto da saída
	],
}
const MARGEM_PAREDE := 2.5       # m: a patrulha não encosta nas paredes do setor


static func construir(pai: Node3D, setores: Array) -> void:
	var semente := 1
	for s: Setor in setores:
		for p0: Vector2 in POR_SETOR.get(s.nome, []):
			var p := CasteloMapa.remapear(p0.x, p0.y)
			var f := Faminto.new()
			var area := Rect2(s.x0(), s.z0(), s.largura, s.profundidade).grow(-MARGEM_PAREDE)
			f.position = Vector3(p.x, s.altura_em(p.x, p.y) + 0.05, p.y)
			f.configurar(f.position, semente, area)
			pai.add_child(f)
			semente += 1
