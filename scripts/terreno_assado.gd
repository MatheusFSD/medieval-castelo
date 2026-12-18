class_name TerrenoAssado
extends Resource
## Resultado pré-calculado do Terreno (gerado por tools/assar_terreno.gd, lido pelo jogo).
##
## Guarda só o que é CARO de calcular em GDScript no carregamento: a grade de alturas, a de
## planura, os limiares das máscaras e a posição/escala/cor de cada tufo de grama. As máscaras de
## ruído em si NÃO ficam aqui: o FastNoiseLite as gera em código nativo em poucos ms e guardá-las
## custaria ~0,8 MB de download.
##
## A grama é guardada como o PRÓPRIO buffer de dados (`grama_buffer`), e não como um MultiMesh:
## quem assa roda em --headless, onde o renderizador é um dummy que não retém os dados das
## instâncias, e um MultiMesh gravado ali sai com todos os tufos na origem (foi o bug em que a
## grama sumiu). A malha do tufo é refeita no carregamento (4 folhas, custo desprezível).
##
## `assinatura` é um hash dos parâmetros do terreno e das áreas ocupadas do nível. Se mudar
## qualquer semente, constante ou construção, o hash muda e o jogo ignora este arquivo (gera do
## zero e avisa), em vez de usar dados velhos.

@export var assinatura := ""
@export var n := 0                                   # vértices por lado da grade
@export var alturas := PackedFloat32Array()          # n*n, em metros
@export var planos := PackedByteArray()              # n*n, 0..255 = planura 0..1
@export var corte_grama := 0.0
@export var corte_lama := 0.0
@export var corte_relevo := 0.0
@export var inclinacao_max := 0.0
@export var tufos := 0                               # quantidade de tufos de grama
@export var grama_buffer := PackedFloat32Array()     # Terreno.FLOATS_TUFO floats por tufo (formato do MultiMesh)
@export var grama_cortes := PackedInt32Array()       # onde cada bloco de grama começa (em tufos); blocos+1 itens
