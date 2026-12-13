# Lusitanian Heavy · encerramento do desenvolvimento individual (checkpoint V1.5)

O desenvolvimento individual terminou a 2026-12-12. A V1.5 é o último checkpoint e fica congelada: este registo não altera modelo, clips, sockets nem ferramentas.

**A aprovação visual humana da V1.5 ainda está pendente.** O utilizador deu o desenvolvimento por terminado, mas não registou aprovação. A personagem não está integrada no jogo, e a ligação à `UnitFactory` só se faz depois dessa aprovação (`LUSITANIAN-HEAVY-INTEGRATION-CONTRACT.md`, secção 8).

## 1. Checkpoint

| | |
|---|---|
| Versão | V1.5: braços e mãos a 90 %, corpo mais magro, sem couraça |
| Commit Sentinel (personagem) | `6ed6414`, em `art/lusitanian-heavy-v1` (público, sem tags por regra do projeto) |
| Commit privado (recursos) | `6a72352`, em `AntonioSCosta/sentinel-assets` `main`: 27 ficheiros, 32,1 MB, pasta `lusitanian_heavy_v1_5/` |
| GLB de runtime | `lusitanian_heavy_v1_5/runtime/lusitanian_heavy_v1_5.glb`, SHA-256 `7a793ad7e26ea8f627b57a13951075ae09b2d4c69e01a38b0a9f2693e0ba4956` (11 489 816 B) |
| Base remodelada | `lusitanian_heavy_v1_5/intermediate/base_v15.glb`, `75913f9cd0039a425a93bc64a7466ddf79a4d509f3868a20c5ae6283f1032b34` |
| Capacete | `lusitanian_heavy_v1_3/runtime/lusitanian_helmet_v1_3.glb` (V1.3, sem alterações) |
| Manifesto | `data/lusitanian-heavy-v1.5-manifest.json` (os V1 a V1.4 continuam válidos e necessários) |
| Créditos Meshy | 0 na V1.5 e 0 nesta consolidação |
| Visualizador (telemóvel) | artifact "Lusitanian Heavy V1.5": V1.5 / V1.4 lado a lado, GIFs, validação. Privado até o dono o partilhar |

## 2. Verificações deste encerramento

| Verificação | Resultado |
|---|---|
| Restauro a partir de um clone limpo desta branch (`restore_assets.py`) | 272/272 ficheiros, tamanho e SHA-256 |
| Validador sobre o GLB restaurado (`validate.gd --helmet --ref`) | 258/258 (253/253 sem `--ref`) |
| Contrato regenerado a partir do GLB restaurado, igual ao do Git | idêntico byte a byte |
| Exemplo de integração isolado (`lh_example/test_lh_integration.gd`) | 304/304, determinístico (2026-12-13, com as verificações de loop) |
| Paridade three.js e Godot (V1.5) | 2052 poses, ≤ 0,001 mm, ≤ 0,105° (sem alterações desde `6ed6414`) |

## 3. Limitações que ficam

1. **Aprovação visual humana pendente.**
2. Reação ao golpe e morte: na branch `feature/lusitanian-heavy-v15-integration`, os clips UAL CC0 do projeto são reutilizados com retarget em runtime (morte de corpo inteiro, golpes somados ao tronco). Ver `LUSITANIAN-HEAVY-V1.5-INTEGRATION.md`.
3. Sem marcha em guarda: andar em combate usa a marcha armada, com a caetra ao flanco.
4. Sem IK de pés. Os clips ficam no sítio e o terreno inclinado não está tratado.
5. O alcance visual da lança (1,58–1,81 m da anca) fica abaixo do `max_reach` da simulação CP5.1 (2,75 m). É uma decisão da Codex (contrato, secção 6).
6. Emagrecimento por osso, não por músculo. A musculatura pintada na textura não mudou.
7. Os dedos amarrotam nas estocadas (morph `Grip_Right` da V1).
8. Sem LOD de malha: cerca de 19 k triângulos e texturas 2K.
9. O visualizador foi verificado num Chromium com WebGL por software, não num telemóvel real.
10. Sem falcata: a V1.2 trocou-a pela lança. Uma troca de arma em batalha não tem clip.
11. Revisão independente de animação (`LUSITANIAN-HEAVY-V1.5-REVIEW.md`). Os loops paravam ao fim de um ciclo no Godot; ficou corrigido a 2026-12-13 no corpo e no contrato, sem tocar no GLB (secção 5). A guarda alta fica desligada (`high_guard = false`), por causa da troca de pega de 180°.

