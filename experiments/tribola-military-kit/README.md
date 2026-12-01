# Tribola — demo isolada do kit militar

Cena Godot mínima para validar a montagem do kit: um guerreiro lusitano e um
romano, cada um com escudo na mão esquerda, uma arma na mão direita e elmo
apenas no romano. Não usa o motor JS do Tribola nem o projeto do Claude.

## Requisitos

- Godot **4.7.x** (o render foi feito com 4.7.2 stable, GL Compatibility).
- Nenhum addon, nenhum download adicional.
- Para correr sem GPU: Xvfb + llvmpipe (foi o que usei).

## Correr

```bash
godot --path experiments/tribola-military-kit
```

Num binário portátil:

```bash
/path/to/Godot_v4.7.2-stable_linux.x86_64 \
  --path experiments/tribola-military-kit --rendering-driver opengl3
```

Controles:

| Tecla | Ação |
|---|---|
| `1` | alterna espada ↔ lança/pilum |
| `2` | alterna Idle → Walk → Sword_Attack |
| `3` | alterna câmara próxima ↔ tática |

Os mesmos comandos estão nos três botões da barra inferior. O atalho de arma
mostra sempre **uma** arma na mão direita: falcata ou lança no lusitano;
gladius ou pilum no romano. Nunca duas.

## Captura e self-test

Com Xvfb:

```bash
Xvfb :99 -screen 0 1280x800x24 &
DISPLAY=:99 /path/to/Godot_v4.7.2-stable_linux.x86_64 \
  --path experiments/tribola-military-kit \
  --rendering-driver opengl3 -- --capture
```

Isto escreve as cinco imagens em `renders/` e termina com `CAPTURE DONE`.

Self-test estrutural (não precisa de display):

```bash
godot --headless --path experiments/tribola-military-kit -- --selftest
echo "exit=$?"
```

O exit code é 0 apenas com `SELFTEST PASS failures=0 checks=116`. O resultado também é
escrito em `renders/selftest.txt`; o log completo das 116 verificações está em
`renders/selftest_full.txt`.

