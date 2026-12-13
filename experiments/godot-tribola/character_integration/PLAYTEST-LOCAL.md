# Playtest local no Windows (Godot 4.7)

Branch: `feature/tribola-full-battlefield`. Sem merge para `main`. Este guia corre o projeto no teu PC através do Godot,
com os recursos privados que tens acesso. Não há build `.exe` pronto (razões na secção 9; podes gerar um no teu PC).

## 1. Que modelos militares estão realmente no jogo

| Modelo | Código de integração | Ficheiros | No teu PC, depois deste guia |
|---|---|---|---|
| Lusitanian Heavy V1.5 | UnitFactory, `--lh` e cenários `lh_*` | `sentinel-assets` (privado) | **real**, após o passo 3 |
| Roman Heavy V2 (`roman_heavy_infantry`) | UnitFactory (CP4) | **só em D:/SENTINEL** | corpo Tribola provisório até ao passo 4 |
| Roman Light V1.1 (`roman_javelin_infantry`) | UnitFactory (CP4) | **só em D:/SENTINEL** | corpo Tribola provisório até ao passo 4 |
| Lusitanian Light M4.2E.3 (`lusitanian_swordsman`, `lusitanian_spearman`) | UnitFactory (CP4) | **só em D:/SENTINEL** | corpo Tribola provisório até ao passo 4 |

O jogo diz quais estão provisórios: um aviso na consola (`UnitFactory: <perfil> -> Tribola body`) e uma mensagem no
ecrã ao começar cada partida (`Provisional Tribola bodies ...`). Viriato, o centurião e os fundibulários continuam com o
corpo Tribola porque ainda não têm modelo aprovado; isso não é um aviso.

Nesta sessão só pude ver o LH, a carroça e o boi. Os três soldados do D: nunca foram carregados aqui: a integração
deles é a do CP4, por verificar com os ficheiros.

## 2. Instalar

- Godot **4.7 stable**, versão standard (não .NET), Windows 64 bits: <https://godotengine.org/download/archive/>.
  Usei `4.7.stable.official.5b4e0cb0f`.
- Git e Git LFS (`git lfs install` uma vez).
- Python 3.

## 3. Código e recursos privados (LH e boi)

PowerShell:

```powershell
cd C:\SENTINEL
git clone https://github.com/AntonioSCosta/Sentinel.git      # ou, se já existe: git -C Sentinel fetch origin
cd Sentinel
git switch feature/tribola-full-battlefield
cd experiments\godot-tribola
python character_integration\tools\lusitanian_heavy\restore_assets.py
```

O último comando clona `AntonioSCosta/sentinel-assets` para `character_integration\local\sentinel-assets` e verifica
o SHA-256 de cada ficheiro. Deve acabar em `292/292 files verified` (LH de V1 a V1.5 e o boi V1).

## 4. Os três soldados do D: (para ver os quatro modelos)

Ainda em `experiments\godot-tribola\character_integration`:

```powershell
# ensaio: não escreve nada; mostra o que encontra em D:, o que falta e conflitos
python tools\migrate_d_drive.py migrate --plan data\d-drive-migration-plan.json --source D:\SENTINEL --assets local\sentinel-assets
# cópia verificada por SHA-256 para local\sentinel-assets\tribola_local\
python tools\migrate_d_drive.py migrate --plan data\d-drive-migration-plan.json --source D:\SENTINEL --assets local\sentinel-assets --apply
# instalar onde o jogo os procura (character_integration\local\)
robocopy local\sentinel-assets\tribola_local local /E /XF MIGRATION-MANIFEST.json
```

`robocopy` devolve 1 quando copiou ficheiros: é sucesso. São 32 ficheiros; a lista com SHA-256 está em
`FULL-BATTLEFIELD-INTEGRATION.md`, secção 2. Se o ensaio disser `missing`, o ficheiro não está em D: com esse hash:
não o reconstruas, diz-me qual é.

Opcional, para a cloud poder validar depois: publicar no repositório privado.

```powershell
cd local\sentinel-assets
git add .gitattributes tribola_local
git commit -m "Add approved Tribola character assets from the PC (private)"
git push origin main
```

## 5. Abrir o projeto

1. Abrir o Godot 4.7, **Import**, escolher `experiments\godot-tribola\project.godot`.
2. A primeira importação demora alguns minutos. O editor comprime as texturas para a GPU nessa altura.
3. Fechar o editor depois de importar (para medir desempenho, corre fora do editor; secção 7).

## 6. O que testar e como

Em PowerShell, na pasta `experiments\godot-tribola` (ajusta o caminho do Godot):

```powershell
$G = "C:\Godot\Godot_v4.7-stable_win64.exe"
```

