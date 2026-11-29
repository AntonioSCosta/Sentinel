# Guerrilha V1 — direção aprovada e G1 «A Coluna do Vau»

## Direção (aprovada)

O tático deixa de ser só «quebrar a coluna». Passa a ser uma operação de guerrilha: um objetivo concreto, várias formas de o cumprir, graus de sucesso e a retirada como decisão. A ordem dos incrementos:

| Incremento | Conteúdo |
| --- | --- |
| **G1** | Comboio: carros, tomar, levar, queimar, retirar o bando, graus de sucesso (este documento) |
| G2 | Coesão como fator principal de desorganização (sem tirar peso às baixas) e comportamento romano a sério; substitui a regra provisória dos carros |
| G3 | Terreno, reconhecimento, ocultação e informação |
| G4 | Preparações e interações com o ambiente: catálogo extensível (objetos a rolar, fogo, obstáculos, iscas) |
| G5 | Diferenciação funcional dos grupos: vantagens naturais, não classes rígidas |
| G6 | Variabilidade e playtests |
| C1 | Fatia de campanha com cartas de acontecimento; os comboios da campanha passam a usar esta operação. Depois do G2, ou antes se o G1 já for divertido |

Princípios:
- tempo real com pausa;
- gatilhos de plano opcionais, mantendo o comando direto;
- simulação determinista;
- sem motor novo;
- a patrulha M1.2 fica intacta;
- as estatísticas dos robôs são indicadores, não metas.

## Como jogar

- Comboio: `tactical-proto.html?op=comboio`. Com uma semente fixa: `tactical-proto.html?op=comboio&seed=5`.
- Sem `op`, abre a patrulha M1.2 de sempre. A campanha usa sempre a patrulha.
- Servir a raiz do repositório (`python -m http.server 8000`) e abrir `http://localhost:8000/tactical-proto.html?op=comboio`.

Controlos novos (os da patrulha mantêm-se):

| Ação | Como |
| --- | --- |
| Tomar um carro | Grupo selecionado, clique ou botão direito no carro |
| Queimar | **X** ou «Queimar carro»: o grupo selecionado queima o carro mais perto |
| Retirar o bando | **Shift + R** ou «Retirar o bando»: todos saem pela saída mais perto, com os carros que rebocam; os escondidos saem sem se mostrar |
| Mesma batalha | «Mesma batalha, novo plano» no resultado: volta à preparação com a mesma semente |
| Outra batalha | «Jogar de novo» ou «Mudar o plano»: semente seguinte |

## Regras do G1

Os valores estão em `CARGO` (`src/tactical/data.js`); a lógica está em `src/tactical/cargo.js`.

**Marcha.** Um carro anda pela estrada a `cartSpeed` enquanto houver escolta romana capaz a menos de `guard` (14 m) e nenhum lusitano encostado. Sem escolta, o condutor para. No fim da estrada o carro **escapa**.

**Tomar.**
- O grupo vai ao carro.
- Encostado, sem combater e **sem escolta a menos de 14 m**, toma-o em `takeTime` (3 s).
- Quem o toma reboca-o, limitado a `towSpeed`.
- Se esse grupo sai do campo em ordem (`retirar`), o carro é **levado** e conta como espólio.

**Perder um carro tomado.**
- Se quem reboca quebra ou cai, o carro fica largado; outro grupo com ordem de o tomar pega nele.
- Romanos encostados, sem lusitanos, retomam-no em 3 s.

**Queimar.** Encostado e sem combater durante `burnTime` (5 s), mesmo com escolta perto. Nega a carga a Roma, mas não dá nada. O progresso fica, e pode retomar-se.

**Fim.** Um carro que fica no campo é do bando se não restam romanos capazes, e de Roma se o bando saiu.

**Graus de sucesso:**

| Grau | Condição |
| --- | --- |
| Triunfo | Ficaste com pelo menos metade dos carros e nenhum escapou |
| Saque | Ficaste com algum carro |
| Negado | Nada teu, mas queimaste algum |
| Fracasso | Nem tomado nem queimado |

O desfecho da batalha (vitória, retirada…) continua no resultado, numa linha.

