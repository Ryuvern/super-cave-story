; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 45
; NAME polish_small
; BANK 2
; BETWEEN x=small_rest_x y=small_rest_y
; Small polish (type 45): ten of them fly out of a polish (44), straight on, and turn round at walls. The original's 0x42F060. States: 0 new, 2 flies.
; Its speeds are never 0 once it flies, and 0 when it is new.
; Its speeds are the original's own, and it is shown between two of its steps (shared_between.inc).
.include "shared_between.inc"
POLISH_SLOWEST	= POS($100)
POLISH_QUICKEST	= POS($200)

OWN_FIELDS
OWN "polish_down", 2			; up or down: the engine would end a speed in e_yspeed at floor and ceiling
OWN "small_rest_x", 2
OWN "small_rest_y", 2

; POLISH_TURNS: it turns round when it moves towards the wall that it touches. In: X = e_touch. Changes: A
.macro POLISH_TURNS speed, touch, towards
	.local @no
	txa
	and #touch
	beq @no
	lda speed
	.if towards > 0
	bmi @no
	.else
	bpl @no
	.endif
	eor #$FFFF
	inc a
	sta speed
@no:
.endmacro

	ROUTINE polish_small
	FLIES_BEGINS e_small_rest_x, e_small_rest_y
	lda e_touch
	ora e_shaking
	bne @special
@flies:	lda e_xspeed
	beq @new
	bmi @left
	clc
	adc e_x
	sta e_x
	bcc @down
	inc e_x + 2
	bra @down
@left:	clc
	adc e_x
	sta e_x
	bcs @down
	dec e_x + 2
@down:	MOVE e_y, e_polish_down
@shows:
	lda e_frame			; two pictures in turn
	eor #1
	sta e_frame
	lsr a				; e_pic goes on by itself, unless the drawing still has to work it out
	lda e_pic
	beq @end
	bcs @odd
	sbc #4 - 1
	sta e_pic
@end:	jmp @finish
@odd:	adc #4 - 1
	sta e_pic
	jmp @finish

@new:	jmp @first
@flying:
	jmp @flies
@special:
	lda e_xspeed
	beq @new
	ldx e_touch
	beq @halves
	POLISH_TURNS e_xspeed, TOUCH_LEFT, -1
	POLISH_TURNS e_xspeed, TOUCH_RIGHT, 1
	POLISH_TURNS e_polish_down, TOUCH_UP, -1
	POLISH_TURNS e_polish_down, TOUCH_FLOOR, 1
@halves:
	lda e_shaking
	beq @flying			; it was hit: half as fast
	lda e_xspeed
	bpl :+
	inc a
:	cmp #$8000
	ror a
	MOVE_BY_A e_x
	lda e_polish_down
	bpl :+
	inc a
:	cmp #$8000
	ror a
	MOVE_BY_A e_y
	jmp @shows

; Its first step: a speed by chance for each direction
@first:	lda #2
	sta e_state
	dec a
	sta e_frame
	PICTURE_CHANGED
	HOLD HOLD_ACROSS | HOLD_DOWN
	jsr @speed
	sta e_xspeed
	jsr @speed
	sta e_polish_down
	jmp @special
; @speed: a random speed of the original's, $100 to $200, to either side. Out: A. Changes: X, Y, t_1, t_3
@speed:
	jsr random_next			; random_below of 2
	and #1
	pha
	lda #POLISH_QUICKEST - POLISH_SLOWEST + 1
	jsr random_below
	plx
	beq :+
	clc
	adc #.loword(-POLISH_QUICKEST)
	rts
:	clc
	adc #POLISH_SLOWEST
	rts
@finish:	FLIES_ENDS e_small_rest_x, e_small_rest_y
