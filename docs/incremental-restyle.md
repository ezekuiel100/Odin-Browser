# Restyle incremental

`restyle_tab` compara snapshots locais do DOM e marca a subarvore alterada e
seus ancestrais. A cascata percorre os ancestrais para reconstruir o contexto de
heranca e variaveis; os demais ramos reutilizam os estilos computados. A deteccao
continua lendo o estado atual, inclusive escritas diretas em atributos.

Mudancas de fundo, opacidade e cursor podem atualizar caixas existentes. Outras
propriedades, texto inline sem caixa propria e mudancas estruturais reconstroem
os ramos afetados, reaproveitando subarvores intactas quando suas dependencias
permitem. Zoom, viewport, tema, fontes e folhas novas ainda reconstroem tudo.
Seletores relacionais com :has() comparam snapshots de casamento para invalidar
os sujeitos afetados e seus descendentes. Contadores continuam no caminho completo.
Container queries permitem invalidacao incremental quando suas medidas
estao estaveis; medidas novas ou alteradas invalidam mesmo sem mudanca no DOM.

As entradas intactas permanecem no mesmo mapa: apenas os valores substituidos
sao copiados para um snapshot temporario e liberados depois de atualizar as
caixas. A deteccao ainda percorre o DOM e a atualizacao de pintura percorre caixas.

A geometria do root tem cache compartilhado pelo loop de desenho e pelo flush
sincrono do CSSOM. Frames intactos e alteracoes apenas de pintura pulam
`layout_box` e `layout_absolutes`. Nova arvore, largura/altura do viewport e
entregas de imagens invalidam o cache; fontes novas ja provocam restyle completo.
Zoom, tema e viewport tambem passam pelo restyle no loop de desenho.
Scroll e animacoes visuais continuam sendo aplicados na pintura. Havendo
entradas no mapa de resize manual, a geometria e recalculada conservadoramente.
O cache do documento inteiro evita frames redundantes. A etapa de geometria
incremental descrita abaixo tambem reaproveita resultados de subarvores intactas.

## Validacao

`./test.ps1` executa todos os pacotes. As regressoes em
`src/ui/style_invalidation_test.odin` cobrem classes, atributos, variaveis,
pintura, estilos com recursos proprios, fallback relacional e estrutural.
Ha comparacao incremental/completa de propriedades computadas e geometria em
uma sequencia de mutacoes, incluindo flex e elementos absolutos, e verificacao
dos motivos de invalidacao do cache. Nao ha comparacao de pixels nessa suite.

Benchmark sintetico opcional, sem limite de tempo usado como assercao:

```powershell
C:/Odin/dist/odin.exe test src/ui -o:speed -define:ODIN_TEST_THREADS=1 -define:ODIN_TEST_NAMES=incremental_style_benchmark -define:BENCH_RESTYLE=true
```

Medicao local em 2026-11-11, 2.003 nos, alternando uma classe em 20 restyles por
modo: caminho completo 34,200 ms/restyle e 2.003 cascatas; incremental 16,986 ms
e 5 cascatas (2,01x). Mede apenas `restyle_tab`, sem pintura ou layout geometrico.
O caso sintetico nao representa um benchmark de navegacao em paginas reais.

Depois da atualizacao in-place (mesma maquina e comando), nova observacao:
completo 39,677 ms/restyle; incremental 1,362 ms, 5 cascatas (29,13x).
As rodadas variam; os numeros nao medem o cache de geometria nem paginas reais.

## Metadados de folhas e lotes de fontes

As dependencias de seletores e a presenca de container queries ficam em cache
por aba, junto das regras. A varredura de @font-face tambem ocorre apenas na
entrada de uma folha, inclusive quando as regras chegam prontas do worker.
`tab_drop_rules` invalida esses metadados; mudancas no CSSOM seguem esse caminho.

