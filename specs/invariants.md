# Invariants

One row per rule. `verification/check.py` reads this table and fails when a row claims more than its evidence.

| Status | Means | Evidence it needs |
|---|---|---|
| SPECIFIED | written down | none |
| MODELLED | stated and used, or proved, in the Lean model | `lean:` |
| PROVEN | the compiled Rust decision is proved with Anneal | `unit:` |
| ENFORCED | real code applies it, and a test fails without it | `code:` and `test:` |

They are different things. A proof does not mean that anything calls the function, and a test does not mean that
the rule is right. Raise a status only when the evidence for it exists.

| ID | Rule | Clause | Status | Evidence |
|---|---|---|---|---|
| I-M1 | A brick's second-stage tables map only frames the brick holds | M | MODELLED | lean:WF.mapped lean:mapped_is_needed |
| I-M2 | No address is in two regions of a plan | M | PROVEN | unit:region_kernel code:crates/region/src/lib.rs::admit test:crates/region/src/lib.rs::one_shared_byte_is_refused_in_either_order |
| I-M3 | The monitor's own memory is held by no brick | M | MODELLED | lean:Owner.holds |
| I-D1 | A device reaches only memory that the brick holding it reaches | D | MODELLED | lean:WF.dma lean:dma_is_needed |
| I-D2 | A device's interrupts reach only cores of the brick that holds it | D | SPECIFIED | |
| I-D3 | A device is reset before another brick gets it | D | SPECIFIED | |
| I-D4 | A device is handed over only when nothing outside the plan shares its IOMMU group | D | SPECIFIED | |
| I-R1 | A free frame holds nothing | R | MODELLED | lean:WF.wiped lean:wiped_is_needed |
| I-R2 | Registers, caches and cached table entries of a brick are cleared before its cores or memory are used again | R | SPECIFIED | |
| I-E1 | A plan is accepted only if every region is inside the machine and made of free frames | E | PROVEN | unit:region_kernel lean:Admit.onlyFree code:crates/region/src/lib.rs::admit test:crates/region/src/lib.rs::a_region_that_would_wrap_is_refused |
| I-E2 | What a running brick has never grows | E | MODELLED | lean:envelope_never_grows |
| I-C1 | A channel has exactly two ends | C | MODELLED | lean:shared_is_connected |
| I-C2 | When one end stops, the channel stays for the end that runs, with its content | C | MODELLED | lean:channel_survives |
| I-C3 | Each end treats what is in the channel as hostile input, also what an earlier brick left there | C | SPECIFIED | |
| I-C4 | A channel is joined only by a brick with the name of its missing end, while the other end runs | C | MODELLED | lean:Admit.joinsOwn lean:stranger_is_refused |
| I-K1 | Two bricks never share a physical core, nor its hyperthreads | K | SPECIFIED | |
| I-K2 | A brick cannot interrupt, stop or reset a core it does not hold | K | SPECIFIED | |
| I-K3 | Cores and memory are never promised twice | K | SPECIFIED | |
| I-F1 | A trap into the monitor that the hardware does not strictly need ends the brick | F | SPECIFIED | |
| I-F2 | A channel behind a filter opens only after the filter's rules are loaded | F | SPECIFIED | |
| I-F3 | The monitor starts nothing when a hardware boundary it needs is missing or off | F | SPECIFIED | |
| I-F4 | A brick has no call into the monitor | F | MODELLED | lean:Action |
| I-S1 | Only a plan with a valid signature starts, with an image that matches its digest | S | SPECIFIED | |
| I-S2 | What the plan does not name does not exist for the brick | S | SPECIFIED | |
| I-S3 | The monitor looks for a new plan only when a brick ends, and only in the place of the control brick | S | SPECIFIED | |
| I-S4 | A plan older than the last one accepted is refused, although its signature is valid | S | SPECIFIED | |
| I-S5 | Each accepted plan is recorded in the TPM before its bricks start | S | SPECIFIED | |

`I-K2` and `I-F2` exist because a prototype got them wrong first: one brick could stop its neighbour's core, and a
firewall that failed to load let everything through.
