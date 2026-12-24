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
| Restauro a partir de um clone limpo desta branch (`restore_assets.py`) | **272/272** ficheiros conferidos (manifestos V1 a V1.5) |
| Validador sobre o GLB restaurado (`validate.gd --ref V1 --helmet`) | **258/258**, 0 avisos |
| Contrato regenerado a partir do GLB restaurado | **idêntico byte a byte** ao `data/lusitanian-heavy-integration.json` do Git |
| Exemplo de integração isolado sobre os recursos restaurados | **220/220**, determinístico |
| Testes da migração do D: no clone limpo | 7/7 |
| Paridade three.js e Godot (V1.5) | 2052 poses, ≤ 0,001 mm, ≤ 0,105° (sem alterações desde `6ed6414`) |

## 3. Limitações que ficam

1. **Aprovação visual humana pendente.**
2. Sem reação ao golpe e sem morte. Em batalha, o loop continua e a queda é rígida.
3. Sem marcha em guarda: andar em combate usa a marcha armada, com a caetra ao flanco.
4. Sem IK de pés. Os clips ficam no sítio e o terreno inclinado não está tratado.
5. O alcance visual da lança (1,58–1,81 m da anca) fica abaixo do `max_reach` da simulação CP5.1 (2,75 m). É uma decisão da Codex (contrato, secção 6).
6. Emagrecimento por osso, não por músculo. A musculatura pintada na textura não mudou.
7. Os dedos amarrotam nas estocadas (morph `Grip_Right` da V1).
8. Sem LOD de malha: cerca de 19 k triângulos e texturas 2K.
9. O visualizador foi verificado num Chromium com WebGL por software, não num telemóvel real.
10. Sem falcata: a V1.2 trocou-a pela lança. Uma troca de arma em batalha não tem clip.

## 4. Restauro a partir de um checkout limpo

Executado a 2026-12-12 num clone novo de `architecture/character-integration-standard` (`2257e98`), sem nada do checkout de trabalho:

```sh
git clone --depth 1 --branch architecture/character-integration-standard https://github.com/AntonioSCosta/Sentinel.git
cd Sentinel/experiments/godot-tribola/character_integration
python tools/lusitanian_heavy/restore_assets.py                      # 272/272 files verified
A=$PWD/local/sentinel-assets
godot --headless --path $PWD/tools/lusitanian_heavy/godot -s validate.gd -- \
  --glb $A/lusitanian_heavy_v1_5/runtime/lusitanian_heavy_v1_5.glb --kit $PWD/../assets/kit/models \
  --ref $A/lusitanian_heavy_v1/runtime/lusitanian_heavy_v1.glb \
  --helmet $A/lusitanian_heavy_v1_3/runtime/lusitanian_helmet_v1_3.glb --report <abs json>   # 258/258
godot --headless --path $PWD/tools/lusitanian_heavy/godot -s export_contract.gd -- \
  --glb $A/lusitanian_heavy_v1_5/runtime/lusitanian_heavy_v1_5.glb \
  --manifest $PWD/data/lusitanian-heavy-v1.5-manifest.json --out <abs json> --kit $PWD/../assets/kit/models   # = Git
cd .. && godot --headless --path $PWD -s res://character_integration/lh_example/test_lh_integration.gd -- \
  --glb $A/lusitanian_heavy_v1_5/runtime/lusitanian_heavy_v1_5.glb \
  --helmet $A/lusitanian_heavy_v1_3/runtime/lusitanian_helmet_v1_3.glb   # 220/220
```

Sem o `--ref`, o validador salta as 5 verificações "igual à V1" e dá 253/253.
