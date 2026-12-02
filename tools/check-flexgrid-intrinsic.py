"""Compare intrinsic Grid geometry with Edge, optionally against an older engine.

Run from the repository root:
  python tools/check-flexgrid-intrinsic.py --browser browser.exe
  python tools/check-flexgrid-intrinsic.py --browser new.exe --control old.exe
Only local fixtures are loaded. Reports and temporary Edge data stay in _local.
"""
import argparse
import html
import json
import re
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
TRACKS = ["auto", "min-content", "max-content", "minmax(0,max-content)",
          "minmax(auto,50px)", "fit-content(80px)", "1fr", "minmax(0,1fr)"]
WRAPPED = ('<div style="width:50px;height:10px;flex:none"></div>'
           '<div style="width:150px;height:10px;flex:none"></div>')


def matrix(seeded=False, single=False):
    scenes = []
    for first in TRACKS:
        for second in ([None] if single else TRACKS):
            widths = ["160px", "max-content"] if seeded else ["160px", "300px", "max-content", "min-content"]
            for width in widths:
                n = len(scenes)
                tracks = first if single else first + " " + second
                content = ""
                if seeded:
                    content += '<div style="width:30px;height:10px"></div><div style="width:60px;height:10px"></div>'
                content += (f'<div id="a{n}" style="display:flex;flex-wrap:wrap">{WRAPPED}</div>' if single else
                            f'<div id="s{n}" style="grid-column:span 2;display:flex;flex-wrap:wrap">{WRAPPED}</div>'
                            f'<div id="a{n}"></div><div id="b{n}"></div>')
                scenes.append(f'<section style="height:80px"><div id="g{n}" style="display:grid;width:{width};'
                              f'grid-template-columns:{tracks};column-gap:10px">{content}</div></section>')
    return "<!doctype html><body style=\"margin:0\">" + "".join(scenes) + "</body>", len(scenes)


def cases():
    result = {"matrix": matrix(), "single": matrix(single=True), "seeded": matrix(seeded=True),
              "fixture": ((ROOT / "tests/layout/flexgrid-intrinsic-next.html").read_text(encoding="utf-8"), 6)}
    columns = []
    for replaced in [False, True]:
        styles = ["", "aspect-ratio:2", "aspect-ratio:.5"] if replaced else [""] + [
            preferred + edges + "aspect-ratio:" + ratio
            for ratio in ["2", ".5"] for preferred in ["", "height:300px;"]
            for edges in ["", "padding:10px;box-sizing:border-box;"]]
        for style in styles:
            n = len(columns)
            item = (f'<img id="i{n}" width="100" height="200" style="{style}">' if replaced else
                    f'<div id="i{n}" style="{style}"><div style="height:20px"></div></div>')
            columns.append(f'<section style="height:300px"><div style="display:flex;flex-direction:column;'
                           f'width:100px;height:100px">{item}<div id="b{n}" style="height:80px;flex:none"></div></div></section>')
    result["columns"] = ('<!doctype html><body style="margin:0">' + "".join(columns), len(columns))
    wrapped = WRAPPED.replace("50px", "100px").replace("150px", "100px")
    for width in ["min-content", "max-content"]:
        result["empty-" + width] = (f'<!doctype html><body style="margin:0"><div id="g" style="display:grid;width:{width};'
                                    'grid-template-columns:50px minmax(20px,100px);gap:10px"></div>', 1)
        result["percentage-" + width] = (f'<!doctype html><body style="margin:0"><div id="g" style="display:grid;width:{width};'
             'grid-template-columns:50% 50%;column-gap:10px"><div id="a" style="display:flex;flex-wrap:wrap">'
             + wrapped + '</div><div id="b" style="width:60px;height:10px"></div></div>', 1)
        result["fit-percentage-" + width] = (f'<!doctype html><body style="margin:0"><div id="g" style="display:grid;width:{width};'
             'grid-template-columns:fit-content(30%)"><div id="a" style="display:flex;flex-wrap:wrap">'
             + wrapped + '</div></div>', 1)
    return result


