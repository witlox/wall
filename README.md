<img src="logo.png" alt="A wall of bricks" width="320">

# wall

[![ci](https://github.com/witlox/wall/actions/workflows/ci.yml/badge.svg)](https://github.com/witlox/wall/actions/workflows/ci.yml)
[![docs](https://github.com/witlox/wall/actions/workflows/docs.yml/badge.svg)](https://witlox.github.io/wall/)
[![release](https://img.shields.io/github/v/release/witlox/wall?include_prereleases)](https://github.com/witlox/wall/releases)
[![rules](https://img.shields.io/endpoint?url=https://witlox.github.io/wall/rules.json)](https://witlox.github.io/wall/numbers.html)
[![scenarios](https://img.shields.io/endpoint?url=https://witlox.github.io/wall/scenarios.json)](https://witlox.github.io/wall/numbers.html)
[![license](https://img.shields.io/badge/license-Apache--2.0-blue.svg)](LICENSE)

A very small isolation engine. It takes an existing image, runs its program natively as an isolated brick with a
fixed envelope (cores, memory, devices), and leaves everything else to stock Linux. A tiny monitor under the
operating system draws the boundary with the CPU vendor's own hardware and does nothing more.

The boundary is the wall, and each isolated thing in it is a brick. Linux already has a command called `wall`,
so ours is called `bricks`.

## Can I use it?

**No, not to protect anything.** There is no monitor that boots and no engine yet.

| Part | State |
|---|---|
| What isolation means | stated and proved in Lean, for memory, devices, channels and cores. Interrupts and failing closed are only written down |
| The decisions of the monitor | small Rust functions, each proved against its contract in its compiled form |
| Starting a machine from a signed plan | written, and tested on a test board in ordinary memory |
| Ending bricks and changing plans | next |
| The monitor for AMD, and the engine | not written |
| Prototypes | three small monitors that ran in an emulator, and `unbox`, which runs an image as a confined Linux process |

[Status](docs/status.md) says more, with the known weak spots.

## Read on

| Read | For |
|---|---|
| [Getting started](docs/getting-started.md) | what you can try today |
| [Guarantees](docs/guarantees.md) | what is promised, what is not, and how far each promise has got |
| [Brief](docs/brief.md) | what it is for, what is not in scope, and when to stop |
| [Design](docs/design.md) | how it works |
| [Theorem](specs/theorem.md) | what isolation means here, exactly |
| [All documentation](docs/README.md) | the rest, also as [a website](https://witlox.github.io/wall/) |
| [Contributing](CONTRIBUTING.md) | setting up a machine to change it |

Questions and problems go to the [issues](https://github.com/witlox/wall/issues). Licensed under
[Apache-2.0](LICENSE).
