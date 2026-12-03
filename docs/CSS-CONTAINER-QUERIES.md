# Container queries and relative lengths

`ch` uses the selected font's zero advance, with a 0.5em fallback when unavailable.
`rlh` uses the root computed line height.

`cqw`, `cqh`, `cqi`, `cqb`, `cqmin`, and `cqmax` select the nearest eligible
ancestor independently for each axis. Missing axes use the small viewport,
including the root writing mode for logical axes. Layout convergence runs even
without an explicit @container rule.

## Style queries

`style()` evaluates custom properties and the engine's computed CSS properties.
Ordinary declarations use the same value validation, shorthand expansion,
logical mapping, CSS-wide keyword handling, and computation as the cascade.
Shorthands compare all constituent longhands. Boolean features test against the
initial value. `revert` and `revert-layer` do not match.

Registered custom properties compare typed computed values, including equivalent
length, color, number, angle, time, resolution, percentage, and list values.
Registered lengths inherit computed pixels instead of re-evaluating em units
against a descendant's font. Unregistered values retain token comparison.

## Scroll-state queries

`container-type` accepts `scroll-state` alone or with `size` / `inline-size`.
`scroll-state(scrollable: ...)` tests reachable overflow. `stuck` tests the actual
sticky displacement on all four physical edges and their logical equivalents.
The same sticky geometry feeds painting, hit testing, and queries, including
percentage insets, nested scrollports, and containing-block limits.

`snapped` supports `none`, `x`, `y`, `block`, `inline`, and `both`. It tests the
selected snap targets, including targets while wheel scrolling is in progress.
Logical axes use the snap container's writing mode. Invalid/unknown features do
not become true under negation.

Scroll snap supports `scroll-snap-type`, one/two-value `scroll-snap-align`, and
`scroll-snap-stop: always`; mandatory/proximity selection; horizontal, vertical,
and logical axes; start/center/end alignment; scroll margin/padding edges;
oversized areas; and root scroll snapping propagated to the viewport. Targets
and scroll positions survive restyles. A stationary target is retained across
reflow while it still exists. Nested scroll containers select their own targets.

Snapshots update during convergence and each browser frame. Changes to snapped,
stuck, or scrollable state participate in style invalidation.

Reference: https://www.w3.org/TR/css-conditional-5/