No navegador interativo, fontes prontas e novos tamanhos nativos compartilham
um lote de atlas. Se ainda houver downloads, o lote aguarda ate 50 ms a partir
da primeira fonte pronta, sem bloquear a thread. Ao terminar o ultimo download,
o lote pode sair antes do prazo. O rebuild continua invalidando estilos e layout
para preservar as metricas. Renderizacao offline continua promovendo imediatamente.
Isso reduz rebuilds quando os downloads chegam proximos; nao reduz o custo de
um rebuild isolado nem elimina os fallbacks completos de :has/container queries.
Ainda nao ha medicao comparativa desta alteracao no Reddit.

## Filtro de valores de atributos nos ancestrais

O filtro de ancestrais tambem registra pares nome/valor para seletores de
igualdade exata, como `[data-shadow-scope="42"] .item`. Antes, qualquer ancestral
com `data-shadow-scope` passava pelo filtro, mesmo com outro valor, e o matcher
precisava percorrer a cadeia para rejeitar a regra. Operadores parciais e
seletores com flag `i` continuam usando apenas o nome do atributo. Colisoes de
hash apenas deixam candidatos extras passarem; o matcher completo continua
sendo a autoridade sobre o casamento.

A medicao do Reddit em 2026-11-22 encontrou 20 restyles: um `Full_Env` e 19
`Full_CQ`. O filtro torna a cascata mais seletiva, mas nao elimina o fallback
completo de container queries. Os testes cobrem valores distintos, igualdade
sem diferenciar maiusculas, valor vazio, prefixos e combinadores de irmaos.

Em uma rodada sequencial com a versao final e a mesma pagina sintetica local
(24 componentes, 24 itens por componente e 64 regras por componente), foram
22 restyles por versao. O perfil da cascata caiu de 58,7 para 27,2 ms/restyle
(2,16x). Esses tempos incluem instrumentacao e nao representam aceleracao de
navegacao do Reddit. Arquivos locais da medicao: `_local/scoped-style-bench.html`,
`_local/scoped-before-final.log` e `_local/scoped-final.log`.

Na ultima carga real do Reddit, a versao final registrou 19 restyles (18 Full_CQ,
1 Full_Env), 497,6 ms de cascata e 618,4 ms de build_layout por restyle. A carga
anterior registrou 20 restyles, 760,7 ms e 675,9 ms, respectivamente. Conteudo,
rede e mutacoes diferem entre cargas; esses numeros sao observacoes, nao uma
comparacao controlada nem prova de um percentual de ganho no Reddit. Relatorios:
`_local/reddit-css-before.log` e `_local/reddit-css-final.log`.

## Invalidacao de container queries por medidas

A presenca de @container na folha nao forca mais a cascata completa por si so.
Cada aba guarda um fingerprint das dimensoes consultaveis dos seus conteineres,
incluindo a diferenca entre tamanho ainda desconhecido e tamanho ja medido.
Medidas iguais permitem o plano incremental normal. A primeira resolucao e
mudancas nos eixos consultaveis continuam usando Full_CQ; viewport, zoom, fontes e folhas
novas preservam suas invalidacoes completas. Medidas de outros documentos nao
entram no fingerprint da aba.

Uma mutacao em um irmao pode mudar a largura do conteiner sem mudar seus
atributos. O layout mede as dimensoes e as passadas seguintes resolvem novamente o
estilo ate estabilizar. O diagnostico --diagnose realiza o mesmo ciclo da interface.
Os testes comparam os estilos com uma cascata completa, incluindo containers
nomeados, mudanca de container-type/name, texto, insercao/remocao de filhos,
primeira medicao, limpeza das medidas e redimensionamento causado por irmaos.

A ampliacao de 26/11/2026 inclui altura, mudancas de fracao de pixel e selecao
conforme os eixos contidos. Uma mudanca apenas na altura de um container
inline-size horizontal nao exige Full_CQ. Sem container elegivel/medido a consulta
nao aplica a regra, sem usar o viewport como substituto. Consultas aninhadas podem
exigir mais de duas passadas; o ciclo tem teto de 32 e compara medidas finais,
ignorando os tamanhos provisorios do flex/grid. Detalhes e testes estao em
[CONTAINER-QUERIES.md](CONTAINER-QUERIES.md).

