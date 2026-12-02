# Integração do kit militar de Tribola

Documento de integração para quem for usar os GLB no Tribola ou noutro
runtime. O manifesto [`kit_manifest.json`](kit_manifest.json) é a fonte de
verdade para tamanhos, triângulos, LODs e sockets.

## 1. Convenções

- **1 unidade = 1 metro**.
- **Y para cima, +Z para a frente** (convenção glTF).
- Armas: origem no **punho**, geometria ao longo de **+Z**. O punho coincide
  com a origem do GLB; não é preciso deslocar a malha.
- Escudos: origem no **centro do punho**, tábua no plano **XY**, face para
  **+Z**. O eixo +Z local aponta para fora do escudo.
- Elmo: origem no **centro do osso Head**; a cúpula sobe em **+Y**. O
  montefortino já está escalado na geometria.
- O corpo de referência do demo é o `SuperHero_Male` dos Quaternius, com
  esqueleto humanoide (Mixamo-like): `hand_r`, `hand_l`, `Head`, etc.

## 2. Ligação por osso

### Armas — `hand_r`

As quatro armas (falcata, gladius, pilum, lança) foram modeladas para entrar
na mão direita **sem rotação nem translação adicional**. Basta criar um
attachment no osso `hand_r` com transform identidade e adicionar o GLB como
filho.

```gdscript
# Godot 4
var att := BoneAttachment3D.new()
att.bone_name = "hand_r"
skeleton.add_child(att)
var weapon := (load("res://models/gladius.glb") as PackedScene).instantiate()
att.add_child(weapon)
weapon.transform = Transform3D.IDENTITY
```

No Three.js:

```js
const hand = skeleton.getBoneByName('hand_r');
hand.add(gladius);
gladius.position.set(0, 0, 0);
gladius.quaternion.identity();
```

Só deve estar **uma arma visível por mão**. O demo esconde as outras três com
`visible = false`, em vez de as remover, para trocar de arma sem recarregar a
cena.

### Escudos — `hand_l`

Os escudos são maiores do que a mão e precisam de um offset para ficarem à
frente do torso sem tapar o elmo. A calibração foi feita na pose
**`Idle_Shield`, frame 1**, que é a pose de referência do Tribola para o braço
esquerdo.

O offset é expresso em **espaço do modelo**, não em espaço local do osso:

| Escudo | Offset de modelo (m) |
|---|---|
| Caetra | `(-0,08, -0,16, 0,08)` |
| Scutum | `(-0,30, -0,16, 0,13)` |

O transform do nó do escudo é:

```text
basis  = inverse(hand_l global basis at calibration)
origin = basis * model_offset
```

Em Godot:

```gdscript
func hand_local(offset: Vector3) -> Transform3D:
    var hb := skeleton.find_bone("hand_l")
    var hg := skeleton.get_bone_global_pose(hb)
    return Transform3D(hg.basis.inverse(), hg.basis.inverse() * offset)

var shield := (load("res://models/scutum.glb") as PackedScene).instantiate()
var att := BoneAttachment3D.new()
att.bone_name = "hand_l"
skeleton.add_child(att)
att.add_child(shield)
shield.transform = hand_local(Vector3(-0.30, -0.16, 0.13))
```

Em Three.js:

```js
const hand = skeleton.getBoneByName('hand_l');
const q = new THREE.Quaternion();
hand.getWorldQuaternion(q).invert();

const shield = scutum;
hand.add(shield);
shield.quaternion.copy(q);

// offset em espaço do modelo; q é a base inversa da mão
const offsetLocal = new THREE.Vector3(-0.30, -0.16, 0.13).applyQuaternion(q);
shield.position.copy(offsetLocal);
```

Este cálculo faz com que a face +Z do escudo fique alinhada com a frente do
mundo **na pose de calibração**. A posição é local ao `hand_l`; não somes a
posição mundial da mão ao `position` do escudo, porque o pai já a aplica. Se o
te rig usar outra pose de idle para o braço esquerdo, recalibra o offset nessa
pose; não reutilizes os valores às cegas.

### Elmo — `Head`

```gdscript
var att := BoneAttachment3D.new()
att.bone_name = "Head"
skeleton.add_child(att)
att.add_child(helmet)
helmet.transform = Transform3D(Basis(), Vector3(0, 0.02, 0))
```

