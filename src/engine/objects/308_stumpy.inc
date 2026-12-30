; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 308
; NAME stumpy
; BANK 4
; BETWEEN x=stumpy_rest_x y=stumpy_rest_y
; Stumpy (type 308), a dragonfly of the Plantation (room 56): it hums on the spot for 51 steps, darts to where Quote is for 51 more and bounces off all that
; it meets. It sleeps until he is near. The original's 0x4632B0. States: 0 new, 1 sleeps, 10 and 11 hums, 20 and 21 darts. e_timer = steps in this state.
; It flies by speeds of its own (stumpy_xspeed, stumpy_yspeed), as in the original: the walls would end those of the engine.
; Its speeds are the original's own, and it is shown between two of its steps (shared_between.inc).
.include "shared_between.inc"
OWN_FIELDS
OWN "stumpy_rest_x", 2
OWN "stumpy_rest_y", 2
STUMPY_SPEED	= POS($400)
STUMPY_LEAVES	= POS($200)		; the water, upwards
STUMPY_WAKES_X	= POS($1E000)
STUMPY_WAKES_Y	= POS($18000)
STUMPY_LOSES_X	= POS($28000)		; farther than this, and it sleeps again
STUMPY_LOSES_Y	= POS($1E000)
STUMPY_HUMS	= TIME(50)
STUMPY_FLIES	= TIME(50)
stumpy_xspeed	= e_own_8
stumpy_yspeed	= e_own_6

; The other one of its two pictures. Changes A, X
.macro STUMPY_WINGS
	lda e_frame
	eor #1
	sta e_frame
	PICTURE_IS_A
.endmacro

; It flies and touches something, A = the bits of e_touch: it turns at each side that it flies against, twice between two walls. Before the routine, so
; that its short branches reach it
stumpy_touches:
	tay
	bit e_touch
	bvc @right			; no TOUCH_LEFT
	lda stumpy_xspeed
	bpl @right
	stz e_dir			; DIR_RIGHT
	eor #$FFFF
	inc a
	sta stumpy_xspeed
@right:	tya
	lsr a				; TOUCH_RIGHT
	bcc @up
	lda #0
	sec
	sbc stumpy_xspeed
	bpl @up
	sta stumpy_xspeed
	lda #DIR_LEFT
	sta e_dir
@up:	tya
	and #TOUCH_UP
	beq @floor
	lda stumpy_yspeed
	bpl @floor
	eor #$FFFF
	inc a
	sta stumpy_yspeed
@floor:	bit e_touch
	bpl @wet
	lda #0
	sec
	sbc stumpy_yspeed
	bpl @wet
	sta stumpy_yspeed
@wet:	tya
	and #TOUCH_WATER
	beq @picture
	lda #.loword(-STUMPY_LEAVES)
	sta stumpy_yspeed
	HOLD HOLD_ACROSS | HOLD_DOWN
@picture:
	PICTURE_CHANGED
	jmp stumpy_free

	ROUTINE stumpy
	FLIES_BEGINS e_stumpy_rest_x, e_stumpy_rest_y
	lda e_state
	cmp #21
	beq stumpy_flies
	jmp stumpy_other
; State 21, and the first step of it: it flies on by its own speeds
stumpy_flies:
	lda e_touch
	and #TOUCH_LEFT | TOUCH_RIGHT | TOUCH_UP | TOUCH_FLOOR | TOUCH_WATER
	beq stumpy_free
	jmp stumpy_touches
stumpy_free:
	STUMPY_WINGS
	lda e_timer
	inc a
	sta e_timer
	cmp #STUMPY_FLIES + 1
	bcs @hums_again
@moves:	MOVE e_x, stumpy_xspeed
	MOVE e_y, stumpy_yspeed
	jmp stumpy_finish
@hums_again:
	lda #10
	sta e_state
	bra @moves

; A = e_state, any but 21
stumpy_other:
	cmp #11
	beq @to_hum
	dec a
	bne @others
@sleeps:
	WITHIN e_x, p_x, STUMPY_WAKES_X, @asleep
	WITHIN e_y, p_y, STUMPY_WAKES_Y, @asleep
	lda #10
	sta e_state
@asleep:
	jmp stumpy_finish
@to_hum:
	jmp @hums
@others:
	inc a
	bne @begins
	inc e_state			; its first step
	bra @sleeps
@to_throw:
	jmp @throws

; State 10: it stands still in the air and looks at him
@begins:
	cmp #20
	beq @to_throw
	cmp #10
	bne @asleep
	inc a
	sta e_state
	stz e_timer
	stz stumpy_xspeed
	stz stumpy_yspeed
	HOLD 0
	FACE_PLAYER
; State 11. When it has hummed long enough 20 follows; when he is too far away it sleeps again, from state 0 on
@hums:
	lda e_timer
	inc a
	sta e_timer
	cmp #STUMPY_HUMS + 1
	bcc :+
	ldx #20
	stx e_state
:	lsr a
	beq @near
	STUMPY_WINGS
@near:	WITHIN e_x, p_x, STUMPY_LOSES_X, @far
	WITHIN e_y, p_y, STUMPY_LOSES_Y, @far
	jmp stumpy_finish
@far:	WITHIN_ANY e_x, p_x, STUMPY_LOSES_X + 1, STUMPY_LOSES_X + 1, @gone
	WITHIN_ANY e_y, p_y, STUMPY_LOSES_Y + 1, STUMPY_LOSES_Y + 1, @gone
	jmp stumpy_finish
@gone:	stz e_state
	jmp stumpy_finish

; State 20: off to where he is now
@throws:
	inc a
	sta e_state
	stz e_timer
	NEW_HERE
	jsr angle_to_player
	pha
	lda #7				; up to three of 256 beside him
	jsr random_below
	clc
	adc 1,s
	sec
	sbc #3
	and #$00FF
	sta 1,s
	ldx #STUMPY_SPEED
	stx w_1
	jsr cosine_times
	sta stumpy_xspeed
	pla
	jsr sine_times
	sta stumpy_yspeed
	ldy #DIR_RIGHT
	lda stumpy_xspeed
	bpl :+
	ldy #DIR_LEFT
:	sty e_dir
	PICTURE_CHANGED
	ldx e_behind			; HOLD, by its own speeds
	lda f:RECORDS + r_draw,x
	and #CHAIN_HANDLE
	ldy stumpy_xspeed
	beq :+
	ora #CHAIN_CLOSER | HOLD_ACROSS
:	ldy stumpy_yspeed
	beq :+
	ora #CHAIN_CLOSER | HOLD_DOWN
:	sta f:RECORDS + r_draw,x
	jmp stumpy_flies
stumpy_finish:	FLIES_ENDS e_stumpy_rest_x, e_stumpy_rest_y
