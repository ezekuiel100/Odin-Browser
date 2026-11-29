# Coleta de memória JavaScript — 2026-11-29

O coletor rastreia objetos, strings, símbolos, programas e fontes nos pontos
seguros do host e entre passos do executor de frames. Loops de topo também
passam pelo executor, incluindo os que não chamam outras funções.

## Posse e alcance

Strings novas passam por `gc_track_string`, inclusive conversões de Headers,
URL e FormData e corpos recebidos por fetch. Antes, `web_str` criava cópias sem
registrar quem as liberaria; chaves normalizadas de Headers também podiam
apontar para memória temporária. As cópias agora têm posse definida pela VM.

O marcador indexa os intervalos das alocações. Uma substring viva preserva a
alocação que a contém, mesmo quando começa no meio dela. Chaves de propriedades,
descritores, ambientes, padrões, valores suspensos e comandos de canvas também
participam do rastreamento.

Uma função viva preserva sua AST, parâmetros, defaults e fonte de stack trace.
Quando nenhum nó do programa é alcançável, a AST é liberada e suas entradas no
cache do executor são removidas. Fontes só são liberadas quando nenhuma fatia
ou referência de stack trace depende delas. O mapa reverso de chaves de Symbol
é um índice fraco; propriedades vivas e intrínsecos mantêm a identidade dos
símbolos necessários. `Symbol.for` continua mantendo seu registro.

## Coleta durante execução

Entre passos, os frames expõem operandos, escopos, referências de atribuição,
argumentos, receptores, conclusões de `finally` e código vivo. O coletor também
considera a pressão de strings/fontes em bytes, com limiar mínimo de 4 MiB,
além do limiar por contagem de alocações.

Nativas e `eval` ainda podem guardar valores em variáveis locais de Odin.
Cada entrada do executor registra uma fronteira: alocações anteriores a ela
permanecem conservadoramente vivas até essa entrada retornar. Isso também vale
para reentrada por callbacks. Novos temporários do executor podem ser coletados.
Uma coleta conservadora solicita outra passagem no fim do turno do host, para
essas raízes não se acumularem entre tarefas. A compactação dos ambientes
invalida as marcas de reciclagem das chamadas ativas.

`vm_collect(vm, roots)` continua exigindo o host fora de execução. O host deve
passar como raízes os valores que guardar através de uma coleta, inclusive
strings. URLs já entregues por `vm_take_nav_request` mantêm o contrato anterior
de validade até a destruição da VM.

## Referências fracas e finalização

`WeakRef` possui alvo fraco em slots internos. Criar a referência ou chamar
`deref` conserva o alvo no conjunto de objetos mantidos até o checkpoint de
microtasks; acessos repetidos não duplicam o conjunto. Após o checkpoint, um
alvo inalcançável pode ser coletado e `deref` passa a devolver `undefined`.

`FinalizationRegistry` conserva fortemente o callback e os holdings, mas não
os alvos nem os tokens de cancelamento. `register` e `unregister` validam os
argumentos, e `unregister` remove todas as células associadas ao token.
O GC apenas limpa os alvos e agenda a limpeza. `vm_pump_timers` executa os
callbacks como tarefas posteriores do host, respeitando seu orçamento.
Exceções são reportadas e as células restantes ficam para outra tarefa.
Subclasses instalam seus slots no receptor derivado.

## Validação e medição

Os testes de `gc_memory_test.odin` cobrem strings e substrings, descritores,
closures/defaults/stack traces, descarte de ASTs e fontes, símbolos, loops
longos, reentrada por nativas, churn de `eval`, pressão em bytes, referências
fracas, tokens e callbacks de finalização. A checagem estrita considera tanto
vazamentos quanto liberações inválidas.

Passaram **2.360 testes de JS**, incluindo 18 regressões novas, com
`ODIN_TEST_FAIL_ON_BAD_MEMORY=true`: nenhum vazamento ou free inválido reportado.
`odin check .`, a checagem com `JSPROF`/`MEMBERPROBE` e os oito testes do runner
Test262 também passaram. O build completo `browser-memory.exe` passou um smoke
de coleta durante um loop, generator suspenso, WeakRef derivada e retomada de
`await`.

Na mesma amostra de **21.056 variantes** do upstream
`2a1ade303f72d3de80565c921d685222405c32ce`, o resultado passou de
**12.242 para 12.297 PASS**, de **8.432 para 8.379 FAIL** e de **42 para 40 ERROR**,
mantendo 340 SKIP. Foram **53 FAIL→PASS e zero PASS→FAIL**. As duas transições
ERROR→PASS são os casos já instáveis de `TypedArray.copyWithin` com detach;
não são consideradas correções comprovadas. Os quatro casos de ordem de
desestruturação que inicialmente regrediram voltaram a PASS após preservar a
chave sem coerção até a escrita.

A medição completa precede o último ajuste de receptor de subclasses fracas.
No binário de entrega, as 114 variantes de WeakRef/FinalizationRegistry foram
repetidas com os mesmos vereditos, e a regressão de subclasses passa na unidade.
Resultados, hashes e comparação estão em
[summary-memory-20261129.json](../tests/test262-measurements/summary-memory-20261129.json).

O gate completo encontrou **32 falhas em 1.204 testes de UI** nesta árvore.
O controle com a engine JS anterior e os mesmos fontes de UI/CSS reproduziu
as 32 falhas e as mesmas asserções. Os outros pacotes do gate passaram.

```powershell
C:/Odin/dist/odin.exe test src/js -define:ODIN_TEST_THREADS=1 -define:ODIN_TEST_FAIL_ON_BAD_MEMORY=true
C:/Odin/dist/odin.exe check .
C:/Odin/dist/odin.exe check src/js -no-entry-point -define:JSPROF=true -define:MEMBERPROBE=true
C:/Odin/dist/odin.exe build tools/memory-bench -o:speed -out:_local/builds/memory-bench.exe '-extra-linker-flags:/STACK:1073741824'
./_local/builds/memory-bench.exe objects 20000
./_local/builds/memory-bench.exe eval 5000
```

O benchmark usa o mesmo fonte e `-o:speed` nos dois builds, com cinco processos
novos por cenário e ordem alternada. A amostragem ocorre dentro da tarefa JS,
antes de ela devolver o controle. Medianas:

| Medida | Antes | Depois |
|---|---:|---:|
| Objetos retidos durante 20.000 iterações | 20.073 | 1.036 |
| Strings retidas nessa carga | 20.061 | 1.037 |
| Tempo dessa carga | 27,078 ms | 50,346 ms |
| ASTs retidas durante 5.000 evals | 5.001 | 992 |
| ASTs retidas após coleta do host | 5.001 | 0 |
| Tempo da carga de eval | 14,771 ms | 23,143 ms |

São cerca de 95% menos objetos retidos na primeira carga, com aumento de cerca
de 86% no tempo. O tempo de `eval` aumentou cerca de 57%. Essas cargas medem
retenção e custo de coleta; não medem memória privada total nem desempenho de
sites. Dados brutos e hashes ficam em
[memory-benchmark-20261129.json](../tests/test262-measurements/memory-benchmark-20261129.json).

## Limites

O GC continua stop-the-world. Built-ins longos que não retornam ao executor
adiam sua coleta; temporários nativos anteriores à fronteira são preservados
conservadoramente. Uma função viva conserva seu programa inteiro. Uma fatia
pequena pode conservar uma fonte grande. Caches de wrappers DOM e o registro
de módulos mantêm suas raízes existentes. A finalização depende de o host
continuar avançando tarefas e não acontece como efeito da destruição da VM.
