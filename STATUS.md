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

Next: `/analyst`, starting with question 1 in `specs/SEED.md`.

Known weak spots:
- The proof for `region_kernel` covers the comparison of two regions. The loop in `admit` that calls it for all
  pairs is tested, not proved.
- The proofs were checked with Anneal 0.2.0-alpha.17 on x86-64 Linux only.
- The rules for signed plans (`I-S1` to `I-S5`) are words only, and nothing models when the monitor reads a plan.
- CI has not run yet.
