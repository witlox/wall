# ADR-008: No promise about time

**Status**: Accepted
**Log**: 22, 26
**Clauses**: K

## Context

Bricks share the last-level cache, memory bandwidth and power. A neighbour can slow a brick down and can learn from
how long things take.

## Decision

Time is not in the theorem, and the documents say so openly.

## Alternatives

- **Keep bricks off each other's last-level cache.** Little code, but on Zen 4 cores then go out in groups of 8.
  Contention on memory and between chiplets stays, and no code in the monitor removes it.

## Consequences

- A hostile neighbour may work out a key from cache timing without breaking the theorem.
- A plan can put bricks on cores that share no last-level cache. That narrows the problem and does not close it.
