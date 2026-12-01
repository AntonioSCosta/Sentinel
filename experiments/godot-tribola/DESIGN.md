# Tribola — conceito do protótipo

**Estado:** experimental, fora da produção. A autorização cobre T0 (ambiente visual) e T1 (primeira emboscada
jogável). Cada etapa termina num portão do maintainer: aprovação visual depois de T0 e playtest depois de T1.

## Porquê
Avaliada pelo maintainer, a versão tática do Vau, com o planeador G4 (PR #61), teve 2/10: ambiente fraco, batalhas
secantes, pouca profundidade. As preparações eram modificadores abstratos com efeito invisível, havia longas esperas e
o combate fazia-se entre blocos de homens. O Tribola testa outra coisa: **emboscadas com o terreno como arma**.

## Conceito aprovado
É o conceito B (sandbox de emboscadas), com o comando simples do conceito A e pronto para evoluir para C (Viriato em
terceira pessoa). Inspira-se na emboscada histórica de Tribola (147 a.C.): fuga simulada, coluna romana atraída para
uma garganta arborizada e destruída.

Pilares:
1. **O terreno é a arma.** Cada vantagem é um objeto que se vê: uma pedra solta, uma árvore seca, urze, um vau.
2. **Montar e soltar.** Preparar é agir no mundo, com tempo, homens e risco. Soltar a armadilha produz uma reação
   visível.
3. **Bater e desaparecer.** Ganhar é levar o que se quer e sair, não matar todos.
4. **Zero burocracia.** Não há pontos, listas de preparações nem tooltips para entender um efeito.

## Etapas
- **T0, ambiente** (esta entrega): a garganta, com o relevo, o ribeiro e o vau, sobreiros, carvalhos, urze, caos de
  granito, luz rasante de manhã, névoa no fundo do vale, colinas ao longe, som ambiente espacial e câmara tática que
  desce ao nível do chão.
- **T0.1, revisão do ambiente:** transições de LOD sem saltos, granito ao modo do Gerês, Alvão e Estrela (domos,
  tors, blocos no sopé), detalhe do chão de perto e câmara mais fluida.
- **T1, primeira emboscada (entregue para playtest):** soldados individuais, grupos posicionados livremente, coluna romana em marcha, uma única
  armadilha física (as 3 pedras soltas já colocadas na encosta), ataque, combate simples, objetivo (levar carga),
  retirada, reações romanas básicas e som essencial.
- **Depois, sujeito a aprovação:** árvore caída, isco e perseguição, perceção e contrajogo, fogo e vento,
  personalidades romanas, reforços, terceira pessoa.

## Arquitetura (preparada para C, sem a implementar)
- `Valley`: funções puras do terreno (altura, ribeiro, estrada, máscaras). Servem a apresentação, a navegação e a
  física.
- T1 acrescenta:
  - `Agent`, soldado individual com `controller` trocável. Só existe o `AIController`; o controlador de jogador em
    terceira pessoa fica para depois.
  - `Squad`, `Trap` (`Boulder`) e `Match`.
- A afinação fica num único recurso. O jogo não depende do simulador JS nem da ponte Node.
