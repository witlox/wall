# Evidence

What has been run, and where. How far each promise has got is in [guarantees.md](guarantees.md), and each rule in
[specs/invariants.md](../specs/invariants.md).

## On every change

CI runs these for each push to `main` and each pull request.

| Command | Shows | Does not show |
|---|---|---|
| `make verify` | the claims of the theorem and the bridge follow from their rules, and the compiled Rust functions meet their contracts | that the claims are the right ones, or that hardware behaves like the model |
| `make test` | the code around those functions, through its real entry point, on a test board: a plan is trusted, checked, recorded and followed, or refused with a reason | anything about a real CPU, IOMMU or TPM. The test board is ordinary memory, and we wrote it ourselves |
| `make check` | no document claims more than the evidence it names, and the checks themselves catch planted defects | that the evidence is good |

What each scenario says is in [specs/features/](../specs/features/README.md).

## Prototypes

Run once, on 2026-12-28, and kept in [prototypes/](../prototypes/README.md). The monitor rows ran only in QEMU on an
emulated Arm machine. The last row (`unbox`) ran directly on x86-64 Linux, without a monitor.

| Claim | Result | Prototype |
|---|---|---|
| A 71-line monitor confines a tiny test program | 4 attacks blocked. With the second stage off, the secret leaked | [partition-monitor](../prototypes/partition-monitor/README.md) |
| Two unmodified Ubuntu kernels run side by side | yes, one core each, with no emulation | [linux-on-monitor](../prototypes/linux-on-monitor/README.md) |
| Root in one cannot read the other or the monitor | blocked, and the neighbour keeps running | [linux-on-monitor](../prototypes/linux-on-monitor/README.md) |
| One cannot kill the other with an interrupt | the first version failed this, the second passes (`I-K2`) | [linux-on-monitor](../prototypes/linux-on-monitor/README.md) |
| Stock nftables filters a channel between two bricks | yes. A broken rules file keeps the channel closed (`I-F2`) | [linux-firewall-unit](../prototypes/linux-firewall-unit/README.md) |
| Images from Docker Hub run as confined native processes | 3 of 3 tried, with 50 to 64 system calls | [unbox](../prototypes/unbox/README.md) |

`sh prototypes/partition-monitor/run.sh` runs the four attacks and the control in about a second once it is built. It
needs `qemu-system-aarch64` and the Rust target `aarch64-unknown-none-softfloat`. It was repeated on 2026-12-31 in QEMU
10.0.13 with the same result. The other three need files that are not in this repository: Ubuntu kernels and packages,
or an unpacked image. Each README says which, and lists the limits of what it shows. CI runs none of the prototypes.

## Not tested

AMD, the IOMMU, a real network card or GPU, several cores in one brick, start and stop at run time, measured boot, or
any monitor on a real machine. Signatures and wiping are tested on the test board only.
