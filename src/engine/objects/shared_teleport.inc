; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; Words for those who come and go by teleporting: Balrog, Misery, Quote's figures, Booster, the Doctor, Toroko, Sue (12, 67, 111, 112, 113, 139,
; 144, 150, 280). The original cuts their picture row by row while it plays, and draws it one pixel further left in half of the steps. How much is
; seen stands in e_own_10 of all of them, for the drawing: 0 = the whole picture; else the lower byte = so many
; rows from the top, bit 8 = one pixel further left. With no row at all the object is hidden.
.if .not .definedmacro(CUT_IS_A)
CUT_LEFT	= $0100
; CUT_KNOWN: the drawing hears that e_own_10 counts for this object. Changes A, X.
.macro CUT_KNOWN
	THIS_HANDLE
	jsr object_cut
.endmacro
; CUT_WHOLE: the whole picture again. Changes nothing else.
.macro CUT_WHOLE
	stz e_own_10
	PICTURE_CHANGED
.endmacro
; CUT_IS_A: so much of the picture is seen in this step.
; In:      A = its counter: a row for each `1 << shift` steps, and the bit below that says "further left"; with `still` it never is.
; Changes: A, X, Y.
.macro CUT_IS_A shift, still
	.local @seen, @none, @done
	.repeat shift
	lsr a
	.endrepeat
	.ifblank still
	bcc :+
	ora #CUT_LEFT
:
	.endif
	sta e_own_10
	PICTURE_CHANGED
	and #$00FF
	beq @none
	lda e_behind
	cmp #NOT_DRAWN
	bne @seen
	SHOW
@seen:	CUT_KNOWN
	bra @done
@none:	lda e_behind
	cmp #NOT_DRAWN
	beq @done
	HIDE
@done:
.endmacro

; QUOTE_WEARS: who shows Quote wears the Mimiga Mask when he has it. seen: a field of its own, 0 at first, with the mask that it shows. 13 cycles
; Changes: A, X, Y, t_*.
EQUIP_MASK	= $0040
.macro QUOTE_WEARS seen
	.local @plain, @same
	lda p_equipment
	and #EQUIP_MASK
	cmp seen
	beq @same
	sta seen
	THIS_HANDLE
	lda seen
	beq @plain
	lda #4 - 3
@plain:	clc
	adc #3
	jsr object_sprite
@same:
.endmacro
.endif
