# Architecture

Accepted by the owner on 2026-12-31 (decisions 53 and 54). Which parts there are, what each one offers, who calls whom, and what
shows that each rule holds. The reasons are in the [ADRs](adr/README.md), the rules in [invariants.md](../invariants.md).

What exists today: `region`, `tables` and the tests. Everything else here is a design. An adversary attacked a first
version on 2026-12-31, and this one has its findings worked in. It had no second attack.

## 1. The idea

The monitor acts at two moments only: when the machine boots, and when a brick ends. So it has two entry points,
`boot()` and `ended(brick, run)`, and everything goes through them. Both lead to the same line of steps:

| | Step | Can refuse | What it does |
|---|---|---|---|
| 1 | `trust` | yes | is this plan signed with a key that counts now? |
| 2 | `read` | yes | turns the bytes into a plan |
| 3 | `check` | yes | does it fit this machine, this monitor, the last plan, and itself? |
| 4 | `programs` | yes | does the memory it gives out hold exactly what it names? |
| 5 | `record` | yes | one write to the TPM. **From here the plan is in force** |
| 6 | `end` | no | ends the bricks that the plan drops, and wipes what they had |
| 7 | `prepare` | no | for all new bricks: tables, devices, and the kept program of the control brick |
| 8 | `run` | no | starts all new bricks. The core that did the work goes last, after the lock is free |

Up to step 5 a refusal changes nothing, except that the control brick is started again (`I-S6`). After step 5 nothing
may refuse, so `check` decides everything that can go wrong later, such as too little memory for page tables.

**When a brick ends.** `run` is a number that counts the starts of a brick. An `ended` for a start that is already over
does nothing (`I-F7`). Otherwise the monitor takes its cores back, cuts off and resets its devices, and clears what the
hardware remembers of it. For an ordinary brick it then wipes the memory, and that is all. For the control brick it
copies the plan that was left into its own memory and goes to step 1. If any step refuses, the plan that was in force
goes through the same steps again, for the control brick alone.

**At boot.** Is every boundary there and on? Then cut off all devices, read the record in the TPM, wipe all memory that
holds no program for this start, and go to step 1 with the newest of the two stored plans, then with the other one.
Programs have to be at the place that the plan gives them. Whoever puts them there needs no trust, because step 4 looks
at the place itself.

**When the plan names another monitor.** After step 4 the path turns off: note the one try in the TPM, end all bricks,
restart. A monitor that boots looks at that note first. Is this its try, then it goes on with that plan. Otherwise, if
the record names another monitor, it starts that one (`I-S13`, `I-S16`, `I-S18`).

Three things keep this honest:

- **Memory that a brick can still reach is never checked.** Step 4 refuses a program there. Otherwise the brick could
  change it after the check.
- **What the monitor needs later is its own copy**: the plan before step 1, and the program of the control brick before
  step 5, next to the old copy. It switches over only once step 5 has worked.
- **The result of each step is a Rust type that only that step can make**, and it holds on to the monitor's state so
  that nothing changes in between (`I-F5`). Leaving out one of steps 1 to 4 does not compile. That wipes, records and
  starts happen in the right order is not visible to the compiler. The scenarios show that.

## 2. Parts

| Crate | Does | Offers | Called by | State |
|---|---|---|---|---|
| `region` | ranges of memory: do they fit, are they whole pages, do they stay apart | `admit`, and the list of accepted ranges that only `admit` can make | `wall` | exists, without whole pages and without that type |
| `tables` | fills the page tables of one brick, from accepted ranges only | `build` | `wall` | exists, but takes any list |
| `plan` | the fixed layout of a plan: bytes to plan, and back for the engine | `read`, `write` | `wall`, `engine` | to do |
| `wall` | the steps of section 1, and what the monitor remembers. No hardware, no `unsafe`, no allocation | `boot`, `ended` | `monitor`, `acceptance` | to do |
| `monitor` | the program that boots. Implements `Board` for AMD, and is the only place with `unsafe` | nothing | the firmware | to do |
| `engine` | the tool `bricks` on Linux: text to plan, digests, signing, storing | a command line | people, orchestrators | to do |
| `acceptance` | tests only: a `Board` in ordinary memory, and the steps of the scenarios | nothing | `make test` | exists in part |

