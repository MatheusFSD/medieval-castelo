# Cinza e Aço — a cidadela (v2)

A v1 (branch local `cidadela-v1`, commit `1ab81e6`) tinha montanhas pontiagudas, muralha dentro do fosso,
castelo mal encaixado e um monte de torre com cone. A v2 refez **a geografia, a terraplenagem, a circulação e
as muralhas**. Os 41 ids continuam com o mesmo nome e função; personagens, inimigos, armas, animações, mobília,
combate, controle e câmera não foram tocados (a mobília só é reposicionada pelo `CasteloMapa.remapear3`).

## Ligar, desligar, refazer

| O quê | Como |
|---|---|
| Voltar ao castelo antigo | `scripts/castelo_mapa.gd` → `CIDADELA := false` |
| Combate de volta | `scripts/castelo.gd` → `modo_exploracao := false` (static var). Em `true` (agora): só o protagonista, sem famintos e sem a armadura de teste, todos os portões de atalho abertos. Nada foi apagado. |
| Planta, terra, muralha, arrimos | `python3 tools/cidadela/cidadela.py` (~22 s) → `assets/cidadela/cidadela.json`, `terreno_2m.bin`, `terreno_1m.bin`, `recinto.png` |
| Malha da terra | `python3 tools/cidadela/malha_terreno.py` (~2 s) |
| Programa para o Blender | `godot --headless --path . --script res://tools/arquitetura/exportar_programa.gd` |
| Arquitetura e terra 3D | Blender (MCP): `exec` de `tools/arquitetura/castelo.py` (`EXECUTAR=False`, `PASTA_SAIDA=assets/cidadela/arquitetura`) e depois `tools/cidadela/massas.py` no mesmo `globals` (~25 s) |
| Depois de tudo | `godot --headless --path . --import` |

## Como é feita

1. **Relevo natural** (`relevo.py: natural`), sem olhar a planta: maciço de gaussianas elípticas giradas,
   bancadas de rocha (mesas de superelipse p=3, cantos redondos) que viram os degraus do promontório,
   domain warping, fBm moderado, estratos grossos, erosão térmica e hidráulica (D8, longe do miolo). Vales
   laterais e o desfiladeiro são polilinhas sinuosas com largura variável, por fora das áreas construídas.
   Do outro lado do desfiladeiro há um planalto: a ponte chega em terra na cota da entrada.
2. **Planta** (`planta.py`) com classes (ROOM, COURTYARD, STREET, DISTRICT, STAIR, RAMP, BRIDGE, WALL_WALK,
   LOOKOUT...). Só STAIR/RAMP/BRIDGE inclinam (máx. 0,56); toda porta liga setores na mesma cota. Níveis:
   N1 0 m (entrada, estábulos) · N2 12 m (vila, mercado, horta) · N3 30 m (armas, capela, salão) ·
   N4 46 m (biblioteca, enfermaria, pomar 38) · N5 64-118 m (torre, trono 92, menagem 118) · subterrâneo 8-16 m.
3. **Terraplenagem** (`terraplenar`): cada grupo de setores na mesma cota vira um platô horizontal
   (H = cota − 0,6 m dentro da margem de 3 m). **Dentro da muralha** não sobra encosta solta: cada célula fica na
   cota do platô mais próximo (socalco), com aterro/corte limitado a 16 m. Platô muito acima da terra natural
   (o terraço da menagem, o jardim suspenso) é construído: a terra fica embaixo dele. Sob escadas e adarves a
   terra fica abaixo da laje; sobre o subterrâneo, rocha de 6 m. Túneis e poços de escada são **furos** na terra
   (`terreno.furos`: NaN no HeightMapShape3D e triângulos tirados da malha).
4. **Muralha** (`muros.py`): o contorno (marching squares) da união suave da planta a 4 m, simplificado
   (Douglas-Peucker), em pedaços de 10 m; topo = chão de dentro + 8,5 m, pé = chão mais baixo até 6 m para fora.
   Torres (quadradas, redondas, poligonais, sem cone) nas viradas e a cada 42 m, só em chão firme. **Muros de
   arrimo** na divisa de cada socalco (171-190 pedaços), nunca dentro de um setor. O shader da terra pinta de
   cantaria a face íngreme dentro do recinto (`recinto.png`): degrau que ficou sem muro parece muro.
5. **Escadas em caracol** (6): a colisão é o helicoide exato (malha, 5° × 8 faixas radiais); a rampa nasce
   abaixo do piso de baixo e o patamar de cima começa onde ela acaba.

## Testes (seção 18 do pedido)

`godot --headless --path . --script res://tests/cidadela_test.gd`, cena montada em modo exploração:

| | Medido |
|---|---|
| 1/3. Atravessar sem muro no caminho | cápsula do jogador (r 0,35, 1,8 m, Jolt) em 173 percursos: as 125 travessias de porta nos dois sentidos, os 36 lances retos (ida e volta) e as 12 hélices (subida e descida). Nenhum travou. |
| 3b. Nada visual tapando porta | a cápsula só vê colisão; aqui toda malha visual perto de uma porta vira trimesh numa camada à parte e 2250 raios cruzam cada vão (3 alturas até 1,7 m × 3 faixas). Foi o que faltou para pegar o quebra-mar da ponte que tapava a barbacã. |
| 2. Tudo alcançável | da ponte, pelos vãos, com os atalhos fechados: todos os setores; os 41 ids presentes |
| 4. Chão horizontal | 369 pontos de raio na colisão dos setores planos: cota ± 0,12 m, normal ≥ 0,995 |
| 5. Terra não invade | terra ≥ 0,25 m abaixo do piso em todo ponto de todo setor de superfície |
| 6. Apoio | base de cortina, torre e arrimo abaixo da terra nas pontas |
| 7. Desempenho | memória estática 143 MB (headless); janela (GTX 1650, 11 pontos da rota): média 3,15 ms, pior 3,94 ms; pico de RAM do processo 433 MB |

**Prints**: depois de todo ajuste no castelo, `godot --path . --script res://tests/capture_cidadela.gd`
(com janela) salva 16 vistas em terceira pessoa pela rota em `capturas/cidadela/` (pasta separada,
com `.gdignore`).

Também passam: `castelo_test`, `castelo_rampa_test`, `vila_test`, `coplanar_test` (301 m², limite 400),
`famintos_castelo_test` (religa o combate), `smoke`, `armadura`, `relevo`, `otimizacao`, `pausa`.

## Limitações

- O tempo de partida (~41 min) é estimativa de dimensionamento, não medida jogando.
- Mirantes: a visada é medida por raio contra terra e muralha no gerador, não na cena.
- A extensão ainda é alongada (220 × 504 m com a ponte).
- Alguns degraus de socalco junto de escadas não têm muro de verdade (só a cantaria pintada pelo shader).
- `colisao`, `empurrao` e `juice` (cena antiga `main.tscn`) já falhavam antes e não foram mexidos.
