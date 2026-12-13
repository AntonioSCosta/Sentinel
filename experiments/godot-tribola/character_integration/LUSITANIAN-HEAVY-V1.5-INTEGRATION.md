# Lusitanian Heavy V1.5: integração experimental no Tribola

Branch `feature/lusitanian-heavy-v15-integration`: CP5.1 (`8833410`) com o Standard e os loops (`44ceac4`).
**Desligada por omissão. Sem merge para `main` até ao playtest do responsável.**

## 1. Como ligar

| Opção (`main.gd`) | Efeito |
|---|---|
| `--scenario=lh_duel_1v1`, `lh_skirmish_3v3`, `lh_skirmish_3v3_slope`, `lh_group_10`, `lh_group_30`, `lh_group_60` | cenários experimentais com o arquétipo `lusitanian_heavy` |
| `--lh` | na emboscada, os `guerreiro` lusitanos passam a LH, sem mudar nenhum sorteio do RNG |
| `--lh-reach=2.75` | o LH usa a lança global (2,75 m) em vez da `spear_lh` (2,20 m) |
| `--lh-strict` | um fallback do LH é um erro, não um aviso |

Sem estas opções, o jogo fica igual à CP5.1. O teste `test_lh_battle.gd` confirma-o: com o LH desligado, a emboscada gera os mesmos papéis, outfits e posições, e nenhum LH.

## 2. O que foi integrado

- **UnitFactory**: perfil `lusitanian_heavy` (outfit `guerreiro_pesado`). Confere o contrato, os assets privados e o SHA-256 do GLB.
- **Fallback explícito**: se o corpo V1.5 não puder ser construído, a factory:
  - devolve o corpo Tribola;
  - conta-o em `by_profile`;
  - regista `{profile, reason}` em `fallbacks`;
  - marca o corpo com o meta `fallback`;
  - escreve um aviso (`--lh-strict`: um erro).

  Não há substituições silenciosas.
- **Combate**: `spear_lh` é uma cópia da lança com `max_reach` 2,20 m, só para o LH. A lança global e todos os outros arquétipos ficam iguais; o teste confirma-o.
- **Novo id de arma**: a apresentação passou a tratar `spear_lh` como lança em dois sítios.
  - `presentation_bridge.gd`: um golpe carregado do LH já não entra no ramo de espada (`Sword_Attack`), que reiniciava a estocada a meio.
  - `agent.gd` `wield_for_weapon`: um corpo Tribola de fallback com `spear_lh` mostra a lança, não a falcata.
  - Ambos foram encontrados na revisão de código; fica para a Antigravity, por tocar o bridge.
- **Tempos**: entrada `lusitanian_heavy` em `combat-timings.json`, medida nos clips:
  - preparação 0,22 s;
  - janela de golpe 0,22–0,36 s;
  - total 0,95 s.
- **Guarda alta**: desligada (`high_guard = false`).

## 3. Reação ao golpe e morte

**Origem**: o LH não tem clips próprios de golpe nem de morte. Reutilizam-se os clips UAL CC0 que o Tribola já carrega (`Troops.lib`): `Death01`, `Hit_Chest`, `Hit_Head` e `Hit_Knockback`.

**Retarget**: é feito em runtime, uma vez por execução, com a fórmula world-space do `convert_rig.py`:
- `R_tgt(t) = D(t) · R_tgt_rest`, com `D(t) = R_src(t) · R_src_rest⁻¹`;
- a translação da anca é escalada pela razão das alturas da anca.

O GLB não muda e não se gastaram créditos Meshy.

**Comportamento**:
- **Morte**: `LH_death`, o corpo inteiro com uma transição de 0,12 s. A personagem cai e fica deitada, com a anca a 0,07 m do chão. A lança sai da mão quando a anca já desceu 0,15 m; antes disso, lia-se como um desarme. A caetra sai do braço quando o corpo está no chão (a anca desceu 0,55 m); antes disso, ficava de cutelo, meio enterrada. As duas caem em tempo de queda livre e ficam deitadas no chão. O capacete fica no corpo.
- **Golpes**: camada aditiva só no tronco (`Spine`, `Spine1`, `Spine2`, `Neck`, `Head`), somada ao loop que estiver a tocar. Os braços mantêm a guarda e as pegas cozinhadas.
- **Fallback**: sem a biblioteca UAL, a morte volta a ser a queda rígida. Fica indicado:
  - no corpo: `death_mode = "rigid"` e o meta `fallback`;
  - na factory: em `fallbacks` (`lusitanian_heavy/reactions`), com aviso (`--lh-strict`: um erro).

  A tentativa só se faz uma vez por factory.
