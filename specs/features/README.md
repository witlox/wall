# Scenarios

One file per clause of the [theorem](../theorem.md). Each scenario names the rules it shows, from
[invariants.md](../invariants.md), and says whether it runs. Many show only a part of their rule.

| Tag | Means |
|---|---|
| `@runs` | a test, run by `make test` through `crates/acceptance`, on a test board in ordinary memory. No real TPM, CPU or IOMMU takes part |
| `@waits-code` | needs code that is not written, and then runs on any Linux machine |
| `@waits-monitor` | needs the monitor. An emulator with an emulated TPM is enough to show it |
| `@waits-hardware` | needs a real AMD machine, because an emulator would prove nothing |
