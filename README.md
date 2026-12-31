# wall

[![ci](https://github.com/witlox/wall/actions/workflows/ci.yml/badge.svg)](https://github.com/witlox/wall/actions/workflows/ci.yml)

A very small isolation engine. It takes an existing image, runs its program natively as an isolated brick with a
fixed envelope (cores, memory, devices), and leaves everything else to stock Linux. A tiny monitor under the
operating system draws the boundary with the CPU vendor's own hardware and does nothing more.

The boundary is the wall, and each isolated thing in it is a brick. Linux already has a command called `wall`,
so ours is called `bricks`.

| Read | For |
|---|---|
| [BRIEF.md](BRIEF.md) | what it is, for whom, and when to stop |
| [DESIGN.md](DESIGN.md) | how it works, what is tested, prior art |
| [specs/theorem.md](specs/theorem.md) | what isolation means here, exactly |
| [specs/SEED.md](specs/SEED.md) | the questions that come first |
| [START.md](START.md) | setting up a machine and the first session |

State on 2026-12-31: the isolation theorem is proved over an abstract machine, one Rust kernel is proved against
its compiled form, and there are four prototypes. Three are small monitors that ran only in an emulator (QEMU, Arm).
The fourth, `unbox`, has no monitor and ran directly on x86-64 Linux. There is no engine yet, and no monitor for
AMD. Do not use it to protect anything.

    git clone https://github.com/witlox/wall.git && cd wall
    make setup    # once: Anneal and its pinned Lean toolchain
    make          # fast checks, before every commit
    make verify   # all proofs

Questions and problems go to the [issues](https://github.com/witlox/wall/issues). Licensed under
[Apache-2.0](LICENSE).
