# SENTINEL · Centurião republicano V1
**Tribola, c. 147 a.C.** Candidato para apreciação visual. A cena isolada usa o rig de Tribola e mantém o jogo e a UnitFactory intactos.

![Frente, perfil e costas no Godot](art/turnaround.jpg)

[Grande plano](art/bust.jpg) · [Frente](art/front.jpg) · [Perfil](art/side.jpg) · [Costas](art/rear.jpg) · [Marcha](art/walk.jpg) · [Corrida](art/jog.jpg) · [LOD1](art/lod1.jpg) · [LOD2](art/lod2.jpg)

## Avaliar no PC

No pacote autónomo, extrair tudo e arrastar o executável do editor **Godot 4.7.2** para `Abrir.cmd`. Em alternativa, importar `project.godot` e premir F5. Na branch, abrir o projeto de Tribola, selecionar `centurion_v1/review.tscn` e premir **F6**. O atalho `centurion_v1/Review.cmd` abre diretamente a cena em Windows.

| Gesto ou tecla | Resultado |
| --- | --- |
| Arrastar / roda | Rodar e subir ou baixar a vista / aproximar |
| F, S, B | Frente, perfil e costas |
| Espaço / P / T | Mudar animação / pausa / rotação |
| 1, 2, 3 | LOD0, LOD1 e LOD2 |
| M, G, V | Manto e fíbula, capacete, penas |
| C / H | Comparar / ocultar interface |

![Legionário de Tribola, centurião V1 e vélite de Tribola no Godot](art/lineup.jpg)

Da esquerda para a direita veem-se o legionário original de Tribola, o candidato e o vélite original. Os dois comparadores são os perfis públicos de `Troops.make_man`. A biblioteca privada devolveu HTTP 403. Falta comparar diretamente com Roman Heavy V2 e Roman Light V1.1.

## Evidência e interpretação

[Políbio VI.23.12–15 e VI.24](https://penelope.uchicago.edu/Thayer/E/Roman/Texts/Polybius/6*.html#23) descreve três penas verticais púrpuras ou pretas, malha para os mais abastados e a escolha dos centuriões pelo mérito e pela firmeza. As penas são descritas para a infantaria em geral. Não identificam, por si sós, a patente.

O [exemplar Montefortino](https://commons.wikimedia.org/wiki/File:Montefortino_helmet,_prototype.jpg) orientou o perfil da calote e das proteções laterais. O [relevo do censo de Domício Enobarbo, Louvre Ma 975](https://commons.wikimedia.org/wiki/File:Altar_Domitius_Ahenobarbus_Louvre_n3bis.jpg) é uma referência republicana de cronologia discutida e posterior à data da cena. Nenhum destes objetos documenta um uniforme regulamentar de centurião em 147 a.C.

A idade aparente, a barba curta, o porte ereto, as penas encurtadas para leitura tática, o tom de garança, a fíbula e as duas listas no manto são decisões artísticas. A silhueta evita a crista transversal encarnada típica de muitas representações imperiais.

[Referência artística gerada com ImageGen](art/concept.png) · As imagens JPG são capturas diretas do Godot 4.7.2, Vulkan Mobile. O modelo tem proporções e rosto mais estilizados do que a ilustração.

## Verificação

| LOD | Triângulos no Godot | Ficheiro |
| --- | ---: | --- |
| 0 | 19 764 | [Centurion_LOD0.glb](models/Centurion_LOD0.glb) |
| 1 | 8 504 | [Centurion_LOD1.glb](models/Centurion_LOD1.glb) |
| 2 | 3 150 | [Centurion_LOD2.glb](models/Centurion_LOD2.glb) |

Os três GLB usam metros, pose T, 28 ossos `mixamorig:*`, até quatro influências por vértice, seis materiais e dez superfícies. A cena reutiliza materiais e permite selecionar o LOD manualmente. Os nomes de ossos passam a `mixamorig_*` no Godot. A cena liga explicitamente a cor dos vértices ao albedo e configura os quatro ciclos.

[Relatório com SHA-256 e paridade](validation.json) · Foram medidos dois ciclos a 60 Hz por animação em cada LOD, pesos, formas `Grip_Left` e `Grip_Right`, visibilidade das peças e comparação. A paridade Three.js r160 usa os 12 ossos do teste de referência, com amostras a cada 0,1 s. O maior passo angular da corrida desceu de 30,47° para 19,20° por amostra a 60 Hz.

**Ainda em avaliação.** A referência de desempenho é a GTX 1060 de 6 GB. As capturas usaram Mesa llvmpipe e não medem o desempenho nessa placa. A dobra do manto é animada por pesos e pode cruzar a malha em poses extremas. O processo de exportação glTF emite um aviso de amostragem de textura no material de pele partilhado. As imagens importadas foram inspecionadas no Godot.

A validação cobre a revisão artística e a locomoção. Faltam a calibração das pegas com o equipamento final, os estados de combate, a validação completa das transições, o contrato final para a UnitFactory, o restauro privado e a aprovação humana. O centurião não participa na batalha.

## Reproduzir a partir da branch

Executar em `experiments/godot-tribola` com Blender 4.3.2, Python 3, NumPy, SciPy, Pillow, Node.js 24 e Godot 4.7.2. O último comando cria o projeto autónomo. O ficheiro Blender inclui as texturas e a pose de apresentação ativa. Para experimentar outro movimento, trocar a faixa ativa no editor NLA.

```sh
python centurion_v1/source/tiles.py
blender -b --factory-startup -t 2 -P centurion_v1/source/centurion.py
blender -b --factory-startup -t 2 -P centurion_v1/source/centurion.py -- --save-source
godot --headless --path . --import
godot --headless --path . --fixed-fps 60 --script res://centurion_v1/validate.gd
python centurion_v1/source/verify.py
godot --path . res://centurion_v1/review.tscn
python centurion_v1/source/package.py Centurion-V1.zip
```

Para gerar capturas ou fotogramas do vídeo, acrescentar ao comando da cena `-- --capture=/diretorio/existente` ou `-- --reel=/diretorio/existente`. O vídeo usa 24 fotogramas por segundo. O pacote autónomo inclui a cena, os modelos e os comparadores. Os scripts de construção pertencem à branch.

**Proveniência.** Anatomia de partida e três movimentos de Quaternius, Universal Base Characters e Universal Animation Library (CC0), presentes no projeto. A pose de apresentação, o trabalho de rosto e vestuário, o equipamento e os materiais novos foram produzidos para esta versão em Blender e bpy. O retargeting adapta o conversor existente do projeto. Os comparadores e o kit de Tribola vêm dos ficheiros públicos. Nenhum recurso Meshy ou modelo privado foi incluído.
