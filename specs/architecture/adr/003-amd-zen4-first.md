# ADR-003: AMD Zen 4 first

**Status**: Accepted
**Log**: 7
**Clauses**: K, D

## Context

A brick with several cores must send interrupts between them without a trap into the monitor, because a trap ends
the brick. Only some hardware can do that.

## Decision

AMD Zen 4 and later first, with AVIC. One full GPU per brick, and no Intel network cards.

## Alternatives

From documentation, checked on 2026-12-28:

- **Intel Sapphire Rapids and later.** Can do it too, but CPUID always traps, so the monitor would need an
  exception. That CPUID need not trap on AMD is itself not tested (`T2`).
- **Arm GICv3 and GICv4.** Sending an interrupt traps, so a brick could have one core only.
- **Arm GICv5.** Can do it, and no chip was found on sale.
- **RISC-V.** Not checked in depth.

## Consequences

- Phase 3 needs a Zen 4 machine. The monitor prototypes ran on an emulated Arm machine and say nothing about AMD.
- That AVIC works without traps is documented and not measured (`T1`).
- AVIC may be off on mobile chips, so a laptop gets process mode.
