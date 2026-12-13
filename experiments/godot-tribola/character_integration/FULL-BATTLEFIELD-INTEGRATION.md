# Tribola: integração do campo de batalha completo (experimental)

Branch: `feature/tribola-full-battlefield`, a partir de `217863a` (Lusitanian Heavy V1.5). Sem merge para `main`: aguarda
o playtest do responsável. `origin/claude` não foi tocada.

Task: `TRIBOLA-FULL-BATTLEFIELD`.

## 1. Resultado por recurso

| Recurso | Estado | Onde |
|---|---|---|
| Lusitanian Heavy V1.5 | integrado (fase anterior), preservado, `--lh` | `sentinel-assets/lusitanian_heavy_v1_5/` |
| Lusitanian Light M4.2E.3 | **em falta**: só no disco D: do computador pessoal | secção 2 |
| Roman Heavy V2 | **em falta**: só no disco D: | secção 2 |
| Roman Light V1.1 | **em falta**: só no disco D: | secção 2 |
| Carroça (pacote logístico aprovado, `d915a406…`) | já era a do Tribola; montagem corrigida | `assets/logistics/cart.glb`, `scripts/cart.gd` |
| Canga (`yoke.glb` do mesmo pacote) | passa a estar montada | `assets/logistics/yoke.glb` |
| Boi de tiro (novo, V1) | Meshy + rig e animação em Blender; privado | `sentinel-assets/draft_ox_v1/` |

Sem os três soldados, as unidades correspondentes usam o corpo Tribola. Até aqui isso era silencioso (só contado); agora
a UnitFactory regista-o em `provisional`, avisa uma vez por perfil na consola e o jogo mostra-o no ecrã ao começar cada
partida. Não foram regenerados. Teste no PC: `PLAYTEST-LOCAL.md`.

## 2. Recursos em falta (D:/SENTINEL)

Procurados em: todas as branches do repositório público (`in_git` falso), `AntonioSCosta/sentinel-assets` (só tem os
Lusitanian Heavy), o contentor e computadores ligados (nenhum ligado nesta sessão). Lista exata, de
`data/d-drive-migration-plan.json` (destino `sentinel-assets/tribola_local/`):

| Ficheiro | SHA-256 | Bytes | Estado |
|---|---|---|---|
| `attachment-profiles.json` | `d7da565284ac…` | — | approved |
| `humanoids/heavy_v2s_m22_anims.res` | `ad8222a35f89…` | — | approved |
| `humanoids/lusitan_light_v1_posture_v6.res` | `20b7b1e915fb…` | 180 135 | approved |
| `humanoids/lusitan_light_v1_smooth.glb` | `88a153c5e075…` | 15 007 728 | approved |
| `humanoids/lusitan_light_v1_smooth_grip.glb` | `6faa18515e69…` | 16 835 724 | approved |
| `humanoids/lusitan_light_v1_smooth_grip_texture_0.png` | `457429bbb8b2…` | 3 820 587 | approved |
| `humanoids/lusitan_light_v1_smooth_grip_texture_0_metallic-texture_0_roughness.png` | `cd2aeb3c9233…` | 1 605 983 | approved |
| `humanoids/lusitan_light_v1_smooth_grip_texture_0_normal.png` | `d3e6d26aaf7b…` | 4 184 333 | approved |
| `humanoids/roman_heavy_v2_smooth_grip.glb` | `ce0f05b12d17…` | — | approved |
| `humanoids/roman_light_v1.glb` | `b8dd88af5c92…` | 11 701 712 | approved |
| `humanoids/roman_light_v1_normal.png` | `f4b3a4dc2002…` | — | approved |
| `humanoids/roman_light_v1_texture_0.png` | `46593cd72e20…` | — | approved |
| `humanoids/roman_light_v1_texture_0_metallic_roughness.png` | `a65352c22986…` | — | approved |
| `runtime/equipment/LUS-EQ-001/LUS-EQ-001_caetra.glb` | `2203b250a06a…` | 2 609 976 | approved |
| `runtime/equipment/LUS-EQ-001/LUS-EQ-001_caetra_Caetra Base Color.png` | `769c57774700…` | — | approved |
| `runtime/equipment/LUS-EQ-001/LUS-EQ-001_caetra_Caetra Roughness Metallic.png` | `4595c416e9c3…` | — | approved |
| `runtime/equipment/LUS-EQ-001/LUS-EQ-001_caetra_Caetra Tangent Normal.png` | `6f2b0e1c5c7e…` | — | approved |
| `runtime/equipment/LUS-EQ-002/LUS-EQ-002_spear.glb` | `7d05226eb2c5…` | 2 659 772 | approved |
| `runtime/equipment/LUS-EQ-002/LUS-EQ-002_spear_Lanca Base Color.png` | `491e79278740…` | — | approved |
| `runtime/equipment/LUS-EQ-002/LUS-EQ-002_spear_Lanca Roughness Metallic.png` | `8f0d1f6f0bca…` | — | approved |
| `runtime/equipment/LUS-EQ-002/LUS-EQ-002_spear_Lanca Tangent Normal.png` | `9f9d60895c7b…` | — | approved |
| `runtime/equipment/LUS-EQ-003/LUS-EQ-003_falcata_sentinel.glb` | `c06f2910776b…` | 8 070 036 | approved |
| `runtime/equipment/LUS-EQ-003/LUS-EQ-003_falcata_sentinel_Image_0.jpg` | `3d52b82bf06d…` | 3 007 736 | approved |
| `runtime/equipment/LUS-EQ-003/LUS-EQ-003_falcata_sentinel_Image_1.png` | `ee80b0b5ce48…` | — | approved |
| `runtime/equipment/LUS-EQ-003/LUS-EQ-003_falcata_sentinel_Image_2.png` | `cbb6c021c5bc…` | — | approved |
| `runtime/equipment/LUS-EQ-004/LUS-EQ-004_projectile.glb` | `497de2c5ef54…` | — | review_for_tribola |
| `runtime/equipment/LUS-EQ-004/LUS-EQ-004_sling.glb` | `4129226b73f7…` | — | review_for_tribola |
| `runtime/equipment/ROM-EQ-001/ROM-EQ-001_scutum.glb` | `09682b230512…` | — | review_for_tribola |
| `runtime/equipment/ROM-EQ-002/ROM-EQ-002_gladius.glb` | `54ad8a264482…` | — | approved |
| `runtime/equipment/ROM-EQ-003/ROM-EQ-003_pilum.glb` | `1f52134bfe11…` | — | review_for_tribola |
| `runtime/equipment/ROM-EQ-004/ROM-EQ-004_parma.glb` | `fb0345d499a1…` | — | approved |
| `runtime/equipment/ROM-EQ-005/ROM-EQ-005_hasta_velitaris.glb` | `62e5e8919f34…` | — | approved |

