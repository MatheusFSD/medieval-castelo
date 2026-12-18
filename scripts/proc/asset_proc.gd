class_name AssetProc
extends Resource
## Um asset procedural já gerado e aprovado: é o que vai para `assets/proc/<categoria>/<nome>.res`
## e o que o jogo lê. Guarda também os parâmetros, para o visualizador poder reabrir e continuar
## de onde parou. A malha NÃO leva material (o material compartilhado é aplicado ao instanciar).

@export var gerador := ""                    # chave do gerador (ver BibliotecaProc.MATERIAIS), ex.: "pedra"
@export var nome := ""
@export var parametros := {}                 # os parâmetros que geraram a malha
@export var malha: ArrayMesh
@export var colisor: Shape3D                 # null = sem colisão (peça baixa demais)
@export var triangulos := 0
