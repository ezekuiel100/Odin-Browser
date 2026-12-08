# Parser, CSSOM e propriedades registradas

Atualização de 07/12/2026. Esta revisão amplia o trabalho descrito em
[CSS-VALUES.md](CSS-VALUES.md).

## Consumidores de tokens

`css.value_components` usa os tokens léxicos de valores para separar componentes
por espaços, vírgulas e barras. Strings, escapes, comentários, URLs e blocos
aninhados conservam seus limites. A separação compartilhada por famílias de
valores, fontes, cascata e CSSOM usa essa entrada. A validação de `transform`
também consome tokens de função. O scanner estrutural de seletores e blocos
continua existindo; a revisão não migra todos os parsers da engine.

## CSSStyleDeclaration

A edição via CSSOM mantém um bloco interno por elemento, com nome, valor,
prioridade e origem dos longhands pendentes. Por exemplo:

```js
element.style.margin = 'var(--m)';
element.style.marginLeft = '9px';
```

Os outros três lados continuam sendo extraídos do shorthand original depois da
substituição de `--m`. `marginRight` retorna vazio enquanto pendente, e
`marginLeft` retorna `9px`. A prioridade original dos componentes restantes é
preservada. Uma substituição inválida ocupa esses componentes como `unset`, sem
recuperar declarações inferiores. Remover um componente não remove seus irmãos.

O bloco é liberado junto com o nó. Escrever ou remover o atributo `style`, ou
atribuir `cssText`, descarta o bloco anterior e analisa o novo texto. O estado
interno participa do fingerprint do DOM. A serialização preserva um shorthand
pendente completo; componentes pendentes isolados serializam com valor vazio.
Reanalisar essa serialização não recupera os valores internos pendentes.

`font`, `animation` e `transition` podem ser reconstruídos dos longhands após
edições. `font` inclui tamanho/line-height, família, estilo, variante, peso e
stretch; alterações em componentes apenas resetados pelo shorthand, como
feature/variation settings e kerning, podem impedir sua reconstrução.
Animações/transições exigem listas com a mesma cardinalidade. Defaults explícitos
desambiguam nomes que também são palavras-chave. Prioridades diferentes e
componentes não representáveis impedem a reconstrução.

## CSS.registerProperty

O registro pertence ao documento, conserva a caixa do nome e tem precedência
sobre `@property` de mesmo nome. A API converte os membros do dicionário, exige
`name` e `inherits`, usa `syntax: '*'` quando omitido e permite omitir
`initialValue` nessa sintaxe universal.

Sintaxe, tipos e independência do valor inicial usam os validadores compartilhados
com `@property`. Nomes/descritores inválidos geram `SyntaxError`, repetição de um
registro via API gera `InvalidModificationError` e membros obrigatórios ausentes
geram `TypeError`. O registro altera o fingerprint e provoca recálculo, inclusive
quando nenhuma declaração de estilo foi alterada. `inherits: false`, fallback
inicial e validação após substituição passam pela mesma cascata de `@property`.

## Interpolação de valores registrados

`@keyframes` pode animar valores registrados consumidos por `var()` em
`opacity`, `color`, `background-color` e `transform`. A amostra interpola o valor
registrado antes de substituir o consumidor, usando duração, atraso, direção,
preenchimento e easing do player existente. Um consumidor animado explicitamente
ou marcado `!important` conserva sua precedência. Declarações importantes de
custom properties nos keyframes são ignoradas.

Os tipos cobertos são número, inteiro, comprimento, comprimento/porcentagem,
porcentagem, ângulo, tempo, resolução e cor. Inteiros arredondam empates em direção
positiva; cores usam OKLab com alpha pré-multiplicado. Listas `+` e `#` de igual
cardinalidade interpolam item a item. Alternativas incompatíveis, sintaxe universal
e tipos sem interpolador usam troca discreta. Comprimentos relativos são
convertidos com as métricas do elemento ao construir os stops.

Esta integração acompanha a arquitetura atual de animação na pintura. Não
implementa animações de layout (como `width`), transições de custom properties,
Web Animations por frame, propagação do valor animado para descendentes ou
reavaliação de cadeias intermediárias de outras custom properties a cada amostra.
Os consumidores precisam referenciar o valor registrado diretamente. Tipos
transform/image/url não recebem interpoladores novos. Listas de tamanhos
diferentes não fazem repetição pelo mínimo múltiplo comum. A exposição de custom
properties por `getComputedStyle` continua limitada pela ponte existente.

## Verificação

- `src/css/components_test.odin`: limites léxicos dos consumidores.
- `src/ui/cssom_registration_test.odin`: edição pendente, remoção, invalidação,
  serializadores inversos, validação/isolamento do registro, recálculo, tipos,
  easing, precedência e independência da memória de playback.
- `tools/check-cssom-registered.ps1`: oito checks visuais, integrado a
  `paint-check.ps1`; fixture em `tests/paint/cssom-registered.html`.

Validação final: 3.975 testes nos oito pacotes (210 CSS, 1.272 UI, 2.367 JS,
81 HTML, 6 rede, 20 Brotli, 10 WOFF2 e 9 varfont). Os oito testes novos de UI
também passaram com `ODIN_TEST_FAIL_ON_BAD_MEMORY=true`. O build otimizado passou
nos 32 goldens de layout e nos 113 checks principais de pintura, incluindo as
suítes auxiliares e os oito checks novos. `odin check .` e `git diff --check`
passaram. WPT completo e uma sessão manual de GUI não foram executados.

Logs locais: `_local/cssom-tests-release.log`, `_local/cssom-memory-final.log`,
`_local/cssom-goldens-release.log` e `_local/cssom-paint-release.log`.

## Referências

- [CSS Variables: shorthands pendentes](https://www.w3.org/TR/css-variables-1/#variables-in-shorthands)
- [CSSOM: serialização de valores](https://www.w3.org/TR/cssom/#serializing-css-values)
- [Properties and Values API: registro](https://www.w3.org/TR/css-properties-values-api-1/#registering-custom-properties)
- [Properties and Values API: animação](https://www.w3.org/TR/css-properties-values-api-1/#animation-behavior)
