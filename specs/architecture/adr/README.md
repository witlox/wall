# Architecture decisions

The decisions that shape the system, with the alternatives and what follows from them. The log of all decisions, and who
made them, is [decisions.md](../../decisions.md). When a decision changes, it gets a new row there, and the ADR here is
rewritten to say what holds now.

| ADR | Decision |
|---|---|
| [001](001-monitor-under-every-system.md) | A small monitor under every operating system |
| [002](002-rust-lean-anneal.md) | Rust, with Lean and Anneal from the first step |
| [003](003-amd-zen4-first.md) | AMD Zen 4 first |
| [004](004-plan-is-configuration.md) | The plan is the configuration of the machine |
| [005](005-control-brick.md) | An ordinary brick hands over the plan by ending |
| [006](006-one-boot-chain-two-keys.md) | One chain from power-on to brick, with two keys |
| [007](007-shared-page-tables.md) | Cores and devices of a brick share its page tables |
| [008](008-no-promise-about-time.md) | No promise about time |
| [009](009-channels-with-two-ends.md) | Bricks meet only in channels with two named ends |
| [010](010-one-line-of-steps.md) | One line of steps, with the hardware behind an interface |
