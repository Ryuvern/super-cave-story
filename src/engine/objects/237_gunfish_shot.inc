; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 237
; NAME gunfish_shot
; BANK 4
; BETWEEN x=drop_rest_x y=drop_rest_y
; A drop that the gunfish (236) spits (type 237): it bursts on anything solid and when it falls back into the water. The original's 0x4548B0.
; e_timer = steps it has lived.
; Its speeds are the original's own, and it is shown between two of its steps (shared_between.inc).
.include "shared_between.inc"
OWN_FIELDS
OWN "drop_rest_x", 2
OWN "drop_rest_y", 2
DROP_FALLS	= POS($20)
DROP_FASTEST	= POS($5FF)
DROP_LEAVES	= TIME(10)		; so long it may be in the water that it comes from

	ROUTINE gunfish_shot
	FLIES_BEGINS e_drop_rest_x, e_drop_rest_y, SPEEDS
	lda e_touch
	bne @touches
@flies:
; It counts its steps, and is pulled down
	lda e_timer
	beq @first
	inc a
	sta e_timer
@moves:	lda e_yspeed
	clc
	adc #DROP_FALLS
	bmi @rises
	cmp #DROP_FASTEST + 1
	bcc :+
	lda #DROP_FASTEST
	clc
:	sta e_yspeed
	adc e_y
	sta e_y
	bcc @across
	inc e_y + 2
@across:
	MOVE_X
	jmp drop_finish
@rises:	sta e_yspeed
	clc
	adc e_y
	sta e_y
	bcs @across
	dec e_y + 2
	bra @across

@touches:
	bit #TOUCH_FLOOR | TOUCH_UP | TOUCH_LEFT | TOUCH_RIGHT | TOUCH_SLOPE_L | TOUCH_SLOPE_R
	bne @bursts
	bit #TOUCH_WATER
	beq @young
	lda e_timer
	cmp #DROP_LEAVES
	bcc @young
	bra @bursts
@young:	jmp @flies
@first:	inc e_timer
	lda e_xspeed			; it has its speed across for good, and falls from now on
	beq @down
	HOLD HOLD_ACROSS | HOLD_DOWN
	jmp @moves
@down:	HOLD HOLD_DOWN
	jmp @moves
@bursts:
	NEW_HERE
	.repeat 5
	EFFECT EFFECT_SPARK
	.endrepeat
	SOUND SOUND_BUBBLING
	OBJECT_ENDS
drop_finish:	FLIES_ENDS e_drop_rest_x, e_drop_rest_y, FREE, , SPEEDS
