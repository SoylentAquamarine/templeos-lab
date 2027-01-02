"""Are our records complete? docs/RECORDS.md says what each one is for.

python3 -B -m unittest tools.tests.test_records     (under a second, reads only)

Every version has its change log entry and its line of numbers, "Coming next" exists, the links between
the documents work, and the known problems are numbered. "Not measured" and "not tested" are fine.
"""
import os
import re
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]


def text(name):
    # The oldest change log entries hold a Windows character, so not strictly UTF-8
    return (ROOT / name).read_bytes().decode("utf-8", "replace")


def versions():
    """Those with a line in a table of VERSIONS.md: '| 0.1.2, b28e6ba (...) | 31 Dec 2026 |'"""
    found = re.findall(r"^\| (\d+\.\d+\.\d+)\b", text("docs/VERSIONS.md"), re.M)
    return sorted(set(found), key=lambda v: [int(n) for n in v.split(".")])


def parts(log):
    """The change log's parts: heading -> what stands below it"""
    pieces = re.split(r"^## (.+)$", log, flags=re.M)
    return dict(zip([p.strip() for p in pieces[1::2]], pieces[2::2]))


def section(name, heading):
    match = re.search(rf"^## {re.escape(heading)}$(.*?)(?=^## |\Z)", text(name), re.M | re.S)
    return match[1] if match else None


def anchors(name):
    """The names GitHub gives the headings of a document"""
    res, seen = set(), {}
    for head in re.findall(r"^#{1,6} +(.+?)\s*$", re.sub(r"^```.*?^```", "", text(name), flags=re.M | re.S), re.M):
        head = re.sub(r"\[([^\]]*)\]\([^)]*\)", r"\1", head)
        slug = re.sub(r"[^\w\- ]", "", head.lower()).replace(" ", "-")
        count = seen.get(slug, 0)
        seen[slug] = count + 1
        res.add(f"{slug}-{count}" if count else slug)
    return res


def documents():
    return sorted(p.relative_to(ROOT).as_posix() for p in [*ROOT.glob("*.md"), *(ROOT / "docs").rglob("*.md")])


class Records(unittest.TestCase):
    def test_versions_are_in_the_change_log(self):
        self.assertTrue(versions(), "docs/VERSIONS.md: no line for any version found")
        log = parts(text("CHANGELOG.md"))
        missing = [v for v in versions() if not any(re.match(rf"{re.escape(v)}(?![\d.])", h) and body.strip()
                                                    for h, body in log.items())]
        self.assertFalse(missing, f"CHANGELOG.md: no entry '## VERSION (date)' for {', '.join(missing)}")

    def test_coming_next(self):
        heads = [(h, body) for h, body in parts(text("CHANGELOG.md")).items()]
        self.assertTrue(heads and heads[0][0] == "Coming next",
                        "CHANGELOG.md: the first part must be '## Coming next'. It stays there, empty after a release")

    def test_versions_have_their_numbers(self):
        table = section("docs/RECORDS.md", "Numbers for each version")
        self.assertIsNotNone(table, "docs/RECORDS.md: the part 'Numbers for each version' is missing")
        missing = [v for v in versions() if not re.search(rf"^\| {re.escape(v)}(?![\d.])", table, re.M)]
        self.assertFalse(missing, f"docs/RECORDS.md: no line of numbers for {', '.join(missing)}. "
                                  "'Not measured' is allowed, a missing line isn't")

    def test_links(self):
        broken, known = [], {}
        for name in documents():
            body = re.sub(r"^```.*?^```|`[^`\n]*`", "", text(name), flags=re.M | re.S)
            for link in re.findall(r"\]\(<?([^)\s>]+)>?\)", body):
                if re.match(r"[a-z][a-z0-9+.-]*:", link):
                    continue  # Another site: not looked at, the test needs no network
                path, _, anchor = link.partition("#")
                target = (ROOT / name).parent / path if path else ROOT / name
                if not target.exists():
                    broken.append(f"{name}: {link} (no such file)")
                elif anchor and target.suffix == ".md":
                    key = Path(os.path.normpath(target)).relative_to(ROOT).as_posix()  # docs/ may be a link, as in fleet's copy
                    if key not in known:
                        known[key] = anchors(key)
                    if anchor not in known[key]:
                        broken.append(f"{name}: {link} (no such heading)")
        self.assertFalse(broken, "links that lead nowhere:\n  " + "\n  ".join(broken))

    def test_known_problems_are_numbered(self):
        name = "docs/KNOWN-PROBLEMS.md"
        for heading in ("Open", "Not tested", "Closed"):
            self.assertIsNotNone(section(name, heading), f"{name}: the part '{heading}' is missing")
        numbers = [int(a or b) for a, b in re.findall(r"^(?:\*\*(\d+)\.|\| (\d+) \|)", text(name), re.M)]
        twice = sorted({n for n in numbers if numbers.count(n) > 1})
        self.assertFalse(twice, f"{name}: used twice: {twice}")
        gone = sorted(set(range(1, max(numbers, default=0) + 1)) - set(numbers))
        self.assertFalse(gone, f"{name}: missing: {gone}. A closed problem moves to 'Closed', it isn't deleted")


if __name__ == "__main__":
    unittest.main()
