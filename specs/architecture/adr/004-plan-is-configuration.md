# ADR-004: The plan is the configuration of the machine

**Status**: Accepted
**Log**: 15, 28, 29, 30, 32, 34, 35, 38
**Clauses**: S, E

## Context

Something has to say which bricks run and what each one gets, and it has to change without a reboot.

## Decision

One signed file describes the whole machine as it should be. What it does not name ends, what it names unchanged
keeps running, and the rest is started. It is accepted as a whole or not at all, and only if it is newer than the
last one. The last accepted plan itself is allowed again at boot and when the control brick has to come back. The
monitor reads the same file at boot and at each change. People write text, and the engine turns it into the fixed
layout that the monitor reads.

## Alternatives

- **A plan that lists changes.** The first idea: a plan named the group to start. Then removing a brick needs a rule
  of its own, and nobody can see from one file what should run.
- **The monitor reads the text.** Puts a text parser into the most trusted place.
- **A reboot for each change.** Simple, and too painful for daily use.

## Consequences

- One file to read, sign and compare.
- The monitor has to be able to end a brick that does not cooperate, which is not tested (`T6`).
- A brick that ended by itself stays down although the plan names it, and the control brick has to notice.
- A new plan is stored next to the old one, so a power cut leaves one that works.
