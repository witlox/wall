# ADR-010: One line of steps, with the hardware behind an interface

**Status**: Accepted (54). What 57 to 59 say about it is proposed
**Log**: 52, 53, 54, 56, 57, 58, 59
**Clauses**: S, F, R

## Context

The proofs cover small functions over numbers. The code that calls them, in the right order and for every brick, is not
proved, and a mistake there breaks the wall just as well. It also has to be tested long before there is a machine.

## Decision

The monitor acts at two moments, when the machine boots and when a brick ends. Both lead to the same line of steps:
trust, read, check, look at the programs, record, end, prepare, run. Only the steps before the record can refuse. The
result of each of them is a type that only its own module can make.

Everything that touches hardware is behind one interface, `Board`. The crate `wall` has the steps and no `unsafe` code.
The monitor for AMD implements `Board`, and so does a test board in ordinary memory. The scenarios go through the same
entry points as a real machine.

## Alternatives

- **The engine first.** It is useful sooner, but it does not test the part that carries the promise.
- **Start with code for the machine.** Then nothing runs without the hardware, and every test is a manual one.
- **Prove the steps too.** Anneal handles no pointers, slices or loops over them. The bridge says what the steps have
  to do, and tests show it.

## Consequences

- The test board is ours, like the code. If we misread the manual, both can be wrong in the same way.
- What is behind `Board` decides nothing, so reviewers can read it against the manual.
- The monitor uses outside code for digests and signatures only.
- A new feature needs a place in this line, or it does not get in.
