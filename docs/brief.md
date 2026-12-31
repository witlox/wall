# Brief

## Problem

Assume that AI-assisted attackers find a way into every process that is not hardened enough. Linux, containers
and virtual machines start from broad permission and take things away, so each new kernel feature is a new hole
until somebody closes it. Patching that model one hole at a time does not end.

## What we build

Turn it around: a brick starts with nothing and is given named things.

- **Input**: an image that exists already, from a Dockerfile, a Helm chart or similar. We take the program and its
  files and run them natively. Building, storing, signing and scheduling images stay with the tools that do it now.
- **Envelope**: for example 2 cores, 2 GB and 1 GPU. Inside it the brick does what it likes, hyperthreads and AVX
  included.
- **Handles**: a device it owns whole, or a channel shared with exactly one other brick. There is nothing else, so
  a privileged mode would have no meaning.
- **Boundary**: second-stage page tables and the IOMMU, which the vendor builds and patches. No emulated machine
  on top of it.
- **Everything else is stock Linux.** The network is a handle. Filtering it is an ordinary brick that runs
  nftables.

## Order of work

What isolation means is stated and proved in Lean first. Each rule the proof needs gets a scenario that shows it from
outside, and a place in the [architecture](../specs/architecture/architecture.md). Then come the contracts of the small
functions that decide, and Anneal proves their compiled form. The scenarios show that the parts are connected. Code comes
last. The monitor comes before the engine.

## Not in scope

Emulated devices, overcommit, live resize, a daemon, an API server, an image builder, a registry, networking or
storage features, scheduling. Any orchestrator can sit on top.

## Success

1. An unmodified image runs on one AMD Zen 4 machine, next to a hostile neighbour with root in its own brick, and
   every attack in the suite fails.
2. The engine stays under 2,000 lines, and so does everything of ours that runs in the monitor, checked on every
   commit.
3. Every rule the theorem needs is proved or enforced, and the rest is on a list of assumptions.
4. Someone outside the project has reviewed the monitor before it protects anything real.

## When to stop

If the monitor reaches 2,000 lines or needs to emulate a device, stop and think again. Do not swap in a bigger
monitor: small is the point. Without the monitor, bricks that do not trust each other get a machine each.

[Tyche](https://arxiv.org/abs/2507.12364) was the fallback at first and no longer is. It has about 10,000 lines of
Rust, supports nested and shared domains that we do not need, and its paper describes no AMD version.
