#!/usr/bin/env python3
"""Checks every proof listed in manifest.json. Needs cargo-anneal and its toolchain.

verify.py            theorem, bridge and all units
verify.py theorem    the theorem only (seconds)
verify.py bridge     only that the contracts add up to the theorem (seconds)
verify.py NAME       one unit
"""
import json, os, pathlib, re, subprocess, sys, tempfile

HERE = pathlib.Path(__file__).resolve().parent
os.chdir(HERE)  # Lean refuses files outside the current directory
MANIFEST = json.loads((HERE / "manifest.json").read_text())
AXIOMS = {"propext", "Quot.sound"}


def fail(message):
    sys.exit(f"verify: FAIL: {message}")


def lean_bin():
    if "LEAN_BIN" in os.environ:
        return pathlib.Path(os.environ["LEAN_BIN"]).parent
    cache = pathlib.Path(os.environ.get("XDG_CACHE_HOME", pathlib.Path.home() / ".cache"))
    found = sorted(cache.glob("anneal/toolchain/*/lean/bin/lean"))
    if len(found) != 1:
        fail(f"expected one Anneal toolchain, found {len(found)}; run `make setup` or set LEAN_BIN")
    return found[0].parent


def theorem():
    lean("theorem", {n: (HERE / f"theorem/{n}.lean").read_text() for n in ("Statement", "Proof")},
         MANIFEST["theorems"])


def bridge():
    modules = {n: (HERE / f"theorem/{n}.lean").read_text() for n in ("Statement", "Proof")}
    # Every contract calls its namespace `Spec`. Side by side, each needs its own name.
    for unit in MANIFEST["contracts"]:
        name = unit.removesuffix("_kernel").capitalize() + "Spec"
        modules[name], count = re.subn(r"^(namespace|end) Spec$", rf"\1 {name}",
                                       (HERE / unit / "Spec.lean").read_text(), flags=re.M)
        if count != 2:
            fail(f"{unit}/Spec.lean: expected one `namespace Spec` and one `end Spec`")
    for n in ("Statement", "Proof"):
        modules[f"Bridge{n}"] = (HERE / f"bridge/{n}.lean").read_text()
    lean("bridge", modules, MANIFEST["bridge"])


def lean(what, modules, names):
    """Compiles the modules in this order, then checks what the last one proves."""
    tools = lean_bin()
    last = list(modules)[-1]
    # `def ReachIsOwn : Prop` in the statement has to be proved as it stands, by `reach_is_own`.
    statement = modules[last.replace("Proof", "Statement")]
    space = re.search(r"^namespace (\S+)", statement, re.M)[1]
    claims = {f"{space}.{c}": f"{space}." + re.sub(r"(?<!^)(?=[A-Z])", "_", c).lower()
              for c in re.findall(r"^def (\w+) : Prop :=", statement, re.M)}
    missing = sorted(set(claims.values()) - set(names))
    if missing or not claims:
        fail(f"{what}: claims without a theorem in manifest.json: {missing}")
    libdir = subprocess.run([tools / "lean", "--print-libdir"], check=True, text=True,
                            capture_output=True).stdout.strip()
    anneal = tools.parents[1] / "share/anneal/prebuilt/lib"
    with tempfile.TemporaryDirectory() as tmp:
        env = {**os.environ, "PATH": f"{tools}:{os.environ['PATH']}",
               "LEAN_PATH": f"{tmp}:{anneal}:{libdir}/lean:{libdir}"}
        for module, text in modules.items():
            source = pathlib.Path(tmp, f"{module}.lean")
            source.write_text(text)
            run = subprocess.run([tools / "lean", "-o", f"{tmp}/{module}.olean", source],
                                 env=env, cwd=tmp, text=True, capture_output=True)
            if run.returncode or run.stdout.strip():
                fail(f"{what}, {module}:\n{run.stdout}{run.stderr}")
        audit = pathlib.Path(tmp, "Audit.lean")
        audit.write_text(f"import {last}\n" + "".join(f"example : {c} := {t}\n" for c, t in claims.items())
                         + "".join(f"#print axioms {n}\n" for n in names))
        run = subprocess.run([tools / "lean", audit], env=env, cwd=tmp, text=True, capture_output=True)
        if run.returncode:
            fail(f"{what}: {run.stdout}{run.stderr}")
        text = re.sub(r"\n\s+", " ", run.stdout)
        for name in names:
            line = next((l for l in text.splitlines() if l.startswith(f"'{name}' ")), None)
            if line is None:
                fail(f"{name} does not exist\n{run.stdout}{run.stderr}")
            used = re.search(r"\[(.*)\]", line)
            extra = set(re.split(r",\s*", used[1])) - AXIOMS if used else set()
            if extra:
                fail(f"{name} rests on {sorted(extra)}")
        # A second, independent checker replays the proofs.
        config = pathlib.Path(tmp, "nanoda.json")
        config.write_text(json.dumps({
            "use_stdin": True, "permitted_axioms": sorted(AXIOMS),
            "unpermitted_axiom_hard_error": True, "nat_extension": True,
            "string_extension": True, "print_success_message": False}))
        export = subprocess.run([tools / "leanexport", last, "--", *names],
                                env=env, cwd=tmp, capture_output=True)
        if export.returncode or not export.stdout:
            fail(f"leanexport: {export.stderr.decode()}")
        replay = subprocess.run([tools / "nanoda_bin", config], input=export.stdout,
                                capture_output=True)
        if replay.returncode:
            fail(f"replay: {replay.stderr.decode()}")
    print(f"verify: {what} OK, {len(claims)} claims and {len(names) - len(claims)} other theorems, checked twice")


def units(names):
    receipts = HERE / "receipts"
    receipts.mkdir(exist_ok=True)
    for name in names:
        (receipts / f"{name}.json").unlink(missing_ok=True)
    with tempfile.NamedTemporaryFile("w", suffix=".json", dir=HERE) as batch:
        json.dump({"schema_version": 1, "units": [
            {"id": n, "request": f"{n}/request.json", "receipt_out": f"receipts/{n}.json"}
            for n in names]}, batch)
        batch.flush()
        run = subprocess.run(["cargo-anneal", "anneal", "verify", "--batch", batch.name,
                              "--batch-jobs", str(min(4, os.cpu_count() or 1))])
    if run.returncode:
        fail("Anneal")
    for name in names:
        receipt = json.loads((receipts / f"{name}.json").read_text())
        if receipt.get("status") != "crate_verified" or receipt.get("taint_reasons") != []:
            fail(f"{name}: {receipt.get('status')} {receipt.get('taint_reasons')}")
        extra = set(receipt["audit"]["axioms"]) - AXIOMS
        if extra:
            fail(f"{name} rests on {sorted(extra)}")
    print(f"verify: units OK, {', '.join(names)}")


if __name__ == "__main__":
    wanted = sys.argv[1:]
    unknown = set(wanted) - {"theorem", "bridge", *MANIFEST["units"]}
    if unknown:
        fail(f"unknown: {sorted(unknown)}")
    if not wanted or "theorem" in wanted:
        theorem()
    if not wanted or "bridge" in wanted:
        bridge()
    chosen = [u for u in MANIFEST["units"] if not wanted or u in wanted]
    if chosen:
        units(chosen)