**Carga.** Os carros de comida (12 comida, 1 armas) e de armas (2 comida, 6 armas) são a escolha de qual tomar primeiro. Na campanha (C1), a comida alimenta o bando e as armas armam-no.

**Romanos (provisório até ao G2).** Os legionários não desordenados atacam quem disputa ou reboca um carro a menos de 40 m. Os cautelosos não entram no mato atrás deles.

**Variação por semente.** Há três colunas: 2 carros com vélites a meio; 3 carros com retaguarda longa; 2 carros com vanguarda forte. As sementes 5, 1 e 2 dão uma de cada.

## Compatibilidade

- Sem carros, `step()` faz exatamente o mesmo de antes.
  - Impressões digitais (hash) de `ambush()` e das sessões da patrulha, sementes 1, 2, 3, 7 e 42, gravadas antes do G1 e verificadas em `tests/tactical-cargo.test.mjs`.
  - Os robôs da patrulha dão o mesmo resultado.
- O contrato campanha↔tático M3.1 não muda.

## Indicadores dos robôs

`node tools/tactical-bots.mjs`, sementes 1–20:

| Estratégia | Graus | Baixas (média) | Espólio médio |
| --- | --- | --- | --- |
| Não fazer nada | fracasso 20 | 0 | — |
| Tenaz, tomar dois carros e fugir aos 20 s | fracasso 20 | 1,7 | — |
| Tenaz, queimar e sumir | negado 20 | 3,1 | — |
| Tenaz, destruir a escolta | triunfo 20 | 3,7 | 17 comida, 7,3 armas |
| Tenaz, tomar um e retirar logo | fracasso 19, saque 1 | 2,5 | 0,6 comida |
| De um só lado, destruir a escolta | triunfo 11, fracasso 9 | 8,5 | 8,9 comida, 4 armas |
| De um só lado, tomar e fugir | saque 12, fracasso 8 | 2,6 | 5,2 comida, 1,6 armas |

Leitura:
- Estratégias diferentes dão graus diferentes.
- Tomar um carro com a escolta encostada não resulta: é preciso afastá-la ou prendê-la longe dos carros.
- A tenaz que destrói a escolta ganha sempre, como na patrulha. É a principal fraqueza que o G2 (coesão e comportamento romano) tem de tratar.

## Limitações conhecidas (para os incrementos seguintes)

- **A escolta romana é a reação provisória da patrulha** mais uma regra mínima. Não abandona os carros, não forma à volta deles, não foge com eles nem pede reforços. → G2
- **Uma só emboscada dominante** (tenaz e destruir a escolta). → G2 (coesão, respostas romanas) e G6 (variabilidade)
- **O campo é sempre «A curva do ribeiro»**, sem vau a sério, e o terreno não pesa nos carros (lama, encostas). Não há informação prévia sobre a coluna. → G3
- **Não há preparações** (troncos, fogo preparado, iscas, bloquear a estrada para parar os carros). → G4
- **Os grupos são iguais** a tomar e a queimar. → G5
- **O espólio não tem consequência**: a campanha continua a mandar os comboios para o motor antigo. → C1
- Os carros são primitivas provisórias (caixas e cilindros), sem animais de tiro.

## Ficheiros

**Simulação:**
- `src/tactical/data.js` (`CARGO`)
- `src/tactical/cargo.js`
- `src/tactical/sim.js` (ordens `tomar`, `queimar`, `retirar-bando`; `summary().cargo`)

**Protótipo:** `src/tactical/proto/`
- `field.js` (`CONVOY_VARIANTS`)
- `setup.js` (`convoyColumn`, `opOf`, `seedOf`)
- `session.js` (op, momentos-chave, relatório)
- `roman-stub.js` (proteger os carros)
- `view.js`, `main.js` e `tactical-proto.html`

**Textos:** `src/i18n/catalogs/{en,pt-PT}/tactical.js`.

**Testes e ferramentas:**
- `tests/tactical-cargo.test.mjs`
- `tests/tactical-proto-page.test.mjs`
- `tools/tactical-bots.mjs`
- `tools/e2e-tactical-convoy.mjs`, com capturas em `production/qa/evidence/guerrilla-g1/`
