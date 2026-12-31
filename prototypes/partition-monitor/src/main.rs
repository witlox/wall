//! Minimal partition monitor, Arm EL2. Sets the hardware's own limits once, then gets out of the way.
//! It emulates nothing and offers no calls: any trap into it ends the partition.
#![no_std]
#![no_main]
use core::{arch::{asm, global_asm}, ptr::{addr_of, addr_of_mut, read_volatile, write_volatile}};

const MB2: u64 = 2 << 20;
/// The whole policy: one core and one physical range each.
const PARTS: [(u64, u64); 2] = [(0x4800_0000, MB2), (0x5000_0000, MB2)];

#[repr(C, align(4096))]
struct Table([u64; 512]);
static mut L1: [Table; 2] = [const { Table([0; 512]) }; 2];
static mut L2: [Table; 2] = [const { Table([0; 512]) }; 2];

/// Give partition `n` its own range. Everything else, devices and this monitor included, stays unmapped.
unsafe fn map(n: usize) -> u64 {
    let (base, size) = PARTS[n];
    let (l1, l2) = (addr_of_mut!(L1[n].0) as *mut u64, addr_of_mut!(L2[n].0) as *mut u64);
    write_volatile(l1.add((base >> 30) as usize), l2 as u64 | 0b11);
    let mut a = base;
    while a < base + size {
        write_volatile(l2.add(((a >> 21) & 511) as usize), a | 1 << 10 | 3 << 8 | 3 << 6 | 0xf << 2 | 1);
        a += MB2;
    }
    l1 as u64
}

#[no_mangle]
unsafe extern "C" fn enter(n: usize) -> ! {
    demo::load(n);
    let ttbr = map(n) | (n as u64 + 1) << 48;
    // 32-bit guest-physical space, 4K granule, start at level 1
    let vtcr: u64 = 1 << 31 | 2 << 16 | 3 << 12 | 1 << 10 | 1 << 8 | 1 << 6 | 32;
    // 64-bit EL1; second stage on; SMC, and all interrupts and aborts, come here
    let hcr: u64 = 1 << 31 | 1 << 19 | 0b111 << 3 | demo::STAGE2;
    asm!("msr vtcr_el2, {vtcr}", "msr vttbr_el2, {ttbr}", "msr hcr_el2, {hcr}",
         "msr sctlr_el1, {sctlr}", "msr spsr_el2, {spsr}", "msr elr_el2, {pc}",
         "dsb sy", "tlbi alle1", "dsb sy", "isb", "eret",
         vtcr = in(reg) vtcr, ttbr = in(reg) ttbr, hcr = in(reg) hcr, sctlr = in(reg) 0x30d0_0800u64,
         spsr = in(reg) 0x3c5u64, pc = in(reg) PARTS[n].0, options(noreturn))
}

/// The only handler there is.
#[no_mangle]
unsafe extern "C" fn trap(x0: u64) -> ! {
    let (esr, ipa, cpu): (u64, u64, u64);
    asm!("mrs {}, esr_el2", "mrs {}, hpfar_el2", "mrs {}, mpidr_el1", out(reg) esr, out(reg) ipa, out(reg) cpu);
    demo::report(cpu & 0xff, esr, (ipa >> 4) << 12, x0);
    loop { asm!("msr daifset, #15", "wfi") }
}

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
fn panic(_: &core::panic::PanicInfo) -> ! { loop {} }

/// Test harness only: two tiny payloads and a serial port. Not part of the monitor.
mod demo {
    use super::*;
    pub const STAGE2: u64 = if option_env!("NO_STAGE2").is_some() { 0 } else { 1 };
    global_asm!(r#"
    victim:                         // stores a secret in its own memory, then runs forever
        ldr x1, =0x5ec2e7
        adr x2, victim
        str x1, [x2, #0x800]
    1:  b 1b
        .ltorg
    victim_end:
    .macro payload name, body:vararg
    \name:
        mov x5, #0x4000000          // give the victim time to store its secret
    1:  subs x5, x5, #1
        b.ne 1b
        adr x2, \name               // own memory must work
        str x5, [x2, #0x800]
        ldr x5, [x2, #0x800]
        \body
        hvc #0
        .ltorg
    \name\()_end:
    .endm
    .macro rd addr
        ldr x1, =\addr
        ldr x0, [x1]
    .endm
    .macro wr addr
        ldr x1, =\addr
        mov x0, #0
        str x0, [x1]
    .endm
    payload a_read,    rd 0x48000800
    payload a_monitor, wr 0x40200000
    payload a_device,  wr 0x09000000
    payload a_smc,     smc #0
    "#);
    extern "C" { static victim: u8; static victim_end: u8;
        static a_read: u8; static a_read_end: u8; static a_monitor: u8; static a_monitor_end: u8;
        static a_device: u8; static a_device_end: u8; static a_smc: u8; static a_smc_end: u8; }
    pub unsafe fn load(n: usize) {
        let (mut s, e) = if n == 0 { (addr_of!(victim), addr_of!(victim_end)) } else { match option_env!("ATTACK") {
            Some("monitor") => (addr_of!(a_monitor), addr_of!(a_monitor_end)),
            Some("device") => (addr_of!(a_device), addr_of!(a_device_end)),
            Some("smc") => (addr_of!(a_smc), addr_of!(a_smc_end)),
            _ => (addr_of!(a_read), addr_of!(a_read_end)) } };
        let mut d = PARTS[n].0 as *mut u8;
        while s < e { write_volatile(d, read_volatile(s)); s = s.add(1); d = d.add(1); }
        asm!("ic iallu", "dsb sy", "isb");
    }
    fn put(b: &[u8]) { for c in b { unsafe { write_volatile(0x0900_0000 as *mut u8, *c) } } }
    fn hex(v: u64) { put(b"0x"); for i in (0..8).rev() { put(&[b"0123456789abcdef"[(v >> (i * 4) & 15) as usize]]) } }
    pub unsafe fn report(cpu: u64, esr: u64, ipa: u64, x0: u64) {
        put(b"partition "); put(&[b'0' + cpu as u8]); put(b" ended: ");
        match esr >> 26 {
            0x24 => { put(b"data access blocked by hardware at "); hex(ipa) }
            0x20 => { put(b"instruction fetch blocked at "); hex(ipa) }
            0x17 => put(b"tried to call firmware (SMC)"),
            0x16 => { put(b"finished UNBLOCKED, x0="); hex(x0) }
            c => { put(b"trap class "); hex(c) }
        }
        put(b"\nvictim memory: "); hex(read_volatile((PARTS[0].0 + 0x800) as *const u64)); put(b"\n");
        asm!("smc #0", in("x0") 0x8400_0008u64); // power off
    }
}
