# Verification

How a sentence about isolation becomes a proof about compiled code, and what checks it. If Lean is new to you, start
with [docs/lean.md](../docs/lean.md).

## How the proof reaches the code

```
specs/theorem.md            words, approved by the owner
theorem/Statement.lean      the same in Lean, approved by the owner
theorem/Proof.lean          the claims follow from the rules WF and Admit
bridge/Statement.lean       how the functions are used, and that this is enough, for the owner to approve
bridge/Proof.lean           a monitor that uses them so takes only steps of the theorem's machine
specs/invariants.md         each rule, and how far it has got
<unit>/Spec.lean            what a few Rust functions must decide, approved by the owner
<unit>/Proof.lean           the compiled functions decide exactly that
crates/**/kernel.rs         the functions, which other code has to call
attack tests                the hardware does what the axioms say
```

Two limits shape the code. First, Anneal reasons about functions over plain numbers, without pointers, and its authors
call it alpha software. Every decision therefore goes into a small `kernel.rs`, and the code that writes registers and
tables only carries decisions out. Second, no proof here covers that carrying out: assembly, the page-table writes and
the hardware itself. `build` in `crates/tables`, which fills the page tables, is tested on examples, and `boot` in
`crates/wall` on a test board in ordinary memory. The rest does not exist yet, and attack tests and review are to cover
it.

How far each rule has got is a status in [specs/invariants.md](../specs/invariants.md), which also says what each status
means.

## Commands

| Command | Does | Takes |
|---|---|---|
| `make check` | the gates below, then their self-test | seconds |
| `make test` | formatting, clippy, Rust tests | seconds |
| `make` | both, the theorem and the bridge | seconds |
| `make verify` | the theorem, the bridge and every unit | about a minute per unit |
| `make approved` | fails while a statement file differs from what the owner approved | seconds |
| `make approve` | records the approval. For the owner only | seconds |

## What the gates catch

`verification/check.py` needs no Lean. It fails when

- an invariant claims a status without the evidence for it, or names evidence that does not exist
- a clause of the theorem has no invariant, or a document, proof or source file names an invariant that is not defined
- a `kernel.rs` has no proof, a proved function has no caller, or Rust is copied into `verification/`
- a proof contains `sorry`, `native_decide` or a new axiom
- the engine, or everything of ours that runs in the monitor, grows past its size cap
- a rule has no scenario in `specs/features/`, or a scenario names no rule or does not say whether it runs

The self-test breaks a copy of the repository in 18 such ways and expects every defect to be caught.

## What the proofs rest on

`verification/verify.py` accepts two of Lean's own axioms, `propext` and `Quot.sound`, and nothing else. Lean checks
the theorem and the bridge, and a second checker, nanoda, replays them. Each `def Name : Prop` in a
`Statement.lean` has to be proved exactly as it stands there. Anneal compiles the functions from `crates/`
and checks the proofs against the result. No proof covers the assumptions A1 to A6 in
[specs/theorem.md](../specs/theorem.md) or the code around the proved functions, such as the loops in `admit` and
`build`. What that code has to do is written down as W1 to W9 in
[the architecture](../specs/architecture/architecture.md), and scenarios have to show it. The bridge uses W1 to W8. It
leaves out channels, devices, and which plan is accepted. Its `Statement.lean` lists all that it leaves out.

## Approval

A proof is worth as much as the claim it proves, so the owner approves the claims: `specs/theorem.md`, every
`Statement.lean` and every `Spec.lean`. `make approve` stores their hashes in `specs/approved.json`, and `make
approved` fails after any change to them.

## CI

[ci](../.github/workflows/ci.yml) runs `make check test` in one job and `make verify` in another, for each
push to `main` and each pull request. It does not run `make approved` or the prototypes.
[docs](../.github/workflows/docs.yml) builds the website and fails on a dead link. [release](../.github/workflows/release.yml)
is started by hand, runs all checks and `make approved`, and then tags a version.
