    mrs x0, cntvct_el0
    mrs x1, cntfrq_el0
    lsl x1, x1, #1
    add x0, x0, x1, lsl #2
1:  mrs x2, cntvct_el0
    cmp x2, x0
    b.lo 1b
    mov x0, #1
    msr S3_0_C12_C12_5, x0        // ICC_SRE_EL1
    isb
    mov x0, #1
    movk x0, #0x0200, lsl #16     // interrupt 2 (Linux: stop this CPU) to core 0
    msr S3_0_C12_C11_5, x0        // ICC_SGI1R_EL1
    isb
2:  msr S3_0_C12_C11_5, x0
    b 2b
