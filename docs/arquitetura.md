# A arquitetura do castelo — abóbadas, portais e pedra envelhecida

Documento de passagem, para quem for continuar a arquitetura do castelo sem ter participado da
conversa em que ela foi feita. Diz o que gera o quê, como refazer e o que ainda está em aberto.

O blockout, o terreno, as texturas por fórmula antigas e o cenário estão em [castelo.md](castelo.md).
Nada disso foi apagado. A arquitetura é uma camada **por cima** do blockout e se desliga com uma constante.

---

## 1. O que mudou

- **Câmera em terceira pessoa**, atrás do ombro (SpringArm que não atravessa parede). A isométrica
  continua no código.
- **As salas fechadas ganharam pé-direito, cobertura e estrutura**:
  - abóbadas de berço, de aresta e nervuradas (góticas);
  - pilares e responsões;
  - portais com aduelas e ombreiras;
  - janelas (seteira, lanceta, gradeada), vitrais e rosácea na capela;
  - telhados de ardósia com empenas de pedra.
- **Os pátios e as muralhas ganharam**:
  - talude e embasamento;
  - cordão, contrafortes escalonados e arcadas cegas;
  - ameias, cachorrada e mata-cães sobre os portões;
  - duas torres redondas flanqueando a ponte.
- **Os materiais são PBR** (cor, normal, ORM) e saem de fórmula, não de foto. O envelhecimento é
  aplicado no shader segundo a física da água: umidade no pé da parede, escorrido de chuva só ao ar
  livre, musgo só onde a água para, fuligem de cima para baixo e desgaste onde se pisa.

**Não mudou**:
- personagens, inimigos, armadura, armas, animação, combate, IA, inventário e progressão;
- a topologia dos 41 setores, o terreno e o cenário (nenhum objeto foi movido);
- a colisão de navegação: piso, paredes e rampas continuam sendo as caixas do blockout.

## 2. Ligar, desligar, restaurar

No topo de `scripts/castelo.gd`:

| constante | `true` | `false` |
| --- | --- | --- |
| `ARQUITETURA` | arquitetura nova | o castelo antigo **exatamente** como era (paredes de 5 m, corte de planta) |
| `TERCEIRA_PESSOA` | câmera atrás do ombro, mouse preso | a câmera isométrica de sempre |

As duas são independentes. Com ambas em `false`, os testes do castelo dão os mesmos números de
antes: coplanar 184,9 m², todos aprovados.

## 3. Mapa dos arquivos

| arquivo | o que é |
| --- | --- |
| `scripts/arquitetura/arquitetura_mapa.gd` | **O programa arquitetônico.** Por setor: tipo, pé-direito, tipo de teto, tipo de arco, telhado, janelas e fase construtiva. Também as torres de flanco. Editar aqui e regerar (seção 4). |
| `scripts/arquitetura/arquitetura_castelo.gd` | No jogo: carrega os GLB por setor, aplica material (tabelas `CONJUNTO` e `PEDRA`), corte por distância e colisões extras. |
| `shaders/arquitetura.gdshader` | Triplanar no mundo + envelhecimento (seção 6). |
| `shaders/vitral.gdshader` | Vidro escuro, luz do dia filtrada e vitral com chumbo. |
| `tools/arquitetura/exportar_programa.gd` | Godot → Blender: escreve `programa.json` (setores, paredes, vãos, obstáculos do cenário) e `blockout_ref.glb`. |
| `tools/arquitetura/kit.py` | **A biblioteca de módulos** (bpy-livre, só geometria): arcos, abóbadas, nervuras, colunas, contrafortes, ameias, cachorrada, mata-cães, janelas, escadas (inclusive helicoidal), torres, arcadas cegas. |
| `tools/arquitetura/castelo.py` | O montador: lê o programa, decide a cobertura de cada sala (`planejar`), veste paredes, põe portais, telhados e torres, e exporta. |
| `tools/arquitetura/texturas.py` | As texturas (numpy, dentro do Blender): silhar, cantaria, lajeado, alvenaria, calçada, terra, reboco, madeira, ardósia, ferro e a folha de clima. |
| `tools/arquitetura/castelo_arquitetura.blend` | A cena montada, para olhar e conferir. **Não é a fonte**: a fonte são os `.py`. |
| `assets/arquitetura/setores/*.glb` | Saída: um GLB por setor, mais `torres.glb`. |
| `assets/arquitetura/colisoes.json` | Saída: caixas e cilindros (pilares, contrafortes, volume das abóbadas). |
| `assets/arquitetura/texturas/` | Saída: PNG de 1024 px (512 px na madeira e no ferro), com `.import` comprimido em VRAM e mipmaps. |

