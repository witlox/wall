# ADR-006: One chain from power-on to brick, with two keys

**Status**: Accepted. How the lowest number is raised and how a plan key is replaced (42), and decision 43, are Claude's reading, which the owner can still overrule
**Log**: 20, 34, 37 to 39, 41 to 43
**Clauses**: S, F

## Context

A brick may be able to write to the boot disk. Monitor, plan, Secure Boot, TPM and attestation each solve a part of
that, and the owner wants them as one coherent thing.

## Decision

Firmware starts a monitor that the owner signed, the monitor accepts a plan that names exactly this monitor, and the
plan names every program. Each step is recorded in the TPM. One key signs monitors and can stay offline, another
signs plans. Each monitor has a number, and the TPM keeps the lowest one that may run. One record in the TPM says
which monitor and plan are in force. A new monitor gets one try and needs a restart of the machine.

## Alternatives

- **One number for monitor and plan.** Our first version. A review showed that whoever steals the plan key could
  then bring back an old monitor with a hole.
- **One key for both.** Whoever steals the key for daily use could replace the wall.
- **Replace the monitor while bricks run.** New code in the most trusted place.
- **A trial period for a new monitor.** The monitor cannot see that a brick works.

## Consequences

- The owner's key has to be installed on each machine.
- A new monitor ends every brick, also when it then fails.
- Whoever can write to the boot disk can keep the machine from starting.
- Until the lowest number is raised, a stolen plan key can bring back an old monitor. There is no way back below
  that number.
- An old monitor with a hole in this very check has to be blocked in the firmware.
- After a theft of the plan key, or when a new monitor fails after it has accepted its plan, somebody has to go to
  the machine.
- Three parts are not tested: the TPM (`T7`), going back by itself (`T8`), and starting the monitor first (`T5`).
