; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 264
; NAME doctor_shot
; BANK 5
; One of a pair of shots of the Doctor (types 264 and 263). The two circle around one middle, which flies faster and faster to its side, and the circle
; grows to 16 pixels across and 64 down; a trail (265) in each step that counts. The second of the pair comes with $400 in its direction: half a turn. e_xmark,
; e_ymark = the middle, e_xspeed = its speed, e_timer = the size of the circle, at 60 steps with its fraction in the upper byte. The original's 0x459950.
; States: 0 its first step, 1 circles.
.include "shared_doctor_trail.inc"
OWN_FIELDS
OWN "shot_angle", 2			; where on the circle, of 256
SHOT_WIDEST	= 128
.if STEPS = 50
SHOT_TURNS	= 6
SHOT_PULL	= $15
.else
SHOT_TURNS	= 5			; in each frame
SHOT_GROWS	= 213			; 5/6 in a frame, in 1/256
SHOT_PULL	= 14			; and 1 more in 37 of 64 frames: 25/36 of $15 is 14.58
.endif

; own = mark + the sine of the place X / 2 * the size of the circle, / 4 when `narrow` is there. Rounded towards the middle, as in the original. In:
; o_1 = the size. Keeps X. Changes A, o_2
.macro SHOT_AT own, mark, narrow
	.local @below, @done
	lda f:sine,x
	bmi @below
	sta FACTOR_1
	lda o_1
	sta FACTOR_2
	nop
	nop
	lda PRODUCT + 1
	.ifnblank narrow
	lsr a
	lsr a
	.endif
	clc
	adc mark
	sta own
	lda mark + 2
	adc #0
	bra @done
@below:	eor #$FFFF
	inc a
	sta FACTOR_1
	lda o_1
	sta FACTOR_2
	nop
	nop
	lda PRODUCT + 1
	.ifnblank narrow
	lsr a
	lsr a
	.endif
	sta o_2
	lda mark
	sec
	sbc o_2
	sta own
	lda mark + 2
	sbc #0
@done:	sta own + 2
.endmacro

	ROUTINE doctor_shot
	lda map_right			; out of the room at a side: gone
	cmp e_x + 1
	beq @edge
	bcs @there
@out:	OBJECT_VANISHES
@edge:	lda e_x				; at the very edge it is still there
	and #$00FF
	bne @out
@there:	lda e_state
	cmp #1
	beq @circles
	bcc @first
	NEXT_OBJECT
@first:	inc e_state
	lda e_x
	sta e_xmark
	lda e_x + 2
	sta e_xmark + 2
	lda e_y
	sta e_ymark
	lda e_y + 2
	sta e_ymark + 2
	stz e_shot_angle
	lda e_dir
	cmp #$0400
	bcc @placed
	eor #$0402			; the original's 0 is left, 2 right
	lsr a
	sta e_dir
	lda #128
	sta e_shot_angle
@placed:
	HOLD HOLD_ACROSS | HOLD_DOWN
; The circle grows, its middle goes on, and the shot goes on around it
@circles:
	lda e_timer
	xba
	cmp #SHOT_WIDEST * 256
	bcs @size_known
	.if STEPS = 50
	adc #256
	.else
	adc #SHOT_GROWS
	.endif
	xba
	sta e_timer
	xba
@size_known:
	lsr a
	sta o_1
	lda e_dir
	dec a				; 1 is left, all else right
	bne @right
	.if STEPS = 50
	sec
	.else
	lda e_shot_angle
	and #63
	cmp #37				; clear in 37 of 64 frames
	.endif
	lda e_xspeed
	sbc #SHOT_PULL
	bra @moves
@right:	.if STEPS = 50
	clc
	.else
	lda e_shot_angle
	and #63
	cmp #64 - 37			; set in 37 of 64 frames
	.endif
	lda e_xspeed
	adc #SHOT_PULL
@moves:	sta e_xspeed
	MOVE_BY_A e_xmark
	lda e_shot_angle
	clc
	adc #SHOT_TURNS
	and #$00FF
	sta e_shot_angle
	asl a
	pha
	adc #128			; the carry is clear
	and #$01FE
	tax
	SHOT_AT e_x, e_xmark, NARROW
	plx
	SHOT_AT e_y, e_ymark
	unless_tick @end
	DOCTOR_TRAIL
@end:	NEXT_OBJECT
