# Tribola (protótipo Godot, experimental)

Protótipo nativo em Godot 4.7.2 e GDScript do conceito Tribola (ver `DESIGN.md`). É independente do jogo no browser,
do simulador JS e de `experiments/godot-vau/`. Não é produção.

## Jogar a build Windows
Abre `builds/Tribola.exe` com duplo clique. Não precisa de instalação.

| Ação | Controlo |
|---|---|
| Mover a câmara | arrastar com o botão esquerdo, ou WASD / setas (Shift mais depressa) |
| Rodar e inclinar | arrastar com o botão direito, ou Q/E (rodar) e Z/X (inclinar), com inércia |
| Zoom (até ao nível do chão) | roda do rato |
| Vistas preparadas | 1–6 |
| Qualidade (baixa / média / alta) | F2 |
| Desempenho | F3 |
| Captura de ecrã (para a pasta de dados do utilizador) | F12 |
| Esconder a ajuda / sair | H / Esc |

## Desenvolvimento
- Abrir o projeto: `Godot_v4.7.2-stable_win64.exe --path experiments/godot-tribola`. Renderer Forward+.
- Capturas e benchmark: `Godot --path experiments/godot-tribola -- --shots=<pasta absoluta>`. Guarda as 6 vistas e
  um `perf.json` com p50, p95 e máximo por preset. Opções de perfil: `--bench-only` e `--hide=terrain,trees,…`.
- Teste das transições de LOD: `-- --shots=<pasta> --lodseq` (e `--lod-hard` para reproduzir a troca brusca do T0).
- Build Windows: `Godot --headless --path experiments/godot-tribola --export-release "Windows Desktop" builds/Tribola.exe`.
  Usa os modelos de exportação 4.7.2 na pasta normal do Godot (`%APPDATA%\Godot\export_templates\4.7.2.stable`).
  `builds/` não entra no Git.
- Recursos copiados de outras branches: `tools/import-assets.sh`. Som ambiente: `node tools/gen-ambience.mjs`.
  Origem e licenças: `ASSETS.md`.

## Estado T0.1 (revisão do ambiente)
Mudanças em relação ao T0, sem sistemas novos:
- **LOD das árvores:** as árvores e o mato trocam de LOD com um dithering opaco, por instância, dentro de uma banda
  (médio: 110–140 m para as árvores, 50–65 m para o mato). Os ramos já não aparecem de repente. O granito troca de
  forma brusca, com histerese de 8 m, porque os dois LOD têm a mesma silhueta.
- **Relevo:** a base da encosta é irregular, com domos e dorsos de granito (na encosta e no lado da urze, onde dão
  cobertura). O granito pintado fica só nas faces muito íngremes, com escorrências. Os blocos juntam-se em tors meio
  enterrados e assentes no declive, com blocos no sopé e calhaus na berma, e têm a cor do granito do terreno.
- **De perto:** grão e calhaus finos no chão até 30 m, e erva mais densa.
- **Câmara:** inércia na rotação, inclinação e deslocamento por teclado, zoom mais suave e inclinação em Z/X (o R fica
  livre para o T1).

Medido numa NVIDIA GTX 1060 6GB a 1600 × 900, sem vsync, na mesma órbita de 8 s:

| Preset | T0 p50 / p95 | T0.1 p50 / p95 |
|---|---|---|
| baixa | 8,3 / 8,7 ms | 9,3 / 10,0 ms |
| média | 11,9 / 13,4 ms | 14,3 / 15,3 ms |
| alta | 15,3 / 16,7 ms | 20,0 / 22,2 ms |

Transição de LOD com a vista fixa sobre um souto e só a distância do LOD a variar, em passos de 1 m (diferença média
entre frames, relativa à mediana): T0 com salto de 5,4× aos 70 m; T0.1 com máximo de 1,5×, igual ao ruído de fundo.

Evidência em `production/qa/evidence/godot-tribola/`: `t0/`, `t0.1/` (mesmas vistas), `t0.1/compare/` (T0 à
esquerda e T0.1 à direita) e `t0.1/lod-hard/` e `t0.1/lod-dither/` (`lodseq.json`). A build do T0 continua disponível
localmente em `builds/Tribola-T0.exe`, para comparação.
