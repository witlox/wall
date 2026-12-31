# Prototypes

Evidence, not a starting point for production code. They are outside the workspace and outside the checks.

| Folder | Shows | Tested on |
|---|---|---|
| `unbox` | an image from Docker Hub runs as a confined native process | x86-64 Linux |
| `linux-on-monitor` | two unmodified Linux kernels, separated by a 118-line monitor | QEMU, Arm |
| `linux-firewall-unit` | the same with a channel, and stock nftables in between | QEMU, Arm |