Ganchos no código antigo, todos inertes com `ARQUITETURA = false`:
- `Setor.pe_direito` e `Setor.LAJE_TETO`;
- em `CasteloBlockout`: `material_de`, `sem_corte`, `rampa_oculta` e `registro`.

## 4. Como regerar

Requer o Blender 5.2 aberto com o addon MCP. Os comandos abaixo rodam pelo `execute_blender_code`;
o caminho do Godot está em `Jogar.cmd`.

```text
# 1. Godot → programa.json (só se mudou o mapa ou o ArquiteturaMapa)
godot --headless --path . --script res://tools/arquitetura/exportar_programa.gd

# 2. Blender: montar e exportar (~12 s)
p = r"<projeto>/tools/arquitetura/castelo.py"
exec(open(p, encoding="utf-8").read(), {"__file__": p, "__name__": "__main__",
     "EXECUTAR": True, "EXPORTAR": True, "REFERENCIA": False})

# 2b. Texturas (~8 s cada; SO_ESTES limita a lista)
p = r"<projeto>/tools/arquitetura/texturas.py"
exec(open(p, encoding="utf-8").read(), {"__file__": p, "__name__": "__main__", "SO_ESTES": ["silhar"]})

# 3. Godot importa
godot --headless --path . --import
```

Com `REFERENCIA: True`, o blockout (já com o pé-direito novo) e o terreno entram em cinza numa
coleção que não é exportada. Serve para conferir a arquitetura contra o chão.

Tudo é escrito em **coordenadas do Godot**. A conversão para o Blender, `(x, −z, y)`, só acontece
na hora de criar o objeto.

## 5. As decisões que não são óbvias

- **O blockout continua mandando.** A arquitetura não segura o jogador (exceto pilares,
  contrafortes e o volume das abóbadas). Por isso dá para refazê-la inteira sem mexer em
  navegação, IA ou testes de rampa.
- **Pé-direito efetivo.** Quando outro setor passa por cima (o adarve norte sobre o salão e a
  enfermaria), `ArquiteturaMapa._teto_livre` limita o pé-direito. O salão pediu 9 m e ganhou 5,15 m.
- **Naves em vez de floresta de colunas.** Trono, capela, antecâmara e salão (`NAVE` em `castelo.py`)
  têm uma nave central larga e duas colaterais, todas fechando na mesma altura (igreja-salão).
  - A nave corre de porta a porta (da entrada para o trono); `NAVE_EIXO` força o eixo quando há
    portas em três lados.
  - As outras salas usam grade uniforme, e `_tramos` nunca põe coluna no corredor entre duas portas.
- **Volume da abóbada como colisão.** Ele vai de `nascença` até `fecho + 0,6`, para o braço da
  câmera não subir por trás da abóbada (de costas ela é invisível).
  - Fica num corpo à parte, no grupo `ArquiteturaCastelo.GRUPO_TETO`, para quem sonda o chão de
    cima poder ignorá-lo (ver `castelo_rampa_test`).
- **Face enterrada não é gerada.** Somem o fundo de contraforte e embasamento colados na parede
  (`_caixa_quadro`, `prisma`) e o fundo das caixas do blockout assentadas no próprio chão.
  - Era invisível, mas pesava e acusava z-fighting.
