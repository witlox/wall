# boot.sh <second.dtb> <seconds>
cd "$(dirname "$0")"; L=${L:-./guest}; T=${TD:-target}/aarch64-unknown-none-softfloat/release/partition
ld(){ echo "-device loader,file=$1,addr=$2,force-raw=on"; }
timeout $2 qemu-system-aarch64 -M virt,virtualization=on,gic-version=3 -cpu cortex-a72 -smp 2 -m 1G -display none -monitor none -serial stdio -kernel $T \
 $(ld $L/Image 0x50000000) $(ld $L/initrd 0x5a000000) $(ld a.dtb 0x5c000000) $(ld ${IMG2:-$L/Image} 0x60000000) $(ld $L/initrd 0x6a000000) $(ld $1 0x6c000000) </dev/null
