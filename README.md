# Skinwalker Sentinely

Um protótipo de jogo de terror e dedução para Roblox: a cada rodada, um jogador
é escolhido como Skinwalker. Ele pode se aproximar de outro jogador e segurar
**E** para copiar a aparência e o nome exibido desse amigo. Depois, pode tocar
nos sobreviventes para eliminá-los; os sobreviventes vencem se escaparem até o
fim do tempo.

## Instalação no Roblox Studio

1. Abra uma experiência nova no Roblox Studio e mantenha `Players.CharacterAutoLoads`
   ativado para que os jogadores reapareçam normalmente entre rodadas.
2. Crie um `Script` em `ServerScriptService`, copie o conteúdo de
   `src/ServerScriptService/Skinwalker.server.lua` e cole nele.
3. Crie um `LocalScript` em `StarterPlayer > StarterPlayerScripts`, copie o
   conteúdo de `src/StarterPlayer/StarterPlayerScripts/SkinwalkerHud.client.lua`
   e cole nele.
4. Adicione um mapa de sua preferência com `SpawnLocation`s. Teste usando
   **Test > Start** com pelo menos dois jogadores.

As rodadas começam com 15 segundos de intervalo, duram até 120 segundos e
precisam de pelo menos dois jogadores. O servidor escolhe os papéis, valida a
distância e aplica as transformações para impedir que clientes escolham papéis
ou imitações arbitrariamente.
