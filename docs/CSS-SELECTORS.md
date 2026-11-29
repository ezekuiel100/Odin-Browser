# Seletores, validação e consultas — 10/11/2026

A validação compartilhada em src/css/selector_validation.odin verifica listas, combinadores, identificadores, grupos, atributos e pseudo-classes reconhecidas. querySelector(), querySelectorAll(), matches() e closest() lançam SyntaxError para a sintaxe rejeitada. Nas folhas, o parser conserva estruturas recuperadas para diagnóstico, mas marca toda a lista inválida como incapaz de casar. :is() e :where() descartam membros inválidos da lista interna; listas vazias não casam.

O matcher preserva a interseção entre várias chamadas de :is()/:where() e a união dentro de cada chamada. Identificadores e valores de atributo decodificam escapes simples e hexadecimais CSS. Separação de listas e leitura de grupos respeitam aspas e escapes. Atributos aceitam comparação ASCII insensível com i e sensível com s; os operadores compartilham essa lógica.

:scope usa o elemento consultado, ou o primeiro elemento do documento. O escopo se propaga por combinadores e argumentos de :is()/:not(). closest() preserva o escopo do elemento original ao subir. matches() e closest() funcionam em elementos desconectados. Consultas não retornam pseudo-elementos gerados; listas retornam elementos em ordem de documento, sem duplicatas.

selector(...) passa pela mesma validação e pelo parser real; CSS.supports() e @supports conservam o avaliador compartilhado. O scanner de condições agora respeita strings com parênteses, palavras and/or e escapes. An+B rejeita formas como n1, 2 n+1 e n+1 2.

## Verificação

- src/css/selector_validation_test.odin: casos positivos/negativos, operadores e flags, escapes Unicode e grupos com delimitadores entre aspas.
- src/ui/selector_query_test.odin: consultas JS, SyntaxError, escopo, elementos desconectados, grupos múltiplos e aninhados, pseudo-elementos e regras inválidas.
- test.ps1: todos os oito pacotes passaram (3.102 testes).
- Build otimizado instalado em browser.exe, com cópia anterior em _local/selectors/browser-before-install.exe.
- layout-golden.ps1: 20 PASS, 0 FAIL, sem alterar goldens.
- paint-check.ps1: 111 PASS, 0 FAIL, incluindo as suítes auxiliares.

## Limites

Esta etapa não completa Selectors Level 4 nem todas as consultas CSS. Permanecem fora namespaces, estados dinâmicos completos e propagação integral de :scope dentro de :has(). Algumas pseudo-classes conhecidas ainda conservam aproximações históricas. Comentários e nomes de pseudo-classes escapados não têm tokenização completa. As gramáticas de valores não foram ampliadas para todas as propriedades, e não houve expansão de media/container queries nesta etapa. O pacote JS isolado depende dos hooks instalados pela UI para validação e matching completos.

## Conjunção de pseudo-classes estruturais — 29/11/2026

Um composto preserva todas as ocorrências de first/last/only-child, first/last/only-of-type e nth-*, exigindo que todas casem. Por exemplo, `li:first-child:last-child` só casa um li que seja o único filho elemento. Repetir uma condição também conserva sua contribuição à especificidade.

Cada nth-child/nth-last-child mantém sua própria fórmula An+B e lista `of S`. Em `:nth-child(2 of .x):nth-child(1 of .y)`, a posição é calculada separadamente entre os irmãos .x e entre os irmãos .y; as listas não são unidas. Isso também vale dentro de :not(), :is(), :where() e :has(), e nas consultas querySelector(All), matches e closest.

A invalidação percorre todos os filtros estruturais, incluindo dependências relacionais de :has() em filtros posteriores. Regressões cobrem mudanças de classes, descendentes, ordem e remoção de irmãos, comparando estilo e geometria incrementais com reconstruções completas.

Testes: `src/css/nth_filter_test.odin`, `src/ui/selector_structural_test.odin`, `src/ui/style_invalidation_structure_test.odin` e `tests/reftest/structural-conjunction.html`. O teste de consultas e o reftest falham no código anterior; o reftest anterior apresenta 5% de pixels diferentes da referência.

Validação: os oito pacotes de `test.ps1` passaram, totalizando 3.866 testes (198 CSS, 1.201 UI, 2.342 JS, 81 HTML, 6 rede, 20 Brotli, 10 WOFF2 e 8 varfont). Os testes novos de posse dos filtros e invalidação passaram também com `ODIN_TEST_FAIL_ON_BAD_MEMORY=true`. O build otimizado passou nos 30 goldens, sem alterar referências, nas 111 verificações principais de pintura e nas suítes auxiliares. O novo reftest passou com zero pixels diferentes. WPT selecionado `selectors`, comparado entre os dois executáveis: 11 PASS / 1 FAIL / 0 ERROR em ambos; a única falha continua sendo `child-indexed-no-parent.html`, com os mesmos 628 pixels diferentes. O WPT completo não foi executado. Logs locais: `_local/scratch/css-structural-*.log`.

## Referências

- [Selectors Level 4: erros e listas](https://www.w3.org/TR/selectors-4/#invalid)
- [Selectors Level 4: atributos](https://www.w3.org/TR/selectors-4/#attribute-case)
- [DOM: consultas com escopo](https://dom.spec.whatwg.org/#scope-match-a-selectors-string)
