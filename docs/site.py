"""Builds the website from the Markdown files of the repository.

The files stay readable on GitHub. This script copies them to target/site, turns links to
files that are not pages into links to GitHub, counts rules and scenarios, runs mdbook and
fails on a dead link.
"""

import json
import os
import re
import shutil
import subprocess
import sys
from collections import Counter
from html.parser import HTMLParser
from pathlib import Path
from urllib.parse import unquote

ROOT = Path(__file__).resolve().parent.parent
SITE = ROOT / "target" / "site"
SRC = SITE / "src"
BOOK = SITE / "book"
GITHUB = "https://github.com/witlox/wall"
NUMBERS = "numbers.md"

PAGES: dict[str, list[str]] = {
    "Using it": ["docs/getting-started.md", "docs/guarantees.md", "docs/hardware.md"],
    "How it works": ["docs/brief.md", "docs/design.md", "docs/lean.md"],
    "How far it is": [
        "docs/status.md",
        NUMBERS,
        "docs/evidence.md",
        "prototypes/README.md",
        "prototypes/partition-monitor/README.md",
        "prototypes/linux-on-monitor/README.md",
        "prototypes/linux-firewall-unit/README.md",
        "prototypes/unbox/README.md",
    ],
    "Specifications": [
        "specs/theorem.md",
        "specs/invariants.md",
        "specs/architecture/architecture.md",
        "specs/architecture/adr/README.md",
        "specs/architecture/adr/*.md",
        "specs/features/README.md",
        "specs/features/*.feature",
        "specs/decisions.md",
        "specs/SEED.md",
    ],
    "Changing it": ["CONTRIBUTING.md", "verification/README.md", "docs/README.md"],
}
# Pages that belong under the page before them.
NESTED = ("specs/architecture/adr/", "specs/features/", "prototypes/")
PARENTS = {f"{folder}README.md" for folder in NESTED}

LINK = re.compile(r"(\]\()([^)\s]+)(\))")
STATUSES = ("SPECIFIED", "MODELLED", "PROVEN", "ENFORCED")
TAGS = {
    "runs": "run on every change",
    "waits-code": "wait for code",
    "waits-monitor": "wait for the monitor",
    "waits-hardware": "wait for a real machine",
}


def expand() -> dict[str, list[str]]:
    """The pages of each part, with patterns replaced by the files they match."""
    parts: dict[str, list[str]] = {}
    for part, entries in PAGES.items():
        found: list[str] = []
        for entry in entries:
            if "*" in entry:
                names = sorted(str(p.relative_to(ROOT)) for p in ROOT.glob(entry))
                found += [name for name in names if name not in found]
            else:
                found.append(entry)
        parts[part] = found
    return parts


def staged(page: str) -> str:
    """Where a file of the repository is in the book."""
    path = Path(page)
    if path.name == "README.md":
        return str(path.with_name("index.md"))
    return str(path.with_suffix(".md"))


def relink(text: str, page: str, pages: set[str]) -> str:
    """Points the links of a page to other pages, or to GitHub."""

    def one(match: re.Match[str]) -> str:
        link = match[2]
        if link.startswith(("http:", "https:", "mailto:", "#")):
            return match[0]
        name, _, anchor = link.partition("#")
        target = Path(os.path.normpath(ROOT / Path(page).parent / name))
        if not target.exists():
            sys.exit(f"site: {page} links to {link}, which does not exist")
        inside = str(target.relative_to(ROOT))
        if target.is_dir() and str(Path(inside) / "README.md") in pages:
            inside = str(Path(inside) / "README.md")
        if inside in pages:
            start = Path(staged(page)).parent
            new = os.path.relpath(staged(inside), start)
        elif target.suffix == ".png":
            new = name
        else:
            new = f"{GITHUB}/{'tree' if target.is_dir() else 'blob'}/main/{inside}"
        return match[1] + new + ("#" + anchor if anchor else "") + match[3]

    return LINK.sub(one, text)


def count() -> tuple[Counter[str], Counter[str]]:
    """How many rules have each status, and how many scenarios each tag."""
    rules = Counter(
        re.findall(
            r"^\| I-\w+ \|.*?\| (" + "|".join(STATUSES) + r") \|",
            (ROOT / "specs/invariants.md").read_text(),
            re.MULTILINE,
        )
    )
    scenarios: Counter[str] = Counter()
    for feature in sorted((ROOT / "specs/features").glob("*.feature")):
        text = feature.read_text()
        tags = re.findall(r"@(" + "|".join(TAGS) + r")\b", text)
        total = len(re.findall(r"^\s*Scenario(?: Outline)?:", text, re.MULTILINE))
        if len(tags) != total:
            sys.exit(f"site: {feature.name} has {total} scenarios and {len(tags)} tags")
        scenarios.update(tags)
    return rules, scenarios


