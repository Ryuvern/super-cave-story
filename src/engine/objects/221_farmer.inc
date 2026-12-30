; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 221 240
; NAME farmer
; BANK 1
; A Mimiga that walks up and down a little: on the plantation (type 221, room 56) and in the prison (type 240, room 61). It stands, blinks, and now
; and then walks to one side. The original's 0x452000 and 0x454F00: the same routine twice.
; States: 0 its first step, and again when its walk is over, 1 standing, 2 eyes shut, 10 about to walk, 11 walks. e_timer = steps in state 2 or 11.
.include "shared_people.inc"
FARMER_FALL	= ACCEL($20)
FARMER_FASTEST	= SPEED($5FF)
FARMER_WALKS	= SPEED($200)
FARMER_PACE	= TIME(4)
FARMER_SHUT	= TIME(8)
FARMER_WAY	= TIME(32)
FARMER_SHORTER	= TIME(16)		; its way is up to so many steps shorter

	ROUTINE farmer
	lda e_state
	dec a
	beq @stands
	jmp @other
@shuts:	EYES_SHUT 2
	jmp @draws
@idle:	jmp @rests
; State 1
@stands:
	unless_tick @idle
	CHANCE 60, 1, @shuts
@draws:	CHANCE 60, 1, @sets_out		; both are drawn in each step, and the second one wins
@rests:	IF_RESTS @to_fall
	NEXT_OBJECT
@sets_out:
	EYES_SHUT 10
	bra @rests
@to_fall:
	jmp @falls

; State 11: it turns round at a wall
@walks:	unless_tick @moves
	ANIMATE FARMER_PACE, 2, 5
	inc e_timer
	lda e_timer
	cmp #FARMER_WAY + 1
	bmi @moves
	stz e_state
@moves:	lda e_dir
	beq @to_right
	bit e_touch
	bvc @left			; TOUCH_LEFT
	stz e_dir
	PICTURE_CHANGED
	bra @right
@to_right:
	lda e_touch
	lsr a				; TOUCH_RIGHT
	bcc @right
	lda #DIR_LEFT
	sta e_dir
	PICTURE_CHANGED
@left:	lda #.loword(-FARMER_WALKS)
	bra @speed
@right:	lda #FARMER_WALKS
@speed:	sta e_xspeed
@falls:	FALLS_ON FARMER_FALL, FARMER_FASTEST

@other:	bmi @first
	dec a
	beq @closed
	cmp #11 - 2
	beq @walking
	cmp #10 - 2
	bne @none			; no state of its own
; State 10
	inc e_state
	lda #2
	sta e_frame
	stz e_animtimer
	PICTURE_CHANGED
	lda #FARMER_SHORTER + 1
	jsr random_below
	sta e_timer
	lda #10
	jsr random_below
	and #1				; odd: to the left
	sta e_dir
	HOLD HOLD_ACROSS
	jmp @walks
@walking:
	jmp @walks
@none:	jmp @falls
@closed:
	EYES_OPEN 1, FARMER_SHUT, @still
@still:	jmp @rests
@first:	inc e_state
	stz e_frame
	stz e_animtimer
	PICTURE_CHANGED
	stz e_xspeed
	HOLD_FALLING			; his walk may have ended over an edge
	jmp @stands
