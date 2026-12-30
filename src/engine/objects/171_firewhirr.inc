; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 171
; NAME firewhirr
; BANK 3
; BETWEEN x=whirr_rest_x y=whirr_rest_y
; Firewhirr (type 171): it swings up and down around its place, and spits a shot (172) when Quote has been near for 21 steps, not in a row. The
; original's 0x4498C0. Where: Labyrinth M.
; States: 0 new, 1 waits for up to 50 steps, 10 swings. e_ymark = its place, e_timer = steps left to wait, e_timer2 = steps in which he was near,
; below 0 after a shot.
; Curly at his side (180) turns to it when it shoots: curly_time, curly_x, curly_y.
; Its speed is the original's own, and it is shown between two of its steps (shared_between.inc); whirr_rest_x and whirr_rest_y are what is left of
; the last one.
.include "shared_swing.inc"
.include "shared_between.inc"
OWN_FIELDS
OWN "whirr_rest_x", 2
OWN "whirr_rest_y", 2
.include "shared_curly.inc"
WHIRR_PULL	= POS($10)
WHIRR_FASTEST	= POS($200)
WHIRR_WAITS	= TIME(50)
WHIRR_SEES_X	= POS($14000)
WHIRR_SEES_Y	= POS($A000)
WHIRR_AIMS	= TIME(20)
WHIRR_RESTS	= TIME(100)

	ROUTINE firewhirr
	FLIES_BEGINS e_whirr_rest_x, e_whirr_rest_y
	jmp whirr_steps

whirr_begins:				; state 0 and 1
	dec a
	beq @waits
	lda #1
	sta e_state
	lda #WHIRR_WAITS + 1
	jsr random_below
	sta e_timer
	lda e_y
	sta e_ymark
	lda e_y + 2
	sta e_ymark + 2
@waits:	HOLD HOLD_DOWN			; pulled up already: it trembles by a pixel at most
	lda e_timer
	beq :+
	dec e_timer
@on:	jmp whirr_swings
:	jmp whirr_flies
whirr_same_x:
	sep #$20
	.a8
	lda p_x
	cmp e_x
	rep #$20
	.a16
	bcc whirr_left
	bne whirr_right
	lda #$4000			; just at his x it does not count
	sta o_1
	bra whirr_right

whirr_steps:
	lda e_x + 1
	sec
	sbc p_x + 1
	sta o_1				; its way from him, for two questions
	beq whirr_same_x
	bmi whirr_right
whirr_left:
	lda e_dir
	cmp #DIR_LEFT
	beq whirr_looks
	lda #DIR_LEFT
	bra whirr_turns
whirr_right:
	lda e_dir
	beq whirr_looks
	lda #DIR_RIGHT
whirr_turns:	sta e_dir
	PICTURE_CHANGED
whirr_looks:	lda e_state
	cmp #10
	bne whirr_begins
whirr_swings:
	SWING e_y, e_yspeed, e_ymark, WHIRR_PULL, WHIRR_FASTEST
	lda e_frame			; the other picture in every step
	eor #1
	sta e_frame
	PICTURE_IS_A
	lda o_1
	WITHIN_2 e_x, p_x, WHIRR_SEES_X, WHIRR_SEES_X, @end
	WITHIN e_y, p_y, WHIRR_SEES_Y, @end
	lda e_timer2
	inc a
	sta e_timer2
	bmi @end
	cmp #WHIRR_AIMS + 1
	bcs @shoots
@end:	jmp whirr_ends
@shoots:
	NEW_HERE
	NEW_PLAIN
	lda e_dir
	sta new_dir
	MAKE TYPE_FIREWHIRR_SHOT
	lda #.loword(-WHIRR_RESTS)
	sta e_timer2
	CURLY_AIMS_HERE curly_time, curly_x, curly_y
	jmp @end
whirr_flies:
	lda #10
	sta e_state
	lda #WHIRR_FASTEST
	sta e_yspeed
	jmp whirr_swings
whirr_ends:
	FLIES_ENDS e_whirr_rest_x, e_whirr_rest_y, FREE
