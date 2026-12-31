#!/usr/bin/env python3
"""Fast gates that keep words, proofs and code in step. No Lean needed.

check.py                the gates
check.py --self-test    breaks a copy in every way below and expects each to be caught
check.py --hook         the gates, as a Claude Code stop hook: exit 2 sends Claude back once
check.py --require-approval   also requires that the owner approved the statement files
check.py --approve      records approval; for the owner to run, not for Claude
"""
import hashlib, json, pathlib, re, shutil, subprocess, sys, tempfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
STATUSES = ("SPECIFIED", "MODELLED", "PROVEN", "ENFORCED")
# Decision 54: everything of ours that runs in the monitor counts together.
CAPS = {"the monitor": (("region", "tables", "plan", "wall", "monitor"), 2000), "the engine": (("engine",), 2000)}
ID = r"I-[A-Z]\d+"
WHEN = ("@runs", "@waits-code", "@waits-monitor", "@waits-hardware")


def code(path):
    """Source without comments and without the test module."""
    text = path.read_text().split("#[cfg(test)]")[0]
    return "\n".join(l for l in text.splitlines() if l.strip() and not l.strip().startswith("//"))


def statement_files():
    return sorted([ROOT / "specs/theorem.md", *ROOT.glob("verification/*/Statement.lean"),
                   *ROOT.glob("verification/*/Spec.lean")])


def digests():
    return {str(p.relative_to(ROOT)): hashlib.sha256(p.read_bytes()).hexdigest()
            for p in statement_files()}


