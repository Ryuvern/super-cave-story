; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 150
; NAME quote_figure
; BANK 1
; SPRITES 3 4
; Quote as a figure in scenes (type 150): he stands, walks, lies flat, falls or vanishes as the script says. The original's 0x445660. Where:
; Labyrinth I, the Fall, the Seal Chamber, and wherever a script makes him.
; States: 0 new, 1 stands, 2 looks up, 11 lies, 21 vanishes, 51 walks, 61 falls head first, 71 walks backwards, 80 turns his back, 101 drops into
; the credits, 102 walks on the spot; 10, 20, 50, 60, 70 and 100 begin the one behind them, 99 begins 101. A state without a line here (1 for one)
; only waits.
; e_quote_frame = the original's number of his picture: two of the walk are the same one here. Sounds: 71 he falls flat, 29 he vanishes.
.include "shared_far.inc"
.include "shared_teleport.inc"
.include "shared_people.inc"
OWN_FIELDS
OWN "quote_frame", 2
OWN "quote_mask", 2			; the Mimiga Mask, as he is shown
QUOTE_WALK	= SPEED($200)
QUOTE_BACK	= SPEED($100)
QUOTE_SINKS	= SPEED($100)		; head first
QUOTE_FALL	= ACCEL($40)
QUOTE_FASTEST	= SPEED($5FF)
QUOTE_VANISHES	= TIME(64)
QUOTE_STEP	= TIME(4)		; a picture of his walk
QUOTE_SLOW	= TIME(8)

; QUOTE_SHOWS: the original's picture `number`, which is `picture` here; most of the time it is that already
; Changes: A, X.
.macro QUOTE_SHOWS number, picture
	.local @same
	lda e_quote_frame
	cmp #number
	beq @same
	lda #number
	sta e_quote_frame
	lda #picture
	sta e_frame
	PICTURE_CHANGED
	HOLD 0				; he stands from now on
@same:
.endmacro
; QUOTE_WALKS: its walk: another picture every `time` + 1 steps. Changes A, X
.macro QUOTE_WALKS time
	.local @same, @range, @known
	unless_tick @known
	lda e_animtimer
	inc a
	cmp #(time) + 1
	bcc @same
	ldx e_quote_frame
	inx
	cpx #6 + 1
	bcc @range
	ldx #3
@range:	stx e_quote_frame
	lda f:@walk,x
	and #$FF
	sta e_frame
	PICTURE_CHANGED
	lda #0
@same:	sta e_animtimer
@known:
.endmacro
; QUOTE_SHAKES: A = none, or one pixel to one side or the other
; Changes: A, X, Y, t_1, t_3.
.macro QUOTE_SHAKES
	lda #3
	jsr random_below
	dec a
	xba
	and #$FF00
	asl a
	.if UNIT = 1024
	asl a
	.endif
.endmacro

	ROUTINE quote_figure
	QUOTE_WEARS e_quote_mask
	lda e_state
	cmp #11
	beq @lies
	bcs @above_11
	cmp #2
	beq @looks_up
	bcs @below_11
	dec a
	beq @end			; 1: he stands
	jmp @first
@looks_up:
	QUOTE_SHOWS 1, 3
@end:	NEXT_OBJECT
@below_11:
	cmp #10
	jeq @falls_flat
	NEXT_OBJECT
@lies:	QUOTE_SHOWS 2, 9
	NEXT_OBJECT

@above_11:
	cmp #51
	jeq @walks
	cmp #102
	jeq @on_the_spot
	cmp #71
	jeq @backwards
	cmp #101
	jeq @drops
	cmp #61
	jeq @head_first
	cmp #21
	jeq @vanishes
	cmp #20
	jeq @will_vanish
	cmp #50
	beq @will_walk
	cmp #60
	jeq @head_down
	cmp #70
	jeq @will_back
	cmp #99
	jeq @will_drop
	cmp #100
	jeq @will_drop
	cmp #80
	jne @end
	QUOTE_SHOWS 8, 11
	NEXT_OBJECT

@will_walk:
	HOLD HOLD_ACROSS
	lda #51
	jsr @walk_begins
@walks:	QUOTE_WALKS QUOTE_STEP
	WALKS_AHEAD QUOTE_WALK
	NEXT_OBJECT
