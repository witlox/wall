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

## The website

`make site` builds [the website](https://witlox.github.io/wall/) from the same Markdown files, in `target/site/book`.
It needs [mdbook](https://github.com/rust-lang/mdBook) and fails on a dead link. A new page also needs a line in
[docs/site.py](docs/site.py). Do not type numbers that can be counted: the page with numbers and two of the badges are
made from the files.

## Versions

A version is the year, the number of [ADRs](specs/architecture/adr/README.md) and the number of commits, such as
`v2026.10.40`. It names a state of the repository and promises nothing about compatibility. The [release
workflow](.github/workflows/release.yml) makes the tag, after all checks and only if the owner has approved every
claim. Nobody tags by hand. Releases are marked as pre-release until there is a monitor that ran on a real machine and
was reviewed. The crates are not published and stay at 0.0.0. The number that a monitor carries (`I-S15`) is a
different one.

## Approval

Only the owner approves what is claimed, in their own terminal, with `make approve`. Claude is set up not to.
