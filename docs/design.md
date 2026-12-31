# Design

The *why* is in [brief.md](brief.md), the exact meaning of isolation in [specs/theorem.md](../specs/theorem.md),
and who decided what in [specs/decisions.md](../specs/decisions.md). Parts marked *proposed* are not settled.
What has been tested is in [evidence.md](evidence.md), and what is promised in [guarantees.md](guarantees.md).

## Shape

```
  image + signed plan
          |
      [engine]            on Linux: unpack, check, build the plan, ask for a start
          |
  brick A     brick B     control Linux
  own cores, own memory, own devices, own small kernel
  ------------------------------------------------------
  [monitor]               under all of them: cores, memory, devices, channels
  second-stage page tables, IOMMU, interrupt routing
```

**Brick.** One program from one image, with its envelope and handles. It carries its own Linux kernel, so nobody
shares a kernel with it and there is no system call list to maintain.

**Plan.** The configuration of the machine, signed: every brick that runs on it, and for each one its cores, memory
ranges, devices, channels and image digest. What the plan does not name does not exist for the brick (`I-S2`), and a
brick that the plan does not name does not run (`I-S9`).

**Handles.** *(proposed)* Two kinds only. A device belongs to one brick, whole. A channel is memory that exactly two
bricks share. A filter between two bricks is a third brick that holds one end of each channel.

**Monitor.** It programs the vendor's hardware once per start and once per stop. It emulates nothing and offers
bricks no calls. A trap that the hardware does not strictly need ends the brick (`I-F1`).

**Page tables.** *(decisions 44 to 47)* A brick has one set of tables, and its cores and its devices both go through
it (`I-D7`). Two small functions make every word in them: `leaf` maps a page and `link` points to the next table.
`leaf` refuses a page that is not completely inside the brick's region, and `link` a table that is not the brick's
own. What they must do is in [`table_kernel/Spec.lean`](../verification/table_kernel/Spec.lean). The words alone are
not enough. The code around them has to put each word into a table of the right level (`I-M5`), and to set up the CPU
and the IOMMU so that they start at the right table, read it in the right way and never go around it (`I-M6`, `I-D7`).
That part is to be checked by review and attack tests, not by proof.

**Changing plans.** A new plan replaces the old one as a whole. A brick that it names unchanged keeps running. A brick
that it no longer names, or names differently, is ended, and what is named and not running is started. The monitor
checks the whole plan before it ends anything, so a plan that is refused changes nothing (`I-S7`, `I-S9`).

The orchestrator is an ordinary brick. The monitor knows only that this one, the control brick, may leave a plan. It
leaves a signed plan and the programs that the plan starts in a fixed place and ends, and the plan starts it again. The
monitor takes that memory over, checks the programs in it against the plan, wipes the rest and gives it to the new
bricks without a copy (`I-R3`, `I-R4`, and decision 58, which waits for the owner). The control brick is away for a few
seconds and has to keep its state outside itself. That it ends is the only moment after boot at which the monitor looks
for a plan. The monitor checks the signature and that the plan is the newest, and records it in the TPM (`I-S3` to
`I-S5`). The code that reads and checks a plan is the attack surface this adds. Only a new monitor needs a reboot, and
that stops every brick. Linux in a brick may use kexec itself, since that replaces only its own kernel.

