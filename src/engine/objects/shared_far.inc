; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; Branches that reach any place of the file, for the ways that are seldom gone. Two sorts, both are used:
; jeq, jne, jcc, jcs, jmi, jpl (the assembler's own package): short where the place is known and near, else the other way round over a jmp.
; Longbranch is taken only once: other shared files bring it, too.
.if .not .definedmacro(jeq)
.macpack longbranch
.endif
; FAR_BNE and the others: branches to a label that is more than 127 bytes away. The branch that is not taken costs 3 cycles, not 2: the usual way
; goes straight on. They change nothing.
.if .not .definedmacro(FAR_BNE)
.macro FAR_BNE where
	.local @on
	beq @on
	jmp where
@on:
.endmacro
.macro FAR_BEQ where
	.local @on
	bne @on
	jmp where
@on:
.endmacro
.macro FAR_BPL where
	.local @on
	bmi @on
	jmp where
@on:
.endmacro
.macro FAR_BMI where
	.local @on
	bpl @on
	jmp where
@on:
.endmacro
.macro FAR_BCS where
	.local @on
	bcc @on
	jmp where
@on:
.endmacro
.macro FAR_BCC where
	.local @on
	bcs @on
	jmp where
@on:
.endmacro
.endif
