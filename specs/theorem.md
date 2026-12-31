# Theorem

What isolation means here. Everything else in `specs/` serves this file: an invariant that serves no clause is
unnecessary, and one that contradicts a clause is wrong. The Lean version is
`verification/theorem/Statement.lean`. The two change together, and only with the owner's approval.

## 1. Definitions

| # | Object | Meaning | In Lean |
|---|---|---|---|
| D1 | Frame | the smallest piece of memory the hardware can protect | `Frame` |
| D2 | Owner | each frame is free, the monitor's, one brick's, or a channel between two bricks | `Owner` |
| D3 | Machine | contents, owners, what each brick's tables allow, who holds each device, what the IOMMU allows | `Machine` |
| D4 | Step | a brick writes, a device writes, a group of bricks starts, a brick stops | `Action`, `Step` |
| D5 | Request | the bricks that start together, with what each gets and which running channels each joins | `Request`, `Admit` |
| D6 | Connected | two bricks are the two ends of a channel | `Connected` |
| D7 | Foreign to `v` | a step by someone `v` has no channel with, or another brick's start or stop | `Foreign` |
| D8 | View of `v` | the frames `v` reaches, and what is in them | `SameView` |

A read needs no step of its own: what a brick can learn by reading is its view. An access that the tables refuse is
not a step either: it ends the brick, which is a stop.

## 2. Axioms: what we take from others

| # | Assumed | If it is false |
|---|---|---|
| A1 | The CPU obeys the second-stage tables | nothing here holds. The vendor patches it |
| A2 | The IOMMU does the same for devices | clause (D) fails |
| A3 | Boot starts the unaltered monitor first | an attacker owns the machine before we do. Needs measured boot |
| A4 | The compiler, Lean's kernel and Anneal's reading of compiled Rust are right | a proof may say less than it seems to. Attack tests are the second line |
| A5 | Whoever holds the signing key approves only plans they mean | the plan itself can connect the wrong bricks |

## 3. Clauses

| Clause | Says | State |
|---|---|---|
| **(M)** Memory | Whatever unconnected bricks do, `v` reaches the same frames with the same contents | proved in the model: `isolation` |
| **(D)** Devices | The same when they act through their devices | proved in the model: `isolation` |
| **(R)** No residue | Everything a new brick can reach is empty, except a channel it joins, where the running end may have written | proved in the model: `no_residue` |
| **(E)** Envelope | A running brick never gains a frame. A plan that does not fit is refused | first half proved in the model: `envelope_never_grows` |
| **(C)** Channels | A channel has two named ends. It outlives one of them, and only a brick with the missing name can join it | proved in the model: `channel_survives`, `stranger_is_refused` |
| **(K)** Cores | No brick runs on, interrupts, stops or slows down another brick's core | stated only |
| **(F)** Fail closed | What cannot be checked does not start, and what misbehaves ends | stated only |
| **(S)** Signed start | Nothing runs that a signed plan does not name | stated only |

(M) read from the side of the brick that acts is integrity. Read from the side of the brick that looks, it is
confidentiality: whatever a neighbour does, nothing about it shows.

`isolation_nonvacuous` shows a machine where a brick does act and the others notice nothing. `mapped_is_needed`,
`dma_is_needed` and `wiped_is_needed` each remove one rule and show the claim fail, so the proof uses its rules.
`replacement_joins` replaces one end of a channel while the other keeps running.

## 4. Gaps found while stating it

Each needs an answer from the owner or a stronger model before code depends on it.

| # | Gap | Why it matters |
|---|---|---|
| G1 | Closed on 2026-12-28 (decision 14). A channel now outlives one end | what the old brick left in the channel is visible to its replacement. Both ends must start it afresh (`I-C3`) |
| G2 | Decided on 2026-12-28 (decision 15), not modelled. The monitor reads a signed plan when a brick ends, and only then | the model lets starts happen at any time, so its claims hold for this stricter rule. That the plan is genuine and newest is (S), which is only stated |
| G3 | The claim covers bricks with no channel. What a firewall brick passes on is allowed by its rules, not by this theorem | a filter brick is trusted for what it lets through |
| G4 | In the model a stop is one step. Real tables change entry by entry, and old entries stay cached | needs a finer model in which wiping and flushing come before reuse |
| G5 | Time is not in a view. Shared caches, memory bandwidth and power leak and can be used to slow a neighbour | accept it, or split the last-level cache per brick where the CPU can |
| G6 | The new image has to reach the monitor, but the memory of the brick that brought it is wiped when that brick ends | the monitor must check and copy, or keep, the image first. That is code in the most trusted place, so it should stay very small |
| G7 | What if the control brick ends without leaving a valid plan? | either the monitor starts its last good plan again, or changes stay impossible until a reboot |

## 5. Not modelled

Caches, timing, power, interrupts and cores (K), registers, table updates in several steps (G4), signatures (S),
and whether hardware keeps A1 and A2.
