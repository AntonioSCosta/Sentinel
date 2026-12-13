# Combat animation polish — morte do Roman Heavy V2 e estocada do Lusitanian Heavy V1.5

Branch `feature/tribola-combat-anim-polish`, a partir de `02e9e9f`. Modelos, rigs, GLB, contrato e clips aprovados
não foram alterados. Equilíbrio do combate (dano, alcance, tempos da simulação) intocado. Sem créditos Meshy.

## Morte (Roman Heavy V2 e Lusitanian Light M4.2E.3)

- **Antes:** os dois corpos aprovados com pose procedimental não tinham clip de morte e usavam uma queda rígida de
  0,55 s (`unit_presentation.gd`), o "soldado-estátua". O Roman Light V1.1 tem morte própria e o LH V1.5 já usava o
  `Death01` UAL retargetado; esses dois não mudaram.
- **Clips disponíveis:** não há clips de morte em `heavy_v2s_m22_anims.res`, `lusitan_light_v1_posture_v6.res` nem
  na biblioteca privada. O único é o `Death01` da UAL Quaternius (CC0, já no projeto), o mesmo que o LH usa.
- **Agora:** `death_reaction.gd` retargeta o `Death01` para o rig mixamo do Roman Heavy e do Lusitanian Light com a
  fórmula do LH (`LusitanianHeavyBody.retarget_reactions`). É feito uma vez por rig e partilhado por todos os corpos.
- **Ao morrer:** as camadas de pose são libertadas, o clip toca uma única vez e nada mais conduz o corpo. Escudo e
  arma seguem os ossos (BoneAttachment).
- **Peso:** a queda do clip (0,2 s) é abrandada, mais no legionário, para o corpo armado aterrar em vez de cair a pique.
- **Sem clip:** a queda rígida fica como fallback explícito.

## Estocada do Lusitanian Heavy V1.5

Medição a 1,0×, a velocidade de combate (`PresentationBridge` estica a fachada para o `total_s` de 0,95 s):

| | original | refinada |
|---|---:|---:|
| ponta em extensão total | 0,38 s (fim da janela de golpe 0,22–0,36 s) | **0,23 s** (golpe da simulação: 0,22 s) |
| velocidade máxima da ponta | 8,7 m/s | **14,4 m/s** |
| recolha (da extensão a ~1,25 m) | ~0,4 s | **0,20 s**; assenta na guarda quando o golpe da simulação acaba |
| transição guarda→ataque | 0,15 s | 0,06 s |
| alcance visual máximo | 1,80 m | 1,74 m |

- **Novo relógio do clip.** O clip cozinhado não é editado: `lusitanian_heavy_body.gd` reproduz o `LH_attack`,
  `LH_attack_high` e `LH_attack_over` num relógio novo (`warp_knots`). São as mesmas poses aprovadas, mostradas noutro
  ritmo:
  - preparação curta;
  - estocada em 0,10 s, com extensão total no `hit_start`;
  - retenção curta;
  - 70% da recolha em 0,2 s.
- **Camada de tronco aditiva.** Na preparação o tronco recua; na estocada roda o ombro direito para a frente e
  inclina-se ligeiramente, com o pescoço a compensar o olhar.
- **Ancas e pernas ficam com o clip.** Sem IK de pernas, mexer-lhes fazia deslizar os pés.
- **Interseções.** A camada roda o tronco como um bloco (braços, lança e caetra juntos), por isso a relação entre
  lança, caetra e braços é a do clip aprovado. A lança contra as pernas, depois da rotação, não foi medida.

## Validação

- `test_combat_anims.gd`, em combate real e só leitura:
  - mortes: uma reprodução por soldado; o corpo fica parado; a anca não fica abaixo do terreno; o soldado sai do
    combate;
  - LH: em extensão total no golpe da simulação.
  - Correr com `-- --scenario=four_archetypes_4v4`, `lh_skirmish_3v3`, `lh_group_30` e `--lh`.
- `lh_example/test_lh_integration.gd`: tudo PASS, incluindo "one-shots end with the facade".
- `lineup.tscn` (opção 1 do launcher):
  - tecla 8: LH original e refinado lado a lado;
  - tecla 9: todos morrem;
  - Z X C V B N: morte de um só, sozinho em cena.

## Limites conhecidos

- **Morte genérica.** O `Death01` é uma morte genérica UAL e não uma animação feita para armadura pesada: o peso vem
  do abrandamento da queda.
- **Afundamento.** Em encostas íngremes as costas podem afundar alguns centímetros; o teste mede a anca e não a malha.
- **Interseções lança/pernas.** Não há teste automático de interseção lança/pernas para o LH; foi verificado apenas
  em capturas.
- **Lanceiro ligeiro (M4.2E.3).** Também atinge a extensão ~0,2 s depois do golpe da simulação; não foi alterado.
