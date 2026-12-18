class_name CasaObra
extends RefCounted
## Estado de UMA casa em construção (usado só por GeradorCasa e pelos casa_*.gd): parâmetros já
## normalizados, as quatro malhas (uma por material), a lista de volumes da planta e os sorteios.
##
## Sistema de coordenadas: base em y = 0, frente (porta principal) voltada para +Z. A câmera do jogo
## olha de +X/+Z, então as faces +X e +Z são as que mais aparecem.

var p: Dictionary
var pedra := ConstrucaoUtil.nova()
var reboco := ConstrucaoUtil.nova()
var madeira := ConstrucaoUtil.nova()
var telha := ConstrucaoUtil.nova()
var vols: Array = []             # volumes (ver CasaPlanta)
var portas_pos: Array = []       # portas do térreo já feitas: {pos, n, u, L, pu}
var escada: Dictionary = {}      # escada externa (vazio = sem): {lado}
var h: float                     # altura de um andar
var d: float                     # desgaste 0..1
var ruina: float                 # 0..1, só sobe com desgaste alto (telhado cai, paredes quebram)
var irr: float
var det: int
var cpx: int
var pal: Dictionary
var rc: RandomNumberGenerator    # variação de cor
var re: RandomNumberGenerator    # sorteios estruturais
var ruido: FastNoiseLite         # ruído 3D do desgaste (manchas, buracos)


func _init(q: Dictionary) -> void:
	p = q
	h = q.altura_andar * (1.45 if q.tipo == "capela" else 1.0)
	d = q.desgaste
	ruina = smoothstep(0.7, 0.95, d)
	irr = q.irregularidade
	det = q.detalhes
	cpx = q.complexidade
	pal = CasaCor.paleta(q.paleta)
	rc = RuidoProc.rng(q.seed, 901)
	re = RuidoProc.rng(q.seed, 902)
	ruido = RuidoProc.fbm(q.seed, 903, 0.55, 2)


func malhas() -> Array:
	return [pedra, reboco, madeira, telha]


func cor(chave: String, q := 0.07) -> Color:
	return ConstrucaoUtil.variar(pal[chave], rc, q)


## Número de 0..1 estável para a posição (ruído de desgaste).
func tom(pos: Vector3, escala := 1.0) -> float:
	return clampf(ruido.get_noise_3dv(pos * escala) * 0.8 + 0.5, 0.0, 1.0)
