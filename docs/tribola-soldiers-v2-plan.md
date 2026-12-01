# Tribola — evolução visual dos soldados (v2)

**Data:** 2026-12-01
**Branch:** `art/tribola-soldiers-v2`, criada a partir de `6adc7db` (topo do kit, ainda não integrado em `main`), sem merge.
**Estado:** Etapa 0 concluída. **Produção não iniciada** — este documento pede aprovação.
**Âmbito imediato:** um guerreiro lusitano e um legionário romano republicano. Vélite e centurião ficam desenhados, mas só são produzidos depois da comparação visual.

---

## 1. Diagnóstico visual

### 1.1 O que foi inspecionado

| Fonte | Estado | O que foi usado |
|---|---|---|
| `assets/tribola-military-kit/` @ `6adc7db` | branch `art/tribola-military-kit` | 7 GLB, 3 LOD1, manifesto, texturas, gerador |
| `experiments/tribola-military-kit/` | demo isolada | script de montagem, 5 capturas finais, self-test |
| `experiment/godot-tribola` @ `a1d053e` (T1.1) | só na branch; builds Windows não versionadas | `troops.gd`, `troops.json`/`troops.bin`, `ASSETS.md`, `README.md`, cópia do kit |
| `src/rig.js`, `src/tactical/proto/troops.js` | `main` @ `e487e9b` | rig de 65 ossos, camadas, exportação das tropas |
| `art/blender/src/guerreiros_build.py` | `main` | corpo, túnica, saia, cinto, manto, cabelo e pesos |
| `docs/3d-character-pipeline-audit.md` | `main` | inventário e limites do pipeline |

**Limitação declarada:** a build T1.1 não foi executada nesta VM (não há Godot, Xvfb nem GPU). O diagnóstico do T1.1 vem do código, da malha exportada (`troops.bin`) e das capturas do kit; não é uma observação de ecrã do jogo integrado. Não existe URL publicada de `experiment/godot-tribola` no repositório; o estado publicado é a branch no commit `a1d053e`, com builds `.exe` locais fora do Git.

### 1.2 O que já funciona e não se reconstrói

- **Esqueleto Quaternius de 65 ossos** e os 20 clips UAL 1–2, com separação em camadas (`lo`/`up`/`sh`) já usada no T1.1.
- **Corpo tático** com 2 875–3 249 triângulos e 2 355–3 477 vértices conforme o traje, numa única malha/material. É leve e anima bem.
- **Silhuetas do kit**: falcata, gládio, pilum, lança, caetra, scutum e montefortino já se distinguem à distância. As dimensões base estão certas (lança 2,30 m, pilum 1,68 m, caetra 0,565 m, scutum 0,706 × 1,176 m).
- **LOD1** dos escudos e do elmo (432–616 triângulos) com o mesmo AABB.
- **Desempenho T1**: 46 soldados animados, p50 13,0 ms e p95 17,2 ms numa GTX 1060 a 1600 × 900. Há margem, mas não muita.
- **Vestuário já existe** no corpo tático: túnica, saia, cinto, manto e cabelo foram cosidos no Blender. O problema não é falta de peças; é o aspeto com que chegam ao ecrã.

### 1.3 Defeitos, com medições

