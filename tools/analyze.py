#!/usr/bin/env python3
"""Measure the TempleOS source tree. Usage: analyze.py <path-to-TempleOS-checkout> > stats.json"""
import json, os, re, sys

root = sys.argv[1]
SRC = {".HC", ".HH"}
FUNC = re.compile(rb"^(?:(?:public|extern|_extern|import|_import|interrupt|haserrcode|argpop|noargpop|static)\s+)*"
                  rb"(?:U0|[IU](?:8|16|32|64)|F64|Bool|C[A-Z]\w*)\s+\**\s*(\w+)\s*\([^;{]*\)\s*(?:\{|$)", re.M)
CLASS = re.compile(rb"^(?:public\s+)?(?:class|union|(?:[IU]\d+\s+)union)\s+(\w+)", re.M)

files, areas = [], {}
for d, dirs, names in os.walk(root):
    dirs[:] = [x for x in dirs if x != ".git"]
    for n in names:
        p = os.path.join(d, n)
        rel = os.path.relpath(p, root).replace(os.sep, "/")
        ext = os.path.splitext(n)[1].upper()
        data = open(p, "rb").read()
        top = rel.split("/")[0] if "/" in rel else "(root)"
        a = areas.setdefault(top, dict(files=0, source_files=0, lines=0, bytes=0, functions=0, classes=0))
        a["files"] += 1
        a["bytes"] += len(data)
        if ext in SRC:
            # Sprites are stored after the text, following a NUL byte. Count text only.
            text = data.split(b"\0", 1)[0]
            lines = text.count(b"\n") + (1 if text and not text.endswith(b"\n") else 0)
            fn, cl = len(FUNC.findall(text)), len(CLASS.findall(text))
            a["source_files"] += 1; a["lines"] += lines; a["functions"] += fn; a["classes"] += cl
            files.append(dict(path=rel, lines=lines, functions=fn, classes=cl))

files.sort(key=lambda f: -f["lines"])
tot = {k: sum(a[k] for a in areas.values()) for k in next(iter(areas.values()))}
json.dump(dict(total=tot, areas=dict(sorted(areas.items(), key=lambda x: -x[1]["lines"])), files=files),
          sys.stdout, indent=1)
