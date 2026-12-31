# The Lean parts

What the Lean files in this repository are, why they exist and how they work. You need no Lean to read this page.

## What

[Lean](https://lean-lang.org) is a programming language in which you can also write down a claim and a proof of it. A
small program, the kernel, checks every step of the proof. If a step is missing or wrong, the file does not compile.

There are three kinds of Lean here:

| Part | Is about | Files |
|---|---|---|
| The theorem | isolation as an idea: an imagined machine with memory, bricks and devices | `verification/theorem/` |
| The units | a few small Rust functions each, in the form the compiler made of it | `verification/<unit>/`, now `region_kernel` and `table_kernel`. `page_kernel` and `wall_kernel` have a claim and no function yet |
| The bridge | how the two belong together: a monitor that uses these functions in the described way is such a machine | `verification/bridge/` |

All are split in the same way. One file says **what is claimed** and is meant to be read: `Statement.lean` or
`Spec.lean`. The other shows **that it is true**, and only the computer has to read it: `Proof.lean`.

## Why

**A test tries some cases, a proof covers all of them.** For a wall between hostile neighbours the case nobody thought
of is the one that matters.

**Writing the claim down finds mistakes before there is code.** The first version of the theorem said that a new brick
starts with empty memory. That sounds safe, and it was proved. It also meant that no brick could ever contain a
program. Words had hidden that, and the model did not.

**You have to trust less.** You need to read and agree with the claims. You do not need to trust whoever wrote the
proof, person or AI, because the kernel checks it. That is why only the owner approves a claim, and anybody may write
a proof.

## How: the theorem

The model is a description of a machine, small enough to read in one sitting.

**1. The machine.** Memory is cut into frames, and each frame has one owner:

```lean
inductive Owner where
  | free
  | monitor
  | handover
  | brick (u : BrickId)
  | chan (a b : BrickId)
```

The machine is what is in each frame, who owns it, which frames each brick can reach, who holds each device, and which
frames each device can reach.

**2. The rules.** `WF` lists what the monitor has to keep true. The first of its three rules reads: whatever brick `u`
can reach, `u` holds.

```lean
mapped : ∀ u f, m.maps u f = true → (m.owner f).holds u = true
```

Read `∀ u f` as "for every brick `u` and frame `f`", and `→` as "then".

**3. The steps.** `Step` lists everything that can happen: a brick writes, a device writes, bricks start, a brick
stops, the monitor puts a program in place. `Admit` says when a start is allowed. A hostile brick may take any of its
steps in any order.

**4. The claims.** Each is a sentence about every machine and every sequence of steps. This one is isolation:

```lean
def Isolation : Prop :=
  ∀ (v : BrickId) (m m' : Machine), WF m → Run v m m' → WF m' ∧ SameView v m m'
```

In words: take any brick `v` and any machine `m` that keeps the rules. Let bricks that have no channel with `v` do
whatever they can, for as long as they like, until the machine is `m'`. Then the rules still hold, and `v` still
reaches the same memory with the same content.

**5. The proof.** It shows that one step keeps the rules and leaves `v` alone. A run of any length is then many of
those steps.

**6. The counterexamples.** A claim can be true for a silly reason, for example because nothing can happen in the
model. So `Proof.lean` also has small concrete machines. In `isolation_nonvacuous` a brick really does something. In
`mapped_is_needed` one table entry is wrong, and a neighbour's memory changes. That shows the rule does work.

## How: the Rust functions

The theorem says that the rules are enough. Something still has to follow them. Every decision of that kind goes into
a small Rust function over plain numbers, such as "do these two memory ranges overlap?".

`Spec.lean` says what the answer must mean, without looking at the code. If `regions_disjoint` says yes, then no
address lies in both ranges. [Anneal](https://crates.io/crates/cargo-anneal) compiles the Rust, translates the result
to Lean, and the proof shows that it meets the spec for every possible input. When somebody changes the function, the
proof is checked against the new version.

## How: the bridge

The theorem speaks about frames and owners, the functions about numbers. The bridge joins them. Its `Statement.lean`
describes a monitor that asks the functions and acts on their answers, and `Proof.lean` shows that everything such a
monitor does is a step the theorem allows. The hard part is the page tables: a core walks through up to four of them,
and the proof follows every such walk and shows that it ends in the brick's own memory. What the monitor remembers and
what the hardware does are two different things there, so that a monitor which forgets to stop a core fails.

The bridge also lists what it assumes about the code around the functions, for example that each brick of a plan is
compared with every other one. No proof covers these assumptions. The scenarios in `specs/features/` have to show them.
For now the bridge covers memory and cores. It has no channels, no devices, and nothing about which plan is accepted.

## What a proof does not tell you

- **That the claim is the right one.** The empty brick above was proved. Read the claims, and doubt them.
- **That real hardware behaves like the model.** That is assumed, and listed in section 2 of
  [the theorem](../specs/theorem.md).
- **Anything about what the model leaves out**, such as time, caches and what is inside a device: section 5 there.
- **That code uses the function.** [specs/invariants.md](../specs/invariants.md) keeps *modelled*, *proven* and
  *enforced* apart for that reason.

## Try it

After the set-up in [CONTRIBUTING.md](../CONTRIBUTING.md), check the theorem. It takes seconds:

    python3 verification/verify.py theorem

Now break it. In `Statement.lean`, find `def stop` and let a brick that stops leave its data behind, by changing the
line that starts with `mem f :=` to

    mem f := m.mem f

Run the check again. It fails in `wf_stop`, at the rule that a free frame is empty, because that is no longer true.
Put the line back when you are done.

## Where to read on

1. [Statement.lean](../verification/theorem/Statement.lean), from top to bottom, next to
   [specs/theorem.md](../specs/theorem.md), which says the same in words
2. [region_kernel/Spec.lean](../verification/region_kernel/Spec.lean) next to
   [kernel.rs](../crates/region/src/kernel.rs)
3. [verification/](../verification/README.md) for the commands, what the checks catch, and how approval works
4. [Theorem Proving in Lean](https://lean-lang.org/theorem_proving_in_lean4/) to learn the language
