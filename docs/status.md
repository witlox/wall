# Status

The only file that describes the current state. Rewrite it, do not append. History is in git.

**Phase 0, meaning.** Nothing is approved yet: `make approved` fails, as it should.

| Phase | Done when | State |
|---|---|---|
| 0. Meaning | the "Ask first" questions in `specs/SEED.md` are answered, the theorem file covers them, the owner ran `make approve` | open |
| 1. Bridge | an accepted plan (`region::admit`) is shown to satisfy `Admit` in the model, and (K) and (F) are in the model | open |
| 2. Engine, process mode | `prototypes/unbox` rebuilt as `crates/engine`: signed plan, system call list, attack tests | open |
| 3. Monitor | two bricks on one real Zen 4 machine, several cores each, one device behind the IOMMU, all attacks fail | needs the machine |
| 4. Review | someone outside the project has reviewed the monitor | open |

The "Ask first" questions are answered. Next: a review of the rules for plans and channels that were added last, and
then the owner reads `specs/theorem.md`, `Statement.lean` and `region_kernel/Spec.lean`, and runs `make approve`.

Known weak spots:
- The proof for `region_kernel` covers the comparison of two regions. The loop in `admit` that calls it for all
  pairs is tested, not proved. It relies on its caller to list all memory in use.
- `admit` compares addresses, not frames: it accepts two regions that share one 4 KB frame (`I-E4`).
- The proofs were checked with Anneal 0.2.0-alpha.17 on x86-64 Linux only.
- The rules for signed plans (`I-S1` to `I-S7`, `I-S9` to `I-S14`) are words only, and nothing models when the monitor
  reads a plan.
- The model compares a program with the plan in one step. The monitor will compare digests, after the old brick and its
  devices have lost access (`I-R3`, G4). No code does that yet.
- That the monitor can end a brick that does not cooperate is assumed and not tested (`T6`).
- Time is not promised: a neighbour can slow a brick down and learn from timing (decision 22).
