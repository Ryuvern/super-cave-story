; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 42
; NAME sue
; BANK 1
; Sue (type 42) in the scenes of the story: she stands and blinks, walks and runs; Igor hits her and carries her away; she calls the red crystal.
; The original's 0x42DE70. States: 0 new, 1 standing, 2 eyes shut, 3 and 4 walks, 5 turns her back, 6 and 7 is hit, 8 and 9 flies backwards, 10 lies on
; the floor, 11 and 12 punches the air, 13 looks for Igor (event 501) and is carried in 14, 15 makes the two crystals, 16 has them at her side, 17 above
; her, 20 and 21 runs until she is behind Quote, 30 and 31 runs, 40 jumps off the island. e_timer = steps in this state. Sound: 50 hit.
; Pictures: 9 carried, 10 and 0 punching; the original has them as 11, 9 and 10.
.include "shared_people.inc"
OWN_FIELDS
OWN "sue_held", 2			; HOLDS_AS_X
SUE_FALL	= ACCEL($40)
SUE_FASTEST	= SPEED($5FF)
SUE_LIMIT	= SPEED($400)
SUE_SHUT	= TIME(8)
SUE_WALKS	= SPEED($200)
SUE_WALK_PACE	= TIME(4)
SUE_RUNS	= SPEED($400)
SUE_RUN_PACE	= TIME(2)
SUE_HURTS	= TIME(10)
SUE_FLIES	= SPEED($400)
SUE_FLIES_UP	= LAUNCH_200_40
SUE_TUMBLES	= TIME(3)
SUE_PUNCH	= TIME(8)
SUE_JUMPS	= LAUNCH_400_40
SUE_BEHIND	= POS($1000)
SUE_IGORS	= 501			; his event
SUE_STATES	= 42

	ROUTINE sue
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
; The end of a state that walks or runs: A = her speed across, and no limit is asked
@goes:	sta e_xspeed
	bra @falls
; The end of all others: both ways lead to gravity and to the next object
@limits:
	LIMIT e_xspeed, SUE_LIMIT
@falls:	FALLS_ON SUE_FALL, SUE_FASTEST

@other:	jmi @first
	cmp #SUE_STATES - 1
	jcs @limits			; no state of its own
	asl a
	tax
	jmp (.loword(@states),x)
; 4
@walks:	unless_tick :+
	ANIMATE SUE_WALK_PACE, 2, 5
:	AHEAD SUE_WALKS
	jmp @goes
; 31
@runs:	unless_tick :+
	ANIMATE SUE_RUN_PACE, 2, 5
:	AHEAD SUE_RUNS
	jmp @goes

@first:	inc e_state
	stz e_frame
	stz e_animtimer
	PICTURE_CHANGED
	stz e_xspeed
	HOLD_FALLING
	jmp @stands
@shut:	EYES_OPEN 1, SUE_SHUT, @still
@still:	jmp @rests
@back:	SHOWS_PICTURE 6
; A state in which she stands: a speed that a script has left her ends here
@stays:	lda e_xspeed
	beq @still
	stz e_xspeed
	HOLD_FALLING
	jmp @falls
@lies:	SHOWS_PICTURE 8
	bra @stays

@sets_out:
	jsr @run_begins
	jmp @walks
; 20, 21: she runs until she is 8 pixels past Quote, then she stands and looks to the right
@runs_past:
	jsr @run_begins
@past:	unless_tick :+
	ANIMATE SUE_RUN_PACE, 2, 5
:	AHEAD SUE_RUNS
	sta e_xspeed
	lda e_x				; behind him?
	clc
	adc #SUE_BEHIND
	tax
	lda e_x + 2
	adc #0
	cpx p_x
	sbc p_x + 2
	bpl @on
	stz e_state
	lda e_dir
	beq @on
	stz e_dir			; right
	PICTURE_CHANGED
@on:	jmp @limits
@runs_off:
	jsr @run_begins
	jmp @runs
; @run_begins: on to the state behind this one, with the first picture of a run. Changes: A, X, Y, e_state, e_frame, e_animtimer, the drawing's hold
@run_begins:
	inc e_state
	lda #2
	sta e_frame
	stz e_animtimer
	PICTURE_CHANGED
	HOLD_FALLING HOLD_ACROSS
	rts

@hit:	jsr @beaten
@hurts:	unless_tick @hurting
	lda e_timer
	inc a
	sta e_timer
	cmp #SUE_HURTS + 1
	bmi @hurting
	stz e_state
@hurting:
	jmp @limits
; @beaten: she is hit: on to the state behind this one, picture and sound. Changes: A, X, Y, e_state, e_timer, e_frame
@beaten:
	inc e_state
	stz e_timer
	lda #7
	sta e_frame
	PICTURE_CHANGED
	SOUND SOUND_SQUEAK
	rts
; 8, 9: a hit throws her back; she turns round when she has landed
@hit_hard:
	jsr @beaten
	lda #.loword(-SUE_FLIES_UP)
	sta e_yspeed
	AHEAD -SUE_FLIES
	sta e_xspeed
	HOLD HOLD_ACROSS | HOLD_DOWN