def reference(edge, scenes, out):
    source = json.dumps({k: v[0] for k, v in scenes.items()}).replace("</", "<\\/")
    script = """const cases=CASES, all={};let remaining=Object.keys(cases).length;
    for(const [name,source] of Object.entries(cases)){
      const f=document.createElement('iframe');f.style='width:800px;height:600px;border:0';
      f.onload=()=>{const result={};for(const e of f.contentDocument.querySelectorAll('[id]')){
        const r=e.getBoundingClientRect();result[e.id]={x:r.x,y:r.y,w:r.width,h:r.height};}
        all[name]=result;if(--remaining===0){const p=document.createElement('pre');
          p.id='geometry';p.textContent=JSON.stringify(all);document.body.append(p);}};
      f.srcdoc=source;document.body.append(f);
    }""".replace("CASES", source)
    page = out / "oracle.html"
    page.write_text("<!doctype html><body><script>" + script + "</script>", encoding="utf-8")
    run = subprocess.run([str(edge), "--headless=new", "--disable-gpu", "--no-first-run",
                          "--user-data-dir=" + str(out / "edge-profile"), "--virtual-time-budget=3000",
                          "--dump-dom", page.as_uri()], capture_output=True, timeout=60)
    (out / "edge-stderr.txt").write_bytes(run.stderr)
    found = re.search(rb'<pre id="geometry">(.*?)</pre>', run.stdout)
    if run.returncode or not found:
        raise RuntimeError(f"Edge did not return geometry; see {out / 'edge-stderr.txt'}")
    return json.loads(html.unescape(found[1].decode("utf-8")))


def compare(browser, scenes, expected, out, label):
    differences = []
    measures = 0
    for name, (source, _) in scenes.items():
        page = out / (name + ".html")
        page.write_text(source, encoding="utf-8")
        dump = out / (name + "-" + label + ".txt")
        run = subprocess.run([str(browser), "--dumplayout", str(page), str(dump), "800", "600"],
                             capture_output=True, timeout=30)
        if run.returncode or not dump.exists():
            raise RuntimeError(f"{label} failed on {name}: {run.returncode}; {run.stderr[-500:]!r}")
        text = dump.read_text(encoding="utf-8-sig")
        got = {m[1]: dict(zip(("x", "y", "w", "h"), map(float, m.groups()[1:]))) for m in re.finditer(
            r'<[^#\n]*#([^ ]+) [^\n]*?x=([\d.-]+) y=([\d.-]+) w=([\d.-]+) h=([\d.-]+)', text)}
        for ident, box in expected[name].items():
            for axis, value in box.items():
                measures += 1
                actual = got.get(ident, {}).get(axis)
                # The CLI dump rounds physical coordinates to whole pixels.
                if actual is None or abs(actual - value) > 0.51:
                    differences.append({"case": name, "id": ident, "axis": axis,
                                        "expected": value, "actual": actual})
    print(f"{label}: {measures} measures, {len(differences)} differences")
    return {"measures": measures, "differences": differences}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--browser", type=Path, default=Path("browser.exe"))
    parser.add_argument("--control", type=Path)
    parser.add_argument("--edge", type=Path, default=Path(r"C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe"))
    parser.add_argument("--out", type=Path, default=Path("_local/flexgrid-intrinsic-check"))
    args = parser.parse_args()
    out = args.out.resolve()
    out.mkdir(parents=True, exist_ok=True)
    scenes = cases()
    expected = reference(args.edge.resolve(), scenes, out)
    (out / "edge.json").write_text(json.dumps(expected, indent=2), encoding="utf-8")
    result = {"scenes": sum(v[1] for v in scenes.values()), "candidate":
              compare(args.browser.resolve(), scenes, expected, out, "candidate")}
    if args.control:
        result["control"] = compare(args.control.resolve(), scenes, expected, out, "control")
        old = {(d["case"], d["id"], d["axis"]) for d in result["control"]["differences"]}
        result["new_differences"] = [d for d in result["candidate"]["differences"]
                                     if (d["case"], d["id"], d["axis"]) not in old]
    (out / "report.json").write_text(json.dumps(result, indent=2), encoding="utf-8")
    for diff in result["candidate"]["differences"][:12]:
        print(diff)
    print(f"{result['scenes']} scenes; report: {out / 'report.json'}")
    return bool(result["candidate"]["differences"])


if __name__ == "__main__":
    raise SystemExit(main())