Medicao sintetica local em 2026-11-22, 700 ramos intactos e uma classe alternada
em um alvo: cascata 29,7 -> 3,1 ms/restyle; build_layout 6,9 -> 0,4 ms/restyle.
O caminho incremental recalculou 132 de 46.464 entradas acumuladas (0,3%).
A versao anterior fez 22 restyles, a nova 23, incluindo a passada de medicao.
Esses tempos incluem instrumentacao e nao sao um percentual de ganho no Reddit.
Arquivos locais: `_local/cq-invalidation-bench.html`,
`_local/cq-invalidation-before.log` e `_local/cq-invalidation-after.log`.

Na carga do Reddit observada, os 10 restyles foram classificados como Full_Env=1,
Full_Structure=5 e Full_Cross_Sel=4. A cascata completa ainda e necessaria pelos
seletores relacionais: remover o gatilho incondicional de CQ nao elimina esses
fallbacks. Conteudo e mutacoes variam entre cargas; a medicao nao e controlada.

## Invalidacao relacional de :has()

Cada aba ret?m os seletores que contem :has(), inclusive dentro de :not(),
:is(), :where() e filtros de :nth-child. Antes do planejamento, a UI carimba os
escopos de shadow DOM e registra o conjunto exato de pares (no, seletor) que
casam. O plano normal cuida de atributos, texto e estrutura; diferencas entre o
snapshot antigo e o novo marcam tambem os sujeitos relacionais e suas subarvores.
Ancestrais desses sujeitos continuam participando para reconstruir a heranca.
Sujeitos encaixados sao agrupados pela raiz mais alta, evitando marcar a mesma
subarvore varias vezes. Ponteiros removidos sao usados apenas como chaves.

Folhas novas e navegacao descartam os snapshots. Uma aba recebida do worker
sem snapshot ainda usa uma primeira cascata completa para estabelecer a base.
Contadores, fontes, ambiente e medidas de container queries preservam seus
fallbacks. A deteccao relacional ainda percorre o DOM e reavalia os seletores
relacionais; nao ha indice de dependencias por mutacao nesta etapa.

O parser tambem passa a preservar argumentos cujo alvo e apenas :has() dentro
de :not/:is/:where. Antes eles eram considerados nao avaliaveis e descartados,
por exemplo em `.card:not(:has(>.on))`. Os testes conferem esse parsing, a
cascata completa e a geometria em sequencias com descendentes, irmaos,
heranca, grupos funcionais, texto, insercao/remocao, movimentos e troca de folhas.

Em teste sintetico local de 700 cards, com 22 restyles por versao, o tempo TOTAL
de restyle (incluindo a comparacao relacional) caiu de 1.049 para 134 ms
(47,7 -> 6,1 ms/chamada, cerca de 7,8x). O caminho incremental recalculou
147 de 58.989 entradas acumuladas, cerca de 0,25%. Tempos incluem instrumentacao;
nao sao um percentual de ganho no Reddit. Arquivos locais:
`_local/has-invalidation-bench.html`, `_local/has-before.log`, `_local/has-final.log`.

Na carga real observada, 21 restyles foram classificados como Incremental=20 e
Full_Env=1. As chamadas incrementais recalcularam 54.435 de 103.376 nos acumulados
(52,7%). A reconstrucao global das caixas permaneceu cara (688,9 ms/chamada
nessa carga) e segue sendo um gargalo. Conteudo e mutacoes diferem entre cargas,
portanto a medicao real nao e uma comparacao controlada de tempo total.

Validacao com STYLECHECK=true: na execucao real do Reddit, 21 rodadas fizeram
101.815 comparacoes de estilos com a cascata completa, sem divergencias,
entradas ausentes ou entradas excedentes. O sintetico tambem passou pelo
oraculo. Logs locais: `_local/reddit-has-oracle.log` e
`_local/has-oracle-bench.log`. Suites: 1.116 testes de UI e 186 de CSS passaram.

