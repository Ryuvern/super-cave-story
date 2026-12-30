; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 235
; NAME midorin
; BANK 4
; Midorin (type 235, six in the Plantation, room 56), a small green one: it stands, shuts its eyes now and then, and runs to and fro. The original's
; 0x453F20.
; States: 0 its first step, and again when its run is over, 1 stands, 2 eyes shut, 10 begins to run, 11 runs. e_timer = steps in this state, in
; state 11 with a start of up to 16. It runs over edges and slopes, and may stop in the air: FALL_NOTED tells the drawing. With picture 2 its hit
; box reaches a pixel higher; that is for contact and shots alone, no wall is asked anew for it.
.include "shared_chance.inc"
.include "shared_walk.inc"
MIDORIN_FALL	= ACCEL($20)
MIDORIN_FASTEST	= SPEED($5FF)
MIDORIN_RUNS	= SPEED($400)
MIDORIN_SHUT	= TIME(8)
MIDORIN_LONGEST	= TIME(64)
MIDORIN_BELOW	= 8
OWN_FIELDS
OWN "midorin_uneven", 2		; FALL_NOTED: not 0 = the drawing knows that it goes up or down

; Its hit box reaches so many pixels up from its middle, and MIDORIN_BELOW down. Changes A
.macro MIDORIN_TOP pixels
	lda #(pixels) * PIXEL
	sta e_hit_top
	lda #((pixels) + MIDORIN_BELOW) * PIXEL + 2 * PLAYER_POINT - 1
	sta e_span_y
.endmacro
; It falls, and its step is over (shared_walk.inc)
.macro MIDORIN_FALLS
	FALL_NOTED MIDORIN_FALL, MIDORIN_FASTEST, e_midorin_uneven
.endmacro

; Before the routine, so that its short branches reach them
midorin_to_other:
	jmp midorin_other
midorin_shuts:
	lda #2
	sta e_state
	stz e_timer
	lda #1
	sta e_frame
	PICTURE_CHANGED
	jmp midorin_again

	ROUTINE midorin
	lda e_state
	dec a
	bne midorin_to_other
midorin_stands:				; two draws in each step, and the second one wins
	.if STEPS <> 50
	lda step50
	bne :+
	jmp midorin_falls
:
	.endif
	RANDOM_IS 31, 1, midorin_shuts
midorin_again:
	RANDOM_IS 31, 1, midorin_starts
	IF_RESTS @falls			; as it nearly always does
	NEXT_OBJECT
@falls:	jmp midorin_falls
midorin_starts:
	lda #10
	sta e_state
	stz e_timer
	lda #1
	sta e_frame
	PICTURE_CHANGED
	jmp midorin_falls
midorin_falls:
	MIDORIN_FALLS

midorin_other:
	cmp #11 - 1
	bne @not_running
	jmp midorin_runs
@not_running:
	cmp #2 - 1
	beq @eyes_shut
	jmp midorin_seldom
@eyes_shut:
	unless_tick @shut
	lda e_timer			; its eyes are shut
	inc a
	sta e_timer
	cmp #MIDORIN_SHUT + 1
	bcc @shut
	lda #1
	sta e_state
	stz e_frame
	PICTURE_CHANGED
@shut:	jmp midorin_falls

midorin_wall:				; a wall on the side to which it runs
	bmi @to_right
	bit e_touch			; TOUCH_LEFT
	bvc midorin_runs_on
	stz e_dir			; DIR_RIGHT
	PICTURE_CHANGED
	bra midorin_speed
@to_right:
	lda e_touch
	lsr a				; TOUCH_RIGHT
	bcc midorin_runs_on
	lda #DIR_LEFT
	sta e_dir
	PICTURE_CHANGED
midorin_speed:
	lda #MIDORIN_RUNS
	ldx e_dir
	beq :+
	lda #.loword(-MIDORIN_RUNS)
:	sta e_xspeed
	bra midorin_runs_on

; State 10
midorin_begins:
	lda #TIME(16) + 1
	jsr random_below
	sta e_timer
	lda #11
	sta e_state
	lda #2
	sta e_frame
	stz e_animtimer
	MIDORIN_TOP 5
	jsr random_next			; random(0, 9), and an odd number is to the left: the same as an odd one here
	and #1				; DIR_LEFT
	sta e_dir
	PICTURE_CHANGED
	WALK_BEGINS
	lda #MIDORIN_RUNS
	ldx e_dir
	beq :+
	lda #.loword(-MIDORIN_RUNS)
:	sta e_xspeed
; State 11
midorin_runs:
	lda e_touch
	and #TOUCH_LEFT | TOUCH_RIGHT
	beq midorin_runs_on
	lda e_dir
	dec a
	bra midorin_wall
midorin_runs_on:
	unless_tick midorin_moves
	lda e_animtimer			; the pictures 2 and 0, two steps each. The original's 3 is its 0 again
	bne @next
	inc e_animtimer
	bra @counts
@next:	stz e_animtimer
	lda e_frame
	eor #2
	sta e_frame
	PICTURE_CHANGED
	bne @tall
	MIDORIN_TOP 4
	bra @counts
@tall:	MIDORIN_TOP 5
@counts:
	lda e_timer
	inc a
	sta e_timer
	cmp #MIDORIN_LONGEST + 1
	bcc midorin_moves
	stz e_state
midorin_moves:
	MOVE_X
	MIDORIN_FALLS

midorin_seldom:
	cmp #10 - 1
	bne :+
	jmp midorin_begins
:	inc a
	bne @no_state
	inc e_state			; its first step, and the end of each run
	stz e_frame
	PICTURE_CHANGED
	MIDORIN_TOP 4
	stz e_animtimer
	stz e_xspeed
	WALK_ENDS
	jmp midorin_stands
@no_state:
	MOVE_X
	jmp midorin_falls