@flies:	unless_tick @flying
	lda e_timer
	inc a
	sta e_timer
@flying:
	lda e_timer
	cmp #SUE_TUMBLES + 1
	bmi @hurting
	bit e_touch
	bpl @hurting
	inc e_state
	lda e_dir
	eor #DIR_LEFT
	sta e_dir
	PICTURE_CHANGED
	jmp @limits

; 11, 12: she punches the air, the fist forward and back in turn
@begins:
	inc e_state
	stz e_timer
	lda #10
	sta e_frame
	stz e_animtimer
	PICTURE_CHANGED
	stz e_xspeed
	HOLD_FALLING
@punches:
	unless_tick @punching
	lda e_animtimer
	inc a
	sta e_animtimer
	cmp #SUE_PUNCH + 1
	bcc @punching
	stz e_animtimer
	lda e_frame
	cmp #10
	beq :+
	lda #10
	bra @fist
:	lda #0
@fist:	sta e_frame
	PICTURE_CHANGED
@punching:
	jmp @limits
@jumps:	inc e_state
	lda #10
	sta e_frame
	PICTURE_CHANGED
	lda #.loword(-SUE_JUMPS)
	sta e_yspeed
	HOLD_BY_SPEED
	jmp @limits

	; She is where Igor is now: he has moved already, he stands before her in the list
@taken:	SHOWS_PICTURE 9
	stz e_xspeed
	stz e_yspeed
	FALLS_NO_MORE
	HOLD 0
	stz e_sue_held
	lda #SUE_IGORS
	jsr object_of_event
	bcc @found
	stz e_state
	jmp @falls
@found:	stx e_parent
	lda #14
	sta e_state
; 14: she hangs at his side, 6 pixels in front of him and 4 below his middle, a little higher with two of his pictures
@carried:
	ldx e_parent
	jeq @hangs
	HOLDS_AS_X e_sue_held
	lda f:RECORDS + r_frame,x	; up and down with his steps
	tay
	lda f:RECORDS + r_y,x
	clc
	adc #POS($800)
	sta e_y
	lda f:RECORDS + r_y + 2,x
	adc #0
	sta e_y + 2
	cpy #2
	beq @up
	cpy #4
	bne @beside
@up:	lda e_y
	sec
	sbc #POS($200)
	sta e_y
	bcs @beside
	dec e_y + 2
@beside:
	lda f:RECORDS + r_dir,x
	cmp #DIR_LEFT
	beq @on_left
	lda f:RECORDS + r_x,x
	clc
	adc #POS($C00)
	sta e_x
	lda f:RECORDS + r_x + 2,x
	adc #0
	sta e_x + 2
	lda #DIR_LEFT
	bra @faces
@on_left:
	lda f:RECORDS + r_x,x
	sec
	sbc #POS($C00)
	sta e_x
	lda f:RECORDS + r_x + 2,x
	sbc #0
	sta e_x + 2
	lda #DIR_RIGHT
@faces:	cmp e_dir
	beq @hangs
	sta e_dir
	PICTURE_CHANGED
@hangs:	NEXT_OBJECT

@calls:	inc e_state			; one crystal for each way that they fly; their places are before hers, so they fly behind her
	NEW_BESIDE POS($10000), 0
	NEW_PLAIN
	MAKE TYPE_RED_CRYSTAL, 0
	stz new_dir
	MAKE TYPE_RED_CRYSTAL, 128
	stz e_xspeed
	stz e_frame
	PICTURE_CHANGED
	HOLD_FALLING
; 16: the place of the crystals stands in crystal_x and crystal_y, where their own routine (257) reads it
@at_side:
	lda e_x
	sec
	sbc #POS($3000)
	sta crystal_x
	lda e_x + 2
	sbc #0
	bra @crystal
@above:	SHOWS_PICTURE 12
	lda e_xspeed
	beq :+
	stz e_xspeed
	HOLD_FALLING
:	lda e_x
	sta crystal_x
	lda e_x + 2
@crystal:
	sta crystal_x + 2
	lda e_y
	sec
	sbc #POS($1000)
	sta crystal_y
	lda e_y + 2
	sbc #0
	sta crystal_y + 2
	jmp @limits

@states:	; from state 1 on
	.word .loword(@stands), .loword(@shut), .loword(@sets_out), .loword(@walks), .loword(@back), .loword(@hit)
	.word .loword(@hurts), .loword(@hit_hard), .loword(@flies), .loword(@lies), .loword(@begins), .loword(@punches)
	.word .loword(@taken), .loword(@carried), .loword(@calls), .loword(@at_side), .loword(@above), .loword(@limits)
	.word .loword(@limits), .loword(@runs_past), .loword(@past)
	.repeat 8
	.word .loword(@limits)
	.endrepeat
	.word .loword(@runs_off), .loword(@runs)
	.repeat 8
	.word .loword(@limits)
	.endrepeat
	.word .loword(@jumps), .loword(@limits)