| # | Gravidade | Defeito | Evidência | Correção proposta |
|---|---|---|---|---|
| 1 | **Bloqueante** | Montefortino desproporcionado e oco | Cabeça tática: **0,179 × 0,227 m**, couro cabeludo **0,212 m** acima do osso `Head`. Elmo integrado: `1,1 ×` a geometria → **0,325 m de largura**, **0,276 m de altura**; coroa a **1,888 m** contra 1,812 m do crânio (**+7,6 cm**); aba a 0,325 m à altura das têmporas. A calote não tem fundo nem forro. | Rebuild medido à cabeça: interior 0,20 × 0,24 m, folga de 8 mm, aro na testa, pequena guarda de nuca, forro escuro a fechar o fundo. Sem escala 1,1 nem lift compensatório. |
| 2 | **Bloqueante** | Escudos não estão agarrados pela mão | Caetra: centro a **0,196 m** da mão; scutum: **0,364 m**. O offset foi calibrado para o escudo tapar o tronco, não para a pega. Na câmara próxima o punho desaparece e o escudo parece flutuar. | Recentrar a pega no punho (≤ 20 mm) e resolver a cobertura do tronco com a posição do braço/escudo, não com um desvio artificial. |
| 3 | Alta | Scutum ao contrário | A espinha e os rebites estão a **z = +0,019 m**, na face pintada; a pega e as correias a **z = −0,075 m**. Vê-se a estrutura de trás sobre a pintura. | Passar a espinha, rebites e pega para a face traseira; manter a face pintada limpa. |
| 4 | Alta | Materiais e draw calls | Até **9 materiais distintos** por romano (scutum 6, caetra 5, gladius 5, lança 6, falcata 4, elmo 2), cada um com textura 512². Bronze dourado, patina azulada e escudos saturados. | Atlas único de kit (ferro, bronze, madeira, couro, duas faces de escudo) → **2 materiais**. Dessaturar, subir rugosidade, sujar bordas. |
| 5 | Alta | Roupa lê como pintura no corpo | Corpo tático com **7 cores planas** (legionário) e **11** (lanceiro); túnica é recoloração da malha do corpo; saia é rígida; cinto é um toro afastado do tecido; pés sem caligae. | Camada de vestuário própria (manga, bainha, painéis, cinto, calçado) com silhueta e textura de tecido, mantendo o corpo e os pesos. |
| 6 | Média | Cabeça e cabelo | Cabelo/barba pintados por cor de vértice, sem olhos, sobrancelhas ou contorno de barba legíveis a 5 m. No demo há uma faixa clara na testa que vem da textura do corpo. | Kit de cabeça: faixa lusitana, barba/bigode de silhueta, linha de cabelo curta para o romano; olhos/sobrancelhas por geometria mínima ou cor. |
| 7 | Média | Demo, não T1.1 | A túnica do demo é a textura do corpo com músculos pintados; as mangas e os ombros incham com o casco; a saia é um cone rígido até meio da canela. | A demo v2 passa a usar o mesmo corpo tático do T1.1, para as capturas representarem o jogo. |
| 8 | Média | Interação com a animação | Braço do escudo parado em todas as poses; saia rígida toca nas coxas em `Walk` e `Sword_Attack`. | Painéis de saia com pesos parciais nas coxas, folgas medidas; sem sistema de animação novo. |
| 9 | Baixa (fase 2) | Vélite e centurião | Partilham o corpo do legionário; a diferença é um adereço (pele de lobo, crista). | Silhueta própria: parma redonda, dardos, sem couraça; crista transversal, cota, grevas e manto. |

### 1.4 Leitura de conjunto

A silhueta já funciona; o que falha é **credibilidade de material, escala e encaixe**. Três causas explicam a maior parte do 5/10:

1. o elmo foi calibrado a olho e resolvido com escala/lift, em vez de ser medido à cabeça;
2. os escudos foram posicionados para a câmara, não para a mão;
3. a roupa é cor plana sobre o corpo, e o kit é metálico e saturado.

Corrigir estas três coisas sobe a leitura sem tocar no rig, nos clips ou na simulação. O resto é trabalho de silhueta por arquétipo.

---

## 2. Referências históricas e direção artística

Campanha de Viriato, c. 147 a.C. A direção é **naturalista e contida**: lã, linho, couro, bronze e ferro; nada de vermelho uniforme, ouro brilhante ou armadura de fantasia.

| Arquétipo | Silhueta (o que se lê a 20 m) | Vestuário e equipamento | Paleta |
|---|---|---|---|
| **Guerreiro lusitano** | Escudo redondo pequeno, lança comprida, cabeça descoberta com cabelo comprido, corpo escuro e estreito | Túnica de lã curta, `sagum` escuro, calças/faixas a declarar como inferência, sandálias de couro; caetra de ~0,60 m com pega central; falcata (escolha estilística) e lança; torc/braceletes e cinto com relevo | Carvão, umber, oliva, linho cru; bronze velho |
| **Legionário republicano** | Scutum oval grande, elmo de bronze com botão, túnica clara, pilum | Montefortino (tipo Rieti/VII, sem plumas de série), pectorale de bronze sobre túnica de lã crua, scutum oval, gladius hispaniensis à direita, um ou dois pila, caligae, cinto simples, uma greva na perna esquerda | Cru, osso, castanho, vermelho de garança baço; bronze e ferro |
| **Vélite** (fase 2) | Parma redonda, sem couraça, dardos, cabeça leve | Túnica curta, parma de ~0,90 m, vários dardos leves, galea simples ou barrete de couro; pele de lobo **opcional** sobre o elmo | Cru, castanho claro, verde seco |
| **Centurião** (fase 2) | Crista transversal, cota, grevas, manto | Lorica hamata, grevas, scutum e gladius, manto de melhor lã, crista transversal; `vitis` como objecto de acampamento, não arma | Vermelho baço, cru, bronze escuro |