O montefortino é usado apenas pelo romano no demo. O lusitano não tem elmo.

## 3. Animação

O demo usa três clips da Universal Animation Library:

| Modo | Clip no glTF | Nome depois do import Godot |
|---|---|---|
| Idle | `Idle_Shield_Loop` | `shield/Idle_Shield` |
| Walk | `Walk` | `Walk` |
| Ataque | `Sword_Attack` | `Sword_Attack` |

O Godot remove o sufixo `_Loop` e agrupa o clip na biblioteca `shield`. Confirma
os nomes com `AnimationPlayer.get_animation_list()` no teu projeto.

Para manter o escudo estável durante `Walk` e `Sword_Attack`, o demo usa um
segundo `AnimationPlayer` filtrado para os ossos do braço esquerdo
(`clavicle_l`, `upperarm_l`, `lowerarm_l`, `hand_l`) e reproduz
`Idle_Shield` nessa camada. Isto é uma **decisão artística da demo**, não uma
obrigação do kit. Se quiseres que o escudo acompanhe o clip de walk/ataque,
remove essa camada.

O ataque roda o torso; por isso o self-test mede o alinhamento da face do
escudo com `abs(dot)` no clip `Sword_Attack`. Nos outros clips mede o dot
direto. Isto evita classificar como falha uma rotação de torso legítima.

## 4. LOD

| Peça | LOD0 | LOD1 | Política |
|---|---|---|---|
| Caetra | 1112 tris | 544 tris | trocar por distância |
| Scutum | 1184 tris | 616 tris | trocar por distância |
| Montefortino | 584 tris | 432 tris | trocar por distância |
| Falcata, gladius, pilum, lança | um único LOD | — | não criar LOD extra sem ganho |

Os LOD1 mantêm o **mesmo AABB** e os mesmos pontos de ligação; só mudam as
contagens de segmentos. O self-test verifica a diferença de silhueta com
tolerância inferior a 2%. Para evitar popping, faz a troca com heurística de
distância + heurística de tempo (histerese), em vez de trocar num único
limiar. O demo usa sempre LOD0.

## 5. Materiais e texturas

Os GLB têm materiais PBR com texturas embutidas (base color e normal; a
rugosidade é um valor de material). As PNG em `textures/` são a fonte
reproduzível; não é necessário carregá-las à parte se usares o GLB.

Paleta:

- Bronze e bronze escuro para elmo, umbo, guardas e botões.
- Ferro/aço para lâminas e pontas.
- Madeira de freixo para hastes; madeira escura para o scutum.
- Couro e couro claro para punhos, tiras e forro.
- Vermelho romano e ocre lusitano para as faces dos escudos.
- Pluma para o topo do montefortino.

As texturas dos escudos são pintadas proceduralmente; não substituem uma
investigação histórica de padrões regionais.

## 6. Checklist de integração

- [ ] Importar o GLB com escala 1 e eixos Y-up.
- [ ] Ligar as armas a `hand_r` com transform identidade.
- [ ] Ligar o escudo a `hand_l` com o offset de calibração e a base inversa.
- [ ] Ligar o elmo a `Head` com `(0, 0,02, 0)`.
- [ ] Confirmar que só uma arma está visível por mão.
- [ ] Confirmar que o escudo não intersecta o torso nem tapa o elmo na pose
      de idle escolhida.
- [ ] Confirmar que o elmo assenta na cabeça em idle, walk e ataque.
- [ ] Se usares LOD1, configurar histerese de distância e verificar popping
      em idle e walk.
- [ ] Verificar o comprimento das hastes (lança 2,30 m; pilum 1,675 m) contra
      a escala do personagem e o espaço de combate.

## 7. O que não está incluído

- Proteções opcionais (grevas, braçais, cota, etc.).
- Variantes de escudo por região ou época.
- LODs para armas pequenas.
- Túnica, saia, cinto, cabelo e barba: são demo, não kit.
- Rig próprio ou animações próprias: o kit é compatível com o rig humanoide
  usado no demo, mas não traz esqueleto.

## 8. Ficheiros de referência

- Manifesto: [`kit_manifest.json`](kit_manifest.json)
- Demo e capturas: [`experiments/tribola-military-kit`](../../experiments/tribola-military-kit)
- Build: [`tools/tribola-kit`](../../tools/tribola-kit)