`tables` knows `region`, because it takes accepted ranges. Otherwise only `wall` puts parts together. It has five
modules: `trust`, `check`, `programs`, `bricks` (end, prepare, run) and `state` (which bricks run, with what, and the
kept copies). The memory for page tables belongs to the monitor and has a fixed size for each brick.

## 3. The line between deciding and doing

`wall` decides and `Board` does. `Board` is the only way to the hardware, and it is as dull as possible:

| Group | What it can do |
|---|---|
| Facts | usable memory, cores with their hyperthreads, devices with their IOMMU groups and registers, whether each boundary is on, the machine's name, this monitor's number and digest |
| Memory | wipe a range, copy into a range, give the digest of a range, read a range. Never for memory that a brick can reach. Each one first writes back and empties the caches (`I-R6`) |
| Cores | take cores back, also from a brick that does not cooperate and from a core that waits for the lock. Clear registers and cached entries. Run a set of cores from a table of level 4, able to interrupt only each other |
| Devices | cut one off, reset it, attach it to a table of level 4 with a domain number, with interrupts to a set of cores only |
| Stored | the two places with a plan and what belongs to it. The record in the TPM and the note of a try, each replaced in one step. Measurements |
| Machine | restart with one of the two places, a watchdog, and a line of text that says why something was refused |

Two boards implement it.

**The AMD board**, in `monitor`. Each function writes registers or tables and contains no choice. A word with a meaning,
such as the IOMMU's entry for a device, comes from a proved function in `wall`.

**The test board**, in `acceptance`. If it only wrote down what it was asked, a wrong order would pass. So it behaves
like the machine and stops the test at anything the manual forbids. It has:
- cores and devices that really walk the tables they were given, and that go on using old entries until those are
  cleared;
- memory in which a wipe is not visible to devices until the caches are written back;
- for each page, who wrote it last and who can reach it, so that leftovers of a brick are seen;
- calls to `ended` from several cores at once;
- a TPM and two stored places that survive a restart, and a power cut after any step.

The scenarios that both boards can show run on both. At least one plan in the tests is a fixed file of bytes, so that
`read` and `write` cannot share a mistake.

## 4. What shows what

### Lean and Anneal: the decisions

Each decision is a function over plain numbers in a `kernel.rs`, with a contract in `Spec.lean`.

| Decision | Rules | State |
|---|---|---|
| ranges: inside, apart | `I-E1`, `I-M2` | proved |
| words of the page tables | `I-M1`, `I-M4` | proved |
| ranges: whole pages, and inside one usable range | `I-E4`, `I-E5` | contract, no code |
| sets of cores: apart, and all of them exist. A core number stands for a whole core with its hyperthreads, so the functions for ranges do this too | `I-K1`, `I-K3` | functions proved, nothing calls them for cores |
| devices: each once, and no channel to oneself. That each name comes once is a comparison of equal numbers in the loop | `I-S19`, `I-C1` | to do |
| may this plan number be accepted now | `I-S4`, `I-S17` | contract, no code |
| may this monitor run, and the new lowest number | `I-S15` | to do |
| what happens to a brick: keep, end, start, stay down | `I-S9` | contract, no code |
| what happens to a channel: keep, join, new, wipe | `I-C2`, `I-C4`, `I-C5`, `I-C6` | to do |
| words of the IOMMU's entry and of the control registers | `I-D7`, `I-M6` | to do |
| which trap is our own, and which ends the brick | `I-F1` | to do |

### Lean: that they add up

The contracts alone do not give the theorem. Between them comes a second proof, the **bridge**:

```
  contracts of the functions  +  wiring assumptions W1 to W9  =>  Admit and WF of Statement.lean
          (Anneal)                      (scenarios)                      (theorem)
```

The bridge is in `verification/bridge/`, for bricks with memory and cores. Channels and devices come in slices 6 and 7.
W1 to W8 are hypotheses there, and for W1 to W5 it also has a small machine that shows what goes wrong without them.
W9 cannot be a hypothesis, because nothing in Lean knows the real machine. Together they are the list of what the
scenarios have to show:

