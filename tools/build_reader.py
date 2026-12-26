"""Build a local RedSea disc with a proportional screen font and reading copy."""
import argparse
import json
import re
import shutil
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
p.add_argument("--extra", type=Path, help="copy this folder's files into the disc root")
p.add_argument("--main-source", type=Path, help="include drivers, Settings, Net, Help and startup files")
args = p.parse_args()
data = []
widths = []
for face in (args.font, args.bold or args.font):
    font = ImageFont.truetype(str(face), 16)
    for ch in map(chr, range(32, 127)):
        w = max(4, round(font.getlength(ch)))
        widths.append(w)
        im = Image.new("L", (20, 20))
        ImageDraw.Draw(im).text((1, 15), ch, font=font, anchor="ls", fill=255)
        for y in range(20):
            # Four coverage levels fit the black/gray/white VGA ramp.
            row = 0
            for x in range(20):
                coverage = im.getpixel((x, y))
                level = (coverage >= 35) + (coverage >= 108) + (coverage >= 188)
                row |= level << (2*x)
            data.append(row)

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

header = array("U8", "cdAdvance", widths) + array("U64", "cdRows", data)
header += array("U8 *", "cdLines", [json.dumps(s) for s in lines])
header += f"#define CD_LINES {len(lines)}\n"
with tempfile.TemporaryDirectory() as folder:
    code = (root/"desktop/Classic.HC").read_text()
    compiled_code = header + code
    (Path(folder)/"Classic.HC").write_text(compiled_code, encoding="ascii", newline="\n")
    if args.main_source:
        source = args.main_source.resolve()
        dirs = {"drivers": "Drivers", "settings": "Settings", "network": "Net", "help": "Help"}
        for name, target_name in dirs.items():
            target = Path(folder) / target_name
            for file in (source / name).rglob("*"):
                if file.is_file() and file.suffix.lower() in (".hc", ".dd"):
                    dest = target / file.relative_to(source / name)
                    dest.parent.mkdir(parents=True, exist_ok=True)
                    shutil.copy2(file, dest)
        home = Path(folder) / "Home"
        home.mkdir()
        (home / "Classic.HC").write_text(compiled_code, encoding="ascii", newline="\n")
        shutil.copy2(source / "desktop/Once.HC", home / "Once.HC")
        shutil.copy2(source / "desktop/BootLog.HC", home / "BootLog.HC")
    if args.extra:
        for file in args.extra.iterdir():
            if file.is_file():
                shutil.copy2(file, Path(folder) / file.name)
    subprocess.run([sys.executable, str(root/"tools/redsea_iso.py"), "build",
                    str(args.output), folder], check=True)