- **Folga de 1,7 m entre contraforte e casa.** Menos que isso deixa uma fresta de 0,7–1,6 m em que
  a cápsula do jogador "quase passa" (`vila_test`).
- **Contraforte e arcada cega não encostam em portaria** (`toca_portaria`): na barbacã e no portão
  interno eles brigavam com as torres e o mata-cães.

## 6. O shader e a cor de vértice

| canal | significado |
| --- | --- |
| R | oclusão de canto (AO) |
| G | limpo (0 = canto onde a sujeira se junta) |
| B | desgaste (centro do degrau, topo do merlão) |
| A | altura acima do piso local ÷ 9 m |

A textura é amostrada em triplanar no espaço do mundo, com normais em *whiteout*. A folha
`clima.png` guarda quatro coisas, uma por canal:
- R: escorrido de chuva;
- G: grunge;
- B: a colônia de Gray-Scott (Karl Sims, f = 0,0367, k = 0,0649);
- A: rachaduras.

A força de cada efeito vem de `EstiloCastelo.receita` (a mesma tabela do castelo antigo), na escala
nova. **Regra da água:**
- dentro de sala o musgo só pega no pé da parede;
- em face virada para baixo o musgo não pega nunca;
- o escorrido só aparece ao ar livre.

## 7. Números

Medidos em 17/12/2026 numa GTX 1650, GL Compatibility, 1280 × 720.

| | |
| --- | --- |
| Triângulos da arquitetura (todos os setores) | 377 mil |
| Triângulos **desenhados**, pior ponto de vista (`tests/capture_3p.gd`) | 112 mil |
| Quadros por segundo (`tests/capture_fps.gd`) | 145, em todos os pontos (no campo aberto, 94) |
| Memória estática / de vídeo | 73 MB / 84 MB |
| Texturas | 11 conjuntos de 3 mapas, 1024 px, compressão VRAM |

Corte por distância (`ALCANCE`): a casca fica sempre; o detalhe some a 85 m e o interior a 55 m,
em degradê.

Testes: todos os `tests/*_test.gd` aprovados, nos dois modos.
- Coplanar: 231 m² com a arquitetura (limite 300; pior par 3 m²) e 184,9 m² sem ela.
- Tiveram de mudar por causa da arquitetura ou da câmera:
  - `castelo_rampa_test` ignora o volume das abóbadas;
  - `Atividade.fora_da_tela` mede distância (30 m) quando a câmera é em perspectiva;
  - `player._alvo_camera()` devolve a câmera do ombro em terceira pessoa.

Fotos à altura dos olhos, com a contagem de triângulos de cada uma:
`godot --path . --script res://tests/capture_3p.gd -- <pasta>`.

## 8. Em aberto

- **A planta em si** (muralha que não fecha, menagem fora do anel, tudo plano até o salão) tem
  uma proposta de replanejamento em [proposta_planta.md](proposta_planta.md), esperando aprovação.

- **Salão baixo.** O salão tem 5,15 m porque o adarve passa por cima. Para ganhar escala de verdade,
  o caminho é uma nave central mais alta, com clerestório, que fure o adarve (é mudança de mapa).
- **O silhar ainda lê regular demais de longe.** Pedra de tamanho fora da fiada (perpianho, pedra
  de amarração em duas fiadas) quebraria o ritmo. O lugar é `fiadas()`, em `texturas.py`.
- **Mais torres no perímetro.** Hoje só as duas da ponte. `TORRES`, em `ArquiteturaMapa`, aceita
  mais; falta escolher os cantos.
- **A biblioteca e as celas** usam grade uniforme e ficam escuras. É a luz do setor, não a
  geometria (`CasteloMapa`).
- **`castelo.gd:129`** chama `global_shader_parameter_get` em jogo e o Godot reclama no console.
  Isso já existia antes da arquitetura.
