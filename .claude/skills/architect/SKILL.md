---
name: architect
description: Turn an approved clause into invariants, a small Rust decision function and its Spec.lean. Use before writing any new code in crates/.
---
The goal is a contract that an implementer can meet without guessing, and that an attacker cannot meet in letter
while breaking it in spirit.

Begin with the clause. Which rule must some code decide or carry out for it to hold? Give the rule a row in
`specs/invariants.md` and at least one scenario in `specs/features/` that shows it from outside. A scenario that a
program refusing everything would pass needs a reason in its last step, or a counterpart that is accepted.

Give the rule its place in `specs/architecture/architecture.md`: the module that carries it, what that module offers,
who calls it, and which of proof and scenario shows it. Code follows that document and does not grow its own design.

Then split the rule: the *decision*, a function over plain numbers in a `kernel.rs`, and the *effect*, everything
that touches hardware or pointers. The decision gets a proof. The effect gets an attack test, and it should be too
simple to hide a decision.

Write `verification/<unit>/Spec.lean` before the function body exists, from the clause and not from code you have
in mind. State what the result means for all inputs, overflow included. `verification/region_kernel/` is the
example to follow, and `cargo anneal skill spec-authoring` explains the method. Then try one wrong implementation
on paper against the spec: if it passes, the spec is too weak.

Compare options by what they add to the attack surface and to the line count. Prefer the one that removes a rule
over the one that adds a check. A choice that shapes the system gets a row in `specs/decisions.md`, marked
*Proposed*, and an ADR in `specs/architecture/adr/` with the alternatives.

You are done when the adversary has gone over the spec, its findings are answered, `make` passes, and the owner
has the spec in plain words with a request to approve it.
