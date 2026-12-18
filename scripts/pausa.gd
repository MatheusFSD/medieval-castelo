class_name Pausa
extends Node
## Único nó do mundo que continua rodando com o jogo pausado: detecta a tecla de pausa.
## O resto da cena (jogador, famintos, partículas, animações) fica em PAUSABLE e para.

signal alternar


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func _process(_delta: float) -> void:
	if Input.is_action_just_pressed("pausa"):
		alternar.emit()