## Reaproveitamento durante a construcao das caixas

Restyles incrementais podem transferir subarvores de caixas intactas para a
nova raiz. O indice aponta para os slots donos da arvore antiga: ao transferir
uma caixa, o slot e zerado e as entradas dos descendentes sao retiradas do
indice. A liberacao da arvore antiga nao libera os ramos transferidos. O estado
de scroll e os players de animacao desses ramos permanecem nas mesmas caixas;
os ramos reconstruidos seguem os mecanismos existentes de restauracao.

O indice verifica tanto nos DOM quanto a proveniencia de texto inline.
Ponteiros de nos removidos servem apenas como chaves. Imagens e marcadores de
lista nao sao reaproveitados diretamente, pois podem consultar irmaos fora da
sua subarvore. Um ramo shadow e reconstruido quando seu host esta sujo: slots
podem projetar nos de luz fora da ancestralidade DOM do proprio slot.

Caixas absolutas/fixas e ambos os caminhos de posse afetados pelo icamento
continuam sendo reconstruidos. O passe de posicionamento pode mover essas
caixas para outros pais e guardar ancoras externas; reter esses ramos produziria
caixas ausentes/duplicadas ou referencias a ancestrais antigos. Nos representados
por varias caixas e a raiz tambem seguem o caminho completo de construcao.

As caixas possuem copias das listas de transformacao, inclusive hover e stops
aninhados de animacao. Elas nao dependem da vida util do Computed que as criou.
Os testes liberam os estilos antes de avaliar a geometria/animacao e usam um
rastreador de memoria para tornar liberacoes duplicadas uma falha do teste.

Essa primeira etapa reduzia apenas a CONSTRUCAO da arvore. A etapa de geometria
incremental abaixo amplia o reaproveitamento para posicoes e tamanhos.
O perfil UIPROF informa caixas e subarvores transferidas.

O define LAYOUTCHECK=true habilita um oraculo opcional que constroi uma arvore
completa independente dos mesmos estilos e compara caixas anonimas, estrutura,
geometria e fragmentos inline. Na execucao do Reddit validada, foram 16 rodadas,
12.386 caixas comparadas e zero divergencias. Os testes de UI passaram (1.122),
e seis estados de uma fixture com flex, inline-block, absolutos e pseudo-elementos
produziram pixels identicos entre reaproveitamento e reconstrucao completa.
Logs/probe locais: `_local/reddit-layout-oracle-3.log`,
`_local/layout-reuse-complete-tests.log` e `_local/layout_reuse_probe/main.odin`.

Medicao final sintetica (700 ramos estaveis, 22 restyles): a fase de construcao
caiu de 10,6 para 2,3 ms/chamada (cerca de 4,6x), e o tempo total de restyle de
366 para 194 ms. Foram transferidas 44.100 caixas em 14.700 subarvores acumuladas.
Os tempos incluem instrumentacao. Arquivos locais: `_local/layout-before.log`
e `_local/layout-final-bench.log`.

Na ultima carga real do Reddit, 27 restyles transferiram 9.243 caixas em 1.567
subarvores acumuladas. A fase de construcao ainda custou 779,5 ms/chamada nessa
carga. Conteudo, mutacoes e carga da maquina variam; nao ha ganho de tempo total
comprovado no Reddit a partir dessas cargas distintas. A melhoria controlada
e a validacao de geometria nao eliminam os caminhos conservadores nem o custo
do calculo global de posicoes. Log local: `_local/reddit-layout-final.log`.

## Layout geometrico incremental — 27/11/2026

Uma subarvore transferida pelo construtor incremental tambem pode preservar o
resultado do layout. `ensure_tab_geometry` habilita esse caminho somente quando
a arvore antiga ja tinha geometria valida e o ambiente permanece igual. Caixas
novas ou reconstruidas executam o algoritmo normal; os ancestrais continuam
recalculando o fluxo e as restricoes fornecidas aos filhos.