**Fontes principais**

- Políbio 6.23: scutum oval de ~2,5 × 4 pés, gladius hispaniensis, dois pila, elmo de bronze e grevas; pectorale para a maioria, cota só para os mais ricos — [Perseus](https://www.perseus.tufts.edu/hopper/text?doc=Plb.+6.23&fromdoc=Perseus%3Atext%3A1999.01.0234).
- Políbio 6.22 (vélites): parma de três pés, espada, dardos, elmo sem crista e pele de lobo “às vezes” — [Wikisource](https://en.wikisource.org/wiki/The_Histories_(Paton_translation)/Book_VI).
- Estrabão 3.3.6–7 (lusitanos): couraças de linho, alguns malha e elmos de três cristas, outros elmos de tendões; escudo de dois pés, concavo, com correias e sem anel; vestem-se de negro e dormem em `saga` — [Perseus](https://www.perseus.tufts.edu/hopper/text?doc=Perseus%3Atext%3A1999.01.0239%3Abook%3D3%3Achapter%3D3%3Asection%3D7).
- Apiano, *Ibéricas* 67: cabelo comprido sacudido em batalha — [Harland](https://www.philipharland.com/Blog/2022/12/iberians-appian-on-viriathus-and-resistance-by-lusitanians-early-second-century-ce).
- Estátua de guerreiro galaico (MNA): `sagum` com decote em V, cinto de quatro nervuras, caetra com umbo e labirinto, torc e braceletes — [Museus e Monumentos](https://raiz.museusemonumentos.pt/Exposicao?exbID=38). **Ressalva:** é Galécia, sobretudo séc. II a.C.–I d.C., não a zona lusitana de 147 a.C.
- Montefortino: cronologia e variante Rieti/VII — [Res Bellica](https://www.res-bellica.com/en/montefortino-type-helmets-a-chronology).
- Cota minoritária e pectorale: Bishop, *Roman Military Equipment* — [PDF](https://x-legio.com/file/9/Bishop%20-%20Roman%20Military%20Equipment.pdf).
- Falcata: arma ibérica do sudeste, não emblema de todos os povos ibéricos — [MAN](https://www.man.es/dam/jcr:a6b4eed5-745e-4595-bc43-7bf8dfbf865e/man-pieza-mes-2003-04-falcata.pdf).
- Crista transversal e `vitis`: atestados sobretudo a partir do séc. I d.C. — [RMRS](https://www.romanmilitaryresearchsociety.com/post/centurion). Usar como sabor period-plausível, não como certeza de 147 a.C.

**Erros a evitar:** `lorica segmentata`, scutum rectangular, túnica vermelha uniforme, cota em todos, escudos gigantes nos lusitanos, elmos com cornos, kilts/tartan, elmos Coolus/Imperial Gallic e couras de couro “romanas”.

**Cores:** lã crua e garança baça para Roma; carvão, umber e oliva para os lusitanos. O vermelho do scutum deve ser terroso, não escarlate; o bronze deve parecer bronze usado, não ouro.

---

## 3. Proposta de reutilização

| Recurso | Decisão | Justificação |
|---|---|---|
| Esqueleto, clips UAL, camadas | **Manter** | Compatibilidade total; nenhum sistema de animação novo |
| Corpo tático (2 875 tris, 1 material) | **Manter** | Leve, anima bem; o defeito é a roupa, não a malha |
| Falcata, gladius, pilum, lança | **Manter geometria**; re-UV para atlas | As silhuetas e dimensões já estão certas |
| Montefortino | **Refazer** a geometria | É o bloqueante de encaixe; 584 tris são suficientes para o novo |
| Scutum | **Corrigir** a face (espinha/pega) e a pega | Estrutura estava do lado errado |
| Caetra | **Corrigir** a pega e suavizar a pintura | Centro-grip físico em vez de offset de câmara |
| Texturas do kit | **Reutilizar como fonte** do atlas | Evita refazer PBR; reduz materiais |
| Túnica, saia, cinto, manto do corpo tático | **Substituir por camada própria** | A malha atual é cor plana e rígida |
| Cabelo/barba | **Manter a silhueta** e acrescentar peças de cabeça | Não vale a pena reconstruir o que já dá volume |
| Scripts da demo | **Reutilizar** e acrescentar vestuário/captura | Já validam sockets, câmara e self-test |
| Projeto do Claude (T1.1/T2) | **Não tocar** | Entrega independente; integração documentada para o Claude |

**Compatibilidade:** o manifesto passa a `version: 2`, mantendo `sockets`, nomes de ficheiros e eixos. O que muda é a calibração do elmo (medida, sem escala 1,1) e os offsets dos escudos (pega física). O T1.1 terá de atualizar essas duas constantes; não é necessária nenhuma alteração ao esqueleto, aos clips ou à simulação.

---

## 4. Orçamento de geometria, materiais e texturas

### 4.1 Geometria por soldado (LOD0)

| Bloco | Lusitano | Legionário | Nota |
|---|---:|---:|---|
| Corpo tático existente | 3 207* | 2 875 | já inclui cabelo e roupa antiga; *o lanceiro ainda tem 11 cores e pode conservar peças antigas |
| Kit v2 | 3 020 | 2 854 | contagens atuais; elmo novo ~900 |
| Camada de vestuário | 1 700 | 1 900 | túnica, saia/pteruges, manto, cinto, calçado |
| Cabeça (faixa/barba/cabelo) | 450 | 250 | só o que a cor plana não resolve |
| **Total** | **~8 400** | **~7 900** | alvo ≤ 8 500 |
| LOD1 tático (26 m) | ~4 100 | ~3 700 | elmo e escudos LOD1; vestuário já é leve |

Regra: nenhum LOD novo para armas pequenas nem para o vestuário; só se a medição mostrar ganho e a silhueta se mantiver.

### 4.2 Materiais e draw calls

| | Antes | Depois |
|---|---|---|
| Materiais por soldado | 9–11 (kit) + corpo | **4** (corpo por cor de vértice, tecido, kit opaco, face de escudo) |
| Texturas por soldado | 9–11 × 512² | 3 partilhadas por todos |
| Draw calls de kit | 8–9 | **2** (kit opaco + face de escudo) |

### 4.3 Texturas (partilhadas por todos os soldados)

- **Atlas de kit 1024²**: ferro/aço, bronze, madeira, couro, duas faces de escudo; cor + normal + rugosidade. ~4 MB de VRAM. A face de escudo fica num segundo material `doubleSided` para não obrigar todo o kit a ser de duas faces.
- **Atlas de tecido 512²**: lã/linho, trama, desgaste, bainhas; cor + normal. ~0,7 MB.
- Variação por traje feita por **tinta de vértice** ou deslocamento de UV, não por textura nova.

### 4.4 Custo para 46 soldados

Estimativa: **~370–390 mil triângulos** (hoje ~260 mil) e **~160–180 draw calls** de kit (hoje ~400–500). O corpo e as animações não mudam. O número de draw calls é a melhoria mais provável; os triângulos acrescidos só se justificam se o teste no demo ficar dentro do orçamento de frame. **Não apresento ganho de desempenho sem medir**: o demo v2 terá um benchmark com 46 soldados, antes/depois.

---

## 5. Vestuário e interseções

### 5.1 Método

- As peças de roupa são geradas a partir da **superfície medida do corpo** (deslocamento ao longo da normal + suavização), com os **pesos de pele copiados** do corpo. Não há simulação de tecido, nem ossos novos, nem clips novos.
- Folga base: 12–20 mm no tronco, 30 mm nas coxas, 8 mm no crânio.
- Cada peça tem UVs próprias e é fundida numa malha por material (1 draw call de tecido).

### 5.2 Peças e pesos

| Peça | Construção | Pesos | Folga |
|---|---|---|---|
| Túnica | 4 painéis, manga até ao bíceps, bainha a meio da coxa, abertura lateral | tronco + `upperarm` | 15 mm |
| Saia lusitana | 6 painéis sobrepostos, bainha irregular | 70% coxa + 30% pelve | 30 mm |
| Pteruges romanos | 8 tiras com ponta de couro | 70% coxa + 30% pelve | 30 mm |
| `Sagum`/manto | comprimento ao joelho, preso no ombro direito | `spine_03` + `clavicle` | 20 mm |
| Cinto/baldrio | geometria própria, não toro | `pelvis` / `spine_01` | 15 mm |
| Caligae/greva | casca sobre o pé/perna, tiras | `foot`/`calf` | 12 mm |

### 5.3 Encaixes críticos

- **Elmo:** interior ~0,20 × 0,24 m para a cabeça de 0,179 × 0,227 m (folga 8–10 mm); aro na testa; guarda de nuca; forro escuro; sem escala compensatória.
- **Escudos:** pega no punho (≤ 20 mm); plano do escudo 8–12 cm à frente do tronco; recalibrar a pose `Idle_Shield` a partir da pega, não da visibilidade.
- **Cinto e alças:** assentes no tecido, não a flutuar; 15 mm de folga.
- **Cabelo/barba:** silhueta acrescentada, sem duplicar o cabelo já cozido; o romano usa cabelo curto sob o elmo.

### 5.4 Matriz de validação

- Clips: `Idle_Shield`, `Walk`, `Sword_Attack`; instantes 0, 25, 50, 75 e 100%.
- Métricas automáticas: distância mínima roupa–corpo ≥ 10 mm; distância escudo–punho ≤ 20 mm; elmo–cabeça sem penetração e folga ≤ 20 mm; uma arma por mão.
- Capturas Godot: próxima (~2,5 m) e tática (~20 m), com e sem LOD1 a 26 m; comparar com o T1.1 atual lado a lado.
- Critério de aceitação visual: a 20 m, cada arquétipo é identificável por **três** marcas de silhueta; a 2,5 m, não há pele a atravessar tecido, cinto flutuante, elmo oco nem escudo despegado.
- O self-test estrutural continua a ser estrutural: não substitui a inspeção das capturas.

---

## 6. Âmbito, entregáveis e critérios

**Fase 1 (após aprovação):** apenas lusitano e legionário.

1. `assets/tribola-military-kit/` v2: montefortino novo, scutum corrigido, caetra com pega física, atlas de kit, manifesto v2.
2. `assets/tribola-soldiers-v2/`: camada de vestuário, peças de cabeça, texturas, manifesto e orçamento medido.
3. Demo Godot isolada com o corpo tático do T1.1 (copiado de `a1d053e`), alternância de arquétipo, câmaras próxima/tática e capturas.
4. Documentação: integração Godot, o que o Claude tem de mudar (duas constantes de encaixe e o import do vestuário), licenças e limitações.
5. Benchmark com 46 soldados, antes/depois.

**Fase 2 (só depois de ver as capturas):** vélite e centurião.

**Fora de âmbito:** alterar `src/`, o projeto T1.1/T2 do Claude, a simulação, os clips ou criar um sistema de animação; fazer merge.

**Critério de sucesso:** subir a qualidade visual dos soldados de 5/10 para ≥ 7/10 na avaliação do mantenedor, sem cair o desempenho com dezenas de soldados. Os proxies acima são o que consigo medir; a nota final é tua.

---

## 7. Riscos

1. **Integração:** o T1.1 precisa de importar o kit v2 e o vestuário; são duas constantes e um import, mas é trabalho no projeto do Claude e tem de ser coordenado.
2. **Corpo sem UVs:** o corpo tático não tem coordenadas de textura; o tecido recebe atlas, o corpo continua em cor de vértice. Não se resolve com uma textura aplicada ao corpo sem re-exportar.
3. **Cabeças diferentes:** a demo usa o corpo Quaternius SuperHero e o T1.1 usa o corpo tático; o elmo terá duas calibrações medidas, não uma escala mágica.
4. **Orçamento:** os números são alvos; só o build e o benchmark dirão o custo real.
5. **História:** a falcata lusitana, as calças, a crista transversal e o `vitis` são escolhas plausíveis, não certezas de 147 a.C.; ficam assinaladas na documentação.

---

## 8. Decisão pedida

Aprovar este plano para produzir **só o lusitano e o legionário**, com capturas em Godot antes de autorizar vélite e centurião. Se preferires, indica o que muda (paleta, nível de detalhe, prioridade do elmo vs. vestuário) e ajusto antes de produzir.
