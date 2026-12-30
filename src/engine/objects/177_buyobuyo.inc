; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 177
; NAME buyobuyo
; BANK 3
; BETWEEN x=buyo_rest_x y=buyo_rest_y
; Buyobuyo (type 177), the jelly that its base (176) spits: it flies up, or down from the ceiling, to Quote's height, then swings around a place
; that moves past him, for 300 steps or until it touches anything. The original's 0x44ABB0.
; States: 0 new, 1 flies to his height, 10 swings. e_timer = steps that it has swung, e_xmark, e_ymark = that place.
; Its speeds are the original's own, and it is shown between two of its steps (shared_between.inc).
.include "shared_swing.inc"
.include "shared_between.inc"
OWN_FIELDS
OWN "buyo_rest_x", 2
OWN "buyo_rest_y", 2
BUYO_PULL	= POS($20)	; up and down it is a swing around a fixed place: pull and start belong together
BUYO_STARTS	= POS($200)
BUYO_PASSES	= POS($200)		; the place moves so fast
BUYO_FASTEST	= POS($400)
BUYO_SEES	= POS($2000)
BUYO_ENDS	= TIME(300)
BUYO_PICTURE	= TIME(7)
BUYO_WALLS	= TOUCH_FLOOR | TOUCH_LEFT | TOUCH_RIGHT | TOUCH_UP | TOUCH_SLOPE_L | TOUCH_SLOPE_R

; The rare ways stand before the entry, near enough for a branch
buyo_bursts:
	NEW_HERE
	EFFECT EFFECT_END
	OBJECT_ENDS
buyo_picture:
	stz e_animtimer
	lda e_frame
	eor #1
	sta e_frame
	PICTURE_CHANGED			; it has two, the same to both sides
	jmp buyo_swings

	ROUTINE buyobuyo
	FLIES_BEGINS e_buyo_rest_x, e_buyo_rest_y
	lda e_touch
	and #BUYO_WALLS
	beq :+
	jmp buyo_bursts
:	lda e_state
	cmp #10
	beq :+
	jmp buyo_rises
:	lda e_timer
	inc a
	cmp #BUYO_ENDS + 1
	bcc :+
	jmp buyo_bursts
:	sta e_timer
	lda e_animtimer
	inc a
	cmp #BUYO_PICTURE
	bcc :+
	jmp buyo_picture
:	sta e_animtimer
buyo_swings:
	SWING e_x, e_xspeed, e_xmark, BUYO_PULL, BUYO_FASTEST
	SWING e_y, e_yspeed, e_ymark, BUYO_PULL
	lda e_dir
	beq @passes_right
	lda e_xmark
	sec
	sbc #BUYO_PASSES
	sta e_xmark
	bcs @end
	dec e_xmark + 2
@end:	jmp buyo_finish
@passes_right:
	lda e_xmark
	clc
	adc #BUYO_PASSES
	sta e_xmark
	bcc @end
	inc e_xmark + 2
	jmp buyo_finish

; Here A = the state
buyo_rises:
	dec a
	beq @looks
	inc e_state			; its first step
	HOLD HOLD_DOWN
	ldx #.loword(-BUYO_FASTEST)
	lda e_dir
	cmp #DIR_LEFT
	beq :+
	ldx #BUYO_FASTEST
:	stx e_yspeed
@looks:	WITHIN e_y, p_y, BUYO_SEES, @flies
	lda #10				; at his height
	sta e_state
	lda e_x
	sta e_xmark
	lda e_x + 2
	sta e_xmark + 2
	lda e_y
	sta e_ymark
	lda e_y + 2
	sta e_ymark + 2
	FACE_PLAYER
	jsr buyo_starts
	sta e_xspeed
	jsr buyo_starts
	sta e_yspeed
	HOLD HOLD_ACROSS | HOLD_DOWN
@flies:	MOVE_X
	MOVE_Y
	lda e_animtimer
	inc a
	cmp #BUYO_PICTURE
	bcc :+
	lda e_frame
	eor #1
	sta e_frame
	PICTURE_CHANGED
	lda #0
:	sta e_animtimer
@done:	jmp buyo_finish
; buyo_starts: A = one of its two speeds, by chance
; Changes: A, X, Y, t_1, t_3.
buyo_starts:
	lda #2
	jsr random_below
	lsr a
	lda #BUYO_STARTS
	bcs :+
	lda #.loword(-BUYO_STARTS)
:	rts
buyo_finish:	FLIES_ENDS e_buyo_rest_x, e_buyo_rest_y, FREE