Cada caixa guarda um memo por valor, sem ponteiros para estilos ou memoria
temporaria. A chave compara diretamente largura disponivel, largura/altura
impostas, altura do bloco contenedor, limites resolvidos pelo pai, margens,
padding e bordas. Tambem confere o tamanho e a origem de conteudo atuais:
um pai pode ter alterado a altura de um filho depois da chamada, como no
stretch de Flex. Restricoes diferentes exigem layout; resultados iguais podem
ser reposicionados por translacao da subarvore, preservando fragmentos inline.
Flex/Grid intactos podem ser reaproveitados como unidades; mudancas nas suas
restricoes continuam refluindo os descendentes.

Reposicionar um resultado exige geometria integral no eixo movido, sem calculos
de texto/baseline e com coordenadas limitadas para somas exatas em f32. Mudancas
de origem fracionarias ou fora desses limites executam o layout normal: somar
deltas repetidamente pode divergir de um calculo novo. Resultados que permanecem
na mesma origem continuam reutilizaveis mesmo com medidas fracionarias. Ha uma
regressao de reposicionamento nos dois eixos que exige igualdade exata, sem
afrouxar a tolerancia do oraculo para esconder arredondamentos.

O ambiente inclui viewport, zoom, tema e a revisao de recursos/imagens. Fontes e
folhas novas continuam usando o restyle completo, que produz caixas novas.
Resize manual desabilita os hits enquanto o mapa de tamanhos estiver ativo.
Alteracoes apenas de pintura e frames intactos continuam pulando todo o layout.
O flush sincrono do CSSOM usa o mesmo mecanismo.

Medicoes intrinsecas podem restaurar palavras anteriormente divididas em
fragmentos. Esses caminhos invalidam o memo antes de medir, impedindo que um hit
reutilize fragmentos modificados. Posicionamento absoluto/fixo e icamento sempre
executam seu passe completo; esse passe nao grava memos de fluxo normal.
Subgrid, multicolunas, floats, escrita vertical, motion paths e containers de
consulta mantem o calculo conservador nas subarvores que dependem desses
contextos. Irmaos independentes ainda podem obter hits.

Tabelas e seus descendentes tambem sao reconstruidos no construtor: o algoritmo
de `border-collapse` altera bordas de celulas, e medir novamente uma celula
retida usaria o modelo ja colapsado. Uma regressao compara essa reconstrucao
com uma arvore independente completa.

Caixas com min/max-height percentuais tambem sao reconstruidas: os valores
resolvidos e suas flags sao mutados durante o layout. Reutilizar o modelo
resolvido numa nova medicao intrinseca pode aumentar indevidamente o piso de
uma linha do Grid. A regressao redimensiona um Grid por um irmao flexivel e
confere sucessivas idas/voltas; antes da guarda uma linha de 20px ficava em 50px.
Os ancestrais desse contexto sao reconstruidos, preservando o reaproveitamento
dos ramos independentes.

`Geometry_Stats` registra chamadas solicitadas, corpos de layout executados,
hits de subarvores e caixas contidas nos resultados reaproveitados. O perfil
`UIPROF=true` imprime esses contadores em `[uiprof/GEOMETRY]`. O define
`GEOMETRY_REUSE=false` desliga somente os hits de geometria para comparacoes
controladas, preservando o construtor e o cache do documento.

Regressoes: `src/ui/geometry_incremental_test.odin`. Os dois testes iniciais
de reaproveitamento falharam antes da implementacao: 903 chamadas em uma arvore
de 300 ramos e 14 chamadas no ramo com Flex/Grid/inline. Os testes comparam
caixas, fragmentos, limites de scroll, sticky, imagens e ancoras com uma arvore
completa independente. Incluem alteracoes de restricoes, texto, estrutura,
movimento/remocao de nos, mutacoes agrupadas, resize e flush do CSSOM.