| | Assumption about the code around the functions | Scenario that breaks when it is false |
|---|---|---|
| W1 | each brick of a plan is compared with every other one and with the monitor's own memory | "Regions that are not next to each other in the list are compared too" |
| W2 | every word in a brick's tables is 0 or came from `leaf` or `link`, for that brick and that level. The tables lie in the monitor's memory, and nothing that the monitor writes there changes a word in the tables of a running brick | "What an earlier brick left in the tables is gone" |
| W3 | the cores and the devices of a brick get that brick's table of level 4, and a device without a brick is cut off | "The tables of a brick lead to its own memory only" |
| W4 | a brick counts as ended only when no core uses its tables, is about to use them, or has anything of them cached. Its memory is wiped after that and before the next one gets it | "Memory of a brick that ended is empty for the next one" |
| W5 | all the memory that a brick starts with holds what the plan names: the checked program, and nothing elsewhere | "Extra content next to a program is found" |
| W6 | what `state` says about running bricks, channels and devices is true, and the monitor stops a brick only when that brick did something that ends it or the new plan does not keep it | "A brick that ends does not stop its neighbour" and "A channel survives the end of one brick" |
| W7 | before the first start all memory is wiped or waits for that start, and every device is cut off | "What was in memory before the machine started is gone" |
| W8 | nothing changes between the check and the start, and new bricks start as one group | "Two bricks that end at once are handled one after the other" |
| W9 | the facts that `Board` gives are true | none on the test board. Only the real machine shows it |

And this is where each condition of the model comes from:

| In `Statement.lean` | Comes from |
|---|---|
| `Admit.stopped`, `idle` | W6 |
| `Admit.onlyUnheld` | ranges, what happens to a brick, W1 |
| `Admit.blank`, `checked` | W4, W5 |
| `Admit.othersAbsent`, `joinsOwn` | what happens to a channel, W6, W8 |
| `Admit.twoEnds`, `devNew` | names and devices, W6 |
| `Admit.onlyNew`, `oneEndNew`, `toBrick` | how the bridge turns a plan into a request |
| `WF.mapped`, `WF.dma` | words of the page tables, W2, W3 |
| `WF.wiped` | W4, W7 |

The bridge also claims things that `WF` and `Admit` do not say. What a core can really reach, by any walk through the
tables, is its own brick's memory and never a page table. A core runs the brick that the plan gave it to. A new brick finds
what the plan names. A running brick keeps its cores and its memory until it does something that ends it or a new plan
drops it. It leaves out that a brick finds all its memory at the right place (`I-M7`): a brick without
that does not work, but harms nobody.

**What `wall::check` must compare besides.** Two ranges of one brick may not meet, in the machine or at the addresses the
brick sees (`I-M2`, `I-M7`). `tables::build` refuses the second kind now, but that is after step 5, where nothing may be
refused any more.

### Scenarios: the wiring

A `Given` prepares a board and a signed plan. A `When` calls `boot` or `ended`, or lets a brick or a device do
something. A `Then` looks at the board: what a core or device reaches, which bricks run, what the TPM holds, which
reason was given. No step calls `region`, `tables` or a proved function. The tag names the first board that can show it:

| Tag | Board |
|---|---|
| `@waits-code` | the test board, or `engine` on any Linux |
| `@waits-monitor` | the AMD board in an emulator, with a real Linux or an attacker in the brick |
| `@waits-hardware` | the AMD board on a real machine |

### Unit tests: the helpers

Inside each crate and written first: the layout of a plan byte by byte, the search for a free table, the comparison of
two lists.

## 5. Every rule has one place

*Lean* is the model, *Anneal* a proved function, *types* what does not compile, *scenario* the wiring.

