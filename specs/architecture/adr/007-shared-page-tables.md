# ADR-007: Cores and devices of a brick share its page tables

**Status**: Accepted
**Log**: 44 to 49
**Clauses**: M, D, R

## Context

The CPU translates what a brick's cores reach, and the IOMMU what its devices reach. Both have to stop at the same
border.

## Decision

A brick has one set of tables, and both walk it. Pages are 4 KB or 2 MB. The tables of each level have their own
memory, per brick. Two functions, `leaf` and `link`, make every word in them. Devices always go through the caches
of the CPU.

## Alternatives

- **Separate tables for the IOMMU.** Two sets that have to be kept the same.
- **Only 4 KB pages.** 512 times as many entries for large memory.
- **1 GB pages too.** Can come later.
- **One pool of memory for all tables.** A word means something else in a table of another level, and in the worst
  case a brick gets to write its own tables.
- **Let devices go past the caches, and only flush after a wipe.** May be faster for some devices, and nobody has
  measured it. Then the flush (`I-R6`) is the only protection.

## Consequences

- A device reaches what its brick reaches, with nothing to keep in step.
- AMD's IOMMU specification from 2007 allows it. The current one was not read, and no machine has shown it (`T9`).
- The CPU has to walk four levels, and no setting of the IOMMU may lead around the tables (`I-M6`, `I-D7`).
- Every page of a brick can be read, written and run. The brick's own kernel can be stricter.
- What the detour through the caches costs a GPU is not measured.
