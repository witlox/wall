# Status

The only file that describes the current state. Rewrite it, do not append. History is in git.

**Phase 2, the monitor on the test board**, slice 2 of [the architecture](../specs/architecture/architecture.md). The
owner has approved the theorem, the bridge and all four contracts.

| Phase | Done when | State |
|---|---|---|
| 0. Meaning | the "Ask first" questions in `specs/SEED.md` are answered, the theorem file covers them, the owner ran `make approve` | done |
| 1. Bridge | the contracts of the functions are shown to add up to the theorem, for bricks with memory and cores, and the owner approved them | done |
| 2. Monitor on the test board | slices 2 and 3: a signed plan boots, bricks end, plans are handed over | begun |
| 3. Monitor | slices 4 to 8: two bricks on one real Zen 4 machine, several cores each, one device behind the IOMMU, all attacks fail | the last part needs the machine |
| 4. Engine, process mode | slice 9: `prototypes/unbox` rebuilt as `crates/engine`: signed plan, system call list, attack tests | open |
| 5. Review | someone outside the project has reviewed the monitor | open |

Nothing can be started on a machine yet: there is no program that boots, and no engine. What exists is the part that
decides. Given a signed plan and a machine, `wall::boot` checks the signature and the whole plan, builds the page
tables, writes the record, wipes memory and starts the bricks. The only machine it has met is a test board in ordinary
memory, which stops the test at a wipe of memory in use, a start before the record, or tables outside the monitor's
memory.

The decisions in it are proved against contracts that the owner approved, eight functions in four units. The code around
them is tested, not proved. The bridge in `verification/bridge/` proves that a monitor which uses the functions as
described there takes only steps that the theorem allows, and that no core can reach memory of another brick or a page
table.

Next is slice 3: bricks end, the control brick hands over a plan, and the power fails at any step. Decision 51 can wait
until devices. Decisions 57 to 59 wait for the owner.

Known weak spots:
- Many scenarios wait for code, for the monitor or for a real machine, and many show only a part of their rule. The
  [current numbers](https://witlox.github.io/wall/numbers.html) are counted from the files.
- Nothing ends a brick yet. `wall` already has the lines for that, and for plans that arrive while bricks run, but at
  boot nothing runs. Unit tests cover `changes`, and nothing covers those lines in `follow` and `build`. Of 62 planted
  faults the tests catch 56, five of the others are in these lines and one changes nothing. A review found 14 faults
  like these in tests that we had called good.
- The monitor does not keep a copy of the control brick's program yet, so it could not start it again (`I-S6`, slice 3).
- When bricks run, a program in memory that one of them can reach has to be refused. That check is not written (slice
  3).
- `boot` needs more than 96 KB of stack in a release build, and 128 KB were enough. The monitor has to reserve that,
  with a page behind it that stops an overflow (slice 4).
- The record holds the number, the digest and the key of a plan. The monitor it names and the lowest monitor number,
  which `I-S5` asks for as well, are missing (slice 8).
- The test board is ours, like the code. If we misread the manual, both can be wrong in the same way.
- The libraries for signatures and digests are trusted. They call themselves pre-release (decision 56).
- The proofs for `region_kernel` and `page_kernel` cover one region or two. The loops in `admit` that go through all of
  them are tested, not proved. `admit` relies on its caller to list all memory of the monitor and what is usable.
- The bridge assumes that the code around the functions behaves as W1 to W8 in the architecture say. Scenarios show a
  part of that for the start of a machine, and nothing yet for the end of a brick.
- The bridge has no channels and no devices. It does not say that a brick finds its memory where the plan puts it, nor
  which plan is accepted. The list is at the top of `bridge/Statement.lean`.
- The bridge and the scenarios use models of the page tables that we wrote ourselves, the second from the manuals of
  2021 (CPU) and 2007 (IOMMU).
- No CPU and no IOMMU has walked these tables yet.
- `build` accepts a region at addresses that the IOMMU does not translate for a device, such as 0xFEE00000 (decision
  51).
- `build` trusts its caller for a few things, listed in its comment.
- `admit` accepts memory only inside what its caller calls usable. Nothing reads that from the firmware yet, and a brick
  cannot be given registers of a device yet (`I-E5`).
- The proofs were checked with Anneal 0.2.0-alpha.17 on x86-64 Linux only.
- No model covers when the monitor reads a plan, or that the plan that starts is the one that was accepted. Scenarios
  show it for the start of the machine.
- Of clause (K), only that no core goes to two bricks and that the monitor does not stop a brick without a reason is
  proved, in the bridge. Interrupts between bricks and clause (F) are not in any model.
- The model compares a program with the plan in one step. The monitor has to compare digests after the old brick and its
  devices have lost access (`I-R3`, G4). `boot` compares them, but no brick has ended before that yet.
- That the monitor can end a brick that does not cooperate is assumed and not tested (`T6`).
- Time is not promised: a neighbour can slow a brick down and learn from timing (decision 22).