## 4. Restauro a partir de um checkout limpo

Executado a 2026-12-12, depois do push de `2257e98` para `architecture/character-integration-standard`, num clone novo dessa branch (Godot 4.7 headless, Linux). `$A` é a pasta de destino do restauro.

```sh
python character_integration/tools/lusitanian_heavy/restore_assets.py --dest $A
V15=$A/lusitanian_heavy_v1_5/runtime/lusitanian_heavy_v1_5.glb
V1=$A/lusitanian_heavy_v1/runtime/lusitanian_heavy_v1.glb
HELM=$A/lusitanian_heavy_v1_3/runtime/lusitanian_helmet_v1_3.glb
godot --headless --path $PWD/character_integration/tools/lusitanian_heavy/godot -s validate.gd -- \
  --glb $V15 --kit $PWD/assets/kit/models --helmet $HELM --ref $V1 --report /tmp/lh-validate.json
# contrato: export_contract.gd (ver o cabeçalho) sobre $V15, depois git diff
godot --headless --path $PWD -s res://character_integration/lh_example/test_lh_integration.gd -- \
  --glb $V15 --helmet $HELM --report /tmp/lh-example.json
```

| Passo | Resultado |
|---|---|
| A1 restauro | 272/272 ficheiros com tamanho e SHA-256 corretos |
| A2 validador | 258/258 com `--ref`. Sem `--ref` dá 253/253: os 5 controlos de `_check_unchanged` (clips da V1 que não podem mudar) só correm com a referência. |
| A3 contrato | `data/lusitanian-heavy-integration.json` regenerado é idêntico byte a byte ao do Git |
| A4 exemplo isolado | 220/220, determinístico |

O restauro depende do acesso ao repositório privado `AntonioSCosta/sentinel-assets`.

## 5. Correção dos loops (2026-12-13)

O glTF não guarda o modo de loop, por isso os 13 clips entravam com `LOOP_NONE`. No Godot, repouso, marcha, corrida, corrida defensiva e guarda paravam ao fim do primeiro ciclo: a guarda congelava aos 1,67 s.

- **Correção:** o contrato declara `loop` por clip, com 9 contínuos e 4 pontuais (`export_contract.gd`). O corpo aplica `LOOP_LINEAR` ou `LOOP_NONE` no `build` (`lusitanian_heavy_body.gd`). O GLB, os clips, o capacete e os manifestos não mudaram (SHA-256 `7a793ad7…` igual).
- **A4 antes da correção:** 287/304 com as novas verificações. Detetou 12 troços congelados, incluindo passos do plano original (por exemplo, a corrida de 1,2 s num ciclo de 0,63 s).
- **A4 depois:** 304/304, determinístico.
  - Estados mantidos entre 2,4 e 3,9 ciclos: repouso, marcha, corrida, guarda e corrida defensiva.
  - Três estocadas seguidas, depois 4 s de guarda e a marcha.
  - Nenhum troço parado mais de 0,25 s.
  - Juntas dos 9 loops: do último ao primeiro frame, no máximo 1,5× o maior passo interno; do fim ao início, no máximo 2,0°.
  - Os 4 one-shots não repetem.
  - Pico entre clips de 1348 °/s, no pé direito ao passar da corrida para a guarda. Antes era 1117 °/s, porque a corrida estava parada; o limite é 1500 °/s.
- **A2:** 258/258 com `--ref`, 0 avisos, sem regressões nos clips aprovados.
- **A3:** contrato regenerado. Só mudou `loop` nos 9 clips contínuos.
