// Valores da batalha tática: papéis dos grupos e afinação. Só dados (sem DOM nem Three.js).
// Unidades: metros, segundos, «pontos de vida» por homem. Os números são um ponto de partida para afinar (PR T7),
// tirados das proporções do motor antigo (legionário 100 hp / vélite 65; dardos a 6–26 m).
// Afinados no protótipo M1 com robôs de estratégia (tenaz, retaguarda, fundas, isca vencem; frontal e à vista perdem).

/** Passo fixo da simulação, em segundos (10 Hz). */
export const DT = 0.1;

/** Lados da batalha. */
export const SIDES = ['lusitanos', 'romanos'];

/**
 * Papéis. Por homem: `hp` (vida), `melee` (dano por segundo corpo a corpo), `speed`/`march` (m/s a correr / em marcha).
 * `shieldFront` e `missileFront` multiplicam o dano recebido pela frente, corpo a corpo e à distância, quando o grupo
 * está em ordem (sem desordem). `ranged`: alcance (m), recarga (s), dano por homem por salva, salvas disponíveis.
 * `formation`: o escudo da frente depende da formação cerrada, que se desfaz em terreno difícil (mato).
 */
export const ROLES = {
  guerreiro: { side: 'lusitanos', hp: 8, melee: 0.15, speed: 3.2, march: 1.6, shieldFront: 0.8, missileFront: 0.7 },
  fundeiro: { side: 'lusitanos', hp: 6, melee: 0.07, speed: 3.4, march: 1.6, shieldFront: 1, missileFront: 1,
    ranged: { range: 40, reload: 4, damage: 0.6, ammo: 20 } },
  legionario: { side: 'romanos', hp: 10, melee: 0.15, speed: 2.8, march: 1.4, shieldFront: 0.5, missileFront: 0.25, formation: true },
  velite: { side: 'romanos', hp: 7, melee: 0.12, speed: 3.2, march: 1.4, shieldFront: 0.8, missileFront: 0.6,
    ranged: { range: 20, reload: 5, damage: 0.9, ammo: 3 } },
};

/** Afinação geral. */
export const TUNING = {
  spacing: 1.6,          // metros entre homens: o raio de um grupo cresce com a raiz do número de homens
  reach: 1.2,            // folga entre as orlas de dois grupos para haver corpo a corpo
  arrive: 2,             // a esta distância de um ponto (ou de uma saída) chegou-se
  turnRate: 1.5,         // rad/s a rodar a frente para o inimigo
  frontArc: Math.PI / 3, // até 60° de cada lado é «pela frente»
  rearArc: Math.PI * 3 / 4, // para lá de 135° é «pelas costas»
  flankMult: 1.5, rearMult: 2,
  maxMult: 3,            // carga × surpresa × flanco nunca dá mais de 3× o dano normal: a primeira pancada pesa, mas não decide sozinha
  charge: { minRun: 8, time: 3, mult: 1.8 },   // correu ≥ 8 m até ao contacto: 3 s de dano quase a dobrar
  surprise: 6,                                  // segundos de desordem de quem é apanhado sem alerta
  disorder: { taken: 1.75, dealt: 0.6 },         // desordenado: recebe mais, dá menos, perde o escudo da frente
  routed: { taken: 2, speed: 1.1 },             // em debandada: recebe a dobrar, foge um pouco mais depressa
  rout: { lusitanos: { formed: 0.7, disordered: 0.7 }, romanos: { formed: 0.7, disordered: 0.5 } },   // fração de mortos que quebra o grupo
  coverMissile: 0.5,     // cobertura total (1) corta a metade o dano à distância
  roughCover: 0.5,       // a partir desta cobertura o chão é «difícil»: quem combate em formação perde o escudo da frente
  jitter: 0.15,          // ± variação de cada golpe e de cada salva (com semente)
  maxTime: 600,          // segundos: rede de segurança, a batalha nunca fica presa
};

/**
 * Carros de um comboio (Guerrilha V1, G1). O primeiro «objeto com estado» do campo: carga, dono e o que lhe acontece.
 * `cartSpeed` igual à marcha da escolta, para a coluna não se separar dos carros sem razão.
 */
export const CARGO = {
  cartSpeed: 1.4,     // m/s: um carro romano na estrada, com escolta por perto
  towSpeed: 1.2,      // m/s: quem reboca um carro não anda mais depressa do que isto
  guard: 14,          // m: escolta romana capaz a esta distância faz o condutor seguir e impede que o carro seja tomado
  reach: 2.5,         // m entre a orla do grupo e o carro para lhe tocar
  takeTime: 3,        // s em contacto, sem escolta por perto, para tomar (ou retomar) um carro
  burnTime: 5,        // s em contacto para o queimar
  follow: 1.5,        // m de folga atrás de quem reboca
  load: { food: 10, arms: 2 },   // carga de um carro, salvo indicação do cenário
  loads: { comida: { food: 12, arms: 1 }, armas: { food: 2, arms: 6 } },   // carros de mantimentos e carros de armas: qual levar é uma escolha
};

/**
 * Campos com mapa e terreno (G1.5a): navegação, visão e corneta. Só entram em campos que tragam terreno (`maps/`):
 * o campo M1.2 e as batalhas da campanha não os usam.
 */
export const NAV = {
  cell: 2,               // m: célula da grelha de navegação
  pad: 24,               // m: margem da grelha além do campo (saídas e fim da estrada ficam lá fora)
  gap: 0.5,              // m de folga entre os círculos de dois grupos do mesmo lado
  sneak: 0.55,           // fração da marcha a que um grupo escondido se desloca sem se mostrar
  stuckTicks: 40,        // passos sem andar (4 s) antes de refazer o caminho
  passTicks: 25,         // … e de deixar de contar com os aliados no caminho, só para desatar o nó
  replan: 5,             // intervalo mínimo (passos) entre dois caminhos para o mesmo grupo
  goalMove: 3,           // m que o destino pode mexer sem refazer o caminho
  squeezeMin: 0.5,       // a marcha nunca desce de metade por passar num sítio estreito
  slope: { from: 0.25, k: 0.6, min: 0.45 },   // declive a partir do qual se sobe mais devagar, quanto, e o mínimo
};
/** Visão (G1.5a): quem vê quem depende da distância, da ocultação de quem é visto e da linha de vista. */
export const VISION = {
  range: 90,             // m: vê-se um grupo à vista a esta distância (em dia limpo)
  conceal: 0.88,         // o mato fechado (ocultação 1) corta a visão a 12 % deste alcance
  floor: 7,              // m: nunca se deixa de ver o que está encostado
  scout: 1.35,           // batedores veem mais longe
  grace: 1.5,            // s que um grupo visto continua visível depois de perdido de vista
  every: 2,              // a visão refaz-se de 2 em 2 passos
};
/** A corneta romana: quem a ouve fica alerta depois de um atraso que cresce com a distância. */
export const HORN = { range: 150, delay: 1, speed: 70, repeat: 20 };
