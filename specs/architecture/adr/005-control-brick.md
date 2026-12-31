# ADR-005: An ordinary brick hands over the plan by ending

**Status**: Accepted
**Log**: 19, 21, 23 to 27, 32
**Clauses**: S, F, R

## Context

A new plan has to reach the monitor, and the monitor offers bricks no calls (`I-F4`).

## Decision

The orchestrator runs in an ordinary brick, the control brick. It leaves a signed plan and the new programs in its
own memory and ends. Only this end makes the monitor look for a plan. The monitor takes the memory over, checks all
of it and gives it to the new bricks without a copy. If there is no valid plan, it starts the control brick again,
alone, from the last accepted plan.

## Alternatives

- **A call that says "the plan is ready".** An interface into the monitor, which `I-F4` rules out.
- **A separate brick that only carries plans.** One more part, and the restart of the control brick disturbs nobody.
- **Look for a plan when any brick ends.** The monitor could read a plan while it is being written.
- **After a bad plan, also restart the bricks it shares channels with.** More code.
- **After a bad plan, do nothing.** Needs a reboot.

## Consequences

- The control brick is away for a few seconds at each change and keeps its state outside itself.
- The monitor keeps a copy of that one program.
- New programs have to fit into the memory of the control brick, so they hold only what boots, and the machine needs
  that much memory to spare for each change.
- If the control brick gets plans through another brick and that one has ended too, a reboot may be needed.
