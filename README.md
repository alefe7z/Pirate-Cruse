# Pirate Cruse

Um RPG de ação em **mundo aberto** com tema pirata, em **3D cel shading**, feito com **Godot 4.4** e modelos gerados pelo **Blender**.

![estilo](docs/screenshot_combat.png)

## O que já tem

- **Mundo aberto**: arquipélago procedural com 6 ilhas, oceano estilizado com ondas e espuma na costa, vegetação (palmeiras, pinheiros, arbustos, rochas e ~26 mil tufos de grama balançando com o vento), ciclo de dia e noite.
- **Cel shading**: shader toon próprio (faixas de luz duras, sombras azuladas, rim light, brilho especular toon) e contorno preto (*inverted hull*) em todos os modelos.
- **Combate fluido**: combo de 3 golpes com *input buffer*, ataque giratório, esquiva com invencibilidade, travar mira, *hit-stop*, tremor de câmera, números de dano, críticos, faíscas e arcos de golpe.
- **Inimigos com IA**: esqueletos, caranguejos e o chefe **Capitão Ossudo**, com patrulha, perseguição, ataques telegrafados (brilham em laranja antes de bater), atordoamento e respawn.
- **RPG**: XP e níveis, vida, stamina, ataque e defesa, ouro, inventário, armas equipáveis, loja, baús de tesouro e 4 missões em sequência.
- **Navio**: embarque no cais e navegue entre as ilhas. Também dá para nadar.
- **Interface**: barras de vida/stamina/XP, minimapa, bússola com marcador da missão, rastreador de missão, diálogo com NPC, inventário, pausa, tela de controles, salvar e carregar.
- Funciona com **teclado/mouse e controle**.

## Como rodar

1. Instale o [Godot 4.4+](https://godotengine.org/download) (versão padrão, não precisa de .NET).
2. No Godot: **Importar** → selecione `game/project.godot` → **Executar** (F5).

Ou pela linha de comando:

```bash
godot --path game
```

## Cena do Thousand Sunny

O protótipo do Thousand Sunny tem portas interativas, um jardim no convés,
velas animadas pelo vento, mar em cel shading e uma câmera submersa.

- [Projeto Godot da cena](godot/project.godot). Importe este arquivo no Godot 4 e pressione **F5** para começar no cais.
- [Cena editável no Blender](blender/thousand-sunny-mar-natural.blend). Abra no Blender 4.3 ou posterior.
- [Controles e detalhes da cena](godot/README.md).

## Controles

| Ação | Teclado / Mouse | Controle |
|---|---|---|
| Mover | WASD | Analógico esquerdo |
| Câmera | Mouse (roda = zoom) | Analógico direito |
| Correr | Shift | L3 |
| Pular | Espaço | A |
| Esquiva | Ctrl ou C | B |
| Ataque (combo) | Botão esquerdo | X |
| Ataque giratório | Botão direito | RB |
| Travar mira | Q | R3 |
| Interagir | E | Y |
| Poção / Rum | 1 / 2 | Direcional ↑ / ↓ |
| Inventário | Tab ou I | Back |
| Pausa | Esc | Start |
| Salvar / Carregar | F5 / F9 | — |

## Estrutura

```
game/                      Projeto Godot
  project.godot
  scenes/main.tscn         Cena principal (o mundo é montado por código)
  shaders/                 toon, contorno, água, grama
  scripts/
    autoload/game_state.gd Status, inventário, missões, save/load, mapeamento de controles
    core/model_lib.gd      Carrega modelos, aplica cel shading, MultiMesh
    actors/                Jogador, câmera, inimigos, animação procedural
    world/                 Mundo, terreno, navio, baú, NPC, itens
    ui/                    HUD, minimapa, bússola
  assets/models/           Modelos .glb (troque pelos seus aqui)
  tests/autotest.gd        Teste automático (joga sozinho e tira screenshots)
tools/blender/
  generate_assets.py       Gera todos os modelos no Blender e exporta .glb
```

## Pipeline do Blender

Todos os modelos atuais são gerados por script no Blender (`tools/blender/generate_assets.py`):

```bash
blender --background --python tools/blender/generate_assets.py
```

Também funciona sem abrir o Blender, usando o Blender como módulo Python:

```bash
pip install bpy
python tools/blender/generate_assets.py
```

Para gerar só alguns: `... generate_assets.py -- pirate boat`.

## Usar seus próprios modelos 3D

Coloque o arquivo em `game/assets/models/` **com o mesmo nome** do modelo que quer substituir (ex.: `pirate.glb`). O jogo carrega automaticamente e aplica o cel shading. Detalhes (escala, orientação, nomes das partes e animações) em [`game/assets/models/README.md`](game/assets/models/README.md).

## Teste automático

```bash
godot --headless --path game -- --autotest
```

Ele inicia o jogo, anda, fala com o NPC, aceita a missão, luta, abre um baú, navega e testa salvar/carregar. Com janela (sem `--headless`) também salva screenshots em `user://autotest/`.