| Quero testar | Comando | Notas |
|---|---|---|
| Emboscada com o LH, carroça, bois, comboio | `& $G --path . -- --lh` | menu **Play**; colocar os bandos, **Enter** começa |
| Emboscada sem o LH (corpos de referência) | `& $G --path .` | os guerreiros pesados ficam com o corpo Tribola |
| Combate 3v3 com o LH | `& $G --path . -- --scenario=lh_skirmish_3v3` | **F5** recomeça |
| 3v3 em encosta | `& $G --path . -- --scenario=lh_skirmish_3v3_slope` | |
| Duelo LH | `& $G --path . -- --scenario=lh_duel_1v1` | |
| Grupo de 30 / 60 | `& $G --path . -- --scenario=lh_group_30` (ou `lh_group_60`) | |
| Escaramuça CP5.1 do menu | `& $G --path .`, menu **Skirmish 3v3 · CP5.1** | corpos do CP5.1: aprovados se instalados no passo 4, senão provisórios (avisado) |

O que observar:

- **Carroça e bois**: a canga assenta nas cervizes e sobe e desce com elas; as rodas rodam ao ritmo da marcha; os cascos
  não deslizam; quando a coluna pára, os bois passam ao repouso (respiram, cheiram o chão, sacodem a cabeça e a
  cauda); mortos, caem para fora.
- **Comboio**: a escolta pára e guarda a carroça quando vê inimigos a menos de 50 m.
- **LH**: guarda, estocadas, bloqueio com a caetra, reação ao golpe, morte (lança e caetra caem no chão).

### Câmara tática

| Ação | Tecla |
|---|---|
| mover a câmara | arrastar com o botão esquerdo |
| rodar | arrastar com o botão direito, ou Q / E |
| inclinar | Z / C |
| zoom | roda do rato |
| selecionar bando | 1–3 ou clique |
| ordem (mover, atacar, soltar pedra, levar carga) | clique direito |
| preparar ordem para o sinal / executá-la já | Ctrl + clique direito / G |
| sinal da emboscada | Espaço |
| andar / correr; recuar | X; R |
| velocidade; pausa | T; P |
| ajuda no ecrã | H |

### Terceira pessoa

**V** entra e sai. Controla o herói da emboscada, que usa o corpo Tribola existente (não é o Viriato novo, que não foi
começado). WASD anda, Shift corre, rato olha, botão esquerdo ataca (manter carrega), botão direito levanta o escudo,
Q dardo, F empurrão com o escudo (só no modo de combate CP5), 1–3 ordens aos bandos, Espaço o sinal.

### Outras teclas

F2 qualidade gráfica, F3 painel de desempenho, F6 corpos aprovados ligados ou desligados (recomeça a partida),
F12 captura de ecrã (pasta de dados do utilizador do Godot), N nova seed. Esc abre o menu de pausa; nos cenários
`--scenario=...` não há menu e **Esc fecha o jogo**.

## 7. Desempenho real

Corre **fora do editor** (os comandos acima), em ecrã inteiro ou na resolução que queres medir.

- **F3** mostra fps, tempo de frame p50 e p95, draw calls, objetos e a qualidade ativa. Anota-o na marcha do comboio, no
  início do corpo a corpo e com a câmara perto da carroça.
- Banco de ensaio LH contra o corpo Tribola (10, 30, 60 figuras):

```powershell
& $G --path . --resolution 1920x1080 -s res://character_integration/perf_lh.gd -- --counts=10,30,60 --report=$PWD\perf-pc.json
```

Os números que tenho são de renderização por software na cloud: só comparam LH com o corpo Tribola, não dizem nada
sobre o teu PC. O boi custa 2 × 16 000 triângulos perto da câmara e 2 × 4 000 a partir de 45 m; há uma carroça por
partida.

## 8. Limitações conhecidas (para o playtest)

- **Câmara a atravessar árvores (não resolvido).** Na captura da escaramuça 3v3, a câmara de seguimento atravessa
  troncos a partir dos 8 s. Cortei esse vídeo aos 8 s para a página de revisão, mas o problema continua: a câmara de
  captura não evita colisões com a vegetação. Não verifiquei se a câmara tática e a de terceira pessoa do jogo fazem o
  mesmo perto de árvores; vale a pena testar.
- Os três soldados do D: são provisórios (corpo Tribola) até ao passo 4, e mesmo depois não foram verificados nesta
  sessão.
- O boi é um modelo Meshy afinado, não esculpido à mão: crista e cachaço de touro, riscas finas da textura no ombro.
- Sem IK dos cascos no terreno: em rampas côncavas ou convexas os cascos podem flutuar ou enterrar-se alguns
  centímetros.
- A passada dos bois foi criada a 1,3 m/s e toca a 1,15× na marcha de 1,5 m/s.
- O anel da canga e o timão nunca ficaram bem visíveis numa captura; o plano `yoke` foi acrescentado para isso.

## 9. Porque não há `.exe`

- O Godot aqui não tem os modelos de exportação instalados.
- Um `.exe` empacotaria os modelos Meshy privados num ficheiro para passar de mão em mão, e não incluiria os três
  soldados do D:.
- No teu PC, depois do passo 4, um build com os quatro modelos faz-se no editor: **Editor > Manage Export Templates >
  Download and Install**, depois **Project > Export > Windows Desktop** (o preset já existe, sai em `builds\SENTINEL.exe`).
  Para o LH no build, criar um atalho com `SENTINEL.exe -- --lh`. Não o publiques: contém recursos privados.
