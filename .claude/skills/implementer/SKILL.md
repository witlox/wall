---
name: implementer
description: Write the Rust function, its proof and its tests against an approved Spec.lean, or carry a decision out in engine or monitor code.
---
The goal is code that meets a contract that exists already. If `make approved` lists the spec you need, stop and
say so: building on an unapproved claim makes changing it expensive. The same holds for a module or an interface that
`specs/architecture/architecture.md` does not have: change that document first.

Prove the decision: write the function against its `Spec.lean` and close the proof. That shows what it does.
`cargo anneal skill proof-scaling` helps with larger proofs.

Then show the wiring. Change the scenarios you are about to make true from `@waits-...` to `@runs`, write their steps
through the real entry points with only the hardware replaced, and see them fail for the reason you expect. A step that
calls a proven function directly repeats the proof and connects nothing.

Helpers come last, each with a failing unit test first, attacks included, and with the interface from the
architecture.

If the proof does not close, the function may be wrong, the spec may be wrong, or the proof may be hard. Find out
which with a concrete input before you try more tactics. A wrong spec goes back to the architect and the owner.

Show that the checks can fail: break the function in one meaningful way and see both a test and `make verify`
reject it. Put it back, and mention the mutant in the commit message.

You are done when `make` and `make verify` pass, the invariant's status and evidence are updated, the adversary
and the auditor have looked at the change, and `docs/status.md` is right again.
