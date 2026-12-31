ENTRY(_start)
SECTIONS {
  . = 0x40200000;
  .text : { KEEP(*(.text.boot)) *(.text*) }
  .rodata : { *(.rodata*) }
  .data : { *(.data*) }
  .bss (NOLOAD) : { *(.bss*) *(COMMON) }
  . = ALIGN(16); . += 0x8000; stack0 = .; . += 0x8000; stack1 = .;
  /DISCARD/ : { *(.eh_frame*) *(.comment) }
}
