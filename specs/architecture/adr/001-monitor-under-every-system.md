# ADR-001: A small monitor under every operating system

**Status**: Accepted. Three parts are proposed: that nothing changes between start and stop (6), giving up Tyche (17), and process mode as a second way to run
**Log**: 1, 2, 4, 6, 10, 17, 54
**Clauses**: M, D, K, F

## Context

Linux, containers and virtual machines start from broad permission and take things away. The owner wants the
opposite, with a boundary that the hardware vendor builds and patches, and no layer of our own that has to be
patched as well.

## Decision

Partition mode: each brick has its own cores, memory, devices and Linux kernel. A small monitor under all of them
sets up the vendor's boundary at each start and stop, and does nothing in between. It emulates nothing and offers no
calls.

Process mode runs the same images on one ordinary Linux, for bricks that trust each other. It makes no claim beyond
its list of system calls.

## Alternatives

- **Only harden processes on one Linux.** That is process mode. A hole in the shared kernel ends it.
- **Virtual machines with emulated devices.** The emulation is a layer that needs patching.
- **Tyche.** About 10,000 lines, with nested and shared domains that we do not need, and no AMD version in its
  paper.
- **One machine per brick.** Works without us. It is what remains if the monitor grows too large.

## Consequences

- A brick needs whole cores and whole devices, so there is no overcommit and no live resize.
- An existing image needs a kernel of its own to boot.
- The monitor is the most trusted code, so its size is checked, with all of our own libraries that it uses. At 2,000
  lines, or at the first emulated device, we stop and think again.
- No monitor exists yet, except small prototypes in an emulator.
