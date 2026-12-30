; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The far entries of the engine's routines for the types that live in other banks of code (gates.inc).
.include "engine.inc"
.segment "ENGINE"
.macro GATE name
	.export .ident(.concat("far_", .string(name))) : far
.ident(.concat("far_", .string(name))):
	jsr name
	rtl
.endmacro
; Routines of other parts (weapons, player, scripts)
; They leave the window where they like (the weapons at their block), and the type's routine goes on in its record: window_back.
; own_name is the entry for a caller with a window of its own, which he sets himself: a boss, whose parts are not among the records
; (src/join/boss_bank.py). With far_name he would go on in the records behind the first smoke, and the fight would stand still
.macro GATE_PART name
	.import name
	.export .ident(.concat("far_", .string(name))) : far
.ident(.concat("far_", .string(name))):
	jsr name
	jsr window_back
	rtl
	.export .ident(.concat("own_", .string(name))) : far
.ident(.concat("own_", .string(name))):
	jsr name
	rtl
.endmacro
.macro GATE_WALK name
.endmacro
.include "gates.inc"

; window_back: the window shows the records of the walk's object again, after a routine of another part. All registers and flags stay.
.a16
.i16
window_back:				; as WINDOW_BACK of object.inc
	php
	pha
	lda window_base			; $0000, $2000, $4000 or $6000: the window's first handle
	xba
	lsr a
	lsr a
	lsr a
	lsr a
	lsr a				; carry is clear
	adc #RECORD_BLOCK
	sta BMAP			; its upper byte is a register that only the main CPU can write
	pla
	plp
	rts
