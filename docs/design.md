# Design

The *why* is in [brief.md](brief.md), the exact meaning of isolation in [specs/theorem.md](../specs/theorem.md),
and who decided what in [specs/decisions.md](../specs/decisions.md). Parts marked *proposed* are not settled.
What has been tested is in [evidence.md](evidence.md), and how proofs reach the code in
[verification.md](verification.md).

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

**Plan.** Everything a brick gets, by name: cores, memory ranges, devices, channels and the image digest. What the
plan does not name does not exist for the brick (`I-S2`).

**Handles.** *(proposed)* Two kinds only. A device belongs to one brick, whole. A channel is memory that exactly two
bricks share. A filter between two bricks is a third brick that holds one end of each channel.

**Monitor.** It programs the vendor's hardware once per start and once per stop. It emulates nothing and offers
bricks no calls. A trap that the hardware does not strictly need ends the brick (`I-F1`).

**Changing plans.** The orchestrator is an ordinary brick. The monitor knows only that this one, the control brick,
may leave a plan. To make a change it leaves a signed plan in a fixed place and ends, and the plan starts it again.
It is away for a few seconds and has to keep its state outside itself. A brick ending is something the
monitor handles anyway, and it is the only moment it looks for a plan. It checks the signature and that the plan is
the newest, records it in the TPM, and starts the group it names (`I-S3` to `I-S5`). Other bricks keep running. The
code that reads and checks a plan is the attack surface this adds. Only a new monitor needs a reboot, and that stops every brick. Linux in a
brick may use kexec itself, since that replaces only its own kernel.

**Replacing one end of a channel.** The channel stays while its other end runs, and only a brick with the missing
name can join it (`I-C2`, `I-C4`). So a brick that owns the shared network card keeps running, and is meant to see
its link go down and come back.

**Engine.** One verb: run this signed plan. No daemon and no state of its own. *(proposed)* It speaks the command
line that `runc` speaks, so existing orchestrators can call it.

**Lifecycle.** Start and stop. A different size means a new brick with a new signed plan next to the old one, then
a switch, then a stop. The layer above does that. A brick that joins an existing channel or needs a device the old
one owns cannot overlap with it: there the old one stops first.

## Two modes

*(proposed)* The same plan can run in two ways.

| | Process mode | Partition mode |
|---|---|---|
| Boundary | one Linux kernel, with a system call allowlist and Landlock | the monitor |
| Holds against | a brick that has no kernel exploit | root in a neighbouring brick, and its kernel |
| Runs on | any recent Linux | AMD Zen 4 and later first |
| For | bricks that trust each other, laptops, development | bricks that do not |

The theorem is about partition mode. Process mode makes no claim beyond its system call list.

## Prior art

Little here is new, which is good news. NoHype (2011) already had dedicated cores and memory and ended a guest on
any exit. Core slicing (2023), Covirt, Jailhouse and Tyche are close relatives. AWS's Nitro Isolation Engine and
seL4 show that a separation kernel can be verified. The Linux multikernel work runs one kernel per workload and
loads Docker images, without a hardware boundary on x86. What we did not find, after a quick search and not a
review, is unmodified multi-core Linux with no traps at all on current AMD hardware, fed by an ordinary image.
