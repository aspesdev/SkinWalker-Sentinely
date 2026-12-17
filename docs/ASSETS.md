# Walker Sentinely — Assets (modelos, áudios e imagens)

> **Para o Roblox Assistant:** este arquivo diz o que procurar na Toolbox e onde colocar.
> O jogo funciona sem nenhum asset: tudo tem uma versão feita por código.
> Cada asset que você adiciona só troca a versão simples por uma mais realista.

## 1. Modelos 3D → `ServerStorage > Assets`

Crie a pasta `Assets` dentro de `ServerStorage`, se ela ainda não existir. Arraste cada modelo para ela com **exatamente** o nome da tabela.

Regras para todos os modelos:
- Precisa ser um **Model** com as peças **Anchored** (exceto Body e Monster).
- **Apague os scripts** que vierem junto com o modelo da Toolbox (podem ser vírus/lag).
- O ponto de giro (**Pivot**) deve ficar **no chão, no centro** do modelo. A frente do modelo fica para **-Z** (LookVector).
- Prefira modelos com poucas peças, pois o jogo roda em celulares simples.

| Nome | O que procurar na Toolbox | Observações |
|---|---|---|
| `Van` | "ambulance van", "white van", "sprinter van" | Van branca do IML. A zona de entrega é criada pelo script atrás dela. |
| `Body` | "dead body", "corpse R15", "body bag" | Ideal ter PrimaryPart ou `HumanoidRootPart` (senão o script usa a primeira peça). O script ancora e cria o prompt de carregar. |
| `Monster` | "skinwalker", "creepy tall humanoid", "pale creature R15" | Forma final do monstro. **R15 com Humanoid**. Não ancore. Opcional: `Animation` com o nome `Run` e/ou `Transform`. |
| `StreetLight` | "old street light", "street lamp" | A peça da lâmpada deve se chamar `Lamp`. As luzes são adicionadas pelo script. |
| `Tree` | "tree low poly", "tropical tree" | Árvores do condomínio. |
| `Car` | "car low poly", "old car", "hatchback" | Carros do estacionamento. |
| `Sofa` | "sofa", "couch" | Sala dos apartamentos. |
| `TV` | "tv rack", "old tv" | Sala. |
| `Fridge` | "fridge", "refrigerator" | Cozinha. |
| `Bed` | "bed double" | Quarto. |
| `Wardrobe` | "wardrobe", "closet" | Quarto. |
| `DoorWood` | "wooden door" | Portas dos apartamentos (só a folha da porta, cerca de 4 × 7.5 studs). |
| `DoorMetal` | "metal door" | Portas de serviço e escadas. |

## 2. Áudios → `ReplicatedStorage > Shared > Assets` (tabela `Sounds`)

Troque o `0` pelo **número do ID** do áudio. Use só áudios **públicos** ou do próprio dono.

| Nome | Procure por |
|---|---|
| AmbientNight | "night crickets ambience", "city night ambience" |
| AmbientDrone | "horror drone", "dark ambience" |
| MenuMusic | "horror menu music", "eerie piano" |
| LampBuzz | "electric buzz", "fluorescent hum" |
| LampFlicker | "light flicker", "electric spark" |
| DoorOpen / DoorClose | "door open creak" / "door close" |
| PickupBody / DropBody | "body drag", "cloth rustle" / "body fall thud" |
| VanDoor / VanEngine | "car door slam" / "van engine idle" |
| Footstep | "footstep concrete" |
| Flashlight | "flashlight click" |
| UIHover / UIClick | "ui hover soft" / "ui click" |
| TransformCrack | "bone crack", "bones breaking" |
| TransformScream | "distorted scream", "monster scream" |
| TransformBreath | "creepy breathing", "wet breathing" |
| ChaseScream / ChaseMusic | "monster roar" / "chase music horror" |
| Heartbeat | "heartbeat" |
| Jumpscare | "jumpscare sound" |
| MonsterStep / MonsterWhisper | "heavy footstep" / "creepy whisper" |
| KeyboardMechanical / KeyboardMembrane | "mechanical keyboard typing" / "keyboard typing" |
| MouseClick / Fan / Cough / Sniff / Breathing / ChairSqueak | nome do som em inglês |

## 3. Imagens → `Shared > Assets` (tabela `Images`)

| Nome | Uso |
|---|---|
| Logo | Logo no menu (opcional: o título já é texto) |
| MonsterFace | Rosto no jumpscare |
| Vignette | Escurecimento nas bordas (opcional) |
| MenuBackground | Opcional (o menu já mostra o mapa 3D ao vivo) |
