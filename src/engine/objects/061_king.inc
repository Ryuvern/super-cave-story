; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 61
; NAME king
; BANK 1
; SPRITES 138 140
; King (type 61), in Mimiga Village and its Assembly Hall, in Arthur's House and in the Storehouse: he stands and blinks, walks and runs, draws his
; sword, charges, is knocked out, and becomes the Blade. The original's 0x432B50.
; States: 0 new, 1 standing, 2 eyes shut, 5 lies on the floor, 6 and 7 thrown through the air, 8 and 9 walks, 10 and 11 runs, 20 draws his sword (145),
; 30 and 31 flung to the wall on the left, 40 and 42 flickers, 50 the Blade lies there, 60 and 61 leaps at Balrog. e_timer = steps in this state;
; e_timer2 = 1 while he leaps: the sword asks for it. Sounds: 29 flickers, 71 crash. The scripts give him the state 7 too.
.include "shared_people.inc"
KING_FALL	= ACCEL($40)
KING_FALL_LEAP	= ACCEL($80)		; twice in this state
KING_FASTEST	= SPEED($5FF)
KING_LIMIT	= SPEED($400)
KING_SHUT	= TIME(8)
KING_WALKS	= SPEED($200)
KING_WALK_PACE	= TIME(4)
KING_RUNS	= SPEED($400)
KING_RUN_PACE	= TIME(2)
KING_THROWN_UP	= LAUNCH_400_40
KING_THROWN	= SPEED($200)
KING_FLUNG	= SPEED($600)
KING_FLICKERS	= TIME(100)
KING_LEAPS_UP	= LAUNCH_5FF_80
KING_LEAPS	= SPEED($400)
KING_BLADE	= 140			; a sprite
KING_TOP	= 12			; the states of the table

	ROUTINE king
	lda e_state
	dec a
	jne @other
@stands:
	unless_tick @rests
	CHANCE 120, 10, @shuts
@rests:	IF_RESTS @limits
	NEXT_OBJECT
@shuts:	EYES_SHUT 2
	bra @rests
@goes:	sta e_xspeed
	bra @falls
@limits:
	LIMIT e_xspeed, KING_LIMIT
@falls:	FALLS_ON KING_FALL, KING_FASTEST

; A = e_state - 1. The states up to 11 stand in a table, the others are asked for one by one
@other:	jmi @first
	cmp #KING_TOP - 1
	bcs @late
	asl a
	tax
	jmp (.loword(@states),x)
@late:	cmp #20 - 1
	jeq @draws
	cmp #30 - 1
	jeq @flung
	cmp #31 - 1
	jeq @flies
	cmp #40 - 1
	jeq @fades
	cmp #42 - 1
	jeq @flickers
	cmp #60 - 1
	jeq @leaps
	cmp #61 - 1
	jeq @leaping
	cmp #32 - 1
	jcc @limits
	cmp #40 - 1
	jcs @limits
	FALLS_NO_MORE			; 32 to 39: none of these exists
	jmp @straight_on
@walks:	unless_tick :+
	ANIMATE KING_WALK_PACE, 4, 7
:	AHEAD KING_WALKS
	jmp @goes
@runs:	unless_tick :+
	ANIMATE KING_RUN_PACE, 4, 7
:	AHEAD KING_RUNS
	jmp @goes

@first:	inc e_state
	stz e_frame
	stz e_animtimer
	PICTURE_CHANGED
	stz e_xspeed
	HOLD_FALLING
	jmp @stands
@shut:	EYES_OPEN 1, KING_SHUT, @still
@still:	jmp @rests
@lies:	SHOWS_PICTURE 3
	lda e_xspeed
	beq @still
	stz e_xspeed
	HOLD 0
	jmp @falls
; 20: he makes his sword, and stands again
@draws:	stz new_x			; it finds its place by itself
	stz new_x + 2
	stz new_y
	stz new_y + 2
	stz new_xspeed
	stz new_yspeed
	stz new_dir			; right
	THIS_HANDLE
	stx new_parent
	MAKE 145			; behind him in the list, as the original: it hangs on where he is now
	stz e_frame
	stz e_state
	PICTURE_CHANGED
	jmp @limits
