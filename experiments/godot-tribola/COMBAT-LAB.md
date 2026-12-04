# SENTINEL Combat Lab V1

Primeiro duelo jogável 1 contra 1 em Godot 4.7.2 para Windows x64. O jogador controla o lusitano contra um legionário controlado pela IA. O executável de entrega abre diretamente no duelo.

No editor, abre e executa a cena `res://scenes/combat_lab.tscn`. A entrada principal do projeto continua a abrir Tribola.

## Controlos

| Entrada | Ação |
| --- | --- |
| WASD | Mover em relação à câmara |
| Shift | Correr, com consumo de resistência |
| Rato | Rodar a câmara e orientar a espada e o escudo |
| Botão esquerdo | Atacar. Manter premido para carregar e soltar para golpear. A carga máxima dispara automaticamente. |
| Botão direito | Manter a guarda. Vira-te para o adversário para bloquear. |
| R | Repetir depois de vitória ou derrota |
| Esc | Sair |

O painel apresenta a vida dos dois combatentes, a resistência do jogador e o desfecho do duelo.

## Implementação

- CombatLab liga a cena, a câmara e os controlos de `ThirdPerson` aos controladores existentes. LabSim usa o acumulador de Match a 60 Hz. O laboratório é o único a avançar a simulação em jogo.
- PlayerController usa `_wind_t` e `_wind_rate` nas fases de preparação, golpe e recuperação. A animação acompanha estas fases. A simulação não lê o cursor do `AnimationPlayer` para resolver dano ou concluir a recuperação.
- A espada aplica alcance e arco frontal. Cada alvo só pode entrar uma vez no conjunto `_hit` por golpe. A guarda verifica o ângulo do atacante e desconta resistência. A resistência também diminui com corrida, ataques e carga, e regenera após uma pausa.
- Agent mantém o comportamento de animação da base de Tribola. A IA usa o mesmo fluxo de Agent e AIController, incluindo a aproximação, o aviso de ataque e a troca de lança ou pilum por espada ao fechar distância.
- LabSim termina quando um dos lados deixa de ter um combatente em campo. Os eventos de ataque, dano, guarda, recuperação e morte recolhidos pelo laboratório destinam-se a diagnóstico. O estado da simulação é a referência para decisões de combate.

## Integração futura das animações M4.1F e M4.2

1. Ligar a apresentação do legionário M4.1F e dos lutadores lusitanos M4.2 aos estados de locomoção, guarda, preparação, golpe, recuperação, impacto e morte. Reutilizar os misturadores e as ligações dos equipamentos aprovados, incluindo scutum e gladius no romano, caetra e falcata ou lança no lusitano.
2. Medir a pose de guarda, o início do contacto visual e o fim da recuperação em cada clip retargetizado. Registar esses tempos como dados de apresentação e verificar o alinhamento com as janelas fixas da simulação. A carga deve manter a pose de preparação e retomar com o mesmo relógio de combate.
3. Tratar os marcadores de clip como gatilhos audiovisuais. Manter dano, guarda, resistência e o conjunto de alvos atingidos na simulação. Repetir os checks headless com reprodução parada e taxas de fotogramas distintas.
4. Validar visualmente o gladius durante a corrida M4.1F, os apoios e as pegas M4.2, e o alinhamento da ponta no thrust da lança. A integração de um ataque funcional de lança exigirá uma decisão de alcance, arco e janelas própria e testes específicos.

## Validação

A partir de `experiments/godot-tribola`, após importar com Godot 4.7.2:

~~~powershell
godot --headless --path . -s res://scripts/combat_lab_test.gd
godot --headless --path . --fixed-fps 60 -- "--t22check=C:/Temp/sentinel-t22"
~~~

O segundo comando executa a suíte existente no ponto de entrada normal de Tribola. Consultar a contagem final e verificar os resultados em `t22.json`, dado que a suíte termina com código zero mesmo que haja um check falhado.

A validação da entrega obteve 14/14 checks no duelo e 36/36 na suíte Tribola T2.2. A suíte de Tribola emitiu avisos de libertação de recursos no encerramento. O executável Windows foi iniciado e gravado em Forward+.

## Exportação

Numa cópia de `experiments/godot-tribola`, alterar `run/main_scene` em `project.godot` para `res://scenes/combat_lab.tscn`. Usar o preset Windows Desktop com PCK incorporado e sem o wrapper de consola. O modelo de exportação Windows deve corresponder ao Godot 4.7.2.

~~~powershell
godot --headless --path . --import
godot --headless --path . --export-release "Windows Desktop" "C:/Temp/SENTINEL-Combat-Lab-V1.exe"
~~~

## Limitações

- Duelo fixo entre dois combatentes provisórios. A lança ou o pilum é pousado ao entrar em combate de espada. O duelo V1 usa golpes de espada.
- Alcance e arco aproximam o contacto da lâmina. Os efeitos, os rigues e as animações ainda são os do protótipo.
- O controlo é por rato e teclado. O painel está em inglês e o executável usa o renderizador Forward+ de Tribola.
