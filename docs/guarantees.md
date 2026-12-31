# Guarantees

What wall is meant to promise, and how far each promise has got. The exact words are in
[specs/theorem.md](../specs/theorem.md), and they win when this page differs.

| Promise | How far |
|---|---|
| Another brick cannot read or change your memory, not directly and not through its devices | proved in a model |
| A new brick starts with its program and nothing that an earlier brick left in its memory. A channel it joins can hold old content | proved in a model |
| Nobody can take a device from a running brick | proved in a model |
| A running brick never gets more memory | proved in a model |
| A channel has two named ends, and nobody else can join it | proved in a model |
| Another brick cannot run on your cores, and the monitor does not stop you for what another brick does | proved in a model, without channels and devices |
| Another brick cannot interrupt your cores | written down |
| What cannot be checked does not start | tested in part, on a test board |
| Only what the signed configuration names runs | tested in part, on a test board |

*Proved in a model* means that the rules are enough on paper. It does not mean that a program applies them: there is no
monitor for real hardware yet. *On a test board* means in a program that imitates a machine. What has been tried is in
[evidence.md](evidence.md).

## Not promised

- **Time.** A neighbour can slow you down, and can learn from how long things take.
- **What you send through a channel.** The other end can do with it what it likes.
- **The hardware.** The processor and the IOMMU have to do what their vendor says. All assumptions are in section 2 of
  the theorem.

## References

- [specs/theorem.md](../specs/theorem.md): the promises, assumptions and known gaps
- [specs/invariants.md](../specs/invariants.md): each rule behind them, and its status
- [Statement.lean](../verification/theorem/Statement.lean) and [Proof.lean](../verification/theorem/Proof.lean): the
  model and its proofs
- [lean.md](lean.md): what those files are and how to read them
- [verification/](../verification/README.md): how the proofs reach the code and how to check them