O harness `./geometry-check.ps1` compila `tools/geometry-probe`, aplica 16 estados
com fontes reais e compara geometria com arvores independentes. Depois compara
PNGs deterministas dos modos incremental/completo, sem tolerancia de pixels.
O teste tambem exige hits reais e pelo menos oito mudancas visiveis, evitando
uma comparacao que passe sem executar o caminho incremental.

Benchmark opcional da fase de geometria, sem assercoes de tempo:

```powershell
C:/Odin/dist/odin.exe test src/ui -o:speed -define:ODIN_TEST_THREADS=1 -define:ODIN_TEST_TRACK_MEMORY=false -define:BENCH_GEOMETRY=true -define:ODIN_TEST_NAMES=ui.geometry_incremental_benchmark
```

O benchmark alterna 22 mutacoes em 700 ramos de Grid, com e sem translacao dos
irmaos. O modo de controle usa o mesmo construtor e forca o calculo geometrico
completo. Nao mede restyle, construcao, pintura ou navegacao em sites reais.
O planejamento de estilos e o indice de transferencia ainda percorrem arvores;
o fluxo visita ancestrais e raizes de ramos intactos, e reposicionar um ramo com
coordenadas absolutas ainda percorre seus descendentes. Esta etapa nao e um
indice geral de dependencias geometricas nem elimina todos os percursos O(n).

Medicao sintetica local: mediana de tres rodadas, build otimizado e rastreamento
de memoria desligado; tempos somados de 22 passadas por cenario:

| Cenario | Geometria completa | Incremental | Razao |
|---|---:|---:|---:|
| Irmaos sem deslocamento | 40,897 ms | 11,386 ms | 3,59x |
| Irmaos transladados | 44,269 ms | 11,575 ms | 3,82x |

Foram 92.466 execucoes de corpos de layout no controle e 66 no incremental
(4.203 e 3 por passada), com 15.400 hits acumulados por cenario. A diferenca de
tempo e bem menor que a reducao de corpos executados: ainda ha varreduras e
translacoes. Logs: `_local/geometry-benchmark-{1,2,3}.log` e
`_local/geometry-benchmark-results.json`. Esses numeros nao medem o tempo total
de restyle ou navegacao e podem variar entre maquinas/rodadas.

Validacao final: 3.863 testes passaram nos oito pacotes (197 CSS, 1.199 UI,
2.342 JS, 81 HTML, 6 rede, 20 Brotli, 10 WOFF2 e 8 varfont). O arquivo novo
contem 17 regressoes e um benchmark opcional; os testes novos passaram com
`ODIN_TEST_FAIL_ON_BAD_MEMORY=true`. Os 30 goldens passaram sem atualizar
referencias e o harness de pintura passou nas 111 verificacoes.

O `geometry-check.ps1` confirmou 16 estados com fontes reais: geometria exata
contra arvores completas independentes, PNGs identicos entre os dois modos e
15 mudancas visiveis. Houve 48 hits reais no modo incremental; viewport e
entregas de recursos mantiveram seus passes completos. O WPT nao foi repetido
nesta etapa. Logs finais: `_local/geometry-release-*`,
`_local/geometry-numeric-tests.log` e `_local/geometry-check/{incremental,full}.log`.
O executavel anterior foi preservado em
`_local/builds/browser-before-geometry-20261127.exe`.

## Dependencias de seletores e interacao - 08/12/2026

O restyle de hover, active, focus, focus-visible e focus-within agora usa o
plano incremental. A aba indexa os seletores com esses estados ou com :has(),
inclusive em :not/:is/:where e filtros de :nth-child. Cada avaliacao registra
as leituras feitas pelo matcher real, tanto nos resultados positivos quanto
nos negativos. O indice reverso relaciona o no consultado aos sujeitos que
precisam ser reavaliados quando aquela leitura muda.

