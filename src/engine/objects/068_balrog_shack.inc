; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 68
; NAME balrog_shack
; BANK 1
; BETWEEN x=shack_rest_x y=shack_rest_y
; Balrog's fight in the Shack (type 68): he runs at Quote, jumps in every third run, catches him and throws him away. The original's 0x434D10.
; States: 0 new, 1 waits, 2 sets out, 3 runs, 4 is in the air, 9 slides to a stop, 10 the same with Quote in his arms, 11 shakes him, 20 throws him,
; 21 stands with his arms up. e_timer = steps of the state (counted down in 1), e_timer2 = his runs.
; The script ends him: weapons' object_dies stops him.
; Sounds: 23 his steps, 26 he lands, 25 he throws. His pictures are the original's 1 to 4 = 9 to 12, 5 and 6 = 15 and 16, 7 = 3, 8 = 2.
; Its speeds are the original's own, and it is shown between two of its steps (shared_between.inc).
.include "shared_far.inc"
.include "shared_between.inc"
.include "shared_people.inc"
.include "shared_moves.inc"
RUNS_FALL	= POS($20)
RUNS_FASTEST	= POS($5FF)
RUNS_PULL	= POS($10)
RUNS_LIMIT	= POS($400)
RUNS_JUMP	= POS($400)
RUNS_WAITS	= TIME(30)
RUNS_STEP	= TIME(3)
RUNS_BLIND	= TIME(8)		; so long he runs before he can catch
RUNS_LEAPS	= TIME(25)
RUNS_ENDS	= TIME(75)
RUNS_QUAKE	= TIME(30)
RUNS_SHAKE	= TIME(2)
RUNS_SHAKES	= TIME(100)
RUNS_CHEERS	= TIME(50)
RUNS_NEAR	= POS($1800)
RUNS_NEAR_UP	= POS($1000)
RUNS_THROW	= SPEED($5FF)		; Quote's
RUNS_THROW_UP	= SPEED($200)
QUOTE_HIDDEN	= $0002
OWN_FIELDS
OWN "shack_rest_x", 2
OWN "shack_rest_y", 2

; Has he got Quote? Not in the first steps of a run. Goes to `yes` then. Changes A
.macro RUNS_CATCH yes
	.local @no
	lda e_timer
	cmp #RUNS_BLIND
	bcc @no
	WITHIN e_x, p_x, RUNS_NEAR, @no
	lda e_y + 1
	sec
	sbc p_y + 1
	WITHIN_2 e_y, p_y, RUNS_NEAR_UP, RUNS_NEAR, @no
	jmp yes
@no:
.endmacro
; Quote is where he is. Changes A
.macro RUNS_HOLD
	lda e_x
	sta p_x
	lda e_x + 2
	sta p_x + 2
	lda e_y
	sta p_y
	lda e_y + 2
	sta p_y + 2
.endmacro
; His speed falls to 4/5 of it, cut towards 0 as the original's division does. Goes to `ends` when he stands. Changes A, Y
.macro RUNS_SLIDES ends
	.local @back, @known_now
	lda e_xspeed
	jeq ends
	tay
	bmi @back
	dec a
	sta FACTOR_1
	lda #13108
	sta FACTOR_2
	tya
	clc
	sbc PRODUCT + 2
	bra @known_now
@back:	eor #$FFFF
	sta FACTOR_1
	lda #13108
	sta FACTOR_2
	tya
	sec
	adc PRODUCT + 2
@known_now:
	sta e_xspeed
	jeq ends
.endmacro

	ROUTINE balrog_shack
	.if STEPS <> 50
	lda e_state			; whom he has in his arms goes where he is, in each frame
	cmp #10
	bcc @new_step
	cmp #11 + 1
	bcs @new_step
	lda step50
	bne @new_step
	LAST_PART e_x, e_shack_rest_x
	LAST_PART e_y, e_shack_rest_y
	RUNS_HOLD
	NEXT_OBJECT
@new_step:
	.endif
	FLIES_BEGINS e_shack_rest_x, e_shack_rest_y
	lda e_state
	cmp #3
	jne @other
@runs:
	lda e_animtimer
	inc a
	cmp #RUNS_STEP + 1
	bcc @same
	stz e_animtimer
	PICTURE_CHANGED
	lda e_frame
	inc a
	cmp #13
	bcc :+
	lda #9
:	sta e_frame
	lsr a				; 10 and 12: a foot comes down
	bcs @pulls
	SOUND SOUND_LANDS
	bra @pulls
@same:	sta e_animtimer
@pulls:	lda e_dir
	cmp #DIR_LEFT
	bne @right
	PUSH e_xspeed, -RUNS_PULL, RUNS_LIMIT
	bra @catches
