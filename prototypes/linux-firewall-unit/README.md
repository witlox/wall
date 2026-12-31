# A stock Linux firewall between two isolated units

Unit NET holds the outside addresses and runs unmodified nftables on an unmodified Ubuntu arm64 kernel
(6.8.0-71-generic). Unit AGENT has no network of its own. They share one 2 MB channel, which each side sees as
an ordinary interface, `agent0`. Monitor: 120 lines (`src/main.rs`). Channel: 28 lines (`chan.h`), a user-space
bridge between the shared memory and a standard TUN device.

| Case (QEMU 8.2) | allowed address:443 | same address:22 | other address:443 |
|---|---|---|---|
| nftables loaded | connects | blocked | blocked |
| no firewall (`open.dtb`) | connects | connects | connects |
| rules file has a typo | blocked | blocked | blocked (channel never opens) |

In every case root in AGENT was stopped by the monitor when it tried to read NET's memory directly.

Rebuild: unpack Ubuntu noble arm64 packages linux-image-unsigned and linux-modules 6.8.0-71-generic, nftables,
libnftables1, libnftnl11, libmnl0, libjansson4, libgmp10, libedit2, libxtables12, libbsd0, libmd0, libtinfo6, libc6.
Put nft and its libraries in `net/`, create `ag/`, run `build.sh`, set linux,initrd-end in the .dts files to the cpio
sizes, compile them with dtc, `cargo build --release`, then `I=<uncompressed kernel> sh boot.sh net.dtb 24`.

Limits: the outside world is simulated by local addresses in NET, not a real card. The bridge polls and maps the
channel through /dev/mem as root; a real one should use a small driver or UIO. nftables filters addresses, not names.
