# Quick Design Spec: Lusitanian Heavy V1.2, lanceiro

**Type**: Addition
**System**: personagem 4, guerreiro pesado lusitano (apresentação: clips, kit, capacete)
**GDD Reference**: sem GDD (`workflow: minimal`). Registo da personagem:
`experiments/godot-tribola/character_integration/LUSITANIAN-HEAVY-V1.1.md`
**Date**: 2026-12-12

## Change Summary

O guerreiro pesado passa a ser só lanceiro: lança na mão direita e caetra na esquerda, sem falcata. Ganha duas
estocadas de lança e um capacete lusitano de nervo/couro. Cada clip é revisto para que ombros, braços e mãos fiquem
naturais.

## Motivation

- Decisão do utilizador (2026-12-12): soldado só lanceiro, com caetra, estocada baixa e alta, gorro de nervo/couro.
- O utilizador viu ombros e braços pouco naturais na V1.1. Pede tudo natural, sobretudo no ombro e na mão da caetra,
  e trabalho conservador.

## Decisões (do utilizador, 2026-12-12)

| Questão | Decisão |
|---|---|
| Caetra | fica, na mão esquerda |
| Ataques | estocada baixa (tronco) e estocada alta (por cima da caetra) |
| Capacete | gorro de nervo ou couro. Estrabão III, 3, 6: a maioria dos lusitanos usa capacetes de nervo. O Montefortino do kit fica reservado aos romanos |

## Design Delta

O que a V1.1 diz (registo da personagem, secção 2):

> `LH_idle_falcata` … falcata na mão do próprio clip; `LH_walk_armed` … braço da falcata da própria marcha;
> `LH_attack` … corte compacto de falcata, 1,0 s.

Esta especificação substitui isso pelo seguinte.

**Clips V1.2 (11):**

| Clip | Conteúdo |
|---|---|
| `LH_idle`, `LH_walk`, `LH_run` | sem armas, iguais à V1.1 |
| `LH_idle_spear` | lança ao lado, conto junto ao pé (a mão fica a 0,85 m do conto: não chega ao chão), caetra ao flanco (V1.1) |
| `LH_walk_armed`, `LH_run_armed` | lança na mão pendente, à altura da anca, ponta à frente e um pouco para cima, conto atrás; braço e oscilação do próprio clip; caetra ao flanco (V1.1) |
| `LH_defrun` | lança pronta à anca, ponta à frente; caetra ao peito, à distância da V1.1 |
| `LH_guard` | lança por baixo, mão à frente da anca direita, ponta ao eixo do adversário (o conto passa ao lado da anca); caetra ao peito, 6 cm à esquerda e 8 cm à frente da V1.1 (a haste passa-lhe ao lado e o cotovelo esquerdo abre de 140° para 125°) |
| `LH_block` | caetra avança (V1.1); a lança fica na guarda |
| `LH_attack` | estocada baixa, ao tronco |
| `LH_attack_high` | estocada alta: a mão sobe à altura do peito e a ponta passa por cima do rebordo da caetra, à cara |

**Pega da lança:** por baixo, com o polegar para a ponta e a lança diagonal na palma, nos dois ataques. Não há troca
de pega a meio do clip. Uma estocada por cima de mão invertida (polegar para o conto) obrigaria a trocar de pega.
Isso exige encaixes animados e fica fora desta versão.

**Capacete:** gorro de couro/nervo, ajustado à cabeça do próprio modelo, com folga mínima e sem penetração.
- GLB separado, preso ao osso `Head` (equipamento modular, fora da malha do corpo).
- Modelado no Godot. 0 créditos Meshy.

## New Rules / Values

**Ombros e braços, os dois lados, em todos os clips com kit** (testes novos). Medidas e limites fixados antes de
cozinhar; substituem os do primeiro rascunho ("cotovelo levantado" e "clavícula desde o rest"), que não separavam a
abdução do braço da elevação e da protração da clavícula:

| Medida | Limite | Fundamento |
|---|---|---|
| Elevação do braço (braço vs. eixo do tronco para baixo) | ≤ 95°; ≤ 110° em `LH_attack_high` | abaixo da elevação em que a pele da Meshy no ombro deforma; 110° é margem para a estocada alta |
| Flexão do cotovelo | 5°–150° | nem trancado, nem dobrado para lá do músculo |
| Abdução com o cotovelo dobrado > 45° ("asa de galinha" da V1.1) | ≤ 40° | clips V1 de captura: ≤ 36° |
| Clavícula: elevação | −25°…+10° | clips V1: −13…+4°; guarda Meshy da V1.1: −22° |
| Clavícula: protração | ≤ 30° | clips V1: ≤ 9,2°; guarda Meshy da V1.1: 20,6°; a estocada avança a omoplata |
| Antebraço, rolamento | < 25° descontraído, < 66° em combate | M4.2E.3 (como na V1.1) |
| Pulso | ≤ 60° (ataques e guarda ≤ 40° por construção, `ARM_RANGE`) | amplitude do pulso |

