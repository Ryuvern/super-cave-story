; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 60
; NAME toroko
; BANK 1
; Toroko, the small Mimiga (type 60), in Mimiga Village, in the Shack, at the Reservoir and in the Storehouse: she stands and blinks, runs away
; from wall to wall, hops, and falls over. The original's 0x432460. Sound: 50 hit.
; States: 0 new, 1 standing, 2 eyes shut, 3 begins to run, 4 runs, 5 only falls, 6 and 7 hops and runs away, 8 and 9 hops on the spot, 10 and 11 is hit
; and falls, 12 lies on the floor. e_timer = steps in this state; nobody sets it to 0 for state 11.
.include "shared_people.inc"
TOROKO_FALL	= ACCEL($40)
TOROKO_FASTEST	= SPEED($5FF)
TOROKO_LIMIT	= SPEED($400)
TOROKO_SHUT	= TIME(8)
TOROKO_PACE	= TIME(2)
TOROKO_RUNS	= SPEED($400)
TOROKO_HOPS	= SPEED($100)
TOROKO_UP	= LAUNCH_400_40
TOROKO_UP_LOW	= LAUNCH_200_40
TOROKO_NEAR	= POS($2000)

	ROUTINE toroko
	lda e_state
	dec a
	beq @stands
	jmp @other
; 1: she blinks by chance, and looks at him when he is within 16 pixels
@stands:
	unless_tick @looks
	CHANCE 120, 10, @shuts
@looks:	WITHIN e_x, p_x, TOROKO_NEAR, @rests
	bra @near
@shuts:	EYES_SHUT 2
	bra @looks
@rests:	IF_RESTS @to_falls
	NEXT_OBJECT
@near:	WITHIN e_y, p_y, TOROKO_NEAR, @rests
	FACE_PLAYER
	bra @rests
@to_falls:
	jmp @falls

; 4: she runs, and turns round at each wall
@runs:	unless_tick @walls
	ANIMATE TOROKO_PACE, 1, 4
@walls:	lda e_dir
	bit e_touch			; the left wall first, then the right one
	bvc :+
	lda #DIR_RIGHT
:	tax
	lda e_touch
	lsr a
	bcc :+
	ldx #DIR_LEFT
:	cpx e_dir
	beq @ahead
	stx e_dir
	PICTURE_CHANGED
@ahead:	AHEAD TOROKO_RUNS
	sta e_xspeed
	bra @on_foot
@falls:	LIMIT e_xspeed, TOROKO_LIMIT
@on_foot:
	FALLS_ON TOROKO_FALL, TOROKO_FASTEST

; A = e_state - 1
@other:	jmi @first
	cmp #4 - 1
	jeq @runs
	cmp #13 - 1
	bcs @on				; no state of its own
	asl a
	tax
	jmp (.loword(@states),x)
@shut:	EYES_OPEN 1, TOROKO_SHUT, @on
@on:	jmp @rests
@sets_out:
	inc e_state
	lda #1
	sta e_frame
	stz e_animtimer
	PICTURE_CHANGED
	HOLD_FALLING HOLD_ACROSS
	jmp @runs
; 6 and 7: a hop to the side that she looks to; where it comes down she runs on
@hops:	inc e_state
	stz e_timer
	lda #1
	sta e_frame
	stz e_animtimer
	PICTURE_CHANGED
	lda #.loword(-TOROKO_UP)
	sta e_yspeed
	HOLD HOLD_ACROSS | HOLD_DOWN
@hopping:
	unless_tick @flies
	ANIMATE TOROKO_PACE, 1, 4
@flies:	AHEAD TOROKO_HOPS
	sta e_xspeed
	CAME_DOWN @runs_away
	jmp @falls
@runs_away:
	lda #3
	sta e_state
	jmp @falls
; 8 and 9: a small hop on the spot
@low_hop:
	inc e_state
	lda #1
	sta e_frame
	stz e_timer
	PICTURE_CHANGED
	lda #.loword(-TOROKO_UP_LOW)
	sta e_yspeed
	HOLD_BY_SPEED
@low:	CAME_DOWN @stands_again
	jmp @falls
@stands_again:
	stz e_state
	jmp @falls
; 10 and 11: struck, she flies up and to the side; on the floor she lies down, and can be talked to
@hit:	inc e_state
	lda #5
	sta e_frame
	PICTURE_CHANGED
	lda #.loword(-TOROKO_UP)
	sta e_yspeed
	AHEAD TOROKO_HOPS
	sta e_xspeed
	HOLD HOLD_ACROSS | HOLD_DOWN
	SOUND SOUND_SQUEAK
	jmp @falls
@tumbles:
	CAME_DOWN @lies_down
	jmp @falls
@lies_down:
	inc e_state
	lda #6
	sta e_frame
	PICTURE_CHANGED
	BITS_ON BIT_TALK_EVENT
	jmp @falls
@lies:	lda e_xspeed
	jeq @rests
	stz e_xspeed
	HOLD 0
	jmp @falls

@first:	inc e_state
	stz e_frame
	stz e_animtimer
	PICTURE_CHANGED
	stz e_xspeed
	HOLD_FALLING
	jmp @stands
@states:	; from state 1 on
	.word .loword(@stands), .loword(@shut), .loword(@sets_out), .loword(@runs), .loword(@falls), .loword(@hops)
	.word .loword(@hopping), .loword(@low_hop), .loword(@low), .loword(@hit), .loword(@tumbles), .loword(@lies)
