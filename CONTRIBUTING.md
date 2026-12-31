# Contributing

Using wall is described in [docs/getting-started.md](docs/getting-started.md). This page is for changing it.

## Set up a machine

Linux x86-64, about 10 GB free. Anneal supports other systems too, but this was only tried there.

1. Rust from [rustup.rs](https://rustup.rs), then `bubblewrap`, `make`, `python3` and `git` from your distribution.
   `~/.cargo/bin` has to be on your `PATH`, because `make verify` calls `cargo-anneal` from there.
   Anneal uses bubblewrap to run the compiler in a sandbox. On Ubuntu 24.04 and later it also needs
   `sudo sysctl -w kernel.apparmor_restrict_unprivileged_userns=0`. That loosens a protection for the whole
   machine and lasts until the next reboot.
2. `git clone https://github.com/witlox/wall.git && cd wall`.
3. `make setup` (about 1 GB of downloads), then `make`, then `make verify`. All three should pass before any work.

## Make a change

Meaning comes before code. [CLAUDE.md](CLAUDE.md) has the order of work and the rules, for people as well as for
Claude, and [.claude/](.claude/README.md) the skills and agents. Where the project stands is in
[docs/status.md](docs/status.md).

With Claude Code, start `claude` in this folder and trust it when asked, because the settings, agents and hook come from
the repository. Then use `/progress`.

Run `make` before every commit and `make verify` after a change to a proof or a `kernel.rs`. What they check is in
[verification/](verification/README.md).

## Approval

Only the owner approves what is claimed, in their own terminal, with `make approve`. Claude is set up not to.