- **Agent intacto**: o deslize de 0,35 s da morte do CP5.1 (`Agent.die`) aplica-se a todas as personagens e não foi alterado. Depois dele, nenhum corpo de LH se mexe (medido).

## 4. Pontaria (apresentação; a simulação não muda)

**Problema**: o teste mediu a distância entre a haste (punho → ponta) e o eixo do tronco do defensor, desde o evento de golpe até ao fim da estocada (0,15 s). As estocadas cozinhadas passavam 0,3–0,4 m à direita do alvo.

**Correção**:
- **Guinada**: durante a estocada, a personagem roda o ângulo que põe a ponta no eixo do alvo a 1,5 m (6,8° nas duas estocadas). O ângulo é medido no clip e no socket quando o corpo é construído.
- **Inclinação**: em encosta, a lança inclina-se na mão em direção à altura do alvo (no máximo 0,6 rad). Lê o `target` do Agent e não o altera.

**Golpes que falham visivelmente o tronco** (> 0,10 m; terreno plano, seeds 1–3, 1v1 e 3v3):

| | `spear_lh` 2,20 m | `spear` 2,75 m |
|---|---|---|
| golpes do LH | 55 | 55 |
| falhas visíveis | **1** | **9** (golpes a 2,4–2,5 m) |
| distância centro-centro nos golpes | 1,17–1,92 m | 1,37–2,51 m |
| duração da escaramuça 3v3 | 11,6–12,6 s | 15,8–21,1 s |
| LH mortos (em 12 LH nos 3v3) | 2 | 0 |
| golpes recebidos pelo LH | 24 | 18 |

Os romanos morreram todos em todas as corridas.

**Na encosta** (3v3, declive até 49,6°): com a inclinação, as falhas visíveis descem de 7 para 4 em 13. A mediana do intervalo é 0.

**Proposta para a Codex** (a decisão é dela): o evento de golpe chega no início da janela (0,24 s), quando a ponta ainda está a 1,25 m. Contra um tronco a 1,5 m, a ponta chega 2 a 4 frames depois. Uma `hit_start_s` de 0,27 s no `lusitanian_heavy` alinharia o evento com o contacto. Não foi aplicada, por ser uma mudança de simulação.

**Alcance**: os dados reforçam a recomendação de ≈ 2,2 m de `LUSITANIAN-HEAVY-REACH-DECISION.md`. A troca de equilíbrio também é visível: com 2,20 m a escaramuça é mais curta, mas o LH expõe-se mais.

## 5. Passada e pés

**Correção do contrato**: a velocidade de solo estava medida no tornozelo, em relação à anca que balança, e dava 4,81 m/s. Na corrida, porém, o apoio é na planta do pé, que recua a 5,25 m/s. O `export_contract.gd` passou a medir no ponto de contacto (tornozelo ou planta, o que estiver mais perto do seu chão), em relação à raiz:
- marcha: 1,39 → 1,47 m/s;
- corrida e corrida defensiva: 4,81 → 5,25 m/s.

Só estes números mudaram no contrato.

**Deslize do pé de apoio** (isolado, à velocidade do clip):

| Clip | Antes | Depois (mediana / p95) |
|---|---|---|
| `LH_walk_armed` | 0,11 m/s | **0,05 / 0,27 m/s** |
| `LH_run_armed`, `LH_defrun` | 0,51 m/s | **0,20 / 0,61 m/s** |

**Na batalha**: a velocidade da passada (velocidade do clip × ritmo) coincide com a velocidade real do agente (desvio 0,00 m/s na mediana).