def numbers(rules: Counter[str], scenarios: Counter[str]) -> str:
    """The page with numbers."""
    lines = [
        "# Numbers",
        "",
        "Counted from the files each time this site is built.",
        "",
        "| Rules | |",
        "|---|---|",
        *(f"| {status} | {rules[status]} |" for status in STATUSES),
        f"| All | {rules.total()} |",
        "",
        "What each status means is at the top of [the list of rules](specs/invariants.md). A proven",
        "decision is not yet a rule that a machine keeps.",
        "",
        "| Scenarios | |",
        "|---|---|",
        *(f"| {words} | {scenarios[tag]} |" for tag, words in TAGS.items()),
        f"| All | {scenarios.total()} |",
        "",
        "Those that run do so on a test board in ordinary memory, not on a real machine. Many show",
        "only a part of their rule.",
        "",
    ]
    return "\n".join(lines)


def badge(label: str, message: str) -> str:
    """What shields.io reads to draw a badge."""
    data = {"schemaVersion": 1, "label": label, "message": message, "color": "blue"}
    return json.dumps(data)


def stage(rules: Counter[str], scenarios: Counter[str]) -> None:
    """Writes the pages and the table of contents."""
    parts = expand()
    pages = {"README.md", *(page for part in parts.values() for page in part)}
    summary = ["# Summary", "", "[wall](index.md)", ""]
    for part, names in parts.items():
        summary += [f"# {part}", ""]
        for name in names:
            if name == NUMBERS:
                title = "Numbers"
            else:
                text = (ROOT / name).read_text()
                key = r"^\s*Feature: (.+)$" if name.endswith(".feature") else r"^# (.+)$"
                heading = re.search(key, text, re.MULTILINE)
                if heading is None:
                    sys.exit(f"site: {name} has no title")
                title = heading[1]
            nested = name.startswith(NESTED) and name not in PARENTS
            summary.append(f"{'  ' if nested else ''}- [{title}]({staged(name)})")
        summary.append("")
    for name in sorted(pages):
        target = SRC / staged(name)
        target.parent.mkdir(parents=True, exist_ok=True)
        if name == NUMBERS:
            text = numbers(rules, scenarios)
        elif name.endswith(".feature"):
            text = (ROOT / name).read_text()
            title = re.search(r"Feature: (.+)", text)
            text = f"# {title[1] if title else name}\n\n```gherkin\n{text}```\n"
        else:
            text = relink((ROOT / name).read_text(), name, pages)
        target.write_text(text)
    (SRC / "SUMMARY.md").write_text("\n".join(summary))
    shutil.copy(ROOT / "logo.png", SRC / "logo.png")


class Page(HTMLParser):
    """The links and the anchors of one page."""

    def __init__(self) -> None:
        super().__init__()
        self.links: list[str] = []
        self.anchors: set[str] = set()

    def handle_starttag(self, tag: str, attrs: list[tuple[str, str | None]]) -> None:
        """Keeps what the tag points to, and its name."""
        for key, value in attrs:
            if value and key == "id":
                self.anchors.add(value)
            if value and (tag, key) in {("a", "href"), ("img", "src")}:
                self.links.append(value)


def dead_links() -> list[str]:
    """Links between pages of the book that lead nowhere."""
    pages: dict[Path, Page] = {}
    for file in BOOK.rglob("*.html"):
        pages[file] = Page()
        pages[file].feed(file.read_text())
    dead = []
    for file, page in pages.items():
        if file.name in {"404.html", "print.html", "toc.html"}:
            continue
        for link in page.links:
            if re.match(r"[a-z]+:", link):
                continue
            name, _, anchor = unquote(link).partition("#")
            target = Path(os.path.normpath(file.parent / name)) if name else file
            if target.is_dir():
                target /= "index.html"
            known = pages.get(target)
            if not target.exists() or (anchor and known and anchor not in known.anchors):
                dead.append(f"{file.relative_to(BOOK)}: {link}")
    return dead


def main() -> None:
    """Builds the site in target/site/book."""
    shutil.rmtree(SITE, ignore_errors=True)
    SRC.mkdir(parents=True)
    rules, scenarios = count()
    stage(rules, scenarios)
    shutil.copy(ROOT / "docs" / "book.toml", SITE / "book.toml")
    shutil.copytree(ROOT / "docs" / "theme", SITE / "theme")
    subprocess.run(["mdbook", "build", str(SITE)], check=True)
    proven = rules["PROVEN"] + rules["ENFORCED"]
    (BOOK / "rules.json").write_text(badge("rules with a proven decision", f"{proven} of {rules.total()}"))
    message = f"{scenarios['runs']} of {scenarios.total()}"
    (BOOK / "scenarios.json").write_text(badge("scenarios running", message))
    if dead := dead_links():
        sys.exit("site: dead links\n" + "\n".join(dead))
    print(f"site: OK, {BOOK.relative_to(ROOT)}")


if __name__ == "__main__":
    main()