Para os recuperar, no computador pessoal (PowerShell, a partir de `experiments\godot-tribola\character_integration`):

```
python tools\migrate_d_drive.py migrate --plan data\d-drive-migration-plan.json --source D:\SENTINEL --assets C:\SENTINEL\sentinel-assets
python tools\migrate_d_drive.py migrate --plan data\d-drive-migration-plan.json --source D:\SENTINEL --assets C:\SENTINEL\sentinel-assets --apply
cd C:\SENTINEL\sentinel-assets; git add tribola_local; git commit -m "Add Tribola soldiers from D:"; git push
```

(o primeiro comando só verifica; os passos completos estão em `D-DRIVE-MIGRATION.md`).

## 3. Carroça

A carroça aprovada não foi redesenhada. Defeitos de montagem encontrados no Tribola e corrigidos em `scripts/cart.gd`:

| Defeito | Correção |
|---|---|
| bois 2 m à frente do timão (z 4,4) | cada boi sob o seu arco da canga: x ±0,52, z 2,475 (cerviz 0,50 m à frente do centro; garupa 0,38 m livre do estrado) |
| canga não montada | `yoke.glb` na ponta do timão (`drawbarTip` do manifesto, [0, 0,897, 2,975]) |
| rodas paradas | rodam `speed·dt / 0,462 m` (raio do manifesto) |
| carroça sempre horizontal | inclina com a estrada (eixo → bois, 2,5 m) e entre rodas (1,26 m) |
| bois mortos rolavam para dentro, sobre o timão | caem para fora, de flanco |
| canga fixa com a cabeça a acenar | a canga assenta nos pescoços: segue a altura média do osso `neck2` dos dois bois (±5 cm, para o anel não sair do timão) |
| bois inclinados com a carroça em encosta lateral | cada boi anula o rolamento da carroça e fica direito |

O ritmo da passada acompanha a coluna: `Walk` foi criado a 1,3 m/s e toca a `speed / 1,3` (1,15× a 1,5 m/s), o que
mantém os cascos assentes. Os dois bois têm fases desfasadas (0,14 do ciclo), largura e comprimento (96–97 %) e pelagem
mais clara no segundo; a altura é igual, para as duas cervizes ficarem sob a canga nivelada.

### Revisão technical-artist (frames reais do Godot) e o que mudou

