# Seed for the first analyst session

This is not a specification. It lists what has to be asked, most important first. Ask at most three questions at a
time. Say what you infer and let the owner correct it. Write each answer into `decisions.md` in the same turn.

## Ask first: these change the theorem

1. **How does the image reach the monitor?** (G6) A plan is picked up when the control brick ends, and that is also
   when its memory is wiped. Suggested: the plan and image sit in a region that the monitor takes over, checks and
   then hands to the new brick, so nothing is copied.
2. **What happens when the control brick ends without a valid plan?** (G7) Suggested: the monitor starts the last
   good plan for the control brick again and touches nothing else.
3. **Is timing in or out?** (G5) Out is honest and cheap if bricks are not after each other's keys. In means at least
   splitting the last-level cache.

## Ask next: these change the scope

4. Who is the first user: an agent box with a few bricks, or a server with many?
5. May two trust domains share a machine in process mode, or does the engine refuse?
6. May a brick divide its own envelope into smaller bricks?
7. Is "never overcommit" (`I-K3`) absolute, also on a laptop?
8. Do long training jobs need to save and resume when they move to a new brick, or is that the job's own business?
9. Who writes a plan, who signs it, and what does a person see when a new version asks for more?

## Words that need one meaning

| Word | Working meaning | Probe |
|---|---|---|
| Brick | one program from one image, with its envelope and handles | is a pod with a sidecar one brick or two? |
| Envelope | cores and memory | are devices in the envelope or beside it? |
| Handle | a named thing a brick was given | is a file or a volume a handle, or something inside a device? |
| Channel | memory that two bricks share | is there a one-way channel? |
| Plan | the signed list of what a brick gets | one plan per group that starts together. Does it also name the bricks that must stop first? |
| Monitor | the code under every operating system | does it include the boot loader stage? |
| Engine | the tool on Linux that prepares and asks | is it the control brick, or a tool that runs in it? |

Say *isolated*, not *jailed*.

## Assumptions to test, cheapest first

| # | Assumption | How to find out |
|---|---|---|
| T1 | AVIC runs a stock multi-core Linux with no trap after boot | a Zen 4 machine and trap counters. QEMU cannot show it |
| T2 | CPUID need not trap on AMD | read the current AMD manual (APM volume 2), then the same machine |
| T3 | The machine's IOMMU groups let one GPU and one network card be handed over alone | list the groups on the target mainboard |
| T4 | A graphics card can be reset completely between bricks | test with the actual card. Some AMD cards had trouble with this |
| T5 | A boot loader can start the monitor first with measured boot | prototype with the TPM of the target machine |
