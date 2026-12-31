---
paths:
  - "crates/**"
---
# Rust

- `kernel.rs`: `const fn`, integers in, a boolean or integer out, no panics, no arithmetic that can wrap. The doc
  comment names the invariant.
- A refusal says which rule refused. When something cannot be checked, refuse.
- Each dependency is attack surface. The monitor may use existing crates for digests and signatures and for nothing
  else (decision 54). Each crate, there and in the engine, needs a reason in `specs/decisions.md`.
- `unsafe` is denied by default. Allow it per block, only where hardware is touched, with a `SAFETY:` comment that
  names the invariant it relies on.
