# V0.10a — Aldeias interativas

Uma aldeia lusitana que se percorre a pé, em vez de um menu. Base: `experiment/sentinel-v05b-guerrilla-warfare` (`3594357`). `main` intocada.

## Como experimentar
1. Arrancar o jogo (cena principal). A companhia começa ao lado do Vau.
2. No painel do Vau, **Entrar**. WASD para andar, **E** para falar. A estrada a sul (ou a vereda a leste) volta ao mapa.
3. Estados: `godot --path . -s res://tools/capture_village.gd -- --out=DIR --id=vau --state=calm|resistance|fearful|scarce|punished`.

## O que há
- **Chefe** (casa grande a norte): fala conforme o estado; pede o que a aldeia precisa; envia voluntários (`Interactions.run("recruit")`).
- **Celeiro**: comprar 5 medidas (`Commands.buy_food`) ou deixar 5 do nosso grão (`Commands.give_food`, dá confiança).
- **Ferraria** (só onde há `smith`: Vau e Fonte): comprar a próxima peça (`Interactions.run("smith")` → `Commands.buy_arms`).
- Casas, fogueira, curral, campos e gente com rotinas simples (trabalham, esperam, afastam-se ou vêm cumprimentar).
- Interface: nome da aldeia e uma linha de ajuda que desaparecem; um prompt só quando há alguém ao alcance; um painel de diálogo com ≤ 4 opções. **Nenhum indicador permanente.**

## Estado visual (lido do registo da aldeia, `VillageLook`)
| Estado | Ambiente | Pessoas |
|---|---|---|
| calma | telhados e fumo, celeiro cheio | trabalham |
| resistência | jovens com lanças à espera | vêm ao encontro |
| medo (colaborante/receosa) | estandarte romano na praça | afastam-se para a porta |
| escassez | celeiro vazio, menos gado | metade parada |
| castigada/queimada | telhados queimados, campos mortos, sem gado, sem fumo | poucos, afastam-se |

## Decisões
- **Sem estado novo.** A cena não guarda nada: lê e altera o mesmo dicionário de campanha pelos comandos existentes. O save/load é, por isso, o já existente; `acted` dispara o autosave de `GameRoot`.
- **Sem tempo.** Entrar, sair e negociar não avançam horas; a campanha fica congelada (`place != null`) como em Oxthraca.
- **Reutilizado:** pipeline de cenas locais (`ScenarioMapLoader`, `EaglesRoadMap`, `MapRenderer2D`, `ExplorationAvatar2D`, `TacticalCamera2D`), `Interactions`/`Commands`/`Settlements`, `Strings` (en + pt-PT), arte `vau` e `oxthraca`.
- **Dados:** `local_scene: "village"` nas 11 aldeias (castros ficam de fora); `vau` ganha ferreiro para a aldeia inicial ter ferraria jogável.
- **Novo:** `scripts/exploration/village_{look,layout,folk,hud,scene_2d}.gd`; `MapRenderer2D.hearth_at` (retrocompatível); `Interactions` `enter` para aldeias; `GameRoot._open_village`.

## Limitações (honestas)
- Civis reutilizam o sprite do fundeiro desarmado (não há folhas de civis); parecem todos iguais e de braço levantado.
- Celeiro e ferraria usam os edifícios em ruína de Oxthraca: lêem-se como ruínas, não como edifícios vivos. É a maior falha visual.
- Campos são retângulos de riscas; o caminho até ao chefe tem bordas retas.
- O estado visual fixa-se à chegada; só as falas reagem a mudanças feitas lá dentro.
- Só aldeias; castros ainda não. Sem noite/inverno distintos além do tom do céu.
- O Vau (25 famílias) gera 4–9 casas com a mesma planta-base baralhada por semente: aldeias diferentes diferem pouco em desenho.
- Não há recrutamento se a companhia estiver longe ou sem voluntários: a opção aparece cinzenta com o motivo.

## Evidência
`docs/v010a-villages/*.png`: chegada, praça e diálogo do chefe, para os cinco estados (janela real, OpenGL3). Testes: `tools/test_village.gd` (53 verificações).
