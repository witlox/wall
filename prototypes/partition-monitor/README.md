# Partition monitor (sketch)

71 lines of Rust and assembly at Arm EL2, plus a test harness. It gives each partition one core and one
physical memory range through the CPU's second-stage page tables. It emulates nothing and offers no calls:
any trap into it ends the partition.

`sh run.sh` runs four attacks in QEMU (read the neighbour, overwrite the monitor, touch a device, call
firmware) and a control with the second stage off, where the neighbour's secret is read.

Shown only in QEMU, with tiny payloads. Not done: booting Linux, interrupts and inter-core signals, DMA
(needs the SMMU/IOMMU), device assignment, scrubbing, measured boot, starting or replacing partitions, x86.
Shared caches and other timing channels are not addressed.
