# ADR-009: Bricks meet only in channels with two named ends

**Status**: Accepted, except that there are only two kinds of handle, which is proposed (9)
**Log**: 9, 14, 36, 40, 42
**Clauses**: C, M

## Context

Bricks have to work together, for example a firewall in front of several others. Each way to do so is also a way to
attack.

## Decision

A channel is memory that exactly two bricks share, and the plan names both. It outlives either end, and only a brick
with the missing name can join it. A plan may name an end that is not there yet, and the place is kept for that
name. A plan in which both bricks appear and only one names the channel is refused.

## Alternatives

- **Both ends restart together.** Bricks will share a network card, so this would restart everything.
- **Both ends have to be there at the start.** Then a shared network brick restarts each time a client comes or
  goes.
- **One name is enough.** The same plan could then mean something else after a reboot.

## Consequences

- Filtering between two bricks is a third brick with one end of each channel.
- A new end can find what an earlier brick with either name left in the channel, and has to treat it as hostile.
- Places for later clients have to be named before a brick starts, and they use memory.
- Taking a channel away from both bricks restarts both.
