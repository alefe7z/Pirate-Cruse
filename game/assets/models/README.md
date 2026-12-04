# Modelos 3D

Cada modelo é carregado pelo nome: `assets/models/<nome>.glb` (também aceita `.gltf`, `.tscn`, `.scn`).
Para trocar um modelo, salve o seu arquivo com o mesmo nome aqui. Se um arquivo faltar, o jogo usa uma cápsula colorida no lugar.

| Nome | Uso | Altura aproximada |
|---|---|---|
| `pirate` | Jogador | 2,1 m (com chapéu) |
| `npc_sailor` | Velho Barba (missões e loja) | 2 m |
| `skeleton` | Inimigo esqueleto | 1,9 m |
| `crab` | Inimigo caranguejo | 1 m |
| `captain` | Chefe Capitão Ossudo | 2,8 m |
| `palm`, `tree`, `bush`, `rock` | Vegetação e rochas (MultiMesh) | — |
| `chest` | Baú (parte `Lid` abre) | 1 m |
| `boat` | Navio (parte `Sail` infla) | 8 m de comprimento |
| `dock`, `hut`, `barrel`, `crate` | Vila | — |
| `coin`, `potion` | Itens coletáveis | — |

## Regras para exportar do Blender

- Formato **glTF Binary (.glb)**, com **+Y Up** ativado (padrão).
- **1 unidade = 1 metro**. Pés no chão na origem (Z = 0 no Blender).
- A frente do personagem aponta para **-Y no Blender** (vista frontal, tecla 1 do teclado numérico).
- **Aplique a escala e a rotação** (Ctrl+A → All Transforms) antes de exportar.
- A cor do material (Base Color) ou a textura (Base Color Texture) é usada pelo shader toon. Texturas de cor chapada ou *hand-painted* combinam melhor com o cel shading.
- Use normais suaves (*Shade Smooth* / *Shade Auto Smooth*) para o contorno preto ficar contínuo.

## Personagens: duas opções de animação

### Opção A: partes separadas (animação procedural, sem rig)
Divida o personagem em objetos com estes nomes. A origem de cada objeto fica na articulação:

| Objeto | Origem (pivô) |
|---|---|
| `Torso` | quadril |
| `Head` | pescoço |
| `ArmL`, `ArmR` | ombros (a arma pode ser filha de `ArmR`) |
| `LegL`, `LegR` | quadril, de cada lado |

O jogo anima andar, correr, pular, nadar, rolar e todos os golpes sozinho.

### Opção B: modelo com rig e animações (Mixamo, Blender etc.)
Se o .glb tiver um `AnimationPlayer`, o jogo usa as suas animações. Nomes procurados (o primeiro que existir):

| Estado | Nomes aceitos |
|---|---|
| parado | `idle`, `Idle` |
| andando / correndo | `walk`, `run` |
| pulo | `jump`, `fall` |
| nado | `swim` |
| esquiva | `roll`, `dodge` |
| combo | `attack1`, `attack2`, `attack3` (ou `attack`) |
| ataque giratório | `heavy`, `spin` |
| dano / morte | `hit`, `die`, `death` |

A velocidade de cada clipe de ataque é ajustada automaticamente para casar com o tempo do golpe.
