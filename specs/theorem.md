# Theorem

What isolation means here. Everything else in `specs/` serves this file: an invariant that serves no clause is
unnecessary, and one that contradicts a clause is wrong. The Lean version is
`verification/theorem/Statement.lean`. The two change together, and only with the owner's approval.

## 1. Definitions

| # | Object | Meaning | In Lean |
|---|---|---|---|
| D1 | Frame | the smallest piece of memory the hardware can protect | `Frame` |
| D2 | Owner | each frame is free, the monitor's, handed over, one brick's, or a channel between two bricks. Handed over means that no brick holds it and it waits for a start with something in it: a brick left it when it stopped, or the monitor put it there | `Owner` |
| D3 | Machine | contents, owners, what each brick's tables allow, who holds each device, what the IOMMU allows | `Machine` |
| D4 | Step | a brick writes, a device writes, a group of bricks starts, a brick stops and may leave some of its own memory for the next, the monitor puts a program into memory that no brick holds | `Action`, `Step` |
| D5 | Request | the bricks that start together, with what each gets, what the plan says is in it, and which running channels each joins | `Request`, `Admit` |
| D6 | Connected | two bricks are the two ends of a channel and both can reach it. A name left on a channel does not count | `Connected` |
| D7 | Foreign to `v` | a step by someone `v` has no channel with, another brick's start or stop, or the monitor filling memory that no brick holds | `Foreign` |
| D8 | View of `v` | the frames `v` reaches, and what is in them. Time is not in it | `SameView` |

A read needs no step of its own: what a brick can learn by reading is its view. An access that the tables refuse is
not a step either: it ends the brick, which is a stop.

## 2. Axioms: what we take from others

| # | Assumed | If it is false |
|---|---|---|
| A1 | The CPU obeys the second-stage tables | nothing here holds. The vendor patches it |
| A2 | The IOMMU does the same for devices | clause (D) fails |
| A3 | Boot starts the unaltered monitor first | an attacker owns the machine before we do. Needs Secure Boot with the owner's key. The record in the TPM shows it to others |
| A4 | The compiler, Lean's kernel and Anneal's reading of compiled Rust are right | a proof may say less than it seems to. Attack tests are the second line |
| A5 | Whoever holds the signing key approves only plans they mean | the plan itself can connect the wrong bricks |
| A6 | Nobody can make a second program with the digest that a plan names | a brick starts with a program nobody signed. The model compares contents, the monitor compares digests |

## 3. Clauses

| Clause | Says | State |
|---|---|---|
| **(M)** Memory | Whatever unconnected bricks do, `v` reaches the same frames with the same contents. Memory that is `v`'s alone is also out of reach of the bricks it has a channel with | proved in the model: `isolation`, `private_kept` |
| **(D)** Devices | The same when they act through their devices. Nobody can take a device from a running brick or change what it reaches | proved in the model: `isolation`, `private_kept`, `devices_kept` |
| **(R)** No residue | A new brick starts with its program and nothing else: all the memory it can reach holds what its plan names, except a channel it joins. What is in that channel can come from every brick that had one of its two names since it was last wiped | proved in the model: `no_residue`. That the plan is a signed one is (S) |
| **(E)** Envelope | A running brick never gains a frame. A plan that does not fit is refused | first half proved in the model: `envelope_never_grows` |
| **(C)** Channels | A channel has two named ends. It can start with one of them while the other is not running, outlives either, and only a brick with the missing name can join it | proved in the model: `channel_survives`, `only_missing_end_joins` |
| **(K)** Cores | No brick runs on, interrupts or stops another brick's core | stated only |
| **(F)** Fail closed | What cannot be checked does not start, and what misbehaves ends | stated only |
| **(S)** Signed plan | Only what the current signed plan names runs. A new plan ends what it no longer names, or fails as a whole. One exception: a plan that names a new monitor ends every brick first, and if that monitor does not accept it, the machine starts again with the old monitor and the old plan | stated only |

(M) read from the side of the brick that acts is integrity. Read from the side of the brick that looks, it is
confidentiality: whatever a neighbour without a channel does, nothing in memory shows it.

**Time is not promised.** A neighbour can slow a brick down and can learn from how long things take, through shared
caches, shared memory bandwidth and power (G5). No clause is broken when that happens.

The claims start from a machine that keeps the rules `WF`. The machine after boot does if the monitor prepared it
(`boot_is_wf`, `I-R5`), and no step breaks them (`rules_kept`).

`isolation_nonvacuous` shows a machine where a brick does act and an unconnected one notices nothing.
`program_arrives` shows a brick that starts with the program its plan names. `mapped_is_needed`, `dma_is_needed`,
`wiped_is_needed`, `check_is_needed` and `device_check_is_needed` each show a machine or request that breaks one rule,
and what goes wrong then. `replacement_joins` replaces one end of a channel while the other keeps running,
`place_is_kept` starts a channel with one end missing, and `stranger_is_refused` shows a brick with another name that
tries.

