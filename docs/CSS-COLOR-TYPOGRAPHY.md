# Cores, fontes e hifenização

Atualização de 07/12/2026.

`color-mix()` respeita `srgb`, `srgb-linear`, `lab`, `lch`, `oklab`, `oklch`,
`hsl`, `hwb`, `xyz`/`xyz-d65` e `xyz-d50`. A mistura usa alpha pré-multiplicado;
o matiz não é pré-multiplicado e aceita `shorter`, `longer`, `increasing` e
`decreasing hue`. Percentuais omitidos, complementares e normalizados seguem
a mesma implementação. Soma zero e pesos fora de 0–100% são rejeitados.
Misturas aninhadas, RGB, Lab/OKLab e `color(srgb/xyz …)` mantêm precisão em
ponto flutuante até a conversão final. A profundidade é limitada a 32.

As propriedades `font-feature-settings`, `font-variation-settings` e `hyphens`
participam da validação, cascata, herança, palavras globais e CSSOM computado.
`font:` restaura as configurações de fonte para `normal`. Tags OpenType são
sensíveis a maiúsculas; repetições usam o último valor e a identidade do cache
ordena as tags. Há um limite explícito de 16 tags distintas por propriedade.

- `font-feature-settings`: `kern` sobrepõe `font-kerning` na medida e pintura.
  Texto latino horizontal também aplica GSUB Single, Alternate, Ligature e
  Extension, selecionando o LangSys padrão de `latn` ou `DFLT` e executando
  lookups em ordem, uma vez cada. Ligaturas opcionais são desativadas quando
  há espaçamento entre letras. A mesma sequência de glifos alimenta o avanço
  e a rasterização, inclusive para alternativos sem código Unicode.
- `font-variation-settings`: cada eixo registrado ou personalizado passa pela
  normalização de `fvar` e pelo mapa `avar` antes de aplicar os deltas `gvar`.
  Valores explícitos sobrepõem o peso implícito de `font-weight`. Instâncias
  de uma mesma URL/peso com coordenadas diferentes têm chaves distintas no
  atlas. Os bytes baixados continuam compartilhados; cada instância possui
  seu próprio payload estático. Eixos desconhecidos são ignorados e valores
  fora da faixa são limitados aos extremos do eixo.
  O descritor `font-weight:100 900` de `@font-face` é validado no contexto da
  face, sem ser descartado pela gramática da propriedade de elemento.
- No fluxo horizontal, `hyphens: manual` (inicial) e `auto` permitem quebra em U+00AD/`&shy;`.
  O hífen condicional não ocupa largura nem produz tinta quando não há quebra.
  Uma quebra escolhida inclui o avanço e a tinta do hífen. `none` desativa
  essas oportunidades; `nowrap` e `word-break:break-all` preservam suas regras.
  Min-content considera os segmentos; max-content omite os hífens condicionais.
  Redimensionar recompõe o texto original antes de escolher novas quebras.

## Limites atuais

Ainda não há dicionários de hifenização por idioma: `auto` usa as oportunidades
manuais. Shaping contextual, seleção de idioma, filtros de marcas e os demais
tipos GSUB/GPOS não foram implementados por esta atualização; scripts complexos
continuam no caminho nativo anterior. Controles de edição nativos mantêm seu
caminho de texto anterior. As configurações foram acrescentadas às propriedades
dos elementos, sem novos descritores de `@font-face`.

A instanciação variável continua restrita a contornos TrueType `glyf`/`gvar`;
CFF2, HVAR e MVAR permanecem fora da cobertura. `font-optical-sizing` não aplica
o eixo óptico automaticamente, mas um `opsz` explícito pode ser instanciado.
O atlas continua limitado a 32 faces ativas.

Em cores, `display-p3`, `a98-rgb` e `rec2020` ainda não são espaços de
interpolação de `color-mix()`. Como operandos, essas cores passam pelo parser
anterior, que converte para sRGB antes da mistura. Componentes ausentes `none`,
cores relativas e `currentColor` dentro da mistura não foram acrescentados.
A saída final continua sendo sRGB de 8 bits com clip dos canais e a convenção
de alpha do renderer (byte alto zero = opaco, alpha zero representado por 1).
Não há saída HDR ou wide gamut.

## Verificação

`color_mix_test.odin` cobre espaços, arcos de matiz, alpha, percentuais,
precisão e rejeição de entradas inválidas. `color_typography_test.odin` verifica
cascata, herança, reset, fontes reais, identidade do cache, medidas, min-content
e reflow. `typography_gsub_test.odin` verifica substituições, script selecionado,
ligaturas desativadas, alternativos e tabelas truncadas. Os testes de fontes
variáveis cobrem tags personalizadas e instâncias independentes no mesmo peso.

`tools/check-color-typography.ps1` incorpora as fontes locais como data URLs
na [fixture](../tests/paint/color-typography.html), renderiza e verifica pixels,
CSSOM, quebra de linhas, ligaturas e equivalência entre eixo `wght` explícito
e `font-weight`. Usa apenas fontes versionadas no repositório.

Resultados desta atualização:

| Verificação | Resultado |
|---|---|
| `test.ps1`, oito pacotes | 3.966 testes, todos passaram |
| Golden de layout | 32 PASS, sem atualizar referências |
| Portão de pintura | 112 PASS, incluindo a nova suíte auxiliar de 10 checks |

Não foi executada a suíte WPT completa nem uma sessão manual de entrada na janela.

Referências: [CSS Color 4](https://www.w3.org/TR/css-color-4/#interpolation),
[CSS Color 5](https://www.w3.org/TR/css-color-5/#color-mix),
[CSS Fonts 4](https://www.w3.org/TR/css-fonts-4/#font-feature-settings-prop),
[CSS Text 3](https://www.w3.org/TR/css-text-3/#hyphens-property),
[OpenType GSUB](https://learn.microsoft.com/en-us/typography/opentype/spec/gsub).