Leituras do DOM e de interacao sao distintas. Alterar apenas hover nao acorda
um seletor que consultou somente atributos ou a estrutura de um ancestral.
As cadeias atuais de hover/active/focus produzem as mascaras de estado; elas
sao comparadas com o estado salvo, inclusive quando um alvo focado muda de pai.
As dependencias sao renovadas apos cada avaliacao: se :has() parou na primeira
correspondencia, a remocao dessa testemunha faz o matcher consultar os demais
candidatos e atualizar o indice. Leituras de :empty, texto de dir=auto usado por :dir(),
irmaos, posicoes estruturais e escopos de shadow DOM tambem sao registradas.

Apenas mudancas no resultado de um seletor marcam seu sujeito e descendentes;
os ancestrais continuam reconstruindo as variaveis herdadas. O plano normal
continua detectando atributos, texto, estrutura e novos nos. Nos removidos sao
somente chaves durante a limpeza; nenhuma referencia antiga e dereferenciada.
Folhas novas/navegacao liberam o indice. Abas recebidas do worker sem uma base
fazem o primeiro restyle completo. Fontes, viewport/zoom, contadores e mudancas
nas medidas de container queries mantem os fallbacks existentes.

O grafo tem limite de 262.144 arestas por aba (define
SELECTOR_DEPENDENCY_LIMIT). Se o limite for excedido, a aba libera o grafo e
volta a comparar snapshots exatos dos seletores observados ate a troca de
folhas. Assim, seletores de escopo muito amplo nao retem um grafo quadratico.
Esse fallback inclui os estados de interacao atuais, nao um estado estatico.
O limite controla as arestas do grafo; o snapshot de correspondencias ainda
pode crescer com o produto entre sujeitos e seletores que realmente casam.

O fingerprint e o planejamento ainda percorrem a arvore para detectar escritas
diretas em mapas de atributos. Esta etapa reduz avaliacoes de seletores e cascatas;
nao elimina todo trabalho O(n). Dependencias globais de irmaos/nth-of na folha
ainda podem ampliar o plano normal para o pai. Uma regra que muda o estilo de
body/html ou heranca de muitos descendentes ainda exige esses descendentes.
Nao ha ganho percentual de navegacao em sites reais medido nesta etapa.

Diagnosticos: Tab.restyle_selector_checks conta as avaliacoes efetivas por
chamada, incluindo snapshots de fallback. UIPROF=true imprime os totais em
[uiprof/SELECTORS]. No caminho indexado, uma chamada sem mudancas faz zero avaliacoes; interacao nao
referenciada pela folha tambem preserva estilos e caixas.

Regressoes em src/ui/style_invalidation_structure_test.odin comparam estilos
e geometria com cascatas completas independentes a cada estado. O caso com
200 cards intactos exige no maximo seis avaliacoes ao alternar uma classe e
menos de 12 cascatas; nao usa limites de tempo como assercao. Os testes tambem
cobrem pseudo-elementos, heranca, estados combinados, nth-of, movimento/remocao
do foco, mudanca de testemunha, texto/direcionalidade, troca de escopo shadow,
limite de memoria e descarte do indice ao trocar a folha.

Validacao final desta etapa: 3.984 testes passaram (210 CSS, 1.281 UI, 2.367 JS,
81 HTML, 6 rede, 20 Brotli, 10 WOFF2 e 9 varfont). As nove regressoes novas
passaram com ODIN_TEST_FAIL_ON_BAD_MEMORY=true; as oito do indice tambem foram
exercitadas com otimizacao -o:speed. O build otimizado passou nos 32 goldens
de layout, sem atualizar referencias, e nas 113 verificacoes do paint-check.
odin check e git diff --check passaram. O WPT completo e a interface manual
nao foram executados nesta etapa. Logs locais: _local/selector-tests-final.log,
_local/selector-memory-final.log, _local/selector-memory-release.log,
_local/selector-goldens-release.log e _local/selector-paint-release.log.
