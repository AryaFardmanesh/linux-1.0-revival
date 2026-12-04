/**
 * linux-1.0-revival/boot/head.S
 *
 * Bootloader 32-bit startup
 *
 * SPDX-License-Identifier: GPL-2.0-only
 *
 * Modernization & Porting:
 *   Copyright (C) 2026 Arya Fardmanesh <AryaFardmanesh.1383@gmail.com>
 *
 * Original Authors & Historical Lineage:
 *   Copyright (C) 1991, 1992 Linus Torvalds
 */

/*
 *  linux/boot/head.S
 *
 *  Copyright (C) 1991, 1992  Linus Torvalds
 */

/*
 *  head.S contains the 32-bit startup code.
 */

[bits 32]
[cpu 386]

section .text

global idt, gdt
global _idt, _gdt
global swapper_pg_dir, pg0
global _swapper_pg_dir, _pg0
global empty_bad_page
global _empty_bad_page
global empty_bad_page_table
global _empty_bad_page_table
global empty_zero_page
global _empty_zero_page
global tmp_floppy_area, floppy_track_buffer
global _tmp_floppy_area, _floppy_track_buffer
global startup_32

#include <linux/tasks.h>
#include <linux/segment.h>

#define CL_MAGIC_ADDR	0x90020
#define CL_MAGIC	0xA33F
#define CL_BASE_ADDR	0x90000
#define CL_OFFSET	0x90022

; نمادهای خارجی که در ادامه فراخوانی یا ارجاع داده می‌شوند
extern _stack_start
extern __edata
extern __end
extern _x86
extern _hard_math
extern _start_kernel
extern _printk

/*
 * swapper_pg_dir is the main page directory, address 0x00001000 (or at
 * address 0x00101000 for a compressed boot).
 */
startup_32:
	cld
	mov eax, KERNEL_DS
	mov ds, ax
	mov es, ax
	mov fs, ax
	mov gs, ax
	lss esp, [_stack_start]

/*
 * Clear BSS first so that there are no surprises...
 */
	xor eax, eax
	mov edi, __edata
	mov ecx, __end
	sub ecx, edi
	cld
	rep stosb

/*
 * start system 32-bit setup. We need to re-do some of the things done
 * in 16-bit mode for the "real" operations.
 */
	call setup_idt
	xor eax, eax

.check_a20:
	inc eax				; check that A20 really IS enabled
	mov [0x000000], eax		; loop forever if it isn't
	cmp dword [0x100000], eax
	je .check_a20

/*
 * Initialize eflags.  Some BIOS's leave bits like NT set.  This would
 * confuse the debugger if this code is traced.
 * XXX - best to initialize before switching to protected mode.
 */
	push 0
	popfd

/*
 * Copy bootup parameters out of the way. First 2kB of
 * _empty_zero_page is for boot parameters, second 2kB
 * is for the command line.
 */
	mov esi, 0x90000
	mov edi, _empty_zero_page
	mov ecx, 512
	cld
	rep movsd

	xor eax, eax
	mov ecx, 512
	rep stosd

	cmp word [CL_MAGIC_ADDR], CL_MAGIC
	jne .check_cpu

	mov edi, _empty_zero_page + 2048
	movzx esi, word [CL_OFFSET]
	add esi, CL_BASE_ADDR
	mov ecx, 2048
	rep movsb

.check_cpu:
/* check if it is 486 or 386. */
/*
 * XXX - this does a lot of unnecessary setup.  Alignment checks don't
 * apply at our cpl of 0 and the stack ought to be aligned already, and
 * we don't need to preserve eflags.
 */
	mov edi, esp			; save stack pointer
	and esp, 0xFFFFFFFC		; align stack to avoid AC fault
	mov dword [_x86], 3
	pushfd				; push EFLAGS
	pop eax				; get EFLAGS
	mov ecx, eax			; save original EFLAGS
	xor eax, 0x40000		; flip AC bit in EFLAGS
	push eax			; copy to EFLAGS
	popfd				; set EFLAGS
	pushfd				; get new EFLAGS
	pop eax				; put it in eax
	xor eax, ecx			; change in flags
	and eax, 0x40000		; check if AC bit changed
	je is386

	mov dword [_x86], 4
	mov eax, ecx
	xor eax, 0x200000		; check ID flag
	push eax
	popfd				; if we are on a straight 486DX, SX, or
	pushfd				; 487SX we can't change it
	pop eax
	xor eax, ecx
	and eax, 0x200000
	je is486

