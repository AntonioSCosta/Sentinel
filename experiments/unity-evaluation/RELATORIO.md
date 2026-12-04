# SENTINEL Unity Evaluation Lab V1

## Referência e hipótese

A M4.1F é a referência visual. A corrida descontraída desenhada em Godot apresentou uma média de 27,3° entre a lâmina e a direção de corrida, 54,3 cm de folga mínima ao chão e zero cruzamentos amostrados com o scutum a 95%. Estes valores pertencem à captura e às regressões da M4.1F. Articulação natural, direção da lâmina, pés plantados e transições exigem verificar a execução Unity. [Código e documentação da integração de personagens Godot](https://github.com/AntonioSCosta/Sentinel/blob/46fee9b4faee51299473ba4e98a7a1605024a2fd/experiments/godot-tribola/character_integration/README.md)

A hipótese é que o Humanoid, as máscaras, as transições e os constraints permitam partilhar clips e reduzir a lógica de pose por personagem. Um Avatar válido para o legionário demonstra mapeamento. A reutilização entre personagens exige testar o mesmo controller e os mesmos clips num segundo Avatar com proporções diferentes.

## Assets e versões

| Elemento | Reconciliação |
| --- | --- |
| Roman Heavy V2 Smooth Grip | SHA-256 `ce0f05b12d17bd6c445d4dbcbbd089bf85e94291309df34467216cd89f7c189b`, 17 816 triângulos, 28 ossos, 19 clips incorporados, três imagens PBR e dois morph targets |
| Scutum e gladius | GLB originais com pivôs medidos na M4.1F, 2 140 e 564 triângulos respetivamente. O scutum conserva a escala aprovada de 95% |
| Biblioteca recuperada | 12 entradas M2.2, nove com canais de osso extraídos a 60 Hz. A marcha vem do clip GLB `walking_2_inplace` |
| Ambiente | Sobreiros, carvalhos, granito, fetos, urze e imagens do chão da referência. O terreno do laboratório é de 72 × 72 m |
| Plataforma | Windows 10 22H2, i7-6700, NVIDIA GeForce GTX 1060 6 GB, driver 581.15 verificado no inventário inicial |
| Motor candidato | Unity 6.3 LTS `6000.3.29f1`, URP 17.3.0, Windows x64 Mono e D3D11 |
| Motor de referência | Godot 4.7.2, Forward+ e Vulkan no ensaio coletivo |

Os ficheiros binários de origem são preparados localmente. A cópia verifica a integridade antes do build e guarda os hashes em `Assets/Local/Provenance.json`. [Notas da versão Unity](https://unity.com/releases/editor/whats-new/6000.3.29f1) · [Compatibilidade Windows](https://docs.unity.com/en-us/engine/6000.3/manual/platform-specific/windows/requirements-and-compatibility)

## Comparação de desempenho

O cenário natural avalia renderização, integração e custo coletivo do laboratório. A comparação entre motores usa a arena plana `paired`, com paleta e configuração de sombras aproximadas, câmara fixa, seis populações e quatro ações. Os GLB, os sockets, as fontes das animações e a formação coincidem. Cada motor importa os materiais e executa as animações com as suas ferramentas. O ataque Godot transita para a guarda. A implementação Unity passa pelo estado de recuperação explícito e executa o Rig de escudo durante a guarda. Confirmar poses e área visível com capturas antes de atribuir divergências exclusivamente ao motor.

Os números comparáveis são FPS e percentis de frame time de builds Release, executados em série na GTX 1060. Registar o renderizador e os processos de fundo em cada medição. O custo de animação, tempo de CPU, contagem de primitivas e memória do alocador têm instrumentos diferentes por motor. A medida CPU do Godot cobre a renderização do viewport e a preparação do frame. O tempo CPU do Unity vem do Frame Timing Manager. Esses valores ajudam no diagnóstico dentro de cada motor. [RenderingServer Godot](https://docs.godotengine.org/en/stable/classes/class_renderingserver.html) · [Contadores do Profiler Unity](https://docs.unity.com/en-us/engine/6000.0/manual/analysis/profiler/counters-reference)

O perfil Unity `baseline` mantém os Animators em atualização. O perfil `culling` testa a política nativa `CullUpdateTransforms`. O cenário natural partilha os materiais dos elementos estáticos e pede GPU instancing quando o material o permite. A pele de cada soldado tem a sua atualização. LOD geométrico e animação a frequência reduzida ficam por medir. Os originais usam um único nível de geometria e a experiência mantém esses modelos aprovados.

## Pipeline e risco

| Eixo | Unity | Godot |
| --- | --- | --- |
| Rigging e postura | Avatar e clips gerados via Editor, Blend Tree, camada e máscara de tronco, IK de pés no estado e constraint do braço do escudo | Integração M4.1F partilha clips e tem correções próprias para escudo, ombros, cabeça e gladius |
| Exportação autónoma | Editor com resolução de pacotes, instalação e licença no ambiente, build por `-executeMethod` | Exportação de referência e templates locais já operacionais |
| Alteração de postura | Ajustes no controller, pesos e alvo IK podem ser reaproveitados se as poses passarem a revisão | As métricas M4.1F e os testes atuais dão uma referência para regressões |
| Licença | Unity Personal gratuito enquanto a entidade cumprir os termos aplicáveis e os limites financeiros | Motor MIT, com obrigação de reproduzir os avisos aplicáveis na distribuição |
| Migração | Exigiria validar outra personagem e portar, testar e rever as funcionalidades em produção, incluindo tática, IA, animação, UI e pipeline de assets | O trabalho existente e os testes podem continuar no motor atual |

O laboratório usa Unity CLI e a API de Editor por lote. A Unity também fornece o pacote Pipeline para controlar um Editor em execução. O build deste laboratório pode gerar a cena sem sessão gráfica nem um serviço de Editor em execução. A quantidade de código só deve ser comparada depois de as implementações entregarem os mesmos estados e passarem os mesmos critérios artísticos. [Execução do build Unity por CLI](https://docs.unity3d.com/6000.0/Manual/build-command-line.html) · [Pipeline Unity](https://docs.unity.com/en-us/unity-cli/unity-pipeline/unity-pipeline-package) · [Unity Personal](https://unity.com/products/unity-personal) · [Termos Unity](https://unity.com/legal/editor-terms-of-service/software) · [Licença Godot](https://godotengine.org/license/)

## Decisão

Manter Godot enquanto a execução Windows do Unity, a paridade visual e as duas rondas comparáveis ainda estiverem em validação. Uma vantagem reproduzível no p95/p99 nas populações relevantes, com clips reaproveitados num segundo Avatar e menos trabalho para alcançar a postura aprovada, justificaria voltar a avaliar o custo de migração.

[Preparação, exportação e controlos](README.md)
