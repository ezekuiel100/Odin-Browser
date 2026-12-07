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
- O foco DOM ainda não implementa scroll automático e conserva limites de elegibilidade/visibilidade CSS de controles.
- A integração das consultas JS, do headless, dos eventos de foco e de tabindex positivo foi ampliada na revisão abaixo.
- Não há alegação de conformidade integral de estados em shadow DOM, ativação por teclado ou formulários. Os seletores de estado de formulário (`:disabled`, `:checked`, validação etc.) não foram ampliados nesta etapa.

### Verificação desta implementação

- `odin check .`: aprovado.
- `test.ps1`: 3.948 testes aprovados nos oito pacotes (206 CSS, 1.253 UI, 2.364 JS, 81 HTML, 6 rede, 20 Brotli, 10 WOFF2, 8 varfont).
- Seis testes novos de parser repetidos com `ODIN_TEST_FAIL_ON_BAD_MEMORY=true`: aprovados.
- Build otimizado de verificação: `_local/browser-interaction.exe`; `browser.exe` não foi substituído.
- `layout-golden.ps1 -Browser _local/browser-interaction.exe`: 32 PASS, 0 FAIL, nenhuma referência alterada.
- `paint-check.ps1 -Browser ./_local/browser-interaction.exe`: 111 PASS, 0 FAIL, incluindo suas suítes auxiliares.
- WPT e teste manual de navegação/interação na janela não foram executados. Os testes headless acima são portões de regressão visual, não evidência de todo o novo fluxo interativo.

## Consultas, eventos de foco e headless — 07/12/2026

`querySelector`, `querySelectorAll`, `matches` e `closest` recebem a VM da chamada e usam seus próprios alvos de hover, ativação e foco. O contexto se propaga por combinadores, `:is`, `:not`, `:has` e filtros `nth-child(... of S)`. Não depende da última fonte CSSOM publicada nem do estado de outra aba. Alvos removidos são conferidos contra o documento atual antes do matching.

Mudanças de foco disparam `FocusEvent`: blur/focusout no alvo anterior, depois focus/focusin no novo, com relatedTarget e sem cancelamento. Focus/blur não borbulham; listeners de captura podem observá-los nos ancestrais. Focusin/focusout borbulham. addEventListener/removeEventListener distinguem a opção capture, e o dispatch mantém fases, stopPropagation, stopImmediatePropagation e a ancestralidade capturada antes dos handlers. Mudanças apenas de focus-visible não geram eventos adicionais. Redirecionamentos de foco nos handlers prevalecem sobre a solicitação anterior; a remoção do alvo não fabrica blur em um elemento desconectado. A entrega preserva o watchdog e o checkpoint de microtasks da tarefa externa.

Tab/Shift+Tab priorizam tabindex positivo em ordem crescente, com empates estáveis na ordem DOM; em seguida vêm tabindex zero e controles naturalmente navegáveis. Valores negativos ficam fora da sequência, mas continuam disponíveis para foco por script. Ponteiro, teclado e script compartilham a elegibilidade básica, incluindo ancestrais hidden/inert e tipos de input.

`--render` usa o estado de interação, o restyle e a barreira CSSOM da interface. Timers e handlers podem mudar foco e ler imediatamente estilos/geometria, mesmo sem mutação do DOM. Hit testing alimenta hover/active/foco antes dos listeners de clique. A injeção de clique inclui soltura do botão. Capturas de um frame podem drenar mudanças de interação com dt zero, com teto de 32 passadas; isso não avança os timers nem as animações. `--dumplayout` também considera o foco estabelecido pelos scripts de carga. Eventos de animação são copiados antes do dispatch, pois um handler pode provocar um rebuild síncrono e liberar as caixas antigas.

Regressões: `src/ui/interaction_queries_test.odin`, os testes adicionais em `src/js/js_focus_test.odin`, `tests/paint/interaction-live.html` e `tests/paint/interaction-script-focus.html`. Execute `tools/check-css-interaction.ps1 -Browser <exe>` para verificar consultas, eventos, CSSOM, hover de ancestral, clique e soltura por pixels.

Permanecem os limites de heurística de focus-visible, recálculo completo ao mudar interação, foco/retargeting em shadow DOM e elegibilidade CSS completa. Esta revisão não implementa scroll automático ao focar, todas as opções de listeners (como once/passive/signal) ou todas as regras de navegação por foco do HTML. Scripts de carga não têm um alvo de hover antes do primeiro hit test. A validação headless não substitui testes manuais de teclado e ponteiro na janela.

Validação final: `test.ps1` passou nos oito pacotes, com 3.955 testes (206 CSS, 1.257 UI, 2.367 JS, 81 HTML, 6 rede, 20 Brotli, 10 WOFF2 e 8 varfont). As sete regressões novas passaram também com `ODIN_TEST_FAIL_ON_BAD_MEMORY=true`. O build otimizado `_local/browser-interaction-complete.exe` passou nos 32 goldens, sem alterar referências, nas 111 verificações principais de pintura e nas suítes auxiliares. `check-css-interaction.ps1` passou nos dez checks; a primeira versão de nove checks falhou em sete no `browser.exe` anterior.

WPT selecionado `selectors`: 11 PASS / 1 FAIL / 0 ERROR. A falha `child-indexed-no-parent.html` conserva os 628 pixels diferentes registrados antes desta revisão. O WPT completo e a interação manual na janela não foram executados. Logs locais: `_local/focus-final-tests.log`, `_local/focus-*-memory.log`, `_local/focus-visual-final.log`, `_local/focus-goldens-final.log`, `_local/focus-paint-final.log` e `_local/focus-wpt-selectors.log`.
