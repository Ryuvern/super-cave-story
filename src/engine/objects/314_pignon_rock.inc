; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 314
; NAME pignon_rock
; BANK 2
; BETWEEN x=rock_rest_x y=rock_rest_y
; A rock that falls when Ma Pignon (313) has hit the wall (type 314): through the ceiling, once up from the floor, and out of the room. It never moves
; to the side. The original's 0x465CC0, and its states: 0 new, 100 (falling) and 110 (behind the floor). It hurts only a Quote who is below it.
; Its speeds are the original's own, and it is shown between two of its steps (shared_between.inc).
.include "shared_moves.inc"
.include "shared_between.inc"
OWN_FIELDS
OWN "rock_rest_x", 2
OWN "rock_rest_y", 2
OWN "rock_walls", 2			; not 0: walls count for it, as BIT_NO_WALLS says in the original

ROCK_FALL	= POS($40)
ROCK_FASTEST	= POS($700)
ROCK_BOUNCES	= POS($200)
ROCK_INSIDE	= POS($10000)		; from here on the walls count for it
ROCK_PICTURE	= TIME(6)
ROCK_CLOUDS	= POS($2000)

	ROUTINE pignon_rock
	FLIES_BEGINS e_rock_rest_x, e_rock_rest_y
	ldy #0				; Y = what it costs him to touch it
	lda e_y + 1
	cmp p_y + 1
	jeq @close
	bpl @above
@below:	ldy #10
@above:	sty e_damage
	lda e_state
	cmp #100
	jne @other
@falls:	lda e_yspeed
	jeq @begins
@pulls:	clc
	adc #ROCK_FALL
	cmp #ROCK_FASTEST + 1
	bmi :+
	lda #ROCK_FASTEST
:	sta e_yspeed
	.if STEPS = 50
	lda e_bits
	and #BIT_NO_WALLS
	jne @outside
	.else
	lda e_rock_walls
	jeq @outside
	.endif
@inside:
	bit e_touch
	jmi @lands
@moves:	lda e_yspeed
	MOVE_BY_N e_y
	lda e_animtimer
	inc a
	cmp #ROCK_PICTURE + 1
	bcc @same
	inc a				; a slip of the original: it does not begin again, so from here on each step has another picture
	sta e_animtimer
	lda e_frame
	inc a
	cmp #3
	bcc :+
	lda #0
:	sta e_frame
	PICTURE_IS_A
	jmp @finish
@same:	sta e_animtimer
@end:	jmp @finish

; Within half a pixel of his height: the lowest bytes decide
@close:	sep #$20
	.a8
	lda e_y
	cmp p_y
	rep #$20
	.a16
	jcc @below
	jmp @above
@begins:
	HOLD_ON HOLD_DOWN
	lda #0
	jmp @pulls
; It is not in the room yet, and no wall counts for it: is it far enough down now?
@outside:
	lda #ROCK_INSIDE / 256
	cmp e_y + 1
	beq @just_there
	jpl @inside
	bra @walls_count
@just_there:
	lda e_y - 1			; just so far: its lowest byte decides
	and #$FF00
	jeq @inside
@walls_count:
	BITS_OFF BIT_NO_WALLS
	inc e_rock_walls
	jmp @inside

; Not state 100. 110: it falls on, through the floor
@other:	cmp #0
	beq @first
	cmp #110
	jne @moves			; no state of its own
	lda e_yspeed
	clc
	adc #ROCK_FALL
	sta e_yspeed
	lda map_height			; two tiles below the room it is gone
	asl a
	asl a
	asl a
	asl a
	asl a
	adc #POS($4000) / 256
	cmp e_y + 1
	bmi :+
	jne @moves
	lda e_y - 1
	and #$FF00
	jeq @moves
:	OBJECT_ENDS
@first:	lda #100
	sta e_state
	BITS_ON BIT_STOPS_SHOTS
	lda #3
	jsr random_below
	sta e_frame
	PICTURE_CHANGED
	jmp @falls

; The floor: it bounces once, the room shakes, and two clouds are there
@lands:	lda #.loword(-ROCK_BOUNCES)
	sta e_yspeed
	lda #110
	sta e_state
	BITS_ON BIT_NO_WALLS
	stz e_rock_walls
	HOLD_ON HOLD_DOWN
	SOUND SOUND_BREAK
	QUAKE TIME(10)
	NEW_PLAIN
	lda e_y
	clc
	adc #ROCK_CLOUDS
	sta new_y
	lda e_y + 2
	adc #0
	sta new_y + 2
	jsr @cloud
	jsr @cloud
	jmp @moves
; @cloud: a cloud at new_y, up to 12 pixels to either side of the rock. Changes A, X, Y, t_*, new_x, new_xspeed, new_yspeed
@cloud:	lda #$601			; the original draws a speed for each, though a cloud draws its own
	jsr random_below
	sec
	sbc #$600
	SPEED_IS_A
	sta new_yspeed
	lda #2 * $155 + 1
	jsr random_below
	sec
	sbc #$155
	SPEED_IS_A
	sta new_xspeed
	lda #25
	jsr random_below
	ldx #0
	sec
	sbc #12
	bcs :+
	dex
:	xba
	and #$FF00
	asl a
	clc
	adc e_x
	sta new_x
	txa
	adc e_x + 2
	sta new_x + 2
	MAKE TYPE_CLOUD
	rts
@finish:
	.if STEPS <> 50
	lda e_rock_walls
	jeq @shown
	.endif
	FLIES_ENDS e_rock_rest_x, e_rock_rest_y, FREE, @shown
