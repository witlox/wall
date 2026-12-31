#!/bin/sh
# Needs qemu-system-aarch64 and: rustup target add aarch64-unknown-none-softfloat
cd "$(dirname "$0")"
go() { echo "== $1"; shift
  env "$@" CARGO_TARGET_DIR="${T:-/tmp/partition-target}" cargo build --release -q || exit 1
  timeout 20 qemu-system-aarch64 -M virt,virtualization=on,gic-version=3 -cpu cortex-a72 -smp 2 -m 512 -display none -monitor none -serial stdio \
    -kernel "${T:-/tmp/partition-target}/aarch64-unknown-none-softfloat/release/partition" </dev/null; }
go "read the neighbour" ATTACK=read
go "overwrite the monitor" ATTACK=monitor
go "touch a device" ATTACK=device
go "call firmware" ATTACK=smc
go "CONTROL: read the neighbour, second stage off" ATTACK=read NO_STAGE2=1
