//! Partition monitor, Arm EL2, able to host an unmodified Linux per partition.
//! It programs the hardware's own limits once. It emulates nothing and offers no calls:
//! any trap into it ends the partition. Interrupts go straight from hardware to the partition.
#![no_std]
#![no_main]
use core::{arch::{asm, global_asm}, ptr::{addr_of, addr_of_mut, read_volatile, write_volatile}};

/// The whole policy: partition n owns core n and this physical range.
const PARTS: [(u64, u64); 2] = [(0x5000_0000, 0x1000_0000), (0x6000_0000, 0x1000_0000)];
/// Channels: a physical range shared by exactly two partitions.
const CHANNELS: [(u64, u64, u64, u64); 1] = [(0x7000_0000, 0x20_0000, 0, 1)];
// Board layout (QEMU virt, GICv3)
const GICD: u64 = 0x0800_0000;
const GICR: u64 = 0x080a_0000;
const FRAME: u64 = 0x2_0000; // one core's private interrupt registers

#[repr(C, align(4096))]
struct Pages<const N: usize>([u64; N]);
static mut TABLES: [[Pages<512>; 6]; 2] = [const { [const { Pages([0; 512]) }; 6] }; 2];
/// Linux insists on programming an interrupt controller. It gets private RAM that looks like one with a single
/// core and nothing shared. No trap and no emulation; writes to it simply have no effect.
/// Layout: 64 KB distributor, then the core's 128 KB private frame.
static mut FAKE_GIC: [Pages<24576>; 2] = [const { Pages([0; 24576]) }; 2];

const RAM: u64 = 1 << 10 | 3 << 8 | 3 << 6 | 0xf << 2;
const DEV: u64 = 1 << 10 | 3 << 6 | 1 << 2;

struct Map { t: *mut u64, used: usize }
impl Map {
    /// Map [ipa, ipa+len) to pa with 2 MB blocks where possible and 4 KB pages otherwise.
    unsafe fn add(&mut self, mut ipa: u64, mut pa: u64, len: u64, attr: u64) {
        let end = ipa + len;
        while ipa < end {
            let l2 = self.next(self.t, ipa >> 30 & 3);
            if (ipa | pa | (end - ipa)) & 0x1f_ffff == 0 || ((ipa | pa) & 0x1f_ffff == 0 && end - ipa >= 0x20_0000) {
                write_volatile(l2.add((ipa >> 21 & 511) as usize), pa | attr | 1); ipa += 0x20_0000; pa += 0x20_0000;
            } else {
                let l3 = self.next(l2, ipa >> 21 & 511);
                write_volatile(l3.add((ipa >> 12 & 511) as usize), pa | attr | 3); ipa += 0x1000; pa += 0x1000;
            }
        }
    }
    unsafe fn next(&mut self, t: *mut u64, i: u64) -> *mut u64 {
        let e = t.add(i as usize);
        if read_volatile(e) == 0 {
            self.used += 1;
            if self.used > 5 { stop() }
            write_volatile(e, self.t.add(512 * self.used) as u64 | 3);
        }
        (read_volatile(e) & !0xfff) as *mut u64
    }
}

/// Program the real controller once: this core receives its own timers and nothing else.
/// Interrupts sent by other cores stay disabled, so a neighbour cannot reach in.
unsafe fn timer_only(n: u64) {
    if n == 0 { write_volatile(GICD as *mut u32, 0x12); }
    let r = (GICR + n * FRAME) as *mut u32;
    write_volatile(r.add(0x14 / 4), 0);
    while read_volatile(r.add(0x14 / 4)) & 4 != 0 {}
    let s = r.add(0x1_0000 / 4);
    write_volatile(s.add(0x180 / 4), !0);               // all off
    write_volatile(s.add(0x80 / 4), !0);                // group 1
    for p in 0..8 { write_volatile(s.add(0x400 / 4 + p), 0xa0a0_a0a0); }
    write_volatile(s.add(0x100 / 4), 1 << 27 | 1 << 30); // virtual and physical timer on
}