| Observação (vista nos frames ou inferida do código) | Decisão |
|---|---|
| escala boi/roda/soldado correta (rácio medido 1,39 contra 1,385 real) | mantida |
| relevo fino do mapa de normais lê-se como riscos ao lado da carroça e soldados estilizados | `normal_scale` 0,45 |
| segundo boi quase negro na sombra (tom escurecido) | tom mais claro (0,92 / 0,86 / 0,80) |
| escala uniforme de 0,97 deixava ~4 cm de folga sob o arco | escala só em largura e comprimento |
| canga a ±8 cm podia separar o anel da ponta do timão | ±5 cm |
| texturas sem compressão (~67 MB de VRAM) | VRAM comprimida (S3TC, ~11 MB); normal map marcado como tal |
| troca de LOD a 45 m sem margem | margem de 3 m (histerese) |
| bois inclinados com o rolamento da carroça | ficam direitos |
| timão, anel e folga dos flancos nunca visíveis | plano de câmara `yoke` acrescentado à captura |

A compressão é uma definição de importação dos `.jpg` extraídos, que estão na pasta local ignorada: no editor, o Godot
converte-as sozinho ao detetar uso em 3D; numa importação sem editor, mudar `compress/mode=2` nos três `.jpg.import` e
`compress/normal_map=1` no `draft_ox_v1_Image_2.jpg.import` (o mapa de normais).

Sem o GLB privado, a carroça usa o boi procedimental do pacote, com `push_warning` e `meta fallback`
(`{profile: draft_ox_v1, reason}`), e `Cart.ox_fallback` diz porquê.

## 4. Boi de tiro V1

- Modelo: Meshy (text-to-image nano-banana-pro em várias vistas → multi-image-to-3d texturado, PBR, 2k). 39 créditos
  (9 + 30), saldo 1021 → 982. Só gastos nos bovinos.
- Preparação (`tools/draft_ox/prep_ox.py`): costuras soldadas (a malha rasgava na marcha), garrote a 1,28 m,
  comprimento 2,27 m, LOD0 16 000 e LOD1 4 000 triângulos, argola do nariz dobrada para dentro (pedido
  do art-director), albedo a 0,88, superfície mate, cornos em marfim.
- Rig e animação (`tools/draft_ox/build_ox.py`): 31 ossos; pesos por calor; pé invertido com IK (dianteiras cadeia de
  3, traseiras de 2); `Walk` 1,0 s, sequência lateral, apoio 0,62, aceno da cabeça nos apoios dianteiros; `Idle` 8 s com
  respiração, troca de peso, traseira em descanso, cheirar o chão, sacudir a cabeça, cauda e orelhas.
- Deslize dos cascos em apoio: mediana 0,0 m/s nas quatro patas; máximo 0,131 (traseiras) e 0,137 m/s (dianteiras).
- Revisões: art-director e character-animation-specialist sobre renderizações Cycles; correções aplicadas listadas em
  `sentinel-assets/draft_ox_v1/MANIFEST.json`.

Reprodução: `bpyenv/bin/python tools/draft_ox/prep_ox.py -- ox_meshy.glb ox_prep.blend`, depois
`build_ox.py -- ox_prep.blend ox_rig.blend draft_ox_v1.glb build_report.json`. Copiar o GLB para
`character_integration/local/sentinel-assets/draft_ox_v1/runtime/` e importar no Godot.

## 5. Limitações conhecidas

- O boi é um modelo gerado e afinado, não esculpido à mão; a pelagem tem riscas finas da textura Meshy no ombro.
- A crista e o cachaço pesados leem-se mais como touro do que como boi castrado (art-director e technical-artist).
- A crista do pescoço não foi reduzida (abriria folga sob a canga); o modelo de partida é um touro inteiro, com bainha.
- Gado da Idade do Ferro ibérica seria provavelmente mais pequeno; mantive 1,28 m ao garrote pela escala da carroça.
- Sem IK dos cascos sobre o terreno: em rampas côncavas ou convexas os cascos dianteiros ou traseiros podem flutuar
  ou enterrar-se alguns centímetros (a inclinação mede-se do eixo a 2,5 m à frente).
- A escolta para e guarda a carroça quando vê inimigos a menos de 50 m (regra existente do `match.gd`).
- Câmara a atravessar árvores, não resolvida: a câmara de seguimento da captura da escaramuça 3v3 atravessa troncos a
  partir dos 8 s. O vídeo de revisão foi cortado aos 8 s, o que esconde o problema mas não o resolve. A câmara tática e a
  de terceira pessoa do jogo não foram verificadas perto de árvores.
- Os três soldados em falta não puderam ser testados em combate cruzado; o combate filmado é LH contra os corpos
  romanos em recurso.

## 6. Coordenação

- Astra (cenário): nenhuma alteração ao terreno, vegetação ou iluminação. A carroça lê `Terrain.height_at` e
  `Valley.road_z`; se o cenário mudar a estrada, a inclinação da carroça acompanha.
- Antigravity (CombatFeel): nenhum ficheiro de combate tocado; o núcleo CP5.1 passa (`combat_core` 58/0,
  `combat_cp51` 49/0).

## 7. Validação

PENDENTE_VALIDACAO

## 8. Capturas

PENDENTE_CAPTURAS
