; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 71
; NAME chinfish
; BANK 1
; BETWEEN y=own
; Chinfish (type 71), in the Reservoir: it swings up and down around the place where it began, and puffs itself up while it shakes from a hit.
; The original's 0x435BA0. States: 0 new, 1 swings.
; e_own = what is left of its last step (shared_between.inc): its speed is the original's own.
; e_ymark = that place. Pictures: 0 and 1 in turn, 2 puffed up.
.include "shared_people.inc"
.include "shared_between.inc"
CHINFISH_START	= POS($80)
CHINFISH_FASTEST = POS($100)
CHINFISH_PULL	= POS(8)
CHINFISH_PICTURE = TIME(4)

	ROUTINE chinfish
	BETWEEN_BEGINS , e_own
	lda e_state
	jeq @first
@swings:
	lda e_y + 1			; the second bytes decide, except within half a pixel
	cmp e_ymark + 1
	beq @near
	bmi @above
@below:	lda e_yspeed
	sec
	sbc #CHINFISH_PULL
	bpl @down
	cmp #.loword(-CHINFISH_FASTEST)
	bcs @up
	lda #.loword(-CHINFISH_FASTEST)
@up:	sta e_yspeed
	clc
	adc e_y
	sta e_y
	bcs @moved
	dec e_y + 2
	bra @moved
@near:	sep #$20
	.a8
	lda e_y
	cmp e_ymark
	rep #$20
	.a16
	jeq @there
	bcs @below
@above:	lda e_yspeed
	clc
	adc #CHINFISH_PULL
	bmi @up
	cmp #CHINFISH_FASTEST + 1
	bcc @down
	lda #CHINFISH_FASTEST
@down:	sta e_yspeed
	clc
	adc e_y
	sta e_y
	bcc @moved
	inc e_y + 2
@moved:
	lda e_shaking
	bne @hit
	lda e_animtimer
	inc a
	cmp #CHINFISH_PICTURE + 1
	bcs @next
	sta e_animtimer
	lda e_frame
	cmp #2
	beq @calm			; the shaking is over
	jmp @end
@next:	stz e_animtimer
	lda e_frame
	bne @calm
	inc a
	bra @shows
@calm:	lda #0
@shows:	sta e_frame
	PICTURE_CHANGED
	jmp @end
; It shakes: puffed up. e_animtimer counts on, as in the original
@hit:	lda #2
	cmp e_frame
	beq @puffed
	sta e_frame
	PICTURE_CHANGED
@puffed:
	lda e_animtimer
	inc a
	cmp #CHINFISH_PICTURE + 1
	bcc :+
	lda #0
:	sta e_animtimer
@end:	BETWEEN_ENDS , e_own
@there:	lda e_yspeed			; just at its place: no pull
	jmi @up
	jmp @down
@first:	inc e_state
	lda e_y
	sta e_ymark
	lda e_y + 2
	sta e_ymark + 2
	lda #CHINFISH_START
	sta e_yspeed
	HOLD HOLD_DOWN
	jmp @swings