@sets_out:
	jsr @run_begins
	jmp @walks
@runs_off:
	jsr @run_begins
	jmp @runs
; Walking or running begins: the next state, the first picture of it, and the drawing knows that he moves.
; Changes A, X, Y, e_state, e_frame, e_animtimer
@run_begins:
	inc e_state
	lda #4
	sta e_frame
	stz e_animtimer
	PICTURE_CHANGED
	HOLD_FALLING HOLD_ACROSS
	rts

; 6 and 7: up and to the side that he looks to, until he comes down
@thrown:
	inc e_state
	stz e_timer
	stz e_animtimer
	lda #.loword(-KING_THROWN_UP)
	sta e_yspeed
	HOLD HOLD_ACROSS | HOLD_DOWN
@tumbles:
	SHOWS_PICTURE 2
	AHEAD KING_THROWN
	sta e_xspeed
	CAME_DOWN @down
	jmp @falls
@down:	lda #5
	sta e_state
	jmp @falls

; 30 and 31: straight on until the wall at his left, with no pull down. There he bounces back to the right, in a cloud of smoke
@flung:	inc e_state
	stz e_timer
	stz e_animtimer
	stz e_yspeed
	FALLS_NO_MORE
	HOLD HOLD_ACROSS
@flies:	SHOWS_PICTURE 2
	AHEAD KING_FLUNG
	sta e_xspeed
	bit e_touch
	bvs @crashes			; TOUCH_LEFT
@straight_on:
	MOVE_X
	MOVE_Y
	NEXT_OBJECT
@crashes:
	stz e_dir			; right
	lda #7
	sta e_state
	stz e_timer
	stz e_animtimer
	PICTURE_CHANGED
	lda #.loword(-KING_THROWN_UP)
	sta e_yspeed
	lda #KING_THROWN
	sta e_xspeed
	HOLD HOLD_ACROSS | HOLD_DOWN
	SOUND SOUND_CRASH
	NEW_HERE
	lda #4
	ldx #4
	CALL_NEAR smoke_right
	jmp @falls

; 40 and 42: he is seen in every other step for 100 steps. Then the Blade lies in his place
@fades:	lda #42
	sta e_state
	stz e_timer
	SHOWS_PICTURE 3
	SHOW
	SOUND SOUND_TELEPORT
@flickers:
	unless_tick @flickering
	lda e_timer
	inc a
	sta e_timer
	cmp #KING_FLICKERS + 1
	bpl @blade
	lda e_behind
	cmp #NOT_DRAWN
	beq @seen
	HIDE
	bra @flickering
@seen:	SHOW
@flickering:
	jmp @limits
@blade:	lda #50
	sta e_state
	SPRITE KING_BLADE
	stz e_frame
	PICTURE_CHANGED
	SHOW
	NEW_HERE
	lda #12
	ldy #12
	ldx #4
	jsr smoke_thrown
	jmp @limits

; 60 and 61: a leap to the right; e_timer2 tells his sword of it
@leaps:	inc e_state
	lda #6
	sta e_frame
	PICTURE_CHANGED
	lda #.loword(-KING_LEAPS_UP)
	sta e_yspeed
	lda #KING_LEAPS
	sta e_xspeed
	lda #1
	sta e_timer2
	HOLD HOLD_ACROSS | HOLD_DOWN
	jmp @falls
@leaping:
	bit e_touch
	jmi @landed
	LIMIT e_xspeed, KING_LIMIT
	FALLS_ON KING_FALL_LEAP, KING_FASTEST
@landed:
	lda e_yspeed
	clc
	adc #KING_FALL
	sta e_yspeed
	stz e_state
	stz e_timer2
	stz e_xspeed
	HOLD 0
	jmp @falls

@states:	; from state 1 on
	.word .loword(@stands), .loword(@shut), .loword(@limits), .loword(@limits), .loword(@lies), .loword(@thrown)
	.word .loword(@tumbles), .loword(@sets_out), .loword(@walks), .loword(@runs_off), .loword(@runs)
