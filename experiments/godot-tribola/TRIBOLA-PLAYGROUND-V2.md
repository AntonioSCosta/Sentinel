# TRIBOLA PLAYGROUND V2

Ramo de integração `integration/tribola-playground-v2`, criado a partir de `experiment/godot-tribola` @ `aa81338`
(T2.2 + Game Shell #64 + ENV E1.4.1 #69). Reúne as personagens aprovadas na emboscada de Tribola.

## Checkpoints

| Tag | Conteúdo |
| --- | --- |
| `checkpoint/pg2-0` | base `aa81338` |
| `checkpoint/pg2-1` | cadeia de personagens M4.1F → M4.2E.2-HOTFIX2 e `tools/` |
| `checkpoint/pg2-2` | M4.2E.3 (espadeiro e lanceiro lusitanos) e Roman Light V1.1 (vélite) |
| `checkpoint/pg2-3` | Combat Lab V1, aberto a partir do menu da Game Shell («Duel · Combat Lab») |
| `checkpoint/pg2-4` | ponte de apresentação: personagens aprovadas na emboscada, com a tecla F6 a alternar |

## Recursos privados

`character_integration/local/` está no `.gitignore`. Antes de correr seja o que for, instala-se a partir da biblioteca
verificada:

```powershell
python tools/restore_local.py --library D:/SENTINEL --source-prefix "<pasta local/ original registada na biblioteca>" --dest character_integration/local
```

A ferramenta copia por SHA-256 e mantém as maiúsculas e minúsculas originais, porque os caminhos `res://` distinguem-nas
num build exportado. Nunca sobrescreve um ficheiro com outro conteúdo, exceto os metadados `.import` do Godot. No fim,
confirma todos os ficheiros dos battle manifests.

## Gate

```powershell
python -I tools/run_regression.py --godot <Godot_v4.7.2-stable_win64_console.exe> --out <pasta>
```

Importa duas vezes, porque uma importação headless pode falhar na primeira passagem. Depois corre todas as suítes
headless presentes e escreve `summary.json`. A suíte `t22` corre a emboscada com as personagens aprovadas; a
`t22_legacy` corre a mesma semente com os corpos de Tribola.

**Suítes ultrapassadas.** `m42` e `m42b` correm e aparecem no relatório, mas não bloqueiam o gate. Falham de forma
idêntica no `985b4a8` sozinho. A entrega M4.2E.2-HOTFIX2 define o seu conjunto de regressão como M4.2C, D, E, E.1 e
E.2, e a M4.2C substituiu a reprodução da M4.2/M4.2B.

## Ponte de apresentação (CP4)

`Match._agent()` pede o corpo a `Match.make_body`, definido em `main.gd`, em vez de chamar diretamente
`Troops.make_man()`. As extrações do gerador aleatório não mudam. `character_integration/unit_factory.gd` devolve:

| Soldado de Tribola | Corpo |
| --- | --- |
| legionário `rom` | Roman Heavy V2 (M4.1F: modos descontraídos, postura refinada, corrida de espada desembainhada) |
| vélite `rom` | Roman Light V1.1 (a sua `Unit`, parma estilo B) |
| guerreiro `lus` com `lanceiro` ou `guerreiro` | lanceiro lusitano (M4.2E.3, repouso Alt. 3) |
| guerreiro `lus` com `espadeiro` | espadeiro lusitano (M4.2E.3) |
| Viriato, centurião, fundeiros | corpo de Tribola (ainda sem modelo aprovado) |

`character_integration/unit_presentation.gd` cumpre o contrato de corpo que `Agent` espera: `Anim`, `Skel/Body` e a
meta `kit`. O seu `Anim` tem clips vazios com os nomes e as durações de Tribola. `Agent` toca-os como sempre e continua
a decidir toda a jogabilidade (tempos, alcance, dano, munição). O corpo lê o clip e a velocidade e conduz a apresentação
aprovada. Não se alteram `agent.gd` nem os ficheiros congelados (`lusitanian_pose.gd`, `equipped_pose.gd`, o IK da
parma, os manifestos v1, as GLB aprovadas).

Na emboscada, **F6** alterna entre figuras aprovadas e figuras de Tribola e reinicia a emboscada. Com `--bodies=legacy`,
o jogo arranca com as figuras de Tribola.

### Limites conhecidos

- O legionário e os lusitanos não têm clip de morte aprovado. Uma queda rígida para trás faz as vezes dele. O vélite usa
  a sua morte aprovada.
- O legionário e os lusitanos não têm reação a golpes aprovada. Quando são atingidos, mantêm a pose.
- O legionário aprovado não leva pilum e o lanceiro aprovado mantém a lança. Por isso, nenhum deles larga a haste antes
  do choque. É só apresentação: o alcance e o dano nunca dependeram dela.
- Os tempos dos clips (início da guarda, contacto, fim da recuperação) ainda não estão num ficheiro de dados. O golpe
  visual começa quando começa o golpe do `Agent`. Alinhar o contacto com a preparação do `Agent` fica para o CP5.
- O duelo do Combat Lab continua a usar os corpos de Tribola.
- **Nível de detalhe da pose.** As camadas de pose aprovadas custam cerca de 1 ms de CPU por figura e por frame. Por
  isso, as figuras atualizam a pose de 1 em 1 frame até 18 m da câmara, de 2 em 2 até 40 m, de 4 em 4 até 80 m e de 8
  em 8 mais longe ou fora do ecrã, sempre com o tempo acumulado. A pose é a aprovada, só com menor cadência à distância.
- **Chão limitado.** A altura do chão que a pose aprovada recebe fica limitada a 0,3 m acima dos pés da figura. Nos
  flancos íngremes do desfiladeiro, o chão sob a ponta da lança ficava acima dela e o afastamento da haste
  (`lusitanian_pose.gd`, congelado) degenerava em vetores nulos e NaN, com picos de 200 ms. Com o limite, a ponta pode
  roçar a encosta.

### Desempenho

`character_integration/unit_bench.gd` mede só o custo dos corpos, em janela e sem vsync, com 20, 40 e 80 figuras:

GTX 1060 6GB, Vulkan, 1600×900, mistura da emboscada (2 legionários : 2 lusitanos : 1 vélite):

| Figuras | câmara a 78 m (vista tática), aprovados | antigos | câmara a 34 m, aprovados | antigos |
| --- | --- | --- | --- | --- |
| 20 | 86 FPS | 90 FPS | 76 FPS | 123 FPS |
| 40 | 68 FPS | 88 FPS | 42 FPS | 119 FPS |
| 80 | 40 FPS | 87 FPS | 24 FPS | 110 FPS |

Na emboscada completa (`--autoplay`, 46 agentes, dos quais 39 aprovados, com IA, vegetação e física), o frame mediano
foi de 18,3 ms com os corpos aprovados e de 15,3 ms com os antigos. O percentil 95 foi de 43 ms e de 28 ms,
respetivamente. O vélite custa o mesmo que o corpo antigo; o custo vem das camadas de pose do legionário e dos
lusitanos.