#[no_mangle]
unsafe extern "C" fn enter(n: u64) -> ! {
    let i = n as usize;
    let mut m = Map { t: addr_of_mut!(TABLES[i]) as *mut u64, used: 0 };
    let (base, size) = PARTS[i];
    m.add(base, base, size, RAM);
    for (at, len, a, b) in CHANNELS { if n == a || n == b { m.add(at, at, len, RAM & !(0xf << 2) | 0x5 << 2); } }
    let g = addr_of_mut!(FAKE_GIC[i]) as *mut u32;
    let r = g.add(0x1_0000 / 4);
    write_volatile(g.add(0xffe8 / 4), 0x30); // "GICv3"; type register 0 means nothing shared
    write_volatile(r.add(0xffe8 / 4), 0x30);
    write_volatile(r.add(2), 1 << 4);        // the only frame,
    write_volatile(r.add(3), n as u32);      // belonging to this core
    m.add(GICD, g as u64, 0x1_0000, RAM);
    m.add(GICR + n * FRAME, r as u64, FRAME, RAM);
    timer_only(n);
    demo::devices(&mut m);

    let vtcr: u64 = 1 << 31 | 2 << 16 | 3 << 12 | 1 << 10 | 1 << 8 | 1 << 6 | 32;
    // 64-bit EL1; second stage on; firmware calls trap; interrupts are NOT routed here
    let hcr: u64 = 1 << 31 | 1 << 19 | demo::STAGE2;
    asm!("msr vtcr_el2, {vtcr}", "msr vttbr_el2, {ttbr}", "msr hcr_el2, {hcr}",
         "msr cntvoff_el2, xzr", "msr cnthctl_el2, {three}", "msr cptr_el2, {cptr}", "msr hstr_el2, xzr",
         "mrs x9, midr_el1", "msr vpidr_el2, x9", "mrs x9, mpidr_el1", "msr vmpidr_el2, x9",
         "mrs x9, pmcr_el0", "ubfx x9, x9, #11, #5", "msr mdcr_el2, x9",
         "msr S3_4_C12_C9_5, {sre}", "isb", "msr S3_4_C12_C11_0, xzr", // ICC_SRE_EL2, ICH_HCR_EL2
         "msr sctlr_el1, {sctlr}", "msr spsr_el2, {spsr}", "msr elr_el2, {pc}",
         "dsb sy", "tlbi alle1", "ic iallu", "dsb sy", "isb",
         "mov x0, {dtb}", "mov x1, xzr", "mov x2, xzr", "mov x3, xzr", "eret",
         vtcr = in(reg) vtcr, ttbr = in(reg) m.t as u64 | (n + 1) << 48, hcr = in(reg) hcr, three = in(reg) 3u64,
         cptr = in(reg) 0x33ffu64, sre = in(reg) 0xfu64, sctlr = in(reg) 0x30d0_0800u64, spsr = in(reg) 0x3c5u64,
         pc = in(reg) base, dtb = in(reg) base + 0x0c00_0000, in("x9") 0u64, options(noreturn))
}

/// The only handler there is.
#[no_mangle]
unsafe extern "C" fn trap() -> ! {
    let (esr, ipa, cpu): (u64, u64, u64);
    asm!("mrs {}, esr_el2", "mrs {}, hpfar_el2", "mrs {}, mpidr_el1", out(reg) esr, out(reg) ipa, out(reg) cpu);
    demo::report(cpu & 0xff, esr, (ipa >> 4) << 12);
    stop()
}
fn stop() -> ! { loop { unsafe { asm!("msr daifset, #15", "wfi") } } }

global_asm!(r#"
.section .text.boot
.globl _start
_start:
    mrs x9, mpidr_el1
    ands x9, x9, #0xff
    b.ne 2f
    adrp x0, stack0
    mov sp, x0
    ldr x0, =0xc4000003       // PSCI CPU_ON: core 1 enters below
    mov x1, #1
    adr x2, _start
    mov x3, #0
    smc #0
    mov x9, #0
    b 3f
2:  adrp x0, stack1
    mov sp, x0
3:  adr x1, vectors
    msr vbar_el2, x1
    isb
    mov x0, x9
    bl enter
.balign 2048
vectors:
.rept 16
    b trap
    .balign 128
.endr
"#);

#[panic_handler]
fn panic(_: &core::panic::PanicInfo) -> ! { stop() }

/// Test harness only: a serial port that both partitions may write to, and a report line.
mod demo {
    use super::*;
    pub const STAGE2: u64 = if option_env!("NO_STAGE2").is_some() { 0 } else { 1 };
    const UART: u64 = 0x0900_0000;
    pub unsafe fn devices(m: &mut Map) { m.add(UART, UART, 0x1000, DEV); let _ = addr_of!(TABLES); }
    fn put(b: &[u8]) { for c in b { unsafe { write_volatile(UART as *mut u8, *c) } } }
    fn hex(v: u64) { put(b"0x"); for i in (0..8).rev() { put(&[b"0123456789abcdef"[(v >> (i * 4) & 15) as usize]]) } }
    pub fn report(cpu: u64, esr: u64, ipa: u64) {
        put(b"\r\nMONITOR: partition "); put(&[b'0' + cpu as u8]); put(b" ended, ");
        match esr >> 26 { 0x24 => put(b"data access blocked at "), 0x20 => put(b"instruction fetch blocked at "), 0x17 => put(b"firmware call "), c => { put(b"trap class "); hex(c); put(b" ") } }
        hex(ipa); put(b"\r\n");
    }
}