isnew:
	push ecx			; restore original EFLAGS
	popfd
	mov eax, 1			; Use the CPUID instruction to
	db 0x0F, 0xA2			; check the processor type
	and eax, 0xF00			; Set _x86 with the family
	shr eax, 8			; returned.
	mov dword [_x86], eax
	mov esp, edi			; restore esp
	mov eax, cr0			; 486+
	and eax, 0x80000011		; Save PG,PE,ET
	or eax, 0x50022			; set AM, WP, NE and MP
	jmp set_cr0

is486:
	push ecx			; restore original EFLAGS
	popfd
	mov esp, edi			; restore esp
	mov eax, cr0			; 486
	and eax, 0x80000011		; Save PG,PE,ET
	or eax, 0x50022			; set AM, WP, NE and MP
	jmp set_cr0

is386:
	push ecx			; restore original EFLAGS
	popfd
	mov esp, edi			; restore esp
	mov eax, cr0			; 386
	and eax, 0x80000011		; Save PG,PE,ET
	or eax, 2			; set MP

set_cr0:
	mov cr0, eax
	call check_x87
	call setup_paging
	lgdt [gdt_descr]
	lidt [idt_descr]
	jmp KERNEL_CS:reload_cs

reload_cs:
	mov eax, KERNEL_DS		; reload all the segment registers
	mov ds, ax			; after changing gdt.
	mov es, ax
	mov fs, ax
	mov gs, ax
	lss esp, [_stack_start]
	xor eax, eax
	lldt ax
	push eax			; These are the parameters to main :-)
	push eax
	push eax
	cld				; gcc2 wants the direction flag cleared at all times
	call _start_kernel
L6:
	jmp L6				; main should never return here, but
					; just in case, we know what happens.

/*
 * We depend on ET to be correct. This checks for 287/387.
 */
check_x87:
	mov dword [_hard_math], 0
	clts
	fninit
	fstsw ax
	cmp al, 0
	je .has_coprocessor
	mov eax, cr0			; no coprocessor: have to set bits
	xor eax, 4			; set EM
	mov cr0, eax
	ret

align 2
.has_coprocessor:
	mov dword [_hard_math], 1
	db 0xDB, 0xE4			; fsetpm for 287, ignored by 387
	ret

/*
 *  setup_idt
 *
 *  sets up a idt with 256 entries pointing to
 *  ignore_int, interrupt gates. It doesn't actually load
 *  idt - that can be done only after paging has been enabled
 *  and the kernel moved to 0xC0000000. Interrupts
 *  are enabled elsewhere, when we can be relatively
 *  sure everything is ok.
 */
setup_idt:
	lea edx, [ignore_int]
	mov eax, KERNEL_CS << 16
	mov ax, dx			; selector = 0x0010 = cs
	mov dx, 0x8E00			; interrupt gate - dpl=0, present

	lea edi, [_idt]
	mov ecx, 256
rp_sidt:
	mov [edi], eax
	mov [edi + 4], edx
	add edi, 8
	dec ecx
	jne rp_sidt
	ret

/*
 * Setup_paging
 *
 * This routine sets up paging by setting the page bit
 * in cr0. The page tables are set up, identity-mapping
 * the first 4MB.  The rest are initialized later.
 *
 * (ref: added support for up to 32mb, 17Apr92)  -- Rik Faith
 * (ref: update, 25Sept92)  -- croutons@crunchy.uucp 
 * (ref: 92.10.11 - Linus Torvalds. Corrected 16M limit - no upper memory limit)
 */
align 2
setup_paging:
	mov ecx, 1024 * 2		; 2 pages - swapper_pg_dir+1 page table
	xor eax, eax
	mov edi, _swapper_pg_dir	; swapper_pg_dir is at 0x1000
	cld
	rep stosd

