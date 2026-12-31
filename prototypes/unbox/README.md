# unbox (prototype)

Runs the one real binary of an OCI image as a confined native process. No namespaces, overlayfs or daemon.
x86-64 only, run as root (it drops to uid 65534), needs Landlock with TCP rules (kernel 6.7+).

Input is a directory with the image's `config.json` and its merged layers in `root/`. Pulling, merging
and building are not included; use skopeo/umoci or a registry client.

    cargo build --release
    unbox plan <image> [--binary P]
    unbox run <image> <new-stage-dir> --ro /public --bind 8080 --env SERVER_PORT=8080 --syscalls examples/sws.sys

Handles used in the tests (amd64 images from Docker Hub, 2026-12-28):

| Image | Options besides --bind, --env and --syscalls |
|---|---|
| joseluisq/static-web-server:2 | `--ro /public` |
| getmeili/meilisearch:latest | `--rw /meili_data --rw /tmp --snapshot /proc/meminfo --snapshot /proc/stat` |
| vaultwarden/server:latest | `--binary /vaultwarden --ro /web-vault --rw /data --rw /tmp` |

The syscall lists come from short observed runs (strace), so paths that were not exercised can kill the process.

Known gaps: no cgroup limits, no signature or digest check, no outbound connections, no handed-over sockets,
no UDP or DNS, dlopen dependencies are not found, all units share uid 65534, stdio is inherited.
Leaving out `--syscalls` runs WITHOUT a syscall filter (observe mode).
