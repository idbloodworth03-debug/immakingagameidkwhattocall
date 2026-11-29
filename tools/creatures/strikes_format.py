"""Writes strikes.json in its one layout, so edits made by code (json.load,
change, save) stay readable and diff well:

    python strikes_format.py            # tidies tools/creatures/strikes.json
    python strikes_format.py FILE       # or another copy of it

Top-level numbers and small tables on one line each; every style (in
"styles", in "bodies" under its body plan, in "animals" under its animal)
with its keys one per line and each pose on one line.
"""
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))


def _one(value):
    return json.dumps(value, ensure_ascii=False)


def _style(name, spec, ind):
    """A style's block at indent `ind` (spaces)."""
    pad, inner = " " * ind, " " * (ind + 1)
    items = []
    for key, value in spec.items():
        if key == "keys" and isinstance(value, list):
            rows = ",\n".join(inner + " " + _one(k) for k in value)
            items.append(inner + '"keys": [\n' + rows + "\n" + inner + "]")
        elif key == "poses" and isinstance(value, dict):
            rows = ",\n".join(inner + " " + _one(p) + ": " + _one(v) for p, v in value.items())
            items.append(inner + '"poses": {\n' + rows + "\n" + inner + "}")
        else:
            items.append(inner + _one(key) + ": " + _one(value))
    return pad + _one(name) + ": {\n" + ",\n".join(items) + "\n" + pad + "}"


def dumps(data):
    out = []
    for key, value in data.items():
        if key == "styles":
            body = ",\n".join(_style(n, s, 2) for n, s in value.items())
            out.append(' "styles": {\n' + body + "\n }")
        elif key in ("bodies", "animals"):
            groups = []
            for group, styles in value.items():
                inner = ",\n".join(_style(n, s, 3) for n, s in styles.items())
                groups.append("  " + _one(group) + ": {\n" + inner + "\n  }")
            out.append(" " + _one(key) + ": {\n" + ",\n".join(groups) + "\n }")
        else:
            out.append(" " + _one(key) + ": " + _one(value))
    return "{\n" + ",\n".join(out) + "\n}\n"


def main():
    path = sys.argv[1] if len(sys.argv) > 1 else os.path.join(HERE, "strikes.json")
    data = json.load(open(path))
    text = dumps(data)
    assert json.loads(text) == data
    open(path, "w").write(text)
    print("tidied", path)


if __name__ == "__main__":
    main()
