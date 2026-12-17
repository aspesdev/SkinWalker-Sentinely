# Walker Sentinely — Como montar no Roblox Studio

> **Para o Roblox Assistant:** siga os passos na ordem. Os scripts já estão prontos.
> Só estas configurações do Studio não vêm do código.

## 1. Trazer o código para o Studio

Opção A, com o plugin **Rojo**, recomendada:

```bash
rojo serve
```

Depois, no Studio, abra o plugin Rojo e clique em **Connect**.

Opção B, um arquivo de lugar pronto:

```bash
rojo build default.project.json -o WalkerSentinely.rbxlx
```

Depois abra o arquivo `WalkerSentinely.rbxlx` no Studio.

## 2. Configurações obrigatórias do Studio

| Onde | Propriedade | Valor | Por quê |
|---|---|---|---|
| Explorer > **VoiceChatService** | `UseAudioApi` | **Enabled** | Voz com filtro de rádio, roubo de voz, eco e fala do monstro |
| Explorer > **VoiceChatService** | `EnableDefaultVoice` | **false** | O ícone padrão do Roblox entregaria o monstro |
| Game Settings > **Communication** | Microphone | **On** | Voz é obrigatória |
| Game Settings > **Security** | Enable Studio Access to API Services | **On** | Salvar configurações, feedback, bans |
| Game Settings > **Avatar** | Avatar type | **R15** | O monstro copia avatares R15 |
| Game Settings > **Permissions** | Max players | **12** no lobby | Salas de 2 a 4 vão para servidores reservados |

O código já cuida de: primeira pessoa travada, chat de texto desligado, personagens que não aparecem sozinhos no lobby e o mapa noturno.

## 3. Dono do jogo e painel

1. Abra `ReplicatedStorage > Shared > Config`.
2. Coloque seu UserId em `OwnerUserIds = { 123456 }`.
3. No jogo, aperte **F2** ou o botão **PAINEL** no menu.

No Studio, quem testa já é admin (`Admin.StudioEveryoneAdmin`).

## 4. Testar

- **Voz e monstro:** use **Test > Clients and Servers** com 2 ou mais jogadores. A voz real do Roblox só funciona no jogo publicado, com contas que têm voz liberada. No Studio a obrigação de voz é ignorada (`Voice.BypassInStudio`).
- **Partida rápida:** no painel, aba Partida, clique em **Iniciar** com o modo desejado.
- **Salas com servidor reservado** só funcionam no jogo **publicado**. No Studio a partida roda no mesmo servidor.

## 5. O que o jogo proíbe (não mudar)

- **Chat de texto**: desligado (canais não entregam mensagens e a interface de chat fica oculta).
- **Terceira pessoa**: proibida, inclusive no modo espectador (você vê pelos olhos de quem está vivo).
- **Força do filtro de rádio**: só o dono altera, no painel (`Voice.RadioStrength`).

## 6. Assets

Veja [`docs/ASSETS.md`](ASSETS.md).
