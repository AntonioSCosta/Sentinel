# SENTINEL · Tribola M4.2E — controlos

## Identificação do build

O canto superior esquerdo mostra `M4.2E · <commit> · <data UTC>`. O mesmo texto está no
título da janela. Se o commit não corresponder à entrega, o executável não é o desta
entrega. Para o interrogar sem abrir o jogo:

```
SENTINEL-Tribola-Character-Demo-M4.2E.exe -- --build-report=versao.txt
```

Escreve `versao.txt` (milestone, commit, hora) e sai.

## Personagens

| Tecla | Ação |
|---|---|
| `1` | Legionário romano · M4.1F (intocado) |
| `2` | Espadeiro lusitano |
| `3` | Lanceiro lusitano |
| Menu no canto superior esquerdo | Troca de personagem com o rato |

## Movimento e combate

| Entrada | Ação |
|---|---|
| `WASD` | Mover |
| `Shift` | Correr |
| Botão esquerdo do rato | Atacar (falcata ou lança) |
| Manter botão direito do rato | Bloquear com a caetra |
| `G` | Alternar postura de combate / descontraída |
| `E` | Mostrar ou esconder o equipamento |

## Câmara

| Entrada | Ação |
|---|---|
| `C` | Vista tática |
| `V` | Inspeção aproximada |
| `←` / `→` | Rodar a câmara |
| Arrastar com o botão do meio | Orbitar |
| `R` | Repor posição e câmara |

## O que observar na M4.2E

- **Marcha descontraída** (`2` ou `3`, `G` desligado, `WASD`): a caetra viaja ao lado da
  anca e da coxa esquerdas, com a face de couro e o umbo virados **para fora**. De frente
  vê-se o escudo de través, com o umbo à vista; do lado direito vê-se a placa interior
  escura. O braço pendura com o cotovelo flectido e a mão na pega central.
- **O balanço**: o escudo acompanha a passada, mas com uma amplitude de escudo — cerca de
  8 cm à frente e atrás, não os 59 cm de um braço vazio. A face nunca se vira para dentro.
- **Corrida descontraída** (`Shift`): o mesmo transporte, ligeiramente mais junto ao corpo
  e com menos oscilação.
- **Corrida defensiva** (`Shift` com `G` ligado): muda de estado — a caetra sobe para o
  peito, ligeiramente à esquerda do esterno, de face para a frente, com o cotovelo junto
  às costelas e a cabeça levantada. Deve parecer um guerreiro a correr preparado, e não
  alguém a correr com um escudo preso ao braço.
- **Distinção do bloqueio** (manter botão direito, parado): o bloqueio é mais alto (linha
  dos olhos), mais quadrado e com o corpo rodado atrás do rebordo. A corrida defensiva é
  mais baixa, mais à esquerda e a oscilar com a passada.
- **Transições**: `G` ligado e desligado durante a corrida. A caetra roda depressa mas
  sem saltos — nenhuma mudança de estado acontece num frame.
- **Guarda e bloqueio**: inalterados desde a M4.2D (aprovados em 7/10). Se algo mudou aí,
  é regressão.

Nota: esta é uma demonstração de apresentação. Não existe dano, alcance nem resolução de
combate.
