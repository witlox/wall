# Status

The only file that describes the current state. Rewrite it, do not append. History is in git.

**Phase 1, bridge**, which is slice 1 of [the architecture](../specs/architecture/architecture.md). The owner accepted the
architecture on 2026-12-31 and has approved the theorem and the contracts of `region_kernel` and `table_kernel`.

| Phase | Done when | State |
|---|---|---|
| 0. Meaning | the "Ask first" questions in `specs/SEED.md` are answered, the theorem file covers them, the owner ran `make approve` | done |
| 1. Bridge | the contracts of the functions are shown to add up to the theorem, for bricks with memory and cores, and the owner approved them | proved, waits for the owner |
| 2. Monitor on the test board | slices 2 and 3: a signed plan boots, bricks end, plans are handed over | open |
| 3. Monitor | slices 4 to 8: two bricks on one real Zen 4 machine, several cores each, one device behind the IOMMU, all attacks fail | the last part needs the machine |
| 4. Engine, process mode | slice 9: `prototypes/unbox` rebuilt as `crates/engine`: signed plan, system call list, attack tests | open |
| 5. Review | someone outside the project has reviewed the monitor | open |

Nothing can be run yet: there is no monitor and no engine. There are two small libraries, `region` and `tables`, that
only tests use. `leaf` and `link` in `tables` are proved against the contract that the owner approved. `build` around
them is tested, not proved, and its interface will change.

New in Lean: the contracts of `page_kernel` and `wall_kernel`, which have no Rust function yet, and the bridge in
`verification/bridge/`. It proves that a monitor which uses the functions as described there takes only steps that the
theorem allows, and that no core can reach memory of another brick or a page table.

The next step is the owner's: approve the two contracts and `bridge/Statement.lean`. After that comes slice 2: a signed
plan with one brick boots on the test board. Decision 51 can wait until devices, decision 55 comes with the bridge.

Known weak spots:
- Of the 85 scenarios in `specs/features/`, 14 run. 27 wait for code, 34 for the monitor and 10 for a real machine.
  Many show only a part of their rule.
- The proof for `region_kernel` covers the comparison of two regions. The loop in `admit` that calls it for all
  pairs is tested, not proved. It relies on its caller to list all memory in use.
- `admit` compares addresses, not frames: it accepts two regions that share one 4 KB frame (`I-E4`).
- The bridge assumes that the code around the functions behaves as W1 to W8 in the architecture say. No code does yet.
- The bridge has no channels and no devices. It does not say that a brick finds its memory where the plan puts it, nor
  which plan is accepted. The list is at the top of `bridge/Statement.lean`.
- The bridge and the scenarios use models of the page tables that we wrote ourselves, the second from the manuals of
  2021 (CPU) and 2007 (IOMMU).
- The scenarios that run call one library each. They show nothing yet about how the parts work together.
- No CPU and no IOMMU has walked these tables yet.
- `build` accepts a region at addresses that the IOMMU does not translate for a device, such as 0xFEE00000 (decision
  51).
- `build` trusts its caller for five things, listed in its comment. Nothing ties its regions to the ones that
  `admit` checked.
- `admit` knows one upper limit for addresses. It accepts a region over the registers of an interrupt controller or in
  PCI configuration space (`I-E5`).
- The proofs were checked with Anneal 0.2.0-alpha.17 on x86-64 Linux only.
- The rules for signed plans are words only, except for the contracts of `I-S4`, `I-S9` and `I-S17`. Nothing models when
  the monitor reads a plan, or that the plan that starts is the one that was accepted.
- Of clause (K), only that no core goes to two bricks and that the monitor does not stop a brick without a reason is
  proved, in the bridge. Interrupts between bricks and clause (F) are not in any model.
- The model compares a program with the plan in one step. The monitor will compare digests, after the old brick and its
  devices have lost access (`I-R3`, G4). No code does that yet.
- That the monitor can end a brick that does not cooperate is assumed and not tested (`T6`).
- Time is not promised: a neighbour can slow a brick down and learn from timing (decision 22).