**Pés e chão**: não há IK de pés.
- Em plano, os pés ficam a −0,12…+0,23 m do terreno.
- Na encosta de 49,6°, ficam a −0,39…+0,37 m.

Limitação conhecida, à espera do trabalho do Astra no terreno.

## 6. Testes

| Suite | Resultado |
|---|---|
| `combat_core` | 58 verificações, 0 falhas |
| `combat_cp51` | 49 verificações, 0 falhas |
| A2 `validate.gd` (com `--ref`) | 258/258 |
| A4 `test_lh_integration.gd` | 329/329: loops, golpes, morte, lança no chão, queda rígida sem UAL, determinismo |
| `test_lh_battle.gd` | 160/160: perfis, factory, fallbacks, LH desligado, passada isolada, 13 batalhas reais (1v1 e 3v3, seeds 1–3, duas lanças, encosta) |

Comando da batalha (assets privados em `character_integration/local/sentinel-assets/`):

```sh
godot --headless --fixed-fps 60 --path experiments/godot-tribola \
  -s res://character_integration/test_lh_battle.gd -- --report=<abs json> [--quick]
```

## 7. Desempenho

`perf_lh.gd --counts=10,30,60`, 1280×720, Forward+, **renderização por software (llvmpipe/lavapipe, 4 núcleos)**, com
outra captura a correr em paralelo: os milissegundos por frame não representam uma GTX 1060; valem só para comparar
legado com LH na mesma máquina. Valores acima da cena vazia:

| N | corpo | triângulos | draw calls | objetos | memória de vídeo | passo de animação | frame |
|---|---|---|---|---|---|---|---|
| 10 | legado | +149 536 | +70 | +160 | +0,5 MB | 0,228 ms | 527,5 ms |
| 10 | LH | +317 930 | +187 | +935 | +128,5 MB | 0,315 ms | 559,8 ms |
| 30 | legado | +481 407 | +186 | +706 | +126,9 MB | 0,634 ms | 539,8 ms |
| 30 | LH | +957 960 | +386 | +2 797 | +134,7 MB | 1,159 ms | 682,0 ms |
| 60 | legado | +960 576 | +341 | +1 506 | +128,4 MB | 1,457 ms | 685,4 ms |
| 60 | LH | +1 869 938 | +649 | +5 506 | +145,4 MB | 2,502 ms | 913,8 ms |

O LH custa cerca do dobro em triângulos e 1,7–1,9× em draw calls; o passo de animação fica abaixo de 2,6 ms a 60
unidades. A memória de vídeo salta ~128 MB também no legado (10 → 30): esta medição não a atribui ao LH. Relatório completo:
`perf-forward.json` (não versionado; gerado pelo comando acima).

## 8. Capturas

Ver a secção 8 completa abaixo (preenchida depois das capturas).

## 9. Coordenação

- **Astra (campo de batalha 3D)**: o LH lê a altura do terreno pela `ground` da UnitFactory (`terrain.height_at`), e as capturas carregam `scenes/main.tscn` inteiro. Qualquer melhoria ao terreno, à luz ou à vegetação aparece sem tocar no LH. A falta de IK de pés é o ponto onde o novo terreno mais se notará.
- **Antigravity (game feel e recompensa)**: o LH segue a fachada que o `PresentationBridge` toca (`Hit_*`, `Death01`, `Shield_OneShot`, ritmos das estocadas) e não mexe nos sinais de combate. Mudanças de hitstop, abanão, VFX ou escolha de clips no bridge chegam ao LH sem alterações. Os estados `hit`, `dead` e `death_mode` do corpo podem servir de gancho.
- Nada destes dois trabalhos foi tocado.

## 10. Limitações

- Golpes e morte são clips UAL reutilizados, não animação aprovada do LH. O `Hit_Knockback` dobra o pescoço até 1402 °/s (limite 1500).
- Sem IK de pés (secção 5).
- Guarda alta desligada (troca de pega de 180°).
- O golpe chega 2 a 4 frames antes da ponta (proposta na secção 4).
- O ritmo da corrida está limitado a 0,5–1,6× a velocidade natural. Abaixo de 2,6 m/s a corrida desliza; o Agent não pede essas velocidades em corrida.
