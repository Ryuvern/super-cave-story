; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The types of objects that have a routine: KIND_n is defined, KIND_n_0 and KIND_n_1 are its two copies, and KIND_n_BANK is the bank of code
; that holds them: 0, the engine's own, when nothing is said, or a bank of types (bank.s). The walks reach a routine in another bank
; through one jml more, 4 cycles; what such a routine calls in the engine goes through gates.inc. So the types that are met most belong
; into the engine's bank, as long as there is room.
; A file that only asks where a type lives (objects.s) sets KIND_BANKS_ONLY.
.macro KIND number, name, bank
	.ifblank bank
	.ident(.sprintf("KIND_%d_BANK", number)) = 0
	.else
	.ident(.sprintf("KIND_%d_BANK", number)) = bank
	.endif
	.ifndef KIND_BANKS_ONLY
	.ident(.sprintf("KIND_%d", number)) = 1
	.define KIND_NAME .string(name)
	.if .ident(.sprintf("KIND_%d_BANK", number)) = TYPE_BANK
	.global .ident(.concat(KIND_NAME, "_0")), .ident(.concat(KIND_NAME, "_1"))
	.ident(.sprintf("KIND_%d_0", number)) = .ident(.concat(KIND_NAME, "_0"))
	.ident(.sprintf("KIND_%d_1", number)) = .ident(.concat(KIND_NAME, "_1"))
	.else
	.import .ident(.concat("far_", KIND_NAME, "_0")) : far, .ident(.concat("far_", KIND_NAME, "_1")) : far
	.ident(.sprintf("KIND_%d_0", number)) = .ident(.concat("far_", KIND_NAME, "_0"))
	.ident(.sprintf("KIND_%d_1", number)) = .ident(.concat("far_", KIND_NAME, "_1"))
	.endif
	.undefine KIND_NAME
	.endif
.endmacro

; The list itself is made from the heads of the files in objects/ (make_objects.py, called by make_kinds.py in every build): nobody edits it.
.include "kinds_made.inc"