| Rules | Carried by | Shown by |
|---|---|---|
| `I-S1` | `wall::trust`, `wall::programs` | types, scenario |
| `I-S11` | `wall::trust`, `wall::check` | scenario |
| `I-S2` | `wall::bricks` | scenario |
| `I-S3` | `wall::boot`, `wall::ended` | scenario |
| `I-S7`, `I-S13` | `wall::check`, and the order of the steps | types, scenario |
| `I-S4`, `I-S15` | `wall::check` | Anneal, scenario |
| `I-S17` | `wall::trust`, `wall::check` | Anneal, scenario |
| `I-S19` | `wall::check` | Anneal, scenario |
| `I-S5`, `I-S14`, `I-S16`, `I-S18` | `wall::boot`, `wall::state`, `Board` | scenario, real machine |
| `I-S9` | `wall::bricks` | Anneal, scenario |
| `I-S6`, `I-S8` | `wall::ended` | Lean, scenario |
| `I-S10`, `I-S12` | `engine`, used by the control brick | scenario |
| `I-E1`, `I-M2`, `I-M3`, `I-E4`, `I-E5` | `region`, called by `wall::check` | Anneal, scenario |
| `I-E2`, `I-E3` | `wall::check`, `wall::bricks` | Lean, scenario |
| `I-K1`, `I-K3` | `wall::check` | Lean, Anneal, scenario |
| `I-K2` | `monitor` | real machine |
| `I-M1`, `I-M4` | `tables` | Lean, Anneal, scenario |
| `I-M5`, `I-M7` | `tables`, called by `wall::bricks` | scenario |
| `I-M6`, `I-D7` | `wall::bricks` gives the words, `monitor` writes them | Anneal, scenario, real machine |
| `I-D1`, `I-D6` | `wall::check`, `wall::bricks` | Lean, scenario |
| `I-D4`, `I-D5` | `wall::check` with the facts of the `Board` | scenario |
| `I-D2`, `I-D3` | `monitor` | real machine |
| `I-R1`, `I-R3`, `I-R4` | `wall::bricks`, `wall::programs` | Lean, scenario |
| `I-R5` | `wall::boot` | scenario |
| `I-R2`, `I-R6` | `monitor`, in the order that `wall::bricks` asks | scenario, real machine |
| `I-C1`, `I-C2`, `I-C4`, `I-C5`, `I-C6` | `wall::check`, `wall::state` | Lean, Anneal, scenario |
| `I-C3`, `I-F2` | software inside bricks, not the wall | scenario |
| `I-F1`, `I-F4` | `monitor`, which asks a proved function in `wall` | Anneal, scenario in an emulator |
| `I-F3` | `wall::boot` with the facts of the `Board` | scenario |
| `I-F5`, `I-F7` | `wall`: one lock around `boot` and `ended`, and the number of the start | types, scenario |
| `I-F6` | `engine` | scenario |

## 6. What this changes in what we have

- `region::admit` returns the accepted ranges as a type of its own, and `tables::build` takes only that. The two types
  named `Region` become one.
- The scenarios that run now call a library directly. They go through `boot`. Some texts change with that: a region over
  its own tables, for example, is then refused earlier, because it is memory of the monitor. Steps that call `leaf` and
  `link` become unit tests, because the proof covers them.
- Many scenarios that wait for the monitor can be shown on the test board first, and get the tag `@waits-code`.
- The model of the hardware that walks the tables moves into the test board.
- `leaf`, `link`, `region_fits` and `regions_disjoint` stay as they are, with their proofs.

## 7. Order of building

Each slice starts with the contracts it needs, for the owner to approve, and ends with something that can be shown.

| Slice | At the end | Board |
|---|---|---|
| 1 | Contracts and bridge for a machine with bricks only, without channels and devices | none, Lean |
| 2 | A signed plan with one brick, the control brick, boots. A wrong plan is refused with the reason | test |
| 3 | Bricks end, the control brick hands over a plan, power cuts | test |
| 4 | The same plan starts a small program on the real monitor. All devices are cut off | emulator, with a TPM in software |
| 5 | Two bricks with their own Linux, and an attacker that fails. The test looks into their memory from outside | emulator |
| 6 | Channels, in the bridge too | test, then emulator |
| 7 | Devices, in the bridge too | test, then real machine |
| 8 | A new monitor takes over, or gives way | test, then real machine |
| 9 | `engine` with its text configuration, and process mode | Linux |

The monitor comes before the engine (decision 54).

## 8. Open choices

O1 and O2 are answered in decision 54.

| | Choice | Pick | What speaks against it |
|---|---|---|---|
| O3 | How does the monitor get started on a PC, and who puts the programs in place? | decide in slice 4, after trying it (`T5`) | slices 1 to 3 are done before we know |
| O4 | How many bricks, ranges and devices can a plan have? The monitor has no allocation, so the numbers are fixed | 32 bricks, 256 ranges, 64 devices | a machine that needs more needs a new monitor |
| O5 | What if the hardware fails after step 5? | a device that does not reset stays cut off, and the brick that needs it does not start. A core that does not come back (`T6`) restarts the machine | one broken card changes what runs, although the plan was accepted as a whole |
| O6 | Where in its memory does the control brick leave the plan? | at the start of its first range | the brick has to keep that page free |

**Known risk.** A Linux with several cores starts its other cores itself. Whether AMD hardware lets it do that without
a trap into the monitor is not known (`T1`). If not, `I-F1` or this design has to change. Slice 5 meets this first, and
an emulator cannot settle it.
