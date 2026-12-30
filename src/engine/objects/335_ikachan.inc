; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 335
; NAME ikachan
; BANK 5
; One of the many that swim along after the Ironhead's fight (type 335), sent by 336: it pushes itself ahead and glides. The original's 0x469430.
; States: 0 new, 1 waits for its push, 2 its arms lie back, 3 glides. e_timer = steps left, below 0. 75 of them live at the end of the scene, none ever
; goes.
; It has one row of pictures: e_dir is DIR_RIGHT from its first step on, and nothing asks for it here.
.include "shared_moves.inc"
.include "shared_swim.inc"
IKACHAN_PUSH	= SPEED($600)
IKACHAN_SLOWS	= ACCEL($10)

	ROUTINE ikachan
	unless_tick @swims
	inc e_timer
	bpl @next
@swims:	lda e_xspeed
	sec
	sbc #IKACHAN_SLOWS
	sta e_xspeed
	MOVE_BY_SIGN e_x
	MOVE_Y
	NEXT_OBJECT

; Its time in this state is over
@next:	lda e_state
	dec a
	beq @pushes
	bmi @first
	dec a
	beq @glides
	dec a
	bne @swims			; no state of its own
	lda #1				; it waits again, for one step
	sta e_state
	stz e_timer
	stz e_frame
	PICTURE_CHANGED
	bra @swims
@first:	inc e_state
	stz e_dir			; DIR_RIGHT
	HOLD HOLD_ACROSS
	lda #20 - 3 + 1
	jsr random_below
	eor #$FFFF			; -(3 + A), and this step counts
	dec a
	sta e_timer
	bra @swims
; State 2 follows, for 10 to 50 steps: the push
@pushes:
	lda #2
	sta e_state
	dec a
	sta e_frame
	PICTURE_CHANGED
	lda #50 - 10 + 1
	jsr random_below
	eor #$FFFF
	sec
	sbc #10 - 1
	sta e_timer
	lda #IKACHAN_PUSH
	sta e_xspeed
	jmp @swims
; State 3 follows, for 40 to 50 steps: it glides, a little up or down
@glides:
	lda #3
	sta e_state
	dec a
	sta e_frame
	PICTURE_CHANGED
	lda #50 - 40 + 1
	jsr random_below
	eor #$FFFF
	sec
	sbc #40 - 1
	sta e_timer
	lda #2 * 256 + 1
	jsr random_below
	sec
	sbc #256
	SPEED_IS_A
	sta e_yspeed
	HOLD_ON HOLD_DOWN
	jmp @swims