/* Identity-map the kernel in low 4MB memory for ease of transition */
	mov dword [_swapper_pg_dir], _pg0 + 7		; set present bit/user r/w

/* But the real place is at 0xC0000000 */
	mov dword [_swapper_pg_dir + 3072], _pg0 + 7	; set present bit/user r/w
	mov edi, _pg0 + 4092
	mov eax, 0x03FF007		; 4Mb - 4096 + 7 (r/w user,p)
	std

.fill_pg0:
	stosd				; fill the page backwards - more efficient :-)
	sub eax, 0x1000
	jge .fill_pg0

	cld
	mov eax, _swapper_pg_dir
	mov cr3, eax			; cr3 - page directory start
	mov eax, cr0
	or eax, 0x80000000
	mov cr0, eax			; set paging (PG) bit
	ret				; this also flushes the prefetch-queue

/*
 * page 0 is made non-existent, so that kernel NULL pointer references get
 * caught. Thus the swapper page directory has been moved to 0x1000
 */
times (0x1000 - ($ - $$)) db 0
swapper_pg_dir:
_swapper_pg_dir:

/*
 * The page tables are initialized to only 4MB here - the final page
 * tables are set up later depending on memory size.
 */
times (0x2000 - ($ - $$)) db 0
pg0:
_pg0:

times (0x3000 - ($ - $$)) db 0
empty_bad_page:
_empty_bad_page:

times (0x4000 - ($ - $$)) db 0
empty_bad_page_table:
_empty_bad_page_table:

times (0x5000 - ($ - $$)) db 0
empty_zero_page:
_empty_zero_page:

times (0x6000 - ($ - $$)) db 0
/*
 * tmp_floppy_area is used by the floppy-driver when DMA cannot
 * reach to a buffer-block. It needs to be aligned, so that it isn't
 * on a 64kB border.
 */
tmp_floppy_area:
_tmp_floppy_area:
	times 1024 db 0

/*
 * floppy_track_buffer is used to buffer one track of floppy data: it
 * has to be separate from the tmp_floppy area, as otherwise a single-
 * sector read/write can mess it up. It can contain one full track of
 * data (18*2*512 bytes).
 */
floppy_track_buffer:
_floppy_track_buffer:
	times 512 * 2 * 18 db 0

/* This is the default interrupt "handler" :-) */
int_msg:
	db "Unknown interrupt", 10, 0

align 2
ignore_int:
	cld
	push eax
	push ecx
	push edx
	push ds
	push es
	push fs
	mov eax, KERNEL_DS
	mov ds, ax
	mov es, ax
	mov fs, ax
	push int_msg
	call _printk
	add esp, 4			; clean up parameter
	pop fs
	pop es
	pop ds
	pop edx
	pop ecx
	pop eax
	iret

/*
 * The interrupt descriptor table has room for 256 idt's
 */
align 4
dw 0
idt_descr:
	dw 256 * 8 - 1			; idt contains 256 entries
	dd 0xC0000000 + _idt

align 4
idt:
_idt:
	times 256 * 8 db 0		; idt is uninitialized

align 4
dw 0
gdt_descr:
	dw (8 + 2 * NR_TASKS) * 8 - 1
	dd 0xC0000000 + _gdt

/*
 * This gdt setup gives the kernel a 1GB address space at virtual
 * address 0xC0000000 - space enough for expansion, I hope.
 */
align 4
gdt:
_gdt:
	dq 0x0000000000000000		; NULL descriptor
	dq 0x0000000000000000		; not used
	dq 0xC0C39A000000FFFF		; 0x10 kernel 1GB code at 0xC0000000
	dq 0xC0C392000000FFFF		; 0x18 kernel 1GB data at 0xC0000000
	dq 0x00CBFA000000FFFF		; 0x23 user   3GB code at 0x00000000
	dq 0x00CBF2000000FFFF		; 0x2b user   3GB data at 0x00000000
	dq 0x0000000000000000		; not used
	dq 0x0000000000000000		; not used
	times (2 * NR_TASKS * 8) db 0	; space for LDT's and TSS's etc
