; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; An object that becomes another type within its step: a block, a bute, a mesa.
.if .not .definedmacro(TURNS_INTO)

; TURNS_INTO: it is of type `type` from now on: the engine calls that one's routine from its next step on, and finds it in that one's list. All its
; other fields stay. Changes A, X and Y
.macro TURNS_INTO type
	lda #type
	sta e_type
	lda #type * 2 + ACT_HALF * (HALF / RECORD_SIZE)
	sta e_act
	THIS_HANDLE
	jsr relink
.endmacro
.endif
