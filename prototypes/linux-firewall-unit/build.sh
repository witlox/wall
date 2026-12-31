# Assembles the two guests. N = directory with the unpacked Ubuntu arm64 packages listed in the README.
cd "$(dirname "$0")"; N=${N:-/tmp/lk/nf}
aarch64-linux-gnu-gcc -O2 -w -static init.c -o init || exit 1
cp init rules.nft net/; cp init ag/; rm -f net/m/*
for m in lib/libcrc32c net/netfilter/nfnetlink net/netfilter/nf_tables; do cp $N/lib/modules/6.8.0-71-generic/kernel/$m.ko.zst net/m/; done
for d in net ag; do (cd $d && find . | cpio -o -H newc 2>/dev/null) > $d.cpio; done
