# wall

A small isolation engine: an existing image runs natively as an isolated brick, inside a boundary the hardware
vendor built. In `docs/`, `brief.md` says why, `design.md` how, and `status.md` where we are.

## Order of work

Meaning before code, and design before code. Three kinds of evidence, each for its own question:

| Question | Answered by |
|---|---|
| Does each decision do the right thing, and do they add up to the theorem? | Lean and Anneal: clause, claim, invariant, `Spec.lean`, proof |
| Are the parts connected, in the right order? | scenarios in `specs/features/`, through the real entry points, with only the hardware replaced |
| Does a helper do its small job? | a unit test, written before the helper |

The order is:

1. **Meaning.** A clause in `specs/theorem.md`, a claim in `Statement.lean`, a proof, an invariant, a scenario.
2. **Architecture.** `specs/architecture/architecture.md` says which module carries the rule, what it offers and who
   calls it. No code without a place there. When code wants another shape, the document changes first.
3. **Proof.** `Spec.lean` for each decision, then the function and its proof.
4. **Wiring.** The scenario changes from `@waits-...` to `@runs` and fails. A step that calls a proven function
   directly repeats the proof and connects nothing.
5. **Helpers.** What the scenario still needs, test first, with the interface from the architecture.

Each step can show that an earlier one was wrong. Then go back and fix the earlier one, because a proof about the
wrong claim is worth less than no proof. A decision that shapes the system gets an ADR in `specs/architecture/adr/` as
well as its row in `specs/decisions.md`.

| Work | Use |
|---|---|
| Find out what is meant | `/analyst` |
| Turn a clause into invariants, a place in the architecture, a kernel and its spec | `/architect` |
| Write code and proof against an approved spec | `/implementer` |
| Attack a spec or a change | the `adversary` agent |
| Check that claims match evidence | the `auditor` agent |
| Say where we are and what is next | `/progress` |

The two agents run in their own context on purpose: whoever wrote something reads it as they meant it. Use the
adversary before a spec goes to the owner, and both before a change is called done.

## Rules and their reasons

- **The owner approves meaning.** `specs/theorem.md`, every `Statement.lean` and every `Spec.lean` change only with
  the owner's yes, recorded by the owner with `make approve`. Without that rule the easy way to a green proof is a
  weaker claim. Say in the commit whether a change makes a claim stronger, weaker, or neither.
- **Specified, modelled, proven and enforced are four different things.** `specs/invariants.md` defines them and
  the checks enforce them. Report a result with the word that fits.
- **Report only what ran.** Give the command and the result. Call an untested thing untested, including anything
  that worked only in an emulator.
- **Decisions live in plain functions over numbers**, in files named `kernel.rs`, since those are what Anneal can
  prove. Code that touches registers, tables or pointers carries a decision out and makes none.
- **Small is a requirement.** Before adding a feature, ask which clause needs it. The caps in
  `verification/check.py` go up only with a row in `specs/decisions.md` from the owner.
- **Borrow before building.** If Linux or a common tool does it already, line that up inside a brick.
- When two sources disagree: `specs/theorem.md`, then `specs/invariants.md`, then `specs/decisions.md`, then
  `docs/design.md`, then code. Say that they disagree and do not quietly pick one.

## Commands

    make            gates, their self-test, clippy, tests, theorem, bridge (seconds)
    make verify     all proofs, about a minute per unit
    make approved   fails while a statement file differs from what the owner approved
    make site       builds the website and checks its links, needs mdbook
    make approve    for the owner only

## With the owner

Ask at most three questions at a time, each with what you would pick and why. When two of the owner's own goals
conflict, name the conflict and leave the choice to them. Say *isolated*, not *jailed*.
