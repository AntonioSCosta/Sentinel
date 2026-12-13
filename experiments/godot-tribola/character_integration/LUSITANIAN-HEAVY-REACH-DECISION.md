# Lusitanian Heavy · alcance da lança: visual contra simulação (decisão da Codex)

Estado: **proposta, por decidir pela Codex.** Este documento não altera o sistema de combate, a batalha nem a personagem V1.5, que está congelada.

## 1. O que se mede de cada lado

| Lado | Medida | Valor | Fonte |
|---|---|---|---|
| Personagem V1.5 | ponta da lança à frente da anca, no fotograma de impacto | baixa 1,81 m; alta 1,77 m; por cima 1,58 m (lança do kit, 2,30 m) | `data/lusitanian-heavy-integration.json`, `spear_reach` |
| CP5.1 | `spear.max_reach` / `min_reach` | 2,75 m / 1,10 m, **de centro a centro** | `scripts/combat/combat_profiles.gd:34`, `combat_resolver.gd:40` (`feature/tribola-cp5.1-integrated-combat`, `8833410`) |
| CP5.1 | avanço no golpe (`lunge_speed` 1,3 m/s, amortecido `exp(-7·dt)`) | ≈ 0,19 m no total | `combat_fsm.gd:307`, `agent.gd:230-232` |
| CP5.1 | distância a que a IA ataca | até `max_reach × 0,96` = 2,64 m; preferida `max_reach × 0,86` = 2,37 m | `combat_ai.gd:358`, `combat_locomotion.gd:138` |

A comparação justa não é 1,81 m contra 2,75 m. A ponta toca o defensor quando a distância **entre centros** é cerca de 1,81 m + 0,19 m de avanço + 0,15 m de meio tronco do defensor, ou seja **≈ 2,15 m**.

| Distância entre centros no golpe | Folga visual (a lança fica curta por) |
|---|---|
| 2,15 m | 0 |
| 2,37 m (preferida pela IA) | ≈ 0,22 m |
| 2,64 m (limite da IA) | ≈ 0,49 m |
| 2,75 m (`max_reach`) | ≈ 0,60 m |

Na estocada por cima (1,58 m) a folga é cerca de 0,23 m maior. Estes valores são estimativas a partir dos números acima e não foram medidos em batalha.

## 2. Opções

| # | Opção | O que muda | Custo de animação | Efeito no jogo | Risco |
|---|---|---|---|---|---|
| A | **Perfil de arma próprio do LH** (por exemplo `spear_lh`): `max_reach` ≈ 2,2 m, `min_reach` 1,10 m | um perfil novo em `combat_profiles.gd` e o `weapon_id` do perfil `lusitanian_heavy` | nenhum; a V1.5 fica congelada | a lança do LH perde ≈ 0,55 m de vantagem sobre a espada; a IA passa a preferir ≈ 1,9 m | balanço: rever a escaramuça 3v3 da CP5.1 e as sementes fixas |
| B | **Mais avanço no golpe**, só para o LH: `lunge_speed` ≈ 3,5 m/s (≈ 0,5 m de avanço) | um valor no perfil da arma | nenhum clip novo, mas os pés deslizam ≈ 0,3 m a mais no impacto | mantém os 2,75 m; o golpe parece mais arrojado | pés a deslizar visíveis em câmara próxima; mais deslocação pode empurrar unidades contra rochas |
| C | **Clip de estocada com passo à frente** (root motion de ≈ 0,5 m) | clip novo, mais B | reabre a personagem congelada: clip, validador e aprovação | o mais natural com 2,75 m | contraria o encerramento da V1.5; precisa de nova aprovação |
| D | **Lança mais comprida** (≈ 2,9 m) | troca o recurso da lança | grip e transporte a revalidar; arrasta no chão em marcha e corrida | fecha ≈ 0,6 m | pouco plausível para um guerreiro com caetra, que usava lança de uma mão de 2 a 2,5 m |
| E | **Escolha do clip pela distância**: baixa a partir de 1,9 m, por cima abaixo | só na fachada (`body.play_attack(distance)`) | nenhum | reduz, mas não fecha, a folga a partir de 2,2 m | só atenua o problema |
| F | **Deslizamento só visual** durante o golpe (a apresentação avança o corpo, a simulação não) | `PresentationBridge` | nenhum | fecha a folga no ecrã | o corpo afasta-se da posição simulada; tem de voltar no recuo |

## 3. Recomendação (a decisão é da Codex)

1. **A**, com `max_reach` entre 2,15 e 2,25 m. É a única opção que não mexe na personagem, não reabre a aprovação e alinha a simulação com o que se vê. Recomendo combinar com **E**, que não custa nada.
2. Se a Codex quiser manter a vantagem de alcance da lança: **B** moderado (até ≈ 0,35 m), aceitando algum deslizamento de pés. Fica **C** para uma versão futura da personagem, com aprovação própria.
3. Rejeitar **D**, por motivos históricos e de transporte.

## 4. Para fechar a decisão

- [ ] A Codex escolhe a opção e regista-a no seu documento de combate.
- [ ] Quem implementar corre a escaramuça 3v3 da CP5.1 com as sementes fixas antes e depois, e regista as diferenças nos resultados (determinismo: mesma semente, mesmas ordens).
- [ ] A secção 6 do contrato (`LUSITANIAN-HEAVY-INTEGRATION-CONTRACT.md`) passa a apontar para a opção escolhida.
