# Documentation

| Read | For |
|---|---|
| [brief.md](brief.md) | what it is, what is not in scope, and when to stop |
| [design.md](design.md) | how it works, the two modes, prior art |
| [hardware.md](hardware.md) | which machines, and why AMD first |
| [verification.md](verification.md) | how proofs reach the code, and what the checks catch |
| [evidence.md](evidence.md) | what has been run, and what has not |
| [getting-started.md](getting-started.md) | setting up a machine and the first session |
| [status.md](status.md) | where the project is now, and its known weak spots |

## Specifications

These are the source the documents above explain. When they disagree, the specifications win. They live in `specs/`,
because the checks read them.

| Read | For |
|---|---|
| [theorem.md](../specs/theorem.md) | what isolation means here, exactly, with its assumptions and gaps |
| [invariants.md](../specs/invariants.md) | each rule, and how far it has got |
| [decisions.md](../specs/decisions.md) | who decided what, and why |
| [SEED.md](../specs/SEED.md) | the open questions, most important first |

## Elsewhere

- [prototypes/](../prototypes/README.md): the four experiments behind [evidence.md](evidence.md)
- [CLAUDE.md](../CLAUDE.md) and [.claude/](../.claude/README.md): the rules of work, and the skills and agents that
  follow them
