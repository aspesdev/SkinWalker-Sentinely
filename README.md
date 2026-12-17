# Walker Sentinely

Jogo de terror para Roblox: um condomínio brasileiro à noite, 10 corpos para levar até a van do IML, e uma criatura que **copia** você: aparência, nome, voz, gírias e manias.

- Voz obrigatória, com filtro de rádio em todos. Chat de texto desligado.
- Primeira pessoa sempre, inclusive no modo espectador.
- Salas de 2 a 4 jogadores, nos modos Fácil, Médio, Difícil e Bizarro.
- Painel do dono (F2) que controla o jogo inteiro.

## Começar
- [`docs/SETUP.md`](docs/SETUP.md): como montar no Roblox Studio.
- [`docs/ASSETS.md`](docs/ASSETS.md): modelos e sons para procurar na Toolbox.

## Estrutura (Rojo)
| Pasta | Vai para |
|---|---|
| `src/ReplicatedFirst` | ReplicatedFirst (tela de carregamento) |
| `src/Shared` | ReplicatedStorage > Shared (config, remotes, dados) |
| `src/Server` | ServerScriptService > Server |
| `src/Client` | StarterPlayer > StarterPlayerScripts > Client |

Cada script começa com um bloco **INSTRUÇÕES PARA O ROBLOX ASSISTANT**, que explica o que ele faz e o que pode ser mudado.