**Lança:**
- livre do corpo em todos os clips (> −0,015 m);
- não cruza a caetra (0 amostras);
- conto ≥ 0,03 m acima do chão;
- ponta à frente na guarda (> 0,5 m à frente da mão).

**Estocadas (a partir de `LH_guard`, terminam nela, ≤ 1,2 s):**
- anca ≤ 0,08 m abaixo da guarda;
- tronco ≤ 15°;
- torção ≤ 35°;
- cabeça no adversário;
- nenhum osso acima de 2 500 °/s.

As fases são publicadas para o sistema de combate.

## Affected Systems

| Sistema | Impacto | Ação |
|---|---|---|
| `cook_v12.gd` (novo, derivado de `cook_v11.gd`) | receitas da lança, estocadas | novo ficheiro. A V1.1 fica intacta |
| `sockets.gd` | encaixes da lança diagonal e do capacete | acrescentar; os encaixes existentes não mudam |
| `validate.gd` | modo V1.2: kit de lança, testes de ombro/braço/lança/capacete | acrescentar; os testes V1/V1.1 não mudam |
| Visualizador, documentação, repositório privado | nova versão V1.2 | atualizar |
| Jogo | nenhum | sem integração antes da aprovação |

## Acceptance Criteria

- [x] 11 clips V1.2; nenhum com falcata
- [x] Todos os testes V1.1 que se aplicam passam com os mesmos limites; os testes novos acima passam (177/177)
- [x] `LH_walk`, `LH_run` iguais à V1 (≤ 0,05°); as marchas armadas mantêm pernas, tronco e cabeça
- [x] Capacete sem penetração da cabeça em nenhum fotograma de nenhum clip; folga máxima ≤ 25 mm na calote (15,7 mm)
- [x] Revisão visual: ombros e mãos de perto (os dois lados) em cada clip, imagens guardadas (aprovação humana pendente)
- [x] V1 e V1.1 reproduzíveis como antes (checkpoints)
- [x] 0 créditos Meshy; modelo e rig inalterados; outras personagens e CP5.1 inalterados

## GDD Update Required?

Não (sem GDD). A documentação da personagem ganha `LUSITANIAN-HEAVY-V1.2.md`.

## V1.3 (2026-12-12): pega anatómica, estocadas e capacete histórico

**Type**: Tweak (mesma personagem, mesmos clips; sem estados novos)

Pedido: estocadas com pega natural e preparação, extensão e recuperação legíveis, alta distinta da baixa; guarda
equilibrada; transporte da lança e da caetra sem pulsos impossíveis; capacete historicamente correto para um
lusitano de elite, c. 147 a.C. (Meshy só para o capacete).

Novas regras e valores:
- Limites do pulso fixados antes de cozinhar:

  | Movimento | Limite |
  |---|---|
  | Flexão | 50° |
  | Extensão | 45° |
  | Desvio ulnar | 32° |
  | Desvio radial | 15° |
  | Pronação | 75° |
  | Supinação | 80° |
  | Variação por fotograma | 12° |

- Guarda baixa: mão à anca, cotovelo dobrado, ponta 30° acima e 3° para fora.
- Estocada baixa com a ponta de 30° a 12° e o braço a esticar; estocada alta ascendente, com a ponta a 22°. Não
  há troca de pega.
- Capacete de bronze da família Montefortino, despojado: botão, rebordo em corda, guarda-nuca curta, sem penacho
  nem paragnátides. O capacete de nervo da V1.2 fica disponível como alternativa comum (Estrabão III, 3, 6).

Acceptance Criteria:
- [x] Os dois pulsos dentro dos limites em todos os clips armados (`validate.gd`: 193/193; a V1.2 falha 9)
- [x] Capacete sem penetração em nenhum fotograma, coroa ≤ 25 mm, revisto pelo art-director
- [x] Poses do three.js iguais às do Godot (≤ 0,001 mm, ≤ 0,10°)
- [x] 20 créditos Meshy, só no capacete; personagem, rig, outras personagens e CP5.1 inalterados
- [ ] Aprovação visual do utilizador antes de qualquer integração

Documento: `experiments/godot-tribola/character_integration/LUSITANIAN-HEAVY-V1.3.md`.
