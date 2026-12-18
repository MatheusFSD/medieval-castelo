class_name Atividade
extends Node
## Só gasta processamento com quem está na TELA. Faminto fora dela dorme: o nó inteiro desliga (física,
## IA, animação, som e desenho). Ao chegar perto da borda, acorda. Roda poucas vezes por segundo.
##
## As margens são em metros além da borda da tela, medidas no plano da câmera. Têm folga entre si
## (histerese) para ninguém ficar ligando e desligando na fronteira, e acordam antes de aparecer.
## Com a roda do mouse bem de perto, vale a tela no enquadramento normal: quem luta com você a 3 m não
## pode dormir só porque você aproximou a imagem.

const MARGEM_ACORDA := 3.0
const MARGEM_DORME := 5.0
const MARGEM_DESISTE := 14.0      # quem persegue continua fora da tela até aqui; depois esquece e dorme
const INTERVALO := 0.15

var _relogio := 0.0
var dormindo_agora := 0       # quantos famintos estão dormindo (para o teste e a medição)


func _process(delta: float) -> void:
	_relogio += delta
	if _relogio >= INTERVALO:
		_relogio = 0.0
		atualizar()


## Quantos metros o ponto está além da borda da tela (negativo: está dentro).
## Em terceira pessoa (perspectiva) não há "retângulo da tela" que valha: quem está atrás da câmera
## a 4 m pode atacar. Vale a distância: dentro de RAIO_PERSPECTIVA conta como na tela.
const RAIO_PERSPECTIVA := 30.0


static func fora_da_tela(camera: Camera3D, ponto: Vector3) -> float:
	if camera.projection == Camera3D.PROJECTION_PERSPECTIVE:
		return camera.global_position.distance_to(ponto) - RAIO_PERSPECTIVA
	var local := camera.global_transform.affine_inverse() * ponto
	var tela := camera.get_viewport().get_visible_rect().size
	var meia := maxf(camera.size, Jogador.CAMERA_TAMANHO) * 0.5
	return maxf(absf(local.x) - meia * tela.x / tela.y, absf(local.y) - meia)


## Uma passada: põe para dormir quem saiu da tela e acorda quem vai entrar nela.
func atualizar() -> void:
	var jogador := get_tree().get_first_node_in_group("jogador") as Jogador
	if jogador == null or jogador.camera == null:
		return
	var dormindo := 0
	for no in get_tree().get_nodes_in_group("famintos"):
		var f := no as Faminto
		if f == null:
			continue
		var fora := fora_da_tela(jogador.camera, f.global_position + Vector3(0, 0.9, 0))
		if f.dormindo:
			if fora <= MARGEM_ACORDA:
				f.acordar()
		elif fora > MARGEM_DORME and f.pode_dormir(fora > MARGEM_DESISTE):
			f.dormir()
		if f.dormindo:
			dormindo += 1
		else:
			f.animar(fora < MARGEM_ACORDA)
	dormindo_agora = dormindo
