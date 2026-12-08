"""Local Edge oracle for spanning rows, subgrid and exported baselines.

Run: python tools/check-flexgrid-remaining.py --browser browser.exe --control old.exe
Reuses the intrinsic-layout runner; no network fixtures or font metrics are needed.
"""
import importlib.util
from pathlib import Path

spec = importlib.util.spec_from_file_location("intrinsic", Path(__file__).with_name("check-flexgrid-intrinsic.py"))
runner = importlib.util.module_from_spec(spec)
spec.loader.exec_module(runner)


def cases():
    result = {}
    for subgrid in [False, True]:
        for specified in [False, True]:
            scenes = []
            for first in runner.TRACKS:
                for second in runner.TRACKS:
                    for height in ["auto", "160px", "300px"]:
                        n = len(scenes)
                        item = (f'<div id="s{n}" style="grid-column:1;grid-row:1 / span 2;'
                                + ('height:200px' if specified else '') + '"><div style="height:200px"></div></div>')
                        if subgrid:
                            item = ('<div style="display:grid;grid-column:1;grid-row:1 / span 2;grid-template-rows:subgrid">'
                                    + item + '</div>')
                        scenes.append(f'<section style="height:400px"><div id="g{n}" style="display:grid;width:100px;'
                                      f'height:{height};grid-template-columns:50px 50px;grid-template-rows:{first} {second};row-gap:10px">'
                                      + item + f'<div id="a{n}" style="grid-column:2;grid-row:1"></div>'
                                      + f'<div id="b{n}" style="grid-column:2;grid-row:2"></div></div></section>')
            result[f'rows-sub{subgrid}-specified{specified}'] = ('<!doctype html><body style="margin:0">' + ''.join(scenes), len(scenes))
    baselines = []
    for kind, rules in [
        ("flex", ""), ("flex", "flex-direction:row-reverse"),
        ("flex", "flex-direction:column"), ("flex", "flex-wrap:wrap;width:30px"),
        ("grid", "grid-template-columns:30px 30px"),
        ("grid", "grid-template-columns:30px;grid-template-rows:20px 40px"),
    ]:
        for alignment in ["baseline", "last baseline"]:
            n = len(baselines)
            baselines.append(f'<section style="height:200px"><div id="g{n}" style="display:flex;align-items:{alignment}">'
                             f'<div id="a{n}" style="display:{kind};{rules}">'
                             f'<div id="c{n}" style="order:2;width:30px;height:20px;flex:none"></div>'
                             f'<div id="d{n}" style="order:1;width:30px;height:40px;flex:none"></div></div>'
                             f'<div id="b{n}" style="width:30px;height:30px"></div></div></section>')
    result['baselines'] = ('<!doctype html><body style="margin:0">' + ''.join(baselines), len(baselines))
    axes = []
    for mode in ['horizontal-tb', 'vertical-rl', 'vertical-lr']:
        for direction in ['ltr', 'rtl']:
            for flow in ['row', 'row-reverse', 'column', 'column-reverse']:
                for wrap in ['nowrap', 'wrap', 'wrap-reverse']:
                    for justify in ['flex-start', 'center', 'flex-end']:
                        for align in ['flex-start', 'center', 'flex-end', 'stretch']:
                            n = len(axes)
                            axes.append(f'<section style="height:180px"><div id="g{n}" style="display:flex;width:120px;height:100px;'
                                        f'writing-mode:{mode};direction:{direction};flex-direction:{flow};flex-wrap:{wrap};'
                                        f'justify-content:{justify};align-items:{align};column-gap:10px;row-gap:6px">'
                                        + ''.join(f'<div id="i{n}-{i}" style="width:50px;height:30px;flex:none"></div>' for i in range(3))
                                        + '</div></section>')
    result['flex-axes'] = ('<!doctype html><body style="margin:0">' + ''.join(axes), len(axes))
    nested = []
    for depth in [1, 2, 3]:
        for tracks in ['auto auto', 'auto minmax(auto,50px)', 'minmax(auto,50px) minmax(auto,50px)', 'minmax(0,1fr) minmax(0,2fr)']:
            for gap in ['', 'row-gap:10px;', 'row-gap:20px;']:
                for specified in ['', 'height:200px;']:
                    n = len(nested)
                    item = f'<div id="s{n}" style="grid-row:span 2;{specified}"><div style="height:200px"></div></div>'
                    for _ in range(depth):
                        item = ('<div style="display:grid;grid-template-rows:subgrid;grid-row:span 2;'
                                f'padding:5px 0;{gap}">' + item + '</div>')
                    nested.append(f'<section style="height:400px"><div id="g{n}" style="display:grid;width:100px;'
                                  f'grid-template-columns:50px 50px;grid-template-rows:{tracks};row-gap:6px">'
                                  + item + f'<div id="a{n}" style="grid-column:2;grid-row:1"></div>'
                                  + f'<div id="b{n}" style="grid-column:2;grid-row:2"></div></div></section>')
    result['nested-subgrid'] = ('<!doctype html><body style="margin:0">' + ''.join(nested), len(nested))
    cyclic = []
    for tracks in ['50% 50%', 'minmax(auto,50%) minmax(auto,50%)', 'minmax(20%,1fr) 1fr', 'fit-content(30%) auto']:
        for height in ['auto', '160px']:
            n = len(cyclic)
            cyclic.append(f'<section style="height:400px"><div id="g{n}" style="display:grid;width:100px;height:{height};'
                          f'grid-template-columns:50px 50px;grid-template-rows:{tracks};row-gap:10%">'
                          '<div style="grid-row:span 2"><div style="height:200px"></div></div>'
                          f'<div id="a{n}" style="grid-column:2;grid-row:1"></div><div id="b{n}" style="grid-column:2;grid-row:2"></div></div></section>')
    result['cyclic-rows'] = ('<!doctype html><body style="margin:0">' + ''.join(cyclic), len(cyclic))
    result['fixture'] = ((runner.ROOT / 'tests/layout/flexgrid-remaining.html').read_text(encoding='utf-8'), 4)
    # Keep viewport scrollbars from changing the width of the baseline controls.
    return {name: (source.replace('margin:0', 'margin:0;width:800px', 1), count)
            for name, (source, count) in result.items()}


if __name__ == '__main__':
    runner.cases = cases
    raise SystemExit(runner.main())