def gates():
    errors = []
    manifest = json.loads((ROOT / "verification/manifest.json").read_text())
    lean = "".join((ROOT / f"verification/{part}/{n}.lean").read_text()
                   for part in ("theorem", "bridge") for n in ("Statement", "Proof"))
    clauses = set(re.findall(r"^\| \*\*\(([A-Z])\)\*\*", (ROOT / "specs/theorem.md").read_text(), re.M))
    sources = [p for p in ROOT.glob("crates/*/src/**/*.rs")]

    # 1. Every invariant row parses, names a clause, and has evidence for its status.
    text = (ROOT / "specs/invariants.md").read_text()
    rows = [l for l in text.splitlines() if re.match(r"\|\s*`?I-", l)]
    seen, covered = set(), set()
    for row in rows:
        cells = [c.strip() for c in row.strip("|").split("|")]
        if len(cells) != 5 or not re.fullmatch(ID, cells[0]) or cells[3] not in STATUSES:
            errors.append(f"invariants.md: cannot read row: {row[:70]}")
            continue
        name, _, clause, status, evidence = cells
        if name in seen:
            errors.append(f"{name}: defined twice")
        seen.add(name)
        covered.add(clause)
        if clause not in clauses:
            errors.append(f"{name}: clause ({clause}) is not in theorem.md")
        kinds = set()
        for kind, value in re.findall(r"(lean|unit|code|test):([\w./:]+)", evidence):
            kinds.add(kind)
            if kind == "lean":
                *parents, last = value.split(".")
                ok = re.search(rf"^(def|theorem|structure|inductive|abbrev) {re.escape(value)}(?![\w.])", lean, re.M)
                # A field counts only in the structure that the evidence names.
                block = parents and re.search(rf"^structure {parents[-1]}\b.*?(?=\n\S)", lean, re.M | re.S)
                ok = ok or block and re.search(rf"^  {last}\b.* :", block[0], re.M)
            elif kind == "unit":
                ok = value in manifest["units"]
            else:
                path, _, item = value.partition("::")
                ok = (ROOT / path).is_file() and item and re.search(
                    rf"fn {re.escape(item)}\b", (ROOT / path).read_text())
            if not ok:
                errors.append(f"{name}: evidence {kind}:{value} does not exist")
        need = {"SPECIFIED": set(), "MODELLED": {"lean"}, "PROVEN": {"unit"},
                "ENFORCED": {"code", "test"}}[status]
        if need - kinds:
            errors.append(f"{name}: {status} needs {sorted(need - kinds)}")
    if not rows:
        errors.append("invariants.md: no rows found")
    for clause in sorted(clauses - covered):
        errors.append(f"theorem.md: clause ({clause}) has no invariant")

    # 2. Every invariant named anywhere is defined.
    for path in [*sources, *ROOT.glob("verification/**/*.lean"), *ROOT.glob("*.md"), *ROOT.glob("specs/**/*.md"),
                 *ROOT.glob("docs/**/*.md")]:
        for name in sorted(set(re.findall(rf"\b{ID}\b", path.read_text())) - seen):
            errors.append(f"{path.relative_to(ROOT)}: {name} is not defined")

    # 3. Every kernel has a unit, every kernel function a caller, and no copies.
    requests = {u: json.loads((ROOT / f"verification/{u}/request.json").read_text())
                for u in manifest["units"]}
    on_disk = {p.parent.name for p in ROOT.glob("verification/*/request.json")}
    if on_disk != set(manifest["units"]):
        errors.append(f"manifest.json and verification/ differ: {sorted(on_disk ^ set(manifest['units']))}")
    proven = {(ROOT / "verification" / u / r["compilation"]["source_root"] / r["compilation"]["crate_root"]).resolve()
              for u, r in requests.items()}
    for path in [p for p in sources if p.name.endswith("kernel.rs")]:
        if path not in proven:
            errors.append(f"{path.relative_to(ROOT)}: no verification unit")
        others = "\n".join(code(p) for p in sources if p != path)
        for fn in re.findall(r"pub (?:const )?fn (\w+)", code(path)):
            if not re.search(rf"\b{fn}\(", others):
                errors.append(f"{path.relative_to(ROOT)}: {fn} is proven but nothing calls it")
    for path in ROOT.glob("verification/**/*.rs"):
        errors.append(f"{path.relative_to(ROOT)}: Rust copies are not allowed here")

    # 4. No holes in the proofs.
    for word in ("sorry", "native_decide", "axiom "):
        for path in ROOT.glob("verification/**/*.lean"):
            if re.search(rf"^(?!\s*--).*\b{word}", path.read_text(), re.M):
                errors.append(f"{path.relative_to(ROOT)}: contains {word.strip()}")

    # 5. Size.
    for part, (crates, cap) in CAPS.items():
        size = sum(len(code(p).splitlines()) for c in crates for p in ROOT.glob(f"crates/{c}/src/**/*.rs"))
        if size >= cap:
            errors.append(f"{part}: {size} lines, the cap is {cap}")
    counted = {c for crates, _ in CAPS.values() for c in crates} | {"acceptance"}  # which only tests
    for crate in sorted({p.name for p in ROOT.glob("crates/*") if p.is_dir()} - counted):
        errors.append(f"crates/{crate}: counts for no cap in check.py")

    # 6. Every rule has a scenario, and every scenario names a rule and says whether it runs.
    told = set()
    for path in sorted(ROOT.glob("specs/features/*.feature")):
        tags = []
        for line in map(str.strip, path.read_text().splitlines()):
            if line.startswith("@"):
                tags += line.split()
            elif re.match(r"(Scenario( Outline| Template)?|Example):", line):
                rules = {t[1:] for t in tags if re.fullmatch("@" + ID, t)}
                where = f"{path.name}: \"{line.partition(': ')[2]}\""
                if not rules:
                    errors.append(f"{where} names no rule")
                errors += [f"{where} names {r}, which no table has" for r in sorted(rules - seen)]
                if len([t for t in tags if t in WHEN]) != 1:
                    errors.append(f"{where} needs one of {' '.join(WHEN)}")
                told |= rules
                tags = []
    errors += [f"{name}: no scenario" for name in sorted(seen - told)]
    return errors


