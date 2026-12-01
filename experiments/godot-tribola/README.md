# Tribola (protótipo Godot, experimental)

Protótipo nativo em Godot 4.7.2 e GDScript do conceito Tribola (ver `DESIGN.md`). É independente do jogo no browser,
do simulador JS e de `experiments/godot-vau/`. Não é produção.

## Jogar a build Windows
Abre `builds/Tribola.exe` com duplo clique. Não precisa de instalação.

| Ação | Controlo |
|---|---|
| Mover a câmara | arrastar com o botão esquerdo, ou WASD / setas (Shift mais depressa) |
| Rodar e inclinar | arrastar com o botão direito, ou Q/E (rodar) e R/F (inclinar) |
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
- Build Windows: `Godot --headless --path experiments/godot-tribola --export-release "Windows Desktop" builds/Tribola.exe`.
  Usa os modelos de exportação 4.7.2 na pasta normal do Godot (`%APPDATA%\Godot\export_templates\4.7.2.stable`).
  `builds/` não entra no Git.
- Recursos copiados de outras branches: `tools/import-assets.sh`. Som ambiente: `node tools/gen-ambience.mjs`.
  Origem e licenças: `ASSETS.md`.

## Estado T0 (ambiente)
Medido numa NVIDIA GTX 1060 6GB a 1600 × 900, sem vsync, numa órbita de 8 s sobre a garganta:

| Preset | p50 | p95 |
|---|---|---|
| baixa | 8,3 ms | 8,7 ms |
| média | 11,9 ms | 13,4 ms |
| alta | 15,3 ms | 16,7 ms |

As capturas estão em `production/qa/evidence/godot-tribola/t0/`.
