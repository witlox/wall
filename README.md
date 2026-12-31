# wall

[![ci](https://github.com/witlox/wall/actions/workflows/ci.yml/badge.svg)](https://github.com/witlox/wall/actions/workflows/ci.yml)

A very small isolation engine. It takes an existing image, runs its program natively as an isolated brick with a
fixed envelope (cores, memory, devices), and leaves everything else to stock Linux. A tiny monitor under the
operating system draws the boundary with the CPU vendor's own hardware and does nothing more.

The boundary is the wall, and each isolated thing in it is a brick. Linux already has a command called `wall`,
so ours is called `bricks`.

| Read | For |
|---|---|
| [Getting started](docs/getting-started.md) | trying it: run an image as a confined process |
| [Guarantees](docs/guarantees.md) | what is promised, what is not, and how far each promise has got |
| [Brief](docs/brief.md) | what it is, what is not in scope, and when to stop |
| [Design](docs/design.md) | how it works, prior art |
| [Theorem](specs/theorem.md) | what isolation means here, exactly |
| [Evidence](docs/evidence.md) | what has been run, and what has not |
| [All documentation](docs/README.md) | the rest: hardware, status, decisions, open questions |
| [Contributing](CONTRIBUTING.md) | setting up a machine to change it |

State on 2026-12-31: the memory, device and channel parts of the theorem are proved over an abstract machine. That
bricks share no core is proved too, for a monitor that is only described. Interrupts and fail closed are only stated.
The compiled forms of eight small Rust functions are proved against their specs. Signatures, wiping and refusing a
wrong plan are tested on a test board in ordinary memory, and on no machine. There are four prototypes. Three are small
monitors that ran only in an emulator (QEMU, Arm). The fourth, `unbox`, has no monitor and ran directly on x86-64
Linux. There is no engine yet, and no monitor for AMD. Do not use it to protect anything.

Questions and problems go to the [issues](https://github.com/witlox/wall/issues). Licensed under
[Apache-2.0](LICENSE).