def approval():
    path = ROOT / "specs/approved.json"
    known = json.loads(path.read_text()) if path.exists() else {}
    return [f"{f}: {'changed since the owner approved it' if f in known else 'not approved by the owner yet'}"
            for f, d in digests().items() if known.get(f) != d]


def self_test():
    def edit(path, old, new):
        def apply(root):
            p = root / path
            text = p.read_text()
            assert old in text, (path, old)
            p.write_text(text.replace(old, new, 1))
        return apply

    def add(path, text):
        def apply(root):
            p = root / path
            p.parent.mkdir(parents=True, exist_ok=True)
            p.write_text(text)
        return apply

    inv = "specs/invariants.md"
    first = next(l for l in (ROOT / inv).read_text().splitlines() if l.startswith("| I-"))
    cases = {
        "cannot read row": edit(inv, first, first.replace("| I-", "| I-?", 1)),
        "defined twice": edit(inv, first, f"{first}\n{first}"),
        "is not in theorem.md": edit(inv, "| D |", "| X |"),
        "does not exist": edit(inv, "lean:WF.mapped", "lean:WF.nothing"),
        "needs ['code', 'test']": edit(inv, "| D | SPECIFIED |", "| D | ENFORCED |"),
        "has no invariant": edit("specs/theorem.md", "| **(M)**", "| **(Q)** | x | x |\n| **(M)**"),
        "is not defined": edit("docs/design.md", "\n", "\nI-M99\n"),
        "nothing calls it": edit("crates/region/src/kernel.rs", "pub const fn", "pub const fn unused() {}\npub const fn"),
        "no verification unit": add("crates/region/src/other_kernel.rs", "pub const fn x() {}\n"),
        "Rust copies": add("verification/region_kernel/copy.rs", ""),
        "contains sorry": edit("verification/theorem/Proof.lean", "exact h.wiped g hg", "sorry"),
        "the cap is": add("crates/monitor/src/main.rs", "static X: u8 = 0;\n" * 2000),
        "counts for no cap": add("crates/board/src/lib.rs", ""),
        "differ": add("verification/ghost/request.json", "{}"),
        "names no rule": edit("specs/features/cores.feature", "@I-K1 ", ""),
        "which no table has": edit("specs/features/cores.feature", "@I-K1 ", "@I-K1 @I-K99 "),
        "needs one of": edit("specs/features/cores.feature", "@I-K1 @waits-code", "@I-K1"),
        "I-K1: no scenario": edit("specs/features/cores.feature", "@I-K1 ", "@I-K2 "),
    }
    missed = []
    for expected, apply in cases.items():
        with tempfile.TemporaryDirectory() as tmp:
            copy = pathlib.Path(tmp, "repo")
            shutil.copytree(ROOT, copy, ignore=shutil.ignore_patterns("target", ".git", "receipts", "prototypes"))
            apply(copy)
            run = subprocess.run([sys.executable, copy / "verification/check.py"],
                                 text=True, capture_output=True)
            if run.returncode != 1 or expected not in run.stderr:
                missed.append(f"{expected}: exit {run.returncode} {run.stderr[-200:]}")
    if missed:
        sys.exit("self-test: MISSED\n" + "\n".join(missed))
    print(f"self-test: OK, {len(cases)} defects caught")


if __name__ == "__main__":
    if "--self-test" in sys.argv:
        self_test()
    elif "--approve" in sys.argv:
        (ROOT / "specs/approved.json").write_text(json.dumps(digests(), indent=2) + "\n")
        print("approved:", *digests(), sep="\n  ")
    elif "--hook" in sys.argv:
        repeated = json.load(sys.stdin).get("stop_hook_active")
        problems = gates()
        if problems and not repeated:
            print("check: FAIL\n  " + "\n  ".join(problems), file=sys.stderr)
            sys.exit(2)
    else:
        problems = gates() + (approval() if "--require-approval" in sys.argv else [])
        if problems:
            sys.exit("check: FAIL\n  " + "\n  ".join(problems))
        print("check: OK")
