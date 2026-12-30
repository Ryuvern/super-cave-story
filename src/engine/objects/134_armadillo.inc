; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 134
; NAME armadillo
; BANK 3
; Armadillo (type 134): it lies curled up until Quote comes near, then it walks from wall to wall; a missile that bursts anywhere in the room lets
; it curl up again for 101 steps. The original's 0x441B20, which changes its place by hand. Here it has a speed while it walks, because the floor
; under it asks for one. Where: the Sand Zone, four of them.
; States: 0 new, 1 curled up, 10 walks, 20 curled up again. e_timer = steps in this state.
.include "shared_people.inc"		; FALL_AND_HOLD
ARMADILLO_FALL	= ACCEL($40)
ARMADILLO_FASTEST = SPEED($5FF)
ARMADILLO_WALKS	= SPEED($100)
ARMADILLO_SEES	= POS($28000)
ARMADILLO_ABOVE	= POS($14000)			; so far above it he may be, and so far below
ARMADILLO_BELOW	= POS($8000)
ARMADILLO_PICTURE = TIME(4)
ARMADILLO_CURLED = TIME(100)

; ARMADILLO_CURLS: the picture of the ball, and shots bounce off. ARMADILLO_UNCURLS: it walks from now on (state 10), and shots hurt it.
; Changes: A; ARMADILLO_UNCURLS A, X, Y.
.macro ARMADILLO_CURLS
	lda #2
	sta e_frame
	PICTURE_CHANGED
	lda #BIT_SHOOTABLE
	trb e_bits
	lda #BIT_STOPS_SHOTS
	tsb e_bits
.endmacro
.macro ARMADILLO_UNCURLS
	lda #10
	sta e_state
	lda #BIT_SHOOTABLE
	tsb e_bits
	lda #BIT_STOPS_SHOTS
	trb e_bits
	HOLD_FALLING HOLD_ACROSS
.endmacro

	ROUTINE armadillo
	lda e_state
	cmp #10
	bne @to_other
	unless_tick @walks		; two pictures, five steps each
	lda e_animtimer
	inc a
	cmp #ARMADILLO_PICTURE + 1
	bcs @next
	sta e_animtimer
@walks:	lda e_frame
	cmp #2				; it has just uncurled
	bcs @next_is_0
@walls:	lda e_dir
	cmp #DIR_LEFT
	bne @right
@left:	bit e_touch
	bvs @from_left
	lda #.loword(-ARMADILLO_WALKS)
	sta e_xspeed
	clc
	adc e_x
	sta e_x
	bcs @bursts
	dec e_x + 2
@bursts:
	lda f:missile_bursting
	bne @to_curls
	jmp @falls
@to_curls:
	jmp @curls
@to_other:
	jmp @other
@next:	stz e_animtimer
	lda e_frame
	inc a
	cmp #2
	bcc :+
@next_is_0:
	lda #0
:	sta e_frame
	PICTURE_IS_A
	bra @walls
@from_left:
	stz e_dir
	PICTURE_CHANGED
@right:	lda e_touch
	lsr a				; TOUCH_RIGHT
	bcs @from_right
@goes_right:
	lda #ARMADILLO_WALKS
	sta e_xspeed
	clc
	adc e_x
	sta e_x
	bcc @bursts
	inc e_x + 2
	jmp @bursts
@from_right:
	lda #DIR_LEFT
	sta e_dir
	PICTURE_CHANGED
	lda #.loword(-ARMADILLO_WALKS)
	sta e_xspeed
	clc
	adc e_x
	sta e_x
	bcs @to_bursts
	dec e_x + 2
@to_bursts:
	jmp @bursts
@curls:	lda #20
	sta e_state
	stz e_timer
	stz e_xspeed
	ARMADILLO_CURLS
	HOLD_FALLING			; it may have walked over an edge just now
@to_falls:
	jmp @falls

; Not 10. Here A = the state
@other:	cmp #1
	beq @sleeps
	jmp @later
@sleeps:
	lda e_x + 1
	sec
	sbc p_x + 1
	WITHIN_2 e_x, p_x, ARMADILLO_SEES, ARMADILLO_SEES, @rests
	lda e_y + 1
	sec
	sbc p_y + 1
	WITHIN_2 e_y, p_y, ARMADILLO_BELOW, ARMADILLO_ABOVE, @rests
	jmp @wakes
@rests:	IF_RESTS @to_falls_2
	NEXT_OBJECT
@to_falls_2:
	jmp @falls
@wakes:	ARMADILLO_UNCURLS
	jmp @falls
@later:	bcs :+
	jmp @first
:
	cmp #20
	bne @to_falls_2
	unless_tick @rests		; curled up again
	lda e_timer
	inc a
	sta e_timer
	cmp #ARMADILLO_CURLED + 1
	bcc @rests
	ARMADILLO_UNCURLS
	stz e_frame
	PICTURE_CHANGED
	stz e_animtimer
	jmp @falls
@first:	inc e_state
	ARMADILLO_CURLS
	jmp @sleeps
@falls:	FALL_AND_HOLD ARMADILLO_FALL, ARMADILLO_FASTEST
	NEXT_OBJECT
