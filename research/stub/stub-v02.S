/*
 * Stub v02 payloads. Placed at Image offset 0x40, entered via `b 0x40` from code0.
 * Runs with MMU and D-cache off (arm64 boot protocol), so all accesses go straight
 * to the physical addresses below. Position independent: only PC-relative adr.
 *
 * Build one variant with -DVARIANT_A, _B, _C or _D.
 *   A: drop PS_HOLD.
 *   B: PSCI SYSTEM_RESET; if the SMC returns, drop PS_HOLD.
 *   C: IMEM restart_reason = 0x6f656d46 (loire "oemF" = recovery), then drop PS_HOLD.
 *   D: C + a legacy-readable ramoops console record at 0x57f80000 before the reset.
 *
 * Registers written (all verified, see README):
 *   PS_HOLD          0x004ab000  twrp-live.dts restart@4ab000, mainline msm8976.dtsi:732,
 *                                downstream deassert_ps_hold(): __raw_writel(0, msm_ps_hold)
 *   restart_reason   0x0860065c  twrp-live.dts restart_reason@65c, loire msm8956.dtsi:565,
 *                                mainline imem sram@8600000; magic per msm-poweroff S1BOOT
 *   ramoops console  0x57f80000  DDR, no-map reserved in legacy DT (console zone base)
 */
	.equ	PS_HOLD,	0x004ab000
	.equ	IMEM_RR,	0x0860065c
	.equ	RR_RECOVERY,	0x6f656d46	/* "oemF", TARGET_SOMC_S1BOOT recovery */
	.equ	PSCI_RESET,	0x84000009	/* PSCI 0.2+ SYSTEM_RESET (SMC32) */
	.equ	PRZ_CONSOLE,	0x57f80000
	.equ	PRZ_SIG,	0x43474244	/* "DBGC", PERSISTENT_RAM_SIG ^ 0 */

	.macro	mov32 reg, val
	movz	\reg, #((\val) & 0xffff)
	movk	\reg, #(((\val) >> 16) & 0xffff), lsl #16
	.endm

	.text
	.global	_start
_start:

#ifdef VARIANT_B
	mov32	w0, PSCI_RESET
	mov	x1, #0
	mov	x2, #0
	mov	x3, #0
	smc	#0
	/* SMC returned: fall through to PS_HOLD */
#endif

#ifdef VARIANT_D
	/* persistent_ram_buffer { u32 sig; u32 start; u32 size; u8 data[]; } */
	mov32	x4, PRZ_CONSOLE
	adr	x5, msg
	mov	x6, #(msg_end - msg)
	mov	x7, #0
1:	ldrb	w8, [x5, x7]
	add	x9, x4, #12
	strb	w8, [x9, x7]
	add	x7, x7, #1
	cmp	x7, x6
	b.lo	1b
	str	w6, [x4, #4]		/* start = len (next write position) */
	str	w6, [x4, #8]		/* size  = len */
	mov32	w8, PRZ_SIG
	str	w8, [x4]		/* signature last */
	dsb	sy
#endif

#if defined(VARIANT_C) || defined(VARIANT_D)
	mov32	x1, IMEM_RR
	mov32	w2, RR_RECOVERY
	str	w2, [x1]
	dsb	sy
#endif

	mov32	x1, PS_HOLD
	str	wzr, [x1]
	dsb	sy
2:	wfi
	b	2b

#ifdef VARIANT_D
msg:	.ascii	"\nXPERIA_STUB_V02D marker written by bare-metal stub before PS_HOLD reset\n"
msg_end:
#endif
	.balign	4
