# Sentinel · Tribola no PC

Playtest experimental de `integration/tribola-vertical-slice`. O ponto de entrada é **Play**. A emboscada abre com a semente 3, CP5.1 e Lusitanian Heavy ativo. A partida termina com o resultado e a contagem dos fardos que conseguiram sair do campo. As cenas de espólios, o regresso ao castro e a progressão aguardam os originais do Antigravity.

## Primeiro arranque em Windows

1. Extrai a pasta inteira para uma localização nova, fora de qualquer cópia de trabalho. Se usares a branch, abre `experiments/godot-tribola`.
2. Usa [Godot 4.7.x Standard para Windows x64](https://godotengine.org/download/archive/) e [Python 3.10 ou superior](https://www.python.org/downloads/windows/). Podes extrair o Godot para `C:\Godot` ou definir `GODOT4` com o caminho completo do executável de consola. Foi usada a versão 4.7.2.
3. Faz duplo clique em **Jogar-Tribola.cmd**. Se não existir uma biblioteca local, o launcher utiliza [Git para Windows](https://gitforwindows.org/) com Git LFS e a tua conta autorizada no GitHub para obter as dependências privadas. A primeira importação pode demorar alguns minutos.
4. Seleciona **Play** e arrasta os três grupos para as posições de partida. **Enter** põe a coluna em marcha. **Espaço** dá o sinal. **1–3** selecionam os grupos, o botão direito dá ordens e **V** alterna entre a câmara tática e Viriato. Usa o botão direito na carroça quando estiver livre. **R** retira o grupo selecionado. Só contam os fardos que saírem com ele. **Esc** abre a pausa.

Para usar uma biblioteca que já tens, coloca a pasta `sentinel-assets` ao lado da pasta extraída ou indica o caminho em PowerShell. A pasta deve conter `tribola_local` e as pastas de execução dos modelos V1.5, V1.3 e dos bovinos. Também são pesquisados `C:\SENTINEL\sentinel-assets` e `D:\SENTINEL\sentinel-assets`.

```powershell
$env:SENTINEL_ASSETS = 'D:\SENTINEL\sentinel-assets'
.\Jogar-Tribola.cmd --verify
.\Jogar-Tribola.cmd
```

O launcher cria uma cópia em `%LOCALAPPDATA%\Sentinel\Tribola` e verifica 35 ficheiros por SHA-256. A biblioteca original é apenas lida. Não faças upload desta cópia. Se a biblioteca local tiver ponteiros LFS ou ficheiros em falta, usa uma cópia completa. A verificação interrompe o arranque em caso de erro.

**Diagnostico.cmd** abre a mesma partida com as figuras e os bovinos de referência. É uma escolha explícita, disponível sem acesso à biblioteca. Não serve para aprovar os modelos. A seleção de modelos por F6 fica bloqueada nos dois modos do launcher.

## Testar na GTX 1060 de 6 GB

Começa em Médio a 1600 × 900. **F2** alterna a qualidade e **F3** mostra o desempenho. Para medir no teu PC, fecha o jogo e executa na pasta do launcher.

```powershell
.\Jogar-Tribola.cmd --measure
```

A medição desativa a sincronização vertical durante o teste. Em cada vista, descarta os primeiros 30 fotogramas e mede 180. O ficheiro `*-performance.json` guarda a placa, resolução, qualidade, FPS, tempos p50 e p95 e chamadas de desenho do último fotograma. O teste cobre a marcha inicial. A fluidez no combate com todos os modelos requer observação em jogo. Com renderização por software só se verifica a apresentação de imagens.

O comando `--verify` gera `*-check.json` na mesma pasta local. Com `--public --verify` ou `--public --measure` os resultados ficam separados. A consola indica os caminhos.

| Semente 3 | Presenças pedidas |
|---|---:|
| Roman Heavy V2 | 19 |
| Roman Light V1.1 | 8 |
| Lusitanian Light M4.2E.3 | 9, em dois perfis |
| Lusitanian Heavy V1.5 | 3 |
| Viriato, oficial e fundibulários originais | 7 |
| Carroça e bovinos | 1 + 2 |

Para o ensaio com os modelos aprovados, confirma `diagnostic: false`, `ok: true`, `issues: []` e a igualdade entre `requested` e `approved`. As sete figuras originais aparecem separadas em `original_roles`. A identificação visual do Lusitanian Heavy continua com o Claude. A aprovação visual do conjunto cabe ao jogador.

[Checkpoints, PRs e interfaces de integração](INTEGRATION.md)
