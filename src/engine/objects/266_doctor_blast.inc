; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 266
; NAME doctor_blast
; BANK 5
; One of the 16 shots of the Doctor's burst (types 266 and 263): it bounces off everything, two pictures in turn, and leaves a trail (265) in every fourth
; step. Its 251st step is the last one. The original's 0x459C00.
; It has no states: e_timer = the steps that it has lived, 0 says that it is new.
.include "shared_doctor_trail.inc"
BLAST_BOUNCES	= SPEED($200)		; up or down
BLAST_LIFE	= TIME(250)
.assert (BLAST_LIFE & 3) = 2, error, "The end is asked for in the steps before a trail's"

	ROUTINE doctor_blast
	lda e_touch
	and #TOUCH_LEFT | TOUCH_RIGHT | TOUCH_UP | TOUCH_FLOOR
	beq @flies
	jmp @bounces
@flies:	MOVE_X
	MOVE_Y
	unless_tick @still
	lda e_frame
	eor #1
	sta e_frame
	PICTURE_IS_A
	lda e_timer
	inc a
	sta e_timer
	lsr a
	bcc @end			; every second step has nothing more to do
	lsr a
	bcc @trail
	cmp #(BLAST_LIFE + 1) / 4
	bcc @end
	OBJECT_VANISHES
@end:	NEXT_OBJECT
	.if STEPS <> 50
@still:	lda e_timer
	bne @end
	HOLD_BY_SPEED			; its first step, in a frame that does not count
	NEXT_OBJECT
	.endif
@trail:	bne :+
	HOLD_BY_SPEED			; its first step
:	DOCTOR_TRAIL
	NEXT_OBJECT

; It turns round on the side on which something touches it
@bounces:
	tay
	and #TOUCH_LEFT | TOUCH_RIGHT
	beq @down
	cmp #TOUCH_LEFT | TOUCH_RIGHT
	beq @down			; both: turned twice
	lda e_xspeed
	eor #$FFFF
	inc a
	sta e_xspeed
@down:	tya
	bmi @floor
	and #TOUCH_UP
	beq @fly
	lda #BLAST_BOUNCES
	bra @speed
@floor:	lda #.loword(-BLAST_BOUNCES)
@speed:	sta e_yspeed
	HOLD_BY_SPEED			; it may have gone straight across
@fly:	jmp @flies
