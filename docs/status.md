# Status

The only file that describes the current state. Rewrite it, do not append. History is in git.

**Phase 1, bridge.** The owner approved the theorem, `Statement.lean` and `region_kernel/Spec.lean` on 2026-12-31.

| Phase | Done when | State |
|---|---|---|
| 0. Meaning | the "Ask first" questions in `specs/SEED.md` are answered, the theorem file covers them, the owner ran `make approve` | done |
| 1. Bridge | an accepted plan (`region::admit`) is shown to satisfy `Admit` in the model, and (K) and (F) are in the model | open |
| 2. Engine, process mode | `prototypes/unbox` rebuilt as `crates/engine`: signed plan, system call list, attack tests | open |
| 3. Monitor | two bricks on one real Zen 4 machine, several cores each, one device behind the IOMMU, all attacks fail | needs the machine |
| 4. Review | someone outside the project has reviewed the monitor | open |

Nothing can be run yet: there is no monitor and no engine. There are two small libraries, `region` and `tables`, that
only tests use. `leaf` and `link` in `tables` are proved against the contract that the owner approved. `build` around
them is tested, not proved, and its interface will change.

The next step is the owner's: read [architecture.md](../specs/architecture/architecture.md). No code is written until
then. After that comes slice 1 of its section 7. Decision 51 waits too.

Known weak spots:
- Of the 84 scenarios in `specs/features/`, 14 run. 26 wait for code, 34 for the monitor and 10 for a real machine.
  Many show only a part of their rule.
- The proof for `region_kernel` covers the comparison of two regions. The loop in `admit` that calls it for all
  pairs is tested, not proved. It relies on its caller to list all memory in use.
- `admit` compares addresses, not frames: it accepts two regions that share one 4 KB frame (`I-E4`).
- That the words of `leaf` and `link` keep a page walk inside a brick was proved in a scratch file. It uses an axiom
  that this repository does not allow (`Classical.choice`), so it is not here. The scenarios check it on examples,
  with a model of the hardware that we wrote from the manuals of 2021 (CPU) and 2007 (IOMMU).
- The scenarios that run call one library each. They show nothing yet about how the parts work together.
- Nothing proves that the contracts of the Rust functions add up to the rules of the theorem.
- No CPU and no IOMMU has walked these tables yet.
- `build` accepts a region at addresses that the IOMMU does not translate for a device, such as 0xFEE00000 (decision
  51).
- `build` trusts its caller for five things, listed in its comment. Nothing ties its regions to the ones that
  `admit` checked.
- `admit` knows one upper limit for addresses. It accepts a region over the registers of an interrupt controller or in
  PCI configuration space (`I-E5`).
- The size cap counts `crates/monitor` only. `crates/region` and `crates/tables` will also run in the monitor.
- The proofs were checked with Anneal 0.2.0-alpha.17 on x86-64 Linux only.
- The rules for signed plans (`I-S1` to `I-S7`, `I-S9` to `I-S18`) are words only, and nothing models when the monitor
  reads a plan.
- The model compares a program with the plan in one step. The monitor will compare digests, after the old brick and its
  devices have lost access (`I-R3`, G4). No code does that yet.
- That the monitor can end a brick that does not cooperate is assumed and not tested (`T6`).
- Time is not promised: a neighbour can slow a brick down and learn from timing (decision 22).
