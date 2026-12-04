# SENTINEL Unity Evaluation Lab V1

Experiência Windows x64 preparada em `experiment/unity-evaluation` a partir de `main` (`e487e9b`). Trabalho em `experiments/unity-evaluation/`, com assets aprovados importados a partir da entrega local M4.1F.

## Preparação

- Unity 6.3 LTS `6000.3.29f1`, com licença ativa. O Player usa Mono x64 e D3D11.
- Universal Render Pipeline 17.3.0, Animation Rigging 1.4.0 e glTFast 6.13.1.
- Python 3.11+ e o executável de consola Godot 4.7.2 para ler a biblioteca M2.2. Esta extração usa um projeto Godot temporário no laboratório.
- FFmpeg é opcional para codificar em MP4 as capturas do Player.

Executar a partir deste diretório, passando os caminhos reais dos ficheiros locais.

```powershell
python Tools/stage_assets.py --m41f-game "<sentinel-m41f-refinement>/game" --godot "<Godot-console.exe>"
pwsh -File Tools/Invoke-Lab.ps1 -Action Build
pwsh -File Tools/Invoke-Lab.ps1 -Action Capture -Ffmpeg "<ffmpeg.exe>"
pwsh -File Tools/Invoke-Lab.ps1 -Action Benchmark
pwsh -File Tools/Invoke-Lab.ps1 -Action Benchmark -Profile culling
```

A arena plana para comparar com Godot é selecionada por `-Action Benchmark -Paired`. Exportar o cenário Godot separado com `python Tools/export_godot_pair.py --godot <console> --template <windows_release_x86_64.exe> --output <comparador.exe>`. Arrancar esse executável com `--rendering-driver vulkan --resolution 1600x900 -- <pasta-de-resultados>`. Após as duas rondas, `python Tools/compare.py --godot <pasta> --unity <pasta>` verifica as amostras e gera a comparação de FPS e percentis.

O build usa Unity CLI por omissão. O argumento `-Editor` aceita um caminho explícito para `Unity.exe`. Para medir contadores que surgem só em Development Player, criar um build com `-Development` e executar uma ronda separada com `-Player`. Para entregar, distribuir todo o diretório do build Release. Confirmar que o executável corre na GTX 1060 antes de recolher resultados e que nenhum outro benchmark gráfico está aberto.

## Controlos

| Controlo | Ação |
| --- | --- |
| WASD, Shift | Mover, correr |
| Rato | Orbitar a câmara |
| Botão esquerdo | Um ataque |
| Botão direito mantido | Bloqueio |
| G, E | Postura descontraída/defensiva, equipar/desequipar |
| C | Terceira pessoa/vista tática |
| V | Inspeção de frente, perfil, costas e regresso à câmara normal |
| F1 | Alternar demonstração/benchmark |
| 1–6, Tab | Quantidade de soldados e estado no benchmark interativo |
| Esc | Libertar ou voltar a capturar o rato |

O texto aparece em inglês ou em português. O argumento `--pt` força português.

## Protocolo

O Player standalone mede as quatro ações para 1, 10, 25, 50, 100 e 200 soldados, a 1600×900 e sem VSync. A mesma disposição, terreno, câmara e áudio desligado são usados dentro de cada perfil. Cada cenário tem cinco segundos de aquecimento antes de quinze segundos de amostragem. Guardar as linhas por frame, o CSV agregado, o log e a configuração. Um campo vazio representa uma métrica indisponível. A memória gráfica reportada pelo Unity é a estimativa do alocador e a capacidade detetada da placa constará nos metadados. O marcador de animação mede apenas a atividade com o nome registado pelo Profiler.

[Relatório técnico e protocolo de comparação](RELATORIO.md)