**At boot.** The boot loader reads the same file from a fixed place on disk and the monitor checks it in the same way.
Only then, and when the control brick has to come back, the last accepted plan is allowed again (`I-S4`). There are
two places: a new plan is stored next to the one in force before the control brick ends, so a power cut leaves at
least one that works (`I-S3`, `I-S10`). The new place holds everything the plan needs, its monitor and programs too. A
control brick that turns out not to work is replaced at the machine, by storing a newer plan there. What keeps the
monitor on that disk genuine is in [One chain](#one-chain).

**When there is no valid plan.** The monitor starts the control brick again, alone, from the last accepted plan
(`I-S6`). For that it keeps the control brick's program in its own memory. The control brick gets back its memory, its
devices and the channels it had whose other end still runs, and no more (`I-S8`). So it should not depend on another
brick to receive plans: give it a network port of its own, or accept that a reboot may be needed. Any other brick that
ends stays down until a new plan starts it.

**Replacing one end of a channel.** The channel stays while its other end runs, and only a brick with the missing
name can join it (`I-C2`, `I-C4`). So a brick that owns the shared network card keeps running, and is meant to see
its link go down and come back.

**Engine.** One verb: run this signed plan. No daemon and no state of its own. *(proposed)* It speaks the command
line that `runc` speaks, so existing orchestrators can call it.

**Lifecycle.** Start and stop. A different size means a new brick. To switch without a break, one plan names the new
brick next to the old one, and the next plan leaves the old one out. The layer above does that. A brick that joins an
existing channel or needs a device the old one owns cannot overlap with it: there the old one stops first.

## What exists

The text above describes the finished system. This much of it is written:

| Crate | Does | State |
|---|---|---|
| [`region`](../crates/region/src/lib.rs) | decides which memory a brick can have | decisions proved |
| [`tables`](../crates/tables/src/lib.rs) | fills the page tables of one brick | decisions proved, the rest tested. No CPU has walked them |
| [`plan`](../crates/plan/src/lib.rs) | reads and writes a plan: a fixed layout for at most 32 bricks and 256 ranges of memory, without devices and channels so far | tested |
| [`wall`](../crates/wall/src/lib.rs) | goes from a signed plan to running bricks, or says why not | decisions proved, the rest tested on a test board. It ends no brick yet |
| [`acceptance`](../crates/acceptance/src/lib.rs) | the test board, and the scenarios | for tests only |

The monitor for AMD and the engine come later. The order, and what each part offers the others, is in
[the architecture](../specs/architecture/architecture.md).

## Configuration

*(proposed, not built)* A person writes the configuration as text and the engine turns it into the plan: it looks up
digests, picks memory ranges and has the result signed. The monitor reads only the plan, which has a fixed simple
layout, so that no text parser runs in the most trusted place.

```toml
machine = "box-1"
version = 42
mode = "partition"        # or "process"
monitor = "sha256:..."    # only in partition mode

[brick.control]
image = "example.org/orchestrator@sha256:..."
control = true            # exactly one brick has this
cores = 1
memory = "1G"
devices = ["net1"]        # a port of its own, so that it can always be reached

[brick.firewall]
image = "example.org/nftables@sha256:..."
cores = 1
memory = "512M"
devices = ["net0"]
channels = ["agent"]

[brick.agent]
image = "example.org/agent@sha256:..."
cores = 2
memory = "2G"
devices = ["gpu0"]
channels = ["firewall"]
```

Take `brick.agent` out, raise the version, sign, and the agent ends while the firewall keeps running.

Both bricks name the channel. A plan in which only one of them does, while both appear, is refused (`I-C6`). To cut
the agent off without restarting the firewall, give the agent a new name and no channel. The firewall keeps running,
with an empty place for the old name. The agent itself is a new brick then and starts afresh.

## One chain

Everything from power-on to a brick is one chain:

```
firmware  ->  monitor  ->  plan  ->  programs  ->  what the brick's own kernel loads
```

Each link does the same three things before the next one runs: it checks that the next one is what a signature or a
digest names, it checks that it is not too old, and it records it in the TPM. The firmware cannot do the second check
for the monitor, so the monitor does that for itself (`I-S15`).

| Part | Its job |
|---|---|
| Secure Boot, with the owner's key | the firmware starts no monitor that the owner did not sign |
| The plan | names everything on the machine by digest, **the monitor included** |
| TPM | remembers the last plan across a reboot, and holds a record of what was started |
| Attestation | shows that record to somebody else, who can compare one plan with what runs |
| Sealed secrets | open only when the record matches, so a machine that started something else gets no keys |

**Monitor and plan stay together.** They are stored as a pair, in two places as described above. A monitor refuses a
plan that does not name exactly this monitor (`I-S13`). So an old signed monitor cannot run under the current plan,
and the plan it belongs to is refused for its number. If the hole is in that check itself, the owner has to block the
old monitor in the firmware.

**Changing the monitor.** The plan names the new monitor. The running monitor checks everything it can, notes the plan
in the TPM, ends all bricks and restarts the machine, and the new monitor decides whether it accepts the plan. It gets
one try. If it refuses, or hangs before it accepts, the machine comes back with the old pair, and another try needs a
newer plan (`I-S13`, `I-S16`). Once it has accepted, there is no way back by itself, and a new monitor that fails at
its first brick is repaired at the machine. The firmware can probably do most of this: UEFI has a boot entry that is
used once. That and the watchdog for a monitor that hangs are not tried yet (`T8`).

**One record decides.** Accepting a plan is one write to the TPM, which holds the plan, its key, its monitor and the
lowest monitor number (`I-S5`). If the firmware starts the wrong one of the two monitors after a power cut, that one
sees in the record which monitor is in force and starts it (`I-S18`).

**Two keys.** The key for the firmware signs monitors, is used rarely and can stay offline. The monitor contains the
key for plans, which is used for each change. Whoever steals the second one can change what runs, and can pick any
monitor that the owner signed and still allows.

**Old monitors.** That is why each monitor has a number of its own, and carries the lowest number that may still run.
Both are signed with the offline key. The TPM keeps the lowest number, and it only goes up (`I-S15`). So after a hole
is found, the next monitor shuts out the old ones once it has accepted its plan, and there is no way back to them.

**Replacing the plan key.** The new key comes in a new monitor, with a plan that is signed with both keys (`I-S17`).
After a theft the owner does this at the machine: the thief can sign a plan with the highest possible number, and then
the old monitor refuses everything the owner sends.

## Two modes

*(proposed)* The same plan can run in two ways.

| | Process mode | Partition mode |
|---|---|---|
| Boundary | one Linux kernel, with a system call allowlist and Landlock | the monitor |
| Is meant to hold against | a brick that has no kernel exploit | root in a neighbouring brick, and its kernel. Not against slowing down or timing |
| Runs on | any recent Linux | AMD Zen 4 and later first |
| For | bricks that trust each other, laptops, development | bricks that do not |

The theorem is about partition mode. Process mode makes no claim beyond its system call list.

In both modes something applies the plan. What differs is how far down the chain goes:

| | Process mode | Partition mode |
|---|---|---|
| Applies the plan | the engine, on a Linux that is there already | the monitor |
| The plan covers | the bricks on that Linux | the whole machine |
| A new plan comes from | whoever runs the engine | the control brick, when it ends |
| Below it | that Linux. Its boot is not our business | the firmware |
| Secure Boot, TPM, attestation | optional, and they say something about that Linux, not about the wall | part of the chain |

The plan says which mode it needs. The engine starts no brick itself from a plan that asks for the monitor, and the
monitor refuses a plan that does not, so nothing runs with a weaker wall than its owner signed for (`I-F6`, `I-S13`).

## Prior art

Little here is new, which is good news. NoHype (2011) already had dedicated cores and memory and ended a guest on
any exit. Core slicing (2023), Covirt, Jailhouse and Tyche are close relatives. AWS's Nitro Isolation Engine and
seL4 show that a separation kernel can be verified. The Linux multikernel work runs one kernel per workload and
loads Docker images, without a hardware boundary on x86. What we did not find, after a quick search and not a
review, is unmodified multi-core Linux with no traps at all on current AMD hardware, fed by an ordinary image.
