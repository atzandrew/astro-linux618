	.section .rodata
	.balign 8
	.global astro_sym_dtbo
	.global astro_sym_dtbo_end
astro_sym_dtbo:
	.incbin SYM_DTBO
astro_sym_dtbo_end:
	.balign 8
	.global astro_ovl_dtbo
	.global astro_ovl_dtbo_end
astro_ovl_dtbo:
	.incbin OVL_DTBO
astro_ovl_dtbo_end:
