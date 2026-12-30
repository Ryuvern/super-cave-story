; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 213
; NAME night_spirit
; BANK 2
; BETWEEN x=spirit_rest_x y=spirit_rest_y
; Night spirit (type 213) of the Outer Wall (six in room 53): it waits unseen until Quote is at its height, comes from above or below (to the
; right), follows him up and down (state 10), glows (20) and fires (30). When he has gone too far it swings back to its place (40). The original's
; 0x450BF0. e_ymark = the height of its place; e_timer = steps in the states 10, 20 and 30.
; Pictures: 0 to 2 it follows, 3 to 5 it glows or is on its way home, 6 to 8 it fires.
; Its speeds are the original's own, and it is shown between two of its steps (shared_between.inc).
.include "shared_moves.inc"
.include "shared_between.inc"
OWN_FIELDS
OWN "spirit_rest_x", 2
OWN "spirit_rest_y", 2
.include "shared_draw.inc"
SPIRIT_WAKES	= POS(8 * PIXEL)
SPIRIT_COMES	= POS(240 * PIXEL)		; from so far, and so far from its place it follows him
SPIRIT_PICTURE	= TIME(2)
SPIRIT_FOLLOWS	= TIME(200)
SPIRIT_GLOWS	= TIME(50)
SPIRIT_FASTEST	= POS($400)
SPIRIT_BOUNCES	= POS($200)
SPIRIT_HOMEWARD	= POS($40)
SPIRIT_PULL	= POS($19)

; The next of three pictures in every third step. Changes A
.macro SPIRIT_ANIMATES first
	.local @same, @known
	lda e_animtimer
	inc a
	cmp #SPIRIT_PICTURE + 1
	bcc @same
	lda e_frame
	inc a
	cmp #first + 3
	bcc @known
	lda #first
@known:	sta e_frame
	PICTURE_CHANGED
	lda #0
@same:	sta e_animtimer
.endmacro

; It goes over to this state, with its first picture and a count from 0. Changes A
.macro SPIRIT_TURNS state, picture
	lda #state
	sta e_state
	stz e_timer
	lda #picture
	sta e_frame
	PICTURE_CHANGED
.endmacro

; It moves by its speed, by half of it while it shakes. Changes A
.macro SPIRIT_MOVES
	.local @moves
	lda e_shaking
	beq @moves
	lda e_yspeed
	bpl :+
	inc a				; rounded towards 0
:	cmp #$8000
	ror a
	bra :+
@moves:	lda e_yspeed
:	MOVE_BY_A e_y
.endmacro

	ROUTINE night_spirit
	FLIES_BEGINS e_spirit_rest_x, e_spirit_rest_y
	lda e_state
	cmp #10
	bcs @awake
	lda e_frame
	bpl @first
; State 0: it has no picture until he comes
@waits:	WITHIN e_y, p_y, SPIRIT_WAKES, @end
	jmp @comes
@end:	jmp spirit_finish
@first:	HIDE
	lda #$FFFF
	sta e_frame
	lda e_y
	sta e_ymark
	lda e_y + 2
	sta e_ymark + 2
	jmp @waits

@awake:	cmp #40
	bne :+
	jmp @goes_home
:	cmp #20
	beq @glows
	bcs @fires
	SPIRIT_ANIMATES 0
	lda e_timer
	inc a
	sta e_timer
	cmp #SPIRIT_FOLLOWS + 1
	bcc @on
	SPIRIT_TURNS 20, 3
@on:	jmp @counted
@glows:	SPIRIT_ANIMATES 3
	lda e_timer
	inc a
	sta e_timer
	cmp #SPIRIT_GLOWS + 1
	bcc @on
	SPIRIT_TURNS 30, 6
	jmp @counted
@fires:	SPIRIT_ANIMATES 6
	lda e_timer
	inc a
	sta e_timer
	clc				; a shot in the steps 1, 6, 11 ...
	adc #4
	IS_MULTIPLE 5, $CCCD, @fired
	NEW_HERE
	NEW_PLAIN
	ldx #.loword(-$200)
	ldy #$200
	jsr random_between
	SPEED_IS_A
	sta new_yspeed
	ldx #2
	ldy #12
	jsr random_between
	xba				; * $80
	lsr a
	SPEED_IS_A
	sta new_xspeed
	MAKE TYPE_SPIRIT_SHOT
	SOUND SOUND_BUBBLING
@fired:	lda e_timer
	cmp #SPIRIT_GLOWS + 1
	bcc @counted
	SPIRIT_TURNS 10, 0
; The end of the states 10, 20 and 30: it flies after him
@counted:
	ldy #SPIRIT_PULL
@follows:				; Y = the pull
	lda e_y + 1
	cmp p_y + 1
	beq @close
	bpl @up
@down:	tya
	clc
	adc e_yspeed
	cmp #SPIRIT_FASTEST + 1
	bmi @walls
	lda #SPIRIT_FASTEST
	bra @walls
@close:	sep #$20
	.a8
	lda e_y
	cmp p_y
	rep #$20
	.a16
	bcc @down
@up:	tya
	eor #$FFFF
	sec
	adc e_yspeed
	cmp #.loword(-SPIRIT_FASTEST)
	bpl @walls
	lda #.loword(-SPIRIT_FASTEST)
; It turns round at a floor or a ceiling
@walls:	sta e_yspeed
	lda #TOUCH_UP
	bit e_touch
	bmi @floor
	beq @moves
	lda #SPIRIT_BOUNCES
	bra :+
@floor:	lda #.loword(-SPIRIT_BOUNCES)
:	sta e_yspeed
@moves:	SPIRIT_MOVES
	WITHIN e_ymark, p_y, SPIRIT_COMES, @far
	jmp spirit_finish
@far:	WITHIN_ANY e_ymark, p_y, SPIRIT_COMES + 1, SPIRIT_COMES + 1, @too_far
	jmp spirit_finish
@too_far:
	lda #40
	sta e_state
	jmp spirit_finish

; He is at its height: it comes, from 240 pixels above or below
@comes:	lda e_dir
	dec a				; DIR_LEFT
	beq @above
	lda e_y
	clc
	adc #.loword(SPIRIT_COMES)
	sta e_y
	lda e_y + 2
	adc #.hiword(SPIRIT_COMES)
	bra @there
@above:	lda e_y
	sec
	sbc #.loword(SPIRIT_COMES)
	sta e_y
	lda e_y + 2
	sbc #.hiword(SPIRIT_COMES)
@there:	sta e_y + 2
	.if STEPS <> 50
	lda e_y
	PUT_Y				; it comes from there, that is no way
	.endif
	stz e_yspeed
	SPIRIT_TURNS 10, 0
	BITS_ON BIT_SHOOTABLE
	SHOW
	HOLD HOLD_DOWN
	jmp @counted

; State 40
@goes_home:
	lda e_y
	cmp e_ymark
	lda e_y + 2
	sbc e_ymark + 2
	bpl @too_low
	lda e_yspeed
	clc
	adc #SPIRIT_HOMEWARD
	cmp #SPIRIT_FASTEST + 1
	bmi @swings
	lda #SPIRIT_FASTEST
	bra @swings
@too_low:
	lda e_yspeed
	sec
	sbc #SPIRIT_HOMEWARD
	cmp #.loword(-SPIRIT_FASTEST)
	bpl @swings
	lda #.loword(-SPIRIT_FASTEST)
@swings:
	sta e_yspeed
	SPIRIT_MOVES
	SPIRIT_ANIMATES 3
	lda e_frame			; it was firing: from here on it only glows
	cmp #6
	bcc @asks
	lda #3
	sta e_frame
	PICTURE_CHANGED
@asks:	WITHIN e_ymark, p_y, SPIRIT_COMES, @end_2
	SPIRIT_TURNS 20, 3
	jmp @counted
@end_2:	jmp spirit_finish
spirit_finish:	FLIES_ENDS e_spirit_rest_x, e_spirit_rest_y, FREE