@right:	PUSH e_xspeed, RUNS_PULL, RUNS_LIMIT
@catches:
	RUNS_CATCH @caught
	lda e_timer
	inc a
	sta e_timer
	cmp #RUNS_ENDS + 1
	jcs @stops
	tax
	lda e_touch
	and #TOUCH_LEFT | TOUCH_RIGHT
	jne @stops
	cpx #RUNS_LEAPS + 1
	bcc @falls
	lda e_timer2			; every third run: is it a multiple of 3?
	sta FACTOR_1
	lda #43691			; 1/3 modulo 65536
	sta FACTOR_2
	nop
	lda #32767 / 3
	cmp PRODUCT
	jcs @jumps
@falls:	FALL_HOLDS RUNS_FALL, RUNS_FASTEST
	MOVE_X
	jmp @finish
@stops:	lda #9
	sta e_state
	stz e_frame
	PICTURE_CHANGED
	jmp @falls
@jumps:	inc e_state
	lda #3
	sta e_frame
	PICTURE_CHANGED
	lda #.loword(-RUNS_JUMP)
	sta e_yspeed
	HOLD HOLD_ACROSS | HOLD_DOWN
	jmp @falls

; He has caught him: Quote is no longer seen, and loses 2 life
@caught:
	lda #10
	sta e_state
	lda #15
	sta e_frame
	PICTURE_CHANGED
	lda #QUOTE_HIDDEN		; first: when Quote dies of it, all his flags are 0
	tsb p_flags
	lda #2
	jsr player_hurt
	CALL_NEAR death_early
	jmp @falls

@other:	cmp #21 + 1
	bcs @no_state
	asl a
	tax
	jmp (.loword(@states),x)
@no_state:
	jmp @falls

@first:	inc e_state
	stz e_frame
	lda #RUNS_WAITS
	sta e_timer
	stz e_dir
	PICTURE_CHANGED
	lda p_x
	cmp e_x
	lda p_x + 2
	sbc e_x + 2
	bpl @waits
	lda #DIR_LEFT
	sta e_dir
@waits:
	dec e_timer
	bne @falls_too
	inc e_state
	inc e_timer2
@falls_too:
	jmp @falls

@sets_out:
	inc e_state
	stz e_timer
	stz e_animtimer
	lda #9
	sta e_frame
	PICTURE_CHANGED
	HOLD_FALLING HOLD_ACROSS
	jmp @runs

@flies:	bit e_touch
	bpl @still_flies
	lda #9
	sta e_state
	lda #2
	sta e_frame
	PICTURE_CHANGED			; FALL_HOLDS ends HOLD_DOWN
	QUAKE RUNS_QUAKE
	SOUND SOUND_QUAKE
@still_flies:
	RUNS_CATCH @caught
	jmp @falls

@slides:
	RUNS_SLIDES @stands
	jmp @against
@stands:
	stz e_state
	HOLD 0
	jmp @falls
@slides_with_him:
	RUNS_HOLD
	RUNS_SLIDES @has_him
@against:				; a wall stops him, but not his speed
	lda e_touch
	and #TOUCH_LEFT | TOUCH_RIGHT
	beq :+
	HOLD_FALLING
:	jmp @falls
@has_him:
	inc e_state
	stz e_timer
	stz e_animtimer
	lda #15
	sta e_frame
	PICTURE_CHANGED
	HOLD_FALLING			; he may have caught him in the air
	jmp @falls
@shakes:
	RUNS_HOLD
	ANIMATE RUNS_SHAKE, 15, 16
	lda e_timer
	inc a
	sta e_timer
	cmp #RUNS_SHAKES + 1
	bcc @falls_3
	lda #20
	sta e_state
@falls_3:
	jmp @falls

@throws:				; behind himself
	SOUND SOUND_POP
	lda #QUOTE_HIDDEN
	trb p_flags
	lda e_dir
	cmp #DIR_LEFT
	bne @throws_left
	stz e_dir
	stz p_dir
	lda #RUNS_THROW
	sta p_xspeed
	lda #4 * PIXEL
	bra @thrown
@throws_left:
	lda #DIR_LEFT
	sta e_dir
	sta p_dir
	lda #.loword(-RUNS_THROW)
	sta p_xspeed
	lda #.loword(-4 * PIXEL)
@thrown:
	MOVE_BY_A p_x
	lda #.loword(-8 * PIXEL)
	MOVE_BY_A p_y
	lda #.loword(-RUNS_THROW_UP)
	sta p_yspeed
	inc e_state
	stz e_timer
	lda #3
	sta e_frame
	PICTURE_CHANGED
@cheers:
	lda e_timer
	inc a
	sta e_timer
	cmp #RUNS_CHEERS
	bcc @falls_4
	stz e_state
@falls_4:
	jmp @falls
@states:	; 0 to 21
	.word .loword(@first), .loword(@waits), .loword(@sets_out), .loword(@runs), .loword(@flies), .loword(@falls), .loword(@falls), .loword(@falls)
	.word .loword(@falls), .loword(@slides), .loword(@slides_with_him), .loword(@shakes), .loword(@falls), .loword(@falls), .loword(@falls)
	.word .loword(@falls), .loword(@falls), .loword(@falls), .loword(@falls), .loword(@falls), .loword(@throws), .loword(@cheers)
@finish:	FLIES_ENDS e_shack_rest_x, e_shack_rest_y
