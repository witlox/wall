# Documentation

The same pages are [a website](https://witlox.github.io/wall/), with the scenarios and the documentation of the code.

| Read | For |
|---|---|
| [getting-started.md](getting-started.md) | what you can try today |
| [guarantees.md](guarantees.md) | what is promised, what is not, and how far each promise has got |
| [brief.md](brief.md) | what it is, what is not in scope, and when to stop |
| [design.md](design.md) | how it works, what exists of it, the configuration, the two modes, prior art |
| [hardware.md](hardware.md) | which machines, and why AMD first |
| [lean.md](lean.md) | what the Lean parts are, why they exist and how they work |
| [evidence.md](evidence.md) | what has been run, and what has not |
| [status.md](status.md) | where the project is now, and its known weak spots |

## Specifications

These are the source the documents above explain. When they disagree, the specifications win. They live in `specs/`,
because the checks read them.

| Read | For |
|---|---|
| [theorem.md](../specs/theorem.md) | what isolation means here, exactly, with its assumptions and gaps |
| [invariants.md](../specs/invariants.md) | each rule, and how far it has got |
| [features/](../specs/features/) | at least one scenario per rule, often for a part of it, as something you can observe. Scenarios tagged `@runs` are tests, the others wait for code, the monitor or the hardware |
| [architecture/architecture.md](../specs/architecture/architecture.md) | the parts, who calls whom, and what shows that each rule holds |
| [architecture/adr/](../specs/architecture/adr/README.md) | the decisions that shape the system, with their alternatives |
| [decisions.md](../specs/decisions.md) | who decided what, and why |
| [SEED.md](../specs/SEED.md) | the open questions, most important first |

## Elsewhere

- [prototypes/](../prototypes/README.md): the four experiments behind [evidence.md](evidence.md)
- [CONTRIBUTING.md](../CONTRIBUTING.md): setting up a machine to change wall, and the first session
- [verification/](../verification/README.md): how proofs reach the code, and what the checks catch
- [CLAUDE.md](../CLAUDE.md) and [.claude/](../.claude/README.md): the rules of work, and the skills and agents that
  follow them
