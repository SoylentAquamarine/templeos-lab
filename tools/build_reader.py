"""Build a local RedSea disc with a proportional screen font and reading copy."""
import argparse
import json
import re
import subprocess
import sys
import tempfile
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

root = Path(__file__).resolve().parents[1]
p = argparse.ArgumentParser(description=__doc__)
p.add_argument("font", type=Path)
p.add_argument("welcome", type=Path)
p.add_argument("output", type=Path)
p.add_argument("--bold", type=Path)
args = p.parse_args()
data = []
widths = []
for face in (args.font, args.bold or args.font):
    font = ImageFont.truetype(str(face), 16)
    for ch in map(chr, range(32, 127)):
        w = round(font.getlength(ch))
        widths.append(w)
        im = Image.new("L", (20, 20))
        ImageDraw.Draw(im).text((1, 15), ch, font=font, anchor="ls", fill=255)
        for y in range(20):
            data.append(sum(1 << x for x in range(20) if im.getpixel((x,y)) >= 100))

def markup(m):
    label = re.match(r'(?:LK|TX|MA)[^,]*,"([^"]*)"', m[1])
    return label[1] if label else ""

plain = re.sub(r'\$([^$]*)\$', markup, args.welcome.read_text(encoding="cp437"))
lines = []
for raw in plain.splitlines()[1:]:
    if not raw.strip():
        if lines and lines[-1]:
            lines.append("")
        continue
    line = ""
    for word in raw.split():
        test = (line + " " + word).strip()
        if sum(widths[ord(c)-32] for c in test) > 450:
            lines.append(line)
            line = word
        else:
            line = test
    lines.append(line)
assert all(32 <= ord(c) <= 126 for line in lines for c in line)

def array(kind, name, values):
    rows = [",".join(map(str, values[i:i+12])) for i in range(0,len(values),12)]
    return f"{kind} {name}[{len(values)}]={{\n" + ",\n".join(rows) + "};\n"

header = array("U8", "cdAdvance", widths) + array("U32", "cdRows", data)
header += array("U8 *", "cdLines", [json.dumps(s) for s in lines])
header += f"#define CD_LINES {len(lines)}\n"
with tempfile.TemporaryDirectory() as folder:
    code = (root/"desktop/Classic.HC").read_text()
    (Path(folder)/"Classic.HC").write_text(header + code, encoding="ascii", newline="\n")
    subprocess.run([sys.executable, str(root/"tools/redsea_iso.py"), "build",
                    str(args.output), folder], check=True)

