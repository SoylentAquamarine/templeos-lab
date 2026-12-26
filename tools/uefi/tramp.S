# Long mode -> 32-bit protected mode, then into the TempleOS kernel at
# CORE0_32BIT_INIT, as if KStart16 had just switched to 32-bit mode.
# Copied to 0x1000 and entered with interrupts off, after ExitBootServices.
#   rcx = address of the kernel's SYS_GDT_PTR (10-byte limit/base)
#   rdx = CORE0_32BIT_INIT offset (relative to the kernel's boot code segment)
# Position independent: only RIP-relative and register addressing.
	.text
	.globl	tramp_start, tramp_end
	.code64
tramp_start:
	cli
	mov	$0x7000, %esp		# low stack, identity mapped
	mov	%edx, %esi		# survives the mode switch
	lgdt	(%rcx)
	pushq	$0x30			# CGDT.cs32: flat 32-bit code
	leaq	tramp32(%rip), %rax
	pushq	%rax
	lretq
	.code32
tramp32:
	mov	$0x60, %ax		# CGDT.ds: flat data
	mov	%ax, %ds
	mov	%ax, %es
	mov	%ax, %ss
	mov	%ax, %fs
	mov	%ax, %gs
	mov	%cr0, %eax		# paging off: leaves long mode
	and	$0x7FFFFFFF, %eax
	mov	%eax, %cr0
	mov	$0xC0000080, %ecx	# EFER.LME off
	rdmsr
	and	$0xFFFFFEFF, %eax
	wrmsr
	xor	%eax, %eax
	mov	%eax, %cr4
	mov	%eax, %cr3
	mov	$0x7000, %esp
	pushl	$0x20			# CGDT.boot_cs: base = kernel boot base
	pushl	%esi
	lret
tramp_end:
