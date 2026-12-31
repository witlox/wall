# Start on a new machine

Linux x86-64, about 10 GB free. Anneal supports other systems too, but this was only tried there.

1. Rust from [rustup.rs](https://rustup.rs), then `bubblewrap`, `make`, `python3` and `git` from your distribution.
   `~/.cargo/bin` has to be on your `PATH`, because `make verify` calls `cargo-anneal` from there.
   Anneal uses bubblewrap to run the compiler in a sandbox. On Ubuntu 24.04 and later it also needs
   `sudo sysctl -w kernel.apparmor_restrict_unprivileged_userns=0`. That loosens a protection for the whole
   machine and lasts until the next reboot.
2. `git clone https://github.com/witlox/wall.git && cd wall`.
3. `make setup` (about 1 GB of downloads), then `make`, then `make verify`. All three should pass before any work.
4. `claude` in this folder, and trust it when asked, because the settings, agents and hook come from the
   repository. Then:

       /analyst Start with the "Ask first" questions in specs/SEED.md.

Approve the statement files yourself, in your own terminal, with `make approve`. Claude is set up not to.
