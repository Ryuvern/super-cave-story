; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 217
; NAME itoh
; BANK 1
; Itoh (type 217; rooms 55, 56 and 70): he blinks, cowers, leaps away and trembles, and runs a little, always to the right. The original's 0x451840.
; The scripts give him the states 0, 10, 20, 40, 42 and 50.
; States: 0 the first step, 1 standing, 2 eyes shut, 10 cowers, 20 leaps, 21 in the air, 30 trembles, 40 a small hop, 41 until he stands again, 42
; stands without a blink, 50 starts to run, 51 runs. e_timer = steps in this state, e_xmark = the x where he trembles.
; The original has one row of 8 pictures and no direction. Here its pictures 0 to 3 are those to the left, 4 to 7 are 7, 4, 5, 6 to the right.
.include "shared_people.inc"
ITOH_FALL	= ACCEL($40)
ITOH_FASTEST	= SPEED($5FF)
ITOH_SHUT	= TIME(8)
ITOH_LEAPS_X	= SPEED($200)
ITOH_LEAPS_UP	= LAUNCH_400_40
ITOH_HOPS	= LAUNCH_200_40
ITOH_RUNS	= SPEED($200)
ITOH_WAY	= TIME(32)
ITOH_PACE	= TIME(3)
ITOH_STANDS_RIGHT = 7			; a picture

	ROUTINE itoh
	lda e_state
	dec a
	bne @to_other
@stands:
	unless_tick @rests
	CHANCE 120, 10, @shuts
@rests:	lda e_dir			; a script may have turned him
	dec a
	bne @falls
	IF_RESTS @on_foot
	NEXT_OBJECT
@to_other:
	jmp @other
@shuts:	EYES_SHUT 2
	bra @rests
; The end of most states. Who comes to @stops has no speed across from now on; from @falls on his direction follows his picture, and he falls
@stops:	lda e_xspeed
	beq @falls
	stz e_xspeed
	HOLD_BY_SPEED
@falls:	lda e_frame			; the direction that has this picture
	cmp #4
	lda #0
	rol a
	eor #DIR_LEFT
	cmp e_dir
	beq @on_foot
	sta e_dir
	PICTURE_CHANGED
@on_foot:
	FALLS_ON ITOH_FALL, ITOH_FASTEST

@other:	jmi @first
	dec a
	beq @closed
	cmp #10 - 2
	beq @cowers
	cmp #42 - 2
	beq @stays
	cmp #30 - 2
	beq @trembles
	cmp #51 - 2
	jeq @runs
	cmp #21 - 2
	jeq @leaping
	cmp #41 - 2
	jeq @hopping
	cmp #20 - 2
	jeq @leaps
	cmp #40 - 2
	jeq @hops
	cmp #50 - 2
	jeq @starts
	jmp @falls			; no state of its own
@closed:
	EYES_OPEN 1, ITOH_SHUT, @still
@still:	jmp @rests
@cowers:
	SHOWS_PICTURE 2
	jmp @stops
@stays:	SHOWS_PICTURE ITOH_STANDS_RIGHT
	jmp @stops
@trembles:				; two steps here, two a pixel further right
	SHOWS_PICTURE 3
	unless_tick @still
	lda e_timer
	inc a
	sta e_timer
	and #2
	xba
	clc
	adc e_xmark
	sta e_x
	lda e_xmark + 2
	adc #0
	sta e_x + 2
	jmp @falls
; State 20 and 21: to the right and up, and when he lands he trembles
@leaps:	inc e_state
	SHOWS_PICTURE 2
	lda e_xspeed
	clc
	adc #ITOH_LEAPS_X
	sta e_xspeed
	lda e_yspeed
	sec
	sbc #ITOH_LEAPS_UP
	sta e_yspeed
	HOLD HOLD_ACROSS | HOLD_DOWN
	jmp @falls
@leaping:
	bit e_touch
	jpl @still
	lda #30
	sta e_state
	stz e_timer
	stz e_xspeed
	HOLD 0
	SHOWS_PICTURE 3
	lda e_x
	sta e_xmark
	lda e_x + 2
	sta e_xmark + 2
	jmp @falls
; State 40 and 41
@hops:	inc e_state
	lda #.loword(-ITOH_HOPS)
	sta e_yspeed
	HOLD_BY_SPEED
	SHOWS_PICTURE 2
@hopping:
	bit e_touch
	jpl @falls
	inc e_state
	SHOWS_PICTURE ITOH_STANDS_RIGHT
	jmp @falls
; State 50 and 51: for 32 steps
@starts:
	inc e_state
	stz e_timer
	lda #ITOH_RUNS
	sta e_xspeed
	HOLD_BY_SPEED
@runs:	lda #ITOH_RUNS
	sta e_xspeed
	unless_tick @on
	lda e_timer
	inc a
	sta e_timer
	cmp #ITOH_WAY + 1
	bmi :+
	lda #42
	sta e_state
:	lda e_animtimer
	inc a
	cmp #ITOH_PACE + 1
	bcc @same
	lda e_frame
	inc a
	cmp #8				; round again, from 7 to 4. He begins with 7 (state 50)
	bcc @shows
	lda #4
@shows:	sta e_frame
	PICTURE_CHANGED
	lda #0
@same:	sta e_animtimer
@on:	jmp @falls

; State 0
@first:	inc e_state
	stz e_frame
	stz e_animtimer
	PICTURE_CHANGED
	stz e_xspeed
	HOLD_FALLING
	jmp @stands