@will_back:
	stz e_timer
	HOLD HOLD_ACROSS
	lda #71
	jsr @walk_begins
@backwards:
	QUOTE_WALKS QUOTE_SLOW
	lda e_dir
	cmp #DIR_LEFT
	beq :+
	lda #.loword(-QUOTE_BACK)
	bra @goes_back
:	lda #QUOTE_BACK
@goes_back:
	MOVE_BY_A e_x
	NEXT_OBJECT
@on_the_spot:
	QUOTE_WALKS QUOTE_SLOW
	NEXT_OBJECT
; @walk_begins: A = the state from now on; the first picture of his walk. Changes A
@walk_begins:
	sta e_state
	stz e_animtimer
	lda #3
	sta e_quote_frame
	lda #1
	sta e_frame
	PICTURE_CHANGED
	rts
@walk:	.byte 0, 3, 9, 1, 0, 2, 0	; the original's pictures 0 to 6: it walks through 3 to 6

@will_drop:
	HOLD HOLD_DOWN
	lda #101
	jsr @walk_begins
@drops:	bit e_touch
	bmi @landed
	lda e_yspeed
	clc
	adc #QUOTE_FALL
	cmp #QUOTE_FASTEST + 1
	bmi :+
	lda #QUOTE_FASTEST
:	sta e_yspeed
	MOVE_Y				; only here he moves by his speed
	NEXT_OBJECT
@landed:
	stz e_yspeed
	inc e_state
	HOLD 0
	NEXT_OBJECT

@head_down:
	inc e_state
	lda #7
	sta e_quote_frame
	lda #10
	sta e_frame
	PICTURE_CHANGED
	HOLD HOLD_DOWN
	lda e_x
	sta e_xmark
	lda e_x + 2
	sta e_xmark + 2
	lda e_y
	sta e_ymark
	lda e_y + 2
	sta e_ymark + 2
; State 61: he sinks, and in each step he shakes around the place where he would be
@head_first:
	lda #QUOTE_SINKS
	MOVE_BY_A e_ymark
	.if STEPS <> 50
	lda step50
	bne @shakes
	lda #QUOTE_SINKS		; between two steps he sinks on with the last shake
	MOVE_BY_A e_y
	NEXT_OBJECT
@shakes:
	.endif
	QUOTE_SHAKES
	tay
	clc
	adc e_xmark
	sta e_x
	lda e_xmark + 2
	adc #0
	cpy #$8000
	bcc :+
	dec a
:	sta e_x + 2
	QUOTE_SHAKES
	tay
	clc
	adc e_ymark
	sta e_y
	lda e_ymark + 2
	adc #0
	cpy #$8000
	bcc :+
	dec a
:	sta e_y + 2
	NEXT_OBJECT

@will_vanish:
	inc e_state
	lda #QUOTE_VANISHES
	sta e_timer
	HOLD 0
	SOUND SOUND_TELEPORT
@vanishes:
	unless_tick @no_tick
	lda e_timer
	dec a
	beq @gone
	sta e_timer
	CUT_IS_A 2
@no_tick:
	NEXT_OBJECT
@gone:	OBJECT_ENDS

@falls_flat:
	inc e_state
	NEW_HERE
	NEW_PLAIN
	lda #4
@clouds:
	pha
	ldx #.loword(-$600)
	ldy #0
	jsr random_between
	sta new_yspeed
	ldx #.loword(-$155)
	ldy #$155
	jsr random_between
	sta new_xspeed
	MAKE TYPE_CLOUD
	pla
	dec a
	bne @clouds
	SOUND SOUND_CRASH
	jmp @lies

@first:	jpl @no_tick			; only state 0 comes here, with A below 0: this way is never taken
	inc e_state
	stz e_quote_frame
	stz e_frame
	HOLD 0
	lda e_dir
	sec
	sbc #10
	beq @on
	bmi @on				; the script wants him where Quote stands, and the direction is 10 too large
	cmp #3
	bcs :+				; 1 and 2 are the original's up and right
	eor #3
	and #2
:	sta e_dir
	lda p_x
	sta e_x
	lda p_x + 2
	sta e_x + 2
	lda p_y
	sta e_y
	lda p_y + 2
	sta e_y + 2
@on:	PICTURE_CHANGED
	NEXT_OBJECT
