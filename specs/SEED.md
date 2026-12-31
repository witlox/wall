# Seed for the first analyst session

This is not a specification. It lists what has to be asked, most important first. Ask at most three questions at a
time. Say what you infer and let the owner correct it. Write each answer into `decisions.md` in the same turn.

## Ask first: these change the theorem

All were answered on 2026-12-31: decisions 21, 22, 24, 25, 29, 30 and 34 to 42. The owner can still overrule 43.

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
| Plan | the signed configuration of a machine: every brick on it, with what each gets | is a plan ever for a part of a machine? |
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
| T6 | The monitor can take a core back from a brick that switched its interrupts off | send that core an NMI on the Zen 4 machine and see that the brick ends |
| T7 | A brick can ask the TPM for a signed report while only the monitor can change what it reports | read how the target machine's TPM separates its users, then try it there |
| T8 | The firmware can start a new monitor once and go back to the old one by itself, also when the new one hangs | on the target machine: a one-time boot entry (UEFI `BootNext`), and the hardware watchdog |
| T9 | The IOMMU of the target machine walks the same tables as the CPU | read the current IOMMU specification (AMD 48882), then let a device write inside and outside its brick's memory |
