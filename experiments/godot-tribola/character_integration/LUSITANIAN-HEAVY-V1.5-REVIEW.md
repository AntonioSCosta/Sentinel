# Lusitanian Heavy V1.5 · revisão independente (character-animation-specialist)

Data: 2026-12-13. Revisão só em leitura: nada foi alterado nem executado. O Godot não estava instalado e os renders da V1.5 estão no repositório privado, por isso **não há veredicto visual próprio**. A revisão assenta nos documentos, no contrato, no `validate.gd`, em `lh_example/` e em cálculos sobre os pivots. Esta revisão substitui as três revisões perdidas (Godot, arte técnica e animação), que não foram repetidas.

Os pontos marcados com **(confirmado)** foram conferidos depois no código, com a linha indicada.

## Veredictos

| # | Tema | Veredicto | Resumo |
|---|---|---|---|
| 1 | Naturalidade das animações | preocupação | Loops em risco de congelar no Godot; o deslize dos pés não é verificado; o limite de 12° nas juntas dos loops é largo |
| 2 | Pega e transporte da lança | **problema** na guarda alta; o resto está OK | A troca de pega roda a lança 180° dentro da mão; a caetra roda a ≈ 487 °/s nas transições sem tempo próprio |
| 3 | Caetra e pulsos | OK no papel, com preocupações | Torção do antebraço não medida com o cotovelo quase direito; até 5 % de frames com a caetra a atravessar o corpo mais de 1,5 cm |
| 4 | Capacete histórico | preocupação | Encaixe bem verificado. Montefortino de bronze plausível como peça de elite, mas Estrabão fala de capacetes de nervo: decisão do world-builder e do art-director |
| 5 | Alcance visual e da simulação | problema de jogo, sem custo para o modelo | Prefere a opção A (`max_reach` próprio, ≈ 2,2 m), que pode juntar-se a E; ver `LUSITANIAN-HEAVY-REACH-DECISION.md` |
| 6 | Character Integration Standard | cumpre o núcleo | Ficam por cumprir: aprovação humana, root motion nos golpes, mudança de marcha em fase, IK dos pés, LOD de malha e evidência retida em `production/qa/evidence/` (privada por licença) |

## Bloqueantes antes da integração na batalha

1. **Aprovação visual humana (A7).**
2. **Loops (confirmado e corrigido a 2026-12-13, `LUSITANIAN-HEAVY-CHECKPOINT.md` secção 5).** Os 13 clips saem do GLB com `loop_mode` desligado (`data/lusitanian-heavy-integration.json`: 13 × `"loop": false`). O corpo toca-os sem mudar o modo (`lh_example/lusitanian_heavy_body.gd:188-192`), e o A4 não verifica a repetição. Em batalha, repouso, guarda e marcha podem parar ao fim de um ciclo. O visualizador three.js repete os clips por si, por isso **o telemóvel não mostra este problema**. Proposta de correção, por testar: no `build`, pôr `Animation.LOOP_LINEAR` nos clips com `kind == "loop"` e acrescentar ao A4 um caso que corra 1,5 ciclos e confirme que a pose continua a mudar. Precisa do Godot e do GLB privado para se verificar.
3. **Guarda alta (confirmado; fica como limitação conhecida, com `high_guard = false`).** `spear` e `spear_over` diferem 180° (Y −25° e Y +155°, na mesma posição). `_place_kit` mistura-os com `interpolate_with` (`lusitanian_heavy_body.gd:232`). A meio da troca, a haste atravessa a mão e o antebraço, e em `LH_guard_high → LH_block` a troca dura 0,12 s. Hoje fica contido porque `high_guard` é `false` por omissão (`lusitanian_heavy_body.gd:33`). Manter assim na integração até a troca ser vista e corrigida.
4. **Decisão de alcance da Codex** (`LUSITANIAN-HEAVY-REACH-DECISION.md`).

## Recomendações não bloqueantes (não alteram o que está aprovado)

- Fazer falhar o validador quando o pé apoiado desliza.
- Medir a torção do antebraço também com o cotovelo quase direito.
- Testar a folga da lança contra o capacete, os braços e as pernas abaixo do joelho, e cobrir a haste entre 1,2 e 1,45 m.
- Rever a tolerância de 5 % da caetra.
- Nas transições, verificar os pivots do equipamento e os pulsos, em todos os pares que a fachada pode pedir.
- Definir a janela ativa do bloqueio (`LH_block` não tem fases).
- Capturas de revisão com grandes planos das duas mãos, em câmara lenta e dos dois lados.

## O que o dono deve ver no telemóvel (página "Lusitanian Heavy V1.5")

- Guarda e as três estocadas dos dois lados: pulso direito no impacto e dedos amarrotados.
- Caetra na marcha e na corrida: tábua contra a coxa e o antebraço, e o pulso esquerdo.
- Capacete: forma, folga sobre as orelhas e a nuca, e posição na estocada por cima.
- Tronco mais magro contra a musculatura que continua pintada na textura.
- Pés a deslizar na marcha, na corrida e no passo das estocadas.
- `LH_defrun` não tem GIF da V1.5; vê-se só no visualizador 3D.
- A página toca os clips um a um, por isso as transições (por exemplo guarda e guarda alta) **não se veem** nela.
