# Container queries and relative lengths

`ch` uses the selected font's zero advance, with a 0.5em fallback when unavailable.
`rlh` uses the root computed line height.

`cqw`, `cqh`, `cqi`, `cqb`, `cqmin`, and `cqmax` select the nearest eligible
ancestor independently for each axis. Missing axes use the small viewport.
Layout convergence runs even without an explicit @container rule.

`style()` supports custom-property presence and token-value comparisons,
inherited values, named containers, and boolean combinations. Ordinary property
queries remain unknown. Comparison does not canonicalize registered typed values
such as equivalent lengths in different units.

`container-type` accepts `scroll-state` alone or with `size` / `inline-size`.
`scroll-state()` supports `scrollable` and the engine's top-inset sticky state.
Snapshots update during convergence and each browser frame. Other sticky edges
and `snapped` remain unsupported; the engine does not implement scroll snap.
Unknown queries remain unknown under negation.

Reference: https://www.w3.org/TR/css-conditional-5/