## 4. Gaps found while stating it

Each needs an answer from the owner or a stronger model before code depends on it.

| # | Gap | Why it matters |
|---|---|---|
| G1 | Closed on 2026-12-28 (decision 14). A channel now outlives one end | what the old brick left in the channel is visible to its replacement. Both ends must start it afresh (`I-C3`) |
| G2 | Decided on 2026-12-28 (decision 15), not modelled. After boot the monitor reads a signed plan when the control brick ends, and only then (decision 25) | the model lets starts happen at any time, so its claims hold for this stricter rule. That the plan is genuine and newest is (S), which is only stated |
| G3 | What a brick passes on through a channel is not covered. What a firewall brick lets through is allowed by its rules, not by this theorem | a filter brick is trusted for what it lets through, and not for the private memory of the bricks it serves |
| G4 | In the model a start and a stop are one step each. Real tables change entry by entry, old entries stay cached, and another core can stop a brick in between | needs a finer model in which wiping and flushing come before reuse. A program that is handed over may be checked only after the old brick and its devices have lost every way to it. Until then `I-F5` asks that the monitor does one start or stop at a time |
| G5 | Closed on 2026-12-31 (decision 22). Time is left out, and section 3 says so | a hostile neighbour may work out a key from cache timing without breaking the theorem. A plan can put bricks on cores that share no last-level cache, which narrows this and does not close it |
| G6 | Closed on 2026-12-31 (decision 21). The monitor takes over the memory that holds the new program, checks it and gives it to the new brick | in the model any brick may leave memory, so the claims also hold for the stricter rule that only the control brick does. The check itself is code in the most trusted place, and it has to cover all the memory that is handed out, not only the program |
| G7 | Decided on 2026-12-31 (decision 24), partly modelled. When the control brick ends without a valid plan, the monitor starts it again, alone, from the last accepted plan | proved in the model: such a start is accepted if nothing else starts or stops in between, and gives back the memory, the devices and each channel it had whose other end runs, and no more (`comes_back`, `comes_back_whole`, `comes_back_with_no_more`, `comes_back_with_no_more_devices`). Which plan was accepted last is not in the model. A channel whose other end has ended too is wiped and does not come back |
| G8 | Decided on 2026-12-31 (decision 30), not modelled. The plan is the machine's configuration file, and the monitor reads it at boot too | whoever can write to the boot disk can keep the machine from starting. As long as A3 holds they cannot make it run what nobody signed (G10) |
| G10 | Decided on 2026-12-31 (decision 37), not modelled. The firmware starts only a monitor that the owner signed, and the plan names the monitor that applies it | a brick that can write to the boot disk cannot replace the monitor, and an old monitor does not run under the current plan. An old monitor with a hole in that very check has to be blocked in the firmware. Whoever has the plan key can still pick among the monitors that may run (G13) |
| G13 | Decided on 2026-12-31 (decision 39), not modelled. Each monitor has its own number, signed with the monitor key, and the TPM keeps the lowest one that may run | a stolen plan key cannot bring back a monitor below that number. Until the owner raises it, an old monitor with a hole can come back. After a theft the owner replaces the key at the machine, because the thief can block the way through a plan |
| G14 | Decided on 2026-12-31 (decision 40), not modelled. A plan in which both bricks appear and only one of them names the channel is refused | otherwise the two could be apart while the machine runs and connected after a reboot, under the same plan |
| G15 | Decided on 2026-12-31 (decision 41), not modelled. A plan that names a new monitor gets one try, and (S) names this exception | a failed try still ends every brick once. There is no way back by itself once the new monitor has accepted the plan, also when it fails at its first brick: that is repaired at the machine. Coming back from a monitor that hangs before that needs a hardware watchdog, which is not tested (`T8` in `SEED.md`) |
| G11 | Decided on 2026-12-31 (decision 35), not modelled. A brick that has ended by itself and is named unchanged stays down, and the plan goes through | otherwise any brick could block every plan by ending itself. A brick that the plan names may not be running, and the control brick has to notice |
| G12 | Closed on 2026-12-31 (decision 36). A plan may name a channel whose other end is not there | the place is kept for that name, so a network brick keeps running while its clients come and go. Its places have to be named before it starts, and they use memory |
| G9 | Decided on 2026-12-31 (decision 29), not modelled. A plan describes the end state, so a brick that it does not name ends | in the model a brick can be stopped at any time, so the claims hold. That the monitor can take a core back from a brick that does not cooperate is not tested (`T6` in `SEED.md`) |

## 5. Not modelled

Caches, timing, power, interrupts and cores (K), registers, what is inside a device and the pages through which a
brick reaches it (`I-D3`, `I-D5`), table updates in several steps (G4), signatures, digests and plan versions (S), and
whether hardware keeps A1 and A2.