Self-test estrutural **não** substitui inspeção visual. Ver a secção
[Limitações](#limitações).

## Capturas

### Câmara próxima — idle

![Idle próximo: caetra e scutum à frente do torso](renders/demo_close_idle.png)

### Câmara próxima — walk com lança/pilum

![Walk com lança e pilum, escudos na mão esquerda](renders/demo_close_walk_polearm.png)

### Câmara próxima — Sword_Attack

![Sword_Attack: uma espada por mão, escudo mantido à frente](renders/demo_close_attack.png)

### Câmara tática — idle

![Idle tático: silhuetas a distância](renders/demo_tactical_idle.png)

### Câmara tática — lança/pilum

![Lança e pilum em silhueta tática](renders/demo_tactical_polearm.png)

### Lineup do kit

![As sete peças com rótulos](renders/kit_lineup.png)

## O que a demo monta

- Corpo Quaternius `SuperHero_Male`, com textura de corpo repintada para
  túnica (olive no lusitano, vermelho no romano).
- Cabelo comprido e barba no lusitano; o romano usa o montefortino.
- Túnica, saia rígida e cinto são **vestuário de demo**, não fazem parte do
  kit. A saia é uma malha própria, com normais exteriores corrigidas.
- Armas em `hand_r` com transform identidade.
- Escudos em `hand_l` com offset de modelo calibrado na pose
  `Idle_Shield`: caetra `(-0,08, -0,16, 0,08)`, scutum
  `(-0,30, -0,16, 0,13)`.
- Elmo no osso `Head`, deslocado `(0, 0,02, 0)`; só no romano.
- Um segundo `AnimationPlayer` filtrado no braço esquerdo mantém
  `Idle_Shield` enquanto o corpo corre `Walk` ou `Sword_Attack`.

O demo usa sempre **LOD0**. Os LOD1 estão no kit para integração, mas não há
troca em runtime nesta cena.

## Validação

### Estrutural

Comando: `-- --selftest`, exit 0.

Resultado atual:

```text
SELFTEST PASS failures=0 checks=116
```

O que foi medido, por guerreiro e por clip (`Idle_Shield`, `Walk`,
`Sword_Attack`) em quatro instantes (0, 0,25, 0,50 e 0,75 s):

- as sete peças existem e a contagem de triângulos bate com o manifesto;
- a silhueta LOD1 tem diferença de AABB **0,000%** (tolerância <2%) para caetra, scutum e
  montefortino (o AABB é igual);
- os três clips existem no `AnimationPlayer`;
- a origem do punho da arma está a **0,0000 m** da mão direita;
- a origem do elmo está a **0,0200 m** do osso `Head` (o offset declarado);
- a face do escudo tem dot entre **0,756 e 1,000** com a frente do corpo;
- no ataque, o dot é medido em valor absoluto porque o torso roda;
- há exactamente uma arma visível na mão direita em cada modo;
- o elmo só está visível no romano.

### Visual

Inspeccionei as cinco capturas acima. Observações:

- os dois escudos ficam à frente do torso e deixam a face e o elmo legíveis
  na câmara próxima;
- o elmo assenta na cabeça e acompanha o idle, o walk e o ataque;
- a caetra cobre o peito do lusitano sem lhe tapar a cara; o scutum cobre o
  romano até ao queixo e deixa o elmo visível;
- as armas estão na mão direita e nenhuma aparece duplicada; no ataque, as
  duas espadas estão acima da cabeça e os escudos continuam à frente;
- não vi interseções graves entre escudo, tronco, braço e elmo nas poses
  capturadas; podem existir pequenos toques de tecido nas pernas, porque a
  saia é rígida;
- a silhueta tática distingue o lusitano (caetra redonda, lança comprida) do
  romano (scutum oval, pilum curto, montefortino).

Isto é inspeção de **imagens renderizadas**, não uma sessão interactiva nem
uma aprovação histórica.

## Limitações

- O render foi feito com Godot 4.7.2, Xvfb e llvmpipe, a 1280×800. É um
  render de validação, não uma captura de produção.
- Não houve playtest interactivo; a validação visual é sobre as cinco
  capturas.
- A saia é rígida e pode tocar nas pernas em poses extremas.
- A túnica, a saia e o cinto são demo; o kit entrega apenas as sete peças.
- O cabelo e a barba são Quaternius; a faixa clara na testa do lusitano vem
  da textura do corpo.
- O montefortino é simplificado (sem placas de bochecha) para não ler como
  auscultadores.
- A falcata é estilizada; a curva foi acentuada, mas não é uma reconstrução
  métrica de uma peça arqueológica.
- O demo não faz troca de LOD; os LOD1 são ficheiros separados.
- O ataque é `Sword_Attack`; não há clip de ataque com lança/pilum.
- O projeto Tribola T1 do Claude não foi alterado.

## Ficheiros

```text
experiments/tribola-military-kit/
├── main.tscn
├── project.godot
├── kit_manifest.json          # cópia local do manifesto do kit
├── models/                    # cópia local dos 10 GLB
├── textures/                  # cópia local das texturas
├── assets/                    # corpo, cabelos, animações e texturas de demo
├── scripts/
│   ├── soldier.gd             # montagem, sockets, vestuário, animação em camadas
│   └── demo.gd                # cena, UI, câmara, captura e self-test
└── renders/                   # capturas e selftest.txt
```

## Créditos

Corpo, cabelo e animações: **Quaternius** — Universal Base Characters e
Universal Animation Library 1–2, CC0 1.0. Kit, texturas procedurais e
vestuário de demo: trabalho original deste repositório. Ver
[`assets/CREDITS.md`](../../assets/CREDITS.md).
