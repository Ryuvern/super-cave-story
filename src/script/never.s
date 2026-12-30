; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; Commands that no script of the game runs. They stop with a message, so that a changed script shows what it lacks.
.include "script.inc"
.export op_ach, op_ecj, op_inp, op_snp, op_unj

.segment "SCRIPT"
.a16
.i16

.macro NEVER label, number, name
	.local text
label:
	ldx #.loword(text)
	lda #number
	jml script_stop
text:	.byte name, " is not built: the game does not use it.", TEXT_END
.endmacro

	NEVER op_ach, OP_ACH, "ACH"
	NEVER op_ecj, OP_ECJ, "ECJ"
	NEVER op_inp, OP_INP, "INP"
	NEVER op_snp, OP_SNP, "SNP"
	NEVER op_unj, OP_UNJ, "UNJ"
