# boot.sh <net.dtb|open.dtb> <seconds>
cd "$(dirname "$0")"; I=${I:-/tmp/lk/Image}; ld(){ echo "-device loader,file=$1,addr=$2,force-raw=on"; }
timeout $2 qemu-system-aarch64 -M virt,virtualization=on,gic-version=3 -cpu cortex-a72 -smp 2 -m 1G -display none -monitor none -serial stdio -kernel target/aarch64-unknown-none-softfloat/release/partition \
 $(ld $I 0x50000000) $(ld net.cpio 0x5a000000) $(ld $1 0x5c000000) $(ld $I 0x60000000) $(ld ag.cpio 0x6a000000) $(ld ag.dtb 0x6c000000) </dev/null
