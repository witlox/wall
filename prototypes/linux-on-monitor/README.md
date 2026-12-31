# Two stock Linux kernels on the partition monitor

118 lines of Rust and assembly at Arm EL2, plus a test harness. Each partition gets one core and 256 MB.
Tested in QEMU 8.2 with Ubuntu's unmodified arm64 kernel 6.8.0-71-generic.

- Memory: the CPU's second-stage page tables.
- Interrupts: a core receives only its own timers, directly from hardware. Linux programs a stand-in
  interrupt controller that is plain private RAM.
- No emulation and no calls. Any trap into the monitor ends the partition.

| Attack from partition 1 | Result |
|---|---|
| Root reads the neighbour's memory | blocked, partition 1 ended, neighbour keeps running |
| Root reads the monitor's memory | same |
| Same read of the neighbour with the second stage off (`NO_STAGE2=1`) | secret leaked |
| Kernel-level code sends "stop this CPU" interrupts to the neighbour | first version: neighbour died. Now: no effect |

Build: put the uncompressed kernel (`Image`) and a cpio archive of the static `init.c` binary (`initrd`) in `./guest`,
compile `a.dts` and `b.dts` with dtc (correct linux,initrd-end to your initrd size), `cargo build --release`,
then `sh boot.sh b.dtb 15`. `c.dtb` aims at the monitor instead; `IMG2=sgi.bin` runs the interrupt attack.

Limits: QEMU only; one core per partition (several cores need inter-core interrupts, which this disables);
no devices besides the timer, so no disk, network or GPU, and no IOMMU; both partitions share a debug serial port;
no signatures, measured boot, wiping, start or stop; timing channels are not addressed.
