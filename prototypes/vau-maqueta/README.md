<!-- PROTOTYPE - NOT FOR PRODUCTION -->
# Maqueta «O Vau» — G1.5 etapa 0

**Hipótese.** Com os recursos que o Sentinel já tem, é possível dar ao campo tático uma identidade forte, sem fotorrealismo e sem motor novo. Os recursos são:
- os guerreiros com esqueleto do mapa estratégico;
- as 20 animações UAL;
- a paleta do mapa ilustrado.

A identidade pedida é um diorama dos Montes Hermínios, com cerca de 100 guerreiros animados que se leem tanto de longe como de perto.

**Estado:** concluída e à espera de decisão (direção de arte, escala do campo e câmara) antes do G1.5a.

## Como abrir

Servir a raiz do repositório e abrir a maqueta:

```bash
python -m http.server 8000
```

Depois, no browser: `http://localhost:8000/prototypes/vau-maqueta/`

**Botões no topo:**
- campo de 160 × 110 m ou de 240 × 180 m;
- vista distante, intermédia ou próxima;
- Emboscada, Guerreiros ou Animações.

**Controlos:**
- arrastar: deslocar;
- botão direito, botão do meio ou Q/E: rodar;
- roda: zoom;
- R/F: inclinar;
- WASD: deslocar;
- Shift+P: medições.

**Parâmetros de teste na URL:**
- `?mode=cena|tropas|animacoes|holds`
- `&escala=160|240`
- `&vista=longe|meio|perto`
- `&perf`

## O que é reutilizável e o que é desta maqueta

Os módulos novos em `src/` são a base aprovada do G1.5a. Nenhum ficheiro existente foi alterado.

| Módulo | Conteúdo |
|---|---|
| `src/tactical/terrain.js` | Grelha de alturas e tipos de terreno; consultas para a simulação (cobertura, ocultação, velocidade, passagem, linha de vista) |
| `src/tactical/maps/vau.js` | O desenho do vale em coordenadas normalizadas, posto a 160 × 110 ou a 240 × 180 |
| `src/tactical/proto/troops.js` | Lusitanos e romanos com esqueleto, sem Blender |
| `src/tactical/proto/flora.js` | O chão pintado e a flora |

`src/tactical/proto/troops.js` faz o seguinte:
- **Base:** cada variante parte da malha de um guerreiro do mapa, com peças retiradas e cores trocadas por vértice.
- **Equipamento:** é cosido aos ossos `Head`, `lowerarm_l`, `hand_r`, `spine_03` e `pelvis` com peso 1.
- **Equipamento por variante:**
  - montefortino, scutum e peitoral nos legionários;
  - pele de lobo e parma nos vélites;
  - casco de nervos com três penachos no chefe lusitano;
  - falcata;
  - faixa de fundas e bolsa nos fundeiros.
- **Braço do escudo:** fica parado no fotograma 20 do `Idle_Loop` (comparação em `?mode=holds`).

`src/tactical/proto/flora.js` desenha:
- o chão pintado, com sombreado do relevo;
- a água;
- sobreiros e azinheiras, pinheiros mansos;
- penedos de granito (tors e caos de blocos);
- urze e giesta, touceiras;
- muros dos socalcos e poldras;
- a casa redonda do mapa.

A distribuição é feita com sementes, com distância mínima entre elementos e máscaras de ruído, nunca em grelha.

A pasta `prototypes/vau-maqueta/` (página, cena encenada, controlos e medições) é descartável. Importa de `src/` porque a maqueta é, por decisão aprovada, a base do G1.5a.

## Resultados (após a consolidação)

Capturas em `production/qa/evidence/g15-maqueta/`. A escala de referência aprovada é 240 × 180 m.

Medições em Chromium 158 headless com SwiftShader (render por software; sem GPU), Xeon 2,1 GHz × 4, 1280 × 720, escala 240, 106 figuras, triângulos por passagem (principal + sombras):

| Qualidade | Distante | Intermédia | Próxima |
|---|---|---|---|
| Baixa | 621k + 64k = 685k | 489k + 21k = 509k | 321k + 29k = 350k |
| Média | 631k + 64k = 695k | 494k + 21k = 515k | 327k + 180k = 507k |
| Alta | 643k + 64k = 707k | 502k + 59k = 561k | 343k + 370k = 713k |

- Antes da consolidação a mesma cena fazia 1,26M + 0,91M ≈ 2,2M. O que mudou:
  - flora com dois níveis de detalhe e recorte por instância;
  - só os objetos altos projetam sombra;
  - os homens projetam sombra só perto;
  - chão de 1 m no campo e 4 m na margem, com faixas para estradas e trilhos;
  - silhuetas só onde há copas ou penedos.
- As tropas são agora o maior custo, cerca de 395k (3,7k triângulos por homem). O número de homens não foi reduzido.
- A animação custa 1,4–2,3 ms de CPU por imagem para 106 homens, e isto é representativo.
- O tempo de imagem (cerca de 0,5–0,9 s) é do SwiftShader e não é representativo. **O desempenho em GPU integrada continua por verificar**: medir na máquina do jogador (Shift+P; `?q=baixa|media|alta`).

## Achados da consolidação

- **Pausa.** A pose em T vinha de figuras nunca atualizadas. Agora `pose()` aplica a pose ao criar e ao mudar de animação em pausa (Espaço na maqueta).
- **Escudo romano.** Nos golpes, o tronco que seguia o golpe atirava o escudo para o lado. Agora o tronco fica na guarda (`Sword_Idle`) e as pernas e o braço direito seguem o golpe (`?mode=escudo`). Não há animações novas.
- **Legibilidade.**
  - O bando tem silhuetas desenhadas antes das tropas, só onde o relevo ou as copas o tapam.
  - Os romanos nunca têm silhueta. Os seus anéis respeitam a profundidade, e o anel e a etiqueta só aparecem se o bando os vê: linha de vista pelo relevo e pelo granito, mais a ocultação do terreno.
- **Determinismo.** A cozedura do terreno só usa operações IEEE exatas (`tests/tactical-terrain.test.mjs`).
