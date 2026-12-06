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


## Estados dinâmicos e nesting

A cascata preserva a conjunção de `:hover`, `:active`, `:focus`, `:focus-visible` e `:focus-within`. Hover, ativação e foco podem pertencer a elementos distintos. Hover/active alcançam ancestrais; focus exige o próprio elemento; focus-within inclui descendentes; focus-visible consulta a indicação de foco separadamente. Os argumentos funcionais de `:is`, `:where`, `:not`, `:has` e filtros `nth-child(... of S)` recebem o mesmo contexto. Nesting com pais dinâmicos usa o agrupamento `:is()` e a especificidade máxima da lista de pais.

Na interface, o hit test da pintura alimenta o estado por aba, inclusive a proveniência de trechos inline, com clipping e transformação pelo caminho `x_mouse_rect`. Mudanças de estado passam pela cascata normal, permitindo alterações de layout, herança e pseudo-elementos, não somente deltas de cor. O caminho estático conserva a simulação histórica de hover para os renderizadores sem interação ao vivo. IDs de widgets de texto usam o nó DOM; buffers e checkbox states são preservados nas reconstruções de layout.

`focus()`, `blur()` e `document.activeElement` mantêm o foco na VM. Durante a execução JS do frame interativo, leituras de estilo e geometria podem sincronizar foco e cascata. O callback resolve aba e navegação por identidade, em vez de guardar ponteiros para entradas de arrays realocáveis, e é desligado ao trocar/limpar a fonte CSSOM. A publicação durante o próprio flush conserva o callback e bloqueia recursão.

Regressões: `interaction_states_test.odin` no CSS; `js_focus_test.odin` no JS; `selector_interaction_test.odin`, `interaction_runtime_test.odin` e `interaction_cssom_test.odin` na UI. Incluem combinações de estados, ancestrais, grupos funcionais, especificidade de nesting, foco síncrono, identidade de abas e proveniência inline.

### Limites desta etapa

- Mudanças de interação ainda usam recálculo completo de estilos/layout; invalidação seletiva por dependência de estado fica para uma etapa de performance.
- `:focus-visible` usa uma heurística de ponteiro/teclado e controles editáveis, não uma implementação integral das heurísticas dos navegadores.
- Tab/Shift+Tab seguem ordem DOM; valores positivos de tabindex ainda não são ordenados.
- O foco DOM não dispara focus/blur/focusin/focusout, não implementa scroll automático e conserva limites de elegibilidade/visibilidade de controles.
- O contexto dinâmico foi integrado à cascata da interface, não às consultas JS `matches/querySelector` nem ao fluxo de renderização headless. Esses caminhos não devem ser usados como prova de interação completa.
- Não há alegação de conformidade integral de estados em shadow DOM, ativação por teclado ou formulários. Os seletores de estado de formulário (`:disabled`, `:checked`, validação etc.) não foram ampliados nesta etapa.

### Verificação desta implementação

- `odin check .`: aprovado.
- `test.ps1`: 3.948 testes aprovados nos oito pacotes (206 CSS, 1.253 UI, 2.364 JS, 81 HTML, 6 rede, 20 Brotli, 10 WOFF2, 8 varfont).
- Seis testes novos de parser repetidos com `ODIN_TEST_FAIL_ON_BAD_MEMORY=true`: aprovados.
- Build otimizado de verificação: `_local/browser-interaction.exe`; `browser.exe` não foi substituído.
- `layout-golden.ps1 -Browser _local/browser-interaction.exe`: 32 PASS, 0 FAIL, nenhuma referência alterada.
- `paint-check.ps1 -Browser ./_local/browser-interaction.exe`: 111 PASS, 0 FAIL, incluindo suas suítes auxiliares.
- WPT e teste manual de navegação/interação na janela não foram executados. Os testes headless acima são portões de regressão visual, não evidência de todo o novo fluxo interativo.
