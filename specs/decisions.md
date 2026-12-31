# Decisions

One log, newest last. Add rows and do not rewrite them: a changed decision gets a new row that names the old one.
*Owner* means the owner said it. *Proposed* means it is Claude's suggestion or reading, and the owner can still
turn it down.

| # | Date | Decision | By | Why |
|---|---|---|---|---|
| 1 | 2026-12-28 | Only boundaries the hardware vendor builds. No emulated machine on top | Owner | the vendor patches its boundary quickly, and nobody wants to patch an extra layer |
| 2 | 2026-12-28 | The input is an existing Dockerfile, Helm chart or similar. Run its program natively | Owner | no reinvented wheel |
| 3 | 2026-12-28 | Neutral towards orchestrators | Owner | what sits on top may change |
| 4 | 2026-12-28 | A brick does what it wants inside its envelope. No privileged mode | Owner | it has its handles, so there is nothing more to give |
| 5 | 2026-12-28 | The network is a handle, and stock Linux does the filtering | Owner | use the power of Linux |
| 6 | 2026-12-28 | Start and stop only. A new size is a new brick | Owner said "simple wins, minimal surface". The reading is *proposed* | live growth needs calls into the monitor |
| 7 | 2026-12-28 | AMD Zen 4 and later first. One full GPU per brick. No Intel network cards | Owner | common hardware, and AVIC confines interrupts between cores |
| 8 | 2026-12-28 | Lean and Anneal from the first step, not added later | Owner | in kiseki they came later in the project |
| 9 | 2026-12-28 | Two handle kinds: a device, or a channel with two ends | Proposed | fewer kinds, fewer rules to prove |
| 10 | 2026-12-28 | Size caps in the checks: engine 2,000 lines, monitor 1,000. Stop at 2,000 or at the first emulated device | Proposed | "small" only stays true when it is measured |
| 11 | 2026-12-28 | Our own code is Rust | Proposed, the owner asked "rust only?" | Anneal proves Rust |
| 12 | 2026-12-28 | Pin Anneal at 0.2.0-alpha.17 | Proposed | the version kiseki uses. alpha.19 exists and was not tried |
| 13 | 2026-12-28 | Apache-2.0, name `kekkai` | Proposed | same licence as kiseki, whose Lean helper lemmas are reused |
| 14 | 2026-12-28 | A channel stays when one end stops, and a replacement with the same name joins it | Owner | bricks will share a network card, so restarting both ends would restart everything |
| 15 | 2026-12-28 | New plans load kexec style. A brick ending is the only trigger. The monitor then checks a signed plan and starts the group it names, while everything else keeps running. Only a new monitor needs a reboot | Owner, on Claude's proposal | a reboot for each change is painful, and this adds no call |
| 16 | 2026-12-28 | The project is `wall` and a unit is a `brick`. Replaces the name in 13 | Owner said "maybe simply". Applied on that | brutish and simple. It also ends the confusion with Anneal's "verification unit" |
| 17 | 2026-12-28 | Tyche is no longer the fallback. Changes the stop rule in 10 | Proposed, after the owner found it too complicated | about 10,000 lines, and no AMD version in its paper |
| 18 | 2026-12-28 | The command is `bricks` | Owner | all the bricks in the wall. Linux already has a `wall` command |
| 19 | 2026-12-28 | The orchestrator is an ordinary brick, and it is the control brick. It ends itself to hand over a plan. No separate courier brick | Owner, on Claude's proposal | its restart touches no other brick, so a courier would only be one more part |
| 20 | 2026-12-28 | Bricks do not survive a replacement of the monitor. That is a reboot | Owner, on Claude's proposal | a live handover is new code in the most trusted place |
