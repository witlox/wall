# Hardware

AMD Zen 4 and later first, because by its documentation AVIC lets cores of one brick interrupt each other with
no trap and with a table per brick. Nobody has measured that here yet (`T1`). All platforms were checked on 2026-12-28
from documentation only:

| Platform | Interrupts between a brick's own cores without a trap | Verdict |
|---|---|---|
| AMD Zen 4 and later | yes, AVIC | first |
| Intel Sapphire Rapids and later | yes, but CPUID always traps | needs a small exception to `I-F1` |
| Arm GICv3 and GICv4 | no, sending traps | one core per brick, as in the prototype |
| Arm GICv5 | yes | no chip found on sale |
| RISC-V | not checked in depth | watch |

A full GPU goes to one brick. Splitting a card (SR-IOV) is optional and later: Realtek cards cannot, and AMD
offers it only on Instinct and the Radeon PRO V710. No Intel network cards. AVIC may be switched off on mobile
chips, so a laptop gets process mode.

What still has to be measured on a real machine is in [specs/SEED.md](../specs/SEED.md), `T1` to `T5`.
