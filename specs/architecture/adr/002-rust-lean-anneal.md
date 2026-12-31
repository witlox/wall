# ADR-002: Rust, with Lean and Anneal from the first step

**Status**: Accepted for Lean and Anneal from the start. Rust for all our code and the pinned version are proposed
**Log**: 8, 11, 12
**Clauses**: all

## Context

In kiseki the proofs came later in the project. Mistakes in what is meant are cheapest before there is code.

## Decision

What isolation means is stated and proved in Lean first. Each decision in the code is a small Rust function over
plain numbers, with a contract in Lean that the owner approves, and Anneal proves the compiled function against it.
Anneal is pinned at 0.2.0-alpha.17.

## Alternatives

- **Proofs later.** Tried in kiseki, and the reason for this decision.
- **Tests only.** They show the cases somebody thought of. We keep them for what no proof covers.
- **A newer Anneal.** alpha.19 exists and was not tried.

## Consequences

- Anneal cannot reason about pointers, slices or assembly here. So decisions go into `kernel.rs` files, and the code
  around them, which carries them out, is checked by tests and review.
- Each new function costs a contract, a proof and an approval.
- We depend on alpha software. A proof may say less than it seems to (A4 in the theorem).
