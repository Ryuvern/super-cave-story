; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 126
; NAME puppy_run
; BANK 3
; BETWEEN x=run_rest_x y=run_rest_y
; Puppy that runs away (type 126): it looks at Quote, runs from him when he comes near, and turns at walls. Only who touches it in the very step in
; which he presses down gets it. The original's 0x4401F0. Where: the Sand Zone, only one.
; States: 0 new, 1 stands, 2 eyes shut, 10 begins to run, 11 runs. e_timer = steps with its eyes shut. e_frame = the sprite's pictures: 0 stands, 2
; eyes shut, 3 and 4 runs.
; Its speeds are the original's own, and it is shown between two of its steps (shared_between.inc).
.include "shared_people.inc"		; CHANCE, FALLS_ON
.include "shared_between.inc"
OWN_FIELDS
OWN "run_rest_x", 2
OWN "run_rest_y", 2
RUN_FALL	= POS($40)
RUN_FASTEST	= POS($5FF)
RUN_PULL	= POS($40)
RUN_TOO_FAST	= POS($5FF)			; beyond this it goes on with RUN_SPEED
RUN_SPEED	= POS($400)
RUN_SEES	= POS($C000)
RUN_NEAR	= POS($4000)
RUN_ABOVE	= POS($4000)			; so far above it he may be, and so far below
RUN_BELOW	= POS($2000)
RUN_BLINKS	= TIME(8)
RUN_PICTURE	= TIME(2)
RUN_DOWN_KEY	= $0400				; PAD_DOWN of the platform
.ifndef pad_pressed
	.global pad_pressed		; the platform's
.endif

	ROUTINE puppy_run
	FLIES_BEGINS e_run_rest_x, e_run_rest_y
	ldx #BIT_TALK_EVENT
	lda pad_pressed
	and #RUN_DOWN_KEY
	bne @can_be_taken
	txa
	trb e_bits
@state:	lda e_state
	dec a
	beq @stands
	jmp @other
@can_be_taken:
	txa
	tsb e_bits
	bra @state
@stands:
	CHANCE 120, 10, @to_blink
@looks:	lda e_y + 1
	sec
	sbc p_y + 1
	WITHIN_2 e_y, p_y, RUN_BELOW, RUN_ABOVE, @falls
	lda e_x + 1
	sec
	sbc p_x + 1
	WITHIN_2 e_x, p_x, RUN_SEES, RUN_SEES, @falls
	jmp @sees
@falls:	IF_RESTS @to_fall
	jmp @finish
@to_fall:
	jmp @fall
@to_blink:
	stz e_timer
	lda #2
	sta e_state
	sta e_frame			; the sprite's picture 2
	PICTURE_CHANGED
	jmp @looks
@sees:	FACE_PLAYER
	WITHIN e_x, p_x, RUN_NEAR, @far
@flees:	lda e_dir			; away from him
	eor #DIR_LEFT
	sta e_dir
	PICTURE_CHANGED
	lda #10
	sta e_state
@far:	jmp @fall

; Here A = the state less 1: below 0 its first step, 1 its eyes are shut
@other:	bmi @first
	dec a
	bne @runs
	lda e_timer
	inc a
	sta e_timer
	cmp #RUN_BLINKS + 1
	bcc @far
	lda #1
	sta e_state
	stz e_frame
	PICTURE_CHANGED
	bra @far
@first:	inc e_state
	stz e_frame
	PICTURE_CHANGED
	stz e_animtimer
	jmp @stands

@runs:	cmp #10 - 2
	bne @on
	inc e_state
	lda #3
	sta e_frame
	PICTURE_CHANGED
	stz e_animtimer
	HOLD_FALLING HOLD_ACROSS
@on:	bit e_touch
	bmi @on_floor
	stz e_animtimer			; it leaps
	lda e_frame
	cmp #4
	beq @walls
	lda #4
	sta e_frame
	PICTURE_CHANGED
	bra @walls
@on_floor:
	lda e_animtimer
	inc a
	cmp #RUN_PICTURE + 1
	bcs :+
	sta e_animtimer
	bra @walls
:	stz e_animtimer
	lda e_frame			; 3 and 4 in turn
	inc a
	cmp #5
	bcc :+
	lda #3
:	sta e_frame
	PICTURE_CHANGED
; At a wall it turns round with half of its speed
@walls:	lda e_xspeed
	beq @pulls
	bmi @left_wall
	lda e_touch
	lsr a				; TOUCH_RIGHT
	bcc @pulls
	lda e_xspeed
	lsr a
	eor #$FFFF
	inc a
	sta e_xspeed
	lda #DIR_LEFT
	bra @turns
@left_wall:
	bit e_touch
	bvc @pulls
	eor #$FFFF
	inc a
	lsr a
	sta e_xspeed
	stz e_dir
	PICTURE_CHANGED
	bra @walls
@turns:	sta e_dir
	PICTURE_CHANGED
; Faster and faster to the side that it looks to
@pulls:	lda e_dir
	cmp #DIR_LEFT
	beq @to_left
	lda e_xspeed
	clc
	adc #RUN_PULL
	bmi @speed
	cmp #RUN_TOO_FAST + 1
	bcc @speed
	lda #RUN_SPEED
	bra @speed
@to_left:
	lda e_xspeed
	sec
	sbc #RUN_PULL
	bpl @speed
	cmp #.loword(-RUN_TOO_FAST)
	bcs @speed
	lda #.loword(-RUN_SPEED)
@speed:	sta e_xspeed
@fall:	FALLS_ON RUN_FALL, RUN_FASTEST, @finish
@finish:	FLIES_ENDS e_run_rest_x, e_run_rest_y
