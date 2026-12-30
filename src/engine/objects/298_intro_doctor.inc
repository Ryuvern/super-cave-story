; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 298
; NAME intro_doctor
; BANK 3
; The Doctor in the opening (type 298, room 72): he stands (1), laughs (10, 11), walks to the crown (20, 21), turns his back (30) and laughs again (40, 41).
; The script sets the states. The original's 0x462050. Pictures: 0, 1 laughing, 2 to 5 walking, 6, 7 from behind. e_timer2 = how often he has laughed.
; e_animtimer = steps with this picture.
.include "shared_long.inc"
INTRO_DOCTOR_WALK	= SPEED($100)
INTRO_DOCTOR_LAUGH	= TIME(6)
INTRO_DOCTOR_LAUGHS	= 8
INTRO_DOCTOR_STEP	= TIME(10)

; `first` and the picture behind it take turns, eight times, then he stands: state `after`. Changes A, and ends the routine
.macro INTRO_DOCTOR_LAUGHING first, after
	.local @end
	unless_tick @end
	lda e_animtimer
	inc a
	sta e_animtimer
	cmp #INTRO_DOCTOR_LAUGH + 1
	bcc @end
	stz e_animtimer
	inc e_frame
	PICTURE_CHANGED
	lda e_frame
	cmp #first + 2
	bcc @end
	lda #first
	sta e_frame
	lda e_timer2
	inc a
	sta e_timer2
	cmp #INTRO_DOCTOR_LAUGHS
	bcc @end
	lda #after
	sta e_state
@end:	NEXT_OBJECT
.endmacro
; On to the next state, in which he laughs: its first picture, and all counts from 0. Changes A, X
.macro INTRO_DOCTOR_LAUGH_BEGINS first
	inc e_state
	.if first
	lda #first
	sta e_frame
	.else
	stz e_frame
	.endif
	PICTURE_CHANGED
	stz e_animtimer
	stz e_timer2
	HOLD 0
.endmacro

	ROUTINE intro_doctor
	lda e_state
	cmp #1
	bne @busy
@stands:
	lda e_frame
	bne @stands_now
	NEXT_OBJECT
@stands_now:
	stz e_frame
	bra @still
; State 30: he turns his back
@back:	lda e_frame
	cmp #6
	beq @end
	lda #6
	sta e_frame
@still:	PICTURE_CHANGED
	HOLD 0
@end:	NEXT_OBJECT

; A = e_state, any but 1. State 0 puts him 8 pixels higher
@busy:	cmp #21
	jeq @walks
	jcs @late
	cmp #11
	beq @laughs
	jcs @to_walk
	cmp #10
	beq @to_laugh
	tax
	bne @end
	inc e_state
	lda e_y
	sec
	sbc #POS($1000)
	sta e_y
	bcs @stands
	dec e_y + 2
	bra @stands
@to_laugh:
	INTRO_DOCTOR_LAUGH_BEGINS 0
@laughs:
	INTRO_DOCTOR_LAUGHING 0, 1

; State 20 and 21: he walks to the right until the script says something else
@to_walk:
	cmp #20
	bne @done
	inc e_state
	lda #2
	sta e_frame
	PICTURE_CHANGED
	stz e_animtimer
	HOLD HOLD_ACROSS
@walks:	lda e_x
	clc
	adc #INTRO_DOCTOR_WALK
	sta e_x
	bcc :+
	inc e_x + 2
:	unless_tick @walked
	lda e_animtimer
	inc a
	sta e_animtimer
	cmp #INTRO_DOCTOR_STEP + 1
	bcc @walked
	stz e_animtimer
	lda e_frame
	inc a
	cmp #6
	bcc :+
	lda #2
:	sta e_frame
	PICTURE_CHANGED
@walked:
@done:	NEXT_OBJECT

; States from 22 on
@late:	cmp #30
	jeq @back
	cmp #41
	beq @laughs_away
	cmp #40
	bne @walked
	INTRO_DOCTOR_LAUGH_BEGINS 6
@laughs_away:
	INTRO_DOCTOR_LAUGHING 6, 30
